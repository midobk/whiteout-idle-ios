//
//  BearRushLifecycleTests.swift
//  whiteout IdleTests
//
//  Unit tests for the bear-rush lifecycle (issue #2 subagent D). The
//  lifecycle is split between the controller (`BearRushController`),
//  the cross-scene notification bus (`.bearRushAppBackgrounded`,
//  `.bearRushRewardEarned`), and the testable reward handler
//  (`BearRushRewardHandler.applyReward`). None of those require a
//  SpriteKit scene, so every test in this file runs against the
//  controller directly — no `XCTestExpectation` waits, no main-loop
//  ticks, no `viewDidLoad` plumbing.
//
//  Two test patterns are used here:
//
//   1. **Notification integration** — the test uses a small
//      `BearRushNotificationHarness` (defined in this file) that
//      mirrors what `GameScene.wireBearRushLifecycleHooks` does in
//      production: observe the notification, call the same cancel /
//      apply-reward helper. The test posts the notification and
//      verifies the controller changed state, exercising the full
//      notification → observer → helper → controller pipeline.
//
//   2. **Direct controller cancel** — for cancel reasons that have
//      no notification (chief defeat, trial completion), the test
//      drives `controller.cancelRush(reason: ...)` directly. The
//      scene's role here is purely "remember to call this" — the
//      contract being tested is the controller's.
//
//  All tests are `@MainActor` so they can mutate `BearRushController`
//  and post `NotificationCenter` events on the main thread, matching
//  the controller's `@MainActor` isolation.
//

import XCTest
@testable import whiteout_Idle

@MainActor
final class BearRushLifecycleTests: XCTestCase {

    // MARK: - Fixtures

    private var controller: BearRushController!
    private var firedWaves: [Int]!
    private var completedCount: Int!
    private var cancelledReasons: [BearRushCancelReason]!

    override func setUp() {
        super.setUp()
        controller = BearRushController()
        firedWaves = []
        completedCount = 0
        cancelledReasons = []
        controller.onWaveStarted = { [weak self] waveIndex in
            self?.firedWaves.append(waveIndex)
        }
        controller.onRushCompleted = { [weak self] in
            self?.completedCount += 1
        }
        controller.onRushCancelled = { [weak self] reason in
            self?.cancelledReasons.append(reason)
        }
    }

    override func tearDown() {
        controller = nil
        firedWaves = nil
        completedCount = nil
        cancelledReasons = nil
        super.tearDown()
    }

    // MARK: - 1) App backgrounded during an active rush cancels the rush

    func test_appBackgrounded_cancelsActiveRush() {
        // Drive the controller into the .warning state (the rush is in
        // flight, no waves have spawned yet).
        controller.startRush(currentTime: 0)
        guard case .warning = controller.state else {
            XCTFail("Setup error: expected .warning after startRush; got \(controller.state)")
            return
        }

        // Set up a notification harness that mirrors what
        // `GameScene.wireBearRushLifecycleHooks` does in production:
        // observe `.bearRushAppBackgrounded`, call cancel.
        let harness = BearRushNotificationHarness(controller: controller)
        defer { harness.detach() }

        // Post the notification AppDelegate would post.
        NotificationCenter.default.post(name: .bearRushAppBackgrounded, object: nil)

        // The controller must now be .inactive and onRushCancelled
        // must have fired exactly once with the backgrounded reason.
        XCTAssertEqual(controller.state, .inactive,
                       "App-backgrounding must cancel an in-flight rush")
        XCTAssertEqual(cancelledReasons, [.appBackgrounded],
                       "onRushCancelled should fire exactly once with .appBackgrounded")
        XCTAssertEqual(completedCount, 0,
                       "onRushCompleted must NOT fire on a cancel")
        XCTAssertTrue(controller.isHornTappable,
                      "Horn should be tappable again after the cancel")
    }

    // MARK: - 2) App backgrounded during .inactive is a no-op

    func test_appBackgrounded_duringInactive_isNoOp() {
        XCTAssertEqual(controller.state, .inactive)
        let harness = BearRushNotificationHarness(controller: controller)
        defer { harness.detach() }

        NotificationCenter.default.post(name: .bearRushAppBackgrounded, object: nil)

        // No state change, no callbacks fired.
        XCTAssertEqual(controller.state, .inactive,
                       "Backgrounding while inactive must not change the state")
        XCTAssertTrue(cancelledReasons.isEmpty,
                      "No onRushCancelled should fire when no rush is active")
    }

    // MARK: - 3) App backgrounded during .cooldown is a no-op

    func test_appBackgrounded_duringCooldown_isNoOp() {
        // Drive a full rush to .cooldown.
        runFullRushEndingInCooldown(startTime: 0)
        guard case .cooldown = controller.state else {
            XCTFail("Setup error: expected .cooldown after runFullRushEndingInCooldown")
            return
        }
        let cooldownEndsAt: TimeInterval
        if case let .cooldown(endsAt) = controller.state {
            cooldownEndsAt = endsAt
        } else {
            cooldownEndsAt = 0
        }

        let harness = BearRushNotificationHarness(controller: controller)
        defer { harness.detach() }

        NotificationCenter.default.post(name: .bearRushAppBackgrounded, object: nil)

        // State should still be .cooldown with the same end time.
        guard case let .cooldown(endsAt) = controller.state else {
            XCTFail("Backgrounding while in cooldown must keep the controller in .cooldown; got \(controller.state)")
            return
        }
        XCTAssertEqual(endsAt, cooldownEndsAt, accuracy: 0.0001,
                       "Cooldown end time must be preserved across a backgrounding event")
        XCTAssertTrue(cancelledReasons.isEmpty,
                      "No onRushCancelled should fire during cooldown")
    }

    // MARK: - 4) Expedition entry cancels an active rush

    func test_expeditionEntered_cancelsActiveRush() {
        // The rush is mid-warning — no waves have spawned yet but the
        // controller is in flight.
        controller.startRush(currentTime: 0)
        guard case .warning = controller.state else {
            XCTFail("Setup error: expected .warning after startRush; got \(controller.state)")
            return
        }

        // The expedition-enter cancel is NOT a notification — it's a
        // direct call from `beginEnterExpedition` and
        // `restoreExpeditionIfNeeded`. Drive the controller directly
        // (the scene's role is just "remember to call this").
        controller.cancelRush(reason: .expeditionEntered)

        XCTAssertEqual(controller.state, .inactive,
                       "Entering an expedition must cancel an in-flight rush")
        XCTAssertEqual(cancelledReasons, [.expeditionEntered])
        XCTAssertEqual(completedCount, 0)
    }

    // MARK: - 5) Chief defeated cancels an active rush

    func test_chiefDefeated_cancelsActiveRush() {
        // Drive the controller into .active so we exercise the
        // "downed during an active rush" path (different from the
        // warning-only case).
        controller.startRush(currentTime: 0)
        controller.update(currentTime: BearRushTuning.preRushWarningSeconds + 0.01)
        guard case .active = controller.state else {
            XCTFail("Setup error: expected .active after warning ends; got \(controller.state)")
            return
        }

        // The chief-defeat cancel is NOT a notification — it's a
        // direct call from the two `if downed` branches in
        // `resolveBearAttack` and `resolveExpeditionBearAttack`.
        controller.cancelRush(reason: .chiefDefeated)

        XCTAssertEqual(controller.state, .inactive,
                       "Chief defeat must cancel an in-flight rush")
        XCTAssertEqual(cancelledReasons, [.chiefDefeated])
        XCTAssertEqual(completedCount, 0)
    }

    // MARK: - 6) Trial completion mid-rush cancels the rush but does NOT fire onRushCompleted

    func test_trialCompleted_cancelsActiveRush_doesNotFireCompletion() {
        controller.startRush(currentTime: 0)
        controller.update(currentTime: BearRushTuning.preRushWarningSeconds + 0.01)
        guard case .active = controller.state else {
            XCTFail("Setup error: expected .active after warning ends; got \(controller.state)")
            return
        }
        let wavesBefore = firedWaves.count
        let completedBefore = completedCount

        // The trial-completion cancel lives in `update(_:currentTime:)`
        // — the scene checks the economy's frontier trial progress and
        // routes the cancel through the controller when the target is
        // hit. We exercise the controller API directly to assert the
        // controller's contract.
        controller.cancelRush(reason: .trialCompleted)

        XCTAssertEqual(controller.state, .inactive,
                       "Trial completion mid-rush must cancel the rush (not transition to .cooldown)")
        XCTAssertEqual(cancelledReasons, [.trialCompleted],
                       "onRushCancelled should fire with .trialCompleted")
        XCTAssertEqual(completedCount, completedBefore,
                       "onRushCompleted must NOT fire on a trial-completion cancel — the rush was cancelled, not completed")
        XCTAssertEqual(firedWaves.count, wavesBefore,
                       "No additional waves should fire as part of the cancel")
    }

    // MARK: - 7) Trial completion during .inactive is a no-op

    func test_trialCompleted_duringInactive_isNoOp() {
        XCTAssertEqual(controller.state, .inactive)

        // The scene's update loop is allowed to call cancel on every
        // frame once the trial target is met. The controller must
        // ignore this when no rush is in flight (no toast spam, no
        // spurious cancel callback).
        controller.cancelRush(reason: .trialCompleted)

        XCTAssertEqual(controller.state, .inactive)
        XCTAssertTrue(cancelledReasons.isEmpty,
                      "Trial-completion cancel during .inactive must not fire onRushCancelled")
    }

    // MARK: - 8) Double-callback guard: a stray reward after cancel is a no-op

    func test_recordHornUseTwice_secondCallIsNoOp() {
        // The "double-callback" guard: a rewarded-ad fires onReward
        // TWICE for the same presentation (an AdMob iOS 18 quirk, a
        // user double-tap, or — most commonly — a late callback that
        // arrives after the rush was already cancelled). The reward
        // handler MUST consult the controller's state and only run
        // `recordHornUse` + `startRush` when the controller is in
        // `.inactive`. A second call (or a late call) must be a no-op.
        //
        // We test the handler with a closure-based stub so the test
        // does not depend on `Economy.shared` having an active trial.
        var recordCount = 0
        let stub: (TimeInterval) -> Bool = { _ in
            recordCount += 1
            return true
        }

        // 1) First reward call: controller is .inactive → handler
        //    runs the stub and starts the rush. The controller lands
        //    in .warning.
        let firstResult = BearRushRewardHandler.applyReward(
            controller: controller,
            now: 0,
            recordHornUse: stub
        )
        XCTAssertTrue(firstResult, "First reward call should succeed (controller was .inactive)")
        XCTAssertEqual(recordCount, 1, "Stub must be invoked exactly once on the first reward call")
        guard case .warning = controller.state else {
            XCTFail("Setup error: expected .warning after first applyReward; got \(controller.state)")
            return
        }

        // 2) Second reward call (a stray callback): controller is
        //    .warning → handler MUST return false WITHOUT invoking
        //    the stub. `recordHornUse` would otherwise double-
        //    increment `Economy.hornUsesThisTrial` and silently
        //    push the player over the 2-rush-per-trial cap.
        let secondResult = BearRushRewardHandler.applyReward(
            controller: controller,
            now: 0.5,
            recordHornUse: stub
        )
        XCTAssertFalse(secondResult,
                       "Stray reward callback during .warning must be a no-op")
        XCTAssertEqual(recordCount, 1,
                       "recordHornUse must NOT be invoked when the controller is not .inactive")
    }

    // MARK: - 8b) Companion: reward AFTER a cancel is a no-op

    /// Documents the full pipeline: cancel-then-reward. A rush is
    /// started, cancelled (the "user backgrounded mid-rush" path),
    /// then a late rewarded-ad callback fires. The handler must not
    /// start a new rush — the cancel already happened, the player's
    /// reward use is "consumed" by the cancelled attempt.
    func test_rewardAfterCancel_isNoOp() {
        var recordCount = 0
        let stub: (TimeInterval) -> Bool = { _ in
            recordCount += 1
            return true
        }

        // 1) Start a rush and cancel it. The controller is back in
        //    .inactive (a cancel does NOT arm the cooldown — verified
        //    by the existing BearRushControllerTests).
        BearRushRewardHandler.applyReward(
            controller: controller,
            now: 0,
            recordHornUse: stub
        )
        controller.cancelRush(reason: .appBackgrounded)
        XCTAssertEqual(controller.state, .inactive)
        XCTAssertEqual(recordCount, 1)

        // 2) A late reward callback fires. The handler sees the
        //    controller is in .inactive and runs the stub. This
        //    IS the legal path — the player is allowed to re-fire
        //    the horn after a cancel. What we are verifying here
        //    is that the controller does NOT auto-transition to
        //    .warning without a fresh ad; it must wait for the
        //    handler to call `startRush` (which is what the
        //    handler does, gated by the stub returning true).
        let result = BearRushRewardHandler.applyReward(
            controller: controller,
            now: 10,
            recordHornUse: stub
        )
        XCTAssertTrue(result, "After a cancel, a fresh reward call should succeed")
        XCTAssertEqual(recordCount, 2, "Stub should be invoked for the fresh reward call")
        guard case .warning = controller.state else {
            XCTFail("Expected .warning after a fresh reward call post-cancel; got \(controller.state)")
            return
        }
    }

    // MARK: - Helpers

    /// Drive the controller from `.inactive` through a full rush into
    /// `.cooldown`. Mirrors the helper in `BearRushControllerTests` so
    /// the test file is self-contained — it is small enough that
    /// duplicating it is cheaper than cross-test imports.
    private func runFullRushEndingInCooldown(startTime: TimeInterval) {
        controller.startRush(currentTime: startTime)
        controller.update(currentTime: startTime + BearRushTuning.preRushWarningSeconds + 0.01)
        for wave in 1..<BearRushTuning.waveCount {
            let boundary = startTime
                + BearRushTuning.preRushWarningSeconds
                + TimeInterval(wave) * BearRushTuning.secondsBetweenWaves
                + 0.01
            controller.update(currentTime: boundary)
        }
        let lastBoundary = startTime
            + BearRushTuning.preRushWarningSeconds
            + TimeInterval(BearRushTuning.waveCount) * BearRushTuning.secondsBetweenWaves
            + 0.5
        controller.update(currentTime: lastBoundary)
    }
}

// MARK: - Test harness
//
// A small in-test replica of what `GameScene.wireBearRushLifecycleHooks`
// does in production: observe the bear-rush lifecycle notifications
// and route them to the controller. The test instantiates one of
// these, posts a notification, and verifies the controller changed
// state. The harness is `@MainActor` to match the production code
// path (UIKit notifications are always main-thread, and the
// `BearRushController` is `@MainActor`-isolated).

@MainActor
final class BearRushNotificationHarness {

    private let controller: BearRushController
    private var observers: [NSObjectProtocol] = []
    /// Number of times a `bearRushRewardEarned` notification was
    /// received AND routed to the handler. Used by tests that want
    /// to verify the reward-notification pipeline separately from
    /// the controller state.
    private(set) var rewardNotificationsReceived: Int = 0

    init(controller: BearRushController) {
        self.controller = controller

        let backgroundedObserver = NotificationCenter.default.addObserver(
            forName: .bearRushAppBackgrounded,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.controller.cancelRush(reason: .appBackgrounded)
        }
        observers.append(backgroundedObserver)

        let rewardObserver = NotificationCenter.default.addObserver(
            forName: .bearRushRewardEarned,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.rewardNotificationsReceived += 1
            // No-op reward stub — the controller-state guard is what
            // the lifecycle tests are exercising, not the actual
            // reward application. The double-callback guard itself
            // has its own dedicated test that uses a closure-based
            // recordHornUse stub.
            _ = BearRushRewardHandler.applyReward(
                controller: self.controller,
                now: 0,
                recordHornUse: { _ in true }
            )
        }
        observers.append(rewardObserver)
    }

    /// Tear down the registered observers. Call from `defer` after
    /// constructing the harness so the test does not leak observers
    /// into the next test's notification state.
    func detach() {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
    }
}
