import AppKit
import AVFoundation
import GameController
import SwiftUI
import DogfightPhysics

private let shellResourceBundle: Bundle? = {
    let bundleName = "DogfightPhysicsPrototype_DogfightMacShell.bundle"
    let candidates = [
        Bundle.main.resourceURL?.appendingPathComponent(bundleName),
        Bundle.main.bundleURL.appendingPathComponent(bundleName),
        Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent(bundleName)
    ]
    return candidates.compactMap { $0 }.lazy.compactMap(Bundle.init(url:)).first
}()

private func hasTransparentSpriteBackground(_ image: NSImage) -> Bool {
    guard let data = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: data),
          bitmap.hasAlpha else { return false }

    let corners = [
        (0, 0),
        (bitmap.pixelsWide - 1, 0),
        (0, bitmap.pixelsHigh - 1),
        (bitmap.pixelsWide - 1, bitmap.pixelsHigh - 1)
    ]
    return corners.allSatisfy { x, y in
        (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 1) < 0.05
    }
}

private enum ShellSoundEvent: String, CaseIterable {
    case engineLoop = "dfx_engine_loop"
    case shot = "dfx_shot"
    case launch = "dfx_launch"
    case recovery = "dfx_recovery"
    case engineRestart = "dfx_engine_restart"
    case crash = "dfx_crash"
    case cue = "dfx_cue"
}

@MainActor
private final class CleanRoomSoundPlayer {
    private let audioEngine = AVAudioEngine()
    private var buffers: [ShellSoundEvent: AVAudioPCMBuffer] = [:]
    private var sfxPlayers: [AVAudioPlayerNode] = []
    private var nextSfxIndex = 0
    private var enginePlayers: [AVAudioPlayerNode] = []
    private var engineVarispeeds: [AVAudioUnitVarispeed] = []
    private var engineVolumes: [Float] = [0, 0, 0, 0]
    private var isMuted = false
    private let playerDetune: [Float] = [0.97, 1.00, 1.03, 1.06]

    init() {
        for event in ShellSoundEvent.allCases {
            guard let url = shellResourceBundle?.url(forResource: event.rawValue, withExtension: "wav"),
                  let buffer = Self.loadBuffer(from: url) else { continue }
            buffers[event] = buffer
        }

        let monoFormat = buffers[.engineLoop]?.format
            ?? buffers[.shot]?.format
            ?? AVAudioFormat(standardFormatWithSampleRate: 22_050, channels: 1)

        for _ in 0..<8 {
            let player = AVAudioPlayerNode()
            audioEngine.attach(player)
            audioEngine.connect(player, to: audioEngine.mainMixerNode, format: monoFormat)
            sfxPlayers.append(player)
        }

        for _ in 0..<4 {
            let player = AVAudioPlayerNode()
            let varispeed = AVAudioUnitVarispeed()
            varispeed.rate = 1.0
            player.volume = 0
            audioEngine.attach(player)
            audioEngine.attach(varispeed)
            audioEngine.connect(player, to: varispeed, format: monoFormat)
            audioEngine.connect(varispeed, to: audioEngine.mainMixerNode, format: monoFormat)
            enginePlayers.append(player)
            engineVarispeeds.append(varispeed)
        }

        do {
            try audioEngine.start()
            if let loopBuffer = buffers[.engineLoop] {
                for player in enginePlayers {
                    player.scheduleBuffer(loopBuffer, at: nil, options: .loops)
                    player.play()
                }
            }
        } catch {
            // Audio hardware unavailable; continue silently.
        }
    }

    private static func loadBuffer(from url: URL) -> AVAudioPCMBuffer? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let frameCount = AVAudioFrameCount(file.length)
        guard frameCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frameCount) else {
            return nil
        }
        do {
            try file.read(into: buffer)
            return buffer
        } catch {
            return nil
        }
    }

    func setMuted(_ muted: Bool) {
        isMuted = muted
        audioEngine.mainMixerNode.outputVolume = muted ? 0 : 1
        if muted {
            silenceEngines()
        }
    }

    func play(_ event: ShellSoundEvent) {
        guard !isMuted,
              audioEngine.isRunning,
              let buffer = buffers[event],
              !sfxPlayers.isEmpty else { return }
        let player = sfxPlayers[nextSfxIndex % sfxPlayers.count]
        nextSfxIndex += 1
        switch event {
        case .cue:
            player.volume = 0.42
        case .engineRestart:
            player.volume = 0.50
        case .recovery:
            player.volume = 0.55
        case .crash:
            player.volume = 0.72
        case .shot:
            player.volume = 0.52
        default:
            player.volume = 0.55
        }
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !player.isPlaying {
            player.play()
        }
    }

    func updateEngines(planes: [CombatPlaneState], active: Bool) {
        guard audioEngine.isRunning else { return }
        let runningCount = active && !isMuted
            ? planes.filter { isEngineRunning(for: $0) }.count
            : 0
        let baseGain: Float = runningCount > 0 ? Float(0.16 / sqrt(Double(runningCount))) : 0

        for index in 0..<enginePlayers.count {
            let plane = planes.first { $0.playerID == index }
            let shouldRun = active && !isMuted && (plane.map(isEngineRunning) ?? false)
            let targetVolume: Float = shouldRun ? baseGain : 0
            let current = engineVolumes[index]
            let smoothing: Float = shouldRun ? 0.25 : 0.40
            let nextVolume = abs(targetVolume - current) < 0.004 ? targetVolume : current + (targetVolume - current) * smoothing
            engineVolumes[index] = nextVolume
            enginePlayers[index].volume = nextVolume

            if shouldRun, let speed = plane?.originalFlight?.speed {
                // Recovered Amiga pitch formula (0x00c4fc5e): period = 0x27c - (speed >> 1).
                let period = Double(max(200, 0x27C - (speed >> 1)))
                let rate = Float(Double(0x27C) / period) * playerDetune[index % playerDetune.count]
                engineVarispeeds[index].rate = max(0.75, min(2.6, rate))
            }
        }
    }

    func silenceEngines() {
        for index in 0..<enginePlayers.count {
            engineVolumes[index] = 0
            enginePlayers[index].volume = 0
        }
    }

    private func isEngineRunning(for plane: CombatPlaneState) -> Bool {
        guard plane.isAlive, let mode = plane.originalFlight?.mode else { return false }
        return mode == .runway || mode == .flight
    }
}

private enum DogfightKeyCode: UInt16 {
    case a = 0
    case b = 11
    case d = 2
    case f = 3
    case g = 5
    case h = 4
    case i = 34
    case j = 38
    case k = 40
    case l = 37
    case m = 46
    case p = 35
    case q = 12
    case r = 15
    case t = 17
    case u = 32
    case w = 13
    case y = 16
    case returnKey = 36
    case leftArrow = 123
    case rightArrow = 124
    case upArrow = 126
    case space = 49
    case escape = 53
    case f1 = 122
    case f2 = 120
    case f3 = 99
    case f4 = 118
    case f5 = 96
}

private struct PlayerBindings {
    let turnLeft: Set<UInt16>
    let turnRight: Set<UInt16>
    let thrust: Set<UInt16>
    let fire: Set<UInt16>
}

private enum ControlAssignment: Hashable {
    case keyboard(Int)
    case controller(GCController)
    case outToLunch

    var label: String {
        switch self {
        case .keyboard(0): return "KEYS A/D/W/SPACE"
        case .keyboard(1): return "CURSORS/RETURN"
        case .keyboard(2): return "KEYS J/L/I/U"
        case .keyboard(3): return "KEYS F/H/T/Y"
        case .keyboard(let index): return "KEYBOARD \(index + 1)"
        case .controller: return "CONTROLLER"
        case .outToLunch: return "OUT TO LUNCH"
        }
    }

    var isActive: Bool {
        self != .outToLunch
    }
}

private let controlBindings: [Int: PlayerBindings] = [
    0: PlayerBindings(
        turnLeft: [DogfightKeyCode.a.rawValue],
        turnRight: [DogfightKeyCode.d.rawValue],
        thrust: [DogfightKeyCode.w.rawValue],
        fire: [DogfightKeyCode.space.rawValue]
    ),
    1: PlayerBindings(
        turnLeft: [DogfightKeyCode.leftArrow.rawValue],
        turnRight: [DogfightKeyCode.rightArrow.rawValue],
        thrust: [DogfightKeyCode.upArrow.rawValue],
        fire: [DogfightKeyCode.returnKey.rawValue]
    ),
    2: PlayerBindings(
        turnLeft: [DogfightKeyCode.j.rawValue],
        turnRight: [DogfightKeyCode.l.rawValue],
        thrust: [DogfightKeyCode.i.rawValue],
        fire: [DogfightKeyCode.u.rawValue]
    ),
    3: PlayerBindings(
        turnLeft: [DogfightKeyCode.f.rawValue],
        turnRight: [DogfightKeyCode.h.rawValue],
        thrust: [DogfightKeyCode.t.rawValue],
        fire: [DogfightKeyCode.y.rawValue]
    )
]

struct CloudDef: Sendable {
    var x: Double       // normalized 0..1, wraps
    var y: Double       // normalized 0..1, fixed
    var speed: Double   // normalized screen widths per second
    var width: Double   // normalized, ≤ 0.15
    var height: Double  // normalized
}

@main
struct DogfightMacShellApp {
    @MainActor
    private static var appDelegate: DogfightMacShellAppDelegate?

    @MainActor
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)

        let delegate = DogfightMacShellAppDelegate()
        appDelegate = delegate
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class DogfightMacShellAppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private let viewModel = DogfightShellViewModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMainMenu()
        let contentView = DogfightShellView(viewModel: viewModel)
            .frame(minWidth: 1200, minHeight: 800)

        let hostingView = NSHostingView(rootView: contentView)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Dogfight Arena"
        window.center()
        window.contentView = hostingView
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
        viewModel.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    private func installMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "Dogfight Arena")
        appMenu.addItem(
            withTitle: "About Dogfight Arena",
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: "Quit Dogfight Arena",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)
        NSApp.mainMenu = mainMenu
    }
}

@MainActor
final class DogfightShellViewModel: ObservableObject {
    @Published var matchState: MatchState
    @Published var showingTitleScreen: Bool
    @Published var selectedVictoryMode: MatchConfig.VictoryMode = .livesElimination
    @Published var isMuted: Bool = false
    @Published var clouds: [CloudDef] = [
        CloudDef(x: 0.12, y: 0.34, speed: 0.0028, width: 0.130, height: 0.072),
        CloudDef(x: 0.39, y: 0.39, speed: 0.0036, width: 0.150, height: 0.084),
        CloudDef(x: 0.65, y: 0.31, speed: 0.0023, width: 0.120, height: 0.068),
        CloudDef(x: 0.86, y: 0.45, speed: 0.0045, width: 0.140, height: 0.078),
        CloudDef(x: 0.50, y: 0.49, speed: 0.0031, width: 0.110, height: 0.064),
    ]

    private let fixedStep = 1.0 / 50.0
    private var matchModel: MatchModel
    private var timer: Timer?
    private var pressedKeys: Set<UInt16>
    private var controlAssignments: [Int: ControlAssignment]
    private var simulationAccumulator: Double
    private var lastTickTime: Date?
    private var isPaused: Bool
    private let soundPlayer: CleanRoomSoundPlayer
    let planeSprites: [Int: NSImage]

    init() {
        matchModel = MatchModel()
        matchModel.combatModel.flightModel.config.gravity = 180
        matchModel.combatModel.config.bulletSpeed = 500
        matchModel.combatModel.config.fireCooldown = 0.1
        matchModel.combatModel.config.respawnDelayLower = 0.7
        matchModel.combatModel.config.respawnDelayUpper = 0.7
        matchModel.config.victoryMode = .livesElimination
        matchModel.config.minPlayersToStart = 2
        matchModel.config.timeLimit = 180

        GCController.shouldMonitorBackgroundEvents = true
        GCController.startWirelessControllerDiscovery()

        let initialAssignments: [Int: ControlAssignment] = [
            0: .keyboard(0),
            1: .keyboard(1),
            2: .outToLunch,
            3: .outToLunch
        ]

        let seats = [
            MatchSeat(playerID: 0, displayName: "Blue", isActive: initialAssignments[0]?.isActive ?? false, isReady: false),
            MatchSeat(playerID: 1, displayName: "Orange", isActive: initialAssignments[1]?.isActive ?? false, isReady: false),
            MatchSeat(playerID: 2, displayName: "Green", isActive: initialAssignments[2]?.isActive ?? false, isReady: false),
            MatchSeat(playerID: 3, displayName: "Purple", isActive: initialAssignments[3]?.isActive ?? false, isReady: false)
        ]

        let originalModel = FlightModelOriginal()
        let originalFlights = (0..<4).map { FlightModelOriginal.runwayState(playerID: $0) }
        let planes = originalFlights.enumerated().map { index, originalFlight in
            CombatPlaneState(
                playerID: index,
                flight: originalModel.toFlightState(originalFlight),
                originalFlight: originalFlight,
                phase: .runway
            )
        }

        matchState = MatchState(
            seats: seats,
            combat: CombatState(planes: planes),
            phase: .waiting,
            timeRemaining: matchModel.config.timeLimit
        )
        showingTitleScreen = true

        pressedKeys = []
        controlAssignments = initialAssignments
        simulationAccumulator = 0
        lastTickTime = nil
        isPaused = false
        soundPlayer = CleanRoomSoundPlayer()
        var sprites: [Int: NSImage] = [:]
        for playerID in 0..<4 {
            let url = shellResourceBundle?.url(forResource: "plane_\(playerID)", withExtension: "png")
                ?? shellResourceBundle?.url(forResource: "plane_\(playerID)", withExtension: "png", subdirectory: "Sprites")
            if let url, let image = NSImage(contentsOf: url), hasTransparentSpriteBackground(image) {
                sprites[playerID] = image
            }
        }
        planeSprites = sprites
    }

    func start() {
        timer?.invalidate()
        simulationAccumulator = 0
        lastTickTime = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    private func tick() {
        let now = Date()
        let elapsed = now.timeIntervalSince(lastTickTime ?? now)
        lastTickTime = now
        let dt = min(elapsed, 0.1)
        guard !isPaused else {
            soundPlayer.silenceEngines()
            return
        }

        for i in clouds.indices {
            clouds[i].x -= clouds[i].speed * dt
            if clouds[i].x < -0.15 { clouds[i].x += 1.30 }
        }
        simulationAccumulator += min(elapsed, 0.1)

        let maxStepsPerTick = 8
        var steps = 0
        while simulationAccumulator >= fixedStep && steps < maxStepsPerTick {
            stepSimulation(deltaTime: fixedStep)
            simulationAccumulator -= fixedStep
            steps += 1
        }

        if steps == maxStepsPerTick {
            simulationAccumulator = 0
        }

        soundPlayer.updateEngines(
            planes: matchState.combat.planes,
            active: !showingTitleScreen && matchState.phase == .running && !isPaused
        )

        if matchState.phase == .finished {
            soundPlayer.silenceEngines()
            timer?.invalidate()
            timer = nil
        }
    }

    private func stepSimulation(deltaTime: Double) {
        var inputs: [Int: CombatInput] = [:]
        for playerID in matchState.combat.planes.map({ $0.playerID }) {
            inputs[playerID] = keyboardInput(for: playerID)
        }

        let previousPlanes = Dictionary(uniqueKeysWithValues: matchState.combat.planes.map { ($0.playerID, $0) })
        let result = matchModel.step(state: matchState, inputs: inputs, deltaTime: deltaTime)
        playSounds(for: result, previousPlanes: previousPlanes)
        matchState = result.state
    }

    private func playSounds(for result: MatchStepResult, previousPlanes: [Int: CombatPlaneState]) {
        if result.bulletsFired > 0 {
            for _ in 0..<min(2, result.bulletsFired) {
                soundPlayer.play(.shot)
            }
        }

        if !result.hits.isEmpty {
            soundPlayer.play(.crash)
        }

        for plane in result.state.combat.planes {
            guard let previous = previousPlanes[plane.playerID] else { continue }
            let previousMode = previous.originalFlight?.mode
            let currentMode = plane.originalFlight?.mode

            if previousMode == .prelaunch, currentMode == .runway {
                soundPlayer.play(.launch)
            }
            if previous.phase != .recovery, plane.phase == .recovery {
                soundPlayer.play(.recovery)
            }
            if previous.phase == .recovery, plane.phase == .flying {
                soundPlayer.play(.engineRestart)
            }
            if previous.phase != .dead, plane.phase == .dead, result.hits.isEmpty {
                soundPlayer.play(.crash)
            }
        }

        if result.finished, result.state.winnerPlayerID != nil {
            soundPlayer.silenceEngines()
            soundPlayer.play(.cue)
        }
    }

    func toggleMute() {
        isMuted.toggle()
        soundPlayer.setMuted(isMuted)
    }

    func keyDown(with event: NSEvent) {
        if showingTitleScreen {
            if event.keyCode == DogfightKeyCode.space.rawValue
                || event.keyCode == DogfightKeyCode.returnKey.rawValue {
                showingTitleScreen = false
                soundPlayer.play(.cue)
            }
            return
        }
        if event.isARepeat && isCommandKey(event.keyCode) {
            return
        }
        if handleCommandKey(event.keyCode) {
            return
        }
        pressedKeys.insert(event.keyCode)
    }

    func keyUp(with event: NSEvent) {
        pressedKeys.remove(event.keyCode)
    }

    func releaseAllKeys() {
        pressedKeys.removeAll()
        simulationAccumulator = 0
        lastTickTime = Date()
    }

    private func keyboardInput(for playerID: Int) -> CombatInput {
        guard let assignment = controlAssignments[playerID] else {
            return CombatInput()
        }

        switch assignment {
        case .keyboard(let bindingID):
            guard let bindings = controlBindings[bindingID] else { return CombatInput() }
            return input(using: bindings)
        case .controller(let controller):
            return controllerInput(controller)
        case .outToLunch:
            return CombatInput()
        }
    }

    private func input(using bindings: PlayerBindings) -> CombatInput {
        let turnLeft = pressedKeys.hasAny(in: bindings.turnLeft)
        let turnRight = pressedKeys.hasAny(in: bindings.turnRight)
        let thrusting = pressedKeys.hasAny(in: bindings.thrust)
        let fire = pressedKeys.hasAny(in: bindings.fire)

        let turn: Double
        switch (turnLeft, turnRight) {
        case (true, false):
            turn = -1
        case (false, true):
            turn = 1
        default:
            turn = 0
        }

        return CombatInput(flight: FlightInput(turn: turn, thrusting: thrusting, firePressed: fire), fire: fire)
    }

    private func controllerInput(_ controller: GCController) -> CombatInput {
        guard GCController.controllers().contains(where: { $0 === controller }) else {
            return CombatInput()
        }

        if let gamepad = controller.extendedGamepad {
            let stickTurn = gamepad.leftThumbstick.xAxis.value
            let dpadTurn = gamepad.dpad.xAxis.value
            let turn = abs(stickTurn) > 0.15 ? stickTurn : dpadTurn
            let thrusting = gamepad.buttonA.isPressed
            let fire = gamepad.buttonB.isPressed || gamepad.rightShoulder.isPressed
            return CombatInput(
                flight: FlightInput(turn: Double(turn), thrusting: thrusting, firePressed: fire),
                fire: fire
            )
        }

        if let gamepad = controller.microGamepad {
            let fire = gamepad.buttonX.isPressed
            return CombatInput(
                flight: FlightInput(
                    turn: Double(gamepad.dpad.xAxis.value),
                    thrusting: gamepad.buttonA.isPressed,
                    firePressed: fire
                ),
                fire: fire
            )
        }

        return CombatInput()
    }

    private func isCommandKey(_ keyCode: UInt16) -> Bool {
        switch keyCode {
        case DogfightKeyCode.f1.rawValue,
             DogfightKeyCode.f2.rawValue,
             DogfightKeyCode.f3.rawValue,
             DogfightKeyCode.f4.rawValue,
             DogfightKeyCode.f5.rawValue,
             DogfightKeyCode.m.rawValue,
             DogfightKeyCode.p.rawValue,
             DogfightKeyCode.escape.rawValue:
            return true
        default:
            return false
        }
    }

    private func handleCommandKey(_ keyCode: UInt16) -> Bool {
        switch keyCode {
        case DogfightKeyCode.f1.rawValue:
            cycleSeatAssignment(0)
        case DogfightKeyCode.f2.rawValue:
            cycleSeatAssignment(1)
        case DogfightKeyCode.f3.rawValue:
            cycleSeatAssignment(2)
        case DogfightKeyCode.f4.rawValue:
            cycleSeatAssignment(3)
        case DogfightKeyCode.f5.rawValue:
            readyActiveSeats()
        case DogfightKeyCode.m.rawValue:
            cycleVictoryMode()
        case DogfightKeyCode.p.rawValue:
            isPaused.toggle()
            if isPaused {
                soundPlayer.silenceEngines()
            }
        case DogfightKeyCode.escape.rawValue:
            restart()
        default:
            return false
        }
        return true
    }

    private func cycleSeatAssignment(_ playerID: Int) {
        guard matchState.phase == .waiting,
              let index = matchState.seats.firstIndex(where: { $0.playerID == playerID }) else { return }
        let current = controlAssignments[playerID] ?? .outToLunch
        let allAssignments = (0..<4).map(ControlAssignment.keyboard)
            + GCController.controllers().map(ControlAssignment.controller)
            + [.outToLunch]
        let occupiedAssignments = Set(controlAssignments.compactMap { assignedPlayerID, assignment in
            assignedPlayerID != playerID && assignment.isActive ? assignment : nil
        })
        let availableAssignments = allAssignments.filter {
            $0 == current || !$0.isActive || !occupiedAssignments.contains($0)
        }
        let currentIndex = availableAssignments.firstIndex(of: current) ?? -1
        let next = availableAssignments[(currentIndex + 1) % availableAssignments.count]
        controlAssignments[playerID] = next
        matchState.seats[index].isActive = next.isActive
        matchState.seats[index].isReady = false
    }

    func cycleVictoryMode() {
        guard matchState.phase == .waiting else { return }
        switch selectedVictoryMode {
        case .livesElimination:
            selectedVictoryMode = .killLimit
        case .killLimit:
            selectedVictoryMode = .timeLimit
        case .timeLimit:
            selectedVictoryMode = .livesElimination
        }
    }

    func victoryModeLabel() -> String {
        switch selectedVictoryMode {
        case .livesElimination:
            return "10 LIVES (PARITY)"
        case .killLimit:
            return "10 KILLS"
        case .timeLimit:
            return "3 MIN TIME"
        }
    }

    private func readyActiveSeats() {
        guard matchState.phase == .waiting else { return }
        matchModel.config.victoryMode = selectedVictoryMode
        matchModel.config.killLimit = 10
        matchModel.config.timeLimit = 180
        matchState.timeRemaining = matchModel.config.timeLimit
        for index in matchState.seats.indices {
            matchState.seats[index].isReady = matchState.seats[index].isActive
        }
        stepSimulation(deltaTime: 0)
        soundPlayer.play(.cue)
    }

    func restart() {
        soundPlayer.silenceEngines()
        let keptMode = selectedVictoryMode
        let fresh = DogfightShellViewModel()
        matchState = fresh.matchState
        showingTitleScreen = fresh.showingTitleScreen
        selectedVictoryMode = keptMode
        matchModel = fresh.matchModel
        matchModel.config.victoryMode = keptMode
        matchState.timeRemaining = matchModel.config.timeLimit
        pressedKeys = fresh.pressedKeys
        controlAssignments = fresh.controlAssignments
        isPaused = false
        simulationAccumulator = 0
        lastTickTime = nil
        start()
    }

    func scores() -> [Int: Int] {
        Dictionary(uniqueKeysWithValues: matchState.combat.planes.map { ($0.playerID, $0.score) })
    }

    func lives() -> [Int: Int] {
        Dictionary(uniqueKeysWithValues: matchState.combat.planes.map { ($0.playerID, $0.livesRemaining) })
    }

    func bindingsSummary() -> String {
        "F1-F4 assign   M mode   F5 start   P pause   Esc restart   Cmd+Q quit"
    }

    func assignmentLabel(for playerID: Int) -> String {
        let assignment = controlAssignments[playerID] ?? .outToLunch
        guard case .controller(let controller) = assignment else { return assignment.label }
        let controllers = GCController.controllers()
        guard let index = controllers.firstIndex(where: { $0 === controller }) else {
            return "CONTROLLER DISCONNECTED"
        }
        return (controller.vendorName ?? "CONTROLLER \(index + 1)").uppercased()
    }

    func seatSummary() -> [MatchSeat] {
        matchState.seats.sorted { $0.playerID < $1.playerID }
    }

    func paused() -> Bool {
        isPaused
    }
}

struct DogfightShellView: View {
    @ObservedObject var viewModel: DogfightShellViewModel

    var body: some View {
        ZStack {
            if viewModel.showingTitleScreen {
                titleScreen
            } else {
                VStack(spacing: 0) {
                    header
                    Divider()
                    GeometryReader { proxy in
                        Canvas { context, size in
                            drawArena(in: context, size: size)
                        }
                        .background(shellBackground)
                    }
                    .overlay {
                        if viewModel.matchState.phase == .waiting {
                            setupPanel
                        } else if viewModel.matchState.phase == .running && viewModel.paused() {
                            pauseOverlay
                        } else if viewModel.matchState.phase == .finished {
                            gameOverOverlay
                        }
                    }
                    footer
                }
            }
            KeyCaptureView(viewModel: viewModel)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar {
            Button(viewModel.isMuted ? "Unmute" : "Mute") {
                viewModel.toggleMute()
            }
            Button("Restart") {
                viewModel.restart()
            }
        }
    }

    private var titleScreen: some View {
        ZStack {
            Canvas { context, size in
                let groundY = max(size.height - 48, size.height * (232.0 / 256.0))
                drawSky(in: context, size: size, groundY: groundY)
                drawTerrain(in: context, size: size, groundY: groundY)
                drawHangars(in: context, size: size, groundY: groundY)
            }

            VStack(spacing: 6) {
                Text("DOGFIGHT ARENA")
                    .font(.system(size: 72, weight: .black, design: .monospaced))
                    .foregroundStyle(Color(red: 0.24, green: 1.0, blue: 0.05))
                Text("ORIGINAL-PARITY EDITION")
                    .font(.system(size: 34, weight: .black, design: .monospaced))
                    .foregroundStyle(Color(red: 0.24, green: 1.0, blue: 0.05))

                Spacer().frame(height: 22)

                Text("INSPIRED BY DOGFIGHT SIMULATOR V1.2B")
                    .font(.system(size: 22, weight: .bold, design: .monospaced))
                    .foregroundStyle(.yellow)
                Text("ORIGINAL GAME BY DAN RHODES - 1994")
                    .font(.system(size: 28, weight: .black, design: .monospaced))
                    .foregroundStyle(Color(red: 1.0, green: 0.56, blue: 0.04))
                Text("CLEAN-ROOM REMAKE")
                    .font(.system(size: 18, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)

                Spacer().frame(height: 28)

                Text("PRESS SPACE")
                    .font(.system(size: 38, weight: .black, design: .monospaced))
                    .foregroundStyle(.yellow)
            }
            .multilineTextAlignment(.center)
            .padding(.top, 72)
            .padding(.bottom, 170)
        }
        .background(Color.black)
    }

    private var header: some View {
        HStack {
            Text("DOGFIGHT ARENA")
                .font(.system(size: 16, weight: .black, design: .monospaced))
                .foregroundStyle(.white)
            Text(viewModel.bindingsSummary())
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.72))
            Spacer()
            statusPill
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(headerBackground)
    }

    private var statusPill: some View {
        let state = viewModel.matchState
        let label: String
        switch state.phase {
        case .waiting:
            label = "Waiting"
        case .running:
            if viewModel.paused() {
                label = "Paused"
            } else if viewModel.selectedVictoryMode == .timeLimit {
                let remaining = max(0, Int(ceil(state.timeRemaining)))
                label = String(format: "Running %02d:%02d", remaining / 60, remaining % 60)
            } else {
                label = "Running"
            }
        case .finished:
            if let winner = state.winnerPlayerID {
                label = "Winner: P\(winner + 1)"
            } else {
                label = "Draw"
            }
        }

        return Text(viewModel.isMuted ? "\(label) [Muted]" : label)
            .font(.system(size: 12, weight: .bold, design: .monospaced))
            .foregroundStyle(.white)
    }

    private var footer: some View {
        GeometryReader { proxy in
            let values = viewModel.selectedVictoryMode == .livesElimination
                ? viewModel.lives()
                : viewModel.scores()
            let width = proxy.size.width
            // Recovered Amiga HUD byte offsets 0x2762, 0x276e, 0x2778, 0x2784 on 336 px wide screen.
            let hudFractions: [CGFloat] = [0.095, 0.381, 0.619, 0.905]
            ZStack(alignment: .bottomLeading) {
                ForEach(viewModel.seatSummary(), id: \.playerID) { seat in
                    let fraction = hudFractions[seat.playerID % hudFractions.count]
                    Text("\(values[seat.playerID] ?? 0)")
                        .font(.system(size: 32, weight: .black, design: .monospaced))
                        .foregroundStyle(seat.isActive ? .white : .white.opacity(0.28))
                        .position(x: width * fraction, y: 24)
                }
            }
        }
        .frame(height: 48)
        .background(Color(red: 0.46, green: 0.98, blue: 0.30))
    }

    private var pauseOverlay: some View {
        VStack(spacing: 12) {
            Text(";; PAUSED ;;")
                .font(.system(size: 36, weight: .black, design: .monospaced))
                .foregroundStyle(.yellow)
            Text("PRESS P TO RESUME   ESC TO RESTART")
                .font(.system(size: 16, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 20)
        .background(Color.black.opacity(0.84))
        .overlay(Rectangle().stroke(Color.white.opacity(0.8), lineWidth: 2))
    }

    private var gameOverOverlay: some View {
        let winner = viewModel.matchState.winnerPlayerID
        return VStack(spacing: 12) {
            Text("GAME OVER")
                .font(.system(size: 46, weight: .black, design: .monospaced))
                .foregroundStyle(.yellow)
            if let winner {
                Text("PLAYER \(winner + 1) IS THE WINNER")
                    .font(.system(size: 26, weight: .black, design: .monospaced))
                    .foregroundStyle(playerColor(for: winner))
            } else {
                Text("IT'S A DRAW")
                    .font(.system(size: 26, weight: .black, design: .monospaced))
                    .foregroundStyle(.white)
            }
            Divider().background(Color.white.opacity(0.45))
            Text("PRESS ESC TO RESTART")
                .font(.system(size: 16, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.9))
        }
        .padding(.horizontal, 34)
        .padding(.vertical, 24)
        .background(Color.black.opacity(0.86))
        .overlay(Rectangle().stroke(Color.white.opacity(0.85), lineWidth: 2))
    }

    private var setupPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("PILOT ASSIGNMENT")
                .font(.system(size: 24, weight: .black, design: .monospaced))
                .foregroundStyle(.yellow)
            ForEach(viewModel.seatSummary(), id: \.playerID) { seat in
                HStack(spacing: 12) {
                    Circle()
                        .fill(playerColor(for: seat.playerID))
                        .frame(width: 14, height: 14)
                    Text("F\(seat.playerID + 1)")
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                    Text(viewModel.assignmentLabel(for: seat.playerID))
                        .font(.system(size: 18, weight: .semibold, design: .monospaced))
                }
            }
            Divider().background(Color.white.opacity(0.45))
            HStack(spacing: 12) {
                Text("M")
                    .font(.system(size: 18, weight: .bold, design: .monospaced))
                    .foregroundStyle(.yellow)
                Button(viewModel.victoryModeLabel()) {
                    viewModel.cycleVictoryMode()
                }
                .buttonStyle(.plain)
                .font(.system(size: 18, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
            }
            Divider().background(Color.white.opacity(0.45))
            Text("F5 START")
                .font(.system(size: 22, weight: .black, design: .monospaced))
        }
        .padding(18)
        .background(Color.black.opacity(0.78))
        .foregroundStyle(.white)
        .overlay(Rectangle().stroke(Color.white.opacity(0.75), lineWidth: 2))
    }

    private var shellBackground: some View {
        LinearGradient(
            colors: [Color(red: 0.08, green: 0.10, blue: 0.14), Color(red: 0.04, green: 0.05, blue: 0.08)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private var headerBackground: some View {
        Color(red: 0.015, green: 0.025, blue: 0.055)
    }

    private func drawArena(in context: GraphicsContext, size: CGSize) {
        let state = viewModel.matchState
        let arenaBounds = Vector2(x: 1920, y: 1080)
        let groundAltitude = 90.0
        let ceilingAltitude = 990.0
        let xScale = size.width / arenaBounds.x
        let groundY = size.height - 6
        let spriteW = max(56, size.width * (19.0 / 336.0))
        let spriteH = spriteW * (54.0 / 68.0)
        let runwayCenterY = groundY - max(15, spriteH * 0.28)
        let ceilingY = size.height * (16.0 / 238.0)
        let altitudeRange = ceilingAltitude - groundAltitude
        let altitudeScale = (runwayCenterY - ceilingY) / altitudeRange

        drawSky(in: context, size: size, groundY: groundY)
        drawTerrain(in: context, size: size, groundY: groundY)
        drawHangars(in: context, size: size, groundY: groundY)

        for plane in state.combat.planes {
            let point = CGPoint(
                x: plane.flight.position.x * xScale,
                y: runwayCenterY - ((plane.flight.position.y - groundAltitude) * altitudeScale)
            )

            if plane.isAlive {
                drawPlane(
                    in: context,
                    at: point,
                    angle: plane.flight.angle,
                    playerID: plane.playerID,
                    color: playerColor(for: plane.playerID),
                    sprite: viewModel.planeSprites[plane.playerID],
                    spriteSize: CGSize(width: spriteW, height: spriteH)
                )
            } else if plane.originalFlight?.mode == .exploding {
                drawExplosion(
                    in: context,
                    at: point,
                    counter: plane.originalFlight?.counter ?? 0,
                    heading: plane.originalFlight?.heading ?? 0x7F,
                    color: playerColor(for: plane.playerID)
                )
            }
        }

        for bullet in state.combat.bullets {
            let point = CGPoint(
                x: bullet.position.x * xScale,
                y: runwayCenterY - ((bullet.position.y - groundAltitude) * altitudeScale)
            )
            let tail = CGPoint(x: point.x - CGFloat(sign(of: bullet.velocity.x)) * 14, y: point.y + CGFloat(sign(of: bullet.velocity.y)) * 4)
            var streak = Path()
            streak.move(to: tail)
            streak.addLine(to: point)
            context.stroke(streak, with: .color(.white.opacity(0.85)), lineWidth: 2)
            let bulletPath = Path(ellipseIn: CGRect(x: point.x - 2, y: point.y - 2, width: 4, height: 4))
            context.fill(bulletPath, with: .color(Color(red: 1.0, green: 0.9, blue: 0.42)))
        }

        // Clouds drawn last so they occlude planes and bullets.
        drawClouds(in: context, size: size, clouds: viewModel.clouds)
    }

    private func drawPlane(
        in context: GraphicsContext,
        at point: CGPoint,
        angle: Double,
        playerID: Int,
        color: Color,
        sprite: NSImage?,
        spriteSize: CGSize
    ) {
        if let sprite {
            let resolved = context.resolve(Image(nsImage: sprite))
            var spriteContext = context
            let facesRight = cos(angle) >= 0
            let uprightAngle = sideViewAngle(angle)
            spriteContext.concatenate(
                CGAffineTransform(translationX: point.x, y: point.y)
                    .rotated(by: CGFloat(-uprightAngle))
                    .scaledBy(x: facesRight ? -1 : 1, y: 1)
            )
            spriteContext.draw(
                resolved,
                in: CGRect(
                    x: -spriteSize.width * 0.5,
                    y: -spriteSize.height * 0.5,
                    width: spriteSize.width,
                    height: spriteSize.height
                )
            )
            return
        }

        let facesRight = cos(angle) >= 0
        let uprightAngle = sideViewAngle(angle)
        let transform = CGAffineTransform(translationX: point.x, y: point.y)
            .rotated(by: CGFloat(-uprightAngle))
            .scaledBy(x: facesRight ? 1.8 : -1.8, y: 1.8)

        var fuselage = Path()
        fuselage.move(to: CGPoint(x: 14, y: 0))
        fuselage.addLine(to: CGPoint(x: -10, y: -3))
        fuselage.addLine(to: CGPoint(x: -14, y: 0))
        fuselage.addLine(to: CGPoint(x: -10, y: 3))
        fuselage.closeSubpath()

        var upperWing = Path(CGRect(x: -7, y: -8, width: 16, height: 3))
        var lowerWing = Path(CGRect(x: -8, y: 5, width: 17, height: 3))
        var tail = Path()
        tail.move(to: CGPoint(x: -12, y: 0))
        tail.addLine(to: CGPoint(x: -18, y: -5))
        tail.addLine(to: CGPoint(x: -16, y: 0))
        tail.addLine(to: CGPoint(x: -18, y: 5))
        tail.closeSubpath()

        let struts: [CGFloat] = [-3, 5]
        for x in struts {
            var strut = Path()
            strut.move(to: CGPoint(x: x, y: -5))
            strut.addLine(to: CGPoint(x: x - 2, y: 6))
            context.stroke(strut.applying(transform), with: .color(.white), lineWidth: 1)
        }

        upperWing = upperWing.applying(transform)
        lowerWing = lowerWing.applying(transform)
        context.fill(upperWing, with: .color(color))
        context.fill(lowerWing, with: .color(color))
        context.fill(tail.applying(transform), with: .color(color))
        context.fill(fuselage.applying(transform), with: .color(color))
        context.stroke(fuselage.applying(transform), with: .color(.white), lineWidth: 1)

        let cockpit = Path(CGRect(x: 1, y: -3, width: 3, height: 3)).applying(transform)
        context.fill(cockpit, with: .color(.white))
        let propeller = Path(CGRect(x: 14, y: -5, width: 1, height: 10)).applying(transform)
        context.fill(propeller, with: .color(.white.opacity(0.85)))
    }

    private func sideViewAngle(_ angle: Double) -> Double {
        if cos(angle) >= 0 {
            return angle
        }
        return angle >= 0 ? angle - .pi : angle + .pi
    }

    private func drawExplosion(in context: GraphicsContext, at point: CGPoint, counter: Int, heading: UInt8, color: Color) {
        // Recovered Amiga crash flash colors from 0x00c4fb8e..0x00c4fb9a: $000, $fe0, $f10.
        let flashPalette: [Color] = [
            Color(red: 0xFF / 255.0, green: 0xEE / 255.0, blue: 0x00 / 255.0),
            Color(red: 0xFF / 255.0, green: 0x11 / 255.0, blue: 0x00 / 255.0),
            Color.black
        ]
        let flashIndex = ((Int(heading) >> 3) + max(0, counter)) % flashPalette.count
        let primary = flashPalette[flashIndex]
        let secondary = flashPalette[(flashIndex + 1) % flashPalette.count]
        let phase = CGFloat(max(0, min(4, counter))) / 4.0
        let radius = 18 + (1.0 - phase) * 34
        let outer = Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
        let innerRadius = max(6, radius * 0.44)
        let inner = Path(ellipseIn: CGRect(x: point.x - innerRadius, y: point.y - innerRadius, width: innerRadius * 2, height: innerRadius * 2))
        context.fill(outer, with: .color(secondary.opacity(0.68)))
        context.stroke(outer, with: .color(color.opacity(0.85)), lineWidth: 2.5)
        context.fill(inner, with: .color(primary.opacity(0.92)))
    }

    private func sign(of value: Double) -> Double {
        if value < 0 { return -1 }
        if value > 0 { return 1 }
        return 0
    }

    private func drawClouds(in context: GraphicsContext, size: CGSize, clouds: [CloudDef]) {
        for cloud in clouds {
            let cx = size.width  * cloud.x
            let cy = size.height * cloud.y
            let w  = size.width  * cloud.width
            let h  = size.height * cloud.height
            let blobs: [(dx: CGFloat, dy: CGFloat, rx: CGFloat, ry: CGFloat)] = [
                (0,          0,        w * 0.52, h),
                (-w * 0.28,  h * 0.18, w * 0.44, h * 0.80),
                ( w * 0.27,  h * 0.12, w * 0.46, h * 0.82),
            ]
            for blob in blobs {
                let rect = CGRect(
                    x: cx + blob.dx - blob.rx,
                    y: cy + blob.dy - blob.ry * 0.5,
                    width:  blob.rx * 2,
                    height: blob.ry
                )
                context.fill(Path(ellipseIn: rect), with: .color(Color(red: 0.92, green: 0.94, blue: 0.96)))
            }
        }
    }

    private func drawSky(in context: GraphicsContext, size: CGSize, groundY: CGFloat) {
        // 26 copper sky bands measured from dogfight-fsuae-cgevent-space.png.
        let bands: [Color] = [
            Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0x00 / 255.0),
            Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0x10 / 255.0),
            Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0x20 / 255.0),
            Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0x30 / 255.0),
            Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0x41 / 255.0),
            Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0x51 / 255.0),
            Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0x62 / 255.0),
            Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0x72 / 255.0),
            Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0x82 / 255.0),
            Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0x93 / 255.0),
            Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0xA3 / 255.0),
            Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0xB3 / 255.0),
            Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0xC4 / 255.0),
            Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0xD4 / 255.0),
            Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0xE4 / 255.0),
            Color(red: 0x00 / 255.0, green: 0x00 / 255.0, blue: 0xF5 / 255.0),
            Color(red: 0x03 / 255.0, green: 0x11 / 255.0, blue: 0xF5 / 255.0),
            Color(red: 0x09 / 255.0, green: 0x21 / 255.0, blue: 0xF5 / 255.0),
            Color(red: 0x12 / 255.0, green: 0x32 / 255.0, blue: 0xF5 / 255.0),
            Color(red: 0x1A / 255.0, green: 0x43 / 255.0, blue: 0xF5 / 255.0),
            Color(red: 0x22 / 255.0, green: 0x54 / 255.0, blue: 0xF6 / 255.0),
            Color(red: 0x2A / 255.0, green: 0x64 / 255.0, blue: 0xF6 / 255.0),
            Color(red: 0x33 / 255.0, green: 0x75 / 255.0, blue: 0xF6 / 255.0),
            Color(red: 0x3B / 255.0, green: 0x86 / 255.0, blue: 0xF7 / 255.0),
            Color(red: 0x43 / 255.0, green: 0x97 / 255.0, blue: 0xF7 / 255.0),
            Color(red: 0x4C / 255.0, green: 0xA7 / 255.0, blue: 0xF8 / 255.0)
        ]
        let bandHeight = groundY / CGFloat(bands.count)
        for (index, color) in bands.enumerated() {
            let rect = CGRect(x: 0, y: CGFloat(index) * bandHeight, width: size.width, height: bandHeight + 1)
            context.fill(Path(rect), with: .color(color))
        }

        // 64 deterministic stars concentrated in the upper ~23% (y = 1..58 / 256, matching 0x00c4ebdc).
        var rng: UInt32 = 0x7A6E3B91
        for _ in 0..<64 {
            rng = rng ^ (rng << 13)
            rng = rng ^ (rng >> 17)
            rng = rng ^ (rng << 5)
            let xFrac = Double(rng % 336) / 336.0
            let r = Int((rng >> 10) % 128)
            let yRow = min(58, max(1, (0x400 / (r + 16)) - 6))
            let yFrac = Double(yRow) / 256.0
            let rect = CGRect(x: size.width * xFrac, y: size.height * yFrac, width: 2, height: 2)
            context.fill(Path(rect), with: .color(.white.opacity(0.90)))
        }
    }

    private func drawHangars(in context: GraphicsContext, size: CGSize, groundY: CGFloat) {
        // Exact recovered Bitplane-5 hangar bounds (0x00c4ec3c..0x00c4ec9e): 0..16, 152..184, 320..336 of 336 px.
        let hangarSpecs: [(start: CGFloat, end: CGFloat)] = [
            (0.0 / 336.0, 16.0 / 336.0),
            (152.0 / 336.0, 184.0 / 336.0),
            (320.0 / 336.0, 336.0 / 336.0)
        ]
        let height = size.height * (16.0 / 256.0)
        for spec in hangarSpecs {
            let x = size.width * spec.start
            let width = size.width * (spec.end - spec.start)
            let wall = CGRect(x: x, y: groundY - height, width: width, height: height)
            context.fill(Path(wall), with: .color(Color(red: 0.88, green: 0.88, blue: 0.80)))

            var roof = Path()
            roof.move(to: CGPoint(x: x - 2, y: groundY - height))
            roof.addLine(to: CGPoint(x: x + width * 0.5, y: groundY - height - height * 0.35))
            roof.addLine(to: CGPoint(x: x + width + 2, y: groundY - height))
            roof.closeSubpath()
            context.fill(roof, with: .color(Color(red: 0.46, green: 0.20, blue: 0.08)))

            let door = CGRect(x: x + width * 0.32, y: groundY - height * 0.62, width: width * 0.36, height: height * 0.62)
            context.fill(Path(door), with: .color(Color(red: 0.35, green: 0.13, blue: 0.04)))
        }
    }

    private func drawTerrain(in context: GraphicsContext, size: CGSize, groundY: CGFloat) {
        var hills = Path()
        hills.move(to: CGPoint(x: 0, y: groundY))

        let hillMaxHeight = size.height * (48.0 / 256.0)
        let step: CGFloat = 18
        var x: CGFloat = 0
        while x <= size.width {
            let normalized = Double(x / size.width)
            let ridge = hillMaxHeight * (0.60 + sin(normalized * .pi * 5) * 0.25 + sin(normalized * .pi * 11) * 0.12)
            hills.addLine(to: CGPoint(x: x, y: groundY - ridge))
            x += step
        }
        hills.addLine(to: CGPoint(x: size.width, y: groundY))
        hills.closeSubpath()
        context.fill(hills, with: .color(Color(red: 0.14, green: 0.44, blue: 0.16)))

        let ground = CGRect(x: 0, y: groundY, width: size.width, height: size.height - groundY)
        context.fill(Path(ground), with: .color(Color(red: 0.46, green: 0.98, blue: 0.30)))
        context.fill(Path(CGRect(x: 0, y: groundY, width: size.width, height: 2)), with: .color(Color(red: 0.28, green: 0.82, blue: 0.16)))
    }

    private func playerColor(for playerID: Int) -> Color {
        switch playerID {
        case 0: return Color(red: 0.16, green: 0.48, blue: 0.98) // Blue
        case 1: return Color(red: 1.00, green: 0.56, blue: 0.08) // Orange
        case 2: return Color(red: 0.18, green: 0.80, blue: 0.24) // Green
        default: return Color(red: 0.68, green: 0.30, blue: 0.96) // Purple
        }
    }
}

struct KeyCaptureView: NSViewRepresentable {
    let viewModel: DogfightShellViewModel

    func makeNSView(context: Context) -> KeyCaptureNSView {
        let view = KeyCaptureNSView()
        view.viewModel = viewModel
        return view
    }

    func updateNSView(_ nsView: KeyCaptureNSView, context: Context) {
        nsView.viewModel = viewModel
        DispatchQueue.main.async {
            nsView.window?.makeFirstResponder(nsView)
        }
    }
}

private extension Set where Element == UInt16 {
    func hasAny(in values: Set<UInt16>) -> Bool {
        !isDisjoint(with: values)
    }
}

final class KeyCaptureNSView: NSView {
    weak var viewModel: DogfightShellViewModel?

    override var acceptsFirstResponder: Bool {
        true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(
            self,
            name: NSWindow.didResignKeyNotification,
            object: nil
        )

        guard let window else { return }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidResignKey),
            name: NSWindow.didResignKeyNotification,
            object: window
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidResignKey),
            name: NSWindow.willEnterFullScreenNotification,
            object: window
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidResignKey),
            name: NSWindow.didExitFullScreenNotification,
            object: window
        )
    }

    @objc private func windowDidResignKey(_ notification: Notification) {
        viewModel?.releaseAllKeys()
    }

    override func keyDown(with event: NSEvent) {
        viewModel?.keyDown(with: event)
    }

    override func keyUp(with event: NSEvent) {
        viewModel?.keyUp(with: event)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        self
    }
}
