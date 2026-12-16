import XCTest

final class CampPackUITests: XCTestCase {
    private let app = XCUIApplication()

    private func launch(_ flags: String...) {
        continueAfterFailure = false
        app.launchArguments = ["-testCamp"] + flags
        app.launch()
        XCTAssertTrue(app.buttons["work"].waitForExistence(timeout: 90))
    }

    private func waitForLabel(_ element: XCUIElement, _ text: String) {
        let match = NSPredicate(format: "label CONTAINS %@", text)
        let ready = XCTNSPredicateExpectation(predicate: match, object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 30), .completed)
    }

    func testSellRestoredPartialPack() throws {
        launch("-newCamp")
        app.buttons["work"].tap()
        waitForLabel(app.buttons["bag"], "carried")
        app.terminate()
        launch() // Stop auto-chopping so the quoted quantity stays fixed.
        app.buttons["bag"].tap()
        let sale = app.buttons["sellPack"]
        XCTAssertTrue(sale.waitForExistence(timeout: 8))
        let stock = app.descendants(matching: .any)["stock.Planks"]
        let value = try XCTUnwrap(stock.value as? String)
        let count = try XCTUnwrap(Int(value.prefix(while: { $0.isNumber })))
        XCTAssertTrue((1...7).contains(count))
        sale.tap()
        XCTAssertTrue(app.staticTexts["packEmpty"].waitForExistence(timeout: 5))
        XCTAssertFalse(sale.exists)
        XCTAssertEqual(app.staticTexts["packCash"].label, "$\(count * 2)")
    }

    func testStoreCatchWithoutLosingAccessToCooking() {
        launch("-newCamp", "-stage", "3")
        app.buttons["work"].tap()
        waitForLabel(app.buttons["work"], "Cook meat")
        app.buttons["bag"].tap()
        let stash = app.buttons["stashPack"]
        XCTAssertTrue(stash.waitForExistence(timeout: 8))
        let cash = app.staticTexts["packCash"].label
        stash.tap()
        XCTAssertTrue(app.staticTexts["packEmpty"].waitForExistence(timeout: 5))
        XCTAssertFalse(stash.exists)
        XCTAssertEqual(app.staticTexts["packCash"].label, cash)
        XCTAssertEqual(app.descendants(matching: .any)["stock.Larder"].value as? String, "3")
        app.buttons["closeSheet"].tap()
        waitForLabel(app.buttons["work"], "Cook meat")
        XCTAssertEqual(app.buttons["bag"].label, "Pack")
    }

    // A pre-kitchen save with all eight slots and the old larder full.
    func testMixedFullPackBeforeCookhouse() {
        launch("-newCamp", "-stage", "2", "-packedCamp")
        XCTAssertEqual(app.buttons["bag"].label, "Pack, 8 carried")
        app.buttons["bag"].tap()
        let stash = app.buttons["stashPack"]
        XCTAssertTrue(stash.waitForExistence(timeout: 8))
        stash.tap()
        XCTAssertFalse(stash.exists)
        XCTAssertEqual(app.descendants(matching: .any)["stock.Larder"].value as? String, "12")
        app.buttons["sellPack"].tap()
        XCTAssertTrue(app.staticTexts["packEmpty"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["packCash"].label, "$10")
        app.terminate()
        launch()
        XCTAssertEqual(app.buttons["bag"].label, "Pack")
        app.buttons["bag"].tap()
        XCTAssertTrue(app.staticTexts["packEmpty"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.descendants(matching: .any)["stock.Larder"].value as? String, "12")
        XCTAssertEqual(app.staticTexts["packCash"].label, "$10")
    }
}
