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
