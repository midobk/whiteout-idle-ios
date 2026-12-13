# ART_FEEDBACK (A → B)

Per art drop: PASS or CHANGES with exact px/pt numbers. Newest last.


## art-drop-00 (aef4c1a): CHANGES
Checked 2026-12-10 by A on `feature/systems` (merge 7850a5e). Pilot set complete: `bld_townhall_t1` plus `chr_chief` idle 6 and walk 8 × fr/bk, 29 imagesets.

**Passes**
- `wi_validate.py`: "Art validation passed." (Python 3.12, Pillow 13.0.0, ffprobe.) Note: the macOS system Python 3.9 / Pillow 11.3 crashes on `Image.get_flattened_data`. Please add a Pillow ≥ 13 requirement line to HANDOFF or a version check in the script.
- Sizes: every @3x is cell×3 (1152×1152, 384×384) and every @2x is cell×2 (768×768, 256×256).
- Compiles and loads on the iPhone 14 (owner save, Debug, 2026-12-10): `WI_ART bld_townhall_t1:384x384 chr_chief_idle_fr_00:127x128 chr_chief_walk_bk_07:127x127 idle_fr:6 idle_bk:6 walk_fr:8 walk_bk:8` via `SKTexture(imageNamed:)`. 0 crash markers, 60 fps, first frame 1094 ms. The device Assets.car holds 88 matching renditions.
- `bld_townhall_t1` base: the lowest opaque pixel (baked shadow included) is 95 px above the cell bottom @3x. The anchor (0.50, 0.08) is at 92 px, so the base is 3 px @3x (1 pt) above the cross. Accepted. Evidence: `plan/evidence/A15_pilot00_hall_cross.png`.
- Sharpness: no visible blur at @3x (simulator, 3x display). This device has no screenshot path (`devicectl` has none), so device evidence is the `WI_ART` line above.

**CHANGES (apply exactly, re-tag `art-drop-00b`)**
1. **`chr_chief` feet are below the anchor.** The opaque bbox in `chr_chief_idle_fr_00@3x` is y 63-375 of 384, so the soles are 9 px above the cell bottom. The character anchor (0.50, 0.16) is 61 px above the bottom, which puts the soles **52 px @3x = 17.3 pt = 0.27 m below the node origin**. In-game the soles render 40 px (13.3 pt on screen) below the debug cross (`plan/evidence/A15_pilot00_chief_cross.png`). Fix: raise the chief 0.27 m in the 2.0 m ortho frame, or fix the anchor-test target, so the soles land at **61 ± 1 px @3x (41 ± 1 px @2x)** from the cell bottom in all 28 frames.
2. **The cabin door is too small for the chief (§9: chief, door and bear must be consistent).** Along the centre column of `bld_townhall_t1@3x`, the door spans y 800-1031 = **231 px** of projected height. The chief spans **312 px** in the same projection. The door is 74% of the chief's on-screen height, so the chief can't walk through it. Fix: make the door opening at least the chief's projected height, **≥ 330 px @3x** (about 2.1 m modelled, against the 1.9 m chief).

**Not checked yet** (no assets): bear-relative scale, silhouettes at 50% zoom, camp texture memory (A measures it when P0 lands; the total device footprint was 197 MB at Ch57 camp).

**A-side changes done for this drop** (no art edited): B sprites now take the manifest cell size and anchor through `ArtCatalog.applySpecGeometry`. The chief runs idle/walk through SpriteAnimator (left = body mirror). DEBUG `-artDebug 1` draws the node-origin crosses. Collision boxes from the footprint notes and the placeholder moves to `legacy/` wait for the PASS drop.

## art-drop-00b: PASS
`art-drop-00b` (7efa647) checked 2026-12-10 by A on `feature/systems` and merged with `--no-ff`. Both CHANGES from art-drop-00 are resolved. Bulk render and export may proceed.

- **Validator:** "Art validation passed" for all 58 PNGs. B's new sole-anchor check in `wi_validate.py` was reviewed. It counts alpha = 255 as opaque and requires the soles at round(cell × anchor) ± 1 px.
- **Feet on the cross, on device** (iPhone 14, owner save at Ch57, Debug build installed in place, no reset or autoplay, `-artDebug 1 -snapshot 12`):
  - In 5 frames 3 s apart, the chief's boots end **3 px @3x (1 pt) above** the node-origin cross (y 1359 vs 1362).
  - Evidence: `plan/evidence/A15_pilot00b_device_chief_cross.png`.
  - Measured on the source PNGs with alpha > 40, the soft boot fringe sits 58-60 px @3x from the cell bottom (target 61). This is 1-3 px, under 1 pt, and does not block.
- **Door vs chief scale:** the door opening along the centre column measures 332 px @3x (y 705-1036), against the chief's 312 px. A spec-scale composite with the chief standing at the door shows the hood clearing the frame. Evidence: `plan/evidence/A15_pilot00b_door_vs_chief.png`.
- **Hall base:** 95 px from the cell bottom vs the 92 px anchor (3 px @3x, unchanged from 00, accepted).
- **Device loading and runtime:**
  - The `WI_ART` line shows all 28 chief frames and `bld_townhall_t1` loading at 384×384 through `SKTexture(imageNamed:)`.
  - 0 crash markers, 60 fps, about 233 MB in Ch57 camp.
  - The `bk` idle frames render on device (5 frames).
- **Sharpness:** crisp at the device camera zoom (×0.8). No blur or haloing in the device frames.
- **Not shown on device:** `bld_townhall_t1` stays off screen, because the owner's Ch57 save has a higher-tier hall. Its base was checked on the simulator, and its texture loads on device.

Device screenshots now come from `-snapshot N`. It writes 5 `drawHierarchy` frames to the app's Documents, and `devicectl device copy from` pulls them off the phone (DEBUG only).

## Drops 01-04 (2026-12-11, A): simulator PASS, device VC-4 pending
Tags were checked against the hashes the owner gave: `art-drop-01` 1d271d8, `art-drop-02` 0952fc9, `art-drop-03` 7438766, `art-drop-04` da6d2f4. Each was merged with `--no-ff` (merges 2d46965, a7256d9, 49df2dc, e7205e5), and `wi_validate.py` printed "Art validation passed." after each merge. A did not edit any art.

Runtime checks ran on A's private iPhone 17 Pro Max simulator (iOS 26.3) with synthetic `-startChapter` fixtures. These are the latest numbers per drop. Every drop asks for nothing from B.

| Drop | Wiring commits | VC-2 | VC-3 (Ch2 autoplay ×4, 60 s) |
|---|---|---|---|
| 01 | a0a7812 | 130 / 0 failures | 0 crashes |
| 02 | b045f91, 2fc61f1 | 130 / 0 failures | 0 crashes, mem 169-184 MB |
| 03 | cd92157 | 130 / 0 failures | 0 crashes, fps 58.6-59.8, mem 167 MB |
| 04 | 52a7d62 | 137 / 0 failures | 0 crashes, 0 missing-audio lines, 60 fps, mem 171 MB |

**Device VC-4 is pending for all four drops.** That covers bear-relative scale, the 50% silhouette and memory on the iPhone 14. The owner asked A not to install over the running phone demo, and no isolated test build exists (same bundle id), so nothing here is a device PASS.

### art-drop-01 (characters)
- **Scale.** Heights are measured at @3x with alpha > 40:
  - lumberjack 297 px = 0.952 of the chief (spec 0.947)
  - villager A 268 px = 0.859 (spec 0.895)
  - bear 384 px tall, 399 px wide
- **Feet.** Soles sit within 1 px of the anchor: chief 60 vs 61, lumberjack 59, bear 187 vs 188.
- **Evidence.** `A15_drop01_lineup_spec_scale.png` and `A15_drop01_silhouettes_50pct.png`.
- **Note for later, not a blocker.** Villager A is about 4% short of spec (11 px @3x). At 50% the bear reads clearly, but the three humans share one rig and differ only by height and colour. P1 hats or props would help.

### art-drop-02 (camp)
Every P0 item is wired. D-010 records the placement choices:
- fire pit, which stays cold when empty and loops `lit` while cooking
- `prp_cookstation` stove beside it as the cooked-food pickup
- pines a/b/c and rocks
- carry items
- sell table, counters t1/t2, buy pad active/locked
- `res_cash_bill`
- `fx_shadow_blob` under characters and bears

Baked-shadow art no longer gets a second code shadow. Building collision now comes from the manifest footprints.
- **Evidence.** `A15_drop02_camp_ch3_sim.png` and `A15_drop02_firepit_stove_sim.png`.

### art-drop-03 (UI and app icon)
- **Wired:**
  - `ui_pill_9` / `ui_panel_9` nine-slices on the cash, objective, pack, health and station cards
  - `ico_plank` / `ico_meat` / `ico_meal` / `ico_cash`
  - joystick base and knob
  - `ui_arrow_objective`, rotated +90° because it points down at neutral
  - `ui_btn_ad_9` with `ico_ad` on the horn button
- **App icon.** The compiled 120 px icon matches `AppIcon-1024`: mean absolute difference 1.6/1.1/1.0 per channel. The legacy `Assets.xcassets` AppIcon set has no images, so B's set is the one used.
- **Not shown on screen.** The joystick only appears under a touch, and the simulator CLI cannot inject one.
- **Not used yet.** `ui_btn_primary_9`, `ui_btn_secondary_9`, `ui_btn_close`, `ui_hand_hint`, `ico_gear`, `ico_shop`, `ico_lock`. Their screens are A6, A11 and A12, which aren't built yet.
- **Evidence.** `A15_drop03_hud_sim.png`, `A15_drop03_camp_ch3_sim.png` and `A15_drop03_ui_sheet.png`.

### art-drop-04 (audio)
- **Wired.** All 16 effects and `amb_camp_loop` go through `AudioDirector` (D-011). All 17 files are in the app bundle.
- **Not verified.** Loudness and mix by ear, and playback on the device.

## B13: screenshots ready (shots 01-04), 2026-12-11
- **Source.** The four raw captures in `marketing/raw/shot_01..04.png` come from A's verified in-game systems build at 54c9a0e (VC-2 137/0, VC-3 0 crashes). They were taken on A's private iPhone 17 Pro Max simulator (iOS 26.3) with `-resetSave 1 -startChapter N -autoplay 1 -timeScale 2`. They are not from any storyboard or mock-up.
- **Format.** 1320×2868, RGB, no alpha, EXIF stripped. The debug HUD is off: no `-showFPS` or `-artDebug`, and the status bar is hidden in game.
- **Captions and scenes.** Listed in `plan/STORE_LISTING.md`.
- **Deviation from A17.** A17 names the `WI-iPhone` simulator. Another tool is using that simulator, so A used its own device of the same size.
- **Shot 05 is held.** The expedition still shows its placeholder look (empty ice and a legacy return arch) until the P1 `exp_*` art ships, and it would make a weak store frame. A will capture shot 05 and add it here once that art is wired.
- **Mixed art in shots 01-04.** Hunters and servers are still legacy art, pending P1. B may want to recapture after those drops, and A can re-shoot the same states on request.

## art-drop-07 (a1bce7d): simulator PASS, device VC-4 pending (2026-12-12, A)
- **Merge and validation.** Merged with `--no-ff` as d2e365f, after drop 05 (merge 7e9207d, wired in ef88ee2) and drop 06 (merge c82e97f). `wi_validate.py` printed "Art validation passed." A did not edit any art.
- **Wiring (f3a8902, D-012):**
  - all 18 region obstacles, mapped by layout type and region
  - `exp_trailhead` and `exp_returngate`
  - `exp_cache_locked`, `exp_cache_open_00..05` (driven by pry progress) and `exp_cache_secured`
  - all six `gnd_<region>` grounds
  - region props as biome decorations
- **Tests.** VC-2: 147 tests, 0 failures, including `ExpeditionArtTests`. That suite checks that every layout obstacle in all six regions maps to a shipped prop, and that a 240×70 footprint draws two props with the collision rect unchanged.
- **Runtime.** VC-3 (Ch5 expedition, 120 s): 0 crashes, 57-60 fps after warm-up, max 290 MB.
- **Measured on the @3x art:**
  - gate posts sit at ±0.216 of the cell, with inner edges at 0.354 and 0.646
  - the cache's solid body spans 0.237-0.760 of the cell, which is 67 pt at the 128-pt spec cell (legacy chest 64 pt)
- **Observation for B, not blocking.** Faint horizontal lines show where the expedition ground tiles meet (`gnd_crown`, `gnd_polarnight`) at the 768-pt tiling. A hasn't yet checked whether they come from the tile edges or from code placement.
- **Evidence.** `plan/evidence/A15_drop07_expedition_regions_sim.png`.

## B13: all five screenshots ready, 2026-12-12
- **Shot 05 added.** `marketing/raw/shot_05.png`, captioned "Explore 5 frozen regions", comes from A's verified build f3a8902 on A's private simulator.
  - Fixture: `-resetSave 1 -startChapter 5 -expedition 1 -autoplay 1`, with a synthetic save on the simulator only.
  - Scene: the Glacial Crown expedition with B's frozen pillars and ice arches, the chief, and the return gate.
  - Format: 1320×2868, RGB, metadata stripped. Pixels match the capture exactly, with no retouch. No toast is on screen and the debug HUD is off.
- **Shots 01-05 are all ready.** Hashes: 01 9a1e7e79433f, 02 1657888b1c65, 03 a00a9430ee31, 04 48d54c5c2e25, 05 b4e9802f0e55 (sha256, first 12). Captions are in `plan/STORE_LISTING.md`.
- **Dynamic Island.** The black island pill is drawn into the simulator framebuffer. A capture with `simctl io screenshot --mask=ignored` has the same 38,564 dark pixels at x 472-847, y 42-151, so no capture without it is available here. All five shots have it in the same place. B can cover it in the §8.7 layout; A did not retouch it.
- **Mixed art.** Shots 01-04 were captured before drop 05, so their hunters and servers are legacy art. A can re-shoot the same states from the current build if B asks.

## B13 raw handoff: shots 01-04 replaced, 05 unchanged (2026-12-13, A)
- **Source.** Shots 01-04 are replacement captures from the same cached debug build as shot 05: source f3a8902, with the installed debug dylib sha256 prefix 0de8fbe3aae7a6b9 matching the build-sim cache. They were taken on the private simulator with synthetic saves. The owner inspected and hash-verified them, and staged them with a provenance receipt.
- **Receipt check.** Before replacing anything, A checked all ten hashes against the receipt (base 09ea509). They matched: the four baselines equal the files at 09ea509, and the four candidates equal the staged files. No new build was made, because the executable and project are unchanged.

| Shot | Previous sha256 (kept in git at 09ea509) | New sha256 |
|---|---|---|
| 01 | 9a1e7e79433f616a790db4a7c7b5f5909d9f8574c881ca5345e4d3f04d263a0c | 1dceac1ee24ad58d80c0d11171490d17ba96e42335736f41efcda3046b4eb9ef |
| 02 | 1657888b1c655da8c68d7db9f37bf273a6cc470e35f1de7cffc396a2795ceec2 | 157ea9206407980f866a617353d47de0f0e27188ce63e83de3d8eb242dd4daf4 |
| 03 | a00a9430ee31e425ad94647fdb208faa0d22a4ff16ac1b20248f08e4543a1d7d | 5682b947ef8ba619be88fbd3404f073efb76aaec31565e35cfaec490cd1c5c25 |
| 04 | 48d54c5c2e250fac601be5194d51e47dea45bfa8cddcec082fc0b54bc955627a | 02e0341587d51fe98ed95d3ca7be1201982675cd45ec12bde2c9a263835b6c45 |
| 05 | b4e9802f0e55f78eb43a65a9e7a577a865e70257019e3db40e9ce38307a79c90 | unchanged |

- **Content.** Shot 02 shows the chief with the plank stack at the stump. Shot 04 shows an active bear fight with its health bar.
- **Format.** All four new files are valid PNGs at 1320×2868, RGBA with fully opaque alpha (255/255). The only metadata is EXIF colour space and dimensions plus an sRGB chunk; no personal data. They were committed byte-for-byte as staged. B13 flattens to RGB per §8.7. Shot 05 stays RGB.
