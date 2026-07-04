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
}

private struct PlayerBindings {
    let turnLeft: Set<UInt16>
    let turnRight: Set<UInt16>
    let thrust: Set<UInt16>
    let fire: Set<UInt16>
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

    private let fixedStep = 1.0 / 50.0
    private var matchModel: MatchModel
    private var timer: Timer?
    private var pressedKeys: Set<UInt16>
    private var simulationAccumulator: Double
    private var lastTickTime: Date?

    init() {
        matchModel = MatchModel()
        matchModel.combatModel.flightModel.config.gravity = 180
        matchModel.combatModel.config.bulletSpeed = 500
        matchModel.combatModel.config.fireCooldown = 0.1
        matchModel.combatModel.config.respawnDelayLower = 0.7
        matchModel.combatModel.config.respawnDelayUpper = 0.7
        matchModel.config.victoryMode = .livesElimination
        matchModel.config.timeLimit = 180

        let seats = [
            MatchSeat(playerID: 0, displayName: "Blue", isActive: true, isReady: true),
            MatchSeat(playerID: 1, displayName: "Orange", isActive: true, isReady: true),
            MatchSeat(playerID: 2, displayName: "Green", isActive: true, isReady: true),
            MatchSeat(playerID: 3, displayName: "Purple", isActive: true, isReady: true)
        ]

        let planes = [
            CombatPlaneState(playerID: 0, flight: FlightState(position: Vector2(x: 120, y: 280), velocity: .zero, angle: 0)),
            CombatPlaneState(playerID: 1, flight: FlightState(position: Vector2(x: 320, y: 280), velocity: .zero, angle: 0)),
            CombatPlaneState(playerID: 2, flight: FlightState(position: Vector2(x: 520, y: 280), velocity: .zero, angle: 0)),
            CombatPlaneState(playerID: 3, flight: FlightState(position: Vector2(x: 720, y: 280), velocity: .zero, angle: .pi))
        ]

        matchState = MatchState(
            seats: seats,
            combat: CombatState(planes: planes),
            phase: .waiting,
            timeRemaining: matchModel.config.timeLimit
        )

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
        pressedKeys.insert(event.keyCode)
    }

    func keyUp(with event: NSEvent) {
        pressedKeys.remove(event.keyCode)
    }

    private func keyboardInput(for playerID: Int) -> CombatInput {
        let bindings = controlBindings[playerID] ?? controlBindings[0]!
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
        "P1 WASD+Space   P2 Arrows+Return   P3 IJKL+U   P4 TFGH+Y"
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
        let state = viewModel.matchState
        let label: String
        switch state.phase {
        case .waiting:
            label = "Waiting"
        case .running:
            label = "Running"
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
