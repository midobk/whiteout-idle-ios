# Frostwood release checklist

Open `whiteout Idle.xcodeproj` **in this checkout**. The game and test app share the RealityKit sources, the [UIKit scene configuration](https://developer.apple.com/documentation/uikit/transitioning-to-the-uikit-scene-based-life-cycle) in `Configuration/Info.plist` and a minimum deployment target of iOS 18. Signing and the production bundle ID are unchanged.

| Purpose | Shared scheme | Bundle identifier |
| --- | --- | --- |
| Play, profile and archive Frostwood | `whiteout Idle` | `camera.whiteout-Idle` |
| Run simulator UI tests with a separate save | `Whiteout 3D Test` | `camera.whiteout3dtest` |

## Before enrollment

- [ ] Test the **production Release build** on a small iPhone and a physical iPad. Check portrait on iPhone, rotation and resizing on iPad, audio interruptions, backgrounding while carrying resources, relaunch and offline earnings. Test both a new camp and an older save. Production Release omits the old SpriteKit sprites and scene files.
- [ ] Play through the fire, hunt, kitchen, worker upgrades and beacon. Walk behind buildings, hold the stick against each wall and tap destinations across camp. Watch the serving line and workers through construction. Profile a populated camp for frame stalls, sustained heat and memory growth.
- [ ] Confirm rights to the name, models, textures, icon, music and sounds included in the final build. Verify the icon on the Home Screen. Capture real gameplay on both device families using [Apple’s screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/).
- [ ] Publish working support and privacy pages. Check that players can open the privacy policy from the game and that the public policy covers local saves, deletion and retention. Use the public policy URL in App Store Connect. See [App Review Guidelines 1.5 and 5.1.1](https://developer.apple.com/app-store/review/guidelines/).
- [ ] Review the archive’s privacy report. This checkout uses app-private defaults for saves and preferences (`CA92.1`) and uptime for elapsed intervals (`35F9.1`). The [required reasons](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype) are in `whiteout Idle/PrivacyInfo.xcprivacy`. The app now links Google Mobile Ads and User Messaging Platform and uses StoreKit 2. Match the public policy, age rating, support links and [App Store disclosures](https://developer.apple.com/app-store/app-privacy-details/) to the shipped SDKs and configuration.

## First-session log

Each install keeps a local log of the camp’s first minutes: the play time of the first build of each step, first sale, first Power chop, hunts, dodges, knockouts, sheet and village-tab opens, free and ad horn calls, and app exits. Nothing is sent anywhere. Read it from the app container at `Documents/first_session.txt` (Xcode › Devices › Download Container). Use it for the five-player playtests in `plan/Frostwood-first-15-minutes.md`.

Autoplay timing (Debug, test app): `-testCamp -newCamp -bot 1 -pace` plays the patient player; `-bot power` also taps every Power chop. `Documents/rk_pace.txt` gets a line every 5 s, and the first-session log shows when each build landed.

## Oren’s reminder and the return

- After the first sled is claimed with Oren hired, an in-game card offers one reminder per trip away. Only **Remind me** shows the iOS notification prompt; the game never asks at launch. On leaving, one local notification is scheduled for when the mill has paid for the next build, or at the end of an 8-hour shift if it can’t. Returning cancels it. Test with `-testCamp -newCamp -stage 4 -away8h`: claim the sled, choose **Remind me**, leave the app and check the pending request (`frostwood.mill`). Also check denial, Settings › Notifications off, and that **Not now** never asks again.
- On return, Maren’s line says what the time away bought: the next build, or how much is left.
- Offline curve experiment (Phase 3.3): `Tuning.frontLoadedOffline` is off. The front-loaded curve pays double for the first two hours and less after, with the same 8-hour total. Debug builds can try it with `-offlineFront`. One lumberjack earns $84 in two hours on the current curve and $168 front-loaded; both pay $336 over eight hours. Decide from playtests: next-day return and time to the next build.

## Bear Horn and first return

The 3D game writes the camp, inventory, current expedition and earned rewards together under `arcade.camp.v1`. First launch migrates the older keys. Downgrading to an old binary will read the previous save. Use the isolated test scheme for QA.

- Light the fire to start the 20-minute sled trip. Collect the sled, win one Chief hunt and serve three meals to earn Oren’s sign. His $150 hire remains independent of these steps. The mill credits up to eight hours of lumber cash on return. Previewing the next project spends nothing.
- The Bear Horn opens once the cookhouse is built and the Chief has won a hunt, or with the first lumberjack. The first call is free, then one free call each calendar day; a free call never replaces a marked hunt already waiting. Follow tracks beyond the north gate for ordinary hunts, including offline. At stage 3 a win without dodging pays $6. Each earned ad draws bears closer and adds one marked Chief win. A marked win at stage 3 without dodging pays $12 and adds one bonus meat to the larder. Check four consecutive calls without waiting, then spend one mark per win. Test relaunch, full packs, crossing midnight, background audio, reduced motion and the last trial bear.
- Debug uses Google’s [test placements](https://developers.google.com/admob/ios/rewarded). The isolated `-testCamp` Debug launch arguments switch to the simulator ad double. For a simulated reward, use `-testCamp -newCamp -stage 3 -hornUsed -horn-ad-result earned` (`-hornUsed` records a hunt and spends today’s free call). Other outcomes include `duplicate`, `dismissed`, `lateEarned`, `failed` and `unavailable`. To test a ready sled and receipt use `-testCamp -newCamp -stage 4 -away8h`. Remove `-newCamp` to test persistence.
- [ ] Configure a real app ID and rewarded unit belonging to the same publisher in Release settings `FROSTWOOD_ADMOB_APP_ID` and `FROSTWOOD_ADMOB_REWARDED_UNIT_ID`. The inactive defaults disable video offers. Configure [UMP messages](https://developers.google.com/admob/ios/privacy) before distribution and verify consent, refusal, no fill, privacy options and ad reporting. The current integration requests nonpersonalized direct Google ads only. Do not add mediation without retesting callback order.
- [ ] Verify that the horn has no purchase offer. Test Restore purchases with an existing `camera.whiteout-Idle.brasshorn` entitlement. Those owners retain two separate sets of three marked wins a day. Confirm these bonuses remain separate from ad calls and never attract bears. Check offline entitlement reload and refunds.

Run the local economy checks from this worktree with the command below.

```sh
swiftc "whiteout Idle/Arcade/ArcadeState.swift" "whiteout Idle/Arcade/ExpeditionModels.swift" tools/CampRewardsTests.swift -o /tmp/frostwood-rewards && /tmp/frostwood-rewards
```

## After enrollment

- [ ] [Join the Apple Developer Program](https://developer.apple.com/tutorials/develop-in-swift/welcome-to-app-distribution). Confirm the distribution team can register the bundle ID and that the store name is available. Create the app record in [App Store Connect](https://developer.apple.com/app-store-connect/).
- [ ] Select the production scheme and a generic iOS device. Check version and build number, incrementing the build for repeat uploads. Use Product → Archive in a [supported Xcode and SDK](https://developer.apple.com/support/upcoming-requirements/). Confirm the archive contains Frostwood, its icon, `PrivacyInfo.xcprivacy`, the 3D models and audio. Validate it in Organizer, then upload the signed build and test it through TestFlight.
- [ ] Complete the store listing, age rating including animal encounters, privacy answers, export compliance, availability, pricing and review contact. Include review notes explaining how to tap a pine, sell a load and fund the first fire. Check [Apple’s submission guide](https://developer.apple.com/app-store/submitting/) before submitting.

### Bear Horn verification

Run `CampRewardsUITests` on the isolated simulator scheme. Verify a marked win survives relaunch, duplicate reward callbacks grant a single call, dismissal grants no marks and ordinary hunting still works. The sled claim and mill preview should also pass. Repeat on a device with real ad presentation before release. Earlier checks and previews below predate the rewarded-only Bear Horn.

## Earlier verification from December 14, 2026

The five UI tests ran together in Xcode 26.3 on the WI-iPhone simulator (iOS 26.3, 440 × 956 points). All five passed with isolated saves.

| Test | Observed behavior |
| --- | --- |
| Opening by touch | Tapping snow, a pine and the stall led to a partial sale. A full eight-plank pack sold for $16. The $25 fire upgrade survived a forced relaunch. |
| Follow camera | The pine hint was hittable. A Power chop delivered the tree's remaining stock and the project button lit the fire. |
| Steering | Full and partial drags moved the Chief. The Chief stopped on release and accepted a tap. The simulation recorded zero invalid positions while pressing toward the stall. |
| Carried supplies | Quitting with a partial pack, reopening and selling cleared the pack and credited cash. |
| Populated camp | A late-game fixture checked routes to 35 destinations against placed model bounds. The expedition opened three caches, cleared two guards and paid out once. The claim option stayed gone after relaunch. |

The standalone navigation checks cover rotated walls, round obstacles, thin fences, unreachable destinations, construction under a moving actor and 17,920 movement steps using both actor sizes. Run from this checkout with the following commands.

```sh
swiftc -O 'whiteout Idle/Reimagine/Game/CampNavigation.swift' tools/CampNavigationTests.swift -o /tmp/camp-nav
/tmp/camp-nav
```

To repeat the UI checks, select the `Whiteout 3D Test` scheme, use an iPhone 17 Pro Max simulator in portrait at the default display scale and choose Product → Test. The tap coordinates are calibrated to that screen. The test launch arguments are available only in Debug.

[First steps](Art/Previews/Opening.jpg) · [Fire upgrade](Art/Previews/First-fire.jpg) · [Expanded camp](Art/Previews/Dusk.jpg) · [Expedition](Art/Previews/Expedition.jpg) · [Asset sources](Art/Provenance.md) · [Listing draft](Store.md)

### Production checks

The optimized iOS device build succeeded with signing disabled. The inspected bundle contained Frostwood 1.0 (1), a minimum OS version of 18.0, both phone and tablet device families, two icon sizes and the compiled asset catalog. It included the privacy manifest, 80 USDZ models, 89 JSON model and clip files, the precomputed snow map, 19 WAV cues and four M4A loops. The uncompressed unsigned app measured about 17.3 MB. The App Store download size will differ.

After the UI run, the terrain fallback and color conversion were isolated from UI code. Both Release configurations were rebuilt. The production scheme launched into the [3D opening scene](Art/Previews/Release.jpg) on the simulator using a temporary bundle ID to isolate local data. The temporary installation was removed. The five interactive tests used the separate Debug target before this final terrain compiler cleanup.

The simulator ran under significant memory and storage pressure. Its timing is unsuitable for a device frame-rate claim. Device playtesting, audio balance, longer sessions, distribution signing and App Store validation remain open.

## Motion, camera and inventory update

The locally signed iPhone 14 build was updated in place on December 14. The installed Release still uses Frostwood 1.0 (1) and the original production bundle identifier. The development profile expires on December 18 at 06:52 UTC. The production bundle passed asset, scene configuration and signing checks. Its unsigned size was 17.6 MB.

- Pinch to zoom from 0.72× to 4×. Twist two fingers to orbit. Double-tap with two fingers to restore the follow camera. Automatic fight framing respects Reduce Motion.
- The Chief balances up to seven visible items overhead. The backpack count shows the whole load. Open the backpack to sell planks at market value or move food to camp without walking to a station. The larder has no capacity limit. The cookhouse uses stored food once carried meat runs out. Logging stores raw meat automatically.
- On the trail, steer through an open gate. In the bear clearing, let go near a bear to engage. Tap **Dodge now!** when the charge meter appears.
- In the optimized navigation test, approaches to the perimeter, arch, trunks and walls passed. An in-app route check on a populated isolated save reported 35 stations and zero issues. The full-pack regression verified a pre-kitchen save with five planks, three raw meat and nine in storage. After storing food, selling and reopening the app, the bag remained empty, storage held 12 and the sale had paid $10.

[Chief and mixed stack](Art/Previews/Chief-stack.jpg) · [Bear encounter](Art/Previews/Bear-encounter.jpg) · [Populated camp](Art/Previews/Camp-night.jpg)

These simulator views use test saves. Test frame pacing, two-finger controls and touch handling on physical devices before submitting.

### Simulator checks before the north gate update

- All three pack scenarios passed across runs. The partial sale after relaunch and stored-catch scenarios each needed a rerun. The mixed full-pack test passed on its first run.
- The hunt test completed a dodge, earned $12 and ended at $42 after the three meals. It uses a longer first dodge window for automated taps. Release uses a 0.92-second window. A separate real-time simulator encounter also completed without a dodge.
- The camera test remains open. Pinch and twist registered on the first run but the drag after rotation did not move the Chief. A repeat returned to the wide view before the orbit assertion. Verify pinch, orbit, steering and reset on the phone. Resource pressure was high during these runs. The cause is unconfirmed.
- No App Store upload was attempted. The development build installed and launched on the paired iPhone 14. The tests above used the isolated simulator target.

### North gate update

The camp now has a central north road between the hall and the kitchen yard. The paw-marked gate leads to the bear clearing. Unlock hunting, then walk north, tap the gate or select **Hunt bear**. The southern pass still unlocks separately.

- Run the navigation checks with `swiftc -O "whiteout Idle/Reimagine/Game/CampNavigation.swift" tools/CampNavigationTests.swift -o /tmp/frostwood-gate-tests && /tmp/frostwood-gate-tests`. These cover locked gates, side walls, both directions of travel and the independent southern pass.
- In the isolated simulator target, `-testCamp -newCamp -stage 41 -auditRoutes` checked 35 destinations with no issues, including a separate check of six routes across the north fence. The report is in `Documents/routes.txt` in that target's data container.
- The stage 3 autoplay run earned $6 in the clearing, returned through the gate and reached the kitchen. The opening run collected eight planks and sold them for $16. The preview clips use isolated simulator saves.
- Check direct steering through the gate, interrupting a swing, dodging and tapping the gate from outside on a physical device. Repeat the camera checks above on that device.

[North gate and hunt](Art/Previews/North-gate.mp4) · [Pine cutting](Art/Previews/Pine-cutting.mp4)

The gate video was captured before the final camera hold on the finishing blow and the warmer fire tint. The pine clip shows the final raised branches. Both clips were recorded on the simulator under load and are silent. The signed Release package installed and launched on iPhone 14. The running process matched the new installation. The gameplay recordings and route checks used the simulator.
