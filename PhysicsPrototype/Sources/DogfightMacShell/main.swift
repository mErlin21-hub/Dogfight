import AppKit
import SwiftUI
import DogfightPhysics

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

    private let fixedStep = 1.0 / 50.0
    private var matchModel: MatchModel
    private var timer: Timer?
    private var pressedKeys: Set<UInt16>
    private var controlAssignments: [Int: ControlAssignment]
    private var simulationAccumulator: Double
    private var lastTickTime: Date?
    private var isPaused: Bool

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
        let originalFlights = [
            FlightOriginalState(x: 0x3c00, y: 0x8600, heading: 0x60, mode: .runway),
            FlightOriginalState(x: 0x5000, y: 0x8600, heading: 0x60, mode: .runway),
            FlightOriginalState(x: 0x6400, y: 0x8600, heading: 0x60, mode: .runway),
            FlightOriginalState(x: 0xa200, y: 0x8600, heading: 0x00, mode: .runway)
        ]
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

        let result = matchModel.step(state: matchState, inputs: inputs, deltaTime: deltaTime)
        matchState = result.state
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
        case DogfightKeyCode.q.rawValue:
            NSApp.terminate(nil)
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
        "F1-F4 cycle controls   F5 start   P pause   Q quit"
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

        drawClouds(in: context, size: size)
        let groundY = size.height * 0.78
        drawTerrain(in: context, size: size, groundY: groundY)
        drawRunwayBays(in: context, size: size, groundY: groundY)

        for plane in state.combat.planes {
            guard plane.isAlive else { continue }
            let point = CGPoint(
                x: plane.flight.position.x * xScale,
                y: size.height * 0.78 - ((plane.flight.position.y - groundAltitude) * altitudeScale)
            )

            drawPlane(in: context, at: point, angle: plane.flight.angle, color: playerColor(for: plane.playerID))
        }

        for bullet in state.combat.bullets {
            let point = CGPoint(
                x: bullet.position.x * xScale,
                y: size.height * 0.78 - ((bullet.position.y - groundAltitude) * altitudeScale)
            )
            let bulletPath = Path(ellipseIn: CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8))
            context.fill(bulletPath, with: .color(.white))
        }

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
        var body = Path()
        body.move(to: CGPoint(x: point.x - 18, y: point.y + 2))
        body.addLine(to: CGPoint(x: point.x + 20, y: point.y))
        body.addLine(to: CGPoint(x: point.x - 18, y: point.y - 2))
        body.closeSubpath()

        let rotated = body.applying(CGAffineTransform(translationX: point.x, y: point.y).rotated(by: CGFloat(-angle)).translatedBy(x: -point.x, y: -point.y))
        context.fill(rotated, with: .color(color))
        context.stroke(rotated, with: .color(.white.opacity(0.4)), lineWidth: 1)
    }

    private func drawClouds(in context: GraphicsContext, size: CGSize) {
        let clouds: [(CGPoint, CGFloat)] = [
            (CGPoint(x: size.width * 0.16, y: size.height * 0.18), 42),
            (CGPoint(x: size.width * 0.52, y: size.height * 0.12), 58),
            (CGPoint(x: size.width * 0.82, y: size.height * 0.22), 48)
        ]

        for (center, radius) in clouds {
            let cloud = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius * 0.45, width: radius * 2, height: radius * 0.9))
            context.fill(cloud, with: .color(.white.opacity(0.28)))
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
