# M3 implementation plan — real expedition regions

## 0. Purpose and scope

This is a strict implementation contract for making the currently cosmetic
"regions" into real playable expeditions. It is not a design brainstorm.
Implement the behaviour below exactly. Do not replace it with a background
swap, a generic progress bar, a new currency, or an unplayable region label.

The active game is a native SpriteKit app:

- gameplay scene: whiteout Idle/GameScene.swift
- persistent state: whiteout Idle/Arcade/ArcadeState.swift
- active nodes: whiteout Idle/Arcade/

The legacy save implementation under legacy/ is not part of the active app.
Preserve the current dirty worktree; do not reset, delete, or overwrite
unrelated work.

### Required player outcome

After the Aurora Beacon is built and the player completes a paid OPEN
FRONTIER finale, they can:

1. walk out through the existing camp/hunting opening;
2. continue down a visible wilderness trail;
3. enter a real, separate named expedition map;
4. fight two attacking polar-bear guards;
5. secure three persistent supply caches;
6. return through a visible return gate for a one-time cash reward;
7. use that progress to unlock the next distinct region later.

The long loop becomes:

> Camp earning and upgrades → Regional Trial → OPEN FRONTIER → real region
> mission → region reward → stronger camp → next region.

## 1. Non-negotiable constraints

- Keep the existing south palisade opening operational at every stage. It is
  the early-game route to trees, bears, lumber workers, hunter helpers, and
  the Ice Fishery. It must never become a beacon-only portal or a locked wall.
- Do not move, remove, or block camp hunting, lumber, fishery, cooking,
  customer, counter, worker, or build-pad systems.
- Camp bears must never enter the camp. Keep the current bearFenceLineY rule.
  Expedition bears live only in the expedition world.
- Do not use the chief pack for expedition caches. Caches are separate
  expedition state, so meat/fish/plank capacity can never block a region.
- Do not create a second SKScene and do not turn GameViewController into a
  scene router for v1. Use one retained GameScene with two world roots as
  specified below. This preserves live camp actors, inventory, queues, timers,
  and helper state during travel.
- While the chief is in an expedition, freeze camp simulation for v1. Hidden
  helpers, customers, fish, food, bears, pads, and effects must not update.
  Existing offline lumber remains unchanged and is claimed only at app launch.
- Do not reset UserDefaults, change existing save-key meanings, reorder
  Frontier schedules, or rewrite frontierStep / schedule migration logic.
- Do not add downloads, generated art, ads, networking, a new currency,
  energy, tickets, gems, battle passes, or an IAP system.
- Reuse the project’s polar_bear, pine_tree, rock, snow textures, SpriteKit
  shapes, and current sound effects. Do not introduce checkerboard assets.
- Keep the local iPhone Simulator stopped. Verify only on the paired iPhone
  14 specified in section 13.

## 2. Source facts that must remain true

| Existing symbol | Current meaning | Required treatment |
| --- | --- | --- |
| GameScene.buildCampFloor | Creates a visual FrontierGateNode at the south fence opening. | Keep it as the camp/hunting entrance. It is not the expedition portal. |
| GameScene.resolveCollisions | Deliberately leaves a central gap in the south palisade. | Keep the gap for the chief and helpers. |
| GameScene.gateAwareTarget | Routes lumber/hunter helpers through that gap. | Leave it unchanged. |
| plantChoppableTrees, updateBears, applyServiceProject(.iceFishery) | Use the outdoor area south of the fence. | Keep all three in the camp world. |
| GameScene.didMove | Builds the camp, replays Economy.completedSteps, then claims offline lumber. | Restore an expedition only after normal camp build and offline claim. |
| Economy.region and regionalChapter | Describe the currently scheduled Frontier chapter and change as frontierStep advances. | Never use them alone as a saved real-region identity. |
| Economy.completeCurrentPad | Advances paid pads and resets Regional Trial counters after a qualifying OPEN FRONTIER. | Extend carefully without changing prior step semantics. |
| FrontierGateNode | Is purely visual; it has no portal, physics, touch, or persistent state. | Do not add travel logic to it. |
| BearNode.animateWaddle | Is the existing four-paw walking gait. | Drive expedition bears with it continuously; never use hop actions for movement. |
| CashHUD.setObjective | Provides compact title, detail, and progress presentation. | Reuse it; do not stack a giant new HUD over it. |

## 3. Vocabulary and exact player rules

Use these names consistently in comments, code, HUD copy, signs, and toasts.

| Term | Exact meaning |
| --- | --- |
| Camp Gate | The existing south palisade opening. It is always an outdoor hunting/worker route. |
| Expedition Trailhead | A new later arch at the far end of the existing outdoor trail. It is the only entrance to a real region. |
| Regional Trial | A prerequisite for the current OPEN FRONTIER: Bears defeated, Meals served, and Lumber deliveries. Never abbreviate this as B, M, W. |
| Aurora Beacon | Enables expedition discovery. It does not itself teleport the player. |
| OPEN FRONTIER | After Beacon plus the Regional Trial, pays for and opens the next real region. It is not an expedition-completion message. |
| Secure a region | Collect all three caches and defeat both guards, then return through the region’s return gate. |

### Required player flow

1. Before the Aurora Beacon, Camp Gate behaviour stays exactly as it is:
   players hunt and chop outside; workers use the same route.
2. After the Aurora Beacon but before a qualifying OPEN FRONTIER is completed,
   the game clearly explains: finish the Regional Trial and buy OPEN FRONTIER.
   There is no fake portal and no fake region.
3. On qualifying OPEN FRONTIER completion:
   - create one expedition run for the new current chapter after frontierStep
     advances;
   - reveal the Expedition Trailhead beyond the existing hunting clearing;
   - show:

   ~~~text
   FRONTIER OPENED
   [REGION NAME] expedition trail is ready.
   ~~~

4. Trailhead entry requires an empty chief pack. If the pack has an item,
   do not travel and show:

   ~~~text
   SELL OR STORE YOUR PACK BEFORE EXPEDITION.
   ~~~

   Never silently delete carried camp goods.
5. In an expedition, the HUD reads:

   ~~~text
   [REGION NAME] EXPEDITION
   CACHES 0/3 • GUARDS 0/2
   ~~~

6. After all five objectives are complete, the HUD reads:

   ~~~text
   REGION SECURED
   Return to camp for +$[reward].
   ~~~

7. Every later OPEN FRONTIER requires both its normal Regional Trial and the
   previously opened region being secured. This creates an active late-game
   challenge instead of only pouring money into upgrade squares.

## 4. Architecture — one GameScene with two isolated worlds

### 4.1 Required scene graph

Keep the current world node as the camp root. Add a sibling root for the
expedition:

~~~swift
private let expeditionWorld = SKNode()
private let expeditionGroundLayer = SKNode()
private let expeditionPropLayer = SKNode()
private let expeditionActorLayer = SKNode()
private let expeditionEffectLayer = SKNode()

private enum WorldMode { case camp, expedition }
private var worldMode: WorldMode = .camp
private var isWorldTransitioning = false
private var expeditionPortalRequiresExit = false
~~~

In didMove:

1. add the four expedition layers to expeditionWorld once;
2. add expeditionWorld as a scene sibling of the existing world;
3. set expeditionWorld.isHidden to true at startup;
4. keep the existing camera, joystick, snowfall, objective arrow, full chip,
   and CashHUD as one shared overlay.

The chief is the only node moved between worlds:

- camp parent: current actorLayer;
- expedition parent: expeditionActorLayer;
- after every reparent, explicitly set the spawn position and z-position;
- never leave a chief copy in both roots.

Keep the camp root alive while hidden. Never rebuild camp, call didMove again,
or replay applyBuild while returning from an expedition.

### 4.2 Required update dispatch

Replace the current unconditional gameplay update list with an explicit branch:

~~~swift
switch worldMode {
case .camp:
    updateCamp(dt: dt)
case .expedition:
    updateExpedition(dt: dt)
}
updateCamera(dt: dt)
updateObjectiveArrow()
cashHUD.update(dt: dt)
~~~

updateCamp(dt:) contains the existing camp systems without gameplay changes:
chief movement, chopping, camp bears, selling, buying, cooking, fishing,
serving, villagers, forest supply, helpers, runner, hunters, pickups, full
pack chip, and survival HUD.

updateExpedition(dt:) contains only:

- expedition chief movement and collision;
- automatic axe combat against expedition guards;
- expedition bear AI;
- cache collection;
- return-gate detection;
- expedition HUD, health, and objective arrow.

It must never call updateBuying, updateCooking, updateFishing, updateSelling,
or any camp customer/worker update.

### 4.3 Trailhead placement and portal detection

The Trailhead is deliberately not the Camp Gate.

- Add:

  ~~~swift
  private let expeditionTrailheadPosition = CGPoint(x: 0, y: -860)
  ~~~

- Build it only when Economy.canEnterUnlockedExpedition is true.
- Clear only decorative forest in a 220-point central trail corridor between
  the south fence and the Trailhead. Do not remove choppable trees, camp
  bears, fishery, rocks, helper targets, buildings, or buy pads.
- The Trailhead is a readable wooden arch with lanterns, snow trail, and
  caption “[REGION NAME] EXPEDITION”.
- It must remain at least 120 points south of closest camp bear spawn/fishery
  interactions and within the existing clear central outdoor lane.

Trigger entry only when every condition below is true:

1. worldMode is camp;
2. isWorldTransitioning is false;
3. the moving actor is the chief; this logic belongs in updateChief, never in
   gateAwareTarget;
4. Economy.canEnterUnlockedExpedition is true;
5. chief.carriedCount is zero;
6. the chief crosses south through the Trailhead line from old to proposed,
   inside abs(x) <= 64.

Use a segment-crossing check, not a permanently firing distance check. Clear
joystick input and set a transition debounce before starting a transition.
On return set expeditionPortalRequiresExit to true; entry remains disabled
until the chief moves at least 180 points away from the Trailhead.

The Trailhead has no broad invisible collision rectangle. Only small
post/rock bases are solid, so the chief can stand close to visual boundaries
without walking through wood.

### 4.4 World transitions

Implement:

~~~swift
private func beginEnterExpedition()
private func beginReturnToCamp()
~~~

Both methods must:

1. guard against concurrent transitions;
2. clear input with joystick.end() and joystickTouch = nil;
3. synchronously persist destination with Economy;
4. run one short fade of about 0.18–0.25 seconds, not a modal screen;
5. move chief, hide one root/show the other, then position camera at chief;
6. reset lastTime so the next update cannot apply a large movement delta;
7. refresh HUD and objective arrow before clearing transition state.

Use camp return spawn:

~~~swift
CGPoint(x: 0, y: expeditionTrailheadPosition.y + 145)
~~~

Use ExpeditionLayout.spawn on entry. Both spawns must be on the safe side of
their gate and cannot immediately retrigger travel.

## 5. Persistence and save safety

### 5.1 File ownership

Create:

1. whiteout Idle/Arcade/ExpeditionModels.swift — Codable data, static layouts,
   and region descriptors only; no SpriteKit nodes.
2. whiteout Idle/Arcade/ExpeditionNodes.swift — Trailhead, return gate, cache,
   obstacle, and biome-prop SpriteKit nodes only.

Modify:

- whiteout Idle/Arcade/ArcadeState.swift for Economy persistence/API and
  stable FrontierRegion IDs;
- whiteout Idle/GameScene.swift for mode, building, transitions, and gameplay.

The project uses a filesystem-synchronised root group. Confirm new Swift files
compile in the app target before editing project.pbxproj. Do not hand-edit the
project file merely to be safe.

### 5.2 Stable region identity

Extend FrontierRegion with a permanent string ID and a lookup:

~~~swift
var id: String {
    switch self {
    case .frostwood: return "frostwood"
    case .icefallPass: return "icefall_pass"
    case .auroraBasin: return "aurora_basin"
    case .whiteoutRidge: return "whiteout_ridge"
    case .glacialCrown: return "glacial_crown"
    case .polarNight: return "polar_night"
    }
}

static func from(id: String) -> FrontierRegion? {
    allCases.first { $0.id == id }
}
~~~

Never persist an enum ordinal, allCases index, title string, or hashValue.

### 5.3 Exact new save record

Use one independent UserDefaults data key:

~~~swift
private let expeditionStateKey = "arcade.expedition.state.v1"
~~~

Store JSON-encoded ExpeditionPersistentState:

~~~swift
enum ExpeditionLocation: String, Codable {
    case camp
    case expedition
}

enum ExpeditionRunPhase: String, Codable {
    case active
    case readyToClaim
    case rewarded
}

struct ExpeditionRun: Codable, Equatable {
    let version: Int
    let runID: String                 // chapter-[chapter]-[regionID]
    let chapter: Int
    let regionID: String
    let layoutSeed: Int               // chapter * 7_919 + 41
    let reward: Int                   // fixed when region opens
    var claimedCacheIDs: [String]     // sorted unique cache.a / b / c
    var defeatedGuardIDs: [String]    // sorted unique guard.a / b
    var phase: ExpeditionRunPhase
}

struct ExpeditionPersistentState: Codable, Equatable {
    let version: Int
    var location: ExpeditionLocation
    var unlockedChapter: Int          // zero means no real region
    var run: ExpeditionRun?
}
~~~

No other UserDefaults key belongs to expeditions. In particular, never reuse
or alter:

- arcade.frontierStep
- arcade.padPaid
- arcade.frontierScheduleVersion
- arcade.regionalScheduleStart
- arcade.serviceScheduleStart
- arcade.frontierTrial.bears
- arcade.frontierTrial.meals
- arcade.frontierTrial.lumber

### 5.4 Economy API contract

Add narrow public Economy APIs with these behaviours. Equivalent names are
fine only if semantics and idempotency are identical.

~~~swift
var unlockedExpeditionChapter: RegionalChapter? { get }
var currentExpeditionRun: ExpeditionRun? { get }
var canEnterUnlockedExpedition: Bool { get }
var currentExpeditionIsSecured: Bool { get }
var currentPadHasAllRequirements: Bool { get }

func enterUnlockedExpedition() -> ExpeditionRun?
func returnToCampFromExpedition()
func recordExpeditionCache(id: String) -> ExpeditionRun?
func recordExpeditionGuardDefeat(id: String) -> ExpeditionRun?
func claimExpeditionRewardIfEligible() -> Int
~~~

Rules:

- Every mutation validates run ID/chapter/region before changing state.
- Every mutation updates one in-memory ExpeditionPersistentState and writes
  the one JSON blob synchronously.
- Cache IDs may only be cache.a, cache.b, cache.c.
- Guard IDs may only be guard.a, guard.b.
- Duplicate cache/guard calls are no-ops, even after force quit/relaunch.
- Once all five unique IDs are present, phase becomes readyToClaim; do not pay
  yet.
- claimExpeditionRewardIfEligible pays only when phase is readyToClaim, adds
  stored reward to money, changes phase to rewarded, and writes Economy keys
  plus expedition blob through the same save call. Repeated calls return zero.
- enterUnlockedExpedition sets location to expedition only for a valid run.
  returnToCampFromExpedition always sets location to camp.
- save() continues to update lastActiveAt as it does now. Do not call save()
  just for a visual refresh.

### 5.5 OPEN FRONTIER creation and pad gating

Extend Economy.completeCurrentPad in this exact order:

1. Capture completed step and whether it is OPEN FRONTIER while Aurora Beacon
   is already unlocked.
2. Refuse completion unless existing money/trial requirements are true and
   the extra currently-unlocked-region requirement below is true.
3. Advance step/frontierStep using current schedule logic.
4. If completed project was OPEN FRONTIER and Beacon was unlocked:
   - calculate the new current chapter after the advance using the new
     frontierStep;
   - create a new ExpeditionRun using that chapter’s stable region ID;
   - set unlockedChapter to that new chapter;
   - set location to camp;
   - set reward to:

     ~~~swift
     max(250, Int((Double(completedStep.price) * 0.20).rounded()))
     ~~~

   - reset only existing Regional Trial counters as today.
5. Save once.

Extra completion requirement:

~~~text
current pad is OPEN FRONTIER
AND Beacon is unlocked
AND an expedition run already exists
=> that existing run must be rewarded before the pad can complete
~~~

All other pads retain their current payment semantics. Thus the first
Beacon-era OPEN FRONTIER creates the first destination; later finales require
both Regional Trial progress and securing the previously opened region.

Expose this through the same padIsPaidOff/currentPadHasAllRequirements route
used by GameScene. GameScene must not bypass Economy with duplicated rules.

### 5.6 Existing-save migration and corrupt-data fallback

When arcade.expedition.state.v1 is absent:

1. Start location at camp; never open an old save directly in a new map.
2. If Aurora Beacon does not exist: unlockedChapter = 0 and run = nil.
3. If Aurora Beacon exists, seed one active run so advanced players get a
   real region now:
   - when frontierTrialActive is true: chosen chapter is
     max(1, regionalChapter.number - 1);
   - otherwise: chosen chapter is regionalChapter.number.
4. Resolve region from Tuning.regionalChapter(number: chosenChapter).region.
5. Do not grant money, alter paid pads, complete a trial, or mark run secured.
6. Persist migration once.

On decode failure, unknown version, negative chapter, invalid region ID,
invalid cache/guard ID, chapter/region mismatch, or invalid location/run
combination:

- remove only arcade.expedition.state.v1;
- regenerate safe camp state with the migration rule above;
- do not crash and never reset any existing Economy data.

In GameScene.didMove, call existing claimOfflineLumberCash first, then restore
an expedition when saved location is expedition. This prevents travel restore
from rebasing lastActiveAt before offline lumber is calculated.

## 6. Region-map contract

### 6.1 Shared map

Every expedition uses:

~~~swift
let bounds = CGRect(x: -620, y: -760, width: 1240, height: 1520)
let spawn = CGPoint(x: 0, y: -630)
let returnGatePosition = CGPoint(x: 0, y: -675)
~~~

Use a 26-point inset for chief collision. The return gate stays usable before
completion but only pays a reward after phase becomes readyToClaim.

Every map has exactly:

- cache IDs: cache.a, cache.b, cache.c;
- guard IDs: guard.a, guard.b;
- 6–10 static obstacle rectangles;
- one unobstructed 150-point-wide arrival lane from spawn to first fork;
- 2–4 obvious biome scenery clusters;
- no shop, customer, cooking, build pad, worker, random harvest, fish/meat
  cooking, resource stack, or currency pickup.

All persisted placement is deterministic from layoutSeed. Do not use
Bool.random(), CGFloat.random(), timer-driven spawn, or random object
placement for caches, guards, or obstacle collision.

### 6.2 Exact biome descriptors

Implement one ExpeditionLayoutDescriptor for every FrontierRegion. Each map
must differ in visuals and actual routes; recolouring one shared rectangle is
not enough.

| Region | Visual language | Route difference | Cache positions | Guard positions |
| --- | --- | --- | --- | --- |
| Frostwood | Pine clusters, snow drifts, bear tracks, warm ranger lanterns. | Two broad tree/rock lanes; teaches circling guards. | (-330,-245), (210,105), (-190,490) | (195,-25), (-155,350) |
| Icefall Pass | Blue fractured ice, rock shelves, icy stream edge. | Narrow centre passage and two side loops; no invisible ice damage. | (315,-285), (-245,125), (245,500) | (130,55), (-120,390) |
| Aurora Basin | Green/blue aurora glow, ice crystals, survey flags. | Three crescent barriers create clockwise route. | (-300,-180), (285,175), (-25,555) | (100,10), (-170,415) |
| Whiteout Ridge | Dark dead pines, wind streaks, piled snow walls. | Zig-zag ridge corridor; no fog that hides controls. | (280,-200), (-300,210), (245,540) | (-70,5), (135,390) |
| Glacial Crown | Pale rock/ice crown, blue shadows, frozen arches. | Two U-shaped obstacles create left/right approaches. | (-280,-270), (300,80), (-280,515) | (95,-55), (-155,365) |
| Polar Night | Deep navy snow, lantern pools, cool stars. | Lantern-safe lanes among dark rock islands; still fully readable. | (290,-235), (-280,145), (40,540) | (-115,-15), (170,405) |

Descriptor seed offsets may be at most 24 points. They must keep safe
corridors and never place required objects outside bounds.

### 6.3 New SpriteKit nodes

ExpeditionNodes.swift must include:

- ExpeditionTrailheadNode — camp-world wooden arch, lanterns, real caption;
- ExpeditionReturnGateNode — expedition-world arch captioned RETURN TO CAMP;
- ExpeditionCacheNode — distinct locked supply cache with small pulse/glow and
  setSecured() presentation;
- ExpeditionObstacleNode — visual plus a deliberately smaller collisionRect;
- optional small biome-prop builders.

Use close ground shadows only. Do not add broad lifted-building shadows.
Every collision rectangle must sit inside its visual base, so the chief can
approach a building/rock/gate closely but cannot step through it.

## 7. Expedition gameplay

### 7.1 Cache collection

- Collect when chief is within 58 points.
- Call Economy.recordExpeditionCache(id:) before visual animation.
- Animate/remove only if Economy returns an updated run.
- Never add a CarryKind, CarryItemNode, chief stack item, meat, fish, lumber,
  or immediate cash.
- Show compact “CACHE SECURED 1/3” toast and refresh HUD.

### 7.2 Polar-bear guards

Create a separate ExpeditionBearAgent array. Never add expedition bears to
camp bears and never change camp bearRespawnTimer.

For each live guard:

- construct BearNode(maxHitPoints: economy.bearMaxHealth);
- drive setFacing, animateWaddle(dt:moving:), and attack(toward:
  windupDuration:completion:) from update loop;
- walking speed: 45 points/sec, 59 while raging;
- pursue chief inside 360 points; otherwise return to home patrol point;
- attack inside 88 points with 1.45-second cooldown;
- use existing economy.bearAttackDamage;
- resolve chief and bear paths against bounds/obstacles;
- on chief down, respawn at ExpeditionLayout.spawn, restore health, give
  three-second hit cooldown, and preserve all region progress.

For a manual chief guard kill:

1. persist guard ID through recordExpeditionGuardDefeat before node removal;
2. only when newly recorded, call economy.recordTrialBearHunt(), allowing a
   manual expedition guard kill to count toward “Bears defeated” if the
   Regional Trial is active;
3. play current hit/death presentation;
4. do not call camp earn, dropMeat, spawnMeatChunks, or respawn the guard.

Hunter automation never enters expeditions and never kills guards.

### 7.3 HUD, arrow, and return gate

In expedition mode:

~~~swift
cashHUD.setObjective(
    title: "[REGION NAME] EXPEDITION",
    detail: "CACHES [x]/3 • GUARDS [y]/2",
    progress: CGFloat(x + y) / 5
)
cashHUD.hideResources()
~~~

Keep existing CashHUD health active. Hide the camp full-pack chip.

Arrow priority:

1. a live guard protecting nearest remaining cache;
2. nearest remaining cache;
3. return gate when phase is readyToClaim or rewarded.

Convert from expeditionWorld to camera coordinates. Never aim at a hidden camp
buy pad.

Return gate behaviour:

- phase active: return camp, no reward, progress stays active;
- phase readyToClaim: call claimExpeditionRewardIfEligible, show
  “EXPEDITION REWARD +$[reward]”, return camp;
- phase rewarded: return with no reward and no repeat reward toast.

### 7.4 Clear Regional Trial wording

Replace every abbreviated B/M/W display with:

~~~text
REGIONAL TRIAL
Bears defeated 2/6 • Meals served 5/11 • Lumber deliveries 3/6
~~~

The HUD can be compact, but it may never show B 2/6 • M 5/11 • W 3/6 alone.

When OPEN FRONTIER is blocked by the current region:

~~~text
SECURE [REGION NAME]
Caches 2/3 • Guards 1/2
~~~

When both Trial and region need work, show both requirements in a clear
two-line toast. Do not hide one behind the other.

Change current post-Trial copy from “EXPEDITION COMPLETE!” to:

~~~text
FRONTIER OPENED
[REGION NAME] expedition trail is ready.
~~~

Existing frontierTrialReward remains the OPEN FRONTIER milestone bonus.
The cache reward is a distinct one-time reward paid only by the return gate.

## 8. Required implementation order

Compile after each phase.

1. Add persistence models, FrontierRegion ID, Economy APIs, migration, and
   pad gate. Test without scene changes.
2. Add ExpeditionNodes and deterministic descriptors.
3. Add expedition world roots, WorldMode, and empty enter/return transition.
   Verify camp does not duplicate.
4. Add Trailhead only when valid run exists.
5. Add map builder:
   - clear expedition layers/arrays only;
   - build ground, props, obstacles;
   - build unclaimed caches;
   - build undefeated guards;
   - build return gate;
   - set chief/camera spawn.
6. Add updateExpedition movement, collision, combat, guards, cache,
   return-gate, objective, and HUD.
7. Restore saved expedition after offline-lumber claim in didMove.
8. Update Trial copy and post-OPEN-FRONTIER copy.
9. Run all acceptance tests on real device before marking complete.

Do not hide a failure by resetting app save. Preserve and diagnose it.

## 9. Required separation boundaries

Use focused methods at minimum:

~~~swift
private func buildExpedition(for run: ExpeditionRun)
private func clearExpeditionWorld()
private func updateExpedition(dt: TimeInterval)
private func updateExpeditionChief(dt: TimeInterval)
private func resolveExpeditionCollisions(from: CGPoint, to: CGPoint) -> CGPoint
private func updateExpeditionCombat(dt: TimeInterval)
private func updateExpeditionBears(dt: TimeInterval)
private func resolveExpeditionBearAttack(from: BearNode)
private func defeatExpeditionGuard(id: String, bear: BearNode)
private func collectExpeditionCaches()
private func updateExpeditionReturnGate()
private func refreshExpeditionHUD(force: Bool = false)
private func expeditionObjectiveTarget() -> CGPoint?
~~~

Do not merge camp bears, camp pickups, camp collisions, or camp HUD logic into
a vague shared world-object collection. Shared pure geometry helpers are fine.

## 10. Out of scope for this pass

Do not implement:

- region replay/farming or a region-picker screen;
- old-region fast travel;
- region workers, zone shops, random caches, boss raids, weather damage, or
  unreadable fog;
- new weapons, food products, fish/meat recipe changes;
- changes to smokehouse routing, Field Kitchen routing, counter capacity,
  service queue mechanics, worker caps, or the current bear gait.

First deliver a stable, understandable real destination. Future region mission
types can build on this framework later.

## 11. Acceptance tests — all required

### Camp and gating

1. On an early save, Camp Gate still lets chief chop/hunt and workers/helpers
   still route through it.
2. With no Aurora Beacon, no Trailhead exists and normal camp is unchanged.
3. With Beacon but no qualifying OPEN FRONTIER, there is no fake teleport and
   copy states the missing requirement.
4. On OPEN FRONTIER completion, Trailhead appears beyond hunting clearing, not
   atop tree, fishery, bear spawn, building, pad, or queue.
5. Non-empty pack blocks entry with exact specified toast and deletes nothing.
6. Helpers, hunters, villagers, runner, and customers cannot trigger travel.

### Persistence and identity

7. Test at least two consecutive region opens: title, saved regionID, and
   rendered biome match new post-advance chapter, not old/current schedule.
8. Force-quit right after entry and relaunch: same zone/cache/guard state.
9. Force-quit after return and relaunch: camp starts, no duplicate scene.
10. Claim one cache and defeat one guard, quit/relaunch: exactly those remain
    absent.
11. Invalid expedition JSON falls back safely without losing money, paid pad,
    frontierStep, schedule boundaries, or Trial counts.
12. Spend over 90 seconds in zone and return: travel causes no offline lumber
    payout.

### Combat and maps

13. Expedition bears use four-paw gait, never hop, teleport, slide, enter
    camp, or walk through solid obstacles.
14. Each guard visibly winds up, attacks once per cooldown, applies damage,
    and safe-respawn works.
15. Guards never respawn and grant no meat, fish, planks, or automatic cash.
16. Cache objective is never blocked by pack capacity.
17. Chief can approach visible props closely but cannot cross their intended
    physical bases.
18. All six descriptors are recognisably distinct and have different routes.

### Progression and UI

19. Trial UI always spells full Bears/Meals/Lumber names; no B/M/W-only text.
20. Manual expedition guard kill increments Trial bear progress only when
    Trial is active and never increments twice.
21. Ready-to-claim region pays once on return; repeated crossing/relaunch
    cannot pay again.
22. Existing frontierTrialReward still pays once at OPEN FRONTIER, but its
    message says FRONTIER OPENED, never EXPEDITION COMPLETE.
23. A later OPEN FRONTIER cannot complete until both Trial and current-region
    security condition are complete.
24. After return, camp HUD/arrow restores current upgrade/trial state.

### Regression

25. Fish smokehouse and Field Kitchen stay separate; fish cannot be blocked
    by bear meat and fish customers remain serviceable.
26. Existing counters, workers, queues, building plaques, and visuals retain
    their current behaviour.
27. Repeated enter/return produces no duplicate camera, chief, trees, helpers,
    facilities, bears, gates, HUD cards, or effects.

## 12. Code-quality completion criteria

- xcodebuild has zero errors and no new feature-caused warnings.
- No force unwrap is used for decoded expedition state.
- No random API affects persisted map content.
- New UserDefaults state uses only one versioned expedition blob.
- Cache, guard, and reward mutations are idempotent.
- New comments explicitly explain why Camp Gate and Trailhead are separate.
- Keep methods auditable; do not turn GameScene into an unstructured giant
  switch statement.

## 13. Device-only verification and delivery

Run from repository root. Do not build or launch a simulator.

~~~bash
xcodebuild -quiet \
  -project 'whiteout Idle.xcodeproj' \
  -scheme 'whiteout Idle' \
  -configuration Debug \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build-device \
  -allowProvisioningUpdates \
  build

xcrun devicectl device install app \
  --device 433B017B-EAD4-5357-9713-4ACEAE401460 \
  'build-device/Build/Products/Debug-iphoneos/whiteout Idle.app'

xcrun devicectl device process launch \
  --device 433B017B-EAD4-5357-9713-4ACEAE401460 \
  camera.whiteout-Idle
~~~

Then:

1. manually exercise all reachable acceptance tests, including force-quit
   during zone, relaunch, and reward claim;
2. report actual tested chapter/region and save state;
3. run graphify update . after code changes, as required by AGENTS.md;
4. run git diff --check;
5. report any test that could not be exercised instead of claiming it passed.

## 14. Definition of done

The feature is complete only when the player can truthfully say:

> “I build the Aurora Beacon, clear the named Regional Trial, pay OPEN
> FRONTIER, walk through the hunting grounds to a real named expedition, fight
> its guards, secure its caches, return for a one-time reward, and later
> unlock the next place.”

If the game says “region” but only changes scenery around camp, it is not done.
