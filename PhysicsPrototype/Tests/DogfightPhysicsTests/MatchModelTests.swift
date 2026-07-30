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
}
