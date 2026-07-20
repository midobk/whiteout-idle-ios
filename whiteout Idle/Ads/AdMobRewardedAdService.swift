//
//  AdMobRewardedAdService.swift
//  whiteout Idle
//
//  Concrete `RewardedAdProviding` backed by Google Mobile Ads (AdMob).
//
//  Lifecycle:
//    1. AppDelegate calls `GADMobileAds.sharedInstance().start(...)` at
//       launch, then constructs the shared `AdMobRewardedAdService` and
//       calls `preload()`.
//    2. `preload()` issues a `GADRewardedAd.load(withAdUnitID:request:)`
//       call. While a load is in flight we don't issue another one — the
//       SDK rejects re-entrant loads on the same instance.
//    3. `presentRewardedAd` is called by GameViewController (never by
//       GameScene). It refuses to present if a presentation is already
//       in flight or if no ad is ready. The `GADRewardedAd`'s
//       `fullScreenContentDelegate` callbacks fire `onReward` (once),
//       `onDismiss` (once, on success), and `onFailure` (once, on async
//       failure). We ALWAYS kick off `preload()` after the presentation
//       lifecycle ends so the next Hunting Horn tap is instant.
//
//  Concurrency: all public API is expected to be called from the main
//  thread. AdMob's `present(fromRootViewController:)` requires the main
//  thread, and SpriteKit's update loop is main-thread anyway, so this is
//  a non-restriction in practice. Internal load completion is dispatched
//  back to main before mutating any state.
//

import GoogleMobileAds
import os
import UIKit

@MainActor
final class AdMobRewardedAdService: NSObject, RewardedAdProviding {

    // MARK: - Per-presentation state
    //
    // These are populated at the start of `presentRewardedAd` and cleared
    // at the end of the presentation lifecycle. They are the single source
    // of truth for "who do I call back?" during a presentation.

    /// Captured at the start of a presentation; fired from the earn-reward
    /// delegate callback (guarded by `didGrantReward`).
    private var pendingOnReward: (() -> Void)?
    /// Captured at the start of a presentation; fired from
    /// `adDidDismissFullScreenContent` if the presentation succeeded.
    private var pendingOnDismiss: (() -> Void)?
    /// Captured at the start of a presentation; fired from
    /// `ad(_:didFailToPresentFullScreenContentWithError:)` if GAD reports
    /// an async failure.
    private var pendingOnFailure: ((Error) -> Void)?

    // MARK: - Per-presentation flags

    /// True between `GADRewardedAd.load(...)` issuing its request and the
    /// load completing (success or failure). Prevents re-entrant loads.
    private var isLoading: Bool = false

    /// True between the first `present(fromRootViewController:)` call and
    /// the final `adDidDismissFullScreenContent` (or async failure)
    /// callback. Blocks re-entry.
    private var isPresenting: Bool = false

    /// Earned-reward one-shot guard. AdMob can fire the earn callback more
    /// than once if the player dismisses and re-presents the ad quickly,
    /// and on at least one observed iOS 18 build the same callback fires
    /// twice for a single impression. We MUST collapse that to one.
    private var didGrantReward: Bool = false

    /// True once `pendingOnFailure` has been delivered for the current
    /// presentation. Prevents a dismiss callback from also firing after
    /// an async failure (AdMob sometimes calls both on a failed
    /// presentation; only one outcome is allowed by the protocol).
    private var didFireFailure: Bool = false

    // MARK: - Persistent state

    /// The currently loaded ad, if any. Becomes nil as soon as a
    /// presentation lifecycle starts so we don't accidentally present it
    /// twice.
    private var rewardedAd: RewardedAd?

    private let configuration: AdMobConfiguration
    private static let log = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "camera.whiteout-Idle",
        category: "AdMobRewardedAdService"
    )

    @MainActor
    init(configuration: AdMobConfiguration = AdMobConfiguration()) {
        self.configuration = configuration
        super.init()
    }

    // MARK: - RewardedAdProviding

    var isReady: Bool {
        rewardedAd != nil && !isPresenting
    }

    nonisolated func preload() {
        // The class is `@MainActor`, but the GAD `load` API is
        // `nonisolated` and its completion handler runs on a background
        // queue. We hop back to the main actor before mutating state.
        Task { @MainActor [weak self] in
            await self?.preloadOnMain()
        }
    }

    @MainActor
    private func preloadOnMain() async {
        // If we already have a loaded ad, no work to do.
        if rewardedAd != nil { return }
        // If a load is already in flight, no work to do.
        if isLoading { return }

        isLoading = true
        let request = Request()
        // Non-personalized ads by default — we do not request ATT permission
        // anywhere in the game and the test IDs are non-personalized anyway.
        let extras = Extras()
        extras.additionalParameters = ["npa": "1"]
        request.register(extras)

        Self.log.debug("preload: requesting rewarded ad for unit \(self.configuration.rewardedAdUnitID, privacy: .public)")

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            RewardedAd.load(
                with: configuration.rewardedAdUnitID,
                request: request
            ) { [weak self] ad, error in
                // AdMob invokes this completion on a background thread.
                // We hop to the main actor to mutate state.
                let capturedSelf = self
                Task { @MainActor in
                    guard let strongSelf = capturedSelf else {
                        continuation.resume()
                        return
                    }
                    strongSelf.isLoading = false
                    if let error = error {
                        Self.log.error("preload: failed to load ad: \(error.localizedDescription, privacy: .public)")
                        // Leave `rewardedAd` nil; the next `preload()`
                        // (e.g. on the next scene enter) will retry. We
                        // don't surface load failures via `onFailure`
                        // because that callback is presentation-scoped,
                        // not load-scoped.
                        continuation.resume()
                        return
                    }
                    guard let ad = ad else {
                        Self.log.error("preload: load returned nil ad with no error (shouldn't happen)")
                        continuation.resume()
                        return
                    }
                    ad.fullScreenContentDelegate = strongSelf
                    strongSelf.rewardedAd = ad
                    Self.log.debug("preload: rewarded ad ready")
                    continuation.resume()
                }
            }
        }
    }

    func presentRewardedAd(
        from viewController: UIViewController,
        onReward: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        onFailure: @escaping (Error) -> Void
    ) {
        if isPresenting {
            Self.log.notice("presentRewardedAd: refused — another presentation is already in flight")
            onFailure(RewardedAdError.alreadyPresenting)
            return
        }

        guard let ad = rewardedAd else {
            Self.log.notice("presentRewardedAd: refused — no ad ready")
            onFailure(RewardedAdError.notReady)
            return
        }

        // Capture the per-presentation callbacks BEFORE we hand off to GAD.
        // The delegate methods below fire exactly one of these per call.
        pendingOnReward = onReward
        pendingOnDismiss = onDismiss
        pendingOnFailure = onFailure
        didGrantReward = false
        didFireFailure = false
        isPresenting = true

        // Hand the ad off to GAD and clear our local reference so a second
        // concurrent `presentRewardedAd` fails fast with `.notReady` (the
        // presentation itself is now GAD's responsibility).
        rewardedAd = nil

        // `present(from:userDidEarnRewardHandler:)` is non-throwing in the
        // v12.14 SDK. Failures arrive asynchronously via the
        // `FullScreenContentDelegate` callbacks below
        // (`didFailToPresentFullScreenContentWithError`). The only failure
        // path we surface synchronously is "no root VC" — GAD will
        // gracefully no-op and we'll never get a dismiss callback in that
        // case, so we pre-empt with a defensive check.
        guard viewController.view.window != nil || viewController.presentingViewController != nil || viewController.isViewLoaded else {
            Self.log.notice("presentRewardedAd: no usable view controller (not loaded, no window, not presenting)")
            deliverFailure(RewardedAdError.noRootViewController)
            endPresentationLifecycle()
            return
        }

        ad.present(from: viewController, userDidEarnRewardHandler: { [weak self] in
            // The user earned the reward. AdMob invokes this on the
            // main thread. We MUST be careful here: this callback can
            // fire more than once per presentation on some iOS 18
            // builds, so the `didGrantReward` guard is load-bearing.
            guard let self else { return }
            if self.didGrantReward {
                Self.log.warning("presentRewardedAd: GAD fired the earn callback more than once — suppressed duplicate (this is a known iOS 18 GAD quirk)")
                return
            }
            self.didGrantReward = true
            Self.log.debug("presentRewardedAd: reward granted")
            self.pendingOnReward?()
        })
    }

    // MARK: - Presentation lifecycle helpers

    /// Fire `pendingOnFailure` exactly once for the current presentation.
    /// After this, `pendingOnDismiss` will NOT be fired (the contract is
    /// "exactly one of `onFailure` / `onDismiss` per call").
    private func deliverFailure(_ error: Error) {
        guard !didFireFailure else { return }
        didFireFailure = true
        pendingOnFailure?(error)
    }

    /// Fire `pendingOnDismiss` exactly once for the current presentation.
    /// Skipped if a failure was already delivered for this call.
    private func deliverDismiss() {
        guard !didFireFailure else { return }
        pendingOnDismiss?()
    }

    /// Reset per-presentation state and kick off a preload for the next ad.
    /// Safe to call multiple times — `preload()` is idempotent.
    private func endPresentationLifecycle() {
        isPresenting = false
        pendingOnReward = nil
        pendingOnDismiss = nil
        pendingOnFailure = nil
        didGrantReward = false
        didFireFailure = false
        preload()
    }
}

// MARK: - FullScreenContentDelegate

extension AdMobRewardedAdService: FullScreenContentDelegate {
    // The `FullScreenContentDelegate` protocol is `@MainActor` in the
    // v12.14 SDK (the Objective-C methods are tagged
    // `NS_SWIFT_UI_ACTOR`). Because the class is `@MainActor`, the
    // conformance is satisfied trivially.

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        Self.log.error("GAD: didFailToPresentFullScreenContent: \(error.localizedDescription, privacy: .public)")
        deliverFailure(RewardedAdError.presentationFailed(underlying: error))
        endPresentationLifecycle()
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        Self.log.debug("GAD: adDidDismissFullScreenContent")
        // Fire dismiss only if the presentation actually succeeded
        // (i.e. no async failure was reported for this call).
        if !didFireFailure {
            deliverDismiss()
        }
        endPresentationLifecycle()
    }
}
