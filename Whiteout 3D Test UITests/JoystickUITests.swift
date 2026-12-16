//
//  JoystickUITests.swift
//  Whiteout 3D Test UITests
//
//  Steers the Chief with the floating joystick, with real touches: the stick
//  must appear under the thumb, the Chief must run the way it points, and he
//  must stop when the thumb lifts. The pace log (`-pace 1`) records where the
//  Chief stands before and after each drag.
//

import XCTest

final class JoystickUITests: XCTestCase {

    private var app: XCUIApplication!

    /// The game screen of the simulator this runs on, in points.
    private let screen = CGSize(width: 440, height: 956)

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-pace", "1", "-testCamp", "-newCamp", "-checkSteering"]
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: CGVector(dx: x / screen.width, dy: y / screen.height))
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    /// Drags the stick: the thumb lands at `from`, travels to `to` and stays
    /// down for `hold` seconds before lifting.
    private func drag(from: CGPoint, to: CGPoint, hold: TimeInterval) {
        point(from.x, from.y).press(forDuration: 0.3, thenDragTo: point(to.x, to.y),
                                    withVelocity: .default, thenHoldForDuration: hold)
    }

    /// The debug build checks every simulation step, including those between
    /// screen captures. The count must stay zero even while pushing at a wall.
    private func position() throws -> CGPoint {
        let sample = try XCTUnwrap(app.buttons["bag"].value as? String)
        let fields = sample.split(separator: ",").compactMap { Double($0) }
        guard fields.count == 3 else { throw NSError(domain: "Missing steering sample", code: 1) }
        XCTAssertEqual(fields[2], 0, "The Chief entered a solid object")
        return CGPoint(x: fields[0], y: fields[1])
    }

    func testJoystickSteersTheChief() throws {
        app.launch()
        XCTAssertTrue(app.staticTexts["cash"].waitForExistence(timeout: 120), "the camp did not load")
        XCTAssertEqual(app.frame.width, screen.width, "the touches are laid out for this screen width")
        XCTAssertEqual(app.frame.height, screen.height, "the touches are laid out for this screen height")

        let start = try position()
        shot("joystick-01-before")

        // Hold a full-speed drag toward the back of the market stall. The
        // Chief can slide along it but must never occupy its interior.
        drag(from: CGPoint(x: 220, y: 500), to: CGPoint(x: 220, y: 565), hold: 1.1)
        sleep(1)
        let nearStall = try position()
        XCTAssertGreaterThan(nearStall.y, start.y + 0.45)
        shot("joystick-02-by-stall")
        sleep(1)
        XCTAssertEqual(try position(), nearStall, "The Chief kept walking after release")

        drag(from: CGPoint(x: 150, y: 560), to: CGPoint(x: 215, y: 560), hold: 2.5)
        sleep(1)
        let right = try position()
        XCTAssertGreaterThan(right.x, nearStall.x + 1)
        shot("joystick-03-after-right")

        // Reverse with a partial deflection. Short drags should still move.
        drag(from: CGPoint(x: 220, y: 500), to: CGPoint(x: 206, y: 500), hold: 1.2)
        sleep(1)
        let left = try position()
        XCTAssertLessThan(left.x, right.x - 0.15)
        shot("joystick-04-after-short")

        point(145, 542).tap()
        sleep(3)
        XCTAssertNotEqual(try position(), left, "A stationary touch should still walk to the tap")
        shot("joystick-05-after-tap")
    }
}
