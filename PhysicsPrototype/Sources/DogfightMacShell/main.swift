import AppKit
import SwiftUI
import DogfightPhysics

private enum ShellSoundEvent: String, CaseIterable {
    case shot = "dfx_shot"
    case launch = "dfx_launch"
    case recovery = "dfx_recovery"
    case crash = "dfx_crash"
    case cue = "dfx_cue"
}

@MainActor
private final class CleanRoomSoundPlayer {
    private var sounds: [ShellSoundEvent: NSSound]

    init() {
        var loaded: [ShellSoundEvent: NSSound] = [:]
        for event in ShellSoundEvent.allCases {
            if let url = Bundle.module.url(forResource: event.rawValue, withExtension: "wav"),
               let sound = NSSound(contentsOf: url, byReference: false) {
                sound.volume = event == .cue ? 0.35 : 0.55
                loaded[event] = sound
            }
        }
        sounds = loaded
    }

    func play(_ event: ShellSoundEvent) {
        guard let sound = sounds[event] else { return }
        sound.stop()
        sound.currentTime = 0
        sound.play()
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

private enum ControlAssignment: Int, CaseIterable {
    case firstJoystick
    case secondJoystick
    case keysShiftZX
    case cursorKeys
    case thirdJoystick
    case fourthJoystick
    case outToLunch

    var label: String {
        switch self {
        case .firstJoystick: return "FIRST JOYSTICK"
        case .secondJoystick: return "SECOND JOYSTICK"
        case .keysShiftZX: return "KEYS <SHIFT=Z=X>"
        case .cursorKeys: return "CURSOR KEYS"
        case .thirdJoystick: return "THIRD JOYSTICK"
        case .fourthJoystick: return "FOURTH JOYSTICK"
        case .outToLunch: return "OUT TO LUNCH"
        }
    }

    var isActive: Bool {
        self != .outToLunch
    }

    func next() -> ControlAssignment {
        let cases = Self.allCases
        let nextIndex = (rawValue + 1) % cases.count
        return cases[nextIndex]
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
        let contentView = DogfightShellView(viewModel: viewModel)
            .frame(minWidth: 1200, minHeight: 800)

        let hostingView = NSHostingView(rootView: contentView)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Dogfight Arena Prototype"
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
}

@MainActor
final class DogfightShellViewModel: ObservableObject {
    @Published var matchState: MatchState
    @Published var clouds: [CloudDef] = [
        CloudDef(x: 0.10, y: 0.14, speed: 0.0080, width: 0.130, height: 0.048),
        CloudDef(x: 0.36, y: 0.08, speed: 0.0118, width: 0.150, height: 0.056),
        CloudDef(x: 0.58, y: 0.22, speed: 0.0065, width: 0.120, height: 0.044),
        CloudDef(x: 0.78, y: 0.11, speed: 0.0095, width: 0.140, height: 0.052),
        CloudDef(x: 0.48, y: 0.31, speed: 0.0072, width: 0.110, height: 0.040),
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

        let initialAssignments: [Int: ControlAssignment] = [
            0: .keysShiftZX,
            1: .cursorKeys,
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

        pressedKeys = []
        controlAssignments = initialAssignments
        simulationAccumulator = 0
        lastTickTime = nil
        isPaused = false
        soundPlayer = CleanRoomSoundPlayer()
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
        // Clouds drift continuously regardless of pause/match state.
        let dt = min(elapsed, 0.1)
        for i in clouds.indices {
            clouds[i].x += clouds[i].speed * dt
            if clouds[i].x > 1.15 { clouds[i].x -= 1.30 }
        }
        guard !isPaused else { return }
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

        if matchState.phase == .finished {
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
            soundPlayer.play(.shot)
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
            if previous.phase != .dead, plane.phase == .dead, result.hits.isEmpty {
                soundPlayer.play(.crash)
            }
        }
    }

    func keyDown(with event: NSEvent) {
        if handleCommandKey(event.keyCode) {
            return
        }
        pressedKeys.insert(event.keyCode)
    }

    func keyUp(with event: NSEvent) {
        pressedKeys.remove(event.keyCode)
    }

    private func keyboardInput(for playerID: Int) -> CombatInput {
        let bindings = controlBindings[playerID] ?? controlBindings[0]!
        guard controlAssignments[playerID]?.isActive ?? true else {
            return CombatInput()
        }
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
        case DogfightKeyCode.p.rawValue:
            isPaused.toggle()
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
        let next = current.next()
        controlAssignments[playerID] = next
        matchState.seats[index].isActive = next.isActive
        matchState.seats[index].isReady = false
    }

    private func readyActiveSeats() {
        guard matchState.phase == .waiting else { return }
        for index in matchState.seats.indices {
            matchState.seats[index].isReady = matchState.seats[index].isActive
        }
        stepSimulation(deltaTime: 0)
        soundPlayer.play(.cue)
    }

    func restart() {
        let fresh = DogfightShellViewModel()
        matchState = fresh.matchState
        matchModel = fresh.matchModel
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
        "F1-F4 cycle controls   F5 start   P pause   Esc restart   Cmd+Q quit"
    }

    func assignmentLabel(for playerID: Int) -> String {
        (controlAssignments[playerID] ?? .outToLunch).label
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
            VStack(spacing: 0) {
                header
                Divider()
                GeometryReader { proxy in
                    Canvas { context, size in
                        drawArena(in: context, size: size)
                    }
                    .background(shellBackground)
                }
                .overlay(alignment: .bottomLeading) {
                    footer
                }
                .overlay {
                    if viewModel.matchState.phase == .waiting {
                        setupPanel
                    }
                }
            }
            KeyCaptureView(viewModel: viewModel)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar {
            Button("Restart") {
                viewModel.restart()
            }
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Dogfight Simulator Parity Lab")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                Text(viewModel.bindingsSummary())
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            statusPill
        }
        .padding(16)
        .background(headerBackground)
    }

    private var statusPill: some View {
        let state = viewModel.matchState
        let label: String
        switch state.phase {
        case .waiting:
            label = "Waiting"
        case .running:
            label = viewModel.paused() ? "Paused" : "Running"
        case .finished:
            if let winner = state.winnerPlayerID {
                label = "Winner: P\(winner + 1)"
            } else {
                label = "Finished"
            }
        }

        return Text(label)
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.white.opacity(0.16)))
    }

    private var footer: some View {
        GeometryReader { proxy in
            let lives = viewModel.lives()
            let width = proxy.size.width
            ZStack(alignment: .bottomLeading) {
                ForEach(viewModel.seatSummary(), id: \.playerID) { seat in
                    Text("\(lives[seat.playerID] ?? 0)")
                        .font(.system(size: 38, weight: .black, design: .monospaced))
                        .foregroundStyle(seat.isActive ? .white : .white.opacity(0.28))
                        .shadow(color: playerColor(for: seat.playerID).opacity(0.8), radius: 5)
                        .position(x: width * CGFloat(Double(seat.playerID) + 0.5) / 4.0, y: 28)
                }
            }
        }
        .frame(height: 56)
        .padding(.bottom, 4)
    }

    private var setupPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(viewModel.seatSummary(), id: \.playerID) { seat in
                HStack(spacing: 12) {
                    Circle()
                        .fill(playerColor(for: seat.playerID))
                        .frame(width: 14, height: 14)
                    Text("F\(seat.playerID + 1)")
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                    Text(viewModel.assignmentLabel(for: seat.playerID))
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                }
            }
            Divider().background(Color.white.opacity(0.45))
            Text("F5 START")
                .font(.system(size: 22, weight: .black, design: .monospaced))
        }
        .padding(18)
        .background(Color.black.opacity(0.54))
        .foregroundStyle(.white)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var shellBackground: some View {
        LinearGradient(
            colors: [Color(red: 0.08, green: 0.10, blue: 0.14), Color(red: 0.04, green: 0.05, blue: 0.08)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private var headerBackground: some View {
        LinearGradient(
            colors: [Color(red: 0.12, green: 0.14, blue: 0.20), Color(red: 0.10, green: 0.12, blue: 0.16)],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private func drawArena(in context: GraphicsContext, size: CGSize) {
        let state = viewModel.matchState
        let arenaBounds = Vector2(x: 1920, y: 1080)
        let groundAltitude = viewModel.matchState.combat.planes.isEmpty ? 90.0 : 90.0
        let ceilingAltitude = 990.0
        let xScale = size.width / arenaBounds.x
        let altitudeRange = ceilingAltitude - groundAltitude
        let altitudeScale = (size.height * 0.68) / altitudeRange

        let skyGradient = Gradient(colors: [Color(red: 0.06, green: 0.10, blue: 0.22), Color(red: 0.21, green: 0.47, blue: 0.90), Color(red: 0.55, green: 0.83, blue: 1.0)])
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(skyGradient, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))

        let groundY = size.height * 0.78
        drawTerrain(in: context, size: size, groundY: groundY)
        drawRunwayBays(in: context, size: size, groundY: groundY)

        for plane in state.combat.planes {
            let point = CGPoint(
                x: plane.flight.position.x * xScale,
                y: size.height * 0.78 - ((plane.flight.position.y - groundAltitude) * altitudeScale)
            )

            if plane.isAlive {
                drawPlane(in: context, at: point, angle: plane.flight.angle, color: playerColor(for: plane.playerID))
            } else if plane.originalFlight?.mode == .exploding {
                drawExplosion(in: context, at: point, counter: plane.originalFlight?.counter ?? 0, color: playerColor(for: plane.playerID))
            }
        }

        for bullet in state.combat.bullets {
            let point = CGPoint(
                x: bullet.position.x * xScale,
                y: size.height * 0.78 - ((bullet.position.y - groundAltitude) * altitudeScale)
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

        if state.phase == .finished {
            let message = state.winnerPlayerID.map { "Winner: P\($0 + 1)" } ?? "Match Over"
            context.draw(
                Text(message)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(.white),
                at: CGPoint(x: size.width * 0.5, y: size.height * 0.5),
                anchor: .center
            )
        }
    }

    private func drawPlane(in context: GraphicsContext, at point: CGPoint, angle: Double, color: Color) {
        let transform = CGAffineTransform(translationX: point.x, y: point.y).rotated(by: CGFloat(-angle))

        var fuselage = Path()
        fuselage.move(to: CGPoint(x: 22, y: 0))
        fuselage.addLine(to: CGPoint(x: -16, y: -4))
        fuselage.addLine(to: CGPoint(x: -22, y: 0))
        fuselage.addLine(to: CGPoint(x: -16, y: 4))
        fuselage.closeSubpath()

        var upperWing = Path(roundedRect: CGRect(x: -10, y: -13, width: 24, height: 5), cornerRadius: 1.5)
        var lowerWing = Path(roundedRect: CGRect(x: -12, y: 8, width: 25, height: 5), cornerRadius: 1.5)
        var tail = Path()
        tail.move(to: CGPoint(x: -21, y: 0))
        tail.addLine(to: CGPoint(x: -30, y: -8))
        tail.addLine(to: CGPoint(x: -26, y: 0))
        tail.addLine(to: CGPoint(x: -30, y: 8))
        tail.closeSubpath()

        let struts: [CGFloat] = [-4, 7]
        for x in struts {
            var strut = Path()
            strut.move(to: CGPoint(x: x, y: -9))
            strut.addLine(to: CGPoint(x: x - 3, y: 10))
            context.stroke(strut.applying(transform), with: .color(.white.opacity(0.5)), lineWidth: 1)
        }

        upperWing = upperWing.applying(transform)
        lowerWing = lowerWing.applying(transform)
        context.fill(upperWing, with: .color(color.opacity(0.88)))
        context.fill(lowerWing, with: .color(color.opacity(0.72)))
        context.fill(tail.applying(transform), with: .color(color.opacity(0.82)))
        context.fill(fuselage.applying(transform), with: .color(color))
        context.stroke(fuselage.applying(transform), with: .color(.white.opacity(0.5)), lineWidth: 1)

        let propeller = Path(ellipseIn: CGRect(x: 21, y: -7, width: 4, height: 14)).applying(transform)
        context.stroke(propeller, with: .color(.white.opacity(0.62)), lineWidth: 1)
    }

    private func drawExplosion(in context: GraphicsContext, at point: CGPoint, counter: Int, color: Color) {
        let phase = CGFloat(max(0, min(4, counter))) / 4.0
        let radius = 18 + (1.0 - phase) * 34
        let outer = Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
        let innerRadius = max(6, radius * 0.42)
        let inner = Path(ellipseIn: CGRect(x: point.x - innerRadius, y: point.y - innerRadius, width: innerRadius * 2, height: innerRadius * 2))
        context.fill(outer, with: .color(Color(red: 1.0, green: 0.34, blue: 0.12).opacity(0.34 + Double(phase) * 0.24)))
        context.stroke(outer, with: .color(color.opacity(0.8)), lineWidth: 3)
        context.fill(inner, with: .color(Color(red: 1.0, green: 0.88, blue: 0.32).opacity(0.68)))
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
            // Three overlapping ellipses produce a bumpy cloud silhouette.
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
                context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.88)))
            }
        }
    }

    private func drawRunwayBays(in context: GraphicsContext, size: CGSize, groundY: CGFloat) {
        let bayWidth = size.width * 0.12
        let bayHeight: CGFloat = 34
        let centers = [0.08, 0.25, 0.42, 0.92].map { size.width * $0 }
        for center in centers {
            let rect = CGRect(x: center - bayWidth * 0.5, y: groundY - bayHeight + 3, width: bayWidth, height: bayHeight)
            var bay = Path()
            bay.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            bay.addLine(to: CGPoint(x: rect.minX + rect.width * 0.2, y: rect.minY))
            bay.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.2, y: rect.minY))
            bay.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            bay.closeSubpath()
            context.fill(bay, with: .color(Color.black.opacity(0.42)))
            context.stroke(bay, with: .color(Color.white.opacity(0.18)), lineWidth: 1)
        }
    }

    private func drawTerrain(in context: GraphicsContext, size: CGSize, groundY: CGFloat) {
        var terrain = Path()
        terrain.move(to: CGPoint(x: 0, y: size.height))
        terrain.addLine(to: CGPoint(x: 0, y: groundY))

        let step: CGFloat = 24
        var x: CGFloat = 0
        while x <= size.width {
            let normalized = Double(x / size.width)
            let ridge = sin(normalized * .pi * 6) * 18 + sin(normalized * .pi * 13) * 8
            terrain.addLine(to: CGPoint(x: x, y: groundY + ridge))
            x += step
        }

        terrain.addLine(to: CGPoint(x: size.width, y: size.height))
        terrain.closeSubpath()

        context.fill(terrain, with: .linearGradient(
            Gradient(colors: [Color(red: 0.16, green: 0.48, blue: 0.16), Color(red: 0.10, green: 0.30, blue: 0.10)]),
            startPoint: CGPoint(x: 0, y: groundY),
            endPoint: CGPoint(x: 0, y: size.height)
        ))
    }

    private func playerColor(for playerID: Int) -> Color {
        switch playerID {
        case 0: return Color(red: 0.25, green: 0.55, blue: 0.95)
        case 1: return Color(red: 1.0, green: 0.62, blue: 0.16)
        case 2: return Color(red: 0.35, green: 0.85, blue: 0.45)
        default: return Color(red: 0.78, green: 0.45, blue: 1.0)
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
