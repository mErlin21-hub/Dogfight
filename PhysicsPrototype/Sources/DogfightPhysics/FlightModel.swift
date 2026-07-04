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

    public func dot(_ other: Vector2) -> Double {
        x * other.x + y * other.y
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
    public var turnResponsiveness: Double = 5.5
    public var angularDamping: Double = 1.8
    public var dragCoefficient: Double = 0.0018
    public var inducedDragCoefficient: Double = 0.0009
    public var liftCoefficient: Double = 0.0028
    public var stallSpeed: Double = 150
    public var stallRecoverySpeed: Double = 210
    public var stallRecoveryPitch: Double = -0.55
    public var stallAngleOfAttack: Double = 0.65
    public var stallRecoveryAngleOfAttack: Double = 0.35
    public var groundAltitude: Double = 90
    public var ceilingAltitude: Double = 990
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
        let turnDrag = next.isStalled ? 0.5 : 1.0
        let targetAngularVelocity = turnInput * config.turnRate * turnDrag
        let turnBlend = min(1, config.turnResponsiveness * dt)
        next.angularVelocity += (targetAngularVelocity - next.angularVelocity) * turnBlend
        next.angularVelocity -= next.angularVelocity * config.angularDamping * dt
        next.angle += next.angularVelocity * dt

        let forward = next.facing
        let right = Vector2(x: -forward.y, y: forward.x)
        var acceleration = Vector2(x: 0, y: -config.gravity)

        if input.thrusting {
            acceleration = acceleration + (forward * config.thrustAcceleration)
        }

        let speed = next.speed
        let velocityDirection = speed > 0.001 ? next.velocity / speed : forward
        let flightPathAngle = atan2(velocityDirection.y, velocityDirection.x)
        let angleOfAttack = wrappedAngle(next.angle - flightPathAngle)
        let speedScale = speed / config.maxSpeed

        let forwardSpeed = next.velocity.dot(forward)
        let verticalSpeed = next.velocity.y
        let liftCurve = sin(angleOfAttack) * cos(angleOfAttack)
        let liftFactor = max(0, min(1.6, abs(liftCurve) * 2.5))
        let dragMagnitude = speed * speed * (config.dragCoefficient + config.inducedDragCoefficient * liftFactor)
        let dragDirection = speed > 0.001 ? velocityDirection * -1 : .zero
        acceleration = acceleration + (dragDirection * dragMagnitude)

        let liftSign = angleOfAttack >= 0 ? 1.0 : -1.0
        let liftDirection = right * liftSign
        let liftMagnitude = speed * speed * config.liftCoefficient * liftFactor
        acceleration = acceleration + (liftDirection * liftMagnitude)

        if verticalSpeed < 0 {
            acceleration = acceleration + Vector2(x: 0, y: speedScale * 40)
        }

        var stallTriggered = false
        var stallRecovered = false

        let climbing = forward.y > 0.1 && forwardSpeed > 0
        if !next.isStalled && speed < config.stallSpeed && climbing && abs(angleOfAttack) > config.stallAngleOfAttack * 0.85 {
            next.isStalled = true
            stallTriggered = true
        }

        if next.isStalled {
            acceleration = acceleration - forward * (config.gravity * 0.2)
            acceleration = acceleration - velocityDirection * (speed * 0.02)

            let downwardPointing = forward.y < config.stallRecoveryPitch
            let lowAngleOfAttack = abs(angleOfAttack) < config.stallRecoveryAngleOfAttack
            if speed >= config.stallRecoverySpeed && downwardPointing && lowAngleOfAttack {
                next.isStalled = false
                stallRecovered = true
            }
        }

        next.velocity = next.velocity + acceleration * dt

        if next.velocity.length > config.maxSpeed {
            next.velocity = next.velocity.normalized * config.maxSpeed
        }

        next.position = next.position + next.velocity * dt
        next.position = constrain(position: next.position, velocity: &next.velocity)

        return FlightStepResult(state: next, stallTriggered: stallTriggered, stallRecovered: stallRecovered)
    }

    private func wrappedAngle(_ angle: Double) -> Double {
        var wrapped = angle
        while wrapped > .pi {
            wrapped -= .pi * 2
        }
        while wrapped < -.pi {
            wrapped += .pi * 2
        }
        return wrapped
    }

    private func constrain(position: Vector2, velocity: inout Vector2) -> Vector2 {
        var wrapped = position
        if wrapped.x < 0 {
            wrapped.x += config.wrapBounds.x
        } else if wrapped.x > config.wrapBounds.x {
            wrapped.x -= config.wrapBounds.x
        }

        if wrapped.y < config.groundAltitude {
            wrapped.y = config.groundAltitude
            if velocity.y < 0 {
                velocity.y = 0
            }
        } else if wrapped.y > config.ceilingAltitude {
            wrapped.y = config.ceilingAltitude
            if velocity.y > 0 {
                velocity.y = 0
            }
        }

        return wrapped
    }
}
