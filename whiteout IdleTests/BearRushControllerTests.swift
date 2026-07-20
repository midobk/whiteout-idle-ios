//
//  BearRushControllerTests.swift
//  whiteout IdleTests
//
//  Unit tests for the bear rush state machine. The controller takes its
//  current time as a parameter on every call, so tests drive a "fake
//  clock" by passing explicit times — no `XCTestExpectation` waits, no
//  real timers, no SpriteKit frame loop. The "test runs the rush to
//  completion in one synchronous path" pattern is the same one the
//  production scene uses internally (it just calls `update` once per
//  frame from the main loop).
//

import XCTest
@testable import whiteout_Idle

@MainActor
final class BearRushControllerTests: XCTestCase {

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

    // MARK: - Initial state

    func test_initialState_isInactive() {
        XCTAssertEqual(controller.state, .inactive)
        XCTAssertTrue(controller.isHornTappable, "Fresh controller should have its horn tappable")
        XCTAssertTrue(firedWaves.isEmpty)
        XCTAssertEqual(completedCount, 0)
        XCTAssertTrue(cancelledReasons.isEmpty)
    }

    // MARK: - startRush

    func test_startRush_transitionsToWarning() {
        controller.startRush(currentTime: 0)
        guard case let .warning(_, startedAt, endsAt) = controller.state else {
            XCTFail("Expected .warning after startRush; got \(controller.state)")
            return
        }
        XCTAssertEqual(startedAt, 0)
        XCTAssertEqual(endsAt, 0 + BearRushTuning.preRushWarningSeconds)
        XCTAssertFalse(controller.isHornTappable, "Horn must not be tappable during .warning")
    }

    func test_startRush_duringCooldown_ignored() {
        // Drive a full rush to cooldown, then attempt a second rush.
        runFullRushEndingInCooldown(startTime: 0)
        guard case .cooldown = controller.state else {
            XCTFail("Setup error: expected .cooldown after runFullRushEndingInCooldown")
            return
        }
        let completedBefore = completedCount
        controller.startRush(currentTime: 1000)
        // Still in cooldown, not .warning.
        guard case .cooldown = controller.state else {
            XCTFail("Expected startRush during cooldown to be a no-op; got \(controller.state)")
            return
        }
        XCTAssertEqual(completedCount, completedBefore, "No new completion should fire from a no-op startRush")
    }

    func test_startRush_duringActive_ignored() {
        controller.startRush(currentTime: 0)
        // Advance past the warning into .active.
        controller.update(currentTime: BearRushTuning.preRushWarningSeconds + 0.01)
        guard case .active = controller.state else {
            XCTFail("Setup error: expected .active after warning ends")
            return
        }
        let firedCountBefore = firedWaves.count
        // Try to start a second rush while one is already active.
        controller.startRush(currentTime: 100)
        guard case .active = controller.state else {
            XCTFail("Expected startRush during active rush to be a no-op; got \(controller.state)")
            return
        }
        XCTAssertEqual(
            firedWaves.count, firedCountBefore,
            "No new wave should fire from a no-op startRush during an active rush"
        )
    }

    // MARK: - update during warning

    func test_update_duringWarning_staysWarning() {
        controller.startRush(currentTime: 0)
        // Mid-warning beat — not yet at endsAt.
        controller.update(currentTime: BearRushTuning.preRushWarningSeconds - 0.5)
        guard case .warning = controller.state else {
            XCTFail("Expected to still be in .warning before endsAt; got \(controller.state)")
            return
        }
        XCTAssertTrue(firedWaves.isEmpty, "No wave should fire before the warning ends")
        XCTAssertFalse(controller.isHornTappable)
    }

    func test_update_afterWarningEnds_transitionsToActive_firesWaveZero() {
        controller.startRush(currentTime: 0)
        controller.update(currentTime: BearRushTuning.preRushWarningSeconds + 0.01)
        guard case let .active(_, currentWave, nextWaveAt) = controller.state else {
            XCTFail("Expected .active after warning ends; got \(controller.state)")
            return
        }
        XCTAssertEqual(currentWave, 0, "The first wave just fired; currentWave should be 0")
        XCTAssertEqual(
            nextWaveAt,
            BearRushTuning.preRushWarningSeconds + 0.01 + BearRushTuning.secondsBetweenWaves,
            accuracy: 0.0001,
            "nextWaveAt should be the time we transitioned + secondsBetweenWaves"
        )
        XCTAssertEqual(firedWaves, [0], "Wave 0 should have fired exactly once")
        XCTAssertFalse(controller.isHornTappable, "Horn stays disabled while .active")
    }

    // MARK: - Wave firing

    func test_waveCallbackFiresOncePerWave_notRepeatedOnRepeatedUpdates() {
        controller.startRush(currentTime: 0)
        // Advance to .active (fires wave 0).
        controller.update(currentTime: 2.0)
        XCTAssertEqual(firedWaves, [0])

        // Now sit at the same time for several updates — no more waves.
        controller.update(currentTime: 2.0)
        controller.update(currentTime: 2.0)
        controller.update(currentTime: 2.0)
        XCTAssertEqual(
            firedWaves, [0],
            "Repeated update(currentTime:) at the same time must not re-fire wave 0"
        )

        // Advance one second — still no wave (nextWaveAt is 2.0 + 7.0 = 9.0).
        controller.update(currentTime: 3.0)
        XCTAssertEqual(firedWaves, [0], "Wave 1 should not fire before nextWaveAt")
    }

    func test_duplicateOnWaveStarted_neverFires() {
        // The contract: a wave fires exactly once even if `update` is
        // called many times with the same boundary time. This guards
        // against any frame-doubling bug in the scene.
        controller.startRush(currentTime: 0)
        // Trip the warning→active boundary many times.
        for _ in 0..<10 {
            controller.update(currentTime: BearRushTuning.preRushWarningSeconds)
        }
        // Wave 0 should be fired exactly once across all of those updates.
        XCTAssertEqual(
            firedWaves.filter { $0 == 0 }.count, 1,
            "Wave 0 must fire exactly once even after 10 duplicate updates at the boundary time"
        )

        // Now drive the active-state wave boundaries. Each wave boundary
        // is at `2 + 7*n` for the n-th wave (n = 1, 2).  Spam each
        // boundary with duplicates.
        for boundary in [
            BearRushTuning.preRushWarningSeconds + BearRushTuning.secondsBetweenWaves,
            BearRushTuning.preRushWarningSeconds + 2 * BearRushTuning.secondsBetweenWaves
        ] {
            for _ in 0..<10 {
                controller.update(currentTime: boundary)
            }
        }
        XCTAssertEqual(
            firedWaves, [0, 1, 2],
            "All three waves should have fired exactly once each, in order"
        )
    }

    // MARK: - Full rush → cooldown

    func test_fullRush_completesAllWaves_firesOnRushCompleted_endsInCooldown() {
        controller.startRush(currentTime: 0)
        // Walk the controller forward in 0.5s steps until the rush is
        // past the final wave. The final wave (wave 2) should fire on
        // the second wave boundary, then state should land in .cooldown.
        var now: TimeInterval = 0
        var safetyTicks = 0
        while case .warning = controller.state { controller.update(currentTime: now); now += 0.5; safetyTicks += 1; if safetyTicks > 100 { XCTFail("Took too long to exit warning"); return } }
        safetyTicks = 0
        while case .active = controller.state { controller.update(currentTime: now); now += 0.5; safetyTicks += 1; if safetyTicks > 100 { XCTFail("Took too long to exit active"); return } }
        guard case let .cooldown(endsAt) = controller.state else {
            XCTFail("Expected .cooldown after all waves; got \(controller.state)")
            return
        }
        XCTAssertEqual(
            firedWaves, [0, 1, 2],
            "All three waves should have fired in order"
        )
        XCTAssertEqual(
            completedCount, 1,
            "onRushCompleted should fire exactly once at the end of the rush"
        )
        // The cooldown ends at the last wave time + cooldownSeconds.
        // We don't know the exact last wave time without tracking, but
        // it must be strictly positive.
        XCTAssertGreaterThan(endsAt, now, "Cooldown should end in the future")
    }

    func test_cooldownEnds_returnsToInactive() {
        // Drive a full rush to cooldown, then advance past the cooldown.
        runFullRushEndingInCooldown(startTime: 0)
        guard case let .cooldown(endsAt) = controller.state else {
            XCTFail("Setup error: expected .cooldown after runFullRushEndingInCooldown")
            return
        }
        XCTAssertFalse(controller.isHornTappable, "Horn stays disabled during cooldown")
        controller.update(currentTime: endsAt)
        guard case .inactive = controller.state else {
            XCTFail("Expected .inactive after cooldown ends; got \(controller.state)")
            return
        }
        // The horn is tappable again, and a new rush can be started.
        XCTAssertTrue(controller.isHornTappable, "Horn should be tappable once cooldown finishes")
        controller.startRush(currentTime: endsAt + 1)
        guard case .warning = controller.state else {
            XCTFail("Expected a fresh .warning after a new startRush post-cooldown; got \(controller.state)")
            return
        }
    }

    // MARK: - Cancellation

    func test_cancelDuringWarning_returnsToInactive_firesOnRushCancelled() {
        controller.startRush(currentTime: 0)
        guard case .warning = controller.state else {
            XCTFail("Setup error: expected .warning after startRush")
            return
        }
        controller.cancelRush(reason: .appBackgrounded)
        XCTAssertEqual(controller.state, .inactive)
        XCTAssertEqual(cancelledReasons, [.appBackgrounded], "onRushCancelled should fire exactly once with the supplied reason")
        XCTAssertTrue(controller.isHornTappable, "Horn becomes tappable again after cancellation")
    }

    func test_cancelDuringActive_returnsToInactive_firesOnRushCancelled() {
        controller.startRush(currentTime: 0)
        controller.update(currentTime: 2.0)  // → .active, wave 0 fired
        XCTAssertEqual(firedWaves, [0])
        controller.cancelRush(reason: .expeditionEntered)
        XCTAssertEqual(controller.state, .inactive)
        XCTAssertEqual(cancelledReasons, [.expeditionEntered])
        XCTAssertTrue(controller.isHornTappable)
    }

    func test_cancelDuringInactive_noOp() {
        XCTAssertEqual(controller.state, .inactive)
        controller.cancelRush(reason: .appBackgrounded)
        XCTAssertEqual(controller.state, .inactive)
        XCTAssertTrue(cancelledReasons.isEmpty, "No cancellation callback should fire when no rush is active")
    }

    func test_cancelDoesNotTriggerCooldown() {
        // A cancelled rush should NOT arm the post-rush cooldown. The
        // player should be able to fire the horn again immediately (or
        // after the pre-warning beat) without waiting 90s.
        controller.startRush(currentTime: 0)
        controller.cancelRush(reason: .manuallyCancelled)
        XCTAssertEqual(controller.state, .inactive)
        // The next startRush should land in .warning immediately.
        controller.startRush(currentTime: 100)
        guard case let .warning(_, startedAt, endsAt) = controller.state else {
            XCTFail("Expected .warning after a second startRush following cancel; got \(controller.state)")
            return
        }
        XCTAssertEqual(startedAt, 100, "The second rush's warning should start at the second call's time, not after any cooldown")
        XCTAssertEqual(endsAt, 100 + BearRushTuning.preRushWarningSeconds, accuracy: 0.0001)
    }

    // MARK: - Completion vs. cancellation mutual exclusion

    func test_completionDoesNotFireCancellation() {
        runFullRushEndingInCooldown(startTime: 0)
        XCTAssertEqual(completedCount, 1, "onRushCompleted should fire once")
        XCTAssertTrue(
            cancelledReasons.isEmpty,
            "A completed rush must not also fire onRushCancelled"
        )
    }

    // MARK: - Helpers

    /// Drive the controller from `.inactive` through a full rush into
    /// `.cooldown`. Advances the controller one wave-boundary at a time
    /// because the state machine only processes a single transition
    /// per `update` call — a single big jump in time would skip
    /// intermediate wave boundaries and leave the state mid-`.active`.
    private func runFullRushEndingInCooldown(startTime: TimeInterval) {
        controller.startRush(currentTime: startTime)
        // Step past the warning boundary (also fires wave 0).
        controller.update(currentTime: startTime + BearRushTuning.preRushWarningSeconds + 0.01)
        // Step past the remaining wave boundaries. Each one fires a
        // wave and either advances the state to the next active slot
        // (wave 1) or into cooldown (wave 2). A small overshoot past
        // the boundary ensures we don't land on the exact tick.
        for wave in 1..<BearRushTuning.waveCount {
            let boundary = startTime
                + BearRushTuning.preRushWarningSeconds
                + TimeInterval(wave) * BearRushTuning.secondsBetweenWaves
                + 0.01
            controller.update(currentTime: boundary)
        }
        // Final nudge past the last wave boundary so the state is
        // firmly in `.cooldown` (not still mid-transition).
        let lastBoundary = startTime
            + BearRushTuning.preRushWarningSeconds
            + TimeInterval(BearRushTuning.waveCount) * BearRushTuning.secondsBetweenWaves
            + 0.5
        controller.update(currentTime: lastBoundary)
    }
}
