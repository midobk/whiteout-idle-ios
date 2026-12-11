# OWNER_REQUESTS (append-only, newest last; union-merged)

Things only the owner can do (AUTOPILOT_RULES §6). One line each: what, why, what is blocked. Mark `[DONE]` when confirmed.

## Owner-only checklist (status kept current by A)
- [ ] 1. Apple: Paid Apps agreement, tax, banking; create App Store Connect app ("Polar Chief: Arctic Idle Camp", bundle `camera.whiteout-Idle`); 5 IAPs from `plan/STORE_LISTING.md`; privacy label from `plan/APP_PRIVACY_LABEL.md`; age rating; approve uploads; submit for review.
- [ ] 2. AdMob: app, rewarded + interstitial units, GDPR + IDFA messages, app-ads.txt on developer site; send IDs to A.
- [ ] 3. Firebase project (free); add `GoogleService-Info.plist`.
- [ ] 4. Host `docs/privacy` and `docs/support` (GitHub Pages or Vercel free tier); send URLs.

## Requests
- 2026-12-10 A0 | A Xcode user-data file is tracked in the public repo since the initial snapshot: `whiteout Idle.xcodeproj/xcuserdata/<your-mac-username>.xcuserdatad/xcschemes/xcschememanagement.plist`. Its path shows your macOS account name. It is not a secret, and git history would keep it anyway. Under your no-deletion override, A has left it in place. Reply "untrack xcuserdata" and A will `git rm --cached` it (local file kept). Nothing is blocked.
- [DONE] 2026-12-10 A1 | (Owner reconnected it later that day; CoreDevice shows "available (paired)".) iPhone 14 went "unavailable" in CoreDevice at about 20:01 (it was paired and working at 19:46). Please connect, unlock and trust it when convenient. Blocked: VC-4 re-runs (needed for A3 device checks, A5, A12, A15 pilot and A16). Other work continues.

## 2026-12-11 (A): disk full, approval needed to free A's scratch
- The disk has 163 MB free, and builds and simulator runs fail. A asks before deleting anything. These are A's own git-ignored scratch files, all rebuildable:
  - `.claude/jobs/b0f34701/tmp/simset` (1.8 GB): A's private simulator set.
  - `build-mac` (336 MB) in A's worktree: a failed native-Mac test run.
  - If needed later: `build-sim` (653 MB) and `build-device` (227 MB). These would be rebuilt by the next build.
- Reply "free A scratch" to let A delete the first two. Most of the disk is used by other things outside A's clone, which A won't touch.
- Separately, a MiniMax Code session is driving the shared `WI-iPhone` simulator (see STATUS, Blockers). Tell A if one tool should wait for the other.
- **Closed (2026-12-11 ~11:30):** the owner freed space, so nothing of A's was deleted.

## 2026-12-11 (A): device acceptance needs an install decision
- The device step of A5 (background, terminate and relaunch keep money) and device VC-4 for art drops 01-04 (bear scale, 50% silhouette, memory) both need A's build on the iPhone 14.
- Every build shares the bundle id `camera.whiteout-Idle`, so installing would replace the running phone demo. A installs nothing until the owner either approves an in-place install, which keeps the save, or provides an isolated test build.

