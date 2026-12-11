# AUTOPILOT RULES (both agents; these override anything in a task)

## 1. Ownership
| Path | Owner |
|---|---|
| Everything not listed below: Swift, `.xcodeproj`, `Info.plist`, `Config/`, `docs/`, `marketing/`, `plan/*` | **Agent A** |
| `whiteout Idle/Art/**`, `art-src/**` | **Agent B** |
| `plan/CHANGELOG_AGENTS.md`, `plan/DECISIONS.md`, `plan/OWNER_REQUESTS.md` | Both, **append-only** (union-merged via `.gitattributes`) |

- Agent A never edits B's paths and Agent B never edits A's paths. If something in the other agent's area is wrong, write it down: A in `plan/ART_FEEDBACK.md`, B in `art-src/HANDOFF.md` or as a `PROPOSAL:` in DECISIONS.md.
- VISION, ASSET_SPEC, both TASKS files and these rules are contracts. Only A may amend them, with a DECISIONS entry. ASSET_SPEC changes also bump its version.

## 2. Branching
- A0 makes `main` the shared base by fast-forwarding it to `feature/rewarded-horn-bear-rush`.
- A works on `feature/systems` and B on `feature/art`, both cut from `main` after A0.
- Only Agent A merges into `main`, at milestones (§5).
- Never:
  - force-push, rebase pushed commits, or `git reset --hard` a shared branch
  - `git clean -fdx`: it would wipe build caches and the owner's untracked files
  - delete remote branches or tags
  - touch `origin/agent/buffered-camp-logistics`
- If the worktree has changes you did not make, leave them alone. Commit only your own paths.

## 3. Commits
- Commit at the end of every task, and at least every 2 hours of work in progress.
- Message format: `A07: AudioDirector with music crossfade` or `B05: art-drop-02 camp set`. The body lists done-when evidence: VC results, test count, drop tag.
- Push after every commit; the remote is the backup.
- Never commit secrets: signing certificates, `.p8` keys, App Store Connect API keys, passwords.
- AdMob IDs and `GoogleService-Info.plist` are not secrets and may be committed.

## 4. Logs (A creates the templates in A0; entries are newest-last, never edited afterwards)
- **`plan/CHANGELOG_AGENTS.md`**: every deletion, move or rename of a file, asset, save key, branch or tag goes here **before** the commit that does it. Format:
  `- 2026-12-11 A15 | moved cabin.png → legacy/placeholder-art/ | replaced by bld_townhall_t1 | restore: git mv back (commit <sha>)`
  - Prefer moving (`legacy/`, `art-src/_retired/`) to deleting.
  - Removing a UserDefaults key requires a migration and a test.
- **`plan/DECISIONS.md`**: every choice made on the owner's behalf that a reasonable owner might want to know about or reverse. Format:
  `### D-012 (2026-12-12, A) Interstitial gap 4 min → 5 min` / `Why:` 1-3 lines / `Alternatives:` / `Revisit if:`.
  - B's suggestions go here as `PROPOSAL:` entries. A answers ACCEPTED or REJECTED with a reason.
- **`plan/OWNER_REQUESTS.md`**: anything only the owner can do (§6). Each entry is one line saying what to do, why, and what is blocked. Mark it `[DONE]` when the owner confirms in chat or in the file.
- **`plan/STATUS.md`** (A) and **`art-src/HANDOFF.md`** (B): current task, last green verification, next task, blockers.

## 5. Merging
1. **Art drop (B to A).**
   - B pushes the `art-drop-NN` tag after `wi_validate.py` passes.
   - A runs `git fetch --tags && git merge --no-ff art-drop-NN` into `feature/systems`. Paths are disjoint, so this is conflict-free by design. `plan/` logs union-merge.
   - A runs the validator, VC-1 to VC-3, and VC-4 for P0 drops.
   - If a drop breaks the build, A runs `git revert -m 1 <merge>`, logs it, and writes CHANGES in ART_FEEDBACK.md. **A never edits art to fix it.**
2. **Milestone (A to main).** When a group of tasks is done and VC-1 to VC-4 pass:
   ```
   git checkout main
   git merge --no-ff feature/systems
   git tag v1.0-mN
   git push origin main --tags
   ```
   Milestones:
   - m1: A0-A3
   - m2: A4-A10
   - m3: A11-A14
   - m4: art complete (A15)
   - m5: A16-A18
3. **Sync (main to agents).** After each milestone:
   - B runs `git merge origin/main` into `feature/art`.
   - A keeps `feature/systems` ahead of `main` by continuing on it.
4. **Release.** The App Store build is archived only from `main` at a `v1.0-rcN` tag.

## 6. Stop and ask the owner (log in OWNER_REQUESTS.md, then continue with other unblocked work; never wait idle)
- **Spending money:** paid assets, fonts, plugins or services, Git LFS beyond the free tier, ad campaigns, anything with a price.
- **Accounts and agreements:**
  - creating or changing App Store Connect app records, IAP products, Paid Apps agreement, tax or banking
  - AdMob apps, ad units, privacy messages, app-ads.txt
  - the Firebase project
  - accepting any terms
- **Publishing:**
  - uploading to App Store Connect or TestFlight (the first upload needs explicit owner approval; later uploads only if the owner granted standing approval in DECISIONS)
  - **any App Store submission for review** (always the owner)
  - hosting public web pages (privacy policy, support)
- **Signing and identity:** changing the bundle id, team, certificates or provisioning beyond Xcode automatic signing.
- **Destructive actions:**
  - deleting or overwriting the owner's data
  - uninstalling the app on the owner's iPhone (it wipes the save)
  - `-resetSave` on device
  - deleting branches or tags
  - history rewrites
  - mass deletes of more than 20 files at once
- **Product and scope changes:** dropping a v1.0 feature from VISION, changing prices or IAP content, changing the store name. Pick a default, log it in DECISIONS, keep working, and flag it.
- **Device unavailable:** the iPhone is locked, disconnected or untrusted. Log it once; do not retry in a loop.

**Owner-only checklist** (A keeps the status current in OWNER_REQUESTS.md):
1. Apple: Paid Apps agreement, tax and banking. Create the App Store Connect app (name "Polar Chief: Arctic Idle Camp", bundle `camera.whiteout-Idle`). Create the 5 IAPs from `plan/STORE_LISTING.md`. Fill in the privacy label from `plan/APP_PRIVACY_LABEL.md`. Answer the age rating. Approve uploads. Submit for review.
2. AdMob: create the app, rewarded and interstitial units, the GDPR and IDFA messages, and an app-ads.txt on the developer site. Send the IDs to A.
3. Firebase project (free), then add `GoogleService-Info.plist`.
4. Host `docs/privacy` and `docs/support` (GitHub Pages or Vercel free tier). Send the URLs.

## 7. Definition of a finished task
1. The task's "Done when" check is met, with evidence in the commit body.
2. Agent A: VC-1 build, VC-2 tests (count ≥ previous) and VC-3 launch pass, plus VC-4 where the task says so. No new compiler warnings.
3. Agent B: `wi_validate.py` exits 0 and the manifest and HANDOFF are updated.
4. Every deletion is logged in CHANGELOG and every owner-relevant choice in DECISIONS.
5. Committed and pushed. STATUS or HANDOFF is updated with the next task.

If a check cannot pass because of an owner-blocked dependency, the task is "blocked", not "done". Log it and move on.

## 8. Working efficiently (tight usage budget)
- Read code in slices. Use grep and line ranges; never read all of GameScene.swift (4.8k lines) at once.
- Always filter build, test and log output (see the VC commands). Never paste full logs into files or commits.
- Prefer small, verifiable steps over large rewrites. Do not refactor beyond what the task needs.
- Do not re-plan. If a task is ambiguous, choose the simplest option that meets "Done when" and log a DECISIONS entry.
- Escalate only for the §6 items. Everything else, decide yourself.
