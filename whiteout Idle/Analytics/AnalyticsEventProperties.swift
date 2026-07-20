//
//  AnalyticsEventProperties.swift
//  whiteout Idle
//
//  Typed property keys for the Hunting Horn bear-rush analytics
//  layer (issue #2, subagent E). Mirrors `AnalyticsEvent` — an
//  enum with `String` rawValues so call sites use
//  `AnalyticsEventProperty.chapter.rawValue` instead of a typo-
//  prone string literal.
//
//  The on-the-wire property names are the snake_case string
//  declared in the spec; case names are camelCase Swift to match
//  the project's naming convention. The set is the union of all
//  property keys fired by the 8 events; individual events use
//  only a subset (documented in the property's doc comment).
//

import Foundation

/// Typed property keys for Hunting Horn analytics events. The
/// rawValue is the snake_case string written to the analytics
/// backend; case names are camelCase Swift to match the project's
/// naming convention.
enum AnalyticsEventProperty: String {
    /// The current frontier chapter (1-indexed). Fired by every
    /// event in the Hunting Horn feature.
    case chapter = "chapter"

    /// The number of bears still needed to complete the active
    /// frontier trial. Fired by `rewarded_horn_impression` (the
    /// only event where the player is choosing whether to press
    /// the horn).
    case remainingBearTarget = "remaining_bears"

    /// The number of horn uses already burned in the current trial.
    /// Capped at `BearRushTuning.maxRushesPerTrial` (2). Fired by
    /// `rewarded_horn_impression`, `rewarded_horn_tapped`,
    /// `bear_rush_started`, `bear_rush_completed`, and
    /// `bear_rush_trial_completed`.
    case usesThisTrial = "uses_this_trial"

    /// Coarse category for ad presentation failures. One of:
    /// `"not_ready"`, `"already_presenting"`, `"no_root_vc"`,
    /// `"presentation_failed"`, or `"unknown"`. Fired only by
    /// `rewarded_ad_failed`.
    case failureCategory = "failure_category"

    /// Wall-clock duration of a completed bear rush, in seconds.
    /// Measured from the `.warning` transition (`startRushFromAd`)
    /// to the `.cooldown` transition (`onRushCompleted`). Fired
    /// only by `bear_rush_completed`.
    case rushDurationSeconds = "rush_duration_seconds"

    /// Number of waves the controller actually fired during a
    /// completed rush. Always 3 in v1 (matches
    /// `BearRushTuning.waveCount`) but recorded as a property
    /// for future tuning flexibility. Fired only by
    /// `bear_rush_completed`.
    case wavesSpawned = "waves_spawned"

    /// Number of bears the spawn helper actually placed on the
    /// hunting ground during a completed rush. May be less than
    /// `waves_spawned * bears_per_wave` if the live-cap
    /// (`min(economy.maxBears, safeLiveEnemyLimit)`) was already
    /// saturated when a wave fired. Fired only by
    /// `bear_rush_completed`.
    case bearsSpawned = "bears_spawned"
}
