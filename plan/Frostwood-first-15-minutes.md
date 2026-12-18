# Frostwood · The first 15 minutes

**Progress check and optimization plan · 15 December 2026 · 3D iOS build (`.worktrees/reimagine`)**

The opening minute already works: one line from Maren, a marked pine, a full pack that sells itself and a fire that costs two packs. The first five minutes then pile on extra menus and an ad prompt before the core loop has settled. Minutes 7–15 add bigger prices and no new verbs. This plan keeps the economy and the art. It reorders what the player sees and when, and adds one new beat roughly every three minutes using systems that already exist.

All timings below come from a rate model built on the game's own constants and walking distances, not from recorded play. Phase 0 replaces them with measured numbers before anything else changes.

---

## 1. Where Frostwood stands

| Area | State |
| --- | --- |
| Game | The 3D RealityKit rebuild under `whiteout Idle/Reimagine/` (about 18,700 lines) on `feature/reimagine`. Opening loop, fire, hunt with dodge, cookhouse, workers, camp expansion, endless frontier chapters, expedition (3 caches, 2 guards), Sela's sled, Oren's trail, mill receipt, Bear Horn rewarded ads (Google Mobile Ads + UMP on test IDs), Brass Horn restore, village systems (requests, festivals, dogs, workshop with snowmobile freight, Wildlands exploration), Legacy retire (+25% income per run), pinch/orbit camera, backpack sell/store. |
| Verification | Five simulator UI tests passed on Dec 14. Navigation and economy checks run from `tools/`. A signed Release build was installed on the iPhone 14 on Dec 14. Frame pacing, the camera gestures, audio balance and long sessions still need device testing. |
| **Risk: nothing is committed** | `git status` in the worktree shows the whole `Reimagine/` folder, the tests, `tools/`, `Configuration/`, the privacy manifest and the icon as untracked. The last commit is still the July 2D snapshot (`d8bc76e`). One bad `git clean` or a disk issue loses the game. Commit and push before the next code change. |
| **Risk: signing** | `RELEASE.md` says the development profile expires **Dec 18, 06:52 UTC**. After that the build on the iPhone stops launching until it is re-signed. |
| Release blockers | Apple Developer Program enrollment, App Store Connect record, real AdMob app and rewarded unit IDs, UMP messages, public privacy and support pages, store screenshots from real play. All are listed in `RELEASE.md`. |
| Docs out of date | `VISION.md` still describes "Polar Chief", 5 IAPs, 6 rewarded placements and interstitials. The build ships as Frostwood with one rewarded placement (the horn) and Brass Horn restore only. `AUTOPILOT_RULES.md` and both `TASKS_*` files refer to `feature/systems` / `feature/art` branches that don't exist. |

---

## 2. The first 15 minutes today

Two players are modeled. The **patient** player follows the main button and never taps Power chop, like the debug autopilot. The **engaged** player taps Power chop whenever it appears and dodges. Each step adds 15–35 s for walking to the pad, funding it and reading the line.

| Build | Price | Patient | Engaged | What the player gets |
| --- | ---: | ---: | ---: | --- |
| Fire pit | $25 | 1:00 | 0:50 | Warmth. Sela leaves on a 20-min sled trip. |
| Hunt bears | $60 | 2:20 | 1:45 | North gate, first fight, dodge. **Bear Horn "Ad +1" button appears.** |
| Cookhouse | $100 | 4:20 | 3:05 | Cook, carry, serve the queue. |
| Lumberjack (Oren) | $150 | 6:50 | 4:50 | First automation, cash pile at the market. |
| Expand camp | $220 | 8:50 | 6:30 | Pack 8→12, second bear. |
| Lumberjack 2 | $300 | 11:35 | 8:30 | More of the same. |
| Bigger pack | $420 | 14:15 | 10:40 | Pack 12→20, +12% walk speed. |
| Grand Cabin | $600 | 18:00 | 13:20 | Meals pay double. |
| Hire server | $800 | 21:45 | 16:55 | Maren takes the counter. |

Sela's sled returns about 21 minutes in. The first full expedition opens at build 41, hours later.

### Measured on Dec 16 (simulator autoplay, `-testCamp -newCamp -bot 1 -pace`)

The autoplay is the patient player: it never taps Power chop and dodges on the first charges. Times are play time from a fresh camp.

| Build | Price | Run 1 | Run 2 | Earning while saving for it (run 2) |
| --- | ---: | ---: | ---: | ---: |
| Fire pit | $25 | 0:37 | 0:37 | about $50/min |
| Hunt bears | $60 | 1:45 | 1:46 | $55/min |
| Cookhouse | $100 | 3:55 | 3:56 | $48/min |
| Lumberjack (Oren) | $150 | 6:29 | 6:30 | $53/min |
| Expand camp | $220 | 11:05 | 9:22 | $80/min |
| Lumberjack 2 | $300 | 16:56 | 13:00 | $80/min |
| Bigger pack | $420 | not reached | 16:05 | $135/min |
| Grand Cabin | $600 | not reached | 20:50 | $129/min |

- **Run 1** was the old build without 2.3, and the autoplay never walked over the cash piles. From Oren on it earned the same $52/min as before him: his money sat at the market. A player who misses the piles gets that game, which is why Oren's first line now points at them.
- **Run 2** had Phases 1–3 and an autoplay that collects any pile over $40. Until Oren, both runs match to the second, so the opening is stable. Every reveal showed except the cookhouse's, which another line overwrote. Lines now queue instead.
- The sharper axe (2.3) changed nothing visible for the autoplay: it earned $135/min before Bigger pack and $129/min after. The Chief spends that stretch cooking and serving, not chopping.
- **2.4 applied:** Lumberjack 2 $275, Bigger pack $380, Grand Cabin $550. At run 2's rates that saves about a minute, so the patient Cabin lands near 19:50, not 15:00.

**Run 3, the engaged player** (`-bot power`, taps every Power chop, new prices):

| Build | Price | Run 3 | Earning while saving for it |
| --- | ---: | ---: | ---: |
| Fire pit | $25 | 0:23 | |
| Hunt bears | $60 | 1:03 | $90/min |
| Cookhouse | $100 | 2:32 | $67/min |
| Lumberjack (Oren) | $150 | 4:52 | $64/min |
| Expand camp | $220 | 7:43 | $77/min |
| Lumberjack 2 | $275 | 11:11 | $79/min |
| Bigger pack | $380 | 14:04 | $132/min |
| Grand Cabin | $550 | 18:21 | $128/min |

- Power chop saves 1:38 before Oren, then nothing: from Oren on, both players earn the same, because the cooking and serving loop sets the pace.
- **Expand camp and Bigger pack don't raise income.** Earning is $77/min before Expand and $79/min after, then $132/min before Bigger pack and $128/min after. Together they cost $600, about 7 minutes of play that buys no speed. Each lumberjack does raise it.
- Gap to target: the engaged Cabin is about 6 minutes late (18:21 against 12:00) and the patient one about 5 (19:50 against 15:00). Price cuts alone close it only if Expand and Bigger pack become nearly free. The alternative is to make them pay: more customers or seats with Expand, and lumberjacks carrying more with Bigger pack. **Decided Dec 16: make them pay** (Run 4).

**Run 4, make them pay** (`-bot power`). Customers were never the limit: the line stays full. Meat is: the Chief brings one bear a trip, about 3.6 meals a minute. So:

- **Expand camp** now puts Tuk to work. Every 18 s he hunts a bear near the gate, always leaving one for the Chief, pays half a bounty and puts one meat in the larder.
- **Bigger pack** now also gives every lumberjack +4 planks a trip (4 → 8), on top of the Chief's bigger pack.

| Build | Run 3 | Run 4 |
| --- | ---: | ---: |
| Lumberjack (Oren) | 4:52 | 4:54 |
| Expand camp | 7:43 | 7:45 |
| Lumberjack 2 | 11:11 | 10:38 |
| Bigger pack | 14:04 | 13:44 |
| Grand Cabin | 18:21 | 16:50 |
| Hire server | 23:03 | 20:32 |
| Hire cook (was runner) | not reached | 25:24 |

- Earning while saving for the Cabin rose from $128/min to $177/min. The Cabin is still about 5 minutes late for the engaged player.
- Tuk made only 12 kills in 17 minutes. His rule (only near the gate, only when another bear is left) is too strict. **Next tuning knob.**

### What already works

- **A clean start.** One instruction, a gold marker on the next pine, a main button that says what to do, and a fire two packs away (`RKGame.swift:373`, `:1134`).
- **The hire.** Oren's lumberjack earns about $50 a minute while the player watches, roughly three-quarters of what the Chief earns by hand. It is the strongest moment in the session.
- **A visible chapter counter.** "Frostwood · 4/10" tells the player the ladder has an end in sight.

### What hurts

1. **A five-tab menu with a "!" badge from the first second.** The village button shows "!" whenever the player has no dogs, which is every new save (`RKGame.swift:1275`). It opens Requests, Dogs, Workshop, Explore and Legacy (`Village.swift:100`). Tapping the cash label also opens Legacy, a prestige system that is hours away. None of these are gated by camp progress.
2. **An ad prompt about two minutes in.** The horn unlocks with the hunt itself (`ArcadeState.swift:1281`). Tuk then says "The Bear Horn is ready. Watch an ad to call bears." (`RKRewards.swift:72`), and an "Ad +1" key sits next to the main button from then on. The retention plan called for one free call a day and "No ad in the tutorial". The current build has no free call.
3. **Power chop roughly doubles early income, and only the Settings help text explains it** (`RKGameHUD.swift:812`). A player who never taps it plays a game about half as fast. The button changes label mid-trip, so many players will miss it.
4. **Hunting before there's a stove.** With hunting open and no cookhouse, the main button offers another hunt whenever a bear roams and less than 9 meat is stored (`RKGameJobs.swift:93`). The objective reads "Hunt bears or sell planks". A hunt pays $6 for about 20 s of walking and fighting, under $20 a minute. Chopping pays about $66. Following the button delays the cookhouse.
5. **The first idle number undersells idle.** Oren's first delivery line ends "Away income is $42/h" (`RKRewards.swift:91`), seconds after he made $8 in about 10 s. Offline income is 0.35 plank values per lumberjack per minute (`ArcadeState.swift:1236`), about 1.4% of the online rate. The overnight total is tuned to cover the next build, but the hourly figure invites the comparison.
6. **The 7–15 minute sag.** After the cookhouse the next five builds add no new verb, and each costs 1.36–1.47× the previous one (`ArcadeState.swift:347`). For a player who doesn't power chop, chopping time dominates each trip, so Expand and Bigger Pack raise hand income by only about 5–10% (`carryCapacity`, `ArcadeState.swift:1514`). The village systems that could fill this gap were all shown at minute zero and have already lost their surprise.
7. **No reminder when the sled comes home.** The 3D build schedules no local notifications. The 20-minute sled is a good return hook, but nothing tells a player who left at minute 8 that it's ready.

---

## 3. Target shape

- A build or a reward every 60–90 seconds.
- A new verb, person or place at least every three minutes through minute 15.
- First automation by minute 5 for most players.
- No ad offer before the player has used the free version of the same feature.
- Every menu arrives as the payoff of a build, with one tab at a time.
- Every session ends with a visible timer and something specific waiting.

| Minute | Beat | Source |
| --- | --- | --- |
| 0:00–0:50 | Chop, sell, light the fire. Maren teaches Power chop at the first tree. | Existing. New Power chop prompt. |
| ~1:00 | Maren pins the first request ("Cut 6 planks"). It finishes on the next pack and pays $5. The village button appears with only **Requests**. | Camp board, gated. |
| ~2:00 | North gate opens. First fight, dodge taught on the first charge. No horn yet. | Existing. Horn moved. |
| ~3:30 | Cookhouse: cook, carry, serve. Villagers cheer. | Existing. |
| ~5:00 | Oren is hired. The camera follows his first delivery. Walk over the cash. | Existing. Line reworded. |
| ~6:30 | Expand camp: a second bear, plus a fourth pine (new). **Dogs** opens: Sela's map leads to a short Explore run and the first rescued dog (+1 pack). | Wildlands and dogs, gated. |
| ~8:30 | Second lumberjack. Tuk offers the **first Bear Horn call free**. Three marked hunts at double bounty. | Horn, re-staged. |
| ~10:30 | Bigger pack and sharper axe. **Workshop** opens with the offcuts both lumberjacks have left. | Workshop, gated. Chop speed buff. |
| ~13:00 | Grand Cabin: meals pay double. The festival flags go up. | Existing. |
| Exit | The sled timer, Oren's overnight estimate shown in terms of the next build, and an optional reminder. | Notification after the first sled claim. |

---

## 4. Changes, in order

### Phase 0 · Measure (about half a day)

1. **Log a real pace curve.** `-pace` already writes a line to `Documents/rk_pace.txt` every 5 s. Add one line per completed build with elapsed seconds. Run `-testCamp -newCamp -bot 1 -pace` for 25 minutes on the simulator to get the patient curve. Then play a fresh test camp by hand with Power chop for the engaged curve.
2. **Count first-session events locally.** Fire lit, first sale, first Power chop, first hunt, first dodge, knockout, cookhouse, first meal served, hire, first delivery, village opened (and which tab), horn sheet opened, ad watched, app backgrounded (with step and elapsed time). Keep the counters on the device for playtests and add no SDK.
3. **Watch five to ten fresh players** with screen recording and no coaching, as the marketing plan proposes. Note where they hesitate, whether they find Power chop, and what they open first.

Done when: a measured time-to-build table replaces section 2, and the event counters show a first-session funnel.

### Phase 1 · The first five minutes (1–2 days)

| # | Change | Where | Save note |
| --- | --- | --- | --- |
| 1.1 | **Gate the village.** Hide the village button until the fire. Reveal tabs one at a time: Requests at fire, Dogs at expand, Workshop at second lumberjack or bigger pack, Explore with Dogs, Legacy once a retire is within reach (frontier chapter 1 done). Show "!" only for a newly opened tab. Stop the cash label from opening Legacy until then. | `Village.swift` (`VillageJournal.tabs`), `RKGame.refreshHud` badge, `RKGameHUD` top bar | Any save that already has dogs, board progress or workshop stock sees its tabs. Gate on `eco.step` or existing progress, whichever is first. |
| 1.2 | **Move the horn.** Unlock it after the cookhouse and one Chief hunt, as the retention plan specified, not at `isBuilt("hunt")`. Make the first call free, then one free call a day, then ads. Tuk's line becomes "The Bear Horn is ready. The first call's on me." | `ArcadeState.hornUnlocked`, `RKRewards.refresh`, horn sheet | Saves that already unlocked the horn keep it. Grant the free call once to everyone. |
| 1.3 | **Teach Power chop once.** On the first tree of a new camp, pulse the button and show "Tap Power chop to fell it in one swing." Repeat once if the first three trees are chopped normally, then never again. | `RKGameJobs.suggestedWork`, `say` | One saved flag. |
| 1.4 | **Keep the Chief chopping until there's a stove.** Before the cookhouse, offer the hunt as the main action only until the first win, then return to Chop. Change the objective to "Sell planks to build the cookhouse". | `RKGameJobs.swift:93`, `RKGame.objectiveText` | None. |
| 1.5 | **Teach the dodge on the first charge.** Slow time during the first warning and use a larger Dodge prompt. The first fight can't knock the Chief out anyway (two swipes at 4 damage against 10 health). | `bearAttack`, `RKGameHUD` | One saved flag. |
| 1.6 | **Reword Oren's first delivery.** "First load sold for $8. Walk over the cash by the market. I'll keep the mill going while you're away." Move the hourly rate to the mill receipt and express it as the next build ("about 5 hours to Expand camp"). | `RKRewards.firstDelivery` | None. |

Expected effect: about a minute saved before the cookhouse for players who follow the button, Power chop found by most players, and nothing competing with the core loop before the first hire.

### Phase 2 · Minutes 5–15 (2–4 days)

| # | Change | Where |
| --- | --- | --- |
| 2.1 | **One reveal per build** following the beat sheet in section 3. Each reveal is a short narrator line plus a one-tab badge, using `story(_:)` in `RKGame.swift:1210`. | `RKGame.story`, village gating from 1.1 |
| 2.2 | **First dog at Expand.** Sela's map opens a short Explore run with a guaranteed rescue site close to the start. Check how long a Wildlands run takes and keep this one under a minute. | `WildlandsView`, `TrailDogs.rescue` |
| 2.3 | **Make the pack upgrades pay.** Expand adds a fourth pine to the woodlot so a 12-plank pack doesn't wait on regrowth. Bigger Pack also shortens `Tuning.chopInterval` from 0.36 s to 0.30 s ("Bigger pack & sharper axe", about 17% faster chopping). Start here and tune with the Phase 0 curve. | `Site.woodlot`, `Tuning.chopInterval` or a derived `chopInterval` on the economy, `RKGame.story` |
| 2.4 | **Re-check the ladder against the measured curve.** Goal: the Grand Cabin by about 15 minutes for the patient player and about 12 for the engaged player. If 2.3 is not enough, cut Lumberjack 2 to $275, Bigger pack to $380 and the Cabin to $550. Never reorder `Tuning.steps`. | `ArcadeState.swift:347` |
| 2.5 | **Workshop opens with stock.** When the tab first appears, the lumberjacks' offcuts are already waiting, so the first craft is one tap. | `WorkshopModel.leaveOffcuts` |

Save note for 2.4: lowering the price of a pad that is already partly funded is safe. If the new price falls below the amount already paid, the pad finishes on the next visit through the existing paid-off path.

### Phase 3 · The exit (1–2 days)

| # | Change | Where |
| --- | --- | --- |
| 3.1 | **Sled reminder.** After the player opens the first sled, ask once whether to be told when the next one returns. Schedule a local notification for each later trip. Never ask at launch. | New, small. Update the privacy text and `RELEASE.md`. |
| 3.2 | **A last look on the way out.** When the app backgrounds after the first hire, show the next build, Oren's estimate toward it and the sled time on the return screen, so the first thing a returning player sees is what they can afford. | `RKGame.suspend` / `resume`, mill receipt |
| 3.3 | **Test, don't assume, the offline rate.** Keep the 8-hour total that covers the next build. Compare it with a curve that front-loads the first two hours, so a lunch-break return also buys something. Measure next-day return and time to the next build. | `ArcadeState.offlineLumberRatePerMinute` |

---

## 5. How to tell it worked

| Measure | Today (estimate) | Target |
| --- | --- | --- |
| Fresh testers who light the fire without hints | Unknown | 8 of 10 (marketing plan) |
| Time to first hire, median | 5–7 min | Under 5 min |
| Time to Grand Cabin, median | 13–18 min | About 12–15 min |
| Testers who open the village before the fire | Unknown | Zero (the button isn't there yet) |
| Testers who find Power chop in session 1 | Unknown | Most |
| Longest gap without a new verb, person or place between minutes 3 and 15 | About 9 min (cookhouse → Cabin) | Under 3 min |
| Horn: used the free call, then watched an ad later | No free call | Track the share |
| Returned the next day with a build affordable on arrival | Unknown | Track it |

Compare the old and new builds on fresh saves under the same conditions. With only a handful of testers, report direction and what people said, not percentages.

## 6. The first hour: come back for the build

After the hires (about 25 minutes in) the camp only has frontier stat pads left, each 4–9 minutes of saving apart, and nothing pulls a player back once they leave. Every session should end on a visible timer.

**Timed builds.** From the Grand Cabin on, a paid project is raised over real time instead of opening at once. The first 15 minutes stay instant.

| Build | Wait after the last coin |
| --- | ---: |
| Grand Cabin | 1 min |
| Hire server | 2 min |
| Hire cook | 3 min |
| Frontier projects 1–6 | 5, 8, 12, 16, 20, 30 min |
| Later frontier projects | 36 min, +6 min each, at most 2 h |
| Open Frontier | none: it starts an expedition |

- **Always free.** The wait always ends by itself, including when ads are off (as in Release today). This keeps two existing rules: never require an ad to open the next gate, and no ad offer before the player has used the free version.
- **Speed up.** The project panel shows a countdown and a progress bar. The first rush each day is free and takes 15 minutes off. After that, one rewarded video takes 15 minutes off. If the video is closed early, nothing is taken off and nothing is lost.
- **Come back.** If the player opted in to Oren's reminder, the one notification per trip away now fires when the build finishes ("The Hunter Lodge is finished. Come and see it!"). It falls back to the mill forecast when nothing is being built.
- **Saves.** The pad being built and its finish time are saved (`CampRewards.buildPadID` / `buildReadyAt`, both optional, so old saves load). Retiring clears them. `-instantBuilds` turns the waits off for fixtures.
- **Expected shape.** An engaged player pays for the Cabin around 17 minutes and the hires by about 28. The frontier waits stack after that: a first-hour session ends with a 12–16 minute build running, and the money earned meanwhile pays for the next pad the moment it opens.

**The kitchen, ads-style.** Cook, then hire someone to cook, then someone to sell:

- **Hire cook** (the old Hire runner, $1,000, same save slot) makes Sela the camp cook. She keeps the counter stocked first, then cooks up to four meals at a time from the larder whenever the Chief isn't at the stove, and steps aside when he is. Maren (Hire server) already sells.
- The stove, crate and counter now stand under one striped market canopy with a drumstick sign. Its posts stand inside the stove's and the counter's footprints, so no walking route changed.
- Meals heap up on the crate and the counter in rows (up to 12 each) instead of 3 and 4.

**Run 5, timed builds** (`-bot power`, Dec 16). The autopilot takes the free rush, then goes back to work while the crew builds.

| Build | Run 4 | Run 5 | Wait |
| --- | ---: | ---: | --- |
| Lumberjack 2 | 10:38 | 10:46 | |
| Bigger pack | 13:44 | 13:36 | |
| Grand Cabin | 16:50 | 16:51 | 1 min, cleared by the day's free rush |
| Hire server | 20:32 | 22:42 | paid 20:42, 2 min |
| Hire cook | 25:24 | 28:59 | paid 25:59, 3 min |
| Lumber Depot I | | paid 30:51 | 5 min, still running when the run stopped at 35:00 |

- Tuk made 22 kills by 35 minutes (12 in Run 4's comparable stretch).
- Each wait cost exactly its timer; money kept coming in meanwhile.
- Sela was seen at the stove after Hire cook, but this run had no marker for her cooking. `cook.sela` now logs each meal she makes.
- While building, the timber deck still reads "$0". It should show the hammer or the time. **Small fix still to do.**

**Still to measure:** a patient run, Sela's cooking rate, and whether players use the free rush, watch a video, or come back for the notification.

## 7. Out of scope here

Expedition tuning, frontier chapter pricing beyond the ten camp steps, new art, IAP, and the release checklist. They matter, but none of them happens in the first 15 minutes.
