# M3 §11 acceptance status (A3)

Legend:
- **PASS**: shown by a named unit test, a screenshot in `plan/evidence/`, or a simulator telemetry run.
- **CODE**: confirmed by reading the code but not exercised on screen.
- **OPEN**: not yet verified. Needs a manual or visual pass in the simulator, or on the device.

Simulator: WI-iPhone (iPhone 17 Pro Max, iOS 26.3). Unit tests live in `whiteout IdleTests/ExpeditionPersistenceTests.swift` unless noted. Last updated 2026-12-10 (A3 part 2).

## Camp and gating
| # | Item | Status | Evidence |
|---|---|---|---|
| 1 | Early save: chief chops and hunts through the Camp Gate, helpers route through it | PASS | A1 VC-3 `-resetSave 1 -autoplay 1 -timeScale 4`: step 1→6 in 115 s. Trees are only outside the fence, so the chief crossed the gate. `ipm_auto` 20-28 = helpers delivering (STATUS.md A1 evidence) |
| 2 | No Aurora Beacon → no Trailhead | PASS | `test_freshSave_isCampOnly`, `test_noBeacon_noRunBeforeChapter3Finale`. `GameScene.rebuildExpeditionTrailhead` builds the arch only when `canEnterUnlockedExpedition` |
| 3 | Beacon but no qualifying OPEN FRONTIER: no fake teleport, copy names the missing requirement | OPEN (teleport part PASS, same evidence as #2) | The HUD copy has not been checked on screen |
| 4 | Trailhead placed beyond the hunting clearing, not on a tree, fishery, bear spawn, building, pad or queue | OPEN | Needs a screenshot with the camera at (0, -860) |
| 5 | Non-empty pack blocks entry with the exact toast and deletes nothing | CODE | `checkTrailheadEntry`: `carriedCount > 0` → "SELL OR STORE YOUR PACK BEFORE EXPEDITION." and return |
| 6 | Helpers, hunters, villagers, runner and customers cannot trigger travel | CODE | The entry check is called only from `updateChief` (§4.3 comment). Other actors never call it |

## Persistence and identity
| # | Item | Status | Evidence |
|---|---|---|---|
| 7 | Two consecutive region opens: title, saved regionID and biome match the new chapter | PASS | `test_firstOpenFrontier_createsRunForPostAdvanceChapter`, `test_twoConsecutiveRegionOpens_trackNewChapter`. Screenshots `M3_region_ch4.png` … `ch9.png` show each chapter's own region title and tint (ch4 WHITEOUT RIDGE, ch6 POLAR NIGHT, …) |
| 8 | Force-quit right after entry, relaunch: same zone and cache/guard state | PASS | `test_enterAndReturn_persistAcrossRelaunch`. Simulator: `-startChapter 4 -expedition 1`, `simctl terminate`, relaunch with no args → `WI_TELEMETRY … chapter=4 … mode=expedition` |
| 9 | Force-quit after return, relaunch: camp starts, no duplicate scene | PASS (camp start) / OPEN (duplicate-scene visual) | `test_enterAndReturn_persistAcrossRelaunch`. Simulator: autoplay return, terminate, relaunch → `mode=camp` |
| 10 | Claim one cache and defeat one guard, relaunch: exactly those stay gone | PASS (state) / OPEN (on-map visual) | `test_partialProgress_survivesRelaunchExactly`, `test_duplicateCacheAndGuardCalls_areNoOps` |
| 11 | Invalid expedition JSON falls back without losing money, paid pad, frontierStep, schedule bounds or Trial counts | PASS | `test_corruptBlob_fallsBackWithoutLosingEconomy`, `test_reject_*` (5 tests), `test_sanitize_canonicalizesIDsAndPhase` |
| 12 | Over 90 s in the zone, then return: travel causes no offline lumber payout | OPEN | Needs a timed run |

## Combat and maps
| # | Item | Status | Evidence |
|---|---|---|---|
| 13 | Expedition bears: four-paw gait, no hop/teleport/slide, never enter camp or cross solid obstacles | OPEN | visual |
| 14 | Guards wind up, attack once per cooldown, apply damage; safe respawn works | OPEN | visual |
| 15 | Guards never respawn and grant no meat, fish, planks or automatic cash | OPEN | |
| 16 | Cache objective is never blocked by pack capacity | OPEN | |
| 17 | Chief gets close to props but cannot cross their bases | OPEN | visual |
| 18 | All six descriptors distinct, with different routes | PASS | `test_sixRegionLayouts_haveDistinctRoutes`, plus the six region screenshots |

## Progression and UI
| # | Item | Status | Evidence |
|---|---|---|---|
| 19 | Trial UI spells out Bears/Meals/Lumber | CODE | `GameScene` trial status string: "Bears defeated x/y • Meals served x/y • Lumber deliveries x/y" (no B/M/W abbreviations) |
| 20 | Manual guard kill counts toward Trial bears only while the Trial is active, never twice | OPEN | |
| 21 | Ready-to-claim region pays once on return; recrossing or relaunch cannot pay again | PASS | `test_claim_paysExactlyOnce_evenAfterRelaunch`. Simulator A1 run: secured → return → money 0 → 860, paid once |
| 22 | frontierTrialReward pays once at OPEN FRONTIER with the "FRONTIER OPENED" message | OPEN | |
| 23 | A later OPEN FRONTIER needs both the Trial and the current region secured | PASS | `test_laterOpenFrontier_blockedUntilRegionClaimed` |
| 24 | After return, camp HUD and arrow restore the current upgrade/trial state | OPEN | |

## Regression
| # | Item | Status | Evidence |
|---|---|---|---|
| 25 | Smokehouse and Field Kitchen stay separate; fish customers still served | OPEN | |
| 26 | Counters, workers, queues, plaques and visuals unchanged | OPEN | A2 screenshot diff covers the opening camp only |
| 27 | Repeated enter/return creates no duplicate camera, chief, trees, helpers, … | OPEN | Needs node-count telemetry across several round trips |

## Device (A3 step 4)
- Force-quit mid-expedition on the iPhone 14 (owner save, Ch57, no reset or autoplay): **PASS**. `-expedition 1` → `mode=expedition` → force-quit relaunch with no args → `mode=expedition` for 30 s, money unchanged (99,093,214,508). Then `-returnToCamp 1` (phase `active`, no claim) → relaunch → `mode=camp`, Ch57, fstep 639. 0 crash markers in all runs.
- Not covered on device: caches, guards and the return reward. They would spend the owner's run, so they stay on the simulator evidence (#10, #21).
- Open device observation: 2 of 4 device entries went back to camp within about 5-15 s with no input from the harness and no reward. Not reproduced on the simulator (Ch4 and Ch57, 35 s idle each) or in the later device runs. Cause unknown (possibly a touch on the phone). The `WI_MODE return` log now records each return for the next occurrence.

## Found while walking the checklist
- Autoplay could not leave a restored, secured expedition: it stalled beside the arch's post. Fixed in the harness (approach: up, then across, then down). Gameplay itself was fine.
- Open for A5: after a `simctl terminate` during autoplay spending, the relaunch telemetry showed `money=0 fstep=32` where the last line before the kill was `money=1682 fstep=32`. The on-disk plist then read `frontierStep=33 padPaid=126 money=0`. The money was most likely poured into pads, but the order of events across the kill is unclear. A5's terminate/relaunch money test must settle this.
