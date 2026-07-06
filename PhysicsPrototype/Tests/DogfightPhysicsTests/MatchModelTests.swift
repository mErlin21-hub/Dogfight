import XCTest
@testable import DogfightPhysics

final class MatchModelTests: XCTestCase {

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
