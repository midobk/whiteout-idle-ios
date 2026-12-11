# TASKS: Agent A (Claude, Mac + Xcode, branch `feature/systems`)

Read `AUTOPILOT_RULES.md` first. Work tasks in order, unless one is blocked on the owner: then log it in `plan/OWNER_REQUESTS.md` and take the next task.

Sizes (agent effort): **S** ≤ 3 h, **M** ≤ 1 day, **L** 2-4 days.

Every task is "done" only when its own check holds **and** VC-1, VC-2 and VC-3 pass. Tasks that touch rendering, ads, IAP or performance also need VC-4. See the end of this file.

## Ground truth (verified 2026-12-10)
**Repository**
- Branches: `main` at d8bc76e. `feature/rewarded-horn-bear-rush` at bb053bc is main plus 3 commits (AdMob rewarded, BearRushController, horn UI/analytics) and can be fast-forwarded.
- `origin/agent/buffered-camp-logistics` diverged from 97611e1. Do not merge it for v1.0 and do not delete it.
- No shared Xcode scheme exists: the scheme lives in gitignored `xcuserdata`.
- Xcode 26.3. Simulator runtime iOS 26.3 is installed, but no simulator devices have been created.

**Device**
- iPhone 14, UDID `<DEVICE_UDID>`, iOS 26.6, paired.
- On 2026-12-10 the device build passed with 0 errors under automatic signing, team configured locally.
- The `devicectl` `--console` and `--terminate-existing` flags were confirmed.
- Install and launch were not run during planning. A0 must run VC-4 once, and the permission prompt for device install may need the owner's approval.

**Project setup**
- iOS 18.0 target, family "1,2", Swift 5 mode.
- `GENERATE_INFOPLIST_FILE = NO`, so the `INFOPLIST_KEY_*` build settings are **dead**. `Info.plist` is authoritative.
- The plist allows landscape on iPhone, but `GameViewController` is portrait-only.
- The ATT string says "We do not collect personal data", which is inaccurate. There is no `SKAdNetworkItems`, no `PrivacyInfo.xcprivacy`, and no UMP call. The UMP package 3.1.0 is already resolved through GoogleMobileAds 12.14.0.
- AdMob uses Google **test** IDs in all configurations.

**Code**
- `Economy.shared` (ArcadeState.swift) is a singleton hard-wired to `UserDefaults.standard`, so its persistence code has no tests.
- Offline earnings: `claimOfflineLumberCash` gives lumber only, at 35%, capped at 8 h.
- Analytics: `ConsoleAnalyticsTracker` only. Audio: 6 WAV cues through `SKAction.playSoundFileNamed`, no music.
- About 200 `SKShapeNode` uses. `glowWidth` is expensive and is a performance risk.
- There are 32 placeholder PNGs at 1024² in the target root, ≈4 MB GPU each. 17 are unreferenced.
- **M3 status:** largely implemented (d8bc76e):
  - Economy expedition APIs, persistence and migration: ArcadeState.swift ~L591-1475.
  - `ExpeditionModels.swift` and `ExpeditionNodes.swift`.
  - GameScene expedition world, transitions and combat: GameScene.swift L2116-2780.
  - Not done: M3 §11 acceptance tests run on device, and unit tests for expedition persistence.

---

### A0. Repo bootstrap and baseline (S)
**Goal:** a clean shared starting point for both agents.

**Steps:**
1. Fast-forward `main` to `feature/rewarded-horn-bear-rush`.
2. Commit `plan/`.
3. Add `.gitattributes`:
   - `* text=auto eol=lf`
   - binary for `*.png *.jpg *.blend *.wav *.m4a *.caf *.ttf`
   - `plan/CHANGELOG_AGENTS.md plan/DECISIONS.md plan/OWNER_REQUESTS.md merge=union`
4. Append `art-src/renders/` and `*.blend1` to `.gitignore`.
5. Share the scheme: Xcode "Shared" → `whiteout Idle.xcodeproj/xcshareddata/xcschemes/whiteout Idle.xcscheme`, with the test target in Test.
6. Push `main` and create and push `feature/systems`.
7. Create the simulator: `xcrun simctl create WI-iPhone "iPhone 17 Pro Max" com.apple.CoreSimulator.SimRuntime.iOS-26-3`. If that device type is missing, run `xcrun simctl list devicetypes` and pick the newest Pro Max.
8. Create `plan/STATUS.md`, `plan/CHANGELOG_AGENTS.md`, `plan/DECISIONS.md`, `plan/OWNER_REQUESTS.md` and `plan/ART_FEEDBACK.md` from the templates in AUTOPILOT_RULES.

**Files:** `.gitattributes`, `.gitignore`, xcscheme, plan/*.

**Done when:** `origin/main` contains `plan/ASSET_SPEC.md` and the shared scheme. VC-1 to VC-4 pass on the untouched game. The baseline (warning count, test count, launch time) is recorded in STATUS.md.

### A1. Debug harness (M)
**Goal:** let the agent verify the game without touching the screen. DEBUG builds only.

**Launch arguments** (`ProcessInfo.arguments`):
- `-resetSave 1`: simulator only. Refuse on device.
- `-startChapter N`: seeds money, step, frontierStep and beacon state through Economy APIs.
- `-autoplay 1`: virtual joystick drives the chief to the objective target, the nearest tree or bear, the sell pad and the buy pad.
- `-timeScale N`: 1-8× speed.
- `-showFPS 1`
- `-expedition 1`: enter the unlocked expedition on launch.

**Telemetry:** every 5 s, print one stdout line: `WI_TELEMETRY t=.. fps=.. nodes=.. money=.. ipm_chief=.. ipm_auto=.. step=.. chapter=.. mem_mb=..`.

**Files:** new `Debug/DebugHarness.swift`, `Debug/AutoplayController.swift`. Small hooks in GameScene `update`, the touch → joystick path, and AppDelegate.

**Done when:** VC-3 with `-autoplay 1 -timeScale 4` reaches step ≥ 4 (helper1 built) within 5 real minutes, shown by a telemetry line. No harness code compiles into Release (`#if DEBUG`). Unit test: argument parsing.

### A2. Art loading layer: ArtCatalog and SpriteAnimator (M), before B's pilot lands
**Goal:** code can swap placeholder art for the ASSET_SPEC art per id, with automatic fallback.

**Build:**
- `whiteout Idle/Systems/ArtCatalog.swift`. Swift files never go in `whiteout Idle/Art/`, which B owns.
  - `texture(id, fallback:)`: checks `UIImage(named:)` existence, cached.
  - `frames(asset, anim, dir) -> [SKTexture]`
  - atlas preload: `SKTextureAtlas.preloadTextureAtlasesNamed`
- `SpriteAnimator`: fr/bk choice by movement dy, mirror by dx, fps, and an `onImpact` callback at the impact frame.
- An `ArtSpec` table that copies cell, anchor and anims from ASSET_SPEC §8.
- Route every `imageNamed:` call in GameScene and `Arcade/*` through ArtCatalog. The legacy names become the fallbacks.

**Files:** `whiteout Idle/Systems/ArtCatalog.swift`, `SpriteAnimator.swift`, Arcade nodes.

**Done when:** with no new art the game is visually identical (VC-3 screenshot compared with the A0 baseline). Unit tests cover frame-name generation, fallback when missing, and the mirror/dir choice. `grep -rn 'imageNamed: "' "whiteout Idle"` returns hits only inside ArtCatalog.

### A3. Finish and verify M3 expeditions (L)
**Goal:** M3 plan §14 definition of done.

**Steps:**
1. Refactor `Economy` to `init(defaults: UserDefaults)` while keeping `static let shared = Economy(defaults: .standard)`.
2. Add `ExpeditionPersistenceTests` using `UserDefaults(suiteName:)` covering:
   - migration rule 5.6, including the corrupt blob case
   - sanitize rejections
   - enter / return / cache / guard / claim-once
   - layoutSeed determinism
   - region IDs
3. Walk the M3 §11 checklist using `-startChapter` and `-expedition`, fix the gaps found, and record each item as PASS with evidence (test name or screenshot path) in `plan/M3_STATUS.md`.
4. Run the force-quit-mid-expedition check on device (VC-4, then kill with `xcrun devicectl device process terminate`, then relaunch).

**Files:** ArcadeState.swift, ExpeditionModels/Nodes, GameScene.swift (expedition section), tests.

**Done when:** every M3 §11 item is PASS in M3_STATUS.md, at least 15 new tests are green, and VC-4 shows trailhead → map → caches → return reward on the iPhone 14.

### A4. Economy simulator and balance pass (M)
**Goal:** real pacing numbers instead of feel.

**Steps:**
1. Write a pure-Swift `EconomyModel` in the test target. It is calibrated from A1 telemetry: income per minute by source (chief chop, meals, fish, bounties, helpers) at each stage.
2. Simulate the time to afford every pad for chapters 1-8, assuming optimal play plus 4 rewarded boosts per hour.
3. Tune `Tuning`, `basePrice` and the multipliers in `regionalChapter`. Never reorder cycles, keys or region rotation. There are no live users yet, so prices may change.
4. Write the result table to `plan/BALANCE.md`.

**Targets (cumulative active minutes, ±15%):**

| Segment | Pads | Target |
|---|---|---|
| Core camp, fire → runner | 10 | 15 |
| Ch1 Frostwood | 6 | 45 |
| Ch2 Icefall | 9 | 90 |
| Ch3 Aurora Basin, including trial and first expedition | 16 | 165 |
| Ch4 Whiteout Ridge | 16 | 250 |
| Ch5 Glacial Crown | 16 | 345 |
| Ch6+ | 16 | +100-110 per chapter, growth ≤ 8% per chapter |

**Rules:**
- First pad within 40 s. HIRE LUMBERJACK by minute 4.
- No pad costs more than 6 min of the current active income. Trial and OPEN FRONTIER are allowed 10 min.
- Automated share of income: 25% at the end of the core camp, ≥ 50% at Ch3, ≥ 65% at Ch5.
- Rewarded use at 4 per hour shortens a chapter by ≤ 25%.

**Done when:** `EconomyBalanceTests` asserts every target and passes, BALANCE.md is committed, and the A1 autoplay run confirms the core camp in 15 ± 3 min at `-timeScale 1`. That run may happen in the background on the simulator.

### A5. Save-data safety (M)
**Steps:**
1. `SaveVault`: snapshot every `arcade.*` key to JSON in `Application Support/saves/slot_{0,1,2}.json`, with an atomic write, SHA-256 checksum and rotation. Trigger it on background, every 60 s, and after each pad completes.
2. On launch, if the core keys are missing or invalid and a valid snapshot exists, restore it and log `save_restored`.
3. Clock-rollback guard: if `now < lastActive`, give 0 offline credit and do not shorten horn or boost timers. Also cap forward jumps at the 8 h / 16 h offline cap.
4. Save explicitly in `applicationDidEnterBackground`.
5. IAP state is never trusted from saves (see A13).

**Done when:** tests pass for corrupt blob → restore, missing keys → restore, checksum mismatch → skip slot, rollback → 0 credit, and the snapshot round-trip is lossless. On device, VC-4, then background, terminate and relaunch keeps the money exactly (telemetry line before and after).

### A6. UI shell, settings and project hygiene (M)
**Steps:**
1. Use SwiftUI overlays hosted from `GameViewController` (`UIHostingController`, presented over the SKView, scene paused while open) for menus. Gameplay stays in SpriteKit.
2. HUD buttons: Shop, Daily, Settings.
3. Settings screen:
   - music, SFX and haptics toggles
   - Restore Purchases
   - Privacy Options, visible when UMP requires it
   - Privacy Policy and Support links
   - version and build number
4. Haptics: `UIImpactFeedbackGenerator` on pad complete, hit and purchase.
5. Hygiene:
   - `TARGETED_DEVICE_FAMILY = 1` (iPhone only).
   - Portrait-only in Info.plist.
   - `CFBundleDisplayName = Polar Chief`.
   - Remove the dead `INFOPLIST_KEY_*` duplicates and log it.

**Done when:** VC-3 screenshots of each screen are saved to `plan/evidence/`. The toggles persist (unit test). The build has no iPad orientation warnings.

### A7. Audio system (S)
**Steps:**
1. `AudioDirector`:
   - SFX by cue enum mapped to the ASSET_SPEC §8.8 names, with fallback to the legacy WAVs and random variant selection for `_01.._03`.
   - Music and ambience through `AVAudioPlayer` with `numberOfLoops=-1` and a 1 s crossfade between camp and expedition.
   - Respects the settings toggles and the `.ambient` audio session.
2. Keep the `SoundManager` API as a thin wrapper.

**Done when:** unit tests cover cue → filename resolution and fallback. VC-3 log shows no "file not found".

### A8. Analytics and crash reporting (M)
**Steps:**
1. Event catalog, added to `AnalyticsEvent` and kept alongside the existing 8 horn events:
   - `session_start`
   - `tutorial_step{step}`, `tutorial_complete{seconds}`
   - `pad_completed{key,chapter,price,minutes_since_install}`
   - `chapter_started{chapter,region}`, `trial_started`, `trial_completed`
   - `expedition_entered{region}`, `expedition_cache_secured`, `expedition_completed{region,reward}`
   - `offline_claimed{minutes,amount,doubled}`, `daily_reward_claimed{day,doubled}`
   - `ad_offer_shown{placement}`, `ad_reward_earned{placement}`, `interstitial_shown{trigger}`, `ad_impression{revenue_micros,currency}` (from the AdMob `paidEventHandler`)
   - `iap_viewed{product}`, `iap_purchase_started|completed|failed{product,reason}`
   - `story_beat_seen{id}`, `save_restored`
2. Backend: Firebase Analytics and Crashlytics through SPM, behind `AnalyticsTracking`.
   - Configure only if `GoogleService-Info.plist` is in the bundle. Otherwise keep the Console tracker, so the build passes without it.
   - Add the Crashlytics dSYM upload run-script phase.
   - Creating the Firebase project is an owner request.

**Done when:** a test asserts every catalog event has documented properties. VC-3 log prints the events from one autoplay session. The build passes both with and without the plist.

### A9. Tutorial and onboarding (M)
**Steps:**
1. `TutorialController` state machine:
   - Steps: move (hand-swipe hint) → chop a tree → carry planks → sell → buy FIRE PIT → hunt a bear → cook → serve the first villager → hire a lumberjack.
   - Uses `ui_hand_hint`, the objective arrow and a one-line Maren bubble.
   - Never blocks input.
   - Skips automatically for saves already past each step.
   - Persisted in `arcade.tutorial.step`.
   - Emits `tutorial_step`.
2. First 30 s: no HUD clutter. Shop and Daily buttons appear after FIRE PIT.

**Done when:** unit tests cover transitions and skip logic. VC-3 with `-resetSave 1 -autoplay 1` logs every `tutorial_step` through `tutorial_complete` in ≤ 5 min at timeScale 1.

### A10. Story beats and region intros (M)
**Steps:**
1. Write `plan/STORY.md`: about 30 beats of 1-2 lines each, ≤ 90 characters per line, following VISION's arc.
2. `StoryBeat` table: id, trigger, speaker, lines.
   - Triggers: first launch, each chapter start (region banner `ui_banner_region` plus a Sela line), trial start, OPEN FRONTIER bought, first expedition enter, region secured, Ch5 climax, Polar Night intro.
3. `DialogueNode`: portrait `por_*` with fallback, name, tap or 6 s auto-dismiss. Suppressed during combat or a rush.
4. Persist seen ids in `arcade.story.seen`.

**Done when:** tests show each beat fires once and survives relaunch. VC-3 with `-startChapter 3` shows the Aurora Basin banner (screenshot).

### A11. Consent, ATT and privacy (M)
**Steps:**
1. Launch order: UMP `requestConsentInfoUpdate` → `loadAndPresentIfRequired` → ATT request (only if UMP allows) → `MobileAds.shared.start` → preload.
2. Privacy Options entry in Settings.
3. Info.plist:
   - Honest ATT string: "This identifier will be used to deliver ads that are more relevant to you."
   - Google's full `SKAdNetworkItems` list, fetched from the AdMob iOS docs.
   - `ITSAppUsesNonExemptEncryption = NO`
4. `PrivacyInfo.xcprivacy`: UserDefaults reason CA92.1, file-timestamp reason C617.1 if used, `NSPrivacyTracking = false` (the SDK declares its own).
5. `docs/privacy/index.html` and `docs/support/index.html` (static pages for the owner to host).
6. `plan/APP_PRIVACY_LABEL.md` with answers for App Store Connect: Identifiers (Device ID), Usage Data, Diagnostics, Advertising Data. Tracking: yes, only when ATT is authorized.

**Done when:** in the simulator with UMP debug geography EEA and a test device id, the consent form shows, then ATT. Declining still loads non-personalized test ads. The privacy-manifest report from the archive (`xcodebuild archive`, then Xcode "Generate Privacy Report") has no missing reasons.

### A12. Ads: placements, interstitial, production IDs (L)
**Steps:**
1. `AdPlacement` enum covering VISION's 6 rewarded placements, each with a cooldown and daily cap, plus `InterstitialPolicy` with exactly the VISION rules.
2. Entitlement gates: VIP skips the ad and grants the reward; No Ads and VIP suppress interstitials.
3. Generalize `RewardedAdProviding` to multiple placements and add an `InterstitialAdProviding` service with a mock.
4. IDs move to `Config/Debug.xcconfig` (Google test IDs) and `Config/Release.xcconfig` (owner-provided; keep test IDs plus the existing boot warning until then). Info.plist reads `$(GAD_APP_ID)`, `$(GAD_REWARDED_ID)`, `$(GAD_INTERSTITIAL_ID)`.

**Done when:** `AdPlacementTests` and `InterstitialPolicyTests` pass, covering cooldowns, caps, session gates and entitlement bypass. VC-3 shows a test ad for each placement (screenshots). VC-4 shows the horn ad on device.

### A13. StoreKit 2 IAP and shop (L)
**Steps:**
1. `Store` service:
   - `Product.products(for:)` with VISION's 5 ids.
   - `purchase()` with verification.
   - A `Transaction.updates` listener started at launch.
   - Non-consumables come from `Transaction.currentEntitlements` (the source of truth, cached only for display).
   - Consumables are granted idempotently: processed transaction ids are persisted, and `finish()` runs only after the save.
   - `AppStore.sync()` for restore.
2. `Products.storekit` local configuration selected in the shared scheme.
3. SwiftUI shop with localized `displayPrice`.
4. Starter Kit offer appears after Grand Cabin.
5. Write the exact App Store Connect product metadata (reference name, id, price tier, display name, description, review note) in `plan/STORE_LISTING.md`.

**Done when:** StoreKitTest (`SKTestSession`) tests cover purchase, restore, refund revocation, Ask-to-Buy pending, and consumable double-delivery guard. VC-3 shows a sandbox purchase of each product through the .storekit file (screenshots).

### A14. Retention: offline earnings v2, daily rewards, boosts (M)
**Steps:**
1. Offline earnings: lumber, hunter patrol and server income at 40%, capped at 8 h, or VIP 16 h with automatic 2×. Welcome popup with "Collect" and "▶ 2×".
2. Daily rewards: 7-day calendar.
   - Rewards scaled to an `incomePerMinute` estimate: day 1 5 min, day 2 boost 10 min, day 3 10 min, day 4 15 min, day 5 boost 20 min, day 6 20 min, day 7 Time Warp 1 h ticket.
   - A missed day resets the streak. Day boundaries use `Calendar.current`.
3. Aurora Blessing boost timer in the HUD, stack ≤ 30 min.
4. Time Warp grants use the same estimator.

**Done when:** tests cover the offline math (including rollback and caps), streak logic across days, timezones and DST, and boost stacking. VC-3 screenshots of the popup and the calendar.

### A15. Art integration, recurring for every `art-drop-NN` tag (S each)
**Steps:**
1. Merge the tag as described in AUTOPILOT_RULES §5.
2. Run `python3 art-src/scripts/wi_validate.py`.
3. Wire the ids from `art-src/manifest.csv` through ArtSpec. Set sizes and anchors, collision boxes from the footprint notes, and frame-timed impacts.
4. Replace the matching SKShapeNode drawing.
5. Move the replaced placeholders to `legacy/placeholder-art/` and log it.
6. Write a PASS or CHANGES verdict (with exact px and pt numbers) in `plan/ART_FEEDBACK.md` within the same work session.
7. **Pilot drop (`art-drop-00`):** additionally verify on device, with screenshots, that atlases in `Art.xcassets` compile and load via `SKTexture(imageNamed:)`, that feet sit on the debug cross, and the relative scale and sharpness.

**Done when:** for each drop, the validator passes, VC-1 to VC-4 pass, and the verdict is written. Final art-complete check: every P0 and P1 id is in the manifest as `final` and wired, and no legacy placeholder is referenced.

### A16. Performance and crash pass on iPhone 14 (M)
**Targets:**
- Camp at Ch6 with full queue and all helpers (`-startChapter 6 -autoplay 1`): average ≥ 58 fps, < 1% of frames over 25 ms.
- Memory < 350 MB. Texture memory ≤ 150 MB.
- Cold launch to first frame < 2.5 s.
- 15 min soak with no thermal state above `.fair` and no crash.
- App download size < 150 MB.

**Fixes to apply:**
- Cache SKShapeNodes into textures (`view.texture(from:)`) or replace them with art.
- Remove `glowWidth`.
- Atlas preload.
- Cap particles.
- `ignoresSiblingOrder` is already on.

**Done when:**
- Capture from VC-4 with `-showFPS 1`: telemetry lines are saved to `plan/evidence/perf_<date>.log`.
- An `xcrun xctrace record --device <DEVICE_UDID> --template "Game Performance" --time-limit 60s --launch -- "<app path>"` trace summary is recorded in `plan/PERF.md`.
- A 30-minute simulator soak with `-autoplay 1 -timeScale 4` has 0 crashes.

### A17. App Store listing and metadata (S)
**Write `plan/STORE_LISTING.md`** with validated character counts:
- Name: "Polar Chief: Arctic Idle Camp" (≤ 30)
- Subtitle: "Chop, hunt & build in the snow" (≤ 30)
- Promotional text (≤ 170), description (≤ 4000), keywords (≤ 100, no spaces after commas, no competitor names)
- What's New
- Category: Games / Simulation, secondary Casual
- Age-rating questionnaire answers (mild cartoon violence; contains ads)
- Copyright: "2026 <owner>"
- Support, marketing and privacy URLs (placeholders until the owner hosts them)
- Review notes: how to reach the IAPs and ads, no login needed
- 5 screenshot captions: Build your arctic camp / Chop, hunt & cook to survive / Hire workers who earn for you / Fight off polar bears / Explore 5 frozen regions

**Raw captures:** 1320×2868 PNGs from the WI-iPhone simulator via `xcrun simctl io WI-iPhone screenshot marketing/raw/shot_0N.png`, using `-startChapter` states, with the debug HUD hidden.

**Done when:** a unit test or script asserts the length limits. Five raw captures are committed. B is told in ART_FEEDBACK.md that "screenshots ready".

### A18. TestFlight prep and release candidate (M), ends at an owner gate
**Steps:**
1. Set `MARKETING_VERSION 1.0` and `CURRENT_PROJECT_VERSION` to the date `yyyymmddNN` in both targets.
2. Release config uses the production ad IDs. Stop and request them if they are missing.
3. Archive: `xcodebuild archive -project "whiteout Idle.xcodeproj" -scheme "whiteout Idle" -configuration Release -destination "generic/platform=iOS" -archivePath build/release/PolarChief.xcarchive -allowProvisioningUpdates`.
4. Export: `xcodebuild -exportArchive -archivePath build/release/PolarChief.xcarchive -exportOptionsPlist Config/ExportOptions.plist -exportPath build/release/export`. Use `method = app-store-connect` and `destination = export`, **not upload**.
5. Validate the IPA size, the privacy report and the absence of test ad IDs.
6. Write `plan/RELEASE_CHECKLIST.md` covering every owner step.
7. **STOP:** ask the owner to approve the upload. After approval: `destination = upload`, add internal testers, run the smoke test from TestFlight on the iPhone 14.

**Done when:** a Release IPA exists, the checklist is complete, and the owner approval request is logged. After approval: the TestFlight build is installed and VC-4-style smoke tests pass.

---

## Verification checklist (reusable; paste the results into the commit body)
Run the commands from your isolated local checkout. Filter logs; never paste full xcodebuild output.

macOS has no `timeout` binary. Define this helper in every shell first: `to() { perl -e 'alarm shift; exec @ARGV' "$@"; }`

**VC-1 Build (simulator)**
```
xcodebuild -project "whiteout Idle.xcodeproj" -scheme "whiteout Idle" -configuration Debug \
  -destination "platform=iOS Simulator,name=WI-iPhone" -derivedDataPath build-sim build 2>&1 \
  | grep -E "error:|warning:|BUILD (SUCCEEDED|FAILED)" | sort | uniq -c | tail -20
```
Pass: `BUILD SUCCEEDED`, and the warning count is ≤ the baseline in STATUS.md.

**VC-2 Unit tests**
```
xcodebuild test -project "whiteout Idle.xcodeproj" -scheme "whiteout Idle" \
  -destination "platform=iOS Simulator,name=WI-iPhone" -derivedDataPath build-sim 2>&1 \
  | grep -E "error:|failed|Executed|TEST (SUCCEEDED|FAILED)" | tail -15
```
Pass: `TEST SUCCEEDED`, and the test count is ≥ the previous count.

**VC-3 Launch smoke (simulator)**
```
xcrun simctl boot WI-iPhone 2>/dev/null; open -a Simulator
xcrun simctl install WI-iPhone "build-sim/Build/Products/Debug-iphonesimulator/whiteout Idle.app"
to 90 xcrun simctl launch --console-pty --terminate-running-process WI-iPhone camera.whiteout-Idle -autoplay 1 -showFPS 1 \
  | grep -E "WI_TELEMETRY|Fatal|fatal error|EXC_|Terminating" | tail -10
xcrun simctl io WI-iPhone screenshot "plan/evidence/<task>_sim.png" && sips -Z 900 "plan/evidence/<task>_sim.png" >/dev/null
```
Pass: at least 10 telemetry lines, no crash markers, and the screenshot shows the expected state.

**VC-4 Physical iPhone 14 (build → install → launch)**
1. `xcrun xctrace list devices`. Confirm UDID `<DEVICE_UDID>` is listed. If it is missing, log it to OWNER_REQUESTS ("connect/unlock iPhone") and skip VC-4 for now.
2. Build:
   ```
   xcodebuild -project "whiteout Idle.xcodeproj" -scheme "whiteout Idle" -configuration Debug \
     -destination "platform=iOS,id=<DEVICE_UDID>" -derivedDataPath build-device \
     -allowProvisioningUpdates build 2>&1 | grep -E "error:|BUILD (SUCCEEDED|FAILED)"
   ```
3. Install: `xcrun devicectl device install app --device <DEVICE_UDID> "build-device/Build/Products/Debug-iphoneos/whiteout Idle.app"`
4. Launch: `to 120 xcrun devicectl device process launch --device <DEVICE_UDID> --terminate-existing --console camera.whiteout-Idle -autoplay 1 -showFPS 1 | grep -E "WI_TELEMETRY|fatal|EXC_" | tail -10`
5. Pass: at least 10 telemetry lines and no crash.

Rules for VC-4:
- If launch fails with "Locked" or "not trusted", log an owner request once. Do not retry in a loop.
- **Never uninstall the app on the owner's iPhone**: that deletes the owner's save. Never use `-resetSave` on device.
