import XCTest

final class CampProgressionUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments = ["-testCamp", "-newCamp"]
    }

    private func waitFor(_ button: XCUIElement, _ text: String, seconds: TimeInterval = 20) {
        let ready = NSPredicate(format: "label CONTAINS %@", text)
        let expectation = XCTNSPredicateExpectation(predicate: ready, object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: seconds), .completed, "Expected \(text), got \(button.label)")
    }

    func testCarriedSuppliesSurviveRelaunch() {
        app.launch()
        let button = app.buttons["work"]
        XCTAssertTrue(button.waitForExistence(timeout: 90))
        button.tap()
        waitFor(button, "Power chop")
        button.tap()
        waitFor(app.buttons["bag"], "carried")
        app.terminate()
        app.launchArguments = ["-testCamp"]
        app.launch()
        XCTAssertTrue(button.waitForExistence(timeout: 90))
        waitFor(app.buttons["bag"], "carried")
        waitFor(button, "Sell planks")
        button.tap()
        let sold = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", "$0"),
                                             object: app.staticTexts["cash"])
        XCTAssertEqual(XCTWaiter.wait(for: [sold], timeout: 12), .completed)
        XCTAssertEqual(app.buttons["bag"].label, "Pack")
    }

    func testPopulatedCampAndExpeditionRoutes() {
        app.launchArguments += ["-stage", "41", "-auditRoutes"]
        app.launch()
        let work = app.buttons["work"]
        XCTAssertTrue(work.waitForExistence(timeout: 90))
        XCTAssertEqual(app.buttons["bag"].value as? String, "35 stations, 0 issues")
        waitFor(work, "Explore the pass")
        work.tap()
        for command in ["Open cache", "Challenge guard", "Open cache", "Challenge guard", "Open cache", "Claim"] {
            waitFor(work, command)
            work.tap()
        }
        waitFor(app.staticTexts["line"], "Pass secured!")
        waitFor(app.staticTexts["objective"], "Planks sell for more")
        app.terminate()
        app.launchArguments = ["-testCamp"]
        app.launch()
        XCTAssertTrue(work.waitForExistence(timeout: 90))
        XCTAssertFalse(work.label.contains("Explore"))
        XCTAssertFalse(work.label.contains("Claim"))
    }
}
