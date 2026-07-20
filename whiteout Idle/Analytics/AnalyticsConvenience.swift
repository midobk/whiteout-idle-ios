//
//  AnalyticsConvenience.swift
//  whiteout Idle
//
//  The typed API on top of `AnalyticsTracking`'s string-based
//  contract. The protocol accepts arbitrary `(String, [String: String])`
//  pairs (so future ad-hoc call sites can fire events without
//  modifying this file), but the eight Hunting Horn events + their
//  property keys are closed sets — a typo in
//  `"uses_this_trial"` should be a compile error, not a silent
//  missing property on the analytics dashboard.
//
//  This file is the single place that translates
//  `(AnalyticsEvent, [AnalyticsEventProperty: String])` into the
//  string-based protocol call. The conversion uses
//  `Dictionary(uniqueKeysWithValues:)` which traps on duplicate
//  keys — in practice that's a programmer error (the caller
//  constructed a property bag with the same enum case twice),
//  and crashing fast is the right behavior.
//

import Foundation

extension AnalyticsTracking {
    /// Track a typed event with a typed property bag. The preferred
    /// form for new call sites — the raw `track(event:properties:)`
    /// signature is the always-available fallback for ad-hoc use
    /// and for call sites where the property names are computed.
    ///
    /// - Parameters:
    ///   - event: One of the 8 canonical `AnalyticsEvent` cases.
    ///   - properties: A dictionary keyed by `AnalyticsEventProperty`.
    ///     Empty by default so call sites that don't have any data
    ///     to attach can drop the argument.
    func track(_ event: AnalyticsEvent,
               properties: [AnalyticsEventProperty: String] = [:]) {
        // `uniqueKeysWithValues:` traps on duplicate keys. In practice
        // the caller constructs a literal dictionary so duplicates
        // would be a programmer error; crashing fast is the right
        // behavior.
        let stringKeyed = Dictionary(
            uniqueKeysWithValues: properties.map { ($0.key.rawValue, $0.value) }
        )
        track(event: event.rawValue, properties: stringKeyed)
    }
}
