//
//  OpeningLoopUITests.swift
//  Whiteout 3D Test UITests
//
//  Plays the opening loop of the 3D camp with real touches: move the Chief,
//  chop, sell, light the furnace, then force-quit and relaunch to check that
//  the save came back. Each test uses a separate save from the player. The camera is
//  held still (`-staticcam 1`), because these touches are laid out for fixed
//  screen points; the follow camera has its own test.
//

import XCTest

final class OpeningLoopUITests: XCTestCase {

    private var app: XCUIApplication!

    /// The game screen of the simulator this runs on, in points.
    private let screen = CGSize(width: 440, height: 956)
    /// Snow left of the fire, a pine of the woodlot, and the stall.
    private let snow = CGPoint(x: 145, y: 542)
    private let pine = CGPoint(x: 385, y: 687)
    private let stall = CGPoint(x: 110, y: 713)
    // Like any patch of terrain, this point sets the walk destination.
    private let firePlatform = CGPoint(x: 220, y: 668)

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-pace", "1", "-staticcam", "1", "-testCamp", "-newCamp"]
    }

    /// A touch at a point of the game screen.
    private func touch(_ p: CGPoint) {
        app.coordinate(withNormalizedOffset: CGVector(dx: p.x / screen.width, dy: p.y / screen.height)).tap()
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func text(_ id: String) -> XCUIElement { app.staticTexts[id] }

    /// Waits until the element's label matches; false on timeout.
    @discardableResult
    private func wait(_ e: XCUIElement, _ format: String, _ args: CVarArg..., timeout: TimeInterval = 30) -> Bool {
        let x = expectation(for: NSPredicate(format: format, argumentArray: args), evaluatedWith: e)
        return XCTWaiter().wait(for: [x], timeout: timeout) == .completed
    }

    func testCampOrders() {
        app.launchArguments += ["-stage", "4"]
        app.launch()
        let menu = app.buttons["orders"]
        XCTAssertTrue(menu.waitForExistence(timeout: 90))
        menu.tap()
        let horn = app.buttons["orders.horn"]
        XCTAssertTrue(horn.waitForExistence(timeout: 10))
        let chop = app.buttons["orders.tree.fill"]
        for action in [horn, app.buttons["orders.mill"], app.buttons["orders.sled"], chop] {
            XCTAssertTrue(action.isEnabled && action.isHittable)
        }
        shot("Camp-orders")
        horn.tap()
        XCTAssertTrue(app.navigationBars["Bear Horn"].waitForExistence(timeout: 10))
        app.buttons["closeSheet"].tap()
        menu.tap()
        XCTAssertTrue(chop.waitForExistence(timeout: 5))
        touch(CGPoint(x: 340, y: 410))
        XCTAssertTrue(chop.waitForNonExistence(timeout: 5))
        menu.tap()
        chop.tap()
        XCTAssertTrue(wait(app.buttons["bag"], "label CONTAINS %@", "carried", timeout: 25))
    }

    func testCompactWalletKeepsExactPackBalance() {
        app.launchArguments += ["-stage", "3", "-walletAmount", "12345678", "-hudWidth", "375"]
        app.launch()
        let cash = text("cash")
        XCTAssertTrue(cash.waitForExistence(timeout: 90))
        XCTAssertEqual(cash.label, "$12.3M")
        let chapter = text("chapter")
        XCTAssertEqual(chapter.label, "Frostwood · 3/10")
        XCTAssertLessThanOrEqual(cash.frame.maxY, chapter.frame.minY + 1)
        XCTAssertLessThan(chapter.frame.maxX, app.buttons["village"].frame.minX)
        app.buttons["bag"].tap()
        XCTAssertTrue(text("packCash").waitForExistence(timeout: 10))
        XCTAssertEqual(text("packCash").label.filter(\.isNumber), "12345678")
    }

    func testMarketCashIsCollectedOnFoot() {
        // Both piles are visible. Stage 3 has no lumberjack making extra deliveries.
        app.launchArguments += ["-stage", "3", "-cashPiles", "-cam", "1.65,24,32,1.65,0.8,0,36"]
        app.launch()
        let cash = text("cash")
        XCTAssertTrue(cash.waitForExistence(timeout: 90))
        XCTAssertEqual(cash.label, "$0")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Collect $")).firstMatch.exists)
        shot("Cash-on-ground")
        touch(CGPoint(x: 59, y: 734)) // snow alongside the market bills
        XCTAssertTrue(wait(cash, "label == %@", "$12", timeout: 20))
        // The Chief collects at the edge of a pile before he finishes walking.
        XCTAssertTrue(wait(app.buttons["work"], "label CONTAINS %@", "Hunt bear", timeout: 10))
        touch(CGPoint(x: 391, y: 347)) // beside the meal counter
        XCTAssertTrue(wait(cash, "label == %@", "$17", timeout: 25))
        shot("Cash-collected")
    }

    func testMoneyOnlyLeavesOnPlatform() {
        app.launchArguments.append("-packedCamp")
        app.launch()
        let bag = app.buttons["bag"]
        XCTAssertTrue(bag.waitForExistence(timeout: 90))
        bag.tap()
        let sale = app.buttons["sellPack"]
        XCTAssertTrue(sale.waitForExistence(timeout: 8))
        sale.tap()
        app.buttons["closeSheet"].tap()
        XCTAssertTrue(wait(text("cash"), "label == %@", "$10", timeout: 10))
        XCTAssertFalse(app.buttons["padTag"].exists)
        XCTAssertFalse(app.buttons["primary"].exists)
        touch(snow)
        sleep(2)
        XCTAssertEqual(text("funding").label, "$0 / $25")
        XCTAssertEqual(text("cash").label, "$10")
        touch(firePlatform)
        XCTAssertTrue(wait(text("funding"), "label == %@", "$10 / $25", timeout: 16))
        XCTAssertEqual(text("cash").label, "$0")
    }

    func testOpeningLoopByTouchAndSave() throws {
        app.launch()
        XCTAssertTrue(text("cash").waitForExistence(timeout: 120), "the camp did not load")
        XCTAssertEqual(app.frame.width, screen.width, "the taps are laid out for this screen width")
        XCTAssertEqual(app.frame.height, screen.height, "the taps are laid out for this screen height")

        // The opening HUD.
        XCTAssertEqual(text("cash").label, "$0")
        XCTAssertEqual(text("chapter").label, "Frostwood · 0/10")
        XCTAssertEqual(text("objective").label, "Sell planks to light the fire")
        XCTAssertEqual(text("speaker").label, "MAREN")
        XCTAssertEqual(text("line").label, "Stand by a pine to chop. Take your planks to the market.")
        XCTAssertTrue(app.buttons["work"].label.contains("Chop pines"))
        XCTAssertFalse(app.buttons["primary"].exists)
        XCTAssertFalse(app.buttons["padTag"].exists)
        XCTAssertEqual(text("funding").label, "$0 / $25")
        shot("01-opening")

        // Move: a touch on the snow walks the Chief there.
        touch(snow)
        sleep(3)
        shot("02-moved")

        // The Chief keeps chopping while XCTest locates the stall, so
        // validate the actual size of the partial sale and its exact value.
        touch(pine)
        XCTAssertTrue(wait(app.buttons["bag"], "label CONTAINS %@", "carried", timeout: 25))
        touch(stall)
        XCTAssertTrue(wait(text("cash"), "label != %@", "$0", timeout: 20))
        let firstSale = try XCTUnwrap(Int(text("cash").label.dropFirst()))
        XCTAssertTrue((2...14).contains(firstSale) && firstSale.isMultiple(of: 2))
        XCTAssertEqual(app.buttons["bag"].label, "Pack")
        shot("04-sold")

        // Stopping on the platform deposits a partial sale. Continue chopping afterwards.
        touch(firePlatform)
        XCTAssertTrue(wait(text("cash"), "label == %@", "$0", timeout: 10))
        XCTAssertEqual(text("funding").label, "$\(firstSale) / $25")
        touch(pine)
        XCTAssertTrue(wait(text("cash"), "label == %@", "$16", timeout: 60))
        shot("05-pack-sold")
        if firstSale + 16 < 25 {
            touch(firePlatform)
            XCTAssertTrue(wait(text("cash"), "label == %@", "$0", timeout: 10))
            XCTAssertEqual(text("funding").label, "$\(firstSale + 16) / $25")
            // Starting a walk cancels automatic chopping. Refill if needed.
            touch(pine)
            XCTAssertTrue(wait(text("cash"), "label == %@", "$16", timeout: 60))
        }
        touch(firePlatform)
        XCTAssertTrue(wait(text("chapter"), "label == %@", "Frostwood · 1/10", timeout: 15),
                      "the furnace was not lit (chapter: \(text("chapter").label))")
        XCTAssertEqual(text("line").label, "Someone saw our fire. My sled will be back in 20 minutes.")
        let surplus = firstSale + (firstSale + 16 < 25 ? 32 : 16) - 25
        XCTAssertEqual(text("cash").label, "$\(surplus)")
        XCTAssertEqual(text("funding").label, "$0 / $60")
        shot("06-furnace-lit")

        // Force-quit and relaunch: the progress must come back from the save.
        let cashBefore = text("cash").label
        app.terminate()
        app.launchArguments.removeAll { $0 == "-newCamp" }
        app.launch()
        XCTAssertTrue(text("cash").waitForExistence(timeout: 120), "the camp did not load again")
        XCTAssertEqual(text("chapter").label, "Frostwood · 1/10")
        XCTAssertEqual(text("cash").label, cashBefore)
        XCTAssertEqual(text("line").label, "Welcome back, Chief. The camp is as you left it.")
        XCTAssertTrue(text("objective").label.contains("timber platform"))
        shot("07-relaunched")
    }

    func testFollowCameraAndPowerChop() throws {
        app.launchArguments = ["-testCamp", "-newCamp", "-pace", "1"]
        app.launch()
        let work = app.buttons["work"]
        XCTAssertTrue(work.waitForExistence(timeout: 100))
        XCTAssertTrue(app.buttons["pineHint"].isHittable)
        shot("first-light")
        work.tap()
        XCTAssertTrue(wait(work, "label CONTAINS %@", "Power chop", timeout: 12))
        work.tap()
        // The next tree may already be yielding planks by the first poll.
        XCTAssertTrue(wait(app.buttons["bag"], "value MATCHES %@", "Power chop: [1-3] planks?", timeout: 6))
        shot("power-chop")
        XCTAssertTrue(wait(text("cash"), "label == %@", "$16", timeout: 25))
        XCTAssertTrue(wait(text("objective"), "label CONTAINS %@", "timber platform", timeout: 30))
        XCTAssertFalse(app.buttons["primary"].exists)
        XCTAssertFalse(app.buttons["padTag"].exists)
        XCTAssertEqual(text("funding").label, "$0 / $25")
        shot("ready-to-fund")
    }
}
