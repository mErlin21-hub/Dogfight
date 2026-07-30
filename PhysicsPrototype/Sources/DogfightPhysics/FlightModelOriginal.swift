import Foundation

public enum FlightOriginalMode: Int, Sendable {
    case inactive
    case prelaunch
    case runway
    case flight
    case recovery
    case exploding
}

private extension Double {
    func clamped(_ minValue: Double, _ maxValue: Double) -> Double {
        Swift.max(minValue, Swift.min(maxValue, self))
    }
}

private extension Int {
    func clamped(_ minValue: Int, _ maxValue: Int) -> Int {
        Swift.max(minValue, Swift.min(maxValue, self))
    }
}

public struct FlightOriginalInput: Equatable, Sendable {
    /// Matches recovered handler outputs: -4, 0, +4.
    public var turnControl: Int
    public var thrustPressed: Bool

    public init(turnControl: Int = 0, thrustPressed: Bool = false) {
        self.turnControl = turnControl
        self.thrustPressed = thrustPressed
    }
}

public struct FlightOriginalState: Equatable, Sendable {
    /// Fixed-point-ish world coordinates used by runtime code (+0x1c / +0x1e fields).
    public var x: Int
    public var y: Int
    /// Scalar speed (+0x20 field).
    public var speed: Int
    /// Per-tick velocity deltas (+0x22 / +0x24 fields).
    public var vx: Int
    public var vy: Int
    /// Heading byte (+0x29 field).
    public var heading: UInt8
    /// Turn control byte (+0x2a field).
    public var turnInput: Int
    /// Fire/control latch (+0x2b field).
    public var fireLatch: Bool
    /// Cooldown/counter (+0x2c field).
    public var counter: Int
    public var collisionWord: Int
    public var mode: FlightOriginalMode
    public var livesRemaining: Int

    public init(
        x: Int,
        y: Int,
        speed: Int = 0,
        vx: Int = 0,
        vy: Int = 0,
        heading: UInt8 = 0x68,
        turnInput: Int = 0,
        fireLatch: Bool = false,
        counter: Int = 0,
        collisionWord: Int = 0xFFFF,
        mode: FlightOriginalMode = .prelaunch,
        livesRemaining: Int = 10
    ) {
        self.x = x
        self.y = y
        self.speed = speed
        self.vx = vx
        self.vy = vy
        self.heading = heading
        self.turnInput = turnInput
        self.fireLatch = fireLatch
        self.counter = counter
        self.collisionWord = collisionWord
        self.mode = mode
        self.livesRemaining = livesRemaining
    }
}

public struct FlightOriginalStepResult: Equatable, Sendable {
    public var state: FlightOriginalState
    public var enteredStallRecovery: Bool
    public var enteredExplosion: Bool
    public var projectile: FlightOriginalProjectile?
}

public struct FlightOriginalProjectile: Equatable, Sendable {
    public var x: Int
    public var y: Int
    public var vx: Int
    public var vy: Int
}

public struct FlightModelOriginal: Sendable {
    public static let worldXMin = 0x3700
    public static let worldXMax = 0xD280
    public static let worldYMin = 0x1200
    public static let worldYMax = 0x8600
    public static let arenaWidth = 1920.0
    public static let arenaYMin = 90.0
    public static let arenaYMax = 990.0
    public static let projectileVerticalLimit = 0x6F80

    /// Heading table recovered at 0x00c502c2. Entries are signed pairs.
    private static let headingTable: [(dx: Int, dy: Int)] = [
        (-8, 0), (-7, -4), (-4, -7), (0, -8),
        (4, -7), (7, -4), (8, 0), (7, 4),
        (4, 7), (0, 8), (-4, 7), (-7, 4)
    ]

    /// Turn-dependent speed deltas recovered at 0x00c502f2.
    private static let turnDeltaTable: [Int] = [0, 0, -1, -3, -1, 0, 0, 0, 1, 3, 1, 0]
    private static let headingCycle = Double(headingTable.count * 16)

    public init() {}

    public static func runwayState(playerID: Int, livesRemaining: Int = 10) -> FlightOriginalState {
        let starts: [(x: Int, heading: UInt8)] = [
            (0x4300, 0x68),
            (0x7E80, 0x08),
            (0x9700, 0x68),
            (0xD280, 0x08)
        ]
        let start = starts[playerID % starts.count]
        return FlightOriginalState(
            x: start.x,
            y: Self.worldYMax,
            speed: 0,
            vx: 0,
            vy: 0,
            heading: start.heading,
            turnInput: 0,
            fireLatch: false,
            counter: 0,
            mode: .prelaunch,
            livesRemaining: livesRemaining
        )
    }

    public func step(
        state: FlightOriginalState,
        input: FlightOriginalInput,
        environmentCollisionMask: Int
    ) -> FlightOriginalStepResult {
        var next = state
        var enteredStallRecovery = false
        var enteredExplosion = false
        var projectile: FlightOriginalProjectile?

        next.turnInput = normalizedTurnInput(input.turnControl)
        next.fireLatch = input.thrustPressed

        switch next.mode {
        case .inactive:
            break
        case .prelaunch:
            updatePrelaunch(&next)
        case .runway:
            let exploded = updateRunway(&next, environmentCollisionMask: environmentCollisionMask, projectile: &projectile)
            enteredExplosion = exploded
        case .flight:
            let transition = updateFlight(&next, environmentCollisionMask: environmentCollisionMask, projectile: &projectile)
            enteredStallRecovery = transition == .recovery
            enteredExplosion = transition == .exploding
        case .recovery:
            let transition = updateRecovery(&next, environmentCollisionMask: environmentCollisionMask, projectile: &projectile)
            enteredExplosion = transition == .exploding
        case .exploding:
            updateExploding(&next)
        }

        return FlightOriginalStepResult(
            state: next,
            enteredStallRecovery: enteredStallRecovery,
            enteredExplosion: enteredExplosion,
            projectile: projectile
        )
    }

    public func toFlightProjectile(_ projectile: FlightOriginalProjectile) -> (position: Vector2, velocity: Vector2) {
        let xRange = Double(Self.worldXMax - Self.worldXMin)
        let yRange = Double(Self.worldYMax - Self.worldYMin)
        let arenaYRange = Self.arenaYMax - Self.arenaYMin
        let xScale = Self.arenaWidth / xRange
        let yScale = arenaYRange / yRange

        let mappedX = wrappedProjectionX(Double(projectile.x) + Double(Self.worldXMin), xScale: xScale)
        let normalizedY = (Double(projectile.y) * yScale).clamped(0, arenaYRange)
        let mappedY = (Self.arenaYMax - normalizedY).clamped(Self.arenaYMin, Self.arenaYMax)
        let mappedVx = Double(projectile.vx) * xScale * 50.0
        let mappedVy = Double(-projectile.vy) * yScale * 50.0
        return (Vector2(x: mappedX, y: mappedY), Vector2(x: mappedVx, y: mappedVy))
    }

    public func toFlightState(_ state: FlightOriginalState) -> FlightState {
        let headingAngle = flightAngle(for: state.heading)
        let xRange = Double(Self.worldXMax - Self.worldXMin)
        let yRange = Double(Self.worldYMax - Self.worldYMin)
        let arenaYRange = Self.arenaYMax - Self.arenaYMin
        let xScale = Self.arenaWidth / xRange
        let yScale = arenaYRange / yRange

        let mappedX = wrappedProjectionX(Double(state.x), xScale: xScale)
        let normalizedY = (Double(state.y - Self.worldYMin) * yScale).clamped(0, arenaYRange)
        let mappedY = (Self.arenaYMax - normalizedY).clamped(Self.arenaYMin, Self.arenaYMax)
        return FlightState(
            position: Vector2(x: mappedX, y: mappedY),
            velocity: Vector2(x: Double(state.vx) * xScale, y: Double(-state.vy) * yScale),
            angle: headingAngle
        )
    }

    public func fromFlightState(_ state: FlightState, mode: FlightOriginalMode, livesRemaining: Int) -> FlightOriginalState {
        let xRange = Double(Self.worldXMax - Self.worldXMin)
        let yRange = Double(Self.worldYMax - Self.worldYMin)
        let arenaYRange = Self.arenaYMax - Self.arenaYMin
        let xScale = xRange / Self.arenaWidth
        let yScale = yRange / arenaYRange

        let mappedX = Int((state.position.x * xScale).rounded()) + Self.worldXMin
        let mappedY = Int(((Self.arenaYMax - state.position.y) * yScale).rounded()) + Self.worldYMin
        let mappedVx = Int((state.velocity.x * xScale).rounded())
        let mappedVy = Int((-state.velocity.y * yScale).rounded())
        var heading = Int((state.angle / (.pi * 2.0)) * Self.headingCycle).quotientAndRemainder(dividingBy: Int(Self.headingCycle)).remainder
        if heading < 0 {
            heading += Int(Self.headingCycle)
        }

        return FlightOriginalState(
            x: mappedX.clamped(Self.worldXMin, Self.worldXMax),
            y: mappedY.clamped(Self.worldYMin, Self.worldYMax),
            speed: max(abs(mappedVx), abs(mappedVy)),
            vx: mappedVx,
            vy: mappedVy,
            heading: UInt8(heading),
            mode: mode,
            livesRemaining: livesRemaining
        )
    }

    private func updateRunway(
        _ state: inout FlightOriginalState,
        environmentCollisionMask: Int,
        projectile: inout FlightOriginalProjectile?
    ) -> Bool {
        if state.turnInput == 0 {
            state.speed = min(state.speed + 0x0005, 0x0300)
            computeVelocity(&state)
            integratePosition(&state)
            if collisionTriggered(testMask: 0x001e, state: state, environmentMask: environmentCollisionMask) {
                enterExploding(&state)
                return true
            }
            return false
        }

        state.speed = min(state.speed, 0x0180)
        state.mode = .flight
        let transition = updateFlight(&state, environmentCollisionMask: environmentCollisionMask, projectile: &projectile)
        return transition == .exploding
    }

    private func updatePrelaunch(_ state: inout FlightOriginalState) {
        guard state.fireLatch else {
            return
        }

        state.mode = .runway
        state.speed = 0
    }

    private func updateFlight(
        _ state: inout FlightOriginalState,
        environmentCollisionMask: Int,
        projectile: inout FlightOriginalProjectile?
    ) -> FlightOriginalMode {
        updateHeading(&state)

        let headingIndex = headingNibble(state.heading)
        state.speed += Self.turnDeltaTable[headingIndex]
        projectile = spawnProjectileIfNeeded(&state)
        state.speed = min(state.speed, 0x0300)

        computeVelocity(&state)
        integratePosition(&state)

        if collisionTriggered(testMask: 0x7e1e, state: state, environmentMask: environmentCollisionMask) {
            enterExploding(&state)
            return .exploding
        }

        if state.y < 0x1600 {
            state.speed = 0x0180
            computeVelocity(&state)
            state.vy = 0
            state.mode = .recovery
            return .recovery
        }

        if state.speed < 0x0180 {
            state.mode = .recovery
            return .recovery
        }

        return .flight
    }

    private func updateRecovery(
        _ state: inout FlightOriginalState,
        environmentCollisionMask: Int,
        projectile: inout FlightOriginalProjectile?
    ) -> FlightOriginalMode {
        updateHeading(&state)
        projectile = spawnProjectileIfNeeded(&state)

        state.x += state.vx
        state.vy += 1
        state.y += state.vy

        if collisionTriggered(testMask: 0x7e1e, state: state, environmentMask: environmentCollisionMask) {
            enterExploding(&state)
            return .exploding
        }

        if state.y < 0x1600, state.vy < 0 {
            state.vy = 0
        }

        let headingIndex = headingNibble(state.heading)
        if headingIndex == 9, state.vy * 2 >= 0x0180 {
            state.speed = state.vy * 2
            state.mode = .flight
            return .flight
        }

        return .recovery
    }

    private func updateExploding(_ state: inout FlightOriginalState) {
        let signedHeading = Int(Int8(bitPattern: state.heading)) - 8
        if signedHeading >= 0 {
            state.heading = UInt8(truncatingIfNeeded: signedHeading)
            return
        }

        state.heading = 0x7f
        state.counter -= 1
        if state.counter >= 0 {
            return
        }

        if state.livesRemaining <= 0 {
            state.mode = .inactive
            return
        }

        state.livesRemaining -= 1
        state.mode = .prelaunch
        state.speed = 0
        state.vx = 0
        state.vy = 0
        state.turnInput = 0
        state.counter = 0
    }

    private func updateHeading(_ state: inout FlightOriginalState) {
        var angle = UInt8(truncatingIfNeeded: Int(state.heading) + state.turnInput)
        var nibble = Int(angle >> 4)

        if nibble == 0x0f {
            angle &-= 0x40
        } else if nibble == 0x0c {
            angle &+= 0x40
        }

        nibble = Int(angle >> 4)
        if nibble >= Self.headingTable.count {
            angle &= 0x3f
        }

        state.heading = angle
    }

    private func computeVelocity(_ state: inout FlightOriginalState) {
        let headingIndex = headingNibble(state.heading)
        let vector = Self.headingTable[headingIndex]
        state.vx = (state.speed * vector.dx) >> 4
        state.vy = (state.speed * vector.dy) >> 4
    }

    private func flightAngle(for heading: UInt8) -> Double {
        let vector = Self.headingTable[headingNibble(heading)]
        return atan2(Double(-vector.dy), Double(vector.dx))
    }

    private func spawnProjectileIfNeeded(_ state: inout FlightOriginalState) -> FlightOriginalProjectile? {
        if state.counter > 0 {
            state.counter -= 1
            return nil
        }

        guard state.fireLatch else {
            return nil
        }

        let headingIndex = headingNibble(state.heading)
        let vector = Self.headingTable[headingIndex]
        state.counter = 0x20

        let projectileVx = (0x0400 * vector.dx) >> 4
        let projectileVy = (0x0400 * vector.dy) >> 4
        let noseX = (0x00C0 * vector.dx) >> 4
        let noseY = (0x00C0 * vector.dy) >> 4
        let projectileX = state.x - Self.worldXMin + noseX
        let projectileY = state.y - Self.worldYMin + noseY
        guard projectileX != 0, projectileY < Self.projectileVerticalLimit else {
            return nil
        }

        return FlightOriginalProjectile(x: projectileX, y: projectileY, vx: projectileVx, vy: projectileVy)
    }

    private func integratePosition(_ state: inout FlightOriginalState) {
        state.x += state.vx
        state.y += state.vy
    }

    private func wrappedProjectionX(_ worldX: Double, xScale: Double) -> Double {
        if worldX >= Double(Self.worldXMin), worldX <= Double(Self.worldXMax) {
            return (worldX - Double(Self.worldXMin)) * xScale
        }

        let xRange = Double(Self.worldXMax - Self.worldXMin)
        var wrapped = (worldX - Double(Self.worldXMin)).truncatingRemainder(dividingBy: xRange)
        if wrapped < 0 {
            wrapped += xRange
        }
        return wrapped * xScale
    }

    private func collisionTriggered(testMask: Int, state: FlightOriginalState, environmentMask: Int) -> Bool {
        let masked = testMask & environmentMask & state.collisionWord
        if masked != 0 {
            return true
        }
        return state.y > 0x8600
    }

    private func enterExploding(_ state: inout FlightOriginalState) {
        state.mode = .exploding
        state.counter = 4
        state.heading = 0x7f
    }

    private func normalizedTurnInput(_ value: Int) -> Int {
        if value <= -2 { return -4 }
        if value >= 2 { return 4 }
        return 0
    }

    private func headingNibble(_ heading: UInt8) -> Int {
        let raw = Int(heading >> 4)
        return max(0, min(Self.headingTable.count - 1, raw))
    }
}
