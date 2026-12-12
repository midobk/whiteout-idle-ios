# DECISIONS (append-only, newest last; union-merged)

Choices made on the owner's behalf. B's suggestions appear as `PROPOSAL:` entries; A answers ACCEPTED or REJECTED with a reason.

Format:
### D-NNN (YYYY-MM-DD, A|B) Title
Why: 1-3 lines
Alternatives:
Revisit if:

### D-001 (2026-12-10, A) `ConsoleAnalyticsTracker` marked `nonisolated`
Why: under `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` the class was implicitly MainActor; deallocating it from the nonisolated test target crashed the test host deterministically (`pointer being freed was not allocated`), so VC-2 could not pass on the untouched game. The file's own doc comment already specified `nonisolated`; it has no shared mutable state except a DEBUG-only counter.
Alternatives: mark the test class `@MainActor` (hides the mismatch); skip the test (loses coverage).
Revisit if: the tracker gains shared mutable state (then make it an actor or lock it).

### D-002 (2026-12-10, A) Shared simulator is `WI-iPhone` = iPhone 17 Pro Max, iOS 26.3
Why: the device type requested in A0 exists; no substitution needed.
Alternatives: none.
Revisit if: the runtime is removed.

### D-003 (2026-12-10, A) Debug harness never rewrites the owner's device save
Why: `-startChapter` replays real purchases and would overwrite the owner's save on the iPhone, so like `-resetSave` it is simulator-only (refused on device with a `WI_HARNESS ... REFUSED` line). On device `-autoplay` also never pours money into pads, so a VC-4 run cannot spend the owner's progress. It still chops, sells and hunts, which is ordinary play.
Alternatives: a separate UserDefaults suite for DEBUG device runs (revisit after A3's `Economy(defaults:)` refactor).
Revisit if: the owner wants full autoplay progression on device. A3's injectable defaults make an isolated device save possible.

### D-004 (2026-12-10, A) Harness design choices
Why: `-timeScale N` runs N simulation substeps per frame (dt stays capped at 1/20 s, so collisions stay stable) and sets `scene.speed = N` so SKAction-timed impacts keep pace. Income attribution: `ipm_chief` = plank sales + bear bounties + meals; `ipm_auto` = lumber crew + hunter patrol; expedition rewards are excluded from both. The 60 s window is in game time. The telemetry line appends `fstep gt ts mode` after the required fields. `-startChapter N` advances until `frontierChapter == N` by replaying real pad, trial and expedition APIs. `-expedition 1` needs an unlocked, unrewarded run: the first one exists from `-startChapter 4`, since Ch3's OPEN FRONTIER unlocks it.
Alternatives: scaling dt directly (unstable collisions at 8x).
Revisit if: A4 calibration needs a different income split.

### D-005 (2026-12-10, A) `nonisolated deinit {}` on SpriteAnimator (XCTest host crash)
Why: with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` and an iOS 18 target, every main-actor class deinit goes through `swift_task_deinitOnExecutorMainActorBackDeploy`. Freeing such an object inside an XCTest method crashed the host (`malloc: pointer being freed was not allocated`; crash report frame `SpriteAnimator.__deallocating_deinit`). In-game deallocations (villagers, carry items) do not crash: long autoplay runs with heavy node churn were clean. SpriteAnimator has no teardown work, so its deinit opts out of the hop. This is the same root cause as D-001.
Alternatives: keep test objects alive forever (hides leaks); raise the deployment target to iOS 26 (product change).
Revisit if: a later Xcode fixes the back-deploy shim, or a class that needs isolated teardown has to be unit tested.

### D-006 (2026-12-10, A) A2 art-id mapping defaults
Why: these are the simplest ids from ASSET_SPEC §8 for each call site. Buildings use `bld_<role>_t<tier>` (the ice fishery shares the `supplies` role, so it maps to `bld_supplydepot_*` until A15 gives it `bld_icefishery_*`). Camp rocks use `prp_rock_s_a`, expedition rocks `prp_rock_l_a`. Still sprites use `<asset>_idle_fr_00`. HUD pills use `ico_*`. Carried and stacked items use `res_*`. SpriteAnimator is built and tested but only attached to actors in A15, per drop, when real frames can be checked on screen.
Alternatives: wiring animators into all actors now (untestable without art).
Revisit if: B's manifest uses different ids (A15 updates ArtSpec).


### D-007 (2026-12-10, A) A4 balance interpretations
Why:
- **Served meals stay "active" income.** A meal a hired server sells is now its own source (`servedMeal`, telemetry tag `sm`), but it still counts as `ipm_chief`, because the meat behind it is hunted by the chief. Measured: counting `sm` as automated makes the camp 84% automated the moment the core camp ends, against the 25% target. Only hands-free lumber and hunter patrol count as automated (D-004 unchanged). Offline earnings already follow the same rule.
- **"6 min of the current active income" means income under the A4 play assumption** (optimal play plus 4 Aurora Blessings per hour, i.e. x4/3). The targets cannot all hold otherwise. A Ch6+ chapter of 16 pads in 100-110 min averages 6.25-6.9 min per pad, so "no pad over 6 min" is only reachable at the low edge of the ±15% band. The model aims Ch6+ chapters at about 90-95 min (inside the band). It flattens base prices so pads cost roughly the same number of minutes within a chapter.
- **Calibration is measured with autoplay** at `-timeScale 4`, 80 s per chapter start (index n = start of Chapter n). Income inside a chapter is interpolated by spend toward the next chapter's start. Autoplay is a stand-in for "optimal play". A human will be slower early on, and the full-speed core run in A4's done-when checks that.
Alternatives: measure the 6-min rule against unboosted income (would force Ch6+ to about 72 min, outside the band); count served meals as automated (84% at the end of the core camp instead of 25%).
Revisit if: playtests or A8 analytics show real pad intervals differ by more than 30% from the model.

### D-008 (2026-12-10, A) Endless price tail follows income, checked against the owner's Ch57 save
Why: the first A4 tail (×1.5 per chapter after Ch12) would have priced the owner's iPhone save (Ch57, fstep 639) at about 3×10¹⁴ per pad against about 4.1×10⁹/min of automated income (device telemetry). That is about 70,000 min per pad. The tail is now `m12 · 1.065^(n−12) · (n/12)^3.85`: the late worker growth times a structural term that fades as the crew grows. It reproduces the measured ×1.42/×1.57 at Ch12→13 (model ×1.45). At Ch57 an average pad costs about 5.6 min of the device-measured income (`test_endlessTailStaysPlayableAtChapter57`). The owner's current Ch57 pad (OPEN FRONTIER, the finale) now costs 5.73×10¹⁰ against the 9.9×10¹⁰ they hold, so it is affordable and nothing is walled. Under the old 1.24/1.08 curve, Ch57 pads cost under a second of income. Under the new tuning they take minutes. This is the intended pacing, but it is a visible change to the owner's save.
Also: `WI_TELEMETRY money=` printed with `%d` (32 bits) and showed negative values above 2³¹. It now uses `%ld`. Game money was never affected.
Alternatives: keep the old prices for chapters past 12 (the late game stays trivially fast); revert A4 (fails every A4 target).
Revisit if: the owner prefers their late save to stay fast. A one-line flag can keep the legacy curve past a chapter, or a later prestige reset (VISION v1.1) can absorb it.

### D-009 (2026-12-11, A) Save vault: restore only a broken save, keep the purchase state out of it
- **What triggers a restore.** `SaveVault` restores a snapshot only when the live `arcade.money` / `arcade.step` are missing, aren't integers, or are out of range. A valid live save is never replaced, even by a newer snapshot. On the owner's iPhone save, the first A5 launch only adds snapshot files; it changes no keys.
- **Which keys are copied.** The vault snapshots every `arcade.*` key except `arcade.iap.*`. Purchase state comes from StoreKit (A13), never from a file the player can edit.
- **Rollback guard.** If the clock is behind the last save, offline credit is 0. The horn cooldown is re-anchored to the time it had left at the last save (at most 90 s), so a rollback can't shorten the cooldown or freeze it for the length of the rollback.
- **Forward jumps.** These use the existing 8 h cap (`Economy.offlineCapSeconds`). The 16 h VIP cap comes with the VIP entitlement in A12/A13, because no entitlement exists yet.
- **DEBUG harness.** `-resetSave` on the simulator also clears the vault, otherwise the next launch would restore the save it just reset. `-corruptSave 1` (simulator only, refused on device) is the fixture for testing the restore.
Alternatives: restore whenever a newer snapshot exists (this risks rolling back live progress); also snapshot into the iCloud key-value store (needs an entitlement and owner sign-off; v1.1).

### D-010 (2026-12-11, A) Art-drop-02 placement choices
- `bld_furnace` (the fire pit) is the CookStation itself. It shows the cold frame when empty and loops `lit` while anything cooks. B's `prp_cookstation` stove stands beside it (+112 pt) as the cooked-food pickup, with the cooked pile on its top and its `cook` loop synced to the fire.
- The buy pad switches to `prp_buypad_locked` when it is fully paid but still waiting on requirements, for example OPEN FRONTIER before the regional trial.
- Collision for B buildings comes from the manifest footprint: half width = W × 32 pt + 16, depth = D × 64 × sin 50° + 8, measured from the front-centre origin. Tiers t2/t3 reuse the t1 footprint until their rows ship.
- Code shadows are drawn only where ASSET_SPEC §5 says "none" (characters, enemies: `fx_shadow_blob`). Stations, buildings and trees keep their baked shadow only.
- Expedition decor (rocks, pines) keeps its legacy footprint until the P1 `exp_*` art ships, and uses B's art at the B aspect ratio and anchor.

### D-011 (2026-12-11, A) AudioDirector cue mapping (art-drop-04)
- Each `SoundCue` resolves to its §8.8 file first and its legacy WAV second; `chop`, `swing` and `bearHit` fall back to `tap.wav`. `_01.._03` variants are picked at random.
- The legacy `crackle` one-shot stays on `crackle.wav`. `amb_camp_loop.m4a` is a 30-90 s loop, so it plays only as the ambience: an AVAudioPlayer loop at 0.35 volume with a 1 s fade, dropping to 40% in the expedition until the P1 `amb_expedition_loop` ships.
- Repeats are throttled: pad tick 0.1 s; cash, chop and footstep 0.08 s; growl 1.5 s.
- The toggles read `settings.sound` and `settings.music` (default on). A6 adds the settings UI over these keys.

### D-012 (2026-12-12, A) Expedition art placement (art-drop-07)
- Layout obstacles keep their collision rectangles unchanged. B's props are chosen by type prefix and region (`ArtSpec.expeditionObstacleArt`). Unknown prefixes rotate through the region's three props by suffix letter.
- A wide footprint is drawn as `round(width / (1.6 × height))` copies. Each copy's solid body (about 0.53 of the cell) spans its share of the footprint, capped at 1.2× the 192-pt cell. The ground contact sits 8 pt inside the footprint's front edge.
- The gates keep the legacy post centres (trailhead ±72 pt, return gate ±60 pt), so the cell is scaled by 2 × centre / 0.432. The return gate comes out at 278 pt, close to the 288-pt spec; the trailhead comes out at 333 pt. Caption plates, labels and the secured pool stay.
- The cache uses the spec 128-pt cell. Pry progress drives `exp_cache_open_00..05`, and a secured cache shows `exp_cache_secured`.
- Biome decorations reuse the region props at 0.6× the cell. Footprint decals and frostwood pines keep their existing visuals.
