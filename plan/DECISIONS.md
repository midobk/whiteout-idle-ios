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

### D-003 (2026-12-10, A) Debug harness never rewrites the owner's device save
Why: `-startChapter` replays real purchases and would overwrite the owner's save on the iPhone, so like `-resetSave` it is simulator-only (refused on device with a `WI_HARNESS ... REFUSED` line). On device `-autoplay` also never pours money into pads, so a VC-4 run cannot spend the owner's progress. It still chops, sells and hunts, which is ordinary play.
Alternatives: a separate UserDefaults suite for DEBUG device runs (revisit after A3's `Economy(defaults:)` refactor).
Revisit if: the owner wants full autoplay progression on device. A3's injectable defaults make an isolated device save possible.

### D-004 (2026-12-10, A) Harness design choices
Why: `-timeScale N` runs N simulation substeps per frame (dt stays capped at 1/20 s, so collisions stay stable) and sets `scene.speed = N` so SKAction-timed impacts keep pace. Income attribution: `ipm_chief` = plank sales + bear bounties + meals; `ipm_auto` = lumber crew + hunter patrol; expedition rewards are excluded from both. The 60 s window is in game time. The telemetry line appends `fstep gt ts mode` after the required fields. `-startChapter N` advances until `frontierChapter == N` by replaying real pad, trial and expedition APIs. `-expedition 1` needs an unlocked, unrewarded run: the first one exists from `-startChapter 4`, since Ch3's OPEN FRONTIER unlocks it.
Alternatives: scaling dt directly (unstable collisions at 8x).
Revisit if: A4 calibration needs a different income split.

