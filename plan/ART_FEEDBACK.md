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
