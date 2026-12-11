# ASSET_SPEC: contract between Agent A (code) and Agent B (art/audio)

**Spec version: 1.0 (2026-12-10).**
- Only Agent A may change this file. Every change bumps the version and adds an entry to `plan/DECISIONS.md`.
- Agent B re-reads the version line on every sync. If B finds a problem, B writes a `PROPOSAL:` entry in DECISIONS.md and never edits this file.

## 1. Folders and ownership
```
whiteout Idle/Art/                 <- shipped in the app (B owns). Everything under "whiteout Idle/" is auto-included
  Art.xcassets/                       in the target (PBXFileSystemSynchronizedRootGroup): no .pbxproj edits needed.
    Contents.json
    Characters/  Enemies/  Buildings/  Props/  Resources/  Expedition/  Ground/  FX/  UI/   (group folders, each with Contents.json)
    AppIcon.appiconset/
  Audio/                              sfx_*.wav, amb_*.m4a, mus_*.m4a
  Fonts/                              LilitaOne-Regular.ttf (SIL OFL) + OFL.txt
art-src/                           <- NOT shipped (B owns)
  blender/wi_template.blend, blender/models/<asset>.blend   (each <= 20 MB, never pack textures)
  scripts/wi_render.py  wi_export.py  wi_validate.py
  reference/  (style_board.png, anchor_tests/, palette.png)
  store/      (icon_concepts/, screenshots/)
  renders/    (raw @3x output, gitignored)
  manifest.csv   HANDOFF.md   LICENSES.md
marketing/raw/                     <- A owns: raw simulator captures that B uses to build store screenshots
plan/ART_FEEDBACK.md               <- A owns: PASS / CHANGES verdict for each art drop
```
- Never put `.blend`, `.py`, `.md` or source files under `whiteout Idle/`. Everything there is copied into the app bundle.
- Bundle resources are flattened, so every filename must be unique across the entire target. That is why every name below carries a category prefix: none of them collide with the legacy files (`cabin.png`, `tap.wav`, ...).
- Legacy placeholders stay in place until Agent A swaps the code reference. A then moves them to `legacy/placeholder-art/` and logs the move.

## 2. Naming
Regex (enforced by `wi_validate.py`):
`^(chr|enm|bld|prp|res|gnd|exp|fx|ui|ico|iap|por)_[a-z0-9]+(_[a-z0-9]+)*(_(fr|bk))?(_[0-9]{2})?@[23]x\.png$`

Pattern: `<cat>_<asset>[_<variant>][_<anim>]_<dir>_<NN>@<scale>x.png`. Examples:
- `chr_chief_walk_fr_00@3x.png`
- `enm_bear_die_fr_05@2x.png`
- `bld_lumbermill_t2@3x.png`
- `res_plank@3x.png`
- `fx_fire_loop_07@3x.png`
- `ico_cash@2x.png`

Rules:
- Lowercase ASCII only.
- Frames are numbered 2 digits from `00`. Loops do not repeat the first frame at the end.
- The imageset folder name is the filename without `@Nx.png`.
- Animation frames live inside a sprite atlas named after the asset: `Characters/chr_chief.spriteatlas/chr_chief_walk_fr_00.imageset/`.
- Audio files: `sfx_<name>[_NN].wav`, `amb_<name>_loop.m4a`, `mus_<name>_loop.m4a`.

## 3. Render rig (Blender 4.5 LTS, Cycles); every number here is mandatory
- **Units.** 1 Blender unit = 1 m. Game scale is **1 m = 64 pt**, which is 192 px/m at @3x and 128 px/m at @2x.
- **Camera.** Orthographic.
  - Rotation `(40°, 0°, 0°)`: 50° elevation, looking toward +Y (north), no yaw.
  - Location `(0, -32.14, 38.30)`, which is 50 m from the origin along the view axis. Clip 0.1 to 200.
  - `ortho_scale = max(cellW, cellH) / 64` (meters).
  - Resolution = cell × 3 (render @3x only).
  - `shift_x = 0`, `shift_y = (0.5 - anchorY) * cellH / max(cellW, cellH)`. This puts the world origin exactly on the sprite anchor.
- **Model placement.** The asset origin is its ground-contact point at world `(0,0,0)`. Author every model facing -Y (toward the camera).
- **Directions.** Rotate the asset root on Z: `fr` = +45° (faces screen down-right), `bk` = +135° (faces screen up-right). Agent A mirrors with `xScale=-1` for left-facing.
- **Lights.**
  - Key sun: rotation `(45°, 0°, -40°)`, strength 4.0, color `#FFF1DC`, angle 3°, shadows on. Light comes from front-left and shadows fall up-right.
  - Rim sun: rotation `(60°, 0°, 150°)`, strength 1.5, `#CFE6FF`, shadows off.
  - World color `#A9C4E4`, strength 0.9.
- **Color management.** View transform **Standard** (not AgX/Filmic), look None, exposure 0, gamma 1, sRGB output.
- **Render settings.** Samples 64, OpenImageDenoise, pixel filter 1.5 px, max bounces 4, **Film > Transparent on**.
- **Shadows.**
  - Categories marked "baked": a 20×20 m plane at z=0 with Object > Visibility > Shadow Catcher, giving a ~40% contact shadow.
  - Categories marked "none": catcher hidden. Code draws `fx_shadow_blob` instead.
- **Materials.** Principled BSDF, roughness 0.85, Specular IOR Level 0.15, flat shading, base color from §4. Up to ±6% value jitter via vertex color is allowed. Windows and fire: emission `#FFC24A`, strength 2.
- **Outline (inverted hull).**
  - Solidify modifier: thickness 0.016 m (≈3 px @3x), offset +1, Flip Normals on, Material Offset → outline slot.
  - Outline material: `Mix(Transparent, Emission #1E2A3A, Fac = Geometry.Backfacing)`.
- **Output.** PNG RGBA 8-bit, straight alpha. The @2x file is made by `wi_export.py` from the @3x render (Lanczos, exactly cell×2). Never render @2x separately.
- **No @1x.** iOS 18 has no @1x devices. Agent A does no extra scaling: `SKSpriteNode.size` is set to the cell size in points.
- **Animation sampling.** Actions are authored at 24 fps, one Blender action per anim (`idle`, `walk`, ...). The script samples N evenly spaced frames over the loop range, excluding the end frame for loops.
- **Clipping guard.** No opaque pixel within 2 px of the cell edge, except ground tiles and 9-slices. Never pre-trim: keep the fixed cell. Xcode's atlas packer trims, and SpriteKit preserves offsets, so anchors stay constant.

## 4. Palette (hex)
| Use | Colors |
|---|---|
| Snow / snow shadow | `#F4F8FC` `#C9D9EA` |
| Ice light / deep | `#8EC5E8` `#3E7CB1` |
| Outline / night navy | `#1E2A3A` |
| Pine / pine dark | `#2F5D50` `#1F3F38` |
| Wood light / dark | `#C68A4E` `#7A4A2A` |
| Roof red | `#B5483B` |
| Fire / ember | `#FF8A2B` `#FFC94A` |
| Steel | `#8A96A3` |
| Cash green | `#4DBA5C` |
| Aurora teal / violet | `#5CF2C8` `#9A7CFF` |
| Bear fur / shade | `#EDE6D6` `#B9B2A6` |
| Storm bear fur | `#B8C7D6` (ice spikes `#8EC5E8`, eyes emissive `#5CF2C8`) |
| Chief parka / fur trim | `#C8382F` `#5A3B2A` |
| Lumberjack teal, hunter olive, server blue + apron, runner scarf | `#2E8C8C` `#6B7F3A` `#3E6FA8`+`#E9D8B5` `#F2B33D` |
| Villager A / B coats | `#6F6A8F` `#8A5A3B` |
| UI primary orange / secondary blue / ad green | `#F28C28` `#3E7CB1` `#4DBA5C` |

## 5. Categories (cell, anchor, shadow)
| Category | Cell W×H pt | Anchor (x,y) | Ortho m | Shadow | Notes |
|---|---|---|---|---|---|
| Character `chr_` | 128×128 | 0.50, 0.16 | 2.0 | none | Dirs fr, bk. Chief model 1.9 m, workers 1.8 m, villagers 1.7 m. |
| Enemy `enm_` | 224×224 | 0.50, 0.28 | 3.5 | none | Dirs fr, bk. Bear: 2.6 m long, 1.3 m at the shoulder. |
| Building `bld_` (big) | 384×384 | 0.50, 0.08 | 6.0 | baked | Origin = front-centre of footprint. Footprint ≤ 5.0 W × 3.5 D m, height ≤ 3.8 m. |
| Station (furnace, cook station, counter, sell pad) | 192×192 | 0.50, 0.15 | 3.0 | baked | |
| Tree `prp_pine*` | 128×176 | 0.50, 0.06 | 2.75 | baked | Pine 2.6 m tall. |
| Small prop `prp_` | 64×64 / 96×96 / 128×128 | 0.50, 0.15 | cell/64 | baked | |
| Expedition structure `exp_` | 288×288 | 0.50, 0.08 | 4.5 | baked | |
| Expedition obstacle | 192×192 | 0.50, 0.12 | 3.0 | baked | |
| Cache | 128×128 | 0.50, 0.12 | 2.0 | baked | |
| Carry item `res_` | 48×48 | 0.50, 0.50 | 0.75 | none | Visual thickness: plank 13 pt, food 20 pt, cash 6 pt. These match the code stack heights. |
| Flat decal (pads, ground decals) | per item | 0.50, 0.50 | cell/64 | none | Same 50° camera so foreshortening matches. |
| Ground tile `gnd_` | 1024×1024 px, single scale | 0.50, 0.50 | n/a | n/a | Seamless. Top-down (camera rotation 0,0,0). No directional light, only soft AO. Code tiles it at 768 pt. |
| UI / icons `ui_` `ico_` `iap_` | per item | 0.50, 0.50 | n/a | n/a | Icons are Blender renders with the same lights, object framed to an 88% safe area, outline 4 px @3x. |
| Portrait `por_` | 256×256 | 0.50, 0.50 | n/a | n/a | Bust, 3/4 front, same lights, content inside a 220 pt circle. |

For Agent A, footprint to collision box: building collision is x ∈ [−W·32, +W·32] pt and y ∈ [0, D·49] pt relative to the node position. B writes W and D in meters into the `notes` column of `manifest.csv`.

## 6. Asset Catalog JSON (`wi_export.py` writes these exactly)
**Imageset** (`<name>.imageset/Contents.json`):
```json
{"images":[{"idiom":"universal","scale":"1x"},{"filename":"<name>@2x.png","idiom":"universal","scale":"2x"},{"filename":"<name>@3x.png","idiom":"universal","scale":"3x"}],"info":{"author":"xcode","version":1}}
```
**Single-scale imageset** (ground tiles):
```json
{"images":[{"filename":"<name>.png","idiom":"universal"}],"info":{"author":"xcode","version":1}}
```
**Group folder, `.spriteatlas` folder, and catalog root**:
```json
{"info":{"author":"xcode","version":1}}
```
**AppIcon.appiconset/Contents.json**:
```json
{"images":[{"filename":"AppIcon-1024.png","idiom":"universal","platform":"ios","size":"1024x1024"},{"appearances":[{"appearance":"luminosity","value":"dark"}],"filename":"AppIcon-1024-dark.png","idiom":"universal","platform":"ios","size":"1024x1024"},{"appearances":[{"appearance":"luminosity","value":"tinted"}],"filename":"AppIcon-1024-tinted.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}
```
- Light icon: opaque RGB, no alpha.
- Dark icon: transparent background allowed.
- Tinted icon: grayscale on black.
- When the art drop containing this set merges, Agent A deletes the empty `whiteout Idle/Assets.xcassets/AppIcon.appiconset`.

## 7. manifest.csv (one row per asset id; Agent A wires code from it)
`id,category,atlas,cell_w,cell_h,anchor_x,anchor_y,dirs,anims,replaces,priority,status,drop,notes`
- `anims` format: `name:frames:fps[:impactFrame]`, joined with `;`. Example: `idle:6:8;walk:8:12;swing:6:16.7:3`.
- `status` is one of `wip`, `pilot`, `final`.

## 8. Asset list (priority P0 = needed for v1.0 look and screenshots, P1 = v1.0, P2 = post-1.0 polish)
"Replaces" names the current placeholder (file in `whiteout Idle/`) or the procedural SKShapeNode code that the asset supersedes.

### 8.1 Characters and enemies (one sprite atlas per id; anims × dirs fr,bk unless noted)
| id | Anims (frames@fps, impact frame) | Replaces | P |
|---|---|---|---|
| chr_chief | idle 6@8, walk 8@12, swing 6@16.7 (impact 03; one swing = `Tuning.chopInterval` 0.36 s) | chief.png, chief_idle.png, chief_walk_1/2.png | P0 |
| chr_lumberjack | idle 4@6, walk 8@12, chop 6@15 (impact 03) | worker.png, worker_walk_1/2.png, worker_carry_wood.png | P0 |
| chr_villager_a | idle 4@6 (shiver), walk 8@12, cheer 4@10 | worker.png (VillagerNode) | P0 |
| enm_bear | idle 6@8, walk 8@10, attack 6@12 (impact 03), die 6@12 (fr only) | polar_bear.png | P0 |
| chr_hunter | idle 4@6, walk 8@12, attack 6@15 (spear, impact 03) | worker.png (HunterWorkerNode) | P1 |
| chr_server | idle 4@6, walk 8@12, serve 4@10 | worker.png (ServerWorkerNode) | P1 |
| chr_runner | idle 4@6, walk 8@12 (holding a tray) | worker_carry_cooked/meat.png (RunnerWorkerNode) | P1 |
| chr_villager_b | same as villager_a, hooded brown coat | worker.png | P1 |
| enm_bear_storm | same as enm_bear, storm palette (expedition guards) | polar_bear.png in expedition | P1 |

Carried stacks stay procedural: code stacks `res_*` sprites on the actor. There are no "carry" animations.

### 8.2 Buildings (atlas `bld_camp`; 384×384 unless noted; tiers t1/t2/t3 = project level 1 / 2-3 / 4+)
| id | Replaces | P |
|---|---|---|
| bld_townhall_t1 (Grand Cabin / HQ). **Pilot asset.** | cabin.png (town hall) | P0 |
| bld_lumbermill_t1 | lumber_mill.png | P0 |
| bld_hunterlodge_t1 | hunters_hut.png | P0 |
| bld_cookhouse_t1 (Field Kitchen) | cookhouse.png | P0 |
| bld_townhall_t2/t3, bld_lumbermill_t2/t3, bld_hunterlodge_t2/t3, bld_cookhouse_t2/t3 | same | P1 |
| bld_supplydepot_t1..t3 | cabin.png (supplyDepot) | P1 |
| bld_crewbunk_t1..t3 (lumberCrew, workerPacks) | cabin.png | P1 |
| bld_armory_t1..t3 (weaponForge) | lumber_mill.png | P1 |
| bld_icefishery_t1..t3 (smokehouse) | hunters_hut.png + IceFisheryNode shapes | P1 |
| bld_beacon_off, bld_beacon_on (+ fx_beacon_glow 8@10 loop, 256×256) | AuroraBeaconNode shapes ("3D aurora crystal") | P1 |
| bld_shelter_t1 (waiting shelter), 256×192 | makeWaitingShelter shapes | P2 |

### 8.3 Stations, props, resources (atlas `prp_camp`; `res_` in atlas `res_items`)
| id | Cell | Replaces | P |
|---|---|---|---|
| bld_furnace_cold, bld_furnace_lit_00..07 (8@10 loop) | 192×192 | furnace.png (fire pit) | P0 |
| prp_cookstation_idle, prp_cookstation_cook_00..03 (4@8) | 192×192 | CookStation shapes | P0 |
| prp_counter_t1, prp_counter_t2 | 192×192 | ServeTable shapes | P0 |
| prp_sellpad (lumber sale stall) | 192×192 | SellPadNode shapes | P0 |
| prp_buypad_active, prp_buypad_locked (flat decal) | 192×192 | BuyPadNode shapes | P0 |
| prp_pine_a, prp_pine_b, prp_pine_c | 128×176 | pine_tree.png | P0 |
| prp_pine_stump | 64×64 | (tree shake/fell code) | P0 |
| prp_rock_s_a, prp_rock_s_b | 64×64 | rock.png | P0 |
| prp_rock_l_a | 128×128 | rock.png | P0 |
| res_plank, res_meat_raw, res_meat_cooked, res_fish_raw, res_fish_smoked | 48×48 | wood_bundle.png, meat_raw.png, meat_cooked.png, arctic_fish.png | P0 |
| res_cash_bill | 48×48 | cash bill shapes (celebrateCash) | P0 |
| prp_pine_dead | 128×176 | pine_tree.png (deadTree region scenery) | P1 |
| prp_fence_h (tile 96 pt wide), prp_fence_v (tile 96 pt tall), prp_fence_post | 96×64, 32×96, 32×64 | buildFence shapes | P1 |
| prp_gate_south (camp opening) | 288×192 | gate shapes | P1 |
| prp_logpile, prp_lantern | 96×96, 48×96 | log_pile.png, lantern shapes | P1 |
| res_coin | 48×48 | coin.png | P1 |
| prp_signpost (bear sign), prp_crate, prp_rack | 64×96, 64×64, 96×96 | makeBearSign shapes, coal_pile.png | P2 |

### 8.4 Ground and expedition (atlases `exp_common`, `exp_<region>`)
| id | Cell | Replaces | P |
|---|---|---|---|
| gnd_camp | 1024 px single | snow_ground_v2.png (also snow_ground.png, snow_tile.png) | P0 |
| gnd_frostwood, gnd_icefall, gnd_aurora, gnd_ridge, gnd_crown, gnd_polarnight | 1024 px single | snow_ground_v2.png in buildExpedition | P1 |
| exp_trailhead | 288×288 | ExpeditionTrailheadNode shapes | P1 |
| exp_returngate | 288×288 | ExpeditionReturnGateNode shapes | P1 |
| exp_cache_locked, exp_cache_open_00..05 (6@12), exp_cache_secured | 128×128 | ExpeditionCacheNode shapes | P1 |
| 3 obstacles per region, 192×192, `exp_<region>_<name>`: | | ExpeditionObstacleNode / BiomePropBuilder shapes | P1 |
| · frostwood | pinecluster, drift, rangerlantern | | |
| · icefall | iceshelf, iceshard, streamrock | | |
| · aurora | crystal, surveyflag, crescentwall | | |
| · ridge | deadpines, snowwall, windrock | | |
| · crown | icearch, palerock, frozenpillar | | |
| · polarnight | darkrock, lanternpool, starcrystal | | |
| gnd_dec_drift_a/b 192×96, gnd_dec_track 256×128, gnd_dec_icecrack 128×128, gnd_dec_campfloor 512×512 | as listed | track/floor shapes in buildCampFloor | P2 |

### 8.5 FX (atlas `fx`)
| id | Cell | Replaces | P |
|---|---|---|---|
| fx_shadow_blob | 64×32 | CharacterGroundShadow shapes, building_shadow.png | P0 |
| fx_smoke_puff | 64×64 | smoke_puff.png | P0 |
| fx_hit_00..05 (6@20) | 96×96 | spawnRedImpact shapes | P1 |
| fx_woodchip_a..d | 16×16 | spawnWoodChips shapes | P1 |
| fx_snowpuff | 48×48 | spawnPoof shapes | P1 |
| fx_levelup_00..07 (8@15) | 192×192 | pad-complete burst | P1 |
| fx_coin_sparkle_00..05 | 48×48 | | P2 |
| fx_ember | 16×16 | | P2 |
| fx_aurora_ribbon | 512×128 | | P2 |

### 8.6 UI (atlas `ui`; 9-slice insets in pt for `SKSpriteNode.centerRect`)
| id | Cell | Notes / replaces | P |
|---|---|---|---|
| ui_panel_9 | 96×96, inset 32 | Popups, CashHUD shapes | P0 |
| ui_pill_9 | 64×40, inset 18 | HUD counters | P0 |
| ui_btn_primary_9 (orange), ui_btn_secondary_9 (blue), ui_btn_ad_9 (green, with ▶ glyph space at left) | 96×64, inset 24 | | P0 |
| ui_btn_close | 56×56 | | P0 |
| ui_joystick_base, ui_joystick_knob | 160×160, 72×72 | JoystickNode shapes | P0 |
| ui_arrow_objective | 64×64 | objective arrow shapes | P0 |
| ui_hand_hint (tutorial finger) | 96×96 | | P0 |
| ico_cash, ico_plank, ico_meat, ico_meal, ico_ad, ico_lock, ico_gear, ico_shop | 64×64 | | P0 |
| ico_fish, ico_bear, ico_check, ico_calendar, ico_boost, ico_timewarp, ico_vip, ico_noads, ico_horn, ico_backpack, ico_axe, ico_cache, ico_pin | 64×64 | HuntingHornNode shapes (ico_horn) | P1 |
| ui_toast_9, ui_progress_bg_9, ui_progress_fill_9 | 64×32, inset 14 | | P1 |
| ui_banner_region (ribbon) | 512×128, inset 96 horiz. | region intro banner | P1 |
| ui_daily_tile_9 | 96×112, inset 24 | | P1 |
| iap_noads, iap_starterkit, iap_vippass, iap_timewarp4h, iap_timewarp24h | 256×256 | shop cards | P1 |
| por_maren_neutral/_happy, por_tuk_neutral/_happy, por_sela_neutral/_happy | 256×256 | story dialogue | P1 |
| AppIcon (light, dark, tinted) | 1024 px | concept: Chief bust with axe on shoulder, red parka, aurora gradient sky `#1E2A3A`→`#2E8C8C`. Make 2 concepts; A picks one. | P0 |
| Font LilitaOne-Regular.ttf + OFL.txt | n/a | replaces AvenirNext-Heavy | P1 |

### 8.7 Store art (`art-src/store/screenshots/`, not shipped)
- 5 PNGs at 1320×2868, RGB with no alpha: `shot_01.png` to `shot_05.png`.
- Source: Agent A's raw captures in `marketing/raw/shot_0N.png` (same size).
- Layout: caption band on the top 22% (Lilita One 110 pt, white with a 6 px navy outline) over an aurora gradient, and the raw capture scaled to 86% below it with 48 px rounded corners.
- Captions come from `plan/STORE_LISTING.md` (written by A). P0, done last.

### 8.8 Audio (`whiteout Idle/Art/Audio/`)
**Format.**
- SFX: WAV PCM 16-bit, 44.1 kHz, mono, ≤ 1.5 s (stingers ≤ 4 s), peak −3 dBFS, 5 ms fade-out, no leading silence > 10 ms.
- Loops: AAC `.m4a`, 160 kbps, stereo, 44.1 kHz, sample-exact seamless loop, 30-90 s. Ambience −22 LUFS, music −18 LUFS.

**Sources.** Synthesis, recording, or **CC0 only** (freesound.org CC0 filter, kenney.nl, opengameart.org CC0). Log every source URL and license in `art-src/LICENSES.md`.

| File | Replaces | P |
|---|---|---|
| sfx_ui_tap | tap.wav | P0 |
| sfx_step_snow_01..03 | footstep.wav | P0 |
| sfx_deliver | delivery.wav | P0 |
| sfx_fire_whoosh | fireWhoosh.wav | P0 |
| sfx_pad_complete | upgrade.wav | P0 |
| amb_camp_loop (wind + fire crackle) | crackle.wav | P0 |
| sfx_chop_01..03 | n/a | P0 |
| sfx_swing | n/a | P0 |
| sfx_cash_pickup | n/a | P0 |
| sfx_pad_tick (cash pouring, ≤ 80 ms) | n/a | P0 |
| sfx_bear_growl | n/a | P0 |
| sfx_bear_hit | n/a | P0 |
| sfx_horn (hunting horn blast) | n/a | P0 |
| sfx_tree_fall, sfx_plank_pickup, sfx_bear_die, sfx_chief_hurt, sfx_cook_sizzle, sfx_serve, sfx_customer_happy | n/a | P1 |
| sfx_rush_warning, sfx_cache_open, sfx_cache_secured, sfx_gate_travel | n/a | P1 |
| sfx_region_secured (stinger), sfx_chapter_complete (stinger) | n/a | P1 |
| sfx_ui_open, sfx_ui_close, sfx_purchase_success, sfx_reward_claim | n/a | P1 |
| amb_expedition_loop | n/a | P1 |
| mus_camp_loop, mus_expedition_loop (calm, warm, folk-ish: plucked strings + soft percussion) | n/a | P1 |

## 9. Budgets and acceptance (checked by `wi_validate.py`, and by Agent A in-game)
- Every `@3x` file has a matching `@2x` file. Each is exactly cell×3 or cell×2. PNG RGBA 8-bit sRGB. No all-transparent frame.
- Frame counts match `manifest.csv`. Clipping guard is clean. Each anchor-test render lands within ±1 px.
- Size limits: each frame PNG ≤ 250 KB @3x. Whole `whiteout Idle/Art/` ≤ 60 MB. Each `.blend` ≤ 20 MB.
- Texture memory resident in camp at @3x ≤ 150 MB. Agent A measures this.
- In-game check (Agent A): feet and bases sit on the node position (debug cross). Scale is consistent between chief, door and bear. Nothing is blurry at @3x. Silhouettes read at 50% zoom.
