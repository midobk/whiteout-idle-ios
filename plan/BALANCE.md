# Economy balance (A4)

Owner summary: prices now follow measured income. A new player reaches the end of the core camp in about 15 min, Ch5 in about 5.7 h, and every chapter after that takes about 1.5 h. The changes are listed under "Tuning changes". Every number in the "Model result" table is checked by `EconomyBalanceTests`.

## Method
1. **Prices** come from the live game. `EconomyModel.liveSchedule` walks a fresh `Economy` through every pad (Trial filled, region secured and claimed) and reads `currentStep.price`. Any future price change is picked up automatically.
2. **Income** is measured, not guessed. For each chapter n there is a simulator run with `-resetSave 1 -startChapter n -autoplay 1 -timeScale 4`: 80 s, about 5.3 game-minutes. The value used is the mean of the last 8 `WI_TELEMETRY` lines. The core camp uses the mean of the whole run from a fresh save.
   - **Active** = `ipm_chief`: planks, bounties, and all meals, including meals a hired server sells (the chief still hunts the meat; D-007).
   - **Automated** = `ipm_auto`: lumber crew plus hunter patrol.
3. **Pacing.** Inside a chapter, income is interpolated linearly by the share of that chapter's prices already paid, from the chapter-start value to the next chapter's start value. A pad takes price ÷ (income × 4/3) minutes. The 4/3 is the A4 assumption of 4 Aurora Blessings per hour (20 min of 2x per hour). Each OPEN FRONTIER from Ch3 on adds 1 min of expedition walking.
4. Autoplay stands in for optimal play. Measurement noise is real: Ch1-start automated income read 69 and then 45 in two runs with identical code. Targets were therefore tuned toward the middle of each band.

## Calibration (post-tune, simulator, 2026-12-10)
Mean income per minute at each segment's start (`ipm_chief` / `ipm_auto`), as used in `EconomyBalanceTests.calibration`:

| Start of | Active | Automated | Automated share |
|---|---|---|---|
| Core camp (whole fresh run) | 96 | 6 | 6% |
| Ch1 | 261 | 80 | 23% |
| Ch2 | 470 | 280 | 37% |
| Ch3 | 644 | 782 | 55% |
| Ch4 | 1,269 | 2,215 | 64% |
| Ch5 | 1,986 | 5,115 | 72% |
| Ch6 | 2,869 | 11,365 | 80% |
| Ch7 | 4,924 | 22,462 | 82% |
| Ch8 | 7,041 | 46,949 | 87% |
| Ch9 | 9,165 | 97,249 | 91% |
| Ch12 (tail fit only) | 19,631 | 473,941 | 96% |
| Ch13 (tail fit only) | 19,353 | 683,413 | 97% |

Before the tuning, the same runs measured Ch3 at 45% and Ch5 at 57% automated (with the 1.19x worker growth).

## Model result (`EconomyBalanceTests.test_printBalanceTable`)
Minutes are active minutes under the play assumption (x4/3). "Worst pad" = the largest single pad in minutes of the income at that moment.

| Segment | Pads | Minutes | Cumulative | Target (±15%) | Worst pad | Worst finale | Automated at end |
|---|---|---|---|---|---|---|---|
| Core camp | 10 | 15.1 | 15.1 | 15 | 2.7 | — | 23% |
| Ch1 Frostwood | 6 | 30.0 | 45.1 | 45 | 4.7 | 7.9 | 37% |
| Ch2 Icefall | 9 | 47.0 | 92.1 | 90 | 5.3 | 8.0 | 55% |
| Ch3 Aurora Basin | 16 | 78.0 | 170.1 | 165 | 4.9 | 6.3 | 64% |
| Ch4 Whiteout Ridge | 16 | 82.0 | 252.1 | 250 | 5.1 | 7.1 | 72% |
| Ch5 Glacial Crown | 16 | 88.0 | 340.1 | 345 | 5.5 | 7.7 | 80% |
| Ch6 | 16 | 91.0 | 431.1 | +105 (89-121) | 5.7 | 8.1 | 82% |
| Ch7 | 16 | 92.0 | 523.1 | +105 | 5.7 | 8.1 | 87% |
| Ch8 | 16 | 92.0 | 615.1 | +105 | 5.7 | 8.1 | 91% |

Chapter growth Ch5 → Ch8: +3.4%, +1.1%, 0% (limit 8%). Ch9-12 (solver only, Ch10-11 interpolated): 92 min each. The worst pad there is 6.0-6.3 min (see limits).

## Rules checked
| Rule | Result | Test |
|---|---|---|
| Cumulative minutes within ±15% (core camp to Ch5) | max deviation +3.1% (Ch3) | `test_cumulativeMinutesWithin15Percent` |
| Ch6+ adds 100-110 min (±15%), growth ≤ 8% | 91-92 min, growth ≤ 3.4% | `test_chapter6PlusAdds100to110MinutesWithBoundedGrowth` |
| First pad within 40 s | PASS (model, unboosted) | `test_firstPadWithin40Seconds` |
| HIRE LUMBERJACK by minute 4 | PASS (model, unboosted) | `test_hireLumberjackByMinute4` |
| No pad over 6 min; finale (OPEN FRONTIER) ≤ 10 min | 5.7 max; finale 8.1 max | `test_noPadCostsMoreThan6MinutesOfIncome` |
| Automated share 25% (±8) / ≥ 50% / ≥ 65% | 23% / 64% / 80% | `test_automatedShareTargets` |
| 4 boosts per hour shorten a chapter by ≤ 25% | 24.8-25.0% | `test_rewardedBoostsShortenAChapterByAtMost25Percent` |
| Pad counts 10/6/9/16/16/16/16 | match | `test_padCountsMatchSchedule` |
| Core camp in 15 ± 3 min at `-timeScale 1` (real autoplay) | **17.7 min** (step 10 at gt 1059 s; 0 crashes, 60 fps throughout) after the A4 part 3 autoplay fix | simulator VC-3 run, 1200 s |

## Tuning changes (ArcadeState.swift)
| What | Before | After | Why |
|---|---|---|---|
| `FrontierProject.basePrice` | 900-4,800, uneven (Aurora Beacon 4,800 in mid-chapter) | Rising gently in cycle order, 1,500 → 3,000. OPEN FRONTIER 4,500 | Income grows inside a chapter, so rising prices keep every pad at about the same number of minutes. That made "no pad over 6 min" reachable |
| Chapter price multiplier | `1.24^p` (then `1.08^p` after Ch11) | Solved table for Ch1-12, then `m12 · 1.065^(n−12) · (n/12)^3.85` (×1.45 at Ch13, fading to ×1.14 at Ch57; fitted to the measured Ch12→13 growth and the owner's Ch57 device telemetry, D-008) | Measured income grows 1.6-2.2x per chapter (one more lumberjack, depot bonus, server/runner). The old 1.24x curve made late chapters shrink to minutes |
| Worker income multiplier | `1.19^p` | `1.6 × 1.33^p` (late `1.065^p` unchanged) | Automated share hits about 25% / ≥ 50% / ≥ 65% (end of core / Ch3 / Ch5). Offline earnings scale with it |
| Core camp pads | unchanged | unchanged | The core camp already lands at about 15 min |

Never changed: cycle order, step keys, the region rotation, saves. Saves store only indices and paid amounts, so an old save simply sees new prices on its next pad.

## Not verified / limits
- Ch10-11 incomes are interpolated between the measured Ch9 and Ch12. Past Ch12 the tail is fitted to two measurements: Ch12→13 (simulator) and Ch57 (owner iPhone: about 4.1×10⁹/min automated → about 5.6 min per average pad). Chapters in between are not measured. Re-check with telemetry once A8 analytics exist.
- Late chapters: income grows only about 1.4-1.6x inside a chapter, while base prices span 2x, so the first pads of Ch12+ cost about 6.3 min (rule: 6). A late-game price-spread compression is a candidate follow-up once real telemetry exists.
- A human is slower than autoplay early on (walking, learning). The `-timeScale 1` core run below is the real-time check.
- Rewarded "Aurora Blessing" (A12) does not exist yet. The 4/3 factor is the assumption the plan asked for.
