import Foundation
import DogfightPhysics

let model = FlightModel()
var state = FlightState(
    position: Vector2(x: 480, y: 540),
    velocity: Vector2(x: 220, y: -40),
    angle: -0.2
)

let scriptedInputs: [(time: Double, input: FlightInput)] = [
    (0.0, FlightInput(turn: 0.15, thrusting: true)),
    (1.5, FlightInput(turn: 0.85, thrusting: true)),
    (3.0, FlightInput(turn: 0.9, thrusting: false)),
    (4.2, FlightInput(turn: 0.0, thrusting: true)),
    (5.5, FlightInput(turn: -0.5, thrusting: true))
]

var currentInput = scriptedInputs[0].input
var nextScriptIndex = 1
let dt = 1.0 / 60.0
let totalFrames = 60 * 7

print("time,pos.x,pos.y,vel.x,vel.y,speed,angle,stalled,stallTriggered,stallRecovered")
for frame in 0...totalFrames {
    let time = Double(frame) * dt
    while nextScriptIndex < scriptedInputs.count && time >= scriptedInputs[nextScriptIndex].time {
        currentInput = scriptedInputs[nextScriptIndex].input
        nextScriptIndex += 1
    }

    let result = model.step(state: state, input: currentInput, deltaTime: dt)
    state = result.state
    print(String(
        format: "%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%d,%d,%d",
        time,
        state.position.x,
        state.position.y,
        state.velocity.x,
        state.velocity.y,
        state.speed,
        state.angle,
        state.isStalled ? 1 : 0,
        result.stallTriggered ? 1 : 0,
        result.stallRecovered ? 1 : 0
    ))
}
