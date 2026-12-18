import XCTest

final class CampRewardsUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testRewardedHornMarksOneWinAndSurvivesRelaunch() {
        watchVideo(result: "earned")
        let work = app.buttons["work"]
        waitForMarks(1)
        work.tap()

        // Let the player take the ordinary hit; do not tap the transient dodge cue.
        waitForLabel(work, "Cook meat", timeout: 70)
        waitForMarks(0)
        XCTAssertEqual(app.staticTexts["cash"].label, "$12")

        app.terminate()
        launch()
        XCTAssertTrue(work.waitForExistence(timeout: 90))
        XCTAssertEqual(work.label, "Cook meat")
        waitForMarks(0)
        XCTAssertEqual(app.staticTexts["cash"].label, "$12")
    }

    func testSledClaimIsOneTimeAndMillPreviewDoesNotSpendCash() throws {
        launch("-newCamp", "-stage", "4", "-away8h")

        let sled = app.buttons["campSled"]
        let receipt = app.buttons["millReceipt"]
        XCTAssertTrue(sled.waitForExistence(timeout: 90))
        XCTAssertTrue(receipt.waitForExistence(timeout: 15))
        // The valley and workshops open with the second lumberjack.
        for control in ["valleyMap", "yardEnter"] {
            XCTAssertFalse(app.buttons[control].exists, control)
        }

        let cash = app.staticTexts["cash"]
        let beforePreview = try XCTUnwrap(cashAmount(cash.label))
        receipt.tap()
        let credited = app.staticTexts["millCredited"]
        XCTAssertTrue(credited.waitForExistence(timeout: 8))
        XCTAssertTrue(credited.label.contains("credited"))
        let preview = app.buttons["previewBuild"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        preview.tap()
        XCTAssertTrue(receipt.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(cashAmount(cash.label)), beforePreview,
                                    "Free project preview must not spend camp cash")

        sled.tap()
        let claim = app.buttons["claimSled"]
        XCTAssertTrue(claim.waitForExistence(timeout: 8))
        claim.tap()
        XCTAssertFalse(app.buttons["claimSled"].waitForExistence(timeout: 2),
                       "The sled reward must not be claimable twice")
        app.buttons["closeSheet"].tap()
        // With Oren hired, the first sled brings the one-time reminder offer.
        let later = app.buttons["reminderNo"]
        XCTAssertTrue(later.waitForExistence(timeout: 5))
        later.tap()
        XCTAssertFalse(later.waitForExistence(timeout: 2), "The reminder is offered once")
        XCTAssertTrue(sled.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(cashAmount(cash.label)), beforePreview + 12)
    }

    func testDuplicateRewardAdCallbackMarksOnlyOneHornCall() {
        watchVideo(result: "duplicate")
        waitForMarks(1)
        XCTAssertFalse(app.buttons["watchHornAd"].exists)
        app.buttons["huntingHorn"].tap()
        XCTAssertTrue(app.staticTexts["1 marked hunt left"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Bears are drawn")).firstMatch.exists)
        XCTAssertFalse(app.buttons["openBrass"].exists)
    }

    func testDismissedVideoPreservesAllCallsAndNormalHunt() {
        watchVideo(result: "dismissed")
        let notice = app.staticTexts["hornNotice"]
        XCTAssertTrue(notice.waitForExistence(timeout: 8))
        XCTAssertTrue(notice.label.contains("No call used"))
        XCTAssertTrue(app.buttons["loadHornAd"].exists)
        XCTAssertFalse(app.buttons["openBrass"].exists)
        app.buttons["huntNormally"].tap()
        XCTAssertTrue(app.buttons["work"].waitForExistence(timeout: 8))
        waitForLabel(app.staticTexts["cash"], "$6", timeout: 70)
    }

    private func watchVideo(result: String) {
        launch("-newCamp", "-stage", "3", "-hornUsed", "-horn-ad-result", result)

        let work = app.buttons["work"]
        XCTAssertTrue(work.waitForExistence(timeout: 90))
        XCTAssertEqual(work.label, "Hunt bear")
        let horn = app.buttons["huntingHorn"]
        XCTAssertTrue(horn.waitForExistence(timeout: 10))
        horn.tap()

        let load = app.buttons["loadHornAd"]
        XCTAssertTrue(load.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["loadHornAd"].exists)
        XCTAssertFalse(app.buttons["soundHorn"].exists)
        XCTAssertFalse(app.buttons["openBrass"].exists)
        load.tap()
        let watch = app.buttons["watchHornAd"]
        XCTAssertTrue(watch.waitForExistence(timeout: 8))
        if result == "duplicate" {
            let offer = XCTAttachment(screenshot: app.screenshot())
            offer.name = "Optional horn video"
            offer.lifetime = .keepAlways
            add(offer)
        }
        watch.tap()
    }

    private func waitForMarks(_ count: Int) {
        let horn = app.buttons["huntingHorn"]
        let predicate = NSPredicate(format: "value == %@", count == 0 ? "Watch an ad for one marked hunt" : "\(count) marked hunts left")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: horn)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 10), .completed)
    }

    private func launch(_ flags: String...) {
        app.launchArguments = ["-testCamp"] + flags
        app.launch()
    }

    private func waitForLabel(_ element: XCUIElement, _ label: String,
                              timeout: TimeInterval = 20) {
        let predicate = NSPredicate(format: "label == %@", label)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: timeout), .completed,
                       "Expected \(label), got \(element.label)")
    }

    private func cashAmount(_ label: String) -> Int? {
        Int(label.filter(\.isNumber))
    }
}
