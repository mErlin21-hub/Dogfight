import Foundation
import DogfightPhysics

var matchModel = MatchModel()
matchModel.combatModel.flightModel.config.gravity = 180
matchModel.combatModel.config.bulletSpeed = 500
matchModel.combatModel.config.fireCooldown = 0.1
matchModel.combatModel.config.respawnDelayLower = 0.7
matchModel.combatModel.config.respawnDelayUpper = 0.7
matchModel.config.victoryMode = .livesElimination
matchModel.config.timeLimit = 180

let arenaSeats = [
    MatchSeat(playerID: 0, displayName: "Blue", isActive: true, isReady: true),
    MatchSeat(playerID: 1, displayName: "Orange", isActive: true, isReady: true),
    MatchSeat(playerID: 2, displayName: "Green", isActive: true, isReady: true),
    MatchSeat(playerID: 3, displayName: "Purple", isActive: true, isReady: true)
]

let arenaPlanes = [
    CombatPlaneState(playerID: 0, flight: FlightState(position: Vector2(x: 120, y: 280), velocity: .zero, angle: 0)),
    CombatPlaneState(playerID: 1, flight: FlightState(position: Vector2(x: 320, y: 280), velocity: .zero, angle: 0)),
    CombatPlaneState(playerID: 2, flight: FlightState(position: Vector2(x: 520, y: 280), velocity: .zero, angle: 0)),
    CombatPlaneState(playerID: 3, flight: FlightState(position: Vector2(x: 720, y: 280), velocity: .zero, angle: .pi))
]

var matchState = MatchState(
    seats: arenaSeats,
    combat: CombatState(planes: arenaPlanes),
    phase: .waiting,
    timeRemaining: matchModel.config.timeLimit
)

let scriptedInputs: [(time: Double, inputs: [Int: CombatInput])] = [
    (0.0, [0: CombatInput(flight: FlightInput(), fire: true)]),
    (0.5, [0: CombatInput(flight: FlightInput(), fire: false)]),
    (2.0, [1: CombatInput(flight: FlightInput(), fire: true)]),
    (4.0, [2: CombatInput(flight: FlightInput(), fire: true)]),
    (6.0, [3: CombatInput(flight: FlightInput(), fire: true)])
]

var currentInputs = scriptedInputs[0].inputs
var nextScriptIndex = 1
let dt = 1.0 / 50.0
let totalFrames = 50 * 20
let debugFlight = ProcessInfo.processInfo.environment["DEBUG_FLIGHT"] != nil
var prevStalled: [Int: Bool] = [:]
var prevPhase: [Int: CombatPlanePhase] = [:]
var prevThrusting: [Int: Bool] = [:]

print("time,phase,timeRemaining,bullets,p0Score,p1Score,p2Score,p3Score,p0Lives,p1Lives,p2Lives,p3Lives,hits,respawns,winner")
for frame in 0...totalFrames {
    let time = Double(frame) * dt
    while nextScriptIndex < scriptedInputs.count && time >= scriptedInputs[nextScriptIndex].time {
        currentInputs = scriptedInputs[nextScriptIndex].inputs
        nextScriptIndex += 1
    }

    let result = matchModel.step(state: matchState, inputs: currentInputs, deltaTime: dt)
    matchState = result.state

    if debugFlight {
        for plane in matchState.combat.planes {
            let pid = plane.playerID
            let wasStalled = prevStalled[pid] ?? false
            let wasThrustng = prevThrusting[pid] ?? false
            let wasPhase = prevPhase[pid]
            let isThrusting = currentInputs[pid]?.flight.thrusting ?? false
            if !wasThrustng && isThrusting {
                print(String(format: "[DBG] %.2f p%d thrust_begin", time, pid))
            }
            if wasPhase == .runway && plane.phase == .flying {
                print(String(format: "[DBG] %.2f p%d liftoff spd=%.0f", time, pid, plane.flight.speed))
            }
            if !wasStalled && plane.flight.isStalled {
                print(String(format: "[DBG] %.2f p%d stall_triggered spd=%.0f", time, pid, plane.flight.speed))
            } else if wasStalled && !plane.flight.isStalled {
                print(String(format: "[DBG] %.2f p%d stall_recovered spd=%.0f", time, pid, plane.flight.speed))
            }
            prevStalled[pid] = plane.flight.isStalled
            prevPhase[pid] = plane.phase
            prevThrusting[pid] = isThrusting
        }
    }

    let scores = Dictionary(uniqueKeysWithValues: matchState.combat.planes.map { ($0.playerID, $0.score) })
    let lives = Dictionary(uniqueKeysWithValues: matchState.combat.planes.map { ($0.playerID, $0.livesRemaining) })
    print(String(
        format: "%.2f,%@,%.2f,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%@",
        time,
        matchState.phase.rawValue,
        matchState.timeRemaining,
        matchState.combat.bullets.count,
        scores[0] ?? 0,
        scores[1] ?? 0,
        scores[2] ?? 0,
        scores[3] ?? 0,
        lives[0] ?? 0,
        lives[1] ?? 0,
        lives[2] ?? 0,
        lives[3] ?? 0,
        result.hits.count,
        result.respawns.count,
        matchState.winnerPlayerID.map(String.init) ?? "-"
    ))

    if matchState.phase == .finished {
        break
    }
}
