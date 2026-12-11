//
//  ConsoleAnalyticsTracker.swift
//  whiteout Idle
//
//  The default `AnalyticsTracking` implementation for v1 of the
//  Hunting Horn analytics layer (issue #2, subagent E). Logs each
//  `track` call to stdout in DEBUG builds; in Release builds the
//  body is a no-op so the compiler can drop the print entirely.
//
//  Why a console logger:
//  - The spec explicitly forbids a second analytics SDK for this
//    issue: "Do not add a second analytics SDK solely for this issue
//    unless required by an already approved product decision." A
//    console logger is the approved v1 choice and is the fail-closed
//    default for `Analytics.shared`.
//  - During development (the only phase where Hunting Horn is
//    expected to be tuned), the console output gives the developer a
//    direct view of the event stream without needing to attach a
//    debugger to a network tap.
//  - In Release builds, the #if DEBUG guard makes the call a
//    literal no-op. No strings are formatted, no allocations happen,
//    no I/O is issued — the cost is the same as a function call that
//    returns Void.
//
//  Concurrency: `nonisolated` because the protocol is `nonisolated`
//  and the only side effect (a `print`) is thread-safe. The class
//  has no mutable state of its own, so a single shared instance is
//  safe to call from any thread.
//

import Foundation

/// Logs analytics events to the console. Default `AnalyticsTracking`
/// implementation; replaceable via `Analytics.shared = ...` in tests
/// or by a future product-approved real backend.
nonisolated final class ConsoleAnalyticsTracker: AnalyticsTracking {

    /// Tracks how many events have been observed in DEBUG builds.
    /// Tests that need to assert "did this tracker see at least one
    /// event?" can read this. Not meaningful in Release (the counter
    /// is also `#if DEBUG` so the property simply does not exist in
    /// Release).
    #if DEBUG
    private(set) var trackedEventCount: Int = 0
    #endif

    init() {}

    /// Format a `track` call as a single line of "📊 [event] key=value, key=value"
    /// and print it. Empty `properties` short-circuits to "📊 [event]" with
    /// no trailing space. Property keys are sorted alphabetically so the
    /// output is deterministic (it makes log diffing across runs possible).
    ///
    /// In Release builds this is a literal no-op (the compiler drops the
    /// method body via `#if DEBUG`). The argument evaluation cost is the
    /// only thing the call site pays.
    func track(event: String, properties: [String: String]) {
        #if DEBUG
        trackedEventCount += 1
        if properties.isEmpty {
            print("📊 [\(event)]")
        } else {
            // Sort by key for deterministic output. The bag of properties
            // is unordered by Swift's `[String: String]` semantics, so
            // two equivalent calls would otherwise produce different
            // lines depending on hash order.
            let formatted = properties
                .sorted { $0.key < $1.key }
                .map { "\($0.key)=\($0.value)" }
                .joined(separator: ", ")
            print("📊 [\(event)] \(formatted)")
        }
        #endif
    }
}
