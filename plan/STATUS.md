# STATUS (Agent A)

## Current
- Branch: `feature/systems` (cut from `main` @ 2c30a07 after A0)
- Current task: A2 ArtCatalog + SpriteAnimator (must land before B's pilot drop `art-drop-00`)
- Next: A3 Finish and verify M3 expeditions
- Blockers: iPhone 14 unavailable since about 20:01 (OWNER_REQUESTS). VC-4 waits; independent work continues.

## Last green verification (A1, 2026-12-10)
- VC-1: BUILD SUCCEEDED, 0 compiler warnings (app target)
- VC-2: TEST SUCCEEDED, **57 tests** (41 + 16 DebugHarnessTests), 0 failures. Test target has 3 pre-existing warnings in BearRushLifecycleTests.swift (main-actor calls), unchanged.
- VC-3 `-resetSave 1 -autoplay 1 -timeScale 4 -showFPS 1`: 23 telemetry lines in 120 s, 0 crash markers, fps 59.4-60.0. **step=4 at t=55 s real** (step 1→2 at 15 s, →3 at 30 s, →4 at 55 s, →6 at 115 s). `WI_LAUNCH first_frame_ms=1848` (simulator).
- VC-3 `-resetSave 1 -startChapter 4 -expedition 1 -autoplay 1 -timeScale 2`: `startChapter=4 pads_completed=41 chapter=4 step=10 frontierStep=31`, expedition entered, region secured, returned to camp at t≈20 s (money 0 → 860), camp loop resumed.
- Release build (simulator): 0 matches for harness strings/symbols (`strings`/`nm`).
- VC-4: not re-run for A1 (device unavailable; not required for A1).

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
