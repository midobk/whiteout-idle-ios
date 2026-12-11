# STATUS (Agent A)

## Current
- Branch: `feature/systems` (cut from `main` @ 2c30a07 after A0)
- Current task: A4 Economy simulator and balance pass. Part 1 committed: model, tests, tuning, BALANCE.md. Open: the `-timeScale 1` core-camp check.
- A3: **open**. Done: Economy(defaults:) and 24 persistence tests. M3 §11 is 10 PASS, 3 CODE, 14 OPEN; see `plan/M3_STATUS.md`. The device force-quit step is blocked. A will come back to the OPEN visual items.
- Next: A5 Save-data safety (includes the open money-across-kill question from M3_STATUS)
- Blockers: none. iPhone 14 reconnected (CoreDevice: available (paired)); A3 device check queued after the simulator run.
- B pilot (`art-drop-00` @ aef4c1a): tagged; merge and check in progress. Verdict pending device evidence.

## Last green verification (A4 part 1, 2026-12-10)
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

## Known issues found during A0
- Device log repeats `SKAction: Error loading sound resource: "delivery.wav"` / `"crackle.wav"` although the WAVs are in the built .app. Not seen in the simulator. Owner for fix: A7 (AudioDirector via AVAudioPlayer).
- Unit test `test_ConsoleAnalyticsTracker_doesNotCrash` crashed the test host (`malloc: pointer being freed was not allocated`) because `ConsoleAnalyticsTracker` was implicitly `@MainActor` (target default isolation) while its doc says `nonisolated`. Fixed in A0 (D-001).

## Local-only notes (not committed)
- Device UDID and hostnames are resolved locally via `xcrun xctrace list devices`; never written to the repo.
