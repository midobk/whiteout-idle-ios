import XCTest

final class VillageUITests: XCTestCase {
    @MainActor
    func testVillageRoundTrip() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-testCamp", "-newCamp"]
        func press(_ name: String, timeout: TimeInterval = 12) {
            let button = app.buttons[name].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: timeout), name)
            button.tap()
        }
        func shot(_ name: String) {
            let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            a.name = name
            a.lifetime = .keepAlways
            add(a)
        }
        app.launch()
        press("village", timeout: 100)
        shot("Village")
        press("villageDogs")
        press("Rescue Pip")
        press("Feed • 1 treat")
        shot("Dogs")
        press("villageWorkshop")
        shot("Workshop")
        let boards = app.buttons["make-boards"]
        if !boards.isHittable { app.swipeUp() }
        press("make-boards")
        press("Merchant")
        press("sell-Pier repairs")
        press("villageExplore")
        XCTAssertTrue(app.buttons["trailAction"].waitForExistence(timeout: 20))
        shot("Valley")
        press("trailAction")
        let reward = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'camp' OR label CONTAINS[c] 'survivor'")).firstMatch
        XCTAssertTrue(reward.waitForExistence(timeout: 25))
        shot("Reward")
        press("trailClose")
        press("closeSheet")
        XCTAssertEqual(app.staticTexts["cash"].label == "$0", false)
        shot("Camp")
        app.terminate()
        app.launchArguments = ["-testCamp"]
        app.launch()
        press("village", timeout: 100)
        press("villageDogs")
        XCTAssertTrue(app.staticTexts["Lead dog"].waitForExistence(timeout: 8))
    }
}
