import Foundation
import DogfightPhysics

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fatalError("Check failed: \(message)")
    }
}

func runChecks() {
    let physicsModel = FlightModel()
    let originalModel = FlightModelOriginal()

    let gravityStart = FlightState(position: Vector2(x: 300, y: 500), velocity: Vector2(x: 0, y: 0), angle: 0)
    let gravityStep = physicsModel.step(state: gravityStart, input: FlightInput(), deltaTime: 1.0 / 60.0)
    check(gravityStep.state.velocity.y < gravityStart.velocity.y, "gravity should pull down")

    let thrustStart = FlightState(position: Vector2(x: 300, y: 500), velocity: .zero, angle: 0)
    let thrustStep = physicsModel.step(state: thrustStart, input: FlightInput(thrusting: true), deltaTime: 1.0 / 60.0)
    check(thrustStep.state.velocity.x > thrustStart.velocity.x, "thrust should push forward")

    var originalState = FlightOriginalState(x: 0x4300, y: 0x8600, mode: .runway)
    let noFireRunwayStep = originalModel.step(state: originalState, input: FlightOriginalInput(), environmentCollisionMask: 0)
    check(noFireRunwayStep.state.speed == 0, "original runway model should not accelerate until fire is pressed")
    let runwayStep = originalModel.step(state: originalState, input: FlightOriginalInput(), environmentCollisionMask: 0)
    check(runwayStep.state.speed == 0, "original runway model should remain stopped without fire")
    let runwayFireStep = originalModel.step(
        state: runwayStep.state,
        input: FlightOriginalInput(thrustPressed: true),
        environmentCollisionMask: 0
    )
    check(runwayFireStep.state.speed == 0x0005, "original runway model should accelerate by +0x0005 when fire is pressed")
    originalState = runwayFireStep.state
    var takeoffState = originalState
    for _ in 0..<80 {
        takeoffState = originalModel.step(
            state: takeoffState,
            input: FlightOriginalInput(thrustPressed: true),
            environmentCollisionMask: 0
        ).state
    }
    let turnStart = originalModel.step(
        state: takeoffState,
        input: FlightOriginalInput(turnControl: 4, thrustPressed: true),
        environmentCollisionMask: 0
    )
    check(turnStart.state.mode == .flight || turnStart.state.mode == .recovery, "turn input should leave runway mode")

    var wrapState = FlightOriginalState(
        x: FlightModelOriginal.worldXMax - 2,
        y: 0x2000,
        speed: 0x0300,
        heading: 0x60,
        mode: .flight
    )
    let wrapStep = originalModel.step(
        state: wrapState,
        input: FlightOriginalInput(),
        environmentCollisionMask: 0
    )
    check(wrapStep.state.x < FlightModelOriginal.worldXMax / 2, "original model should wrap horizontally at world edge")
    wrapState = wrapStep.state

    let cruiseStart = FlightState(position: Vector2(x: 300, y: 500), velocity: Vector2(x: 260, y: 0), angle: 0)
    let cruiseStep = physicsModel.step(state: cruiseStart, input: FlightInput(), deltaTime: 1.0 / 60.0)
    check(cruiseStep.state.speed < cruiseStart.speed, "level flight without throttle should lose speed")

    let diveStart = FlightState(position: Vector2(x: 300, y: 700), velocity: Vector2(x: 180, y: -40), angle: -0.5)
    let diveStep = physicsModel.step(state: diveStart, input: FlightInput(), deltaTime: 1.0 / 60.0)
    check(diveStep.state.speed > diveStart.speed, "descending flight should gain speed")

    var combatModel = CombatModel(seed: 0x1234)
    combatModel.flightModel.config.gravity = 0
    combatModel.config.bulletSpeed = 500
    combatModel.config.fireCooldown = 0.05
    combatModel.config.respawnDelayLower = 0.5
    combatModel.config.respawnDelayUpper = 0.5
    combatModel.config.safeSpawnDistance = 10

    let shooter = CombatPlaneState(
        playerID: 0,
        flight: FlightState(position: Vector2(x: 200, y: 200), velocity: .zero, angle: 0)
    )
    let target = CombatPlaneState(
        playerID: 1,
        flight: FlightState(position: Vector2(x: 380, y: 200), velocity: .zero, angle: .pi)
    )
    var combatState = CombatState(planes: [shooter, target])

    let fireStep = combatModel.step(
        state: combatState,
        inputs: [0: CombatInput(flight: FlightInput(), fire: true)],
        deltaTime: 1.0 / 60.0
    )
    check(fireStep.bulletsFired == 1, "fire should spawn one bullet")
    check(fireStep.state.bullets.count == 1, "bullet should be present after firing")

    combatState = fireStep.state
    var hitStep: CombatStepResult = fireStep
    for _ in 0..<20 {
        hitStep = combatModel.step(state: combatState, inputs: [:], deltaTime: 1.0 / 30.0)
        combatState = hitStep.state
        if !hitStep.hits.isEmpty {
            break
        }
    }
    check(!hitStep.hits.isEmpty, "bullet should hit the target")
    check(combatState.planes.first(where: { $0.playerID == 1 })?.isAlive == false, "target should be destroyed")
    check(combatState.planes.first(where: { $0.playerID == 0 })?.score == 1, "shooter should score a kill")
    check(combatState.planes.first(where: { $0.playerID == 1 })?.livesRemaining == 9, "target should lose one life on hit")

    var respawned = false
    for _ in 0..<120 {
        let step = combatModel.step(state: combatState, inputs: [:], deltaTime: 0.05)
        combatState = step.state
        if !step.respawns.isEmpty {
            respawned = true
            break
        }
    }
    check(respawned, "destroyed plane should respawn")
    check(combatState.planes.first(where: { $0.playerID == 1 })?.isAlive == true, "target should be alive after respawn")

    var matchModel = MatchModel()
    matchModel.combatModel.flightModel.config.gravity = 0
    matchModel.combatModel.config.bulletSpeed = 500
    matchModel.combatModel.config.fireCooldown = 0.05
    matchModel.combatModel.config.respawnDelayLower = 0.5
    matchModel.combatModel.config.respawnDelayUpper = 0.5
    matchModel.combatModel.config.safeSpawnDistance = 10
    matchModel.config.victoryMode = .killLimit
    matchModel.config.killLimit = 1
    matchModel.config.timeLimit = 10

    let seats = [
        MatchSeat(playerID: 0, displayName: "Blue"),
        MatchSeat(playerID: 1, displayName: "Orange"),
        MatchSeat(playerID: 2, displayName: "Green"),
        MatchSeat(playerID: 3, displayName: "Purple")
    ]

    let matchCombat = CombatState(
        planes: [
            CombatPlaneState(playerID: 0, flight: FlightState(position: Vector2(x: 200, y: 200), velocity: .zero, angle: 0)),
            CombatPlaneState(playerID: 1, flight: FlightState(position: Vector2(x: 380, y: 200), velocity: .zero, angle: .pi)),
            CombatPlaneState(playerID: 2, flight: FlightState(position: Vector2(x: 600, y: 200), velocity: .zero, angle: .pi)),
            CombatPlaneState(playerID: 3, flight: FlightState(position: Vector2(x: 800, y: 200), velocity: .zero, angle: .pi))
        ]
    )
    var matchState = MatchState(seats: seats, combat: matchCombat)

    let matchFireInputs: [Int: CombatInput] = [0: CombatInput(flight: FlightInput(), fire: true)]
    var matchResult = matchModel.step(state: matchState, inputs: matchFireInputs, deltaTime: 1.0 / 60.0)
    matchState = matchResult.state
    check(matchResult.started, "match should start when enough players are ready")

    var matchedWinner: Int?
    for _ in 0..<90 {
        let inputs = matchState.combat.planes.contains(where: { $0.playerID == 0 && $0.score == 0 }) ? matchFireInputs : [:]
        matchResult = matchModel.step(state: matchState, inputs: inputs, deltaTime: 1.0 / 30.0)
        matchState = matchResult.state
        if matchResult.finished {
            matchedWinner = matchState.winnerPlayerID
            break
        }
    }

    check(matchState.phase == .finished, "match should finish at the kill limit")
    check(matchedWinner == 0, "player zero should win the match")

    var eliminationModel = MatchModel()
    eliminationModel.combatModel.flightModel.config.gravity = 0
    eliminationModel.config.victoryMode = .livesElimination
    eliminationModel.config.timeLimit = 999

    let eliminationSeats = [
        MatchSeat(playerID: 0, displayName: "Blue"),
        MatchSeat(playerID: 1, displayName: "Orange")
    ]

    let eliminationCombat = CombatState(
        planes: [
            CombatPlaneState(
                playerID: 0,
                flight: FlightState(position: Vector2(x: 200, y: 200), velocity: .zero, angle: 0),
                livesRemaining: 3
            ),
            CombatPlaneState(
                playerID: 1,
                flight: FlightState(position: Vector2(x: 380, y: 200), velocity: .zero, angle: .pi),
                isAlive: false,
                livesRemaining: 0
            )
        ]
    )

    let eliminationState = MatchState(seats: eliminationSeats, combat: eliminationCombat)
    let eliminationStep = eliminationModel.step(state: eliminationState, inputs: [:], deltaTime: 1.0 / 50.0)
    check(eliminationStep.finished, "lives-elimination mode should finish when only one player has lives")
    check(eliminationStep.state.winnerPlayerID == 0, "player zero should win in lives-elimination mode")

    print("Physics checks passed")
}

runChecks()
