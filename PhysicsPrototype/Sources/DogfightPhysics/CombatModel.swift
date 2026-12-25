import Foundation

public struct CombatInput: Equatable, Sendable {
    public var flight: FlightInput
    public var fire: Bool

    public init(flight: FlightInput = FlightInput(), fire: Bool = false) {
        self.flight = flight
        self.fire = fire
    }
}

public struct CombatConfig: Sendable {
    public var arenaBounds: Vector2 = Vector2(x: 1920, y: 1080)
    public var runwayAcceleration: Double = 170
    public var runwayTakeoffSpeed: Double = 145
    public var bulletSpeed: Double = 1100
    public var bulletLifetime: Double = 1.8
    public var bulletRange: Double = 900
    public var bulletRadius: Double = 6
    public var planeRadius: Double = 24
    public var fireCooldown: Double = 0.18
    public var respawnDelayLower: Double = 2.0
    public var respawnDelayUpper: Double = 3.0
    public var safeSpawnDistance: Double = 180
    public var respawnAttempts: Int = 24
    public var startingLives: Int = 10
    /// Optional static crosswind drift in original fixed-point X units per 50 Hz tick (0 = off).
    public var crosswindFixedPerTick: Int = 0
    /// Enables smooth bidirectional gusting wind that shifts speed and direction over time.
    public var isDynamicWindEnabled: Bool = false
    /// When enabled, players on the same team (playerID % 2) cannot shoot or collide with each other.
    public var teamPlay: Bool = false
    /// Active terrain/obstacle layout map.
    public var arenaMap: ArenaMap = .airfield
    /// Spawns collidable barrage balloons and armored Zeppelins during normal play.
    public var balloonsEnabled: Bool = false
    /// Balloon/Zeppelin points required to grant +1 extra life.
    public var balloonPointsForExtraLife: Int = 5

    public init() {}
}

public enum CombatPlanePhase: String, Equatable, Sendable {
    case runway
    case flying
    case recovery
    case dead
    case eliminated
}

public struct CombatPlaneState: Equatable, Sendable {
    public var playerID: Int
    public var flight: FlightState
    public var originalFlight: FlightOriginalState?
    public var phase: CombatPlanePhase
    public var isAlive: Bool
    public var respawnTimer: Double
    public var fireCooldown: Double
    public var score: Int
    public var balloonPoints: Int
    public var livesRemaining: Int

    public init(
        playerID: Int,
        flight: FlightState = FlightState(),
        originalFlight: FlightOriginalState? = nil,
        phase: CombatPlanePhase = .flying,
        isAlive: Bool = true,
        respawnTimer: Double = 0,
        fireCooldown: Double = 0,
        score: Int = 0,
        balloonPoints: Int = 0,
        livesRemaining: Int = 10
    ) {
        self.playerID = playerID
        self.flight = flight
        self.originalFlight = originalFlight
        self.phase = phase
        self.isAlive = isAlive
        self.respawnTimer = respawnTimer
        self.fireCooldown = fireCooldown
        self.score = score
        self.balloonPoints = balloonPoints
        self.livesRemaining = max(0, livesRemaining)
    }

    public var position: Vector2 {
        flight.position
    }

    public var angle: Double {
        flight.angle
    }
}

public struct CombatBullet: Equatable, Sendable {
    public var ownerID: Int
    public var position: Vector2
    public var velocity: Vector2
    public var age: Double
    public var distanceTraveled: Double
    public var isAlive: Bool
    public var originalProjectile: FlightOriginalProjectile?

    public init(
        ownerID: Int,
        position: Vector2,
        velocity: Vector2,
        age: Double = 0,
        distanceTraveled: Double = 0,
        isAlive: Bool = true,
        originalProjectile: FlightOriginalProjectile? = nil
    ) {
        self.ownerID = ownerID
        self.position = position
        self.velocity = velocity
        self.age = age
        self.distanceTraveled = distanceTraveled
        self.isAlive = isAlive
        self.originalProjectile = originalProjectile
    }
}

public struct CombatBalloon: Equatable, Sendable {
    public var id: Int
    public var position: Vector2
    public var velocity: Vector2
    public var radius: Double
    public var hp: Int
    public var maxHP: Int
    public var points: Int
    public var isZeppelin: Bool
    public var isAlive: Bool

    public init(
        id: Int,
        position: Vector2,
        velocity: Vector2,
        radius: Double = 30,
        hp: Int = 1,
        maxHP: Int = 1,
        points: Int = 1,
        isZeppelin: Bool = false,
        isAlive: Bool = true
    ) {
        self.id = id
        self.position = position
        self.velocity = velocity
        self.radius = radius
        self.hp = hp
        self.maxHP = maxHP
        self.points = points
        self.isZeppelin = isZeppelin
        self.isAlive = isAlive
    }
}

public struct CombatBalloonPop: Equatable, Sendable {
    /// Player who shot the balloon down, or `nil` when destroyed by a plane collision.
    public var shooterID: Int?
    public var balloonID: Int
    public var points: Int
    public var position: Vector2
    public var isZeppelin: Bool

    public init(shooterID: Int?, balloonID: Int, points: Int, position: Vector2, isZeppelin: Bool) {
        self.shooterID = shooterID
        self.balloonID = balloonID
        self.points = points
        self.position = position
        self.isZeppelin = isZeppelin
    }
}

public struct CombatState: Equatable, Sendable {
    public var planes: [CombatPlaneState]
    public var bullets: [CombatBullet]
    public var windElapsed: Double
    public var currentWindFixedPerTick: Int
    public var balloons: [CombatBalloon]
    public var nextBalloonID: Int
    public var balloonSpawnCooldown: Double

    public init(
        planes: [CombatPlaneState],
        bullets: [CombatBullet] = [],
        windElapsed: Double = 0,
        currentWindFixedPerTick: Int = 0,
        balloons: [CombatBalloon] = [],
        nextBalloonID: Int = 1,
        balloonSpawnCooldown: Double = 0
    ) {
        self.planes = planes
        self.bullets = bullets
        self.windElapsed = windElapsed
        self.currentWindFixedPerTick = currentWindFixedPerTick
        self.balloons = balloons
        self.nextBalloonID = nextBalloonID
        self.balloonSpawnCooldown = balloonSpawnCooldown
    }
}

public struct CombatHit: Equatable, Sendable {
    public var shooterID: Int
    public var targetID: Int
}

public struct CombatRespawn: Equatable, Sendable {
    public var playerID: Int
    public var position: Vector2
}

public struct CombatStepResult: Equatable, Sendable {
    public var state: CombatState
    public var hits: [CombatHit]
    public var respawns: [CombatRespawn]
    public var bulletsFired: Int
    public var balloonPops: [CombatBalloonPop]
    public var balloonArmorHits: [Vector2]
    public var extraLivesAwarded: [Int]

    public init(
        state: CombatState,
        hits: [CombatHit],
        respawns: [CombatRespawn],
        bulletsFired: Int,
        balloonPops: [CombatBalloonPop] = [],
        balloonArmorHits: [Vector2] = [],
        extraLivesAwarded: [Int] = []
    ) {
        self.state = state
        self.hits = hits
        self.respawns = respawns
        self.bulletsFired = bulletsFired
        self.balloonPops = balloonPops
        self.balloonArmorHits = balloonArmorHits
        self.extraLivesAwarded = extraLivesAwarded
    }
}

public struct CombatModel: Sendable {
    public var flightModel: FlightModel
    public var originalFlightModel: FlightModelOriginal
    public var config: CombatConfig
    private var rngState: UInt64

    public static func teamID(for playerID: Int) -> Int {
        abs(playerID) % 2
    }

    public init(flightModel: FlightModel = FlightModel(), config: CombatConfig = CombatConfig(), seed: UInt64 = 0xD06F1E7) {
        self.flightModel = flightModel
        self.originalFlightModel = FlightModelOriginal()
        self.config = config
        self.rngState = seed
    }

    public mutating func step(state: CombatState, inputs: [Int: CombatInput], deltaTime: Double) -> CombatStepResult {
        var next = state
        let dt = max(0, deltaTime)
        var hits: [CombatHit] = []
        var respawns: [CombatRespawn] = []
        var balloonPops: [CombatBalloonPop] = []
        var balloonArmorHits: [Vector2] = []
        var extraLivesAwarded: [Int] = []
        var bulletsFired = 0

        originalFlightModel.map = config.arenaMap

        if config.isDynamicWindEnabled {
            next.windElapsed += dt
            let wave = sin(next.windElapsed * 0.11) * 0.72 + sin(next.windElapsed * 0.24 + 0.9) * 0.28
            next.currentWindFixedPerTick = Int((wave * 110.0).rounded())
        } else {
            next.currentWindFixedPerTick = config.crosswindFixedPerTick
        }
        let activeWind = next.currentWindFixedPerTick

        for index in next.planes.indices {
            var plane = next.planes[index]
            let input = inputs[plane.playerID] ?? CombatInput()

            if plane.isAlive {
                if plane.originalFlight != nil {
                    let activeProjectileCount = next.bullets.lazy.filter {
                        $0.isAlive && $0.ownerID == plane.playerID
                    }.count
                    if let projectile = stepOriginalFlight(
                        &plane,
                        input: input,
                        projectileSlotAvailable: activeProjectileCount < 2,
                        windFixedX: activeWind
                    ) {
                        let mappedProjectile = originalFlightModel.toFlightProjectile(projectile)
                        next.bullets.append(
                            CombatBullet(
                                ownerID: plane.playerID,
                                position: mappedProjectile.position,
                                velocity: mappedProjectile.velocity,
                                originalProjectile: projectile
                            )
                        )
                        bulletsFired += 1
                    }
                } else if plane.phase == .runway {
                    plane.flight = runwayStep(state: plane.flight, input: input, deltaTime: dt)
                    if plane.flight.speed >= config.runwayTakeoffSpeed && abs(input.flight.turn) > 0.05 {
                        plane.phase = .flying
                    }
                } else {
                    let stepResult = flightModel.step(state: plane.flight, input: input.flight, deltaTime: dt)
                    plane.flight = stepResult.state
                    if stepResult.state.isStalled {
                        plane.phase = .flying
                    }
                }
                plane.fireCooldown = max(0, plane.fireCooldown - dt)

                if plane.originalFlight == nil && plane.phase == .flying && input.fire && plane.fireCooldown <= 0 {
                    let muzzleOffset = plane.flight.facing * (config.planeRadius + 8)
                    let muzzlePosition = plane.flight.position + muzzleOffset
                    let bulletVelocity = plane.flight.facing * config.bulletSpeed + plane.flight.velocity * 0.25
                    next.bullets.append(
                        CombatBullet(
                            ownerID: plane.playerID,
                            position: muzzlePosition,
                            velocity: bulletVelocity
                        )
                    )
                    plane.fireCooldown = config.fireCooldown
                    bulletsFired += 1
                }
            } else if plane.originalFlight?.mode == .exploding {
                stepOriginalExplosion(&plane)
                if plane.phase == .runway {
                    respawns.append(CombatRespawn(playerID: plane.playerID, position: plane.flight.position))
                }
            } else {
                plane.respawnTimer = max(0, plane.respawnTimer - dt)
                if plane.respawnTimer == 0 && plane.livesRemaining > 0 {
                    plane.flight.position = chooseSpawnPosition(avoiding: next.planes)
                    plane.flight.velocity = .zero
                    plane.flight.angle = randomAngle()
                    plane.flight.angularVelocity = 0
                    plane.flight.isStalled = false
                    plane.phase = .flying
                    plane.isAlive = true
                    respawns.append(CombatRespawn(playerID: plane.playerID, position: plane.flight.position))
                }
            }

            next.planes[index] = plane
        }

        for index in next.bullets.indices {
            var bullet = next.bullets[index]
            guard bullet.isAlive else { continue }

            let displacement = bullet.velocity * dt
            bullet.age += dt
            bullet.distanceTraveled += displacement.length
            if let orig = bullet.originalProjectile {
                if let stepped = originalFlightModel.stepProjectile(orig, windFixedX: activeWind / 3) {
                    let mapped = originalFlightModel.toFlightProjectile(stepped)
                    bullet.originalProjectile = stepped
                    bullet.position = mapped.position
                    bullet.velocity = mapped.velocity
                } else {
                    bullet.isAlive = false
                }
            } else {
                bullet.position = bullet.position + displacement
                bullet.position = wrapHorizontally(position: bullet.position)
                if bullet.age >= config.bulletLifetime
                    || bullet.distanceTraveled >= config.bulletRange
                    || bullet.position.y <= flightModel.config.groundAltitude
                    || bullet.position.y >= config.arenaBounds.y {
                    bullet.isAlive = false
                }
            }
            next.bullets[index] = bullet
        }

        if next.planes.count > 1 {
            for firstIndex in next.planes.indices {
                for secondIndex in next.planes.indices where secondIndex > firstIndex {
                    let first = next.planes[firstIndex]
                    let second = next.planes[secondIndex]
                    guard first.isAlive,
                          second.isAlive,
                          isAirborne(first.phase),
                          isAirborne(second.phase),
                          !(config.teamPlay && Self.teamID(for: first.playerID) == Self.teamID(for: second.playerID)),
                          wrappedDistance(first.flight.position, second.flight.position) <= config.planeRadius * 2 else {
                        continue
                    }

                    registerHit(on: &next.planes[firstIndex])
                    registerHit(on: &next.planes[secondIndex])
                    hits.append(CombatHit(shooterID: second.playerID, targetID: first.playerID))
                    hits.append(CombatHit(shooterID: first.playerID, targetID: second.playerID))
                }
            }
        }

        for bulletIndex in next.bullets.indices {
            guard next.bullets[bulletIndex].isAlive else { continue }
            let bullet = next.bullets[bulletIndex]

            for planeIndex in next.planes.indices {
                guard next.planes[planeIndex].isAlive else { continue }
                let plane = next.planes[planeIndex]
                guard plane.playerID != bullet.ownerID else { continue }
                if config.teamPlay && Self.teamID(for: bullet.ownerID) == Self.teamID(for: plane.playerID) {
                    continue
                }

                let delta = plane.flight.position - bullet.position
                let hitDistance = config.planeRadius + config.bulletRadius
                if delta.length <= hitDistance {
                    next.bullets[bulletIndex].isAlive = false
                    registerHit(on: &next.planes[planeIndex])
                    hits.append(CombatHit(shooterID: bullet.ownerID, targetID: plane.playerID))

                    if let shooterIndex = next.planes.firstIndex(where: { $0.playerID == bullet.ownerID }) {
                        next.planes[shooterIndex].score += 1
                    }
                    break
                }
            }
        }

        next.bullets = next.bullets.filter { $0.isAlive }

        if config.balloonsEnabled {
            stepBalloons(
                &next,
                activeWind: activeWind,
                dt: dt,
                pops: &balloonPops,
                armorHits: &balloonArmorHits,
                extraLivesAwarded: &extraLivesAwarded
            )
            next.bullets = next.bullets.filter { $0.isAlive }
            next.balloons = next.balloons.filter { $0.isAlive }
        }

        return CombatStepResult(
            state: next,
            hits: hits,
            respawns: respawns,
            bulletsFired: bulletsFired,
            balloonPops: balloonPops,
            balloonArmorHits: balloonArmorHits,
            extraLivesAwarded: extraLivesAwarded
        )
    }

    private mutating func stepBalloons(
        _ next: inout CombatState,
        activeWind: Int,
        dt: Double,
        pops: inout [CombatBalloonPop],
        armorHits: inout [Vector2],
        extraLivesAwarded: inout [Int]
    ) {
        let aliveCount = next.balloons.lazy.filter(\.isAlive).count
        next.balloonSpawnCooldown = max(0, next.balloonSpawnCooldown - dt)
        if aliveCount < 3 || (aliveCount < 4 && next.balloonSpawnCooldown <= 0) {
            let newID = next.nextBalloonID
            next.nextBalloonID += 1
            let isZeppelin = (newID % 4 == 0)
            let fromLeft = randomDouble(0, 1) < 0.5
            let startX = fromLeft ? 40.0 : config.arenaBounds.x - 40.0
            let speed = isZeppelin ? randomDouble(26, 42) : randomDouble(38, 68)
            let startY = isZeppelin ? randomDouble(660, 830) : randomDouble(340, 780)
            next.balloons.append(
                CombatBalloon(
                    id: newID,
                    position: Vector2(x: startX, y: startY),
                    velocity: Vector2(x: fromLeft ? speed : -speed, y: 0),
                    radius: isZeppelin ? 46 : 30,
                    hp: isZeppelin ? 3 : 1,
                    maxHP: isZeppelin ? 3 : 1,
                    points: isZeppelin ? 3 : 1,
                    isZeppelin: isZeppelin,
                    isAlive: true
                )
            )
            next.balloonSpawnCooldown = 1.8
        }

        let windDriftX = Double(activeWind) * 0.45 * dt
        for index in next.balloons.indices where next.balloons[index].isAlive {
            var b = next.balloons[index]
            b.position.x += b.velocity.x * dt + windDriftX
            let bob = sin(next.windElapsed * 1.4 + Double(b.id) * 1.7) * (b.isZeppelin ? 5.0 : 12.0)
            b.position.y = min(860, max(310, b.position.y + bob * dt))
            b.position = wrapHorizontally(position: b.position)
            next.balloons[index] = b
        }

        // Plane-vs-balloon collisions: plane crashes, balloon takes 2 damage.
        for planeIndex in next.planes.indices {
            guard next.planes[planeIndex].isAlive, isAirborne(next.planes[planeIndex].phase) else { continue }
            for balloonIndex in next.balloons.indices where next.balloons[balloonIndex].isAlive {
                var balloon = next.balloons[balloonIndex]
                let hitDist = config.planeRadius + balloon.radius * 0.85
                if wrappedDistance(next.planes[planeIndex].flight.position, balloon.position) <= hitDist {
                    registerHit(on: &next.planes[planeIndex])
                    balloon.hp -= 2
                    if balloon.hp <= 0 {
                        balloon.isAlive = false
                        pops.append(
                            CombatBalloonPop(
                                shooterID: nil,
                                balloonID: balloon.id,
                                points: 0,
                                position: balloon.position,
                                isZeppelin: balloon.isZeppelin
                            )
                        )
                    } else {
                        armorHits.append(balloon.position)
                    }
                    next.balloons[balloonIndex] = balloon
                    break
                }
            }
        }

        // Bullet-vs-balloon hits: award balloonPoints and grant +1 extra life every N points.
        for bulletIndex in next.bullets.indices {
            guard next.bullets[bulletIndex].isAlive else { continue }
            let bullet = next.bullets[bulletIndex]
            for balloonIndex in next.balloons.indices where next.balloons[balloonIndex].isAlive {
                var balloon = next.balloons[balloonIndex]
                let hitDist = balloon.radius + config.bulletRadius
                if wrappedDistance(bullet.position, balloon.position) <= hitDist {
                    next.bullets[bulletIndex].isAlive = false
                    balloon.hp -= 1
                    if balloon.hp <= 0 {
                        balloon.isAlive = false
                        pops.append(
                            CombatBalloonPop(
                                shooterID: bullet.ownerID,
                                balloonID: balloon.id,
                                points: balloon.points,
                                position: balloon.position,
                                isZeppelin: balloon.isZeppelin
                            )
                        )
                        if let shooterIndex = next.planes.firstIndex(where: { $0.playerID == bullet.ownerID }) {
                            next.planes[shooterIndex].balloonPoints += balloon.points
                            let threshold = max(1, config.balloonPointsForExtraLife)
                            while next.planes[shooterIndex].balloonPoints >= threshold {
                                next.planes[shooterIndex].balloonPoints -= threshold
                                let updatedLives = next.planes[shooterIndex].livesRemaining + 1
                                next.planes[shooterIndex].livesRemaining = updatedLives
                                next.planes[shooterIndex].originalFlight?.livesRemaining = updatedLives
                                extraLivesAwarded.append(next.planes[shooterIndex].playerID)
                            }
                        }
                    } else {
                        armorHits.append(balloon.position)
                    }
                    next.balloons[balloonIndex] = balloon
                    break
                }
            }
        }
    }

    private func isAirborne(_ phase: CombatPlanePhase) -> Bool {
        phase == .flying || phase == .recovery
    }

    private func wrappedDistance(_ first: Vector2, _ second: Vector2) -> Double {
        let directX = abs(first.x - second.x)
        let wrappedX = min(directX, max(0, config.arenaBounds.x - directX))
        return Vector2(x: wrappedX, y: first.y - second.y).length
    }

    private mutating func registerHit(on plane: inout CombatPlaneState) {
        if let originalState = plane.originalFlight {
            plane.originalFlight = FlightOriginalState(
                x: originalState.x,
                y: originalState.y,
                speed: originalState.speed,
                vx: originalState.vx,
                vy: originalState.vy,
                heading: 0x7f,
                turnInput: 0,
                fireLatch: false,
                counter: 4,
                collisionWord: originalState.collisionWord,
                mode: .exploding,
                livesRemaining: plane.livesRemaining
            )
            plane.phase = .dead
            plane.isAlive = false
            plane.respawnTimer = 0
            plane.flight.velocity = .zero
            plane.flight.angularVelocity = 0
            return
        }

        plane.isAlive = false
        plane.livesRemaining = max(0, plane.livesRemaining - 1)
        if plane.livesRemaining > 0 {
            plane.phase = .dead
            plane.respawnTimer = respawnDelay()
        } else {
            plane.phase = .eliminated
            plane.respawnTimer = 0
        }
        plane.flight.velocity = .zero
        plane.flight.angularVelocity = 0
    }

    private func stepOriginalExplosion(_ plane: inout CombatPlaneState) {
        guard let originalState = plane.originalFlight else { return }
        let result = originalFlightModel.step(
            state: sync(originalState, livesRemaining: plane.livesRemaining),
            input: FlightOriginalInput(),
            environmentCollisionMask: 0
        )
        plane.originalFlight = result.state
        plane.flight = originalFlightModel.toFlightState(result.state)
        plane.livesRemaining = result.state.livesRemaining

        switch result.state.mode {
        case .inactive:
            plane.phase = .eliminated
            plane.isAlive = false
        case .prelaunch where result.state.livesRemaining <= 0,
             .runway where result.state.livesRemaining <= 0:
            plane.phase = .eliminated
            plane.isAlive = false
        case .prelaunch, .runway:
            let runwayState = FlightModelOriginal.runwayState(playerID: plane.playerID, livesRemaining: result.state.livesRemaining)
            plane.originalFlight = runwayState
            plane.flight = originalFlightModel.toFlightState(runwayState)
            plane.phase = .runway
            plane.isAlive = true
            plane.respawnTimer = 0
        case .flight:
            plane.phase = .flying
            plane.isAlive = true
        case .recovery:
            plane.phase = .recovery
            plane.isAlive = true
        case .exploding:
            plane.phase = .dead
            plane.isAlive = false
        }
    }

    private func stepOriginalFlight(
        _ plane: inout CombatPlaneState,
        input: CombatInput,
        projectileSlotAvailable: Bool,
        windFixedX: Int
    ) -> FlightOriginalProjectile? {
        guard let originalState = plane.originalFlight else { return nil }
        let turnControl: Int
        if input.flight.turn < -0.05 {
            turnControl = -4
        } else if input.flight.turn > 0.05 {
            turnControl = 4
        } else {
            turnControl = 0
        }

        let actionPressed = input.fire || input.flight.thrusting
        let actionAvailable = originalState.mode == .prelaunch
            || originalState.mode == .runway
            || projectileSlotAvailable
        let hangarMask = originalFlightModel.overlapsHangar(originalState)
            ? FlightModelOriginal.playfield1CollisionBit(playerID: plane.playerID)
            : 0
        let result = originalFlightModel.step(
            state: sync(originalState, livesRemaining: plane.livesRemaining),
            input: FlightOriginalInput(turnControl: turnControl, thrustPressed: actionPressed && actionAvailable),
            environmentCollisionMask: hangarMask
        )
        var stepped = result.state
        if windFixedX != 0 && (stepped.mode == .flight || stepped.mode == .recovery) {
            stepped.x += windFixedX
        }
        stepped.x = originalFlightModel.wrapWorldX(stepped.x)
        plane.originalFlight = stepped
        plane.flight = originalFlightModel.toFlightState(stepped)
        plane.livesRemaining = stepped.livesRemaining

        switch result.state.mode {
        case .inactive:
            plane.phase = .eliminated
            plane.isAlive = false
        case .prelaunch, .runway:
            plane.phase = .runway
        case .flight:
            plane.phase = .flying
        case .recovery:
            plane.phase = .recovery
        case .exploding:
            plane.phase = .dead
            plane.isAlive = false
        }

        return result.projectile
    }

    private func sync(_ state: FlightOriginalState, livesRemaining: Int) -> FlightOriginalState {
        FlightOriginalState(
            x: state.x,
            y: state.y,
            speed: state.speed,
            vx: state.vx,
            vy: state.vy,
            heading: state.heading,
            turnInput: state.turnInput,
            fireLatch: state.fireLatch,
            counter: state.counter,
            collisionWord: state.collisionWord,
            mode: state.mode,
            livesRemaining: livesRemaining
        )
    }

    private func runwayStep(state: FlightState, input: CombatInput, deltaTime: Double) -> FlightState {
        var next = state
        let dt = max(0, deltaTime)
        let facingDirection = next.facing.x >= 0 ? 1.0 : -1.0
        let accelerating = input.fire || input.flight.thrusting

        if accelerating {
            next.velocity.x += facingDirection * config.runwayAcceleration * dt
        }

        next.velocity.y = 0
        next.position.x += next.velocity.x * dt
        next.position.y = flightModel.config.groundAltitude

        if abs(next.velocity.x) >= config.runwayTakeoffSpeed {
            next.angle += input.flight.turn * flightModel.config.turnRate * dt
        }

        return next
    }

    private mutating func nextRandom() -> UInt64 {
        rngState = rngState &* 6364136223846793005 &+ 1
        return rngState
    }

    private mutating func randomDouble(_ lowerBound: Double, _ upperBound: Double) -> Double {
        let raw = Double(nextRandom() >> 11) / Double(1 << 53)
        return lowerBound + (upperBound - lowerBound) * raw
    }

    private mutating func randomAngle() -> Double {
        randomDouble(-Double.pi, Double.pi)
    }

    private mutating func respawnDelay() -> Double {
        randomDouble(config.respawnDelayLower, config.respawnDelayUpper)
    }

    private mutating func chooseSpawnPosition(avoiding planes: [CombatPlaneState]) -> Vector2 {
        // Keep spawns above terrain so respawned planes start airborne in clear air.
        let minY = max(config.planeRadius, flightModel.config.groundAltitude + config.planeRadius * 2)
        let maxY = config.arenaBounds.y - config.planeRadius
        guard minY < maxY else {
            return Vector2(x: config.arenaBounds.x * 0.5, y: config.arenaBounds.y * 0.5)
        }
        for _ in 0..<max(1, config.respawnAttempts) {
            let candidate = Vector2(
                x: randomDouble(config.planeRadius, config.arenaBounds.x - config.planeRadius),
                y: randomDouble(minY, maxY)
            )
            if isSafeSpawn(candidate, avoiding: planes) {
                return candidate
            }
        }

        return Vector2(x: config.arenaBounds.x * 0.5, y: config.arenaBounds.y * 0.5)
    }

    private func isSafeSpawn(_ candidate: Vector2, avoiding planes: [CombatPlaneState]) -> Bool {
        for plane in planes where plane.isAlive {
            if (plane.flight.position - candidate).length < config.safeSpawnDistance {
                return false
            }
        }
        return true
    }

    private func wrapHorizontally(position: Vector2) -> Vector2 {
        var wrapped = position
        if wrapped.x < 0 {
            wrapped.x += config.arenaBounds.x
        } else if wrapped.x > config.arenaBounds.x {
            wrapped.x -= config.arenaBounds.x
        }

        return wrapped
    }
}
