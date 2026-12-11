# Agent B handoff

Use Python 3.12 with Pillow ≥ 13 for the art pipeline. The validator uses
`Image.get_flattened_data()` when measuring the saved anchor renders.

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
- Agent A's iPhone 14 check of anchors, scale, sharpness, and silhouettes was pending at this handoff. The verdict and revised gate are recorded below.

## art-drop-00b · 2026-12-10

- Applied Agent A's two `CHANGES` for `aef4c1a` from systems commit `a28542f`.
- The 28 chief frames use vertical pixel offsets to align the opaque soles. At @3x, 27 are 61 px from the bottom and one is 60 px. At @2x, 26 are 41 px and two are 40 px. Walk front frame 05 uses the permitted tolerance to keep its @2x clipping guard. All @2x frames match the Lanczos downsamples of the revised @3x PNGs. Re-export the chief with `--anchor-soles`.
- The cabin's taller framed entrance gives a 332 px visible door opening along the centre column at @3x, above the 330 px requirement. The opaque base measured 97 px above the cell bottom before and after the revision using the same measurement.
- Inspected the revised cabin and all chief poses. The self-test and catalog validator passed for all 58 PNGs. The largest @3x file is 212,357 bytes.
- **PASS.** Agent A recorded acceptance of exact pilot commit `7efa647` in systems commit `f004d15`. The iPhone 14 loaded all 28 chief frames and the hall texture, showed the boots within 1 pt of the debug cross, and ran at 60 fps with zero crash markers. The measured door opening was 332 px @3x. B4 may proceed.

## art-drop-01 · 2026-12-11

- Added chief swing, the lumberjack's idle, walk and chop, villager A's shiver, walk and cheer, and the bear's idle, walk, attack and front-only death. Four final manifest rows cover 154 frames. Chief swing, lumberjack chop and bear attack use impact frame 03.
- The three humans use the same ten-bone humanoid rig. Use the manifest's `fr` and `bk` sequences with horizontal mirroring for left-facing. Bear death has only `fr`; mirror it for left-facing if needed.
- The validator and its self-test passed for 310 catalog PNGs. Inspected the sequences and verified distinct frames plus the 07-to-00 transition in all eight walk GIFs under `reference/previews/`. Preserve `--anchor-soles` when re-exporting these actors.
- The new actor outlines are camera-visible and let lighting rays reach the fur and coats. The two chief pilot loops retain the exact textures accepted in `art-drop-00b`.
- Next: B5 camp art. Agent A can check the bear's relative scale, the characters at 50% zoom, and runtime memory using this tag.

## art-drop-02 · 2026-12-11

- Added 28 final P0 manifest rows and 38 imagesets for the camp buildings, stations, decals, trees, rocks, six carry items, two effects, and `gnd_camp`. Building and station footprint dimensions are in the manifest.
- The eight furnace and four cookstation animation frames are distinct. Both station sequences are in `prp_camp`, including the `bld_furnace` variants. Resource sprites are in `res_items`.
- Checked the taller mill, lodge, and kitchen entrances at the shared game scale. Their modelled openings are about 2.5 m. Inspected the periodic snow tile across all seams in `reference/previews/gnd_camp_3x3.png`.
- Validator self-test and catalog validation passed for 385 PNGs. Largest @3x PNG: 229,371 bytes. Next: B6 interface, icons, and AppIcon.

## art-drop-03 · 2026-12-11

- Added 10 interface sprites and eight Blender icons in the `ui` atlas. Nine-slice insets are in the manifest. Every Blender icon fits within the 88% safe area.
- Inspected the interface and both 1024 px AppIcon concepts at full size and in their 60 px previews under `store/icon_concepts/`. Chose the default chief concept. The catalog includes opaque RGB light, dark, and grayscale-on-black tinted variants.
- Validator self-test and catalog validation passed. Next: B7 camp audio.

## art-drop-04 · 2026-12-11

- Added all 16 P0 effects and the camp ambience. The effects are original synthesis, mono PCM16 at 44.1 kHz, with measured −3.000 dBFS peaks and the authored 5 ms fade-outs.
- `amb_camp_loop.m4a` is stereo 44.1 kHz AAC at 159,916 bps, with an exact 48-second timeline (2,116,800 samples per channel) and a measured −22.00 LUFS. The measured seam step is within the variation of adjacent decoded samples.
- The lossless `reference/previews/amb_camp_loop_3x.flac` contains three PCM-identical passes of the decoded loop. FFplay completed its 144-second playback. The preview is outside the app target.
- Validator self-test and full validation with the LaCie ffprobe passed. Original synthesis is recorded in `LICENSES.md`. Next: B8 P1 characters.

## art-drop-05 · 2026-12-11

- Added final hunter, server, runner, brown-coated villager, and storm bear atlases. The 170 frames use the existing rig scales and the manifest's action rates and directions. Hunter and storm bear attacks use impact frame 03. The storm bear's six death frames are front-only.
- Inspected the five sequences, including the hunter's impact pose, runner's tray, and storm bear's ice crest. The ten walk direction loops passed the frame 07-to-00 check.
- Validator self-test and catalog validation passed for 764 PNGs. Reduced render color noise in the new pairs to reserve space for the remaining drops. The 170 @3x alpha channels are exact against the aligned source; no visible RGB channel changed by more than 5 levels. Shipped art totals 37,875,899 bytes.
- To re-export use `--anchor-soles` and the manifest's PNG pair target. Next: B9 P1 buildings.

## art-drop-06 · 2026-12-11

- Added 22 building sprites across eight three-tier families and two beacon states. The largest measured model dimensions were 4.574 m wide, 3.042 m deep, and 3.75 m high. Inspected every three-tier comparison and both beacon states at the shared scale.
- The beacon aura has eight distinct RGBA frames at 10 fps. Its manifest action is glow.
- All 23 rows are final and add 30 imagesets. Validator self-test and catalog validation passed for 824 PNGs. Shipped art totals 47,993,693 bytes. New PNG pairs use the export size target to limit color and low-opacity shadow noise.
- Next is B10 expedition scenery and caches.

## art-drop-07 · 2026-12-11

- Added both expedition gates, locked and secured cache sprites, and six one-shot cache opening frames at 12 fps. All six frames are distinct, from lid closed through coins revealed.
- Added seamless 1024 px ground tiles and three obstacles each for Frostwood, Icefall, Aurora, Ridge, Crown and Polar Night. Verified both wrap edges on every tile. Inspected each obstacle against its terrain and reviewed the gates and all cache poses.
- All 29 manifest rows are final and add 34 imagesets. Validator self-test and full catalog and audio validation passed for 886 PNGs. Total shipped art is 53,038,403 bytes.
- Next is B11 interface, effects, portraits, shop-card art and font.

## art-drop-08 · 2026-12-11

- Added five UI panels, 13 icons, six story portraits, five shop cards and seven effect rows including hit and level-up sequences. The display font is Lilita One Regular and its SIL Open Font License accompanies the TTF.
- Visually inspected the panels, effects, icons, portraits and cards. The icons fit the 88% safe area and the portraits fit inside the 220 pt circle. The hit and level-up sequences have 14 distinct frames and use the specified catalog filenames.
- All 36 manifest rows are final and add 48 imagesets. Validator self-test and catalog validation passed for 982 PNGs. Total shipped art is 55,547,507 bytes.
- Next is B12 expedition ambience, music and remaining sound effects.

## art-drop-09 · 2026-12-11

- Added 15 original effects and two original stingers. All 17 are mono PCM16 at 44.1 kHz with the measured −3 dBFS peak, the authored 5 ms fade-out and at most 0.28 ms of leading silence.
- The original 48-second expedition ambience measures −22.00 LUFS. The 50-second camp theme and 48-second expedition theme measure −18.01 and −18.00 LUFS respectively. All three stereo AAC loops are at 44.1 kHz and about 160 kbps. The container timelines are sample-exact and the decoded joins fall within adjacent audio variation.
- The full validator and its self-test passed with the LaCie ffprobe. Shipped art totals 59,488,225 bytes against the 60,000,000 byte limit.
- B13 starts when Agent A records screenshots ready in ART_FEEDBACK and provides the five raw captures.
