//
//  RewardedAdProviding.swift
//  whiteout Idle
//
//  Abstraction over a rewarded-ad provider (AdMob-backed by default, but
//  GameScene / GameViewController only ever depend on this protocol).
//
//  Why a protocol:
//  - SpriteKit gameplay code must stay decoupled from the Google Mobile Ads
//    SDK so it remains testable and so the ad provider can be swapped (e.g.
//    for a test double in unit tests, or a future in-house reward system).
//  - The lifecycle contract is "exactly one of `onReward` OR `onFailure` is
//    fired per `presentRewardedAd` call, and `onDismiss` is always fired
//    once the presentation UI is gone." This is the contract the rest of
//    the game relies on for the Hunting Horn feature.
//

import UIKit

/// Errors surfaced by a `RewardedAdProviding` implementation.
///
/// `presentationFailed(underlying:)` carries the GAD-internal error, which
/// is `NSError`-backed but typed as `any Error` so the enum stays
/// framework-agnostic. We synthesize equality on the enum's tag and a
/// string representation of the underlying error — this is enough for
/// unit tests to assert on the case, but it deliberately does NOT
/// participate in `Equatable` synthesis (the underlying GAD error may
/// carry non-value types).
enum RewardedAdError: Error, Equatable {
    /// `presentRewardedAd` was called while no ad was loaded.
    case notReady
    /// `presentRewardedAd` was called while a presentation was already in flight.
    case alreadyPresenting
    /// The ad failed to present (GAD internal error, etc.).
    case presentationFailed(underlying: Error)
    /// The app has no root view controller to present from.
    case noRootViewController

    /// Custom `Equatable` so unit tests can compare against literal cases
    /// like `.notReady` and `.alreadyPresenting` without unwrapping the
    /// underlying error. For `.presentationFailed`, we compare by the
    /// error's `localizedDescription` (sufficient for the test suite's
    /// purposes — a stricter cross-process equality isn't possible here
    /// because GAD errors are not value types).
    static func == (lhs: RewardedAdError, rhs: RewardedAdError) -> Bool {
        switch (lhs, rhs) {
        case (.notReady, .notReady),
             (.alreadyPresenting, .alreadyPresenting),
             (.noRootViewController, .noRootViewController):
            return true
        case let (.presentationFailed(lErr), .presentationFailed(rErr)):
            return lErr.localizedDescription == rErr.localizedDescription
        default:
            return false
        }
    }
}

/// Abstraction over a rewarded-ad provider.
///
/// The Hunting Horn feature in `GameScene` resolves a single shared
/// `RewardedAdProviding` (see `RewardedAdProviding.shared`) and hands its
/// callbacks to the player. Implementations MUST guarantee:
///
/// - `onReward` is fired at most once per `presentRewardedAd` call.
///   (AdMob can fire the user-did-earn-reward callback more than once if the
///   player dismisses and re-presents the ad quickly — the implementation
///   is responsible for collapsing that to a single fire.)
/// - `onDismiss` is fired exactly once per `presentRewardedAd` call, after
///   the presentation UI is gone.
/// - `onFailure` is fired at most once per `presentRewardedAd` call, and
///   mutually exclusively with `onReward`.
protocol RewardedAdProviding: AnyObject {
    /// True when a rewarded ad is loaded and ready to present. Becomes false
    /// as soon as a presentation starts; the implementation is expected to
    /// re-preload the next ad when the current one is consumed.
    var isReady: Bool { get }

    /// Kick off (or no-op) loading the next rewarded ad. Safe to call
    /// repeatedly; implementations should be idempotent.
    func preload()

    /// Present the currently loaded rewarded ad.
    ///
    /// - Parameters:
    ///   - viewController: The view controller to present the ad from. Pass
    ///     the topmost view controller in the active scene so the modal lands
    ///     on top of the gameplay view controller.
    ///   - onReward: Fired exactly once if the user watched the ad long
    ///     enough to earn the reward.
    ///   - onDismiss: Fired exactly once after the ad is fully dismissed
    ///     (whether the reward was earned or not).
    ///   - onFailure: Fired exactly once if the ad could not be presented
    ///     (not ready, another presentation in flight, root VC missing, etc.).
    func presentRewardedAd(
        from viewController: UIViewController,
        onReward: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        onFailure: @escaping (Error) -> Void
    )
}

// MARK: - Shared instance

/// Holder for the app-wide `RewardedAdProviding` singleton. A `class`
/// (not a `static var` on the protocol extension, which Swift forbids)
/// so we can mutate it from `AppDelegate` at launch. Marked
/// `nonisolated(unsafe)` because the property is only ever written from
/// the main thread during app launch and read from any actor that needs
/// to drive the ad lifecycle.
final class RewardedAdProvidingBox: @unchecked Sendable {
    nonisolated(unsafe) static var shared: RewardedAdProviding = UnconfiguredRewardedAdService()
}

extension RewardedAdProviding {
    /// Shared instance for the app. Populated by `AppDelegate` at launch.
    /// Defaults to an `UnconfiguredRewardedAdService` (a fail-closed
    /// placeholder) so any code that touches the shared instance before
    /// the SDK boots gets a deterministic `.notReady` failure.
    ///
    /// The setter is on `RewardedAdProvidingBox` directly (see
    /// `AppDelegate.didFinishLaunchingWithOptions`); you can't add a
    /// setter to a protocol-extension static in Swift.
    static var shared: RewardedAdProviding {
        RewardedAdProvidingBox.shared
    }
}

/// Placeholder returned by `RewardedAdProviding.shared` until `AppDelegate`
/// finishes wiring up the real `AdMobRewardedAdService`. Any call to
/// `presentRewardedAd` on it fires `onFailure(.notReady)` synchronously,
/// which is the safe fail-closed behavior (the Hunting Horn button just
/// silently does nothing if the player mashes it before the SDK boots).
final class UnconfiguredRewardedAdService: RewardedAdProviding {
    var isReady: Bool { false }
    func preload() {}
    func presentRewardedAd(
        from viewController: UIViewController,
        onReward: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        onFailure: @escaping (Error) -> Void
    ) {
        onFailure(RewardedAdError.notReady)
    }
}
