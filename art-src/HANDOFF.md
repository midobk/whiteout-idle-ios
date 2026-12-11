# Agent B handoff

## B0 · 2026-12-10

- Starting point `2c30a07772b3765379cfd643f2b14abf5ba99886`, branch `feature/art`, with `core.autocrlf=false`.
- Verified portable Blender 4.5.17 LTS, Astral CPython 3.12.12, Pillow 13.0.0, numpy 2.5.5, ffmpeg and ffprobe 9.1 essentials. Tools, caches, and temporary files are on H:.
- Catalog groups, authoring directories, licenses log, and empty manifest are ready. The AppIcon set is scheduled for B6.
- Next: B1 shared scene, render and export commands, full validation, and anchor renders.

## B1 · 2026-12-10

- Blender template includes the orthographic camera, Cycles lighting, shadow catcher, scale references, and spec palette. `wi_render.py` appends the rig, `wi_export.py` writes the catalog and manifest, and `wi_validate.py` checks both.
- The validator self-test and the full validator passed. All 15 rendered category markers are within one pixel of the spec anchors. Renders are in `reference/anchor_tests/`.
- Next: B2 style board for the chief, Grand Cabin, and pine.

## B2 · 2026-12-10

- **Style locked.** Faceted models, navy outlines, cedar walls with a red standing-seam roof, red chief parka, tiered evergreen boughs, and warm window light against blue snow. `reference/style_board.png` shows the chief, Grand Cabin, and pine on a draft camp surface at a common game scale.
- Inspected the 2048 × 1024 sRGB board. The model helper corrects evaluated shell normals so the outline remains at the silhouette. The initial preview showed the ink layer covering the chief and tree.
- Next: B3 Grand Cabin and chief idle/walk pilot. The camp surface and pine remain reference models.

## art-drop-00 · 2026-12-10

- `bld_townhall_t1` is a static 384 × 384 pt cell in the `bld_camp` atlas, with a baked shadow and a 3.55 W × 2.56 D m footprint. Its anchor is (0.50, 0.08).
- `chr_chief` uses a 128 × 128 pt cell and anchor (0.50, 0.16). The `chr_chief` atlas contains six idle frames at 8 fps and eight walk frames at 12 fps for each of `fr` and `bk`. Use X mirroring for left-facing.
- Each direction and action has distinct frames. The walk was adjusted after inspection to keep the leading boot inside the clipping guard. Export tapers the catcher shadow near the cell edges and reduces RGB precision when necessary to meet the frame budget while preserving alpha.
- Both manifest rows are `pilot`. The validator and its self-test passed. The largest @3x PNG is the cabin at 211,739 bytes.
- Agent A's iPhone 14 check of anchors, scale, sharpness, and silhouettes is pending. The next render or export batch requires `art-drop-00: PASS` in `plan/ART_FEEDBACK.md` on `origin/feature/systems`.
