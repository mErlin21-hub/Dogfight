import Foundation
import DogfightPhysics

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fatalError("Check failed: \(message)")
    }
}

func runChecks() {
    let model = FlightModel()

    let gravityStart = FlightState(velocity: Vector2(x: 0, y: 0), angle: 0)
    let gravityStep = model.step(state: gravityStart, input: FlightInput(), deltaTime: 1.0 / 60.0)
    check(gravityStep.state.velocity.y < gravityStart.velocity.y, "gravity should pull down")

    let thrustStart = FlightState(velocity: .zero, angle: 0)
    let thrustStep = model.step(state: thrustStart, input: FlightInput(thrusting: true), deltaTime: 1.0 / 60.0)
    check(thrustStep.state.velocity.x > thrustStart.velocity.x, "thrust should push forward")

    let stallStart = FlightState(
        position: Vector2(x: 500, y: 500),
        velocity: Vector2(x: 20, y: 60),
        angle: .pi / 3
    )
    let stallStep = model.step(state: stallStart, input: FlightInput(), deltaTime: 1.0 / 60.0)
    check(stallStep.stallTriggered || stallStep.state.isStalled, "slow climb should trigger a stall")

    var recoveryModel = FlightModel()
    recoveryModel.config.stallRecoverySpeed = 120
    let recoveryStart = FlightState(
        velocity: Vector2(x: 60, y: -150),
        angle: -1.4,
        isStalled: true
    )
    let recoveryStep = recoveryModel.step(state: recoveryStart, input: FlightInput(thrusting: true), deltaTime: 1.0 / 30.0)
    check(!recoveryStep.state.isStalled, "nose-down high-speed flight should recover from stall")

    let wrapStart = FlightState(position: Vector2(x: -10, y: 1105), velocity: .zero, angle: 0)
    let wrapStep = model.step(state: wrapStart, input: FlightInput(), deltaTime: 0)
    check(wrapStep.state.position.x >= 0, "wrap should bring x back on screen")
    check(wrapStep.state.position.y <= model.config.wrapBounds.y, "wrap should bring y back on screen")

    print("Physics checks passed")
}

runChecks()
