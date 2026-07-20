//
//  AnalyticsEvent.swift
//  whiteout Idle
//
//  Typed event names for the Hunting Horn bear-rush analytics layer
//  (issue #2, subagent E). Eight events are required by the spec;
//  they are defined here as `String`-rawValue enum cases so call sites
//  can use `AnalyticsEvent.rewardedHornImpression.rawValue` instead
//  of a typo-prone string literal.
//
//  Why an enum:
//  - Typos become compile errors. `"rewarded_horn_impression"` as a
//    string is a fat-finger away from `"rewarded_horn_impession"`;
//    `AnalyticsEvent.rewardedHornImpression.rawValue` is one symbol.
//  - The event list is a closed set: the orchestrator defined all 8
//    events. Adding a new event is a one-file edit that the compiler
//    can then propagate as a switch-exhaustiveness check across
//    every site that lists events.
//  - The rawValue is the canonical on-the-wire name. Tests can
//    pin `AnalyticsEvent.allCases.map(\.rawValue)` to a literal array
//    to detect an accidental rename.
//
//  The string-based API on the protocol is the always-available
//  fallback; this enum is layered ON TOP of it via
//  `AnalyticsConvenience.swift`. Both work; the enum is the
//  preferred form for new call sites.
//

import Foundation

/// The 8 canonical analytics events fired by the Hunting Horn feature
/// (issue #2). The rawValue is the snake_case string written to the
/// analytics backend; case names are camelCase Swift to match the
/// project's naming convention.
enum AnalyticsEvent: String, CaseIterable {
    /// The horn CTA became visible to the player. Fired by the
    /// `HuntingHornNode` on the hidden → visible transition.
    /// Properties: `chapter`, `uses_this_trial`, `remaining_bears`.
    case rewardedHornImpression = "rewarded_horn_impression"

    /// The player tapped the horn. Fired by `HuntingHornNode` on
    /// the eligible-tap path. Properties: `chapter`, `uses_this_trial`.
    case rewardedHornTapped = "rewarded_horn_tapped"

    /// The rewarded ad presentation started. Fired by
    /// `GameViewController` at the moment the AdMob present call
    /// is dispatched. Properties: `chapter`.
    case rewardedAdStarted = "rewarded_ad_started"

    /// The AdMob earn-reward callback landed. Fired by
    /// `GameViewController` from the `onReward` closure. The
    /// `bearRushRewardEarned` notification still fires immediately
    /// after — this event is purely for the analytics trail.
    /// Properties: `chapter`.
    case rewardedAdCompleted = "rewarded_ad_completed"

    /// The AdMob presentation failed (not ready, another
    /// presentation in flight, GAD didFailToPresent, etc.). Fired
    /// by `GameViewController` from the `onFailure` closure.
    /// Properties: `chapter`, `failure_category`.
    case rewardedAdFailed = "rewarded_ad_failed"

    /// A bear rush started. The state machine transitioned from
    /// `.inactive` to `.warning`. Fired by `GameScene` at the start
    /// of `startRushFromAd()` (subagent C's wiring point).
    /// Properties: `chapter`, `uses_this_trial`.
    case bearRushStarted = "bear_rush_started"

    /// A bear rush completed all waves. Fired by `GameScene` from
    /// the `bearRushController.onRushCompleted` callback. This is
    /// the one event subagent E (this file's owner) wires in
    /// `GameScene.swift` itself.
    /// Properties: `chapter`, `uses_this_trial`,
    /// `rush_duration_seconds`, `waves_spawned`, `bears_spawned`.
    case bearRushCompleted = "bear_rush_completed"

    /// The frontier trial's bear counter reached its target during
    /// or after a rush. The "trial completed" path is mid-rush in
    /// the normal flow, so this event captures the cross-feature
    /// relationship. Fired by `GameScene` from subagent D's
    /// lifecycle hook (TODO for subagent D if it doesn't ship).
    /// Properties: `chapter`, `uses_this_trial`.
    case bearRushTrialCompleted = "bear_rush_trial_completed"
}
