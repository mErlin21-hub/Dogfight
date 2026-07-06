import XCTest
@testable import DogfightPhysics

final class FlightModelTests: XCTestCase {
    func testGravityPullsPlaneDown() {
        let model = FlightModel()
        let start = FlightState(position: Vector2(x: 320, y: 500), velocity: Vector2(x: 0, y: 0), angle: 0)
        let result = model.step(state: start, input: FlightInput(), deltaTime: 1.0 / 60.0)
        XCTAssertLessThan(result.state.velocity.y, start.velocity.y)
    }

    func testThrustAcceleratesAlongFacingDirection() {
        let model = FlightModel()
        let start = FlightState(position: Vector2(x: 320, y: 500), velocity: .zero, angle: 0)
        let result = model.step(state: start, input: FlightInput(thrusting: true), deltaTime: 1.0 / 60.0)
        XCTAssertGreaterThan(result.state.velocity.x, start.velocity.x)
        XCTAssertEqual(result.state.velocity.y < 0, true)
    }

    func testStallTriggersOnSlowClimb() {
        let model = FlightModel()
        // Plane facing ~74° (nearly vertical), moving mostly horizontal at low speed.
        // AoA ≈ 0.92 rad >> stallAngleOfAttack * 0.85 threshold of 0.55, speed ≈ 54 << stallSpeed 150.
        let start = FlightState(
            position: Vector2(x: 500, y: 500),
            velocity: Vector2(x: 50, y: 20),
            angle: 1.3
        )
        let result = model.step(state: start, input: FlightInput(turn: 0, thrusting: false), deltaTime: 1.0 / 60.0)
        XCTAssertTrue(result.stallTriggered || result.state.isStalled)
    }

    func testStallRecoversWhenNosePointsDownAndSpeedBuilds() {
        var model = FlightModel()
        model.config.stallRecoverySpeed = 120
        let start = FlightState(
            position: Vector2(x: 320, y: 700),
            velocity: Vector2(x: 60, y: -150),
            angle: -1.4,
            isStalled: true
        )
        let result = model.step(state: start, input: FlightInput(turn: 0, thrusting: true), deltaTime: 1.0 / 30.0)
        XCTAssertFalse(result.state.isStalled)
        XCTAssertTrue(result.stallRecovered || result.state.speed >= model.config.stallRecoverySpeed)
    }

    func testWrapKeepsPlaneInsideArena() {
        let model = FlightModel()
        let start = FlightState(position: Vector2(x: -10, y: 1105), velocity: .zero, angle: 0)
        let result = model.step(state: start, input: FlightInput(), deltaTime: 0)
        XCTAssertGreaterThanOrEqual(result.state.position.x, 0)
        XCTAssertLessThanOrEqual(result.state.position.y, model.config.wrapBounds.y)
    }
}
