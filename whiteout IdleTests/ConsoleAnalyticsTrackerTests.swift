//
//  ConsoleAnalyticsTrackerTests.swift
//  whiteout IdleTests
//
//  Unit tests for the v1 analytics layer (issue #2, subagent E):
//  the `AnalyticsTracking` protocol, the `ConsoleAnalyticsTracker`
//  default backend, the `Analytics.shared` global accessor, and the
//  typed `AnalyticsEvent` / `AnalyticsEventProperty` enums.
//
//  The test target does not run on the main actor for this file
//  (the protocol is `nonisolated` so any context can call it), but
//  it does mutate the global `Analytics.shared` accessor. Each
//  test that writes to the global saves the previous value in
//  `setUp` and restores it in `tearDown` so a failing test does
//  not leak state into the next one.
//

import XCTest
@testable import whiteout_Idle

final class ConsoleAnalyticsTrackerTests: XCTestCase {

    // MARK: - Fixtures

    /// Previous value of `Analytics.shared` captured in `setUp` and
    /// restored in `tearDown`. Tests that replace the shared
    /// analytics (e.g. to install a spy) MUST restore the original
    /// in `tearDown` so the next test starts from a clean slate.
    private var previousShared: AnalyticsTracking!

    override func setUp() {
        super.setUp()
        previousShared = Analytics.shared
    }

    override func tearDown() {
        Analytics.shared = previousShared
        previousShared = nil
        super.tearDown()
    }

    // MARK: - Test double

    /// Recording test double that captures every `(event, properties)`
    /// pair handed to it. Used by tests that need to assert on the
    /// events the production code path actually fired.
    final class SpyAnalyticsTracker: AnalyticsTracking {
        struct Event {
            let name: String
            let properties: [String: String]
        }
        /// Events captured in delivery order. Tests read this with
        /// `XCTAssertEqual(spy.events.count, 1, ...)` etc.
        private(set) var events: [Event] = []
        func track(event: String, properties: [String: String]) {
            events.append(Event(name: event, properties: properties))
        }
    }

    // MARK: - Required tests

    /// `test_track_withEventNameAndProperties_succeeds` — basic sanity.
    /// Verifies the protocol's `track(event:properties:)` method
    /// accepts the canonical string-based call shape that the
    /// orchestrator's spec requires.
    func test_track_withEventNameAndProperties_succeeds() {
        let spy = SpyAnalyticsTracker()
        Analytics.shared = spy
        Analytics.shared.track(event: "custom_event", properties: ["k": "v"])
        XCTAssertEqual(spy.events.count, 1)
        XCTAssertEqual(spy.events[0].name, "custom_event")
        XCTAssertEqual(spy.events[0].properties, ["k": "v"])
    }

    /// `test_track_withTypedEventAndProperties_succeeds` — typed API.
    /// Verifies the convenience extension on `AnalyticsTracking` that
    /// takes `AnalyticsEvent` and `[AnalyticsEventProperty: String]`
    /// produces the same wire format as the string-based call.
    func test_track_withTypedEventAndProperties_succeeds() {
        let spy = SpyAnalyticsTracker()
        Analytics.shared = spy
        Analytics.shared.track(
            .bearRushCompleted,
            properties: [
                .chapter: "5",
                .usesThisTrial: "1",
                .rushDurationSeconds: "16.00",
                .wavesSpawned: "3",
                .bearsSpawned: "6"
            ]
        )
        XCTAssertEqual(spy.events.count, 1)
        XCTAssertEqual(
            spy.events[0].name,
            "bear_rush_completed",
            "Typed convenience API must produce the snake_case on-the-wire name"
        )
        XCTAssertEqual(
            spy.events[0].properties,
            [
                "chapter": "5",
                "uses_this_trial": "1",
                "rush_duration_seconds": "16.00",
                "waves_spawned": "3",
                "bears_spawned": "6"
            ]
        )
    }

    /// `test_Analytics_sharedDefaultsToConsoleStub` — at first access,
    /// `Analytics.shared` is non-nil. The default backend is the
    /// fail-closed console logger (per the spec's "no second analytics
    /// SDK" constraint), so the default must always be the
    /// `ConsoleAnalyticsTracker` instance the protocol-level
    /// initializer creates.
    func test_Analytics_sharedDefaultsToConsoleStub() {
        // Sanity: the previousShared saved in setUp is non-nil. The
        // shared accessor is a stored static property with a
        // non-nil default initializer, so it is never nil.
        XCTAssertNotNil(
            Analytics.shared,
            "Analytics.shared must never be nil at first access"
        )
        // The default type is ConsoleAnalyticsTracker. We assert
        // the type rather than the specific instance so the test
        // stays robust against any future "lazy shared singleton
        // pattern" change (the protocol-level default is the
        // contract, not the implementation detail).
        XCTAssertTrue(
            Analytics.shared is ConsoleAnalyticsTracker,
            "Analytics.shared default must be a ConsoleAnalyticsTracker instance"
        )
    }

    /// `test_Analytics_sharedCanBeReplaced` — assign a mock, calls go
    /// to the mock. The setter is `nonisolated(unsafe)` (per the
    /// spec's "safe to call from any actor" constraint), and the
    /// `Analytics.shared` accessor is the documented swap point for
    /// tests and any future product-approved real backend.
    func test_Analytics_sharedCanBeReplaced() {
        let spy = SpyAnalyticsTracker()
        Analytics.shared = spy
        // Track twice via the shared accessor — both should land on
        // the spy. (If the swap didn't take, the first call would
        // land on the previous default and the spy would see zero
        // events.)
        Analytics.shared.track(event: "test_event_a", properties: [:])
        Analytics.shared.track(event: "test_event_b", properties: ["x": "1"])
        XCTAssertEqual(spy.events.count, 2)
        XCTAssertEqual(spy.events[0].name, "test_event_a")
        XCTAssertEqual(spy.events[1].name, "test_event_b")
        XCTAssertEqual(spy.events[1].properties, ["x": "1"])
    }

    /// `test_ConsoleAnalyticsTracker_doesNotCrash` — fire a bunch of
    /// events through the default backend, no crash. Covers the
    /// "never crash on unknown events" contract and the "no
    /// properties" / "with properties" / "with empty properties"
    /// branches of the print formatting. The test only fails if
    /// one of the calls throws or crashes — there is no assertion
    /// on the print output (the `print` side effect is intentionally
    /// captured by the DEBUG guard so this test is meaningful in
    /// both Debug and Release configs).
    func test_ConsoleAnalyticsTracker_doesNotCrash() {
        let tracker = ConsoleAnalyticsTracker()
        // Empty-properties shortcut branch.
        tracker.track(event: "rewarded_horn_tapped", properties: [:])
        // Single-property branch.
        tracker.track(event: "rewarded_ad_completed", properties: ["chapter": "3"])
        // Multi-property branch (the real load on the
        // `bear_rush_completed` event).
        tracker.track(
            event: "bear_rush_completed",
            properties: [
                "chapter": "5",
                "uses_this_trial": "1",
                "rush_duration_seconds": "16.00",
                "waves_spawned": "3",
                "bears_spawned": "6"
            ]
        )
        // Unknown event — the protocol's contract is "never crash
        // on unknown events", so this is a positive test.
        tracker.track(event: "future_event_we_dont_know_about", properties: ["x": "y"])
        // No-properties overload.
        tracker.track(event: "no_properties_event")
        // All five calls should have returned without crashing.
        // We can't observe `print` output from XCTest, but in
        // DEBUG the `trackedEventCount` is observable.
        #if DEBUG
        XCTAssertEqual(tracker.trackedEventCount, 5)
        #endif
    }

    /// `test_allEventNamesAreUniqueAndNonEmpty` — sanity on the
    /// `AnalyticsEvent` enum. Catches typos in rawValues (which
    /// would produce duplicate on-the-wire event names) and
    /// accidentally-empty rawValues (which would produce a blank
    /// event name and break the analytics dashboard's filter UI).
    func test_allEventNamesAreUniqueAndNonEmpty() {
        let allEvents = AnalyticsEvent.allCases
        XCTAssertEqual(
            allEvents.count, 8,
            "Spec requires exactly 8 Hunting Horn analytics events. Adding a new event is a deliberate act — update the test count + spec together."
        )
        // Every rawValue is non-empty.
        for event in allEvents {
            XCTAssertFalse(
                event.rawValue.isEmpty,
                "\(event) has an empty rawValue — the on-the-wire name is blank"
            )
        }
        // Every rawValue is unique (typo guard).
        let unique = Set(allEvents.map(\.rawValue))
        XCTAssertEqual(
            unique.count, allEvents.count,
            "Duplicate rawValue detected — two AnalyticsEvent cases map to the same on-the-wire name"
        )
    }
}
