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
