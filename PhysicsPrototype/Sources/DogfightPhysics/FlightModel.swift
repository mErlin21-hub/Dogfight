import Foundation

public struct Vector2: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double = 0, y: Double = 0) {
        self.x = x
        self.y = y
    }

    public static let zero = Vector2()

    public var length: Double {
        sqrt(x * x + y * y)
    }

    public var normalized: Vector2 {
        let magnitude = length
        guard magnitude > 0 else { return .zero }
        return Vector2(x: x / magnitude, y: y / magnitude)
    }

    public static func + (lhs: Vector2, rhs: Vector2) -> Vector2 {
        Vector2(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    public static func - (lhs: Vector2, rhs: Vector2) -> Vector2 {
        Vector2(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }

    public static func * (lhs: Vector2, rhs: Double) -> Vector2 {
        Vector2(x: lhs.x * rhs, y: lhs.y * rhs)
    }

    public static func / (lhs: Vector2, rhs: Double) -> Vector2 {
        Vector2(x: lhs.x / rhs, y: lhs.y / rhs)
    }
}

public struct FlightInput: Equatable, Sendable {
    public var turn: Double
    public var thrusting: Bool
    public var firePressed: Bool

    public init(turn: Double = 0, thrusting: Bool = false, firePressed: Bool = false) {
        self.turn = turn
        self.thrusting = thrusting
        self.firePressed = firePressed
    }
}

public struct FlightConfig: Sendable {
    public var gravity: Double = 900
    public var thrustAcceleration: Double = 760
    public var turnRate: Double = 2.6
    public var dragCoefficient: Double = 0.08
    public var liftCoefficient: Double = 0.9
    public var stallSpeed: Double = 150
    public var stallRecoverySpeed: Double = 210
    public var stallRecoveryPitch: Double = -0.55
    public var maxSpeed: Double = 820
    public var wrapBounds: Vector2 = Vector2(x: 1920, y: 1080)

    public init() {}
}

public struct FlightState: Equatable, Sendable {
    public var position: Vector2
    public var velocity: Vector2
    public var angle: Double
    public var angularVelocity: Double
    public var isStalled: Bool

    public init(
        position: Vector2 = .zero,
        velocity: Vector2 = .zero,
        angle: Double = 0,
        angularVelocity: Double = 0,
        isStalled: Bool = false
    ) {
        self.position = position
        self.velocity = velocity
        self.angle = angle
        self.angularVelocity = angularVelocity
        self.isStalled = isStalled
    }

    public var speed: Double {
        velocity.length
    }

    public var facing: Vector2 {
        Vector2(x: cos(angle), y: sin(angle))
    }
}

public struct FlightStepResult: Equatable, Sendable {
    public var state: FlightState
    public var stallTriggered: Bool
    public var stallRecovered: Bool
}

public struct FlightModel: Sendable {
    public var config: FlightConfig

    public init(config: FlightConfig = FlightConfig()) {
        self.config = config
    }

    public func step(state: FlightState, input: FlightInput, deltaTime: Double) -> FlightStepResult {
        var next = state
        let dt = max(0, deltaTime)

        let turnInput = max(-1, min(1, input.turn))
        let turnDrag = next.isStalled ? 0.6 : 1.0
        next.angularVelocity = turnInput * config.turnRate * turnDrag
        next.angle += next.angularVelocity * dt

        let forward = next.facing
        var acceleration = Vector2(x: 0, y: -config.gravity)

        if input.thrusting {
            acceleration = acceleration + (forward * config.thrustAcceleration)
        }

        let speed = next.speed
        let dragScale = 1.0 + (speed / config.maxSpeed)
        acceleration = acceleration - next.velocity * (config.dragCoefficient * dragScale)

        let climbing = forward.y > 0.2 && next.velocity.y > 0

        var stallTriggered = false
        var stallRecovered = false

        if !next.isStalled && speed < config.stallSpeed && climbing {
            next.isStalled = true
            stallTriggered = true
        }

        if next.isStalled {
            acceleration = acceleration + Vector2(x: 0, y: -config.gravity * 0.35)
            acceleration = acceleration - forward * (config.gravity * 0.5)

            let downwardPointing = forward.y < config.stallRecoveryPitch
            if speed >= config.stallRecoverySpeed && downwardPointing {
                next.isStalled = false
                stallRecovered = true
            }
        } else {
            let liftDirection = Vector2(x: -forward.y, y: forward.x)
            let liftStrength = min(speed / config.stallSpeed, 1.8)
            acceleration = acceleration + (liftDirection * (config.liftCoefficient * liftStrength * 240))
        }

        next.velocity = next.velocity + acceleration * dt

        if next.velocity.length > config.maxSpeed {
            next.velocity = next.velocity.normalized * config.maxSpeed
        }

        next.position = next.position + next.velocity * dt
        next.position = wrap(position: next.position)

        return FlightStepResult(state: next, stallTriggered: stallTriggered, stallRecovered: stallRecovered)
    }

    private func wrap(position: Vector2) -> Vector2 {
        var wrapped = position
        if wrapped.x < 0 {
            wrapped.x += config.wrapBounds.x
        } else if wrapped.x > config.wrapBounds.x {
            wrapped.x -= config.wrapBounds.x
        }

        if wrapped.y < 0 {
            wrapped.y += config.wrapBounds.y
        } else if wrapped.y > config.wrapBounds.y {
            wrapped.y -= config.wrapBounds.y
        }

        return wrapped
    }
}
