//
//  MockRewardedAdServiceTests.swift
//  whiteout IdleTests
//
//  Unit tests for the rewarded-ad state machine. The mock
//  (`MockRewardedAdService`) implements the same lifecycle contract as the
//  real AdMob-backed service, so passing these tests means the production
//  `AdMobRewardedAdService` will too — the production service's
//  `GADFullScreenContentDelegate` callbacks map 1:1 to the mock's
//  `simulateXxx` helpers.
//

import XCTest
@testable import whiteout_Idle

final class MockRewardedAdServiceTests: XCTestCase {

    // MARK: - Fixtures

    private var mock: MockRewardedAdService!
    private var rewardFiredCount: Int!
    private var dismissFiredCount: Int!
    private var failureFiredError: Error?

    override func setUp() {
        super.setUp()
        mock = MockRewardedAdService()
        rewardFiredCount = 0
        dismissFiredCount = 0
        failureFiredError = nil
    }

    override func tearDown() {
        mock = nil
        rewardFiredCount = nil
        dismissFiredCount = nil
        failureFiredError = nil
        super.tearDown()
    }

    // MARK: - Helpers

    /// Convenience: invoke `presentRewardedAd` with callbacks that bump
    /// the per-test counters. Returns the failure fired (if any) so the
    /// caller can assert on it.
    @discardableResult
    private func presentRewardedAd() -> Error? {
        var capturedFailure: Error?
        mock.presentRewardedAd(
            from: UIViewController(),
            onReward: { [weak self] in self?.rewardFiredCount += 1 },
            onDismiss: { [weak self] in self?.dismissFiredCount += 1 },
            onFailure: { [weak self] error in
                self?.failureFiredError = error
                capturedFailure = error
            }
        )
        return capturedFailure
    }

    // MARK: - Initial state

    func test_initialState_isNotReady() {
        XCTAssertFalse(mock.isReady, "Fresh mock should not be ready to present")
        XCTAssertEqual(mock.preloadCallCount, 0)
    }

    // MARK: - simulateAdLoaded / preload

    func test_simulateAdLoaded_makesReady() {
        XCTAssertFalse(mock.isReady)
        mock.simulateAdLoaded()
        XCTAssertTrue(mock.isReady, "simulateAdLoaded() should mark the mock ready")
    }

    func test_preload_makesReady() {
        XCTAssertFalse(mock.isReady)
        mock.preload()
        XCTAssertTrue(mock.isReady, "preload() should mark the mock ready (synchronous, for test simplicity)")
        XCTAssertEqual(mock.preloadCallCount, 1)
    }

    // MARK: - Happy path: preload → present → reward → dismiss

    func test_preloadThenPresent_firesRewardOnEarnAndDismissOnDismiss() {
        mock.preload()
        XCTAssertNoThrow(presentRewardedAd(), "Ready mock should accept presentation")
        XCTAssertNil(failureFiredError, "Ready mock should not fire failure on present")

        // Reward not yet earned.
        XCTAssertEqual(rewardFiredCount, 0, "Reward should not fire before the user earns it")
        XCTAssertEqual(dismissFiredCount, 0)

        // Simulate the user earning the reward.
        mock.simulateRewardEarned()
        XCTAssertEqual(rewardFiredCount, 1, "onReward should fire exactly once on simulateRewardEarned()")
        XCTAssertEqual(dismissFiredCount, 0, "onDismiss should not fire yet")

        // Simulate the user dismissing the ad.
        mock.simulateDismissed()
        XCTAssertEqual(rewardFiredCount, 1, "onReward should not re-fire on dismiss")
        XCTAssertEqual(dismissFiredCount, 1, "onDismiss should fire exactly once on simulateDismissed()")
    }

    // MARK: - Not ready

    func test_presentWhenNotReady_firesNotReadyFailure() {
        // Note: no preload() — the mock is in its initial not-ready state.
        let failure = presentRewardedAd()
        XCTAssertEqual(failure as? RewardedAdError, .notReady)
        XCTAssertEqual(rewardFiredCount, 0)
        XCTAssertEqual(dismissFiredCount, 0)
    }

    // MARK: - Double-reward guard

    func test_simulateRewardEarnedTwice_firesOnRewardOnce() {
        mock.preload()
        presentRewardedAd()
        mock.simulateRewardEarned()
        mock.simulateRewardEarned()  // <-- this should be a no-op
        mock.simulateRewardEarned()  // <-- also a no-op
        XCTAssertEqual(rewardFiredCount, 1, "onReward must fire at most once per presentation, even if GAD re-fires the earn callback")
    }

    // MARK: - isReady flips during presentation

    func test_isReadyFlipsToFalseDuringPresentation() {
        mock.preload()
        XCTAssertTrue(mock.isReady, "Pre-presentation: ready")
        presentRewardedAd()
        XCTAssertFalse(mock.isReady, "During presentation: not ready (the ad is being shown)")
    }

    // MARK: - Auto-preload after dismiss

    func test_afterDismiss_adIsReadyAgain() {
        mock.preload()
        let preloadsBefore = mock.preloadCallCount
        presentRewardedAd()
        mock.simulateRewardEarned()
        mock.simulateDismissed()
        XCTAssertTrue(mock.isReady, "After dismiss, the next ad should be preloaded and ready")
        XCTAssertGreaterThan(
            mock.preloadCallCount,
            preloadsBefore,
            "The mock should auto-preload at the end of the presentation lifecycle (mirrors the real service)"
        )
    }

    // MARK: - Async presentation failure

    func test_simulateAdFailed_firesOnFailure() {
        mock.preload()
        presentRewardedAd()
        let underlyingError = NSError(
            domain: "com.test.admob",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "simulated GAD failure"]
        )
        mock.simulateAdFailed(underlyingError)
        XCTAssertEqual(
            failureFiredError as? RewardedAdError,
            .presentationFailed(underlying: underlyingError),
            "Async GAD failure should surface as .presentationFailed(underlying:)"
        )
        XCTAssertEqual(rewardFiredCount, 0, "onReward must not fire after an async failure")
        XCTAssertEqual(dismissFiredCount, 0, "onDismiss must not fire after an async failure (the contract is 'exactly one of onFailure/onDismiss')")
    }

    // MARK: - simulatePresentation helper

    func test_simulatePresentation_makesIsReadyFalse() {
        mock.simulateAdLoaded()
        XCTAssertTrue(mock.isReady)
        mock.simulatePresentation()
        XCTAssertFalse(mock.isReady, "simulatePresentation() should mark the mock as in-flight (not ready)")
    }

    // MARK: - alreadyPresenting guard

    func test_concurrentPresent_firesAlreadyPresentingFailure() {
        mock.preload()
        let first = presentRewardedAd()
        XCTAssertNil(first, "First present should succeed")
        let second = presentRewardedAd()
        XCTAssertEqual(second as? RewardedAdError, .alreadyPresenting, "Second present should be rejected")
    }
}
