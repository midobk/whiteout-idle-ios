# DECISIONS (append-only, newest last; union-merged)

Choices made on the owner's behalf. B's suggestions appear as `PROPOSAL:` entries; A answers ACCEPTED or REJECTED with a reason.

Format:
### D-NNN (YYYY-MM-DD, A|B) Title
Why: 1-3 lines
Alternatives:
Revisit if:

### D-001 (2026-12-10, A) `ConsoleAnalyticsTracker` marked `nonisolated`
Why: under `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` the class was implicitly MainActor; deallocating it from the nonisolated test target crashed the test host deterministically (`pointer being freed was not allocated`), so VC-2 could not pass on the untouched game. The file's own doc comment already specified `nonisolated`; it has no shared mutable state except a DEBUG-only counter.
Alternatives: mark the test class `@MainActor` (hides the mismatch); skip the test (loses coverage).
Revisit if: the tracker gains shared mutable state (then make it an actor or lock it).

### D-002 (2026-12-10, A) Shared simulator is `WI-iPhone` = iPhone 17 Pro Max, iOS 26.3
Why: the device type requested in A0 exists; no substitution needed.
Alternatives: none.
Revisit if: the runtime is removed.

