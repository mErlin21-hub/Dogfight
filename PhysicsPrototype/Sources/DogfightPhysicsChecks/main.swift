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

    let cruiseStart = FlightState(position: Vector2(x: 300, y: 500), velocity: Vector2(x: 260, y: 0), angle: 0)
    let cruiseStep = physicsModel.step(state: cruiseStart, input: FlightInput(), deltaTime: 1.0 / 60.0)
    check(cruiseStep.state.speed < cruiseStart.speed, "level flight without throttle should lose speed")

    let diveStart = FlightState(position: Vector2(x: 300, y: 700), velocity: Vector2(x: 180, y: -40), angle: -0.5)
    let diveStep = physicsModel.step(state: diveStart, input: FlightInput(), deltaTime: 1.0 / 60.0)
    check(diveStep.state.speed > diveStart.speed, "descending flight should gain speed")

    var originalState = FlightModelOriginal.runwayState(playerID: 0)
    let originalIdleRunway = originalModel.step(state: originalState, input: FlightOriginalInput(), environmentCollisionMask: 0)
    check(originalIdleRunway.state.mode == .prelaunch, "0x00c4f994 should stay prelaunch without fire/control")
    check(originalIdleRunway.state.speed == 0, "0x00c4f994 should not accelerate before launch is armed")

    let originalArmedRunway = originalModel.step(
        state: originalIdleRunway.state,
        input: FlightOriginalInput(thrustPressed: true),
        environmentCollisionMask: 0
    )
    check(originalArmedRunway.state.mode == .runway, "0x00c4f994 fire/control should arm runway acceleration handler")
    check(originalArmedRunway.state.speed == 0, "0x00c4f994 should reset speed to zero when arming runway acceleration")

    let originalFireRunway = originalModel.step(
        state: originalArmedRunway.state,
        input: FlightOriginalInput(),
        environmentCollisionMask: 0
    )
    check(originalFireRunway.state.speed == 0x0005, "0x00c4f9e2 should add +0x0005 speed per runway tick without requiring held fire")

    let originalRightFacing = originalModel.toFlightState(FlightOriginalState(x: 0x4300, y: 0x8600, heading: 0x60))
    check(abs(originalRightFacing.angle) < 0.001, "original heading 0x60 should render facing right")

    let c4f8d0Starts = [
        FlightModelOriginal.runwayState(playerID: 0),
        FlightModelOriginal.runwayState(playerID: 1),
        FlightModelOriginal.runwayState(playerID: 2),
        FlightModelOriginal.runwayState(playerID: 3)
    ]
    check(c4f8d0Starts.map(\.x) == [0x4300, 0x7e80, 0x9700, 0xd280], "0x00c4f8d0 runway init should use recovered spawn X values")
    check(c4f8d0Starts.map(\.heading) == [0x68, 0x08, 0x68, 0x08], "0x00c4f8d0 runway init should use recovered heading bytes")

    let c4fc4eNoWrap = originalModel.step(
        state: FlightOriginalState(x: 0xdf00, y: 0x5000, speed: 0x0300, heading: 0x60, mode: .runway),
        input: FlightOriginalInput(thrustPressed: true),
        environmentCollisionMask: 0
    )
    check(c4fc4eNoWrap.state.x > 0xdf00, "0x00c4fc4e position integration should not wrap X in physics state")
    check(originalModel.toFlightState(c4fc4eNoWrap.state).position.x < 80, "original projection should visually wrap past the right edge")

    check(originalModel.wrapWorldX(0x3600) == 0xde00, "0x00c4f682 should wrap left off-edge X by +0xA800")
    check(originalModel.wrapWorldX(0xdf00) == 0x3700, "0x00c4f69a should wrap right off-edge X by -0xA800")
    check(c4f8d0Starts.allSatisfy { !originalModel.overlapsHangar($0) }, "all four 0x00c4f8d0 runway spawns must clear Bitplane-5 hangars")
    let hangarCrashState = FlightOriginalState(
        x: FlightModelOriginal.worldXMin + (168 << 7),
        y: FlightModelOriginal.worldYMax,
        speed: 0x0180,
        heading: 0x60,
        collisionWord: FlightModelOriginal.collisionWord(playerID: 0),
        mode: .flight
    )
    check(originalModel.overlapsHangar(hangarCrashState), "center Bitplane-5 hangar should detect overlap")

    let c4fc4eLeftWrap = originalModel.toFlightState(FlightOriginalState(x: 0x3600, y: 0x5000, mode: .flight))
    check(c4fc4eLeftWrap.position.x > FlightModelOriginal.arenaWidth - 80, "original projection should visually wrap past the left edge")

    let c4fa80TopRecovery = originalModel.step(
        state: FlightOriginalState(x: 0x5600, y: 0x1500, speed: 0x0200, heading: 0x30, mode: .flight),
        input: FlightOriginalInput(),
        environmentCollisionMask: 0
    )
    check(c4fa80TopRecovery.state.mode == .recovery, "0x00c4fa80 top edge should enter recovery, not wrap")
    check(c4fa80TopRecovery.state.speed == 0x0180, "0x00c4fa80 top edge should force speed to 0x0180")
    check(c4fa80TopRecovery.state.vy == 0, "0x00c4fa80 top edge should clear vertical velocity")

    let originalLowSpeedTurn = originalModel.step(
        state: FlightOriginalState(x: 0x4300, y: 0x8600, speed: 0x0010, heading: 0x60, mode: .runway),
        input: FlightOriginalInput(turnControl: 4, thrustPressed: true),
        environmentCollisionMask: 0
    )
    check(originalLowSpeedTurn.state.mode == .recovery, "original low-speed runway turn should enter recovery instead of staying runway")

    originalState = originalFireRunway.state
    for _ in 0..<80 {
        originalState = originalModel.step(
            state: originalState,
            input: FlightOriginalInput(thrustPressed: true),
            environmentCollisionMask: 0
        ).state
    }
    check(originalState.speed >= 0x0180, "original model should reach takeoff threshold after sustained runway fire")
    let originalTakeoff = originalModel.step(
        state: originalState,
        input: FlightOriginalInput(turnControl: 4, thrustPressed: true),
        environmentCollisionMask: 0
    )
    check(originalTakeoff.state.mode == .flight || originalTakeoff.state.mode == .recovery, "original model should leave runway after threshold speed plus turn")

    var originalGunState = FlightOriginalState(x: 0x5600, y: 0x6000, speed: 0x0200, heading: 0x60, mode: .flight)
    let originalGunStep = originalModel.step(
        state: originalGunState,
        input: FlightOriginalInput(thrustPressed: true),
        environmentCollisionMask: 0
    )
    check(originalGunStep.projectile != nil, "original model should spawn a projectile when firing in flight")
    check(originalGunStep.projectile?.x == (0x5600 - FlightModelOriginal.worldXMin) + 0x0600, "0x00c4fcea should apply unshifted 0x00C0*dx nose offset (0x0600 at dx=8)")
    check(originalGunStep.state.counter == 0x20, "original projectile spawn should set cooldown to 0x20")
    check(originalModel.stepProjectile(FlightOriginalProjectile(x: 0x0080, y: 0x3000, vx: -0x0200, vy: 0)) == nil, "0x00c4f740 should remove projectile past left edge without wrapping")
    check(originalModel.stepProjectile(FlightOriginalProjectile(x: 0xa600, y: 0x3000, vx: 0x0200, vy: 0)) == nil, "0x00c4f740 should remove projectile past right edge without wrapping")
    check(originalModel.stepProjectile(FlightOriginalProjectile(x: 0x4000, y: 0x6f00, vx: 0, vy: 0x0200)) == nil, "0x00c4f748 should remove projectile past vertical edge")

    originalGunState = originalGunStep.state
    let originalCooldownStep = originalModel.step(
        state: originalGunState,
        input: FlightOriginalInput(thrustPressed: true),
        environmentCollisionMask: 0
    )
    check(originalCooldownStep.projectile == nil, "original projectile cooldown should prevent immediate refire")
    check(originalCooldownStep.state.counter == 0x1f, "original projectile cooldown should decrement by one tick")

    var runwayModel = CombatModel(seed: 0x777)
    runwayModel.flightModel.config.groundAltitude = 90
    runwayModel.config.runwayAcceleration = 170
    runwayModel.config.runwayTakeoffSpeed = 145
    var runwayState = CombatState(planes: [
        CombatPlaneState(
            playerID: 0,
            flight: FlightState(position: Vector2(x: 120, y: 90), velocity: .zero, angle: 0),
            phase: .runway
        )
    ])
    let runwayFireStep = runwayModel.step(
        state: runwayState,
        inputs: [0: CombatInput(flight: FlightInput(firePressed: true), fire: true)],
        deltaTime: 1.0 / 50.0
    )
    check(runwayFireStep.bulletsFired == 0, "runway fire should accelerate instead of shooting")
    check(runwayFireStep.state.planes[0].flight.velocity.x > 0, "runway fire should accelerate the plane")

    runwayState = runwayFireStep.state
    var takeoffPhase = runwayState.planes[0].phase
    for _ in 0..<60 {
        let step = runwayModel.step(
            state: runwayState,
            inputs: [0: CombatInput(flight: FlightInput(turn: 1, thrusting: false, firePressed: true), fire: true)],
            deltaTime: 1.0 / 50.0
        )
        runwayState = step.state
        takeoffPhase = runwayState.planes[0].phase
        if takeoffPhase == .flying {
            break
        }
    }
    check(takeoffPhase == .flying, "runway plane should transition to flying after enough speed and rotation")

    var originalCombatModel = CombatModel(seed: 0x999)
    let originalFlight = FlightOriginalState(x: 0x5600, y: 0x6000, speed: 0x0200, heading: 0x60, mode: .flight)
    let originalCombatPlane = CombatPlaneState(
        playerID: 0,
        flight: originalModel.toFlightState(originalFlight),
        originalFlight: originalFlight,
        phase: .flying,
        livesRemaining: 2
    )
    let originalProjectileStep = originalCombatModel.step(
        state: CombatState(planes: [originalCombatPlane]),
        inputs: [0: CombatInput(flight: FlightInput(firePressed: true), fire: true)],
        deltaTime: 1.0 / 50.0
    )
    check(originalProjectileStep.bulletsFired == 1, "original combat plane should emit one original projectile")
    check(originalProjectileStep.state.bullets.count == 1, "original projectile should be added to combat bullets")

    let explodingOriginal = FlightOriginalState(
        x: 0x5600,
        y: 0x6000,
        speed: 0,
        heading: 0x7f,
        counter: 4,
        mode: .exploding,
        livesRemaining: 2
    )
    var originalExplosionState = CombatState(planes: [
        CombatPlaneState(
            playerID: 0,
            flight: originalModel.toFlightState(explodingOriginal),
            originalFlight: explodingOriginal,
            phase: .dead,
            isAlive: false,
            livesRemaining: 2
        )
    ])
    let originalExplosionFirstStep = originalCombatModel.step(
        state: originalExplosionState,
        inputs: [:],
        deltaTime: 1.0 / 50.0
    )
    check(originalExplosionFirstStep.respawns.isEmpty, "original explosion should not respawn immediately")
    originalExplosionState = originalExplosionFirstStep.state
    var originalRespawned = false
    for _ in 0..<140 {
        let step = originalCombatModel.step(state: originalExplosionState, inputs: [:], deltaTime: 1.0 / 50.0)
        originalExplosionState = step.state
        if !step.respawns.isEmpty {
            originalRespawned = true
            break
        }
    }
    check(originalRespawned, "original explosion should eventually return to runway")
    check(originalExplosionState.planes[0].livesRemaining == 1, "original explosion respawn should consume one life")
    check(originalExplosionState.planes[0].phase == .runway, "original explosion respawn should return plane to runway")
    check(originalExplosionState.planes[0].originalFlight?.x == 0x4300, "original explosion respawn should reset through 0x00c4f8d0 runway init")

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
