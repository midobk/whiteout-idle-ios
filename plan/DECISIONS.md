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

### D-005 (2026-12-10, A) `nonisolated deinit {}` on SpriteAnimator (XCTest host crash)
Why: with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` and an iOS 18 target, every main-actor class deinit goes through `swift_task_deinitOnExecutorMainActorBackDeploy`. Freeing such an object inside an XCTest method crashed the host (`malloc: pointer being freed was not allocated`; crash report frame `SpriteAnimator.__deallocating_deinit`). In-game deallocations (villagers, carry items) do not crash: long autoplay runs with heavy node churn were clean. SpriteAnimator has no teardown work, so its deinit opts out of the hop. This is the same root cause as D-001.
Alternatives: keep test objects alive forever (hides leaks); raise the deployment target to iOS 26 (product change).
Revisit if: a later Xcode fixes the back-deploy shim, or a class that needs isolated teardown has to be unit tested.

### D-006 (2026-12-10, A) A2 art-id mapping defaults
Why: these are the simplest ids from ASSET_SPEC §8 for each call site. Buildings use `bld_<role>_t<tier>` (the ice fishery shares the `supplies` role, so it maps to `bld_supplydepot_*` until A15 gives it `bld_icefishery_*`). Camp rocks use `prp_rock_s_a`, expedition rocks `prp_rock_l_a`. Still sprites use `<asset>_idle_fr_00`. HUD pills use `ico_*`. Carried and stacked items use `res_*`. SpriteAnimator is built and tested but only attached to actors in A15, per drop, when real frames can be checked on screen.
Alternatives: wiring animators into all actors now (untestable without art).
Revisit if: B's manifest uses different ids (A15 updates ArtSpec).

