//
//  MockRewardedAdService.swift
//  whiteout Idle
//
//  In-memory test double for `RewardedAdProviding`. Tests drive the
//  state machine explicitly via `simulateAdLoaded`, `simulateRewardEarned`,
//  etc., so they don't need to wait for any real network round-trips.
//
//  Mapping from real AdMob to mock:
//    - real `preload()`              → mock `preload()` (sets `isReady = true`)
//    - real `GADRewardedAd.load`     → mock `simulateAdLoaded()` (same effect)
//    - real `ad.present(...)`        → mock `presentRewardedAd(...)` (enters
//                                       presenting state synchronously)
//    - real earn-reward callback     → mock `simulateRewardEarned()`
//    - real `adDidDismiss...`        → mock `simulateDismissed()`
//    - real `didFailToPresent...`    → mock `simulateAdFailed(_:)`
//

import UIKit

final class MockRewardedAdService: RewardedAdProviding {

    // MARK: - Per-presentation state (mirrors the real service)

    private var pendingOnReward: (() -> Void)?
    private var pendingOnDismiss: (() -> Void)?
    private var pendingOnFailure: ((Error) -> Void)?

    private var didGrantReward = false
    private var didFireFailure = false
    private var isPresenting = false

    /// Number of times `preload()` has been invoked. Tests use this to
    /// verify that the real service's "auto-preload after presentation"
    /// contract holds.
    private(set) var preloadCallCount: Int = 0

    /// Number of times `presentRewardedAd` has been called. Used to assert
    /// that already-presenting rejections don't increment the call count.
    private(set) var presentCallCount: Int = 0

    // MARK: - State

    /// True when a rewarded ad is "loaded" and ready to present. Tests
    /// flip this with `preload()` or `simulateAdLoaded()`.
    private var hasLoadedAd: Bool = false

    var isReady: Bool {
        hasLoadedAd && !isPresenting
    }

    // MARK: - RewardedAdProviding

    func preload() {
        preloadCallCount += 1
        // In the real service, `preload()` is idempotent: if a load is
        // already in flight or an ad is already loaded, it no-ops. The
        // mock is even simpler — we just set the ready flag. Tests that
        // want to verify "no double load" can check `preloadCallCount` and
        // observe the desired side effects.
        hasLoadedAd = true
    }

    func presentRewardedAd(
        from viewController: UIViewController,
        onReward: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        onFailure: @escaping (Error) -> Void
    ) {
        presentCallCount += 1

        if isPresenting {
            onFailure(RewardedAdError.alreadyPresenting)
            return
        }

        guard hasLoadedAd else {
            onFailure(RewardedAdError.notReady)
            return
        }

        // Capture callbacks and transition to "presenting" state. Mirrors
        // the real service's pre-present handoff.
        pendingOnReward = onReward
        pendingOnDismiss = onDismiss
        pendingOnFailure = onFailure
        didGrantReward = false
        didFireFailure = false
        isPresenting = true
        hasLoadedAd = false
    }

    // MARK: - Test helpers

    /// Mark the mock as having a loaded ad. Equivalent to a successful
    /// `preload()`. Idempotent.
    func simulateAdLoaded() {
        preloadCallCount += 1
        hasLoadedAd = true
    }

    /// Drive the mock into the "presenting" state WITHOUT capturing any
    /// callbacks. Useful for tests that want to set up the post-present
    /// state and then drive `simulateRewardEarned` / `simulateDismissed`
    /// without going through `presentRewardedAd` (e.g. when the test is
    /// only interested in `isReady` flipping to `false`).
    ///
    /// If you DO want callbacks, just call `presentRewardedAd` directly —
    /// it already transitions to the presenting state synchronously.
    func simulatePresentation() {
        isPresenting = true
        hasLoadedAd = false
    }

    /// Fire the user-did-earn-reward callback. Guarded to fire `onReward`
    /// at most once per presentation, even if called multiple times (this
    /// mirrors the real AdMob quirk the production service also guards
    /// against).
    func simulateRewardEarned() {
        guard isPresenting, !didFireFailure else { return }
        guard !didGrantReward else { return }
        didGrantReward = true
        pendingOnReward?()
    }

    /// Fire the ad-dismissed callback and end the presentation lifecycle.
    /// Triggers an automatic `preload()` so the next `presentRewardedAd`
    /// call has an ad ready (mirrors the real service's "always re-preload
    /// after the lifecycle ends" behavior).
    func simulateDismissed() {
        guard isPresenting else { return }
        if !didFireFailure {
            pendingOnDismiss?()
        }
        endPresentationLifecycle()
    }

    /// Simulate an asynchronous AdMob presentation failure (the
    /// `ad(_:didFailToPresentFullScreenContentWithError:)` delegate
    /// path). Fires `onFailure(.presentationFailed(underlying:))` exactly
    /// once and ends the presentation lifecycle (which auto-preloads the
    /// next ad).
    func simulateAdFailed(_ error: Error) {
        guard isPresenting else { return }
        if !didFireFailure {
            didFireFailure = true
            pendingOnFailure?(RewardedAdError.presentationFailed(underlying: error))
        }
        endPresentationLifecycle()
    }

    // MARK: - Internal

    private func endPresentationLifecycle() {
        isPresenting = false
        pendingOnReward = nil
        pendingOnDismiss = nil
        pendingOnFailure = nil
        didGrantReward = false
        didFireFailure = false
        // Mirror the real service: always kick off the next preload so the
        // player isn't stuck waiting for the next ad load.
        preload()
    }
}
