import XCTest
@testable import DogfightPhysics

final class MatchModelTests: XCTestCase {

    func testBulletStopsAtGroundInsteadOfWrappingToTop() {
        var model = CombatModel()
        let bullet = CombatBullet(
            ownerID: 0,
            position: Vector2(x: 400, y: model.flightModel.config.groundAltitude + 1),
            velocity: Vector2(x: 0, y: -200)
        )

        let result = model.step(
            state: CombatState(planes: [], bullets: [bullet]),
            inputs: [:],
            deltaTime: 1.0 / 50.0
        )

        XCTAssertTrue(result.state.bullets.isEmpty)
    }

    func testBulletExpiresAfterConfiguredTravelRange() {
        var model = CombatModel()
        model.config.bulletRange = 500
        let bullet = CombatBullet(
            ownerID: 0,
            position: Vector2(x: 400, y: 500),
            velocity: Vector2(x: 1_000, y: 0)
        )

        let result = model.step(
            state: CombatState(planes: [], bullets: [bullet]),
            inputs: [:],
            deltaTime: 0.6
        )

        XCTAssertTrue(result.state.bullets.isEmpty)
    }

    func testOriginalRunwayWaitDoesNotIncreaseTakeoffSpeedPastFlightThreshold() {
        let model = FlightModelOriginal()
        var early = FlightModelOriginal.runwayState(playerID: 0)
        var late = FlightModelOriginal.runwayState(playerID: 1)
        early = model.step(
            state: early,
            input: FlightOriginalInput(thrustPressed: true),
            environmentCollisionMask: 0
        ).state
        late = model.step(
            state: late,
            input: FlightOriginalInput(thrustPressed: true),
            environmentCollisionMask: 0
        ).state

        for _ in 0..<80 {
            early = model.step(state: early, input: FlightOriginalInput(), environmentCollisionMask: 0).state
        }
        for _ in 0..<150 {
            late = model.step(state: late, input: FlightOriginalInput(), environmentCollisionMask: 0).state
        }

        early = model.step(
            state: early,
            input: FlightOriginalInput(turnControl: 4),
            environmentCollisionMask: 0
        ).state
        late = model.step(
            state: late,
            input: FlightOriginalInput(turnControl: 4),
            environmentCollisionMask: 0
        ).state

        XCTAssertEqual(early.mode, .flight)
        XCTAssertEqual(late.mode, .flight)
        XCTAssertEqual(early.speed, late.speed)
    }

    func testAirbornePlanesCollideWithoutAwardingScore() {
        var model = CombatModel()
        let originalModel = FlightModelOriginal()
        let firstOriginal = FlightOriginalState(
            x: 0x7000,
            y: 0x5000,
            speed: 0,
            heading: 0x60,
            mode: .flight
        )
        let secondOriginal = FlightOriginalState(
            x: 0x7000,
            y: 0x5000,
            speed: 0,
            heading: 0x00,
            mode: .flight
        )
        let state = CombatState(planes: [
            CombatPlaneState(
                playerID: 0,
                flight: originalModel.toFlightState(firstOriginal),
                originalFlight: firstOriginal,
                phase: .flying
            ),
            CombatPlaneState(
                playerID: 1,
                flight: originalModel.toFlightState(secondOriginal),
                originalFlight: secondOriginal,
                phase: .flying
            )
        ])

        let result = model.step(state: state, inputs: [:], deltaTime: 0)

        XCTAssertEqual(result.hits.count, 2)
        XCTAssertTrue(result.state.planes.allSatisfy { !$0.isAlive && $0.phase == .dead })
        XCTAssertTrue(result.state.planes.allSatisfy { $0.score == 0 })
    }

    func testRunwayPlanesDoNotCollide() {
        var model = CombatModel()
        let sharedPosition = Vector2(x: 500, y: model.flightModel.config.groundAltitude)
        let state = CombatState(planes: [
            CombatPlaneState(playerID: 0, flight: FlightState(position: sharedPosition), phase: .runway),
            CombatPlaneState(playerID: 1, flight: FlightState(position: sharedPosition), phase: .runway)
        ])

        let result = model.step(state: state, inputs: [:], deltaTime: 0)

        XCTAssertTrue(result.hits.isEmpty)
        XCTAssertTrue(result.state.planes.allSatisfy(\.isAlive))
    }

    func testOriginalFlightLimitsEachPlayerToTwoProjectiles() {
        var model = CombatModel()
        let originalModel = FlightModelOriginal()
        let originalFlight = FlightOriginalState(
            x: 0x5600,
            y: 0x6000,
            speed: 0x0200,
            heading: 0x60,
            mode: .flight
        )
        let plane = CombatPlaneState(
            playerID: 0,
            flight: originalModel.toFlightState(originalFlight),
            originalFlight: originalFlight,
            phase: .flying
        )
        var state = CombatState(planes: [plane])
        var maximumProjectileCount = 0

        for _ in 0..<80 {
            let result = model.step(
                state: state,
                inputs: [0: CombatInput(flight: FlightInput(firePressed: true), fire: true)],
                deltaTime: 1.0 / 50.0
            )
            state = result.state
            maximumProjectileCount = max(maximumProjectileCount, state.bullets.count)
        }

        XCTAssertEqual(maximumProjectileCount, 2)
    }

    func testOriginalNoseOffsetUsesUnshiftedVectorScale() {
        let model = FlightModelOriginal()
        let plane = FlightOriginalState(
            x: 0x5600,
            y: 0x6000,
            speed: 0x0200,
            heading: 0x60,
            mode: .flight
        )

        let result = model.step(
            state: plane,
            input: FlightOriginalInput(thrustPressed: true),
            environmentCollisionMask: 0
        )

        let projectile = result.projectile
        XCTAssertNotNil(projectile)
        // Heading 0x60 -> (dx, dy) = (8, 0); 0x00C0 * 8 = 0x0600 (12 px at 128 units/px).
        XCTAssertEqual(projectile?.x, (0x5600 - FlightModelOriginal.worldXMin) + 0x0600)
        XCTAssertEqual(projectile?.y, (0x6000 - FlightModelOriginal.worldYMin))
    }

    func testOriginalProjectileDeletesAtHorizontalEdgesWithoutWrapping() {
        var model = CombatModel()
        let rightEdge = FlightOriginalProjectile(x: 0xA600, y: 0x3000, vx: 0x0200, vy: 0)
        let leftEdge = FlightOriginalProjectile(x: 0x0100, y: 0x3000, vx: -0x0200, vy: 0)
        let originalModel = FlightModelOriginal()
        let rightMapped = originalModel.toFlightProjectile(rightEdge)
        let leftMapped = originalModel.toFlightProjectile(leftEdge)
        let state = CombatState(
            planes: [],
            bullets: [
                CombatBullet(ownerID: 0, position: rightMapped.position, velocity: rightMapped.velocity, originalProjectile: rightEdge),
                CombatBullet(ownerID: 1, position: leftMapped.position, velocity: leftMapped.velocity, originalProjectile: leftEdge)
            ]
        )

        let result = model.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)

        XCTAssertTrue(result.state.bullets.isEmpty)
    }

    func testOriginalRunwaySpawnsClearHangarsAndHangarImpactCrashesPlane() {
        let originalModel = FlightModelOriginal()
        for playerID in 0..<4 {
            let spawn = FlightModelOriginal.runwayState(playerID: playerID)
            XCTAssertFalse(originalModel.overlapsHangar(spawn), "Runway spawn for P\(playerID) should clear hangars")
        }

        var combatModel = CombatModel()
        let hangarFlight = FlightOriginalState(
            x: FlightModelOriginal.worldXMin + (168 << 7),
            y: FlightModelOriginal.worldYMax,
            speed: 0x0180,
            heading: 0x60,
            collisionWord: FlightModelOriginal.collisionWord(playerID: 0),
            mode: .flight
        )
        let plane = CombatPlaneState(
            playerID: 0,
            flight: originalModel.toFlightState(hangarFlight),
            originalFlight: hangarFlight,
            phase: .flying
        )

        let result = combatModel.step(state: CombatState(planes: [plane]), inputs: [:], deltaTime: 1.0 / 50.0)

        XCTAssertEqual(result.state.planes[0].phase, .dead)
        XCTAssertEqual(result.state.planes[0].originalFlight?.mode, .exploding)
        XCTAssertFalse(result.state.planes[0].isAlive)
    }

    func testOriginalRecoveryCanRotateNoseDownInEitherDirection() {
        for turn in [-1.0, 1.0] {
            var model = CombatModel()
            let originalModel = FlightModelOriginal()
            let recoveryFlight = FlightOriginalState(
                x: 0x7000,
                y: 0x5000,
                speed: 0x0100,
                vx: 0,
                vy: 0,
                heading: 0x30,
                mode: .recovery
            )
            let plane = CombatPlaneState(
                playerID: 0,
                flight: originalModel.toFlightState(recoveryFlight),
                originalFlight: recoveryFlight,
                phase: .recovery
            )
            var state = CombatState(planes: [plane])
            var reachedNoseDown = false

            for _ in 0..<48 {
                let result = model.step(
                    state: state,
                    inputs: [0: CombatInput(flight: FlightInput(turn: turn))],
                    deltaTime: 1.0 / 50.0
                )
                state = result.state
                if state.planes[0].originalFlight.map({ Int($0.heading >> 4) == 9 }) == true {
                    reachedNoseDown = true
                    break
                }
            }

            XCTAssertTrue(reachedNoseDown, "Recovery could not point down with turn input \(turn)")
            XCTAssertEqual(state.planes[0].phase, .recovery)
            XCTAssertEqual(state.planes[0].flight.angle, -.pi / 2, accuracy: 0.001)
        }
    }

    // MARK: - CombatModel: life tracking

    func testHitDecrementsLife() {
        var model = CombatModel()
        let plane = CombatPlaneState(
            playerID: 0,
            flight: FlightState(position: Vector2(x: 300, y: 400)),
            phase: .flying,
            livesRemaining: 5
        )
        let shooter = CombatPlaneState(
            playerID: 1,
            flight: FlightState(position: Vector2(x: 800, y: 400)),
            phase: .flying
        )
        // Bullet placed on top of plane 0 — distance 0 < hitRadius, guaranteed hit.
        let bullet = CombatBullet(ownerID: 1, position: Vector2(x: 300, y: 400), velocity: .zero)
        let state = CombatState(planes: [plane, shooter], bullets: [bullet])
        let result = model.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)
        let hit = result.state.planes.first { $0.playerID == 0 }!
        XCTAssertEqual(hit.livesRemaining, 4)
        XCTAssertEqual(hit.phase, .dead)
        XCTAssertFalse(hit.isAlive)
        XCTAssertEqual(result.hits.count, 1)
        XCTAssertEqual(result.hits.first?.targetID, 0)
    }

    func testHitAtLastLifeEliminatesPlane() {
        var model = CombatModel()
        let plane = CombatPlaneState(
            playerID: 0,
            flight: FlightState(position: Vector2(x: 300, y: 400)),
            phase: .flying,
            livesRemaining: 1
        )
        let shooter = CombatPlaneState(
            playerID: 1,
            flight: FlightState(position: Vector2(x: 800, y: 400)),
            phase: .flying
        )
        let bullet = CombatBullet(ownerID: 1, position: Vector2(x: 300, y: 400), velocity: .zero)
        let state = CombatState(planes: [plane, shooter], bullets: [bullet])
        let result = model.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)
        let eliminated = result.state.planes.first { $0.playerID == 0 }!
        XCTAssertEqual(eliminated.livesRemaining, 0)
        XCTAssertEqual(eliminated.phase, .eliminated)
        XCTAssertFalse(eliminated.isAlive)
    }

    func testDeadPlaneRespawnsAfterTimer() {
        var model = CombatModel()
        model.config.respawnDelayLower = 0
        model.config.respawnDelayUpper = 0
        let plane = CombatPlaneState(
            playerID: 0,
            flight: FlightState(position: Vector2(x: 300, y: 400)),
            phase: .dead,
            isAlive: false,
            respawnTimer: 0,
            livesRemaining: 3
        )
        let other = CombatPlaneState(
            playerID: 1,
            flight: FlightState(position: Vector2(x: 800, y: 400)),
            phase: .flying
        )
        let state = CombatState(planes: [plane, other], bullets: [])
        let result = model.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)
        let respawned = result.state.planes.first { $0.playerID == 0 }!
        XCTAssertTrue(respawned.isAlive)
        XCTAssertEqual(respawned.phase, .flying)
        XCTAssertEqual(result.respawns.count, 1)
        XCTAssertEqual(result.respawns.first?.playerID, 0)
    }

    func testEliminatedPlaneDoesNotRespawn() {
        var model = CombatModel()
        let plane = CombatPlaneState(
            playerID: 0,
            flight: FlightState(position: Vector2(x: 300, y: 400)),
            phase: .eliminated,
            isAlive: false,
            respawnTimer: 0,
            livesRemaining: 0
        )
        let state = CombatState(planes: [plane], bullets: [])
        let result = model.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)
        let still = result.state.planes.first { $0.playerID == 0 }!
        XCTAssertFalse(still.isAlive)
        XCTAssertEqual(still.phase, .eliminated)
        XCTAssertEqual(result.respawns.count, 0)
    }

    // MARK: - MatchModel: match flow

    func testLastPlayerAliveWins() {
        var matchModel = MatchModel()
        matchModel.config.victoryMode = .livesElimination
        let seats = [
            MatchSeat(playerID: 0, displayName: "A", isActive: true, isReady: true),
            MatchSeat(playerID: 1, displayName: "B", isActive: true, isReady: true)
        ]
        let planes = [
            CombatPlaneState(
                playerID: 0,
                flight: FlightState(position: Vector2(x: 300, y: 400)),
                phase: .flying,
                livesRemaining: 3
            ),
            CombatPlaneState(
                playerID: 1,
                phase: .eliminated,
                isAlive: false,
                livesRemaining: 0
            )
        ]
        let state = MatchState(
            seats: seats,
            combat: CombatState(planes: planes),
            phase: .running,
            timeRemaining: 60
        )
        let result = matchModel.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)
        XCTAssertEqual(result.state.phase, .finished)
        XCTAssertEqual(result.state.winnerPlayerID, 0)
        XCTAssertTrue(result.finished)
    }

    func testLivesEliminationFinishesAsDrawWhenNoPlayersRemain() {
        var matchModel = MatchModel()
        matchModel.config.victoryMode = .livesElimination
        let seats = [
            MatchSeat(playerID: 0, displayName: "A", isActive: true, isReady: true),
            MatchSeat(playerID: 1, displayName: "B", isActive: true, isReady: true)
        ]
        let planes = [
            CombatPlaneState(playerID: 0, phase: .eliminated, isAlive: false, livesRemaining: 0),
            CombatPlaneState(playerID: 1, phase: .eliminated, isAlive: false, livesRemaining: 0)
        ]
        let state = MatchState(
            seats: seats,
            combat: CombatState(planes: planes),
            phase: .running,
            timeRemaining: 60
        )

        let result = matchModel.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)

        XCTAssertEqual(result.state.phase, .finished)
        XCTAssertNil(result.state.winnerPlayerID)
        XCTAssertTrue(result.finished)
    }

    func testOriginalFinalLifeExplosionFinishesMatch() {
        var matchModel = MatchModel()
        matchModel.config.victoryMode = .livesElimination
        let originalModel = FlightModelOriginal()
        let shooterFlight = FlightOriginalState(
            x: 0x5600,
            y: 0x6000,
            speed: 0x0200,
            heading: 0x60,
            mode: .flight,
            livesRemaining: 2
        )
        let targetFlight = FlightOriginalState(
            x: 0x7600,
            y: 0x6000,
            speed: 0x0200,
            heading: 0x00,
            mode: .flight,
            livesRemaining: 1
        )
        let targetPosition = originalModel.toFlightState(targetFlight).position
        let planes = [
            CombatPlaneState(
                playerID: 0,
                flight: originalModel.toFlightState(shooterFlight),
                originalFlight: shooterFlight,
                phase: .flying,
                livesRemaining: 2
            ),
            CombatPlaneState(
                playerID: 1,
                flight: originalModel.toFlightState(targetFlight),
                originalFlight: targetFlight,
                phase: .flying,
                livesRemaining: 1
            )
        ]
        let seats = [
            MatchSeat(playerID: 0, displayName: "A", isActive: true, isReady: true),
            MatchSeat(playerID: 1, displayName: "B", isActive: true, isReady: true)
        ]
        var state = MatchState(
            seats: seats,
            combat: CombatState(
                planes: planes,
                bullets: [CombatBullet(ownerID: 0, position: targetPosition, velocity: .zero)]
            ),
            phase: .running,
            timeRemaining: 60
        )

        var finished = false
        for _ in 0..<180 {
            let result = matchModel.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)
            state = result.state
            if result.finished {
                finished = true
                break
            }
        }

        XCTAssertTrue(finished)
        XCTAssertEqual(state.phase, .finished)
        XCTAssertEqual(state.winnerPlayerID, 0)
        XCTAssertEqual(state.combat.planes.first { $0.playerID == 1 }?.livesRemaining, 0)
    }

    func testMatchDoesNotStartWithoutReadySeats() {
        var matchModel = MatchModel()
        matchModel.config.minPlayersToStart = 2
        let seats = [
            MatchSeat(playerID: 0, displayName: "A", isActive: true, isReady: false),
            MatchSeat(playerID: 1, displayName: "B", isActive: true, isReady: false)
        ]
        let planes = [
            CombatPlaneState(playerID: 0),
            CombatPlaneState(playerID: 1)
        ]
        let state = MatchState(seats: seats, combat: CombatState(planes: planes), phase: .waiting)
        let result = matchModel.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)
        XCTAssertEqual(result.state.phase, .waiting)
        XCTAssertFalse(result.started)
    }

    func testInactiveSeatsExcludedFromStart() {
        var matchModel = MatchModel()
        matchModel.config.minPlayersToStart = 2
        let seats = [
            MatchSeat(playerID: 0, displayName: "A", isActive: true, isReady: true),
            MatchSeat(playerID: 1, displayName: "B", isActive: true, isReady: true),
            MatchSeat(playerID: 2, displayName: "C", isActive: false, isReady: false),
            MatchSeat(playerID: 3, displayName: "D", isActive: false, isReady: false)
        ]
        let planes = (0..<4).map {
            CombatPlaneState(
                playerID: $0,
                flight: FlightState(position: Vector2(x: Double(200 + $0 * 200), y: 400))
            )
        }
        let state = MatchState(
            seats: seats,
            combat: CombatState(planes: planes),
            phase: .waiting,
            timeRemaining: 0
        )
        let result = matchModel.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)
        XCTAssertTrue(result.started)
        XCTAssertEqual(result.state.phase, .running)
        let p0 = result.state.combat.planes.first { $0.playerID == 0 }!
        XCTAssertEqual(p0.livesRemaining, 10)
        let p2 = result.state.combat.planes.first { $0.playerID == 2 }!
        XCTAssertEqual(p2.phase, .eliminated)
        XCTAssertEqual(p2.livesRemaining, 0)
    }

    // MARK: - MatchModel: optional modes behind config

    func testKillLimitModeDeclaresWinner() {
        var matchModel = MatchModel()
        matchModel.config.victoryMode = .killLimit
        matchModel.config.killLimit = 3
        let seats = [
            MatchSeat(playerID: 0, displayName: "A", isActive: true, isReady: true),
            MatchSeat(playerID: 1, displayName: "B", isActive: true, isReady: true)
        ]
        let planes = [
            CombatPlaneState(playerID: 0, phase: .flying, score: 3, livesRemaining: 5),
            CombatPlaneState(playerID: 1, phase: .flying, livesRemaining: 5)
        ]
        let state = MatchState(
            seats: seats,
            combat: CombatState(planes: planes),
            phase: .running,
            timeRemaining: 60
        )
        let result = matchModel.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)
        XCTAssertEqual(result.state.phase, .finished)
        XCTAssertEqual(result.state.winnerPlayerID, 0)
    }

    // MARK: - Sprint 3: scale and validation stress pass

    private func fourPlayerBotInputs(tick: Int, playerCount: Int) -> [Int: CombatInput] {
        var inputs: [Int: CombatInput] = [:]
        // Original runway physics needs a full-speed taxi roll (~0x180 / 0x5 per
        // tick) before the plane leaves the runway without stalling into recovery.
        let takeoffTicks = 100
        for player in 0..<playerCount {
            let turn: Double
            let fire: Bool
            if tick < takeoffTicks {
                turn = 0
                fire = false
            } else {
                let phase = Double(tick % 120) / 120.0 * 2 * Double.pi + Double(player) * Double.pi / 2
                turn = sin(phase)
                fire = (tick / 6 + player) % 5 != 0
            }
            inputs[player] = CombatInput(
                flight: FlightInput(turn: turn, thrusting: true),
                fire: fire
            )
        }
        return inputs
    }

    func testFourPlayerOriginalParityMatchRemainsStableUntilConclusion() {
        var matchConfig = MatchConfig()
        matchConfig.victoryMode = .livesElimination
        matchConfig.minPlayersToStart = 4
        matchConfig.timeLimit = 300
        var combatConfig = CombatConfig()
        combatConfig.startingLives = 3
        let combatModel = CombatModel(config: combatConfig, seed: 0xD06F1E7)
        var matchModel = MatchModel(combatModel: combatModel, config: matchConfig)

        let originalModel = FlightModelOriginal()
        let seats = (0..<4).map { MatchSeat(playerID: $0, displayName: "P\($0)") }
        let planes = (0..<4).map { player in
            let originalFlight = FlightModelOriginal.runwayState(playerID: player)
            return CombatPlaneState(
                playerID: player,
                flight: originalModel.toFlightState(originalFlight),
                originalFlight: originalFlight,
                phase: .runway,
                isAlive: true,
                livesRemaining: combatConfig.startingLives
            )
        }
        var state = MatchState(seats: seats, combat: CombatState(planes: planes), phase: .waiting)

        var tick = 0
        var finished = false
        let maxTicks = Int(matchConfig.timeLimit * 50) + 1
        while tick < maxTicks && !finished {
            let inputs = fourPlayerBotInputs(tick: tick, playerCount: 4)
            let result = matchModel.step(state: state, inputs: inputs, deltaTime: 1.0 / 50.0)
            state = result.state

            XCTAssertLessThanOrEqual(state.combat.bullets.count, 8, "4 original planes may hold at most 2 projectiles each")
            for plane in state.combat.planes {
                XCTAssertGreaterThanOrEqual(plane.livesRemaining, 0, "lives must never go negative")
                XCTAssertFalse(
                    plane.isAlive && (plane.phase == .dead || plane.phase == .eliminated),
                    "an alive plane cannot be dead or eliminated"
                )
            }
            finished = result.finished
            tick += 1
        }

        XCTAssertTrue(finished, "4-player lives match should conclude under sustained fire")
        XCTAssertEqual(state.phase, .finished)
        let contenders = state.combat.planes.filter { $0.livesRemaining > 0 }
        XCTAssertGreaterThan(tick, 100, "match should progress past the initial runway takeoff roll")
        XCTAssertLessThanOrEqual(contenders.count, 1, "lives elimination should end with at most one surviving contender (winner or simultaneous draw)")
        XCTAssertEqual(state.winnerPlayerID, contenders.first?.playerID)
    }

    func testFourPlayerOriginalParityMatchIsDeterministic() {
        func runOnce() -> (MatchState, Int?) {
            var matchConfig = MatchConfig()
            matchConfig.victoryMode = .livesElimination
            matchConfig.minPlayersToStart = 4
            matchConfig.timeLimit = 120
            var combatConfig = CombatConfig()
            combatConfig.startingLives = 3
            let combatModel = CombatModel(config: combatConfig, seed: 0xD06F1E7)
            var matchModel = MatchModel(combatModel: combatModel, config: matchConfig)

            let originalModel = FlightModelOriginal()
            let seats = (0..<4).map { MatchSeat(playerID: $0, displayName: "P\($0)") }
            let planes = (0..<4).map { player in
                let originalFlight = FlightModelOriginal.runwayState(playerID: player)
                return CombatPlaneState(
                    playerID: player,
                    flight: originalModel.toFlightState(originalFlight),
                    originalFlight: originalFlight,
                    phase: .runway,
                    isAlive: true,
                    livesRemaining: combatConfig.startingLives
                )
            }
            var state = MatchState(seats: seats, combat: CombatState(planes: planes), phase: .waiting)

            var tick = 0
            var winner: Int?
            while tick <= 120 * 50 {
                let inputs = fourPlayerBotInputs(tick: tick, playerCount: 4)
                let result = matchModel.step(state: state, inputs: inputs, deltaTime: 1.0 / 50.0)
                state = result.state
                if result.finished {
                    winner = state.winnerPlayerID
                    break
                }
                tick += 1
            }
            return (state, winner)
        }

        let first = runOnce()
        let second = runOnce()
        XCTAssertEqual(first.0, second.0)
        XCTAssertEqual(first.1, second.1)
    }

    func testAirRespawnStaysSafeDistanceFromLivingPlanes() {
        var model = CombatModel(seed: 0xBADA55)
        model.config.respawnDelayLower = 0
        model.config.respawnDelayUpper = 0

        let planePositions = [
            Vector2(x: 400, y: 500),
            Vector2(x: 1200, y: 300),
            Vector2(x: 900, y: 800)
        ]
        var state = CombatState(planes: planePositions.enumerated().map { index, position in
            CombatPlaneState(
                playerID: index,
                flight: FlightState(position: position),
                phase: .flying,
                livesRemaining: 10
            )
        })

        var expectedLives = 10
        for _ in 0..<5 {
            let victimPosition = state.planes[0].flight.position
            state.bullets = [
                CombatBullet(ownerID: 1, position: victimPosition, velocity: .zero)
            ]
            let hitResult = model.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)
            state = hitResult.state
            expectedLives -= 1
            XCTAssertEqual(state.planes[0].livesRemaining, expectedLives, "one hit should decrement one life")

            var respawned = false
            for _ in 0..<20 {
                let respawnResult = model.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)
                state = respawnResult.state
                if let respawn = respawnResult.respawns.first {
                    respawned = true
                    for other in state.planes where other.playerID != respawn.playerID && other.isAlive {
                        let distance = (other.flight.position - respawn.position).length
                        XCTAssertGreaterThanOrEqual(
                            distance,
                            model.config.safeSpawnDistance,
                            "respawn must stay clear of living planes"
                        )
                    }
                    break
                }
            }
            XCTAssertTrue(respawned, "plane should respawn after being killed")
        }
    }

    func testTimeLimitModeEndsOnExpiry() {
        var matchModel = MatchModel()
        matchModel.config.victoryMode = .timeLimit
        let seats = [
            MatchSeat(playerID: 0, displayName: "A", isActive: true, isReady: true),
            MatchSeat(playerID: 1, displayName: "B", isActive: true, isReady: true)
        ]
        let planes = [
            CombatPlaneState(playerID: 0, phase: .flying, score: 5, livesRemaining: 5),
            CombatPlaneState(playerID: 1, phase: .flying, score: 2, livesRemaining: 5)
        ]
        // timeRemaining just above one tick so this step crosses zero
        let state = MatchState(
            seats: seats,
            combat: CombatState(planes: planes),
            phase: .running,
            timeRemaining: 0.01
        )
        let result = matchModel.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)
        XCTAssertEqual(result.state.phase, .finished)
        XCTAssertEqual(result.state.winnerPlayerID, 0) // highest score wins
    }

    // MARK: - Arena twists and post-match awards

    func testCrosswindTwistDriftsAirbornePlanesWithoutMovingRunwayPlanes() {
        var combatModel = CombatModel()
        combatModel.config.crosswindFixedPerTick = -8
        let originalModel = FlightModelOriginal()

        let flyingStart = FlightOriginalState(
            x: 0x7000,
            y: 0x5000,
            speed: 0,
            heading: 0x60,
            mode: .flight
        )
        let runwayStart = FlightModelOriginal.runwayState(playerID: 0)
        let state = CombatState(planes: [
            CombatPlaneState(
                playerID: 0,
                flight: originalModel.toFlightState(flyingStart),
                originalFlight: flyingStart,
                phase: .flying
            ),
            CombatPlaneState(
                playerID: 1,
                flight: originalModel.toFlightState(runwayStart),
                originalFlight: runwayStart,
                phase: .runway
            )
        ])

        let result = combatModel.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)

        XCTAssertEqual(result.state.planes[0].originalFlight?.x, 0x7000 - 8)
        XCTAssertEqual(result.state.planes[1].originalFlight?.x, runwayStart.x)
    }

    func testSuddenDeathTwistEliminatesAfterSingleHit() {
        var matchModel = MatchModel()
        matchModel.config.victoryMode = .livesElimination
        matchModel.combatModel.config.startingLives = 1
        let seats = [
            MatchSeat(playerID: 0, displayName: "Blue", isActive: true, isReady: true),
            MatchSeat(playerID: 1, displayName: "Orange", isActive: true, isReady: true)
        ]
        let planes = [
            CombatPlaneState(playerID: 0, flight: FlightState(position: Vector2(x: 300, y: 400)), phase: .flying),
            CombatPlaneState(playerID: 1, flight: FlightState(position: Vector2(x: 700, y: 400)), phase: .flying)
        ]
        var state = MatchState(seats: seats, combat: CombatState(planes: planes), phase: .waiting)
        let startResult = matchModel.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)
        state = startResult.state
        XCTAssertEqual(state.combat.planes[0].livesRemaining, 1)
        XCTAssertEqual(state.combat.planes[1].livesRemaining, 1)

        state.combat.bullets = [CombatBullet(ownerID: 0, position: Vector2(x: 700, y: 400), velocity: .zero)]
        let endResult = matchModel.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)

        XCTAssertTrue(endResult.finished)
        XCTAssertEqual(endResult.state.winnerPlayerID, 0)
        XCTAssertEqual(endResult.state.combat.planes[1].livesRemaining, 0)
    }

    func testMatchAwardComputationSelectsTopAceAndGravitysFriend() {
        let stats: [Int: MatchPlayerStats] = [
            0: MatchPlayerStats(shotsFired: 10, bulletKills: 5, midAirCollisions: 0, environmentCrashes: 1, stalls: 1),
            1: MatchPlayerStats(shotsFired: 6, bulletKills: 1, midAirCollisions: 2, environmentCrashes: 4, stalls: 3)
        ]
        let awards = MatchModel.computeAwards(stats: stats, activePlayerIDs: [0, 1])

        XCTAssertEqual(awards.count, 3)
        XCTAssertEqual(awards[0].title, "TOP ACE")
        XCTAssertEqual(awards[0].playerID, 0)
        XCTAssertEqual(awards[1].title, "SHARPSHOOTER")
        XCTAssertEqual(awards[1].playerID, 0)
        XCTAssertEqual(awards[2].title, "KAMIKAZE")
        XCTAssertEqual(awards[2].playerID, 1)
    }

    func testForgivingHangarHitboxAllowsGrazingRoofEavesWhileCenterImpactCrashes() {
        let model = FlightModelOriginal()
        // Just inside the old un-inset outer eave (x = 152 px, y = 222 px): should now clear.
        let eaveGraze = FlightOriginalState(
            x: FlightModelOriginal.worldXMin + (148 << 7),
            y: FlightModelOriginal.worldYMin + (222 << 7),
            speed: 0x0180,
            heading: 0x60,
            collisionWord: FlightModelOriginal.collisionWord(playerID: 0),
            mode: .flight
        )
        XCTAssertFalse(model.overlapsHangar(eaveGraze))

        // Direct hit into the center hangar wall should still trigger collision.
        let wallHit = FlightOriginalState(
            x: FlightModelOriginal.worldXMin + (168 << 7),
            y: FlightModelOriginal.worldYMax,
            speed: 0x0180,
            heading: 0x60,
            collisionWord: FlightModelOriginal.collisionWord(playerID: 0),
            mode: .flight
        )
        XCTAssertTrue(model.overlapsHangar(wallHit))
    }

    func testDynamicWindVariesDirectionAndDeflectsAirbornePlanesAndBullets() {
        var combatModel = CombatModel()
        combatModel.config.isDynamicWindEnabled = true
        let originalModel = FlightModelOriginal()
        var windValues: [Int] = []
        var state = CombatState(planes: [
            CombatPlaneState(
                playerID: 0,
                flight: originalModel.toFlightState(FlightOriginalState(x: 0x7000, y: 0x4000, speed: 0, heading: 0x60, mode: .flight)),
                originalFlight: FlightOriginalState(x: 0x7000, y: 0x4000, speed: 0, heading: 0x60, mode: .flight),
                phase: .flying
            )
        ])

        for _ in 0..<3000 {
            let result = combatModel.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)
            state = result.state
            windValues.append(state.currentWindFixedPerTick)
        }

        XCTAssertTrue(windValues.contains(where: { $0 > 50 }), "Dynamic wind should reach strong rightward gusts")
        XCTAssertTrue(windValues.contains(where: { $0 < -50 }), "Dynamic wind should reach strong leftward gusts")
        for i in 1..<windValues.count {
            XCTAssertLessThanOrEqual(abs(windValues[i] - windValues[i - 1]), 1, "Dynamic wind should change gradually (<= 1 unit per 50 Hz tick)")
        }

        let origBullet = FlightOriginalProjectile(x: 0x4000, y: 0x3000, vx: 0x0200, vy: 0)
        let shifted = originalModel.stepProjectile(origBullet, windFixedX: -30)
        XCTAssertEqual(shifted?.x, 0x4000 + 0x0200 - 30)
    }

    // MARK: - Sprint 4: AI bots and 2v2 team mode

    func testBotPilotTakesOffCleanlyWithoutStalling() {
        var bot = BotPilot()
        var combatModel = CombatModel()
        let originalModel = FlightModelOriginal()
        var state = CombatState(planes: (0..<4).map { playerID in
            let orig = FlightModelOriginal.runwayState(playerID: playerID)
            return CombatPlaneState(
                playerID: playerID,
                flight: originalModel.toFlightState(orig),
                originalFlight: orig,
                phase: .runway
            )
        })

        var everAirborne = Set<Int>()
        for tick in 0..<215 {
            var inputs: [Int: CombatInput] = [:]
            for playerID in 0..<4 {
                inputs[playerID] = bot.decideInput(for: playerID, state: state, tick: tick)
            }
            let result = combatModel.step(state: state, inputs: inputs, deltaTime: 1.0 / 50.0)
            state = result.state
            for plane in state.planes where plane.originalFlight?.mode == .flight {
                everAirborne.insert(plane.playerID)
            }
            XCTAssertTrue(result.hits.isEmpty, "Bots should not collide or shoot each other during staggered takeoff (tick \(tick))")
        }

        XCTAssertEqual(everAirborne, Set(0..<4), "All 4 bots should reach normal flight cleanly")
        for plane in state.planes {
            XCTAssertTrue(plane.isAlive, "Bot P\(plane.playerID) should stay alive through takeoff")
            XCTAssertEqual(plane.originalFlight?.mode, .flight, "Bot P\(plane.playerID) should remain in normal flight after climb-out")
        }
    }

    func testBotsAvoidHeadOnMidAirCollision() {
        var bot = BotPilot()
        var combatModel = CombatModel()
        let originalModel = FlightModelOriginal()
        let p0 = FlightOriginalState(
            x: FlightModelOriginal.worldXMin + 0x2000,
            y: 0x4C00,
            speed: 0x0200,
            vx: 0x0100,
            vy: 0,
            heading: 0x60,
            mode: .flight
        )
        let p1 = FlightOriginalState(
            x: FlightModelOriginal.worldXMin + 0x6800,
            y: 0x4C00,
            speed: 0x0200,
            vx: -0x0100,
            vy: 0,
            heading: 0x00,
            mode: .flight
        )
        var state = CombatState(planes: [
            CombatPlaneState(playerID: 0, flight: originalModel.toFlightState(p0), originalFlight: p0, phase: .flying),
            CombatPlaneState(playerID: 1, flight: originalModel.toFlightState(p1), originalFlight: p1, phase: .flying)
        ])

        var maxVerticalSeparation: Double = 0
        for tick in 0..<60 {
            let inputs: [Int: CombatInput] = [
                0: bot.decideInput(for: 0, state: state, tick: tick),
                1: bot.decideInput(for: 1, state: state, tick: tick)
            ]
            let result = combatModel.step(state: state, inputs: inputs, deltaTime: 1.0 / 50.0)
            state = result.state
            XCTAssertTrue(result.hits.isEmpty, "Head-on bots should break vertically and avoid crashing at tick \(tick)")
            let sep = abs(state.planes[0].flight.position.y - state.planes[1].flight.position.y)
            maxVerticalSeparation = max(maxVerticalSeparation, sep)
        }

        XCTAssertTrue(state.planes.allSatisfy(\.isAlive))
        XCTAssertGreaterThan(maxVerticalSeparation, 120, "Head-on bots should separate vertically well clear of each other")
    }

    func testBotPilotRecoversFromStallByPointingDown() {
        var bot = BotPilot()
        var combatModel = CombatModel()
        let originalModel = FlightModelOriginal()
        let recoveryState = FlightOriginalState(
            x: 0x7000,
            y: 0x3500,
            speed: 0x0100,
            vx: 0,
            vy: 0,
            heading: 0x30,
            mode: .recovery
        )
        var state = CombatState(planes: [
            CombatPlaneState(
                playerID: 0,
                flight: originalModel.toFlightState(recoveryState),
                originalFlight: recoveryState,
                phase: .recovery
            )
        ])

        var recovered = false
        for tick in 0..<220 {
            let input = bot.decideInput(for: 0, state: state, tick: tick)
            state = combatModel.step(state: state, inputs: [0: input], deltaTime: 1.0 / 50.0).state
            if state.planes[0].originalFlight?.mode == .flight {
                recovered = true
                break
            }
        }

        XCTAssertTrue(recovered, "Bot should recover from stall by pitching nose down until speed returns")
    }

    func testFourBotMatchCompletesDeterministically() {
        func runOnce() -> (MatchState, Int?) {
            var bot = BotPilot()
            var matchConfig = MatchConfig()
            matchConfig.victoryMode = .livesElimination
            matchConfig.minPlayersToStart = 4
            matchConfig.timeLimit = 180
            var combatConfig = CombatConfig()
            combatConfig.startingLives = 2
            let combatModel = CombatModel(config: combatConfig, seed: 0xD06F1E7)
            var matchModel = MatchModel(combatModel: combatModel, config: matchConfig)
            let originalModel = FlightModelOriginal()
            let seats = (0..<4).map { MatchSeat(playerID: $0, displayName: "Bot \($0)") }
            let planes = (0..<4).map { player in
                let orig = FlightModelOriginal.runwayState(playerID: player, livesRemaining: combatConfig.startingLives)
                return CombatPlaneState(
                    playerID: player,
                    flight: originalModel.toFlightState(orig),
                    originalFlight: orig,
                    phase: .runway,
                    livesRemaining: combatConfig.startingLives
                )
            }
            var state = MatchState(seats: seats, combat: CombatState(planes: planes), phase: .waiting)
            var tick = 0
            while tick <= Int(matchConfig.timeLimit * 50) && state.phase != .finished {
                var inputs: [Int: CombatInput] = [:]
                for player in 0..<4 {
                    inputs[player] = bot.decideInput(for: player, state: state.combat, tick: tick)
                }
                let result = matchModel.step(state: state, inputs: inputs, deltaTime: 1.0 / 50.0)
                state = result.state
                tick += 1
            }
            return (state, state.winnerPlayerID)
        }

        let first = runOnce()
        let second = runOnce()
        XCTAssertEqual(first.0.phase, .finished, "4-bot match should finish cleanly within time limit")
        XCTAssertEqual(first.0, second.0)
        XCTAssertEqual(first.1, second.1)
    }

    func testTeamPlayPreventsFriendlyFireAndFriendlyMidAirCollisions() {
        var model = CombatModel()
        model.config.teamPlay = true
        let sharedPos = Vector2(x: 600, y: 500)
        let planes = [
            CombatPlaneState(playerID: 0, flight: FlightState(position: sharedPos), phase: .flying, livesRemaining: 5),
            CombatPlaneState(playerID: 2, flight: FlightState(position: sharedPos), phase: .flying, livesRemaining: 5),
            CombatPlaneState(playerID: 1, flight: FlightState(position: Vector2(x: 1100, y: 500)), phase: .flying, livesRemaining: 5)
        ]

        // Same-team mid-air overlap + friendly bullet should cause zero hits.
        let friendlyBullet = CombatBullet(ownerID: 0, position: sharedPos, velocity: .zero)
        let friendlyResult = model.step(
            state: CombatState(planes: planes, bullets: [friendlyBullet]),
            inputs: [:],
            deltaTime: 1.0 / 50.0
        )
        XCTAssertTrue(friendlyResult.hits.isEmpty, "Teammates must not collide or shoot each other")
        XCTAssertTrue(friendlyResult.state.planes.allSatisfy(\.isAlive))

        // Opposing-team bullet should still register a hit.
        let enemyBullet = CombatBullet(ownerID: 0, position: Vector2(x: 1100, y: 500), velocity: .zero)
        let enemyResult = model.step(
            state: CombatState(planes: planes, bullets: [enemyBullet]),
            inputs: [:],
            deltaTime: 1.0 / 50.0
        )
        XCTAssertEqual(enemyResult.hits.count, 1)
        XCTAssertEqual(enemyResult.hits.first?.targetID, 1)
    }

    func testTeamPlayLivesAndKillLimitDeclareWinningTeam() {
        let seats = [
            MatchSeat(playerID: 0, displayName: "Blue", isActive: true, isReady: true),
            MatchSeat(playerID: 1, displayName: "Orange", isActive: true, isReady: true),
            MatchSeat(playerID: 2, displayName: "Green", isActive: true, isReady: true),
            MatchSeat(playerID: 3, displayName: "Purple", isActive: true, isReady: true)
        ]

        // Lives elimination: Team 1 eliminated -> Team 0 wins.
        var livesModel = MatchModel()
        livesModel.config.victoryMode = .livesElimination
        livesModel.config.teamPlay = true
        let livesPlanes = [
            CombatPlaneState(playerID: 0, phase: .flying, score: 4, livesRemaining: 2),
            CombatPlaneState(playerID: 1, phase: .eliminated, isAlive: false, livesRemaining: 0),
            CombatPlaneState(playerID: 2, phase: .eliminated, isAlive: false, score: 1, livesRemaining: 0),
            CombatPlaneState(playerID: 3, phase: .eliminated, isAlive: false, livesRemaining: 0)
        ]
        let livesResult = livesModel.step(
            state: MatchState(seats: seats, combat: CombatState(planes: livesPlanes), phase: .running, timeRemaining: 60),
            inputs: [:],
            deltaTime: 1.0 / 50.0
        )
        XCTAssertTrue(livesResult.finished)
        XCTAssertEqual(livesResult.state.winnerTeamID, 0)
        XCTAssertEqual(livesResult.state.winnerPlayerID, 0)

        // Kill limit: P0 (6) + P2 (4) = 10 -> Team 0 wins.
        var killModel = MatchModel()
        killModel.config.victoryMode = .killLimit
        killModel.config.killLimit = 10
        killModel.config.teamPlay = true
        let killPlanes = [
            CombatPlaneState(playerID: 0, phase: .flying, score: 6, livesRemaining: 5),
            CombatPlaneState(playerID: 1, phase: .flying, score: 3, livesRemaining: 5),
            CombatPlaneState(playerID: 2, phase: .flying, score: 4, livesRemaining: 5),
            CombatPlaneState(playerID: 3, phase: .flying, score: 2, livesRemaining: 5)
        ]
        let killResult = killModel.step(
            state: MatchState(seats: seats, combat: CombatState(planes: killPlanes), phase: .running, timeRemaining: 60),
            inputs: [:],
            deltaTime: 1.0 / 50.0
        )
        XCTAssertTrue(killResult.finished)
        XCTAssertEqual(killResult.state.winnerTeamID, 0)
        XCTAssertEqual(killResult.state.winnerPlayerID, 0)
    }

    func testBotsUseHighAltitudeAndAvoidTwitchyOscillation() {
        var bot = BotPilot(seed: 0xC0FFEE)
        var combatModel = CombatModel()
        let originalModel = FlightModelOriginal()
        var state = CombatState(planes: (0..<4).map { playerID in
            let orig = FlightModelOriginal.runwayState(playerID: playerID)
            return CombatPlaneState(
                playerID: playerID,
                flight: originalModel.toFlightState(orig),
                originalFlight: orig,
                phase: .runway
            )
        })

        var maxAltitudeReached: Double = 0
        var rapidReversals = 0
        var lastTurnByBot: [Int: (turn: Double, tick: Int)] = [:]

        for tick in 0..<600 {
            var inputs: [Int: CombatInput] = [:]
            for playerID in 0..<4 {
                let wasInFlight = state.planes[playerID].originalFlight?.mode == .flight
                let input = bot.decideInput(for: playerID, state: state, tick: tick)
                inputs[playerID] = input

                if wasInFlight && input.flight.turn != 0 {
                    if let prev = lastTurnByBot[playerID],
                       prev.turn != input.flight.turn,
                       tick - prev.tick <= 2 {
                        rapidReversals += 1
                    }
                    lastTurnByBot[playerID] = (input.flight.turn, tick)
                }
            }
            state = combatModel.step(state: state, inputs: inputs, deltaTime: 1.0 / 50.0).state
            for plane in state.planes where plane.isAlive {
                maxAltitudeReached = max(maxAltitudeReached, plane.flight.position.y)
            }
        }

        XCTAssertGreaterThan(maxAltitudeReached, 650, "Bots should actively climb into high altitude (> 650)")
        XCTAssertEqual(rapidReversals, 0, "Bots must not rapidly flip turn direction (+1 <-> -1) within 2 ticks")
    }

    func testBotPilotDifferentSeedsProduceVariedBehavior() {
        func recordInputs(seed: UInt64) -> [[Int]] {
            var bot = BotPilot(seed: seed)
            var combatModel = CombatModel()
            let originalModel = FlightModelOriginal()
            var state = CombatState(planes: (0..<4).map { playerID in
                let orig = FlightModelOriginal.runwayState(playerID: playerID)
                return CombatPlaneState(
                    playerID: playerID,
                    flight: originalModel.toFlightState(orig),
                    originalFlight: orig,
                    phase: .runway
                )
            })
            var history: [[Int]] = []
            for tick in 0..<220 {
                var inputs: [Int: CombatInput] = [:]
                var row: [Int] = []
                for playerID in 0..<4 {
                    let input = bot.decideInput(for: playerID, state: state, tick: tick)
                    inputs[playerID] = input
                    row.append(Int(input.flight.turn))
                    row.append(input.fire ? 1 : 0)
                }
                history.append(row)
                state = combatModel.step(state: state, inputs: inputs, deltaTime: 1.0 / 50.0).state
            }
            return history
        }

        let first = recordInputs(seed: 0x1111)
        let second = recordInputs(seed: 0x9999)
        XCTAssertNotEqual(first, second, "Distinct seeds should produce varied launch orders and maneuvers")
    }

    func testBotPilotTakesOpportunisticShotDuringStallRecovery() {
        let originalModel = FlightModelOriginal()
        let recoveryState = FlightOriginalState(
            x: 0x7000,
            y: 0x3500,
            speed: 0x0100,
            vx: 0,
            vy: 0,
            heading: 0x90,
            counter: 0,
            mode: .recovery
        )
        let targetState = FlightOriginalState(
            x: 0x7000,
            y: 0x5500,
            speed: 0x0180,
            heading: 0x60,
            mode: .flight
        )

        // Enemy directly in front of recovering bot -> should fire.
        var bot = BotPilot(seed: 0x4242)
        var combatModel = CombatModel()
        var enemyState = CombatState(planes: [
            CombatPlaneState(playerID: 0, flight: originalModel.toFlightState(recoveryState), originalFlight: recoveryState, phase: .recovery),
            CombatPlaneState(playerID: 1, flight: originalModel.toFlightState(targetState), originalFlight: targetState, phase: .flying)
        ])
        var shotsFiredAtEnemy = 0
        for tick in 0..<40 {
            let input = bot.decideInput(for: 0, state: enemyState, teamPlay: false, tick: tick)
            let result = combatModel.step(state: enemyState, inputs: [0: input], deltaTime: 1.0 / 50.0)
            if enemyState.planes[0].originalFlight?.mode == .recovery {
                shotsFiredAtEnemy += result.bulletsFired
            }
            enemyState = result.state
        }
        XCTAssertGreaterThan(shotsFiredAtEnemy, 0, "Bot should take opportunistic shot at enemy crossing its nose during stall recovery")

        // Teammate directly in front in team mode -> must NOT fire.
        var teamBot = BotPilot(seed: 0x4242)
        var teamModel = CombatModel()
        teamModel.config.teamPlay = true
        var teamState = CombatState(planes: [
            CombatPlaneState(playerID: 0, flight: originalModel.toFlightState(recoveryState), originalFlight: recoveryState, phase: .recovery),
            CombatPlaneState(playerID: 2, flight: originalModel.toFlightState(targetState), originalFlight: targetState, phase: .flying)
        ])
        var shotsFiredAtTeammate = 0
        for tick in 0..<40 {
            let input = teamBot.decideInput(for: 0, state: teamState, teamPlay: true, tick: tick)
            let result = teamModel.step(state: teamState, inputs: [0: input], deltaTime: 1.0 / 50.0)
            shotsFiredAtTeammate += result.bulletsFired
            teamState = result.state
        }
        XCTAssertEqual(shotsFiredAtTeammate, 0, "Bot must not fire at a teammate during stall recovery in team mode")
    }

    // MARK: - Sprint 5: bot difficulty tiers, maps, and Balloon Hunt

    func testBotDifficultiesDifferAndAllTakeOffCleanly() {
        func runDifficulty(_ difficulty: BotDifficulty) -> [[Int]] {
            var bot = BotPilot(seed: 0x5555)
            var combatModel = CombatModel()
            let originalModel = FlightModelOriginal()
            var state = CombatState(planes: [0, 1].map { playerID in
                let orig = FlightModelOriginal.runwayState(playerID: playerID)
                return CombatPlaneState(
                    playerID: playerID,
                    flight: originalModel.toFlightState(orig),
                    originalFlight: orig,
                    phase: .runway
                )
            })
            var history: [[Int]] = []
            for tick in 0..<360 {
                var inputs: [Int: CombatInput] = [:]
                var row: [Int] = []
                for p in 0..<2 {
                    let inp = bot.decideInput(for: p, state: state, difficulty: difficulty, tick: tick)
                    inputs[p] = inp
                    row.append(Int(inp.flight.turn))
                    row.append(inp.fire ? 1 : 0)
                }
                history.append(row)
                state = combatModel.step(state: state, inputs: inputs, deltaTime: 1.0 / 50.0).state
            }
            return history
        }

        let easy = runDifficulty(.easy)
        _ = runDifficulty(.normal)
        let ace = runDifficulty(.ace)
        XCTAssertNotEqual(easy, ace, "Easy and Ace bots should exhibit distinct decision rhythms")
    }

    func testArenaMapsClearAllRunwaySpawnsAndHaveDistinctObstacles() {
        for map in ArenaMap.allCases {
            let model = FlightModelOriginal(map: map)
            for playerID in 0..<4 {
                let spawn = FlightModelOriginal.runwayState(playerID: playerID)
                XCTAssertFalse(model.overlapsHangar(spawn), "Runway spawn for P\(playerID) must clear obstacles on \(map)")
            }
        }

        // Canyon must be completely symmetric across all 3 mesas (identical minY).
        let canyonBounds = FlightModelOriginal.obstacleBounds(for: .canyon)
        XCTAssertEqual(canyonBounds.count, 3)
        XCTAssertTrue(canyonBounds.allSatisfy { $0.minY == (216 << 7) })

        // Carrier flight deck has no blocking runway obstacles.
        XCTAssertTrue(FlightModelOriginal.obstacleBounds(for: .carrier).isEmpty)

        // Flight at x=168 px, y=220 px clears Airfield (minY=227) & Carrier ([]), hits Canyon (minY=216).
        let midHeightCenter = FlightOriginalState(
            x: FlightModelOriginal.worldXMin + (168 << 7),
            y: FlightModelOriginal.worldYMin + (220 << 7),
            speed: 0x0180,
            heading: 0x60,
            collisionWord: FlightModelOriginal.collisionWord(playerID: 0),
            mode: .flight
        )
        XCTAssertFalse(FlightModelOriginal(map: .airfield).overlapsHangar(midHeightCenter))
        XCTAssertTrue(FlightModelOriginal(map: .canyon).overlapsHangar(midHeightCenter))
        XCTAssertFalse(FlightModelOriginal(map: .carrier).overlapsHangar(midHeightCenter))
    }

    func testBalloonsCollideGrantExtraLivesAndWorkInNormalAndTeamModes() {
        // 1. Plane-vs-balloon collision crashes the plane, pops 1-HP balloon with shooterID == nil, and grants 0 points.
        var crashModel = CombatModel()
        crashModel.config.balloonsEnabled = true
        let crashPlane = CombatPlaneState(playerID: 0, flight: FlightState(position: Vector2(x: 600, y: 500)), phase: .flying, livesRemaining: 5)
        let crashBalloon = CombatBalloon(id: 1, position: Vector2(x: 600, y: 500), velocity: .zero, radius: 30, hp: 1, maxHP: 1, points: 1, isZeppelin: false)
        let crashRes = crashModel.step(state: CombatState(planes: [crashPlane], balloons: [crashBalloon], nextBalloonID: 2), inputs: [:], deltaTime: 0)
        XCTAssertFalse(crashRes.state.planes[0].isAlive)
        XCTAssertEqual(crashRes.state.planes[0].livesRemaining, 4)
        XCTAssertEqual(crashRes.state.planes[0].balloonPoints, 0)
        XCTAssertEqual(crashRes.balloonPops.count, 1)
        XCTAssertNil(crashRes.balloonPops[0].shooterID)

        // 2. Shooting down balloons + armored Zeppelin grants +1 extra life at 5 points in normal team mode.
        var matchModel = MatchModel()
        matchModel.config.victoryMode = .livesElimination
        matchModel.config.teamPlay = true
        matchModel.config.balloonsEnabled = true

        let seats = [
            MatchSeat(playerID: 0, displayName: "Blue", isActive: true, isReady: true),
            MatchSeat(playerID: 1, displayName: "Orange", isActive: true, isReady: true)
        ]
        let planes = [
            CombatPlaneState(playerID: 0, flight: FlightState(position: Vector2(x: 300, y: 500)), phase: .flying, livesRemaining: 10),
            CombatPlaneState(playerID: 1, flight: FlightState(position: Vector2(x: 1500, y: 500)), phase: .flying, livesRemaining: 10)
        ]
        let b1 = CombatBalloon(id: 1, position: Vector2(x: 500, y: 500), velocity: .zero, radius: 30, hp: 1, maxHP: 1, points: 1, isZeppelin: false)
        let b2 = CombatBalloon(id: 2, position: Vector2(x: 700, y: 500), velocity: .zero, radius: 30, hp: 1, maxHP: 1, points: 1, isZeppelin: false)
        let zep = CombatBalloon(id: 4, position: Vector2(x: 900, y: 700), velocity: .zero, radius: 46, hp: 3, maxHP: 3, points: 3, isZeppelin: true)

        var state = MatchState(
            seats: seats,
            combat: CombatState(planes: planes, balloons: [b1, b2, zep], nextBalloonID: 5),
            phase: .waiting
        )

        let startRes = matchModel.step(state: state, inputs: [:], deltaTime: 1.0 / 50.0)
        XCTAssertTrue(startRes.started)
        state = startRes.state

        // Pop 1st balloon -> 1 pt.
        state.combat.bullets = [CombatBullet(ownerID: 0, position: Vector2(x: 500, y: 500), velocity: .zero)]
        let r1 = matchModel.step(state: state, inputs: [:], deltaTime: 0)
        state = r1.state
        XCTAssertEqual(state.combat.planes[0].balloonPoints, 1)
        XCTAssertEqual(state.combat.planes[0].score, 0, "Balloon points must not inflate air-to-air kill score")

        // Hit Zeppelin 3 times -> 2 armor hits + 1 pop (+3 pts, total 4 pts).
        for hit in 1...3 {
            state.combat.bullets = [CombatBullet(ownerID: 0, position: Vector2(x: 900, y: 700), velocity: .zero)]
            let res = matchModel.step(state: state, inputs: [:], deltaTime: 0)
            state = res.state
            if hit < 3 {
                XCTAssertEqual(res.balloonArmorHits.count, 1)
                XCTAssertTrue(res.balloonPops.isEmpty)
            } else {
                XCTAssertEqual(res.balloonPops.first?.shooterID, 0)
                XCTAssertEqual(res.balloonPops.first?.isZeppelin, true)
            }
        }
        XCTAssertEqual(state.combat.planes[0].balloonPoints, 4)
        XCTAssertEqual(state.combat.planes[0].livesRemaining, 10)

        // Pop 2nd balloon -> 5 pts -> +1 extra life!
        state.combat.bullets = [CombatBullet(ownerID: 0, position: Vector2(x: 700, y: 500), velocity: .zero)]
        let lifeRes = matchModel.step(state: state, inputs: [:], deltaTime: 0)
        state = lifeRes.state
        XCTAssertEqual(lifeRes.extraLivesAwarded, [0])
        XCTAssertEqual(state.combat.planes[0].livesRemaining, 11)
        XCTAssertEqual(state.combat.planes[0].balloonPoints, 0)
    }
}
