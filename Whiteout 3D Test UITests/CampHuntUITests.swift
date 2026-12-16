import XCTest

final class CampHuntUITests: XCTestCase {
    func testDodgeHuntAndServe() {
        continueAfterFailure = false
        let app = XCUIApplication()
        // Only slow the fight's response window to allow for XCTest tap latency.
        app.launchArguments = ["-testCamp", "-newCamp", "-stage", "3", "-slowDodge"]
        app.launch()

        let work = app.buttons["work"]
        let cash = app.staticTexts["cash"]
        let pack = app.buttons["bag"]
        XCTAssertTrue(work.waitForExistence(timeout: 90))
        XCTAssertEqual(work.label, "Hunt bear")
        XCTAssertEqual(cash.label, "$0")
        work.tap()

        // Read the live cue directly. Predicate polling can miss an attack.
        let deadline = Date().addingTimeInterval(25)
        while work.label != "Dodge now!" {
            guard Date() < deadline else { return XCTFail("No dodge cue during the hunt") }
            Thread.sleep(forTimeInterval: 0.1)
        }
        work.tap()
        expectLabel("Cook meat", on: work)
        XCTAssertEqual(cash.label, "$12", "A dodge should double the $6 bounty")
        XCTAssertEqual(pack.label, "Pack, 3 carried")

        work.tap()
        // No crew at stage 3. Only the Chief can earn the three $10 sales.
        expectLabel("$42", on: cash, timeout: 45)
        XCTAssertEqual(pack.label, "Pack")
    }

    private func expectLabel(_ label: String, on element: XCUIElement, timeout: TimeInterval = 25) {
        let match = NSPredicate(format: "label == %@", label)
        let ready = XCTNSPredicateExpectation(predicate: match, object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: timeout), .completed,
                       "Expected \(label), got \(element.label)")
    }
}
