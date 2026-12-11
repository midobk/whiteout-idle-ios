//
//  DebugHarnessTests.swift
//  whiteout IdleTests
//
//  A1: launch-argument parsing and autoplay goal selection.
//

#if DEBUG
import CoreGraphics
import XCTest
@testable import whiteout_Idle

@MainActor
final class DebugHarnessTests: XCTestCase {

    // MARK: Argument parsing

    func test_parse_noArguments_isDefault() {
        let options = DebugLaunchOptions.parse(["/path/to/app"])
        XCTAssertEqual(options, DebugLaunchOptions())
        XCTAssertEqual(options.timeScale, 1)
        XCTAssertNil(options.startChapter)
    }

    func test_parse_allFlags() {
        let options = DebugLaunchOptions.parse([
            "app", "-resetSave", "1", "-startChapter", "6", "-autoplay", "1",
            "-timeScale", "4", "-showFPS", "1", "-expedition", "1"
        ])
        XCTAssertTrue(options.resetSave)
        XCTAssertEqual(options.startChapter, 6)
        XCTAssertTrue(options.autoplay)
        XCTAssertEqual(options.timeScale, 4)
        XCTAssertTrue(options.showFPS)
        XCTAssertTrue(options.expedition)
    }

    func test_parse_timeScaleIsClampedTo1Through8() {
        XCTAssertEqual(DebugLaunchOptions.parse(["-timeScale", "20"]).timeScale, 8)
        XCTAssertEqual(DebugLaunchOptions.parse(["-timeScale", "0"]).timeScale, 1)
        XCTAssertEqual(DebugLaunchOptions.parse(["-timeScale", "-3"]).timeScale, 1)
        XCTAssertEqual(DebugLaunchOptions.parse(["-timeScale", "2.6"]).timeScale, 3)
        XCTAssertEqual(DebugLaunchOptions.parse(["-timeScale", "fast"]).timeScale, 1)
    }

    func test_parse_flagValues() {
        XCTAssertTrue(DebugLaunchOptions.parse(["-autoplay", "YES"]).autoplay)
        XCTAssertTrue(DebugLaunchOptions.parse(["-autoplay", "true"]).autoplay)
        XCTAssertFalse(DebugLaunchOptions.parse(["-autoplay", "0"]).autoplay)
        XCTAssertFalse(DebugLaunchOptions.parse(["-autoplay"]).autoplay, "flag without value is ignored")
    }

    func test_parse_startChapterRejectsInvalidAndClamps() {
        XCTAssertNil(DebugLaunchOptions.parse(["-startChapter", "0"]).startChapter)
        XCTAssertNil(DebugLaunchOptions.parse(["-startChapter", "abc"]).startChapter)
        XCTAssertEqual(DebugLaunchOptions.parse(["-startChapter", "999"]).startChapter,
                       DebugLaunchOptions.maxStartChapter)
    }

    func test_parse_lastOccurrenceWins() {
        XCTAssertEqual(DebugLaunchOptions.parse(["-timeScale", "2", "-timeScale", "5"]).timeScale, 5)
    }

    // MARK: Autoplay goals

    private func campWorld() -> AutoplayWorld {
        var w = AutoplayWorld()
        w.mode = .camp
        w.chief = CGPoint(x: 0, y: 0)
        w.campRect = Tuning.campRect(tier: 1)
        w.firePos = Tuning.firePos
        w.tablePos = Tuning.tablePos
        w.sellPos = Tuning.sellPos
        w.trees = [CGPoint(x: -300, y: -500), CGPoint(x: 400, y: -600)]
        return w
    }

    func test_choose_buysWhenAffordable() {
        var w = campWorld()
        w.padPosition = CGPoint(x: 0, y: 190)
        w.padRemaining = 25
        w.money = 25
        let (goal, target, _) = AutoplayController.choose(w, allowSpending: true)
        XCTAssertEqual(goal, .buy)
        XCTAssertEqual(target, CGPoint(x: 0, y: 190))
    }

    func test_choose_neverBuysWhenSpendingDisallowed() {
        var w = campWorld()
        w.padPosition = CGPoint(x: 0, y: 190)
        w.padRemaining = 25
        w.money = 500
        XCTAssertNotEqual(AutoplayController.choose(w, allowSpending: false).0, .buy)
    }

    func test_choose_blockedPadIsSkipped() {
        var w = campWorld()
        w.padPosition = CGPoint(x: 0, y: 190)
        w.padRemaining = 25
        w.money = 500
        w.padBlocked = true
        XCTAssertNotEqual(AutoplayController.choose(w, allowSpending: true).0, .buy)
    }

    func test_choose_fullOfPlanksSells() {
        var w = campWorld()
        w.carried = 8
        w.capacity = 8
        w.hasPlank = true
        XCTAssertEqual(AutoplayController.choose(w, allowSpending: true).0, .sell)
    }

    func test_choose_chopsNearestTreeWhenEmpty() {
        let w = campWorld()
        let (goal, target, _) = AutoplayController.choose(w, allowSpending: true)
        XCTAssertEqual(goal, .chop)
        XCTAssertEqual(target, CGPoint(x: -300, y: -500))
    }

    /// Regression (A4 real-time run): before HIRE SERVER, stocked meals only
    /// pay while the chief stands at the counter.
    func test_choose_tendsCounterWhenNoServer() {
        var w = campWorld()
        w.hasServeTable = true
        w.counterNeedsChief = true
        let (goal, target, _) = AutoplayController.choose(w, allowSpending: true)
        XCTAssertEqual(goal, .tend)
        XCTAssertEqual(target, w.tablePos)
    }

    /// A bear in the gate must not change the crossing point: bears track
    /// the chief's x along the fence, so switching sides oscillated (A4).
    func test_waypoint_gateCrossingIgnoresBears() {
        var w = campWorld()
        let rect = w.campRect
        w.bears = [CGPoint(x: 10, y: rect.minY - 40)]
        let p = AutoplayController.waypoint(from: CGPoint(x: -300, y: 100), to: w.bears[0], world: w)
        XCTAssertEqual(p, CGPoint(x: 0, y: rect.minY + 50))
    }

    func test_choose_foodChainOrder() {
        var w = campWorld()
        w.hasServeTable = true
        w.hasCookStation = true
        w.hasRawFood = true
        w.carried = 2
        XCTAssertEqual(AutoplayController.choose(w, allowSpending: true).0, .cook)
        w.hasCookedFood = true
        XCTAssertEqual(AutoplayController.choose(w, allowSpending: true).0, .serve)
    }

    /// Regression (A4 calibration stall): before SERVE MEALS the fire fills
    /// up; a pack full of raw meat must not park the chief beside it.
    func test_choose_fullFireWithMeatPackHuntsForBounty() {
        var w = campWorld()
        w.hasCookStation = true
        w.fireHasFreeSlot = false
        w.hasRawFood = true
        w.carried = w.capacity
        w.bears = [CGPoint(x: 0, y: -400)]
        XCTAssertEqual(AutoplayController.choose(w, allowSpending: true).0, .hunt)
        w.fireHasFreeSlot = true
        XCTAssertEqual(AutoplayController.choose(w, allowSpending: true).0, .cook)
    }

    /// Regression (A4 real-time run): a bear clamped to the fence line must be
    /// approached from below the strike line (campRect.minY − 30), not stopped
    /// 60 pt short of it while still above the line.
    func test_choose_huntAimsBelowStrikeLine() {
        var w = campWorld()
        let strikeLine = w.campRect.minY - 30
        w.chief = CGPoint(x: 130, y: w.campRect.minY - 15)
        w.bears = [CGPoint(x: 100, y: strikeLine)]
        let (goal, target, arrive) = AutoplayController.choose(w, allowSpending: true)
        XCTAssertEqual(goal, .hunt)
        let aim = try! XCTUnwrap(target)
        XCTAssertLessThanOrEqual(aim.y + arrive, strikeLine, "arriving anywhere in the radius is on the strike side")
        XCTAssertLessThan(hypot(aim.x - 100, aim.y - strikeLine), 100, "still inside the 100 pt attack range")
    }

    func test_choose_huntsOnlyWhenHealthy() {
        var w = campWorld()
        w.bears = [CGPoint(x: 0, y: -400)]
        XCTAssertEqual(AutoplayController.choose(w, allowSpending: true).0, .hunt)
        w.chiefHealthFraction = 0.2
        XCTAssertEqual(AutoplayController.choose(w, allowSpending: true).0, .chop)
    }

    func test_choose_expeditionExitApproachesFromNorth() {
        var w = AutoplayWorld()
        w.mode = .expedition
        w.expeditionExitGate = CGPoint(x: 100, y: 0)
        w.chief = CGPoint(x: 40, y: -10)   // beside a post, below the line
        let up = AutoplayController.choose(w, allowSpending: true).1
        XCTAssertEqual(up?.x, 40, "go straight up first so the posts never block")
        XCTAssertGreaterThan(up?.y ?? -.infinity, 0)
        w.chief = CGPoint(x: 300, y: 70)
        let approach = AutoplayController.choose(w, allowSpending: true).1
        XCTAssertEqual(approach?.x, 100)
        XCTAssertGreaterThan(approach?.y ?? -.infinity, 0, "line up above the arch")
        w.chief = CGPoint(x: 100, y: 60)
        let exit = AutoplayController.choose(w, allowSpending: true).1
        XCTAssertLessThan(exit?.y ?? .infinity, -22, "then walk straight down through it")
    }

    /// Regression (A4 real-time run): the counter sits on the fence line
    /// (tablePos.y -212 < campRect.minY -210); serving must not detour out
    /// through the gate.
    func test_waypoint_counterOnFenceIsCampSide() {
        let w = campWorld()
        let chief = CGPoint(x: 0, y: 100)
        let counter = CGPoint(x: Tuning.tablePos.x, y: Tuning.tablePos.y)
        XCTAssertEqual(AutoplayController.waypoint(from: chief, to: counter, world: w, campSide: true), counter)
        XCTAssertNotEqual(AutoplayController.waypoint(from: chief, to: counter, world: w), counter)
    }

    func test_waypoint_routesThroughGate() {
        let w = campWorld()
        let rect = w.campRect
        // Inside, far from the gate lane, target outside → gate inner point.
        let inner = AutoplayController.waypoint(from: CGPoint(x: -300, y: 100),
                                                to: CGPoint(x: -300, y: -600), world: w)
        XCTAssertEqual(inner, CGPoint(x: 0, y: rect.minY + 50))
        // In the lane near the fence → step outside.
        let outer = AutoplayController.waypoint(from: CGPoint(x: 0, y: rect.minY + 40),
                                                to: CGPoint(x: -300, y: -600), world: w)
        XCTAssertEqual(outer, CGPoint(x: 0, y: rect.minY - 50))
        // Same side → direct.
        let direct = AutoplayController.waypoint(from: CGPoint(x: 0, y: 0),
                                                 to: CGPoint(x: 100, y: 100), world: w)
        XCTAssertEqual(direct, CGPoint(x: 100, y: 100))
    }

    func test_vector_isUnitLengthWhileWalkingAndZeroOnArrival() {
        let controller = AutoplayController(allowSpending: true)
        var w = campWorld()
        w.trees = [CGPoint(x: 200, y: 0)]
        w.campRect = .zero
        let v = controller.vector(for: w, dt: 1.0 / 60.0)
        XCTAssertEqual(hypot(v.dx, v.dy), 1, accuracy: 0.001)
        w.chief = CGPoint(x: 180, y: 0)
        let stop = controller.vector(for: w, dt: 1.0 / 60.0)
        XCTAssertEqual(stop, .zero)
    }
}
#endif
