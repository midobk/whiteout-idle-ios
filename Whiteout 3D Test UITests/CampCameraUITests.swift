import XCTest

final class CampCameraUITests: XCTestCase {
    private struct Sample {
        let zoom, yaw, pitch, x, z, order: Double
        let released: Bool

        init?(_ raw: String) {
            let fields = raw.split(separator: ",").compactMap { Double($0) }
            guard fields.count == 7 else { return nil }
            (zoom, yaw, pitch) = (fields[0], fields[1], fields[2])
            (x, z, order) = (fields[3], fields[4], fields[5])
            released = fields[6] == 0
        }
    }

    // Wait for the rendered camera to settle, including on slower simulators.
    private func sample(_ bag: XCUIElement, after step: String,
                        matching condition: (Sample) -> Bool) throws -> Sample {
        let deadline = Date().addingTimeInterval(10)
        var raw = ""
        repeat {
            raw = bag.value as? String ?? ""
            if let state = Sample(raw), state.released, condition(state) { return state }
            Thread.sleep(forTimeInterval: 0.1)
        } while Date() < deadline
        XCTFail("Camera did not settle after \(step). Last camera and Chief sample: \(raw)")
        throw NSError(domain: "CampCameraUITests", code: 1)
    }

    func testPinchOrbitSteerAndReset() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-testCamp", "-newCamp", "-checkCamera"]
        app.launch()
        let bag = app.buttons["bag"]
        XCTAssertTrue(bag.waitForExistence(timeout: 120), "Camp did not load")
        let start = try sample(bag, after: "launch") { $0.zoom == 1 }

        app.pinch(withScale: 1.8, velocity: 1.2)
        let close = try sample(bag, after: "pinch") {
            $0.zoom > 1.3 && $0.pitch < start.pitch - 0.015
        }
        XCTAssertEqual(close.order, start.order, "Pinch issued an order")

        app.rotate(.pi / 2, withVelocity: 2)
        var previousYaw = close.yaw
        let turned = try sample(bag, after: "orbit") { state in
            defer { previousYaw = state.yaw }
            return abs(state.yaw - start.yaw) > 1.1 && abs(state.yaw - previousYaw) < 0.02
        }
        XCTAssertEqual(turned.order, start.order, "Orbit issued an order")
        XCTAssertEqual(turned.x, start.x, accuracy: 0.01)
        XCTAssertEqual(turned.z, start.z, accuracy: 0.01)

        // The clear path from spawn to the stall runs along world +Z. Find
        // its screen heading from the actual camera transform after orbiting.
        // At +90° the camera looks from +X, so +Z points to screen left.
        let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.69))
        let yaw = CGFloat(turned.yaw)
        let end = origin.withOffset(CGVector(dx: -62 * sin(yaw), dy: 62 * cos(yaw)))
        origin.press(forDuration: 0.2, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.3)
        let moved = try sample(bag, after: "steering") { $0.order > start.order }
        XCTAssertGreaterThan(moved.z - start.z, 0.25, "Wrong direction after rotating the view")
        XCTAssertLessThan(abs(moved.x - start.x), 0.15 + 0.25 * (moved.z - start.z))

        app.tap(withNumberOfTaps: 2, numberOfTouches: 2)
        let reset = try sample(bag, after: "two-finger double tap") {
            abs($0.zoom - start.zoom) < 0.02 && abs($0.yaw - start.yaw) < 0.02
        }
        XCTAssertEqual(reset.pitch, start.pitch, accuracy: 0.02)
        XCTAssertEqual(reset.order, moved.order, "Camera reset issued an order")
        XCTAssertEqual(reset.x, moved.x, accuracy: 0.01)
        XCTAssertEqual(reset.z, moved.z, accuracy: 0.01)
    }
}
