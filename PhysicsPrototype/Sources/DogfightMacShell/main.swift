import AppKit
import SwiftUI
import DogfightPhysics

private enum DogfightKeyCode: UInt16 {
    case a = 0
    case b = 11
    case d = 2
    case escape = 53
    case f = 3
    case f1 = 122
    case f2 = 120
    case f3 = 99
    case f4 = 118
    case f5 = 96
    case g = 5
    case h = 4
    case i = 34
    case j = 38
    case k = 40
    case l = 37
    case p = 35
    case q = 12
    case r = 15
    case shift = 56
    case t = 17
    case u = 32
    case w = 13
    case y = 16
    case returnKey = 36
    case leftArrow = 123
    case rightArrow = 124
    case upArrow = 126
    case downArrow = 125
    case space = 49
    case x = 7
    case z = 6
}

struct PlayerBindings {
    let turnLeft: Set<UInt16>
    let turnRight: Set<UInt16>
    let thrust: Set<UInt16>
    let fire: Set<UInt16>
}

enum ControlSource: String, CaseIterable {
    case firstJoystick = "FIRST JOYSTICK"
    case secondJoystick = "SECOND JOYSTICK"
    case keysShiftZX = "KEYS <SHIFT=Z=X>"
    case cursorKeys = "CURSOR KEYS"
    case thirdJoystick = "THIRD JOYSTICK"
    case fourthJoystick = "FOURTH JOYSTICK"
    case outToLunch = "OUT TO LUNCH"

    func bindings() -> PlayerBindings {
        switch self {
        case .firstJoystick:
            return PlayerBindings(
                turnLeft: [DogfightKeyCode.a.rawValue],
                turnRight: [DogfightKeyCode.d.rawValue],
                thrust: [DogfightKeyCode.w.rawValue],
                fire: [DogfightKeyCode.space.rawValue]
            )
        case .secondJoystick:
            return PlayerBindings(
                turnLeft: [DogfightKeyCode.leftArrow.rawValue],
                turnRight: [DogfightKeyCode.rightArrow.rawValue],
                thrust: [DogfightKeyCode.upArrow.rawValue],
                fire: [DogfightKeyCode.returnKey.rawValue]
            )
        case .keysShiftZX:
            return PlayerBindings(
                turnLeft: [DogfightKeyCode.z.rawValue],
                turnRight: [DogfightKeyCode.x.rawValue],
                thrust: [DogfightKeyCode.shift.rawValue],
                fire: [DogfightKeyCode.shift.rawValue]
            )
        case .cursorKeys:
            return PlayerBindings(
                turnLeft: [DogfightKeyCode.leftArrow.rawValue],
                turnRight: [DogfightKeyCode.rightArrow.rawValue],
                thrust: [DogfightKeyCode.upArrow.rawValue],
                fire: [DogfightKeyCode.downArrow.rawValue]
            )
        case .thirdJoystick:
            return PlayerBindings(
                turnLeft: [DogfightKeyCode.j.rawValue],
                turnRight: [DogfightKeyCode.l.rawValue],
                thrust: [DogfightKeyCode.i.rawValue],
                fire: [DogfightKeyCode.u.rawValue]
            )
        case .fourthJoystick:
            return PlayerBindings(
                turnLeft: [DogfightKeyCode.f.rawValue],
                turnRight: [DogfightKeyCode.h.rawValue],
                thrust: [DogfightKeyCode.t.rawValue],
                fire: [DogfightKeyCode.y.rawValue]
            )
        case .outToLunch:
            return PlayerBindings(turnLeft: [], turnRight: [], thrust: [], fire: [])
        }
    }
}

@main
struct DogfightMacShellApp {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)

        let delegate = DogfightMacShellAppDelegate()
        app.delegate = delegate
        app.run()
    }
}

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

final class DogfightShellViewModel: ObservableObject {
    @Published var matchState: MatchState
    @Published var inSetupScreen: Bool
    @Published var setupAssignments: [ControlSource]
    @Published var isPaused: Bool

    private let fixedStep = 1.0 / 50.0
    private var matchModel: MatchModel
    private var timer: Timer?
    private var pressedKeys: Set<UInt16>
    private var simulationAccumulator: Double
    private var lastTickTime: Date?

    init() {
        var configuredMatchModel = MatchModel()
        configuredMatchModel.combatModel.flightBackend = .originalParity
        configuredMatchModel.combatModel.config.bulletSpeed = 500
        configuredMatchModel.combatModel.config.fireCooldown = 0.1
        configuredMatchModel.combatModel.config.respawnDelayLower = 0.7
        configuredMatchModel.combatModel.config.respawnDelayUpper = 0.7
        configuredMatchModel.config.victoryMode = .livesElimination
        configuredMatchModel.config.timeLimit = 180
        configuredMatchModel.config.minPlayersToStart = 2

        let seats = [
            MatchSeat(playerID: 0, displayName: "Blue", isActive: true, isReady: false),
            MatchSeat(playerID: 1, displayName: "Orange", isActive: true, isReady: false),
            MatchSeat(playerID: 2, displayName: "Green", isActive: false, isReady: false),
            MatchSeat(playerID: 3, displayName: "Purple", isActive: false, isReady: false)
        ]

        let planes = (0..<4).map { playerID in
            CombatPlaneState(playerID: playerID, flight: configuredMatchModel.combatModel.runwaySpawnFlight(for: playerID))
        }

        matchModel = configuredMatchModel
        matchState = MatchState(
            seats: seats,
            combat: CombatState(planes: planes),
            phase: .waiting,
            timeRemaining: configuredMatchModel.config.timeLimit
        )
        inSetupScreen = true
        setupAssignments = [.firstJoystick, .secondJoystick, .outToLunch, .outToLunch]
        isPaused = false

        pressedKeys = []
        simulationAccumulator = 0
        lastTickTime = nil
    }

    func start() {
        timer?.invalidate()
        simulationAccumulator = 0
        lastTickTime = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    deinit {
        timer?.invalidate()
    }

    private func tick() {
        let now = Date()
        let elapsed = now.timeIntervalSince(lastTickTime ?? now)
        lastTickTime = now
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

        if inSetupScreen {
            return
        }

        if matchState.phase == .finished {
            timer?.invalidate()
            timer = nil
        }
    }

    private func stepSimulation(deltaTime: Double) {
        guard !inSetupScreen else { return }
        guard !isPaused else { return }

        var inputs: [Int: CombatInput] = [:]
        for playerID in matchState.combat.planes.map({ $0.playerID }) {
            inputs[playerID] = keyboardInput(for: playerID)
        }

        let result = matchModel.step(state: matchState, inputs: inputs, deltaTime: deltaTime)
        matchState = result.state
    }

    @MainActor
    func keyDown(with event: NSEvent) {
        if inSetupScreen {
            handleSetupKeyDown(event.keyCode)
            return
        }

        if event.keyCode == DogfightKeyCode.p.rawValue {
            isPaused.toggle()
            return
        }
        if event.keyCode == DogfightKeyCode.q.rawValue {
            NSApp.terminate(nil)
            return
        }
        pressedKeys.insert(event.keyCode)
    }

    func keyUp(with event: NSEvent) {
        pressedKeys.remove(event.keyCode)
    }

    private func keyboardInput(for playerID: Int) -> CombatInput {
        let assignment = setupAssignments[playerID]
        let bindings = assignment.bindings()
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

    func restart() {
        let fresh = DogfightShellViewModel()
        matchState = fresh.matchState
        matchModel = fresh.matchModel
        inSetupScreen = fresh.inSetupScreen
        setupAssignments = fresh.setupAssignments
        isPaused = fresh.isPaused
        pressedKeys = fresh.pressedKeys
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
        inSetupScreen ? "F1-F4 cycle slots · F5 start · Esc quit" : "P pause · Q quit"
    }

    @MainActor
    private func handleSetupKeyDown(_ keyCode: UInt16) {
        switch keyCode {
        case DogfightKeyCode.f1.rawValue:
            cycleAssignment(slot: 0)
        case DogfightKeyCode.f2.rawValue:
            cycleAssignment(slot: 1)
        case DogfightKeyCode.f3.rawValue:
            cycleAssignment(slot: 2)
        case DogfightKeyCode.f4.rawValue:
            cycleAssignment(slot: 3)
        case DogfightKeyCode.f5.rawValue:
            startMatchFromSetup()
        case DogfightKeyCode.escape.rawValue:
            NSApp.terminate(nil)
        default:
            break
        }
    }

    private func cycleAssignment(slot: Int) {
        guard setupAssignments.indices.contains(slot) else { return }
        let all = ControlSource.allCases
        guard let currentIndex = all.firstIndex(of: setupAssignments[slot]) else { return }
        let nextIndex = (currentIndex + 1) % all.count
        setupAssignments[slot] = all[nextIndex]
    }

    private func startMatchFromSetup() {
        var seats = matchState.seats
        for i in seats.indices {
            let active = setupAssignments[i] != .outToLunch
            seats[i].isActive = active
            seats[i].isReady = active
        }
        let activeCount = seats.filter(\.isActive).count
        guard activeCount >= matchModel.config.minPlayersToStart else { return }

        matchState.seats = seats
        matchState.combat.planes = matchState.combat.planes.map { plane in
            var next = plane
            next.flight = matchModel.combatModel.runwaySpawnFlight(for: plane.playerID)
            next.isAlive = seats.first(where: { $0.playerID == plane.playerID })?.isActive ?? false
            next.respawnTimer = 0
            next.fireCooldown = 0
            return next
        }
        matchState.combat.bullets = []
        matchState.phase = .waiting
        matchState.timeRemaining = matchModel.config.timeLimit
        inSetupScreen = false
        isPaused = false
        pressedKeys.removeAll()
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
                Text("Dogfight Arena Prototype")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                Text("Side-view dogfight shell for local same-screen play")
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
        let label: String
        if viewModel.inSetupScreen {
            label = "Setup"
        } else if viewModel.isPaused {
            label = "Paused"
        } else {
            switch viewModel.matchState.phase {
            case .waiting:
            label = "Waiting"
            case .running:
            label = "Running"
            case .finished:
                if let winner = viewModel.matchState.winnerPlayerID {
                    label = "Winner: P\(winner + 1)"
                } else {
                    label = "Finished"
                }
            }
        }

        return Text(label)
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.white.opacity(0.16)))
    }

    private var footer: some View {
        HStack(spacing: 12) {
            let scores = Array(viewModel.scores().sorted(by: { $0.key < $1.key }))
            let lives = viewModel.lives()
            ForEach(scores, id: \.key) { entry in
                Text("P\(entry.key + 1): \(entry.value) K / \(lives[entry.key] ?? 0) L")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(playerColor(for: entry.key).opacity(0.22)))
            }
            Spacer()
            Text(viewModel.bindingsSummary())
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
            Text(String(format: "Time %.1f", viewModel.matchState.timeRemaining))
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .padding(16)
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
        drawTerrain(in: context, size: size, groundY: size.height * 0.78)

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

        if viewModel.inSetupScreen {
            drawSetupOverlay(in: context, size: size)
        } else if viewModel.isPaused {
            context.draw(
                Text("PAUSED")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.white),
                at: CGPoint(x: size.width * 0.5, y: size.height * 0.5),
                anchor: .center
            )
        }
    }

    private func drawSetupOverlay(in context: GraphicsContext, size: CGSize) {
        context.fill(
            Path(CGRect(x: size.width * 0.16, y: size.height * 0.12, width: size.width * 0.68, height: size.height * 0.55)),
            with: .color(Color.black.opacity(0.55))
        )

        context.draw(
            Text("SET-UP")
                .font(.system(size: 32, weight: .bold, design: .monospaced))
                .foregroundStyle(.white),
            at: CGPoint(x: size.width * 0.5, y: size.height * 0.20),
            anchor: .center
        )

        let assignments = viewModel.setupAssignments
        for (index, source) in assignments.enumerated() {
            context.draw(
                Text("F\(index + 1) PLAYER \(index + 1): \(source.rawValue)")
                    .font(.system(size: 20, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white),
                at: CGPoint(x: size.width * 0.5, y: size.height * (0.30 + Double(index) * 0.08)),
                anchor: .center
            )
        }

        context.draw(
            Text("F5 START GAME")
                .font(.system(size: 24, weight: .bold, design: .monospaced))
                .foregroundStyle(.white),
            at: CGPoint(x: size.width * 0.5, y: size.height * 0.64),
            anchor: .center
        )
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
