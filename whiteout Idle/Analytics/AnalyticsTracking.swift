//
//  AnalyticsTracking.swift
//  whiteout Idle
//
//  Lightweight analytics layer for the Hunting Horn feature (issue #2,
//  subagent E). The v1 backend is a console stub (`ConsoleAnalyticsTracker`)
//  — the spec explicitly forbids a second analytics SDK until a future
//  approved product decision. The protocol + global-accessor shape is
//  designed so the backend can be swapped for Firebase / Mixpanel / etc.
//  by replacing `Analytics.shared` with a different `AnalyticsTracking`
//  implementation at app launch.
//
//  Why a protocol:
//  - Production code (GameScene, GameViewController, HuntingHornNode)
//    depends on the protocol, never the concrete `ConsoleAnalyticsTracker`.
//    Tests can install a spy / recording tracker to assert on events
//    without touching real network or stdout.
//  - The protocol accepts arbitrary `(event, properties)` pairs and
//    never crashes on unknown events. Subagents C / D call it with
//    event names that are NOT statically typed (the orchestrator split
//    the typed-event API into `AnalyticsConvenience.swift` so the
//    string-based API is the always-available fallback for ad-hoc
//    call sites).
//
//  Concurrency: the protocol is intentionally `nonisolated` so any
//  actor — including background test queues — can call `track` without
//  crossing an isolation boundary. The default `ConsoleAnalyticsTracker`
//  is also `nonisolated`; its only side effect is a `print` to stdout
//  (or, in tests, a recorded tuple in a spy). The `Analytics.shared`
//  global is `nonisolated(unsafe)` for the same reason: the property
//  is read from many call sites, and the writes happen at app
//  launch / test setup where race-safety is the caller's contract.
//

import Foundation

/// Analytics backend contract. Implementations are expected to be
/// thread-safe and to never throw on `track` — the Hunting Horn
/// feature is a gameplay hot path, and a single dropped event is
/// preferable to a gameplay-visible crash.
protocol AnalyticsTracking: AnyObject {
    /// Record a single analytics event with an arbitrary bag of
    /// string-keyed string-valued properties. Implementations MUST
    /// accept and discard unknown events without crashing — the
    /// orchestrator's contract is "fire-and-forget, never block
    /// gameplay".
    ///
    /// - Parameters:
    ///   - event: A short snake_case event name. See `AnalyticsEvent`
    ///     for the canonical list used by the Hunting Horn feature.
    ///   - properties: A bag of string-keyed string-valued properties.
    ///     Values are always strings on the wire; numbers / booleans
    ///     are encoded by the caller (e.g. `String(usesThisTrial)`).
    func track(event: String, properties: [String: String])
}

extension AnalyticsTracking {
    /// No-properties convenience. Mirrors the spec's
    /// `func track(event: String) { track(event: event, properties: [:]) }`
    /// so call sites that don't have any data to attach can drop the
    /// `properties:` argument entirely.
    func track(event: String) {
        track(event: event, properties: [:])
    }
}

/// Global accessor for the app's analytics backend. Defaults to
/// `ConsoleAnalyticsTracker()` on first read. Tests and any future
/// product-approved real backend swap the implementation by assigning
/// to `Analytics.shared` (the setter is `nonisolated(unsafe)` — the
/// assignment is the caller's responsibility to serialize).
///
/// The default is a stored static property initializer, which Swift
/// evaluates lazily on first access. The initializer does not run
/// until something reads `Analytics.shared`, so the cost is zero for
/// code paths that never call it.
enum Analytics {
    /// The shared analytics backend. `nonisolated(unsafe)` because
    /// the value is read from any actor (SpriteKit scenes, view
    /// controllers, off-main test queues). Writes happen at app
    /// launch and at test setup — places where data-race safety is
    /// the caller's contract, not the type system's. The default
    /// initializer (`ConsoleAnalyticsTracker()`) is the fail-closed
    /// v1 behavior: a no-network, no-third-party-SDK console logger.
    nonisolated(unsafe) static var shared: AnalyticsTracking = ConsoleAnalyticsTracker()
}
