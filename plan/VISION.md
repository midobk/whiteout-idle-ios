# VISION: whiteout Idle (store name: "Polar Chief: Arctic Idle Camp")

**Pitch.** A one-thumb arctic camp builder. Chop wood, hunt polar bears, cook and serve hungry survivors, and spend the cash on build pads that grow a frozen outpost into a town. Then lead expeditions north to relight the Aurora Beacons and break the storm that never ends.

**Target player.** Casual mobile players aged 18-45 who like "arcade idle" stack-and-deliver games (My Mini Mart, Idle Lumber, the Whiteout-style ads). They play in portrait with one thumb, in 3-10 minute sessions, several times a day. Free to play. Players who spend money buy convenience (no ads, time skips), never power walls.

**Name decision.** The repo, bundle id (`camera.whiteout-Idle`) and code names stay as they are. The store name and `CFBundleDisplayName` become **Polar Chief**. Reason: "Whiteout Idle", combined with art that copies Whiteout Survival's ads, invites rejection under App Review 4.1 (copycats) and trademark complaints. Fallback names: "Aurora Camp: Arctic Idle" and "Frostbound Camp".

## Art direction (one style, made through Blender and rendered to sprites)
- **Style: "chunky low-poly diorama".** Flat-shaded low-poly models with solid palette materials and no painted textures. A warm key light, a cool fill light, and a 1-point dark-navy outline (inverted hull). Proportions are chunky "chibi-lite": heads are about 1/3.5 of body height.
- **Camera.** Orthographic, looking north with no yaw, at 50° elevation (Blender camera rotation X=40°). Scale is 1 m = 64 pt. Characters use 2 rendered facings (front-3/4 and back-3/4), mirrored in code. Full rig details are in ASSET_SPEC.md §3.
- **Palette (core).** Snow `#F4F8FC` and `#C9D9EA`. Ice `#8EC5E8` and `#3E7CB1`. Outline/night `#1E2A3A`. Pine `#2F5D50` and `#1F3F38`. Wood `#C68A4E` and `#7A4A2A`. Roof `#B5483B`. Fire `#FF8A2B` and `#FFC94A`. Bear `#EDE6D6`. Chief `#C8382F`. Cash `#4DBA5C`. Aurora `#5CF2C8` and `#9A7CFF`. The full list is in ASSET_SPEC.md §4.

## Story
Forty winters ago the Whiteout came: a storm that never ends. The Aurora Beacons that once held it back went dark. You are the new Chief of a ragged band of survivors. Relight the furnace, feed your people, drive off storm-maddened bears, and push north one beacon at a time.

Narrators:
- **Maren**: cook and elder, the tutorial voice.
- **Tuk**: hunter, covers combat.
- **Sela**: cartographer, covers beacons and regions.

The arc maps 1:1 onto the existing `FrontierRegion` rotation. Chapter n uses region `(n-1)%6`. Do not reorder it, because saves depend on it.

| Ch | Region | Beat |
|---|---|---|
| 1 | **Frostwood** | Relight the furnace, hire the first lumberjacks, fight the first bears. Sela arrives with a map of the beacon chain. |
| 2 | **Icefall Pass** | Frozen-waterfall gorge. Weapon forge, hunter patrols, bolder bears. The falls part. |
| 3 | **Aurora Basin** | Beacon ruins and a growing crowd (service annex, servers, ice fishery). Relighting the **Aurora Beacon** unlocks expeditions. |
| 4 | **Whiteout Ridge** | The storm wall. Frost "storm bears" guard caches, and Tuk is wounded, so automation takes over. |
| 5 | **Glacial Crown** | The master beacon. Relighting it breaks the storm for the first time in 40 years (story climax). |
| 6+ | **Polar Night** | Endgame. The long night falls, the storm returns stronger, and chapters continue endlessly. Prestige hooks in here in v1.1. |

## Core loop
1. Chop, carry planks, and sell.
2. Pour cash into the next build pad to unlock stations and helpers (automation).
3. Hunt bears for meat, cook it, and serve villagers for bigger cash.
4. Build Frontier projects.
5. Complete the Regional Trial (bear, meal and lumber targets), then the paid OPEN FRONTIER pad.
6. Run the expedition map: 2 guard bears, 3 caches, and a return-gate reward.
7. Move to the next region with a stronger camp.

## Monetization
**Rewarded ads.** Opt-in, each with its own cooldown:
1. Hunting Horn bear rush (exists; 2 per trial, 90 s cooldown).
2. 2x offline earnings on the welcome-back popup.
3. "Aurora Blessing": 2x all income for 5 min, stackable to 30 min.
4. Cash Bundle: 3 min of current income, offered when short of the pad price (4 min cooldown).
5. 2x expedition reward at the return gate.
6. 2x daily reward.

**Interstitials** (to give No Ads something to remove):
- Only at natural breaks: after an expedition return or a chapter-complete banner.
- Never before the 3rd session or 15 minutes of total play.
- At least 4 min after any other ad, and at most 6 per day.
- Never shown to No Ads or VIP owners.

**IAP (StoreKit 2):**

| Product id | Type | Price | Content |
|---|---|---|---|
| `camera.whiteoutidle.noads` | non-consumable | $3.99 | Removes interstitials. Rewarded ads stay optional. |
| `camera.whiteoutidle.starterkit` | non-consumable | $1.99 | Permanent +25% income on all sales, plus instant cash worth 30 min of income. Offered after Grand Cabin. |
| `camera.whiteoutidle.vippass` | non-consumable | $9.99 | No Ads, every rewarded bonus granted without watching, offline 2x automatic, offline cap 8h→16h. |
| `camera.whiteoutidle.timewarp4h` | consumable | $1.99 | Instantly earn 4h of offline income at the 100% rate. |
| `camera.whiteoutidle.timewarp24h` | consumable | $4.99 | 24h of offline income at the 100% rate. |

## Retention
- **Offline earnings.** Automated income (lumber, hunter patrol, servers) at 40%, capped at 8h, with 2x by ad.
- **Daily rewards.** 7-day streak calendar with rewards scaled to income per minute. Day 7 gives a Time Warp 1h ticket.
- **Pacing.** A new pad is always 2-5 minutes away, region intros arrive every chapter, and chapters are endless.
- **Prestige "Rekindle"** (v1.1). From chapter 6, reset the camp for Aurora Shards (+10% income per shard).

## Done means
**v1.0** (first App Store release):
- M3 expeditions verified on device.
- Story chapters 1-5 plus Polar Night endless.
- New art: all P0 and P1 in ASSET_SPEC.
- Tutorial, story beats, settings, shop with 5 IAPs, 6 rewarded placements, capped interstitial.
- UMP consent and ATT, privacy manifest and policy.
- Offline earnings and daily rewards.
- Analytics and crash reporting, save backups.
- iPhone-only, portrait, English.
- 60 fps on iPhone 14.
- App Store listing, 5 screenshots, and a TestFlight build that passes internal testing.

**v1.1+:**
- Prestige and iCloud save.
- Localization (FR/ES/DE/PT-BR/JA).
- Weekly Aurora Festival event.
- Cosmetics (outfits, sled), region replay.
- iPad layout, Game Center, app preview video, remote config and A/B tests.

**Success targets:** D1 ≥ 35%, D7 ≥ 10%, ≥ 3 rewarded views per DAU, ARPDAU ≥ $0.05.
