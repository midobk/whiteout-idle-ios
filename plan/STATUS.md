# STATUS (Agent A)

## Current
- Branch: `feature/systems` (cut from `main` @ 2c30a07 after A0)
- Current task (2026-12-11 ~11:30): A15 drops 01-04 are all merged and wired, and pass on the simulator (ART_FEEDBACK). The A7 core (AudioDirector) shipped with drop 04. A5 code is done; its device step is still owed.
- A5: SaveVault, restore on launch, and the clock-rollback guard are in (0d97c80). The simulator `-corruptSave` fixture restores correctly (`save_restored sequence=5 keys=14`). **Device step pending**: on the iPhone, background, terminate and relaunch must keep the money exactly.
- A15: drop 01 wired in a0a7812; drop 02 in b045f91 and 2fc61f1; drop 03 in cd92157; drop 04 in 52a7d62. The latest VC-2 is **137 tests, 0 failures**. The latest VC-3 is 0 crashes, 60 fps, 171 MB, 0 missing-audio lines. **Device VC-4 is pending for all four drops.**
- 2026-12-12 checkpoint:
  - Drop 05 is wired (merge 7e9207d, wiring ef88ee2).
  - Drop 06 is merged (c82e97f). Tier art resolves automatically; the beacon, the ice fishery and the new footprints are still to wire.
  - Drop 07 is wired (merge d2e365f, wiring f3a8902). VC-2: 147 tests, 0 failures. VC-3 Ch5 expedition: 0 crashes, 290 MB.
  - B13 shot 05 is committed, so all five raw shots are ready.
  - Device VC-4 is still pending; no phone installs are allowed.
- A17 (part): B13 raw shots 01-04 are committed (bb0177c), and ART_FEEDBACK says "screenshots ready". Shot 05 (expedition) is held until the P1 `exp_*` art ships. Free disk was 7.7 GiB at ~11:50, down from 9.4 GiB; A stops heavy work if it gets tight.
- A3: device force-quit check **PASS**. A4 **done**. `art-drop-00b` **PASS**.
- **How A tests now.** A uses a private simulator (`WI-A-iPhone`, iPhone 17 Pro Max, iOS 26.3) in a separate device set under the job tmp folder, which `booted` lookups never see.
  - VC-2: `xcodebuild test` cannot target a custom set, so the app is built with `build-for-testing` and the hosted XCTest bundle is launched by injection (`libXCTestBundleInject`, `XCTestBundlePath`).
  - VC-3: launches use `--stdout`/`--stderr` log files.
- **Blockers (updated 2026-12-11 ~11:30):**
  1. ~~Disk full~~: **resolved**. The owner freed space; 9.4 GiB was free at the last check. A deleted nothing.
  2. **Shared simulator conflict** (unchanged): a MiniMax Code session in `whiteout Idle/.worktrees/reimagine` keeps terminating and reinstalling `camera.whiteout-Idle` on `WI-iPhone`. A does not touch that simulator or that worktree; A's 01:05 reboot of `WI-iPhone` happened before A knew it was there. All of A's runs use the private simulator.
  3. **iPhone installs are not allowed** (owner, 2026-12-11): the phone runs the owner's demo, and every build of this app shares the bundle id `camera.whiteout-Idle`, so any install would replace the demo. No isolated phone test build exists. This blocks A5's device step and device VC-4 for drops 01-04, until the owner approves an install or provides an isolated build.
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
