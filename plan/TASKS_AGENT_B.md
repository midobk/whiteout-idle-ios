# TASKS: Agent B (art and audio, Windows + Blender, branch `feature/art`)

Read `AUTOPILOT_RULES.md` and `ASSET_SPEC.md` before you start. ASSET_SPEC is the contract: file names, sizes, anchors, frame counts and camera are not open to interpretation.

**Paths you may write:**
- `whiteout Idle/Art/**`
- `art-src/**`
- Append-only: `plan/CHANGELOG_AGENTS.md`, `plan/DECISIONS.md`, `plan/OWNER_REQUESTS.md`

You never touch Swift code, the `.xcodeproj`, `Info.plist`, or any other path.

Sizes (agent effort): **S** ≤ 3 h, **M** ≤ 1 day, **L** 2-4 days.

**A task is done when all four hold:**
1. Its check holds.
2. `python art-src/scripts/wi_validate.py` exits 0.
3. Changes are committed and pushed.
4. `art-src/HANDOFF.md` is updated.

### B0. Setup (S)
**Steps:**
1. `git config core.autocrlf false`
2. Clone `origin`. Wait until `origin/main` contains `plan/ASSET_SPEC.md`: Agent A pushes it in task A0. Poll `git fetch` every 15 min, for at most 4 h, then log an owner request.
3. `git checkout -b feature/art origin/main`
4. Install Blender **4.5 LTS**, Python 3.12 with Pillow and numpy, and ffmpeg.
5. Create the skeleton from ASSET_SPEC §1:
   - every group folder with its `Contents.json`
   - `whiteout Idle/Art/Audio/.gitkeep`
   - `art-src/{blender,scripts,reference,store,renders}`
   - `art-src/manifest.csv` with the header row
   - `art-src/HANDOFF.md`
   - `art-src/LICENSES.md`
6. Commit and push.

**Done when:** `feature/art` is on origin with the skeleton, and HANDOFF.md records the Blender, Python and ffmpeg versions.

### B1. Blender scene template and pipeline scripts (M)
**Build:**
- `art-src/blender/wi_template.blend`, containing:
  - collections CAMERA_RIG, LIGHT_RIG, SHADOW_CATCHER, ASSET (root empty `ASSET_ROOT`), REF
  - REF holds a 1.9 m chief silhouette and a 1 m grid. Hide it at render time.
  - every value from ASSET_SPEC §3, exactly
  - a palette material library (one material per §4 hex) and the outline material
- `art-src/scripts/wi_render.py`. Command line: `blender -b <model.blend> -P wi_render.py -- --id chr_chief --category character --anims idle:6,walk:8,swing:6 --dirs fr,bk`. It:
  - appends the rig from the template
  - sets `ortho_scale`, shift and resolution from the category table (ASSET_SPEC §5)
  - toggles the shadow catcher
  - rotates `ASSET_ROOT` for each direction
  - samples action frames
  - writes @3x PNGs to `art-src/renders/<id>/`
- `art-src/scripts/wi_export.py`: makes the @2x files with Lanczos, writes imagesets, spriteatlases and Contents.json exactly as in ASSET_SPEC §6, into the right group folder, and upserts the `manifest.csv` row.
- `art-src/scripts/wi_validate.py` (Pillow only). It checks every rule in ASSET_SPEC §2 and §9:
  - naming regex, @2x/@3x pairs, exact dimensions
  - RGBA and sRGB, empty frames, the clipping guard
  - frame counts against the manifest
  - JSON validity and that referenced files exist
  - audio format via `ffprobe`
  - size budgets
  - it exits non-zero on any failure
  - `--selftest` mode

**Anchor test:** render a 0.2 m red cube with a 1-pixel marker at the origin, for every category. The marker must land at pixel `(W·0.5, H·(1−anchorY))` ±1 px. Save the results to `art-src/reference/anchor_tests/`.

**Done when:** `wi_validate.py --selftest` passes, the anchor tests pass for all categories, and everything is committed.

### B2. Style board (S)
Model work-in-progress versions of the chief, the cabin (`bld_townhall_t1`) and one pine. Render them together on a `gnd_camp` draft at game scale with the rig. Add a palette swatch row.

**Output:** `art-src/reference/style_board.png` at 2048×1024. It is the visual reference every later asset must match.

**Done when:** the board is committed and the matching DECISIONS entry ("style locked") is written.

### B3. PILOT: one building and one animated character (M), then wait
**Deliverables:**
- `bld_townhall_t1`: static, baked shadow, 384×384 pt cell.
- `chr_chief`: `idle` 6 frames and `walk` 8 frames, dirs fr and bk (28 frames).

Export into `Art.xcassets`, update the manifest (`status=pilot`), validate, commit, then `git tag art-drop-00 && git push --tags`.

**Wait.** Do not render or export bulk assets until `plan/ART_FEEDBACK.md` on `origin/feature/systems` says `art-drop-00: PASS`. Agent A checks in-game anchors, scale and sharpness on the iPhone 14.
- While waiting, model and rig P0 assets (no export). Fetch every 30 min.
- If the verdict is CHANGES, apply the exact numbers given and re-tag `art-drop-00b`.

**Done when:** the PASS verdict is recorded in HANDOFF.md.

### B4. P0 characters (L)
**Deliverables:**
- `chr_chief`: add `swing`.
- `chr_lumberjack`, `chr_villager_a`.
- `enm_bear`, including `die` (fr only).

Frame counts, fps and impact frames come from ASSET_SPEC §8.1. Use one shared humanoid rig for all humans. Keep loops seamless (check frame 07 → 00 in a GIF preview at `art-src/reference/previews/`).

**Done when:** validated, manifest rows are `final`, and `art-drop-01` is pushed.

### B5. P0 camp set (L)
**Deliverables:**
- `bld_furnace_cold` and `bld_furnace_lit_00..07`
- `bld_lumbermill_t1`, `bld_hunterlodge_t1`, `bld_cookhouse_t1`
- `prp_cookstation_*`, `prp_counter_t1/t2`, `prp_sellpad`, `prp_buypad_active/locked`
- `prp_pine_a/b/c`, `prp_pine_stump`, `prp_rock_s_a/b`, `prp_rock_l_a`
- every P0 `res_*` item
- `fx_shadow_blob`, `fx_smoke_puff`
- `gnd_camp`, 1024 px seamless. Check it with a 3×3 tiled preview in `art-src/reference/previews/`.

Put footprint W×D (in meters) in the manifest `notes` column for every building and station.

**Done when:** validated and `art-drop-02` is pushed.

### B6. P0 UI and app icon (M)
**Deliverables:**
- `ui_panel_9`, `ui_pill_9`, `ui_btn_primary_9`, `ui_btn_secondary_9`, `ui_btn_ad_9`, `ui_btn_close`
- `ui_joystick_base/knob`, `ui_arrow_objective`, `ui_hand_hint`
- the 8 P0 `ico_*` icons
- App icon:
  - 2 concepts in `art-src/store/icon_concepts/` (chief bust; bear head). Also include a 60 px downscale preview of each, to check readability.
  - The final `AppIcon.appiconset` (light, dark, tinted) uses the chief concept unless the DECISIONS log says otherwise.

**Done when:** validated (light icon has no alpha channel) and `art-drop-03` is pushed.

### B7. P0 audio (M)
**Deliverables:** every P0 row in ASSET_SPEC §8.8, in the specified format and loudness. Make a seamless-loop check of `amb_camp_loop` by playing it 3× concatenated in a preview file kept outside the target. Log every CC0 source in LICENSES.md.

**Done when:** `ffprobe` checks in the validator pass and `art-drop-04` is pushed.

### B8. P1 characters (L)
**Deliverables:** `chr_hunter`, `chr_server`, `chr_runner`, `chr_villager_b`, `enm_bear_storm`.

**Done when:** `art-drop-05` is pushed.

### B9. P1 buildings (L)
**Deliverables:**
- t2 and t3 for townhall, lumbermill, hunterlodge and cookhouse. Each tier must be visibly bigger or richer (extra wing, chimney, banners) inside the same footprint limits.
- `bld_supplydepot`, `bld_crewbunk`, `bld_armory`, `bld_icefishery`, each t1-t3.
- `bld_beacon_off/on` and `fx_beacon_glow`.

**Done when:** `art-drop-06` is pushed.

### B10. P1 expedition and regions (L)
**Deliverables:**
- `exp_trailhead`, `exp_returngate`, `exp_cache_locked/open/secured`.
- 6 region ground tiles.
- 18 region obstacles (3 per region, names from ASSET_SPEC §8.4).

Each region must read differently at a glance. Use the M3 plan §6.2 visual language: Frostwood pines and lanterns, Icefall blue ice, Aurora crystals and flags, Ridge dead pines and snow walls, Crown pale ice arches, Polar Night navy rock and lantern pools.

**Done when:** `art-drop-07` is pushed.

### B11. P1 UI, FX, portraits, IAP art, font (M)
**Deliverables:**
- the remaining P1 `ui_*` and `ico_*` assets
- `fx_hit`, `fx_woodchip`, `fx_snowpuff`, `fx_levelup`
- 6 portraits: Maren (old woman cook, headscarf, warm), Tuk (stocky hunter, fur hood, scar), Sela (young cartographer, goggles, map case)
- 5 `iap_*` cards
- Lilita One TTF and `OFL.txt` (from Google Fonts, OFL license logged)

**Done when:** `art-drop-08` is pushed.

### B12. P1 audio (M)
**Deliverables:** every remaining SFX, `amb_expedition_loop`, `mus_camp_loop`, `mus_expedition_loop`, and both stingers. Music may be original (any DAW, or Python synthesis) or CC0. Never use anything that requires attribution or a paid license.

**Done when:** `art-drop-09` is pushed.

### B13. Store screenshots (M), starts when ART_FEEDBACK.md says "screenshots ready"
**Deliverables:** 5 frames in `art-src/store/screenshots/` built from `marketing/raw/` (read-only for you) using the ASSET_SPEC §8.7 layout and the captions from `plan/STORE_LISTING.md`. 1320×2868, RGB, no alpha.

**Done when:** validated and `art-drop-10` is pushed.

### B14. Polish loop (ongoing)
Apply every CHANGES verdict from ART_FEEDBACK.md first. Then do P2 assets in ASSET_SPEC order. Re-export only the ids that changed.

---

## Handoff procedure (every drop)
1. Render, then run `python art-src/scripts/wi_export.py --id <id>` for each asset.
2. Run `python art-src/scripts/wi_validate.py`. Fix until it exits 0. Never hand off a failing drop.
3. Update `art-src/manifest.csv`. Each row's `status` and `drop` must be correct, and `replaces` must be filled.
4. Append to `art-src/HANDOFF.md`:
   - `## art-drop-NN (date)`
   - ids added or changed
   - known issues
   - anything A must do in code (for example "bear die anim has no bk; mirror fr")
5. Commit with message `Bnn: art-drop-NN <summary>`. Push `feature/art`.
6. Run `git tag art-drop-NN && git push origin art-drop-NN`.
7. Sync regularly: `git fetch && git merge origin/main`. This brings in plan updates; there can be no conflicts on your paths. Read the latest `plan/ART_FEEDBACK.md` from `origin/feature/systems` with `git show origin/feature/systems:plan/ART_FEEDBACK.md`. A CHANGES verdict for an earlier drop takes priority over new work.
