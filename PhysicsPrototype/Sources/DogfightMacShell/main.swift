import AppKit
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
    case n = 45
    case p = 35
    case q = 12
    case r = 15
    case t = 17
    case u = 32
    case v = 9
    case w = 13
    case y = 16
    case one = 18
    case two = 19
    case three = 20
    case four = 21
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
    let action: Set<UInt16>
}

private enum ControlAssignment: Hashable {
    case keyboard(Int)
    case controller(GCController)
    case bot(BotDifficulty)
    case outToLunch

    var label: String {
        switch self {
        case .keyboard(0): return "KEYS A / D / W"
        case .keyboard(1): return "ARROWS ← / → / ↑"
        case .keyboard(2): return "KEYS J / L / I"
        case .keyboard(3): return "KEYS F / H / T"
        case .keyboard(let index): return "KEYBOARD \(index + 1)"
        case .controller: return "CONTROLLER"
        case .bot(let difficulty): return difficulty.label
        case .outToLunch: return "OUT TO LUNCH"
        }
    }

    var isActive: Bool {
        self != .outToLunch
    }

    var isBot: Bool {
        if case .bot = self { return true }
        return false
    }

    var preferenceCode: String? {
        switch self {
        case .keyboard(let index): return "kb\(index)"
        case .bot(let difficulty): return "bot_\(difficulty.rawValue)"
        case .outToLunch: return "out"
        case .controller: return nil
        }
    }

    static func fromPreferenceCode(_ code: String?) -> ControlAssignment? {
        guard let code else { return nil }
        if code == "bot" { return .bot(.normal) }
        if code.hasPrefix("bot_") {
            let raw = String(code.dropFirst(4))
            if let diff = BotDifficulty(rawValue: raw) {
                return .bot(diff)
            }
            return .bot(.normal)
        }
        if code == "out" { return .outToLunch }
        if code.hasPrefix("kb"), let idx = Int(code.dropFirst(2)), (0..<4).contains(idx) {
            return .keyboard(idx)
        }
        return nil
    }
}

private let controlBindings: [Int: PlayerBindings] = [
    0: PlayerBindings(
        turnLeft: [DogfightKeyCode.a.rawValue],
        turnRight: [DogfightKeyCode.d.rawValue],
        action: [DogfightKeyCode.w.rawValue]
    ),
    1: PlayerBindings(
        turnLeft: [DogfightKeyCode.leftArrow.rawValue],
        turnRight: [DogfightKeyCode.rightArrow.rawValue],
        action: [DogfightKeyCode.upArrow.rawValue]
    ),
    2: PlayerBindings(
        turnLeft: [DogfightKeyCode.j.rawValue],
        turnRight: [DogfightKeyCode.l.rawValue],
        action: [DogfightKeyCode.i.rawValue]
    ),
    3: PlayerBindings(
        turnLeft: [DogfightKeyCode.f.rawValue],
        turnRight: [DogfightKeyCode.h.rawValue],
        action: [DogfightKeyCode.t.rawValue]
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
    private var keyMonitor: Any?
    private var windowObservers: [NSObjectProtocol] = []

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

        let nc = NotificationCenter.default
        for name in [
            NSWindow.didResignKeyNotification,
            NSWindow.willEnterFullScreenNotification,
            NSWindow.didExitFullScreenNotification
        ] {
            let observer = nc.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.viewModel.releaseAllKeys()
                }
            }
            windowObservers.append(observer)
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self, self.window?.isKeyWindow == true else { return event }
            if event.modifierFlags.contains(.command) {
                return event
            }
            if event.type == .keyDown {
                self.viewModel.keyDown(with: event)
            } else {
                self.viewModel.keyUp(with: event)
            }
            return nil
        }

        viewModel.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        let nc = NotificationCenter.default
        for observer in windowObservers {
            nc.removeObserver(observer)
        }
        windowObservers.removeAll()
        viewModel.shutdown()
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
    @Published var selectedSkyTheme: SkyTheme = .classicCobalt
    @Published var selectedArenaTwist: ArenaTwist = .standard
    @Published var selectedArenaMap: ArenaMap = .airfield
    @Published var balloonsEnabled: Bool = false
    @Published var teamPlayEnabled: Bool = false
    @Published var sessionWins: [Int: Int] = [:]
    @Published var matchAwards: [MatchAward] = []
    @Published var connectedControllerCount: Int = GCController.controllers().count
    @Published private(set) var frameTick: UInt64 = 0
    @Published var isMuted: Bool = false
    var pulsePhase: Double = 0
    var clouds: [CloudDef] = [
        CloudDef(x: 0.12, y: 0.34, speed: 0.0028, width: 0.130, height: 0.072),
        CloudDef(x: 0.39, y: 0.39, speed: 0.0036, width: 0.150, height: 0.084),
        CloudDef(x: 0.65, y: 0.31, speed: 0.0023, width: 0.120, height: 0.068),
        CloudDef(x: 0.86, y: 0.45, speed: 0.0045, width: 0.140, height: 0.078),
        CloudDef(x: 0.50, y: 0.49, speed: 0.0031, width: 0.110, height: 0.064),
    ]

    let effects = ArenaEffectsEngine()
    let fixedStep = 1.0 / 50.0
    private(set) var previousPlanes: [Int: CombatPlaneState] = [:]
    private var matchModel: MatchModel
    private var timer: Timer?
    private var pressedKeys: Set<UInt16>
    private var controlAssignments: [Int: ControlAssignment]
    private var simulationAccumulator: Double
    private var lastTickTime: Date?
    private var isPaused: Bool
    private var matchStats: [Int: MatchPlayerStats] = [:]
    private var controllerObservers: [NSObjectProtocol] = []
    private var botPilot = BotPilot(seed: UInt64.random(in: 1...UInt64.max))
    private var simTickCount: Int = 0
    private let soundPlayer: CleanRoomSoundPlayer

    var interpolationAlpha: Double {
        guard matchState.phase == .running else { return 1.0 }
        return min(1.0, max(0.0, simulationAccumulator / fixedStep))
    }

    init() {
        let prefs = ShellPreferences.load()
        selectedVictoryMode = prefs.victoryMode
        selectedSkyTheme = prefs.skyTheme
        selectedArenaTwist = prefs.arenaTwist
        selectedArenaMap = prefs.arenaMap
        balloonsEnabled = prefs.balloonsEnabled
        teamPlayEnabled = prefs.teamPlay
        isMuted = prefs.isMuted

        matchModel = MatchModel()
        matchModel.combatModel.flightModel.config.gravity = 180
        matchModel.combatModel.config.bulletSpeed = 500
        matchModel.combatModel.config.fireCooldown = 0.1
        matchModel.combatModel.config.respawnDelayLower = 0.7
        matchModel.combatModel.config.respawnDelayUpper = 0.7
        matchModel.config.victoryMode = prefs.victoryMode
        matchModel.config.teamPlay = prefs.teamPlay
        matchModel.config.arenaMap = prefs.arenaMap
        matchModel.config.balloonsEnabled = prefs.balloonsEnabled
        matchModel.config.minPlayersToStart = 2
        matchModel.config.timeLimit = 180

        GCController.shouldMonitorBackgroundEvents = true
        GCController.startWirelessControllerDiscovery()

        var initialAssignments: [Int: ControlAssignment] = [
            0: .keyboard(0),
            1: .keyboard(1),
            2: .outToLunch,
            3: .outToLunch
        ]
        for playerID in 0..<4 {
            if let restored = ControlAssignment.fromPreferenceCode(prefs.seatKinds[playerID]) {
                initialAssignments[playerID] = restored
            }
        }
        // Prevent duplicate keyboard bindings if stored defaults collided.
        var usedKeyboards: Set<Int> = []
        for playerID in 0..<4 {
            if case .keyboard(let kb) = initialAssignments[playerID] {
                if usedKeyboards.contains(kb) {
                    initialAssignments[playerID] = .outToLunch
                } else {
                    usedKeyboards.insert(kb)
                }
            }
        }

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
        soundPlayer = CleanRoomSoundPlayer(bundle: shellResourceBundle)
        soundPlayer.setMuted(isMuted)
        observeControllers()
    }

    private func observeControllers() {
        let nc = NotificationCenter.default
        let onConnect = nc.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let controllers = GCController.controllers()
                self.connectedControllerCount = controllers.count
                for controller in controllers {
                    self.installLobbyHandlers(on: controller)
                }
            }
        }
        let onDisconnect = nc.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.connectedControllerCount = GCController.controllers().count
                self.frameTick &+= 1
            }
        }
        controllerObservers = [onConnect, onDisconnect]
        for controller in GCController.controllers() {
            installLobbyHandlers(on: controller)
        }
    }

    private func installLobbyHandlers(on controller: GCController) {
        if let pad = controller.extendedGamepad {
            let joinHandler: GCControllerButtonValueChangedHandler = { [weak self, weak controller] _, _, pressed in
                guard pressed, let controller else { return }
                MainActor.assumeIsolated {
                    self?.handleControllerActionPress(controller)
                }
            }
            pad.buttonA.pressedChangedHandler = joinHandler
            pad.buttonB.pressedChangedHandler = joinHandler
            pad.buttonMenu.pressedChangedHandler = { [weak self] _, _, pressed in
                guard pressed else { return }
                MainActor.assumeIsolated {
                    self?.handleControllerMenuPress()
                }
            }
        } else if let pad = controller.microGamepad {
            pad.buttonA.pressedChangedHandler = { [weak self, weak controller] _, _, pressed in
                guard pressed, let controller else { return }
                MainActor.assumeIsolated {
                    self?.handleControllerActionPress(controller)
                }
            }
            pad.buttonMenu.pressedChangedHandler = { [weak self] _, _, pressed in
                guard pressed else { return }
                MainActor.assumeIsolated {
                    self?.handleControllerMenuPress()
                }
            }
        }
    }

    private func handleControllerActionPress(_ controller: GCController) {
        if showingTitleScreen {
            showingTitleScreen = false
            soundPlayer.play(.cue, pan: 0)
            return
        }
        guard matchState.phase == .waiting else { return }
        if controlAssignments.values.contains(.controller(controller)) {
            return
        }
        // Claim the first OUT TO LUNCH seat, or fallback to the last seat if all are active keyboards.
        let targetID = matchState.seats
            .sorted { $0.playerID < $1.playerID }
            .first { !$0.isActive }?.playerID
            ?? matchState.seats.sorted { $0.playerID < $1.playerID }.last?.playerID
        guard let playerID = targetID,
              let index = matchState.seats.firstIndex(where: { $0.playerID == playerID }) else { return }
        controlAssignments[playerID] = .controller(controller)
        matchState.seats[index].isActive = true
        matchState.seats[index].isReady = false
        soundPlayer.play(.launch, pan: CleanRoomSoundPlayer.pan(forArenaX: Double(playerID) * 480.0 + 240.0))
        frameTick &+= 1
    }

    private func handleControllerMenuPress() {
        if showingTitleScreen {
            showingTitleScreen = false
            soundPlayer.play(.cue, pan: 0)
        } else if matchState.phase == .waiting {
            readyActiveSeats()
        } else if matchState.phase == .running {
            isPaused.toggle()
            if isPaused {
                soundPlayer.silenceEngines()
            }
        } else if matchState.phase == .finished {
            restart()
        }
    }

    func start() {
        timer?.invalidate()
        simulationAccumulator = 0
        lastTickTime = Date()
        let newTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tick()
            }
        }
        timer = newTimer
        RunLoop.main.add(newTimer, forMode: .common)
    }

    func shutdown() {
        timer?.invalidate()
        timer = nil
        let nc = NotificationCenter.default
        for observer in controllerObservers {
            nc.removeObserver(observer)
        }
        controllerObservers.removeAll()
        soundPlayer.stop()
    }

    /// Normalized live wind in -1.0 ... +1.0 (negative = blowing left, positive = blowing right).
    func currentWindNormalized() -> Double {
        guard selectedArenaTwist == .dynamicWind else {
            return -0.25
        }
        return max(-1.0, min(1.0, Double(matchState.combat.currentWindFixedPerTick) / 110.0))
    }

    func windReadout() -> String? {
        guard selectedArenaTwist == .dynamicWind else { return nil }
        let w = currentWindNormalized()
        let absW = abs(w)
        if absW < 0.14 { return "CALM" }
        let arrows = absW > 0.68 ? 3 : (absW > 0.36 ? 2 : 1)
        let glyph = w < 0 ? "◀" : "▶"
        return "WIND " + String(repeating: glyph, count: arrows)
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

        let windNorm = currentWindNormalized()
        let cloudMult = selectedSkyTheme.cloudSpeedMultiplier
        let cloudBaseSpeed = selectedArenaTwist == .dynamicWind ? (windNorm * 3.8) : -1.0
        for i in clouds.indices {
            clouds[i].x += clouds[i].speed * cloudMult * cloudBaseSpeed * dt
            if clouds[i].x < -0.15 { clouds[i].x += 1.30 }
            if clouds[i].x > 1.15 { clouds[i].x -= 1.30 }
        }
        pulsePhase += dt
        effects.step(dt: dt, theme: selectedSkyTheme, windStrength: windNorm)

        if matchState.phase == .running {
            simulationAccumulator += dt
            let maxStepsPerTick = 6
            var steps = 0
            while simulationAccumulator >= fixedStep && steps < maxStepsPerTick {
                stepSimulation(deltaTime: fixedStep)
                simulationAccumulator -= fixedStep
                steps += 1
            }
            if steps == maxStepsPerTick {
                simulationAccumulator = 0
            }
        } else {
            simulationAccumulator = 0
        }

        soundPlayer.updateEngines(
            planes: matchState.combat.planes,
            active: !showingTitleScreen && matchState.phase == .running && !isPaused
        )

        frameTick &+= 1

        if matchState.phase == .finished {
            soundPlayer.silenceEngines()
            timer?.invalidate()
            timer = nil
        }
    }

    private func savePreferences() {
        var seatKinds: [Int: String] = [:]
        for playerID in 0..<4 {
            if let code = controlAssignments[playerID]?.preferenceCode {
                seatKinds[playerID] = code
            }
        }
        ShellPreferences(
            victoryMode: selectedVictoryMode,
            skyTheme: selectedSkyTheme,
            arenaTwist: selectedArenaTwist,
            arenaMap: selectedArenaMap,
            balloonsEnabled: balloonsEnabled,
            teamPlay: teamPlayEnabled,
            isMuted: isMuted,
            seatKinds: seatKinds
        ).save()
    }

    private func stepSimulation(deltaTime: Double) {
        simTickCount += 1
        var inputs: [Int: CombatInput] = [:]
        for playerID in matchState.combat.planes.map({ $0.playerID }) {
            inputs[playerID] = keyboardInput(for: playerID)
        }

        let prevSnapshot = Dictionary(uniqueKeysWithValues: matchState.combat.planes.map { ($0.playerID, $0) })
        previousPlanes = prevSnapshot
        let previousBulletCount = matchState.combat.bullets.count
        let result = matchModel.step(state: matchState, inputs: inputs, deltaTime: deltaTime)
        updateStatsAndEffects(for: result, previousPlanes: prevSnapshot, previousBulletCount: previousBulletCount)
        playSounds(for: result, previousPlanes: prevSnapshot)
        matchState = result.state
    }

    private func updateStatsAndEffects(
        for result: MatchStepResult,
        previousPlanes: [Int: CombatPlaneState],
        previousBulletCount: Int
    ) {
        let activeIDs = Set(result.state.seats.filter(\.isActive).map(\.playerID))

        // Muzzle flashes & shot stats for newly spawned bullets.
        if result.bulletsFired > 0 {
            let newBullets = result.state.combat.bullets.suffix(result.bulletsFired)
            for bullet in newBullets {
                var stats = matchStats[bullet.ownerID] ?? MatchPlayerStats()
                stats.shotsFired += 1
                matchStats[bullet.ownerID] = stats
                effects.emitMuzzleFlash(at: bullet.position, velocity: bullet.velocity)
            }
        }
        _ = previousBulletCount

        // Hit stats: bullet kills vs mid-air collisions.
        for hit in result.hits {
            let prevShooterScore = previousPlanes[hit.shooterID]?.score ?? 0
            let nextShooterScore = result.state.combat.planes.first { $0.playerID == hit.shooterID }?.score ?? 0
            if nextShooterScore > prevShooterScore {
                var stats = matchStats[hit.shooterID] ?? MatchPlayerStats()
                stats.bulletKills += 1
                matchStats[hit.shooterID] = stats
            } else {
                var stats = matchStats[hit.targetID] ?? MatchPlayerStats()
                stats.midAirCollisions += 1
                matchStats[hit.targetID] = stats
            }
        }

        let isMidAirTick = !result.hits.isEmpty && result.hits.allSatisfy { hit in
            let prevScore = previousPlanes[hit.shooterID]?.score ?? 0
            let nextScore = result.state.combat.planes.first { $0.playerID == hit.shooterID }?.score ?? 0
            return nextScore == prevScore
        }

        for plane in result.state.combat.planes {
            guard let previous = previousPlanes[plane.playerID] else { continue }
            if previous.phase != .recovery && plane.phase == .recovery {
                var stats = matchStats[plane.playerID] ?? MatchPlayerStats()
                stats.stalls += 1
                matchStats[plane.playerID] = stats
                effects.emitStallPuff(at: plane.flight.position, velocity: plane.flight.velocity)
            }
            if previous.phase != .dead && plane.phase == .dead {
                if result.hits.isEmpty {
                    var stats = matchStats[plane.playerID] ?? MatchPlayerStats()
                    stats.environmentCrashes += 1
                    matchStats[plane.playerID] = stats
                }
                effects.emitExplosion(
                    at: plane.flight.position,
                    color: playerColorSwiftUI(for: plane.playerID),
                    heavy: isMidAirTick
                )
            }

            effects.emitFlightTrails(for: plane)

            // Cloud exit wake check in normalized screen space.
            let wasInCloud = effects.cloudOccupancy[plane.playerID] ?? false
            let isInCloud = plane.isAlive && (plane.phase == .flying || plane.phase == .recovery) && isPlaneInsideAnyCloud(plane.flight.position)
            effects.cloudOccupancy[plane.playerID] = isInCloud
            if wasInCloud && !isInCloud && plane.isAlive {
                effects.emitCloudWake(at: plane.flight.position, velocity: plane.flight.velocity)
            }
        }

        for pop in result.balloonPops {
            let popColor = pop.isZeppelin
                ? Color(red: 0.85, green: 0.88, blue: 0.94)
                : Color(red: 0.92, green: 0.28, blue: 0.18)
            effects.emitExplosion(at: pop.position, color: popColor, heavy: pop.isZeppelin)
            if pop.shooterID != nil && pop.points > 0 {
                let text = pop.isZeppelin ? "+\(pop.points) ZEP" : "+\(pop.points)"
                effects.emitCallout(at: pop.position, text: text, color: pop.isZeppelin ? Color(red: 1.0, green: 0.88, blue: 0.30) : .white)
            }
        }
        for hitPos in result.balloonArmorHits {
            effects.emitMuzzleFlash(at: hitPos, velocity: Vector2(x: 0, y: 80))
        }
        for awardedID in result.extraLivesAwarded {
            if let plane = result.state.combat.planes.first(where: { $0.playerID == awardedID }) {
                effects.emitCallout(
                    at: plane.flight.position,
                    text: "+1 LIFE!",
                    color: Color(red: 0.46, green: 1.0, blue: 0.35)
                )
            }
        }

        if result.finished {
            if let winTeam = result.state.winnerTeamID {
                for seat in result.state.seats where seat.isActive && MatchModel.teamID(for: seat.playerID) == winTeam {
                    sessionWins[seat.playerID, default: 0] += 1
                }
            } else if let winner = result.state.winnerPlayerID {
                sessionWins[winner, default: 0] += 1
            }
            matchAwards = MatchModel.computeAwards(stats: matchStats, activePlayerIDs: activeIDs)
        }
    }

    private func isPlaneInsideAnyCloud(_ pos: Vector2) -> Bool {
        let nx = pos.x / 1920.0
        let ny = 0.88 - ((pos.y - 90.0) / 900.0) * 0.81
        return clouds.contains { cloud in
            abs(nx - cloud.x) <= cloud.width * 0.62 && abs(ny - cloud.y) <= cloud.height * 0.60
        }
    }

    private func playerColorSwiftUI(for playerID: Int) -> Color {
        switch playerID {
        case 0: return Color(red: 0.16, green: 0.48, blue: 0.98)
        case 1: return Color(red: 1.00, green: 0.56, blue: 0.08)
        case 2: return Color(red: 0.18, green: 0.80, blue: 0.24)
        default: return Color(red: 0.68, green: 0.30, blue: 0.96)
        }
    }

    private func playSounds(for result: MatchStepResult, previousPlanes: [Int: CombatPlaneState]) {
        if result.bulletsFired > 0 {
            let newBullets = result.state.combat.bullets.suffix(result.bulletsFired)
            for bullet in newBullets.prefix(2) {
                soundPlayer.play(.shot, pan: CleanRoomSoundPlayer.pan(forArenaX: bullet.position.x))
            }
        }

        if !result.hits.isEmpty {
            let allMutual = result.hits.allSatisfy { hit in
                let prevScore = previousPlanes[hit.shooterID]?.score ?? 0
                let nextScore = result.state.combat.planes.first { $0.playerID == hit.shooterID }?.score ?? 0
                return nextScore == prevScore
            }
            let hitX = result.state.combat.planes.first { $0.playerID == result.hits[0].targetID }?.flight.position.x ?? 960
            let pan = CleanRoomSoundPlayer.pan(forArenaX: hitX)
            soundPlayer.play(allMutual ? .midAirCrunch : .crash, pan: pan)
        }

        let originalModel = matchModel.combatModel.originalFlightModel
        for plane in result.state.combat.planes {
            guard let previous = previousPlanes[plane.playerID] else { continue }
            let previousMode = previous.originalFlight?.mode
            let currentMode = plane.originalFlight?.mode
            let pan = CleanRoomSoundPlayer.pan(forArenaX: plane.flight.position.x)

            if previousMode == .prelaunch, currentMode == .runway {
                soundPlayer.play(.launch, pan: pan)
            }
            if previous.phase != .recovery, plane.phase == .recovery {
                soundPlayer.play(.recovery, pan: pan)
            }
            if previous.phase == .recovery, plane.phase == .flying {
                soundPlayer.play(.engineRestart, pan: pan)
            }
            if previous.phase != .dead, plane.phase == .dead, result.hits.isEmpty {
                let hitHangar = previous.originalFlight.map { originalModel.overlapsHangar($0) } ?? false
                soundPlayer.play(hitHangar ? .hangarClang : .crash, pan: pan)
            }
            if selectedVictoryMode == .livesElimination,
               selectedArenaTwist != .suddenDeath,
               previous.livesRemaining > 1,
               plane.livesRemaining == 1 {
                soundPlayer.play(.lastLife, pan: pan)
            }
        }

        for pop in result.balloonPops {
            let pan = CleanRoomSoundPlayer.pan(forArenaX: pop.position.x)
            soundPlayer.play(pop.isZeppelin ? .midAirCrunch : .crash, pan: pan)
        }
        for hitPos in result.balloonArmorHits {
            soundPlayer.play(.hangarClang, pan: CleanRoomSoundPlayer.pan(forArenaX: hitPos.x))
        }
        for awardedID in result.extraLivesAwarded {
            let x = result.state.combat.planes.first(where: { $0.playerID == awardedID })?.flight.position.x ?? 960
            soundPlayer.play(.engineRestart, pan: CleanRoomSoundPlayer.pan(forArenaX: x))
        }

        if result.finished, result.state.winnerPlayerID != nil {
            soundPlayer.silenceEngines()
            soundPlayer.play(.cue, pan: 0)
        }
    }

    func toggleMute() {
        isMuted.toggle()
        soundPlayer.setMuted(isMuted)
        savePreferences()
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
        case .bot(let difficulty):
            return botPilot.decideInput(
                for: playerID,
                state: matchState.combat,
                teamPlay: teamPlayEnabled,
                difficulty: difficulty,
                tick: simTickCount
            )
        case .outToLunch:
            return CombatInput()
        }
    }

    private func input(using bindings: PlayerBindings) -> CombatInput {
        let turnLeft = pressedKeys.hasAny(in: bindings.turnLeft)
        let turnRight = pressedKeys.hasAny(in: bindings.turnRight)
        let action = pressedKeys.hasAny(in: bindings.action)

        let turn: Double
        switch (turnLeft, turnRight) {
        case (true, false):
            turn = -1
        case (false, true):
            turn = 1
        default:
            turn = 0
        }

        return CombatInput(flight: FlightInput(turn: turn, thrusting: action, firePressed: action), fire: action)
    }

    private func controllerInput(_ controller: GCController) -> CombatInput {
        guard GCController.controllers().contains(where: { $0 === controller }) else {
            return CombatInput()
        }

        if let gamepad = controller.extendedGamepad {
            let stickTurn = gamepad.leftThumbstick.xAxis.value
            let dpadTurn = gamepad.dpad.xAxis.value
            let turn = abs(stickTurn) > 0.15 ? stickTurn : dpadTurn
            let action = gamepad.buttonA.isPressed
                || gamepad.buttonB.isPressed
                || gamepad.buttonX.isPressed
                || gamepad.rightShoulder.isPressed
                || gamepad.rightTrigger.isPressed
            return CombatInput(
                flight: FlightInput(turn: Double(turn), thrusting: action, firePressed: action),
                fire: action
            )
        }

        if let gamepad = controller.microGamepad {
            let action = gamepad.buttonA.isPressed || gamepad.buttonX.isPressed
            return CombatInput(
                flight: FlightInput(
                    turn: Double(gamepad.dpad.xAxis.value),
                    thrusting: action,
                    firePressed: action
                ),
                fire: action
            )
        }

        return CombatInput()
    }

    private func isCommandKey(_ keyCode: UInt16) -> Bool {
        if matchState.phase == .waiting {
            switch keyCode {
            case DogfightKeyCode.one.rawValue,
                 DogfightKeyCode.two.rawValue,
                 DogfightKeyCode.three.rawValue,
                 DogfightKeyCode.four.rawValue,
                 DogfightKeyCode.b.rawValue,
                 DogfightKeyCode.g.rawValue,
                 DogfightKeyCode.t.rawValue,
                 DogfightKeyCode.space.rawValue,
                 DogfightKeyCode.returnKey.rawValue:
                return true
            default:
                break
            }
        }
        switch keyCode {
        case DogfightKeyCode.f1.rawValue,
             DogfightKeyCode.f2.rawValue,
             DogfightKeyCode.f3.rawValue,
             DogfightKeyCode.f4.rawValue,
             DogfightKeyCode.f5.rawValue,
             DogfightKeyCode.m.rawValue,
             DogfightKeyCode.n.rawValue,
             DogfightKeyCode.p.rawValue,
             DogfightKeyCode.v.rawValue,
             DogfightKeyCode.escape.rawValue:
            return true
        default:
            return false
        }
    }

    private func handleCommandKey(_ keyCode: UInt16) -> Bool {
        if matchState.phase == .waiting {
            switch keyCode {
            case DogfightKeyCode.one.rawValue:
                cycleSeatAssignment(0)
                return true
            case DogfightKeyCode.two.rawValue:
                cycleSeatAssignment(1)
                return true
            case DogfightKeyCode.three.rawValue:
                cycleSeatAssignment(2)
                return true
            case DogfightKeyCode.four.rawValue:
                cycleSeatAssignment(3)
                return true
            case DogfightKeyCode.b.rawValue:
                cycleArenaMap()
                return true
            case DogfightKeyCode.g.rawValue:
                toggleBalloons()
                return true
            case DogfightKeyCode.t.rawValue:
                toggleTeamPlay()
                return true
            case DogfightKeyCode.space.rawValue,
                 DogfightKeyCode.returnKey.rawValue:
                readyActiveSeats()
                return true
            default:
                break
            }
        }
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
        case DogfightKeyCode.n.rawValue:
            cycleArenaTwist()
        case DogfightKeyCode.v.rawValue:
            cycleSkyTheme()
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

    func cycleSeatAssignment(_ playerID: Int) {
        guard matchState.phase == .waiting,
              let index = matchState.seats.firstIndex(where: { $0.playerID == playerID }) else { return }
        let current = controlAssignments[playerID] ?? .outToLunch
        let botOptions: [ControlAssignment] = BotDifficulty.allCases.map(ControlAssignment.bot)
        let allAssignments = (0..<4).map(ControlAssignment.keyboard)
            + GCController.controllers().map(ControlAssignment.controller)
            + botOptions
            + [.outToLunch]
        let occupiedAssignments = Set<ControlAssignment>(controlAssignments.compactMap { assignedPlayerID, assignment in
            guard assignedPlayerID != playerID, assignment.isActive, !assignment.isBot else { return nil }
            return assignment
        })
        let availableAssignments = allAssignments.filter {
            $0 == current || $0.isBot || !$0.isActive || !occupiedAssignments.contains($0)
        }
        let currentIndex = availableAssignments.firstIndex(of: current) ?? -1
        let next = availableAssignments[(currentIndex + 1) % availableAssignments.count]
        controlAssignments[playerID] = next
        matchState.seats[index].isActive = next.isActive
        matchState.seats[index].isReady = false
        savePreferences()
    }

    func toggleTeamPlay() {
        guard matchState.phase == .waiting else { return }
        teamPlayEnabled.toggle()
        savePreferences()
    }

    func toggleBalloons() {
        guard matchState.phase == .waiting else { return }
        balloonsEnabled.toggle()
        savePreferences()
    }

    func botDifficulty(for playerID: Int) -> BotDifficulty? {
        if case .bot(let diff) = controlAssignments[playerID] {
            return diff
        }
        return nil
    }

    func isBotSeat(_ playerID: Int) -> Bool {
        botDifficulty(for: playerID) != nil
    }

    func canStartMatch() -> Bool {
        let active = matchState.seats.filter(\.isActive)
        if teamPlayEnabled {
            let hasTeam0 = active.contains { MatchModel.teamID(for: $0.playerID) == 0 }
            let hasTeam1 = active.contains { MatchModel.teamID(for: $0.playerID) == 1 }
            return hasTeam0 && hasTeam1
        }
        return active.count >= 2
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
        savePreferences()
    }

    func cycleSkyTheme() {
        let all = SkyTheme.allCases
        guard let idx = all.firstIndex(of: selectedSkyTheme) else { return }
        selectedSkyTheme = all[(idx + 1) % all.count]
        savePreferences()
    }

    func cycleArenaTwist() {
        guard matchState.phase == .waiting else { return }
        let all = ArenaTwist.allCases
        guard let idx = all.firstIndex(of: selectedArenaTwist) else { return }
        selectedArenaTwist = all[(idx + 1) % all.count]
        savePreferences()
    }

    func cycleArenaMap() {
        guard matchState.phase == .waiting else { return }
        let all = ArenaMap.allCases
        guard let idx = all.firstIndex(of: selectedArenaMap) else { return }
        selectedArenaMap = all[(idx + 1) % all.count]
        savePreferences()
    }

    func victoryModeLabel() -> String {
        switch selectedVictoryMode {
        case .livesElimination:
            return selectedArenaTwist == .suddenDeath ? "1 LIFE (SUDDEN)" : "10 LIVES"
        case .killLimit:
            return "10 KILLS"
        case .timeLimit:
            return "3 MIN TIME"
        }
    }

    private func makeFreshMatchModel() -> MatchModel {
        var model = MatchModel()
        model.combatModel.flightModel.config.gravity = 180
        model.combatModel.config.bulletSpeed = 500
        model.combatModel.config.fireCooldown = 0.1
        model.combatModel.config.respawnDelayLower = 0.7
        model.combatModel.config.respawnDelayUpper = 0.7
        model.config.victoryMode = selectedVictoryMode
        model.config.teamPlay = teamPlayEnabled
        model.config.arenaMap = selectedArenaMap
        model.config.balloonsEnabled = balloonsEnabled
        model.config.minPlayersToStart = 2
        model.config.timeLimit = 180
        return model
    }

    private func makeInitialMatchState(assignments: [Int: ControlAssignment], timeLimit: Double) -> MatchState {
        let seats = [
            MatchSeat(playerID: 0, displayName: "Blue", isActive: assignments[0]?.isActive ?? false, isReady: false),
            MatchSeat(playerID: 1, displayName: "Orange", isActive: assignments[1]?.isActive ?? false, isReady: false),
            MatchSeat(playerID: 2, displayName: "Green", isActive: assignments[2]?.isActive ?? false, isReady: false),
            MatchSeat(playerID: 3, displayName: "Purple", isActive: assignments[3]?.isActive ?? false, isReady: false)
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
        return MatchState(
            seats: seats,
            combat: CombatState(planes: planes),
            phase: .waiting,
            timeRemaining: timeLimit
        )
    }

    func readyActiveSeats() {
        guard matchState.phase == .waiting, canStartMatch() else { return }
        matchStats.removeAll()
        matchAwards.removeAll()
        previousPlanes.removeAll()
        effects.reset()
        botPilot.reset(seed: UInt64.random(in: 1...UInt64.max))
        simTickCount = 0
        matchModel.config.victoryMode = selectedVictoryMode
        matchModel.config.teamPlay = teamPlayEnabled
        matchModel.config.arenaMap = selectedArenaMap
        matchModel.config.balloonsEnabled = balloonsEnabled
        matchModel.config.killLimit = 10
        matchModel.config.timeLimit = 180
        matchModel.combatModel.config.startingLives = selectedArenaTwist == .suddenDeath ? 1 : 10
        matchModel.combatModel.config.crosswindFixedPerTick = 0
        matchModel.combatModel.config.isDynamicWindEnabled = selectedArenaTwist == .dynamicWind
        matchModel.combatModel.config.teamPlay = teamPlayEnabled
        matchModel.combatModel.config.arenaMap = selectedArenaMap
        matchModel.combatModel.config.balloonsEnabled = balloonsEnabled
        matchState.timeRemaining = matchModel.config.timeLimit
        for index in matchState.seats.indices {
            matchState.seats[index].isReady = matchState.seats[index].isActive
        }
        stepSimulation(deltaTime: 0)
        soundPlayer.play(.cue, pan: 0)
    }

    func restart() {
        soundPlayer.silenceEngines()
        effects.reset()
        matchStats.removeAll()
        matchAwards.removeAll()
        previousPlanes.removeAll()
        botPilot.reset(seed: UInt64.random(in: 1...UInt64.max))
        simTickCount = 0
        matchModel = makeFreshMatchModel()
        matchState = makeInitialMatchState(assignments: controlAssignments, timeLimit: matchModel.config.timeLimit)
        showingTitleScreen = false
        pressedKeys.removeAll()
        isPaused = false
        simulationAccumulator = 0
        lastTickTime = Date()
        frameTick &+= 1
        start()
    }

    func scores() -> [Int: Int] {
        Dictionary(uniqueKeysWithValues: matchState.combat.planes.map { ($0.playerID, $0.score) })
    }

    func lives() -> [Int: Int] {
        Dictionary(uniqueKeysWithValues: matchState.combat.planes.map { ($0.playerID, $0.livesRemaining) })
    }

    func bindingsSummary() -> String {
        "1-4 seats   M mode   B map   G balloons   N rules   T teams   V sky   Space start"
    }

    func balloonPoints(for playerID: Int) -> Int {
        matchState.combat.planes.first(where: { $0.playerID == playerID })?.balloonPoints ?? 0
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
                        let _ = viewModel.frameTick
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
                Text("CLASSIC BIPLANE COMBAT")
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

                Text("PRESS SPACE OR CONTROLLER A")
                    .font(.system(size: 32, weight: .black, design: .monospaced))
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
            if let winTeam = state.winnerTeamID {
                label = "Winner: Team \(winTeam + 1)"
            } else if let winner = state.winnerPlayerID {
                label = "Winner: P\(winner + 1)"
            } else {
                label = "Draw"
            }
        }

        let base = viewModel.isMuted ? "\(label) [Muted]" : label
        let text: String
        if state.phase == .running, let wind = viewModel.windReadout() {
            text = "\(wind)   ·   \(base)"
        } else {
            text = base
        }
        return Text(text)
            .font(.system(size: 12, weight: .bold, design: .monospaced))
            .foregroundStyle(.white)
    }

    private var footer: some View {
        let _ = viewModel.frameTick
        return GeometryReader { proxy in
            let values = viewModel.selectedVictoryMode == .livesElimination
                ? viewModel.lives()
                : viewModel.scores()
            let width = proxy.size.width
            // Recovered Amiga HUD byte offsets 0x2762, 0x276e, 0x2778, 0x2784 on 336 px wide screen.
            let hudFractions: [CGFloat] = [0.095, 0.381, 0.619, 0.905]
            let pulse = (sin(viewModel.pulsePhase * 8.0) + 1.0) * 0.5
            ZStack(alignment: .bottomLeading) {
                ForEach(viewModel.seatSummary(), id: \.playerID) { seat in
                    let fraction = hudFractions[seat.playerID % hudFractions.count]
                    let val = values[seat.playerID] ?? 0
                    let isLastLife = seat.isActive
                        && viewModel.selectedVictoryMode == .livesElimination
                        && viewModel.selectedArenaTwist != .suddenDeath
                        && val == 1
                    VStack(spacing: 2) {
                        Text("\(val)")
                            .font(.system(size: 32, weight: .black, design: .monospaced))
                            .foregroundStyle(
                                isLastLife
                                    ? (pulse > 0.5 ? Color(red: 1.0, green: 0.22, blue: 0.12) : .yellow)
                                    : (seat.isActive ? .white : .white.opacity(0.28))
                            )
                        Rectangle()
                            .fill(playerColor(for: seat.playerID).opacity(seat.isActive ? 0.95 : 0.22))
                            .frame(width: 44, height: 3)
                        if seat.isActive && viewModel.balloonsEnabled {
                            let pts = viewModel.balloonPoints(for: seat.playerID)
                            HStack(spacing: 2) {
                                ForEach(0..<5, id: \.self) { i in
                                    Circle()
                                        .fill(i < pts ? Color.yellow : Color.black.opacity(0.32))
                                        .frame(width: 4, height: 4)
                                }
                            }
                        }
                        if seat.isActive && (viewModel.isBotSeat(seat.playerID) || viewModel.teamPlayEnabled) {
                            let tag: String = {
                                let parts = [
                                    viewModel.teamPlayEnabled ? "T\(MatchModel.teamID(for: seat.playerID) + 1)" : nil,
                                    viewModel.botDifficulty(for: seat.playerID)?.shortTag
                                ].compactMap { $0 }
                                return parts.joined(separator: "·")
                            }()
                            Text(tag)
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    .position(x: width * fraction, y: 24)
                }
            }
        }
        .frame(height: 48)
        .background(viewModel.selectedSkyTheme.groundColor)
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
        let winnerTeam = viewModel.matchState.winnerTeamID
        return VStack(spacing: 12) {
            Text("GAME OVER")
                .font(.system(size: 46, weight: .black, design: .monospaced))
                .foregroundStyle(.yellow)
            if let winnerTeam {
                Text("TEAM \(MatchModel.teamLabel(for: winnerTeam)) WINS")
                    .font(.system(size: 24, weight: .black, design: .monospaced))
                    .foregroundStyle(winnerTeam == 0 ? Color(red: 0.56, green: 0.96, blue: 1.0) : Color(red: 1.0, green: 0.56, blue: 0.14))
            } else if let winner {
                Text("PLAYER \(winner + 1) IS THE WINNER")
                    .font(.system(size: 26, weight: .black, design: .monospaced))
                    .foregroundStyle(playerColor(for: winner))
            } else {
                Text("IT'S A DRAW")
                    .font(.system(size: 26, weight: .black, design: .monospaced))
                    .foregroundStyle(.white)
            }
            if !viewModel.matchAwards.isEmpty {
                Divider().background(Color.white.opacity(0.45))
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(viewModel.matchAwards.enumerated()), id: \.offset) { _, award in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(playerColor(for: award.playerID))
                                .frame(width: 10, height: 10)
                            Text(award.title)
                                .font(.system(size: 14, weight: .black, design: .monospaced))
                                .foregroundStyle(.yellow)
                            Text("P\(award.playerID + 1) · \(award.detail)")
                                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white)
                        }
                    }
                }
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

    private func keycap(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .black, design: .monospaced))
            .foregroundStyle(.black)
            .frame(minWidth: 28, minHeight: 22)
            .padding(.horizontal, 5)
            .background(Color.yellow)
            .cornerRadius(4)
    }

    private var setupPanel: some View {
        let ctrlCount = viewModel.connectedControllerCount
        let canStart = viewModel.canStartMatch()
        let disabledPrompt = viewModel.teamPlayEnabled ? "NEED PILOTS ON BOTH TEAMS" : "ACTIVATE AT LEAST 2 PILOTS"
        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("PILOT ASSIGNMENT")
                    .font(.system(size: 22, weight: .black, design: .monospaced))
                    .foregroundStyle(.yellow)
                Spacer()
                Text(ctrlCount > 0 ? "\(ctrlCount) GAMEPAD\(ctrlCount == 1 ? "" : "S") · PRESS A" : "3-KEY: L / R / ACTION")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(ctrlCount > 0 ? Color(red: 0.45, green: 1.0, blue: 0.45) : .white.opacity(0.70))
            }

            VStack(alignment: .leading, spacing: 7) {
                ForEach(viewModel.seatSummary(), id: \.playerID) { seat in
                    let teamID = MatchModel.teamID(for: seat.playerID)
                    Button {
                        viewModel.cycleSeatAssignment(seat.playerID)
                    } label: {
                        HStack(spacing: 10) {
                            keycap("\(seat.playerID + 1)")
                            Circle()
                                .fill(playerColor(for: seat.playerID))
                                .frame(width: 13, height: 13)
                            Text("P\(seat.playerID + 1)")
                                .font(.system(size: 15, weight: .black, design: .monospaced))
                                .foregroundStyle(playerColor(for: seat.playerID))
                            if viewModel.teamPlayEnabled {
                                Text("[T\(teamID + 1)]")
                                    .font(.system(size: 11, weight: .black, design: .monospaced))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(teamID == 0 ? Color(red: 0.56, green: 0.96, blue: 1.0) : Color(red: 1.0, green: 0.42, blue: 0.28))
                                    .cornerRadius(3)
                            }
                            Text(viewModel.assignmentLabel(for: seat.playerID))
                                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                .foregroundStyle(seat.isActive ? .white : .white.opacity(0.45))
                            Spacer()
                            if let wins = viewModel.sessionWins[seat.playerID], wins > 0 {
                                Text("W:\(wins)")
                                    .font(.system(size: 13, weight: .black, design: .monospaced))
                                    .foregroundStyle(.yellow)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider().background(Color.white.opacity(0.35))

            VStack(alignment: .leading, spacing: 7) {
                Button {
                    viewModel.cycleVictoryMode()
                } label: {
                    HStack(spacing: 10) {
                        keycap("M")
                        Text("MODE")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.65))
                            .frame(width: 56, alignment: .leading)
                        Text(viewModel.victoryModeLabel())
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    viewModel.cycleArenaTwist()
                } label: {
                    HStack(spacing: 10) {
                        keycap("N")
                        Text("RULES")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.65))
                            .frame(width: 56, alignment: .leading)
                        Text(viewModel.selectedArenaTwist.label)
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    viewModel.toggleTeamPlay()
                } label: {
                    HStack(spacing: 10) {
                        keycap("T")
                        Text("TEAMS")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.65))
                            .frame(width: 56, alignment: .leading)
                        Text(viewModel.teamPlayEnabled ? "2V2 (BLU+GRN vs ORG+PRP)" : "FREE FOR ALL")
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundStyle(viewModel.teamPlayEnabled ? Color(red: 0.56, green: 0.96, blue: 1.0) : .white)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    viewModel.cycleArenaMap()
                } label: {
                    HStack(spacing: 10) {
                        keycap("B")
                        Text("MAP")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.65))
                            .frame(width: 56, alignment: .leading)
                        Text(viewModel.selectedArenaMap.label)
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    viewModel.toggleBalloons()
                } label: {
                    HStack(spacing: 10) {
                        keycap("G")
                        Text("BLN")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.65))
                            .frame(width: 56, alignment: .leading)
                        Text(viewModel.balloonsEnabled ? "ON (+1 LIFE / 5 PTS)" : "OFF")
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundStyle(viewModel.balloonsEnabled ? Color.yellow : .white)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    viewModel.cycleSkyTheme()
                } label: {
                    HStack(spacing: 10) {
                        keycap("V")
                        Text("SKY")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.65))
                            .frame(width: 56, alignment: .leading)
                        Text(viewModel.selectedSkyTheme.label)
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Divider().background(Color.white.opacity(0.35))

            Button {
                viewModel.readyActiveSeats()
            } label: {
                HStack {
                    Spacer()
                    Text(canStart ? "START MATCH   [SPACE]" : disabledPrompt)
                        .font(.system(size: 18, weight: .black, design: .monospaced))
                        .foregroundStyle(canStart ? .black : .white.opacity(0.5))
                    Spacer()
                }
                .padding(.vertical, 8)
                .background(canStart ? Color(red: 0.46, green: 0.98, blue: 0.30) : Color.white.opacity(0.12))
                .cornerRadius(4)
            }
            .buttonStyle(.plain)
            .disabled(!canStart)
        }
        .frame(width: 490)
        .padding(20)
        .background(Color.black.opacity(0.84))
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
        let theme = viewModel.selectedSkyTheme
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

        var ctx = context
        ctx.translateBy(x: viewModel.effects.shakeOffset.width, y: viewModel.effects.shakeOffset.height)

        drawSky(in: ctx, size: size, groundY: groundY)
        if viewModel.effects.lightningAlpha > 0.01 {
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color.white.opacity(viewModel.effects.lightningAlpha * 0.45)))
        }
        drawTerrain(in: ctx, size: size, groundY: groundY)
        drawHangars(in: ctx, size: size, groundY: groundY)

        viewModel.effects.draw(
            in: ctx,
            size: size,
            runwayCenterY: runwayCenterY,
            altitudeScale: altitudeScale,
            groundAltitude: groundAltitude,
            xScale: xScale
        )

        let alpha = viewModel.interpolationAlpha
        let fixedStep = viewModel.fixedStep

        for balloon in state.combat.balloons where balloon.isAlive {
            let backOffset = (1.0 - alpha) * fixedStep
            var bx = balloon.position.x - balloon.velocity.x * backOffset
            if bx < 0 { bx += arenaBounds.x }
            if bx > arenaBounds.x { bx -= arenaBounds.x }
            let by = balloon.position.y
            let point = CGPoint(
                x: bx * xScale,
                y: runwayCenterY - ((by - groundAltitude) * altitudeScale)
            )
            VectorBalloonRenderer.draw(
                in: ctx,
                balloon: balloon,
                at: point,
                scale: max(0.75, CGFloat(size.width / 1200.0)),
                pulsePhase: viewModel.pulsePhase
            )
        }

        for plane in state.combat.planes {
            let renderPos: Vector2
            let renderAngle: Double
            if plane.isAlive,
               let prev = viewModel.previousPlanes[plane.playerID],
               prev.isAlive,
               (prev.phase == plane.phase || (prev.phase != .runway && plane.phase != .runway)) {
                var dx = plane.flight.position.x - prev.flight.position.x
                if dx > arenaBounds.x * 0.5 { dx -= arenaBounds.x }
                if dx < -arenaBounds.x * 0.5 { dx += arenaBounds.x }
                var ix = prev.flight.position.x + dx * alpha
                if ix < 0 { ix += arenaBounds.x }
                if ix > arenaBounds.x { ix -= arenaBounds.x }
                let iy = prev.flight.position.y + (plane.flight.position.y - prev.flight.position.y) * alpha
                renderPos = Vector2(x: ix, y: iy)

                var da = plane.flight.angle - prev.flight.angle
                while da <= -.pi { da += .pi * 2 }
                while da > .pi { da -= .pi * 2 }
                renderAngle = abs(da) <= 0.65 ? prev.flight.angle + da * alpha : plane.flight.angle
            } else {
                renderPos = plane.flight.position
                renderAngle = plane.flight.angle
            }

            let point = CGPoint(
                x: renderPos.x * xScale,
                y: runwayCenterY - ((renderPos.y - groundAltitude) * altitudeScale)
            )

            if plane.isAlive {
                drawPlane(
                    in: ctx,
                    at: point,
                    angle: renderAngle,
                    playerID: plane.playerID,
                    spriteSize: CGSize(width: spriteW, height: spriteH),
                    engineRunning: plane.originalFlight?.mode == .runway || plane.originalFlight?.mode == .flight
                )
            } else if plane.originalFlight?.mode == .exploding {
                drawExplosion(
                    in: ctx,
                    at: point,
                    counter: plane.originalFlight?.counter ?? 0,
                    heading: plane.originalFlight?.heading ?? 0x7F,
                    color: playerColor(for: plane.playerID)
                )
            }
        }

        for bullet in state.combat.bullets {
            let renderBulletPos: Vector2
            if bullet.age >= fixedStep {
                let back = (1.0 - alpha) * fixedStep
                renderBulletPos = Vector2(
                    x: bullet.position.x - bullet.velocity.x * back,
                    y: bullet.position.y - bullet.velocity.y * back
                )
            } else {
                renderBulletPos = bullet.position
            }
            let point = CGPoint(
                x: renderBulletPos.x * xScale,
                y: runwayCenterY - ((renderBulletPos.y - groundAltitude) * altitudeScale)
            )
            let tailLen: CGFloat = theme.brightTracers ? 22 : 14
            let tail = CGPoint(x: point.x - CGFloat(sign(of: bullet.velocity.x)) * tailLen, y: point.y + CGFloat(sign(of: bullet.velocity.y)) * 4)
            var streak = Path()
            streak.move(to: tail)
            streak.addLine(to: point)
            let streakColor = theme.brightTracers ? Color(red: 1.0, green: 0.96, blue: 0.65) : Color.white.opacity(0.85)
            ctx.stroke(streak, with: .color(streakColor), lineWidth: theme.brightTracers ? 2.6 : 2)
            let bulletPath = Path(ellipseIn: CGRect(x: point.x - 2.2, y: point.y - 2.2, width: 4.4, height: 4.4))
            ctx.fill(bulletPath, with: .color(Color(red: 1.0, green: 0.9, blue: 0.42)))
        }

        // Wind streaks driven by live bidirectional Dynamic Wind strength and direction.
        if viewModel.selectedArenaTwist == .dynamicWind {
            let windNorm = viewModel.currentWindNormalized()
            let absWind = abs(windNorm)
            if absWind > 0.14 {
                let phase = viewModel.pulsePhase
                let streakLen = CGFloat(14.0 + absWind * 28.0)
                let dir: CGFloat = windNorm < 0 ? -1 : 1
                for i in 0..<12 {
                    let speed = (0.14 + absWind * 0.42) * (0.8 + Double(i % 4) * 0.12)
                    let signedSpeed = windNorm < 0 ? -speed : speed
                    let rawX = (Double(i) * 0.17 + phase * signedSpeed).truncatingRemainder(dividingBy: 1.0)
                    let normX = rawX < 0 ? rawX + 1.0 : rawX
                    let y = size.height * (0.10 + Double((i * 19) % 66) / 100.0)
                    let x = size.width * normX
                    var streak = Path()
                    streak.move(to: CGPoint(x: x - dir * streakLen, y: y))
                    streak.addLine(to: CGPoint(x: x, y: y))
                    ctx.stroke(streak, with: .color(Color.white.opacity(0.08 + absWind * 0.20)), lineWidth: 1.5)
                }
            }
        }

        // Clouds drawn last so they occlude planes and bullets.
        drawClouds(in: ctx, size: size, clouds: viewModel.clouds)

        // Storm lightning briefly reveals dark silhouettes of planes hidden inside clouds.
        if viewModel.effects.lightningAlpha > 0.28 {
            for plane in state.combat.planes where plane.isAlive && (viewModel.effects.cloudOccupancy[plane.playerID] ?? false) {
                let point = CGPoint(
                    x: plane.flight.position.x * xScale,
                    y: runwayCenterY - ((plane.flight.position.y - groundAltitude) * altitudeScale)
                )
                let sil = Path(ellipseIn: CGRect(x: point.x - spriteW * 0.34, y: point.y - spriteH * 0.16, width: spriteW * 0.68, height: spriteH * 0.32))
                ctx.fill(sil, with: .color(Color.black.opacity(viewModel.effects.lightningAlpha * 0.72)))
            }
        }
    }

    private func drawPlane(
        in context: GraphicsContext,
        at point: CGPoint,
        angle: Double,
        playerID: Int,
        spriteSize: CGSize,
        engineRunning: Bool
    ) {
        VectorPlaneRenderer.draw(
            in: context,
            at: point,
            angle: angle,
            playerID: playerID,
            size: spriteSize,
            engineRunning: engineRunning,
            teamPlay: viewModel.teamPlayEnabled,
            pulsePhase: viewModel.pulsePhase
        )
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
                context.fill(Path(ellipseIn: rect), with: .color(viewModel.selectedSkyTheme.cloudColor))
            }
        }
    }

    private func drawSky(in context: GraphicsContext, size: CGSize, groundY: CGFloat) {
        let theme = viewModel.selectedSkyTheme
        let bands = theme.skyBands
        let bandHeight = groundY / CGFloat(bands.count)
        for (index, color) in bands.enumerated() {
            let rect = CGRect(x: 0, y: CGFloat(index) * bandHeight, width: size.width, height: bandHeight + 1)
            context.fill(Path(rect), with: .color(color))
        }

        // Deterministic stars concentrated in the upper ~23% (matching 0x00c4ebdc density curve).
        var rng: UInt32 = 0x7A6E3B91
        for _ in 0..<theme.starCount {
            rng = rng ^ (rng << 13)
            rng = rng ^ (rng >> 17)
            rng = rng ^ (rng << 5)
            let xFrac = Double(rng % 336) / 336.0
            let r = Int((rng >> 10) % 128)
            let yRow = min(58, max(1, (0x400 / (r + 16)) - 6))
            let yFrac = Double(yRow) / 256.0
            let rect = CGRect(x: size.width * xFrac, y: size.height * yFrac, width: 2, height: 2)
            context.fill(Path(rect), with: .color(.white.opacity(theme.starOpacity)))
        }
    }

    private func drawWindsock(in context: GraphicsContext, poleX: CGFloat, baseY: CGFloat) {
        let windNorm = viewModel.currentWindNormalized()
        let absWind = abs(windNorm)
        let poleTopY = baseY - 24
        var pole = Path()
        pole.move(to: CGPoint(x: poleX, y: baseY + 1))
        pole.addLine(to: CGPoint(x: poleX, y: poleTopY))
        context.stroke(pole, with: .color(Color.white.opacity(0.90)), lineWidth: 2)

        let dir: CGFloat = windNorm >= 0 ? 1 : -1
        let flutter = CGFloat(sin(viewModel.effects.windsockPhase) * (1.5 + absWind * 3.5))
        let length: CGFloat = 10 + CGFloat(absWind) * 20
        let maxDroop: CGFloat = 13.0 * CGFloat(1.0 - min(1.0, absWind * 1.15))
        let segCount = 4
        for seg in 0..<segCount {
            let t0 = CGFloat(seg) / CGFloat(segCount)
            let t1 = CGFloat(seg + 1) / CGFloat(segCount)
            let x0 = poleX + dir * length * t0
            let x1 = poleX + dir * length * t1
            let droop0 = maxDroop * t0 + flutter * t0
            let droop1 = maxDroop * t1 + flutter * t1
            let h0: CGFloat = 6.0 - t0 * 2.8
            let h1: CGFloat = 6.0 - t1 * 2.8
            var sock = Path()
            sock.move(to: CGPoint(x: x0, y: poleTopY + droop0))
            sock.addLine(to: CGPoint(x: x1, y: poleTopY + droop1))
            sock.addLine(to: CGPoint(x: x1, y: poleTopY + droop1 + h1))
            sock.addLine(to: CGPoint(x: x0, y: poleTopY + droop0 + h0))
            sock.closeSubpath()
            context.fill(sock, with: .color(seg % 2 == 0 ? Color(red: 1.0, green: 0.34, blue: 0.12) : .white))
        }
    }

    private func drawHangars(in context: GraphicsContext, size: CGSize, groundY: CGFloat) {
        switch viewModel.selectedArenaMap {
        case .canyon:
            drawCanyonObstacles(in: context, size: size, groundY: groundY)
            return
        case .carrier:
            // Open steel flight deck with zero blocking runway obstacles;
            // the control island is rendered in the non-colliding background layer.
            return
        case .airfield:
            break
        }

        // Exact recovered Bitplane-5 hangar bounds (0x00c4ec3c..0x00c4ec9e): 0..16, 152..184, 320..336 of 336 px.
        let hangarSpecs: [(start: CGFloat, end: CGFloat)] = [
            (0.0 / 336.0, 16.0 / 336.0),
            (152.0 / 336.0, 184.0 / 336.0),
            (320.0 / 336.0, 336.0 / 336.0)
        ]
        let theme = viewModel.selectedSkyTheme
        let height = size.height * (16.0 / 256.0)
        let wallColor: Color = switch theme {
        case .nightPatrol: Color(red: 0.38, green: 0.42, blue: 0.50)
        case .sunsetAce: Color(red: 0.86, green: 0.72, blue: 0.62)
        case .stormFront: Color(red: 0.62, green: 0.66, blue: 0.70)
        case .classicCobalt: Color(red: 0.90, green: 0.89, blue: 0.81)
        }
        let sidingShade = Color.black.opacity(theme == .nightPatrol ? 0.28 : 0.14)
        let roofColor: Color = theme == .nightPatrol
            ? Color(red: 0.28, green: 0.14, blue: 0.08)
            : Color(red: 0.54, green: 0.20, blue: 0.09)
        let roofHighlight = Color.white.opacity(theme == .nightPatrol ? 0.08 : 0.20)
        let doorColor: Color = switch theme {
        case .nightPatrol: Color(red: 1.0, green: 0.78, blue: 0.28)
        case .sunsetAce: Color(red: 0.92, green: 0.58, blue: 0.24)
        default: Color(red: 0.28, green: 0.12, blue: 0.05)
        }

        for (idx, spec) in hangarSpecs.enumerated() {
            let x = size.width * spec.start
            let width = size.width * (spec.end - spec.start)
            let wallTop = groundY - height
            let peakY = wallTop - height * 0.36

            context.fill(
                Path(CGRect(x: x - 4, y: groundY - 2, width: width + 8, height: 5)),
                with: .color(Color.black.opacity(0.28))
            )
            context.fill(
                Path(CGRect(x: x - 1, y: groundY - 4, width: width + 2, height: 4)),
                with: .color(Color(red: 0.45, green: 0.46, blue: 0.44))
            )

            let wall = CGRect(x: x, y: wallTop, width: width, height: height - 4)
            context.fill(Path(wall), with: .color(wallColor))
            var seamX = x + 6
            while seamX < x + width - 3 {
                var seam = Path()
                seam.move(to: CGPoint(x: seamX, y: wallTop + 2))
                seam.addLine(to: CGPoint(x: seamX, y: groundY - 4))
                context.stroke(seam, with: .color(sidingShade), lineWidth: 1)
                seamX += 7
            }

            var gable = Path()
            gable.move(to: CGPoint(x: x, y: wallTop + 1))
            gable.addLine(to: CGPoint(x: x + width * 0.5, y: peakY + 2))
            gable.addLine(to: CGPoint(x: x + width, y: wallTop + 1))
            gable.closeSubpath()
            context.fill(gable, with: .color(wallColor.opacity(0.92)))

            var roof = Path()
            roof.move(to: CGPoint(x: x - 5, y: wallTop + 2))
            roof.addLine(to: CGPoint(x: x + width * 0.5, y: peakY))
            roof.addLine(to: CGPoint(x: x + width + 5, y: wallTop + 2))
            roof.closeSubpath()
            context.fill(roof, with: .color(roofColor))
            var rightSlope = Path()
            rightSlope.move(to: CGPoint(x: x + width * 0.5, y: peakY))
            rightSlope.addLine(to: CGPoint(x: x + width + 5, y: wallTop + 2))
            context.stroke(rightSlope, with: .color(Color.black.opacity(0.32)), lineWidth: 2)
            var leftSlope = Path()
            leftSlope.move(to: CGPoint(x: x - 5, y: wallTop + 2))
            leftSlope.addLine(to: CGPoint(x: x + width * 0.5, y: peakY))
            context.stroke(leftSlope, with: .color(roofHighlight), lineWidth: 1.5)

            let doorW = width * 0.44
            let doorH = height * 0.60
            let doorX = x + (width - doorW) * 0.5
            let doorY = groundY - doorH
            let doorRect = CGRect(x: doorX, y: doorY, width: doorW, height: doorH)
            context.fill(Path(doorRect), with: .color(doorColor))
            context.stroke(Path(doorRect), with: .color(Color(red: 0.22, green: 0.14, blue: 0.08)), lineWidth: 1.5)
            var centerLine = Path()
            centerLine.move(to: CGPoint(x: doorRect.midX, y: doorY))
            centerLine.addLine(to: CGPoint(x: doorRect.midX, y: groundY))
            context.stroke(centerLine, with: .color(Color.black.opacity(theme.litHangars ? 0.35 : 0.45)), lineWidth: 1)

            if idx == 1 {
                let winColor = theme.litHangars
                    ? Color(red: 1.0, green: 0.85, blue: 0.38)
                    : Color(red: 0.36, green: 0.58, blue: 0.78).opacity(0.75)
                for wx in [x + width * 0.10, x + width * 0.80] {
                    let winRect = CGRect(x: wx, y: wallTop + height * 0.28, width: width * 0.10, height: height * 0.22)
                    context.fill(Path(winRect), with: .color(winColor))
                    context.stroke(Path(winRect), with: .color(Color.black.opacity(0.5)), lineWidth: 1)
                }
                drawWindsock(in: context, poleX: x + width * 0.5, baseY: peakY)
            }
        }
    }

    private func drawCanyonObstacles(in context: GraphicsContext, size: CGSize, groundY: CGFloat) {
        let darkRock = Color(red: 0.40, green: 0.20, blue: 0.12)
        let midRock = Color(red: 0.62, green: 0.33, blue: 0.18)
        let lightRock = Color(red: 0.80, green: 0.50, blue: 0.29)
        // Symmetrical 22 px-tall solid mesas matching canyonObstacleBounds (y = 216..238).
        let hMesa = size.height * (22.0 / 238.0)
        let specs: [(start: CGFloat, end: CGFloat)] = [
            (0.0 / 336.0, 12.0 / 336.0),
            (156.0 / 336.0, 180.0 / 336.0),
            (324.0 / 336.0, 336.0 / 336.0)
        ]

        for (idx, spec) in specs.enumerated() {
            let x = size.width * spec.start
            let w = size.width * (spec.end - spec.start)
            var mesa = Path()
            mesa.move(to: CGPoint(x: x - 3, y: groundY))
            mesa.addLine(to: CGPoint(x: x + 1, y: groundY - hMesa))
            mesa.addLine(to: CGPoint(x: x + w * 0.28, y: groundY - hMesa - 5))
            mesa.addLine(to: CGPoint(x: x + w * 0.72, y: groundY - hMesa - 5))
            mesa.addLine(to: CGPoint(x: x + w - 1, y: groundY - hMesa))
            mesa.addLine(to: CGPoint(x: x + w + 3, y: groundY))
            mesa.closeSubpath()
            context.fill(mesa, with: .color(midRock))
            for frac in [CGFloat(0.32), 0.66] {
                let sy = groundY - hMesa * frac
                context.fill(
                    Path(CGRect(x: x + 1, y: sy, width: w - 2, height: 4)),
                    with: .color(frac > 0.5 ? lightRock.opacity(0.68) : darkRock.opacity(0.55))
                )
            }
            context.stroke(mesa, with: .color(darkRock), lineWidth: 1.8)
            if idx == 1 {
                drawWindsock(in: context, poleX: x + w * 0.5, baseY: groundY - hMesa - 5)
            }
        }
    }

    private func drawCarrierIsland(in context: GraphicsContext, size: CGSize, groundY: CGFloat) {
        // Non-colliding background superstructure behind the wide-open flight deck.
        let ix = size.width * (150.0 / 336.0)
        let iw = size.width * (36.0 / 336.0)
        let ih = size.height * (38.0 / 238.0)
        let steel = Color(red: 0.30, green: 0.38, blue: 0.48).opacity(0.70)
        let steelDark = Color(red: 0.16, green: 0.22, blue: 0.30).opacity(0.78)
        let deckLight = Color(red: 0.48, green: 0.56, blue: 0.66).opacity(0.72)

        let tower = CGRect(x: ix, y: groundY - ih, width: iw, height: ih)
        context.fill(Path(tower), with: .color(steel))
        context.stroke(Path(tower), with: .color(steelDark), lineWidth: 1.5)

        let bridge = CGRect(x: ix - 10, y: groundY - ih * 0.72, width: iw + 20, height: 14)
        context.fill(Path(bridge), with: .color(deckLight))
        context.stroke(Path(bridge), with: .color(steelDark), lineWidth: 1.2)
        let winColor = viewModel.selectedSkyTheme.litHangars
            ? Color(red: 1.0, green: 0.88, blue: 0.36).opacity(0.85)
            : Color(red: 0.22, green: 0.54, blue: 0.78).opacity(0.65)
        for j in 0..<5 {
            let wx = bridge.minX + 6 + CGFloat(j) * ((bridge.width - 18) / 4.0)
            context.fill(Path(CGRect(x: wx, y: bridge.minY + 4, width: 6, height: 5)), with: .color(winColor))
        }

        let mastX = ix + iw * 0.5
        let mastTopY = groundY - ih - 22
        var mast = Path()
        mast.move(to: CGPoint(x: mastX, y: groundY - ih))
        mast.addLine(to: CGPoint(x: mastX, y: mastTopY))
        context.stroke(mast, with: .color(steelDark), lineWidth: 2)
        let sweep = CGFloat(abs(cos(viewModel.pulsePhase * 2.4))) * 24.0 + 4.0
        context.fill(
            Path(CGRect(x: mastX - sweep * 0.5, y: mastTopY - 3, width: sweep, height: 4)),
            with: .color(Color.white.opacity(0.65))
        )
        drawWindsock(in: context, poleX: ix + iw * 0.20, baseY: groundY - ih)
    }

    private func drawTerrain(in context: GraphicsContext, size: CGSize, groundY: CGFloat) {
        let theme = viewModel.selectedSkyTheme
        switch viewModel.selectedArenaMap {
        case .airfield:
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
            context.fill(hills, with: .color(theme.hillColor))

            let ground = CGRect(x: 0, y: groundY, width: size.width, height: size.height - groundY)
            context.fill(Path(ground), with: .color(theme.groundColor))
            context.fill(Path(CGRect(x: 0, y: groundY, width: size.width, height: 2)), with: .color(theme.groundEdgeColor))

        case .canyon:
            var ridge = Path()
            ridge.move(to: CGPoint(x: 0, y: groundY))
            let maxH = size.height * (64.0 / 256.0)
            var x: CGFloat = 0
            while x <= size.width {
                let n = Double(x / size.width)
                let h = maxH * (0.48 + sin(n * .pi * 4 + 0.4) * 0.24 + cos(n * .pi * 9) * 0.14)
                ridge.addLine(to: CGPoint(x: x, y: groundY - h))
                x += 22
            }
            ridge.addLine(to: CGPoint(x: size.width, y: groundY))
            ridge.closeSubpath()
            context.fill(ridge, with: .color(Color(red: 0.36, green: 0.19, blue: 0.14).opacity(0.85)))

            let desert = CGRect(x: 0, y: groundY, width: size.width, height: size.height - groundY)
            context.fill(Path(desert), with: .color(Color(red: 0.68, green: 0.44, blue: 0.24)))
            context.fill(Path(CGRect(x: 0, y: groundY, width: size.width, height: 2)), with: .color(Color(red: 0.86, green: 0.64, blue: 0.36)))

        case .carrier:
            // Deep rolling ocean horizon behind the steel flight deck
            var waves = Path()
            waves.move(to: CGPoint(x: 0, y: size.height))
            let waveBase = groundY - 12
            var x: CGFloat = 0
            while x <= size.width {
                let wy = waveBase + CGFloat(sin(Double(x) * 0.03 + viewModel.pulsePhase * 1.8) * 3.5)
                waves.addLine(to: CGPoint(x: x, y: wy))
                x += 16
            }
            waves.addLine(to: CGPoint(x: size.width, y: size.height))
            waves.closeSubpath()
            context.fill(waves, with: .color(Color(red: 0.05, green: 0.26, blue: 0.48)))

            // Draw control island in the non-colliding background behind planes.
            drawCarrierIsland(in: context, size: size, groundY: groundY)

            let deck = CGRect(x: 0, y: groundY, width: size.width, height: size.height - groundY)
            context.fill(Path(deck), with: .color(Color(red: 0.24, green: 0.27, blue: 0.31)))
            context.fill(Path(CGRect(x: 0, y: groundY, width: size.width, height: 2)), with: .color(Color(red: 0.88, green: 0.72, blue: 0.18)))
            var dashX: CGFloat = 20
            while dashX < size.width - 20 {
                context.fill(
                    Path(CGRect(x: dashX, y: groundY + 3, width: 28, height: 2)),
                    with: .color(Color.white.opacity(0.65))
                )
                dashX += 58
            }
        }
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

private extension Set where Element == UInt16 {
    func hasAny(in values: Set<UInt16>) -> Bool {
        !isDisjoint(with: values)
    }
}
