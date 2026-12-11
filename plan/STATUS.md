# STATUS (Agent A)

## Current
- Branch: `feature/systems` (cut from `main` @ 2c30a07 after A0)
- Current task (2026-12-11): A5 code **done** (0d97c80). The device step is still owed: on the iPhone, background, terminate and relaunch must keep the money exactly. A15 art drops 01-04 are in progress.
- A5: SaveVault, restore on launch, and the clock-rollback guard are in. 130 tests pass, and the simulator `-corruptSave` fixture restores correctly. Device step pending (iPhone unavailable at 00:55).
- A15 `art-drop-01` (1d271d8): merged, validator passes, wired (a0a7812): bear, lumberjack, villager A, chief swing. Spec-scale lineup and 50% silhouettes are in `plan/evidence/`. Verdict pending the VC-2/VC-3 rerun and device acceptance.
- A15 `art-drop-02` (0952fc9): merged, validator passes, partly wired: pines a/b/c, rocks, carry items, fire pit cold/lit, smoke, buy pad, sell table, counters t1/t2. Not wired yet: `prp_cookstation`, `fx_shadow_blob`, `res_cash_bill`, `prp_buypad_locked`. Verdict pending.
- A15 `art-drop-03` (7438766) and `art-drop-04` (da6d2f4): not merged yet.
- A3: device force-quit check **PASS**. A4 **done**. `art-drop-00b` **PASS**.
- **Blockers (2026-12-11 ~01:50):**
  1. **The disk is full**: 163 MB free of 460 GB. Runs and builds now fail with ENOSPC. A's own scratch is about 3 GB (private simulator set 1.8 GB in the job tmp folder; `build-sim` 653 MB, `build-mac` 336 MB, `build-device` 227 MB in the worktree, all git-ignored). Deleting needs owner approval (OWNER_REQUESTS).
  2. **Shared simulator conflict**: another tool (a MiniMax Code session in `whiteout Idle/.worktrees/reimagine`) terminates and reinstalls `camera.whiteout-Idle` on the booted `WI-iPhone` in a loop. That killed A's runs and replaced A's build. A left it alone, and created a private simulator in a separate device set (job tmp), so the other tool's `booted` commands never see A's device. A's 01:05 reboot of `WI-iPhone` happened before A knew the other tool was there.
  3. **iPhone 14 unavailable** since about 00:55. This blocks A5's device step and device acceptance of drops 01-04.
- Owner save note: between two of A's device runs on 2026-12-10, the OPEN FRONTIER pad on the owner's Ch57 save went from 0 to fully paid (57,268,471,850 moved from cash into the pad), and the chief stood on the pad. A's launches had no autoplay or input, so this came from someone playing on the phone. The frontier itself unlocks after the Aurora Basin trial (caches 0/3, guards 0/2). Nothing was lost: fstep stays 639.

## Last green verification (A4 part 2 + A15 pilot, 2026-12-10)
- VC-1: BUILD SUCCEEDED (simulator + generic iOS device), 0 compiler warnings. VC-2: see commit body.
- VC-4 (iPhone 14, owner save Ch57, no reset/autoplay): install in place OK, 0 crash markers, about 60 fps, `WI_ART` shows all pilot frames loading.

## A4 part 1 verification (2026-12-10)
- VC-1: BUILD SUCCEEDED, 0 compiler warnings. VC-2: TEST SUCCEEDED, **113 tests**, 0 failures (9 EconomyBalanceTests).

## A3 part 2 verification (2026-12-10)
- VC-1: BUILD SUCCEEDED, 0 compiler warnings. VC-2: TEST SUCCEEDED, **102 tests**, 0 failures.
- VC-3: autoplay and relaunch runs in M3_STATUS (#8, #9), 0 crash markers.

## A2 verification (2026-12-10)
- VC-1: BUILD SUCCEEDED, 0 compiler warnings (app target)
- VC-2: TEST SUCCEEDED, **78 tests** (57 + 21 ArtCatalogTests), 0 failures
- VC-3: `-resetSave 1` screenshot `plan/evidence/A2_artcatalog_sim.png` vs `A0_baseline_sim.png`: 0.90% of pixels differ by more than 24/255 (snowfall particles and pad pulse); the scene is otherwise identical.
- `grep -rn 'imageNamed: "' "whiteout Idle"`: 0 hits. The only `imageNamed` calls left are inside `Systems/ArtCatalog.swift`.

## A1 evidence (2026-12-10)
- VC-3 `-resetSave 1 -autoplay 1 -timeScale 4 -showFPS 1`: 23 telemetry lines in 120 s, 0 crash markers, fps 59.4-60.0. **step=4 at t=55 s real**. `WI_LAUNCH first_frame_ms=1848` (simulator).
- VC-3 `-startChapter 4 -expedition 1`: 41 pads replayed; entered, secured and returned (+$860).
- Release build: 0 harness strings/symbols.

## Baseline (A0, 2026-12-10, untouched game + D-001 test-crash fix)
| Check | Result |
|---|---|
| VC-1 sim build (WI-iPhone, iPhone 17 Pro Max, iOS 26.3) | BUILD SUCCEEDED, **0 compiler warnings** (1 tool notice: `appintentsmetadataprocessor` "Metadata extraction skipped" — not counted) |
| VC-2 unit tests | TEST SUCCEEDED, **41 tests**, 0 failures |
| VC-3 sim launch 45 s | no crash markers; 0 `WI_TELEMETRY` lines (telemetry does not exist until A1); screenshot `plan/evidence/A0_baseline_sim.png` |
| VC-4 iPhone 14 (iOS 26.6) | build SUCCEEDED, install OK (no uninstall; owner save kept), launch ran 60 s with no `fatal`/`EXC_`; ended by the 60 s timeout (signal 14 = SIGALRM from `to 60`). 0 telemetry lines (pre-A1). |
| Launch time | not instrumented yet; A1 adds a `WI_LAUNCH first_frame_ms=` line |
| Packages | GoogleMobileAds 12.14.0, GoogleUserMessagingPlatform 3.1.0 |

## Known issues
- Autoplay (DEBUG harness only): when a bear waits in the camp gate, the chief can stall against the gate post (the bear tracks the chief's x along the fence line). Blocks the `-timeScale 1` core-camp run for A4. The tend-counter and counter-route stalls are fixed and covered by tests.
- Device: 2 of 4 `-expedition 1` entries on the owner's save went back to camp within about 5-15 s with no reward (M3_STATUS, Device). found during A0
- Device log repeats `SKAction: Error loading sound resource: "delivery.wav"` / `"crackle.wav"` although the WAVs are in the built .app. Not seen in the simulator. Owner for fix: A7 (AudioDirector via AVAudioPlayer).
- Unit test `test_ConsoleAnalyticsTracker_doesNotCrash` crashed the test host (`malloc: pointer being freed was not allocated`) because `ConsoleAnalyticsTracker` was implicitly `@MainActor` (target default isolation) while its doc says `nonisolated`. Fixed in A0 (D-001).

## Local-only notes (not committed)
- Device UDID and hostnames are resolved locally via `xcrun xctrace list devices`; never written to the repo.
