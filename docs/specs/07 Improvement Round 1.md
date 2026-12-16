---
type: plan
status: draft
created: 2026-12-05
updated: 2026-12-13
project: Ungoon
tags: [ungoon, roadmap, improvement-round-1]
---
# Improvement Round 1 (from TestFlight build 1)

> [!summary] What this is
> The in-depth plan for fixing the 14 points from the owner's first TestFlight test ([[research/owner-feedback-2026-12-05-testflight1]]). There are seven steps (Step 7 was added 2026-12-06 and became the Safari content blocker on 2026-12-07), one optional spike (1b), one conditional step (2D), one side item (R, "rune") and one backlog item (B1). Research for each area is in `research/round1/`: [[research/round1/shield-flow]], [[research/round1/home-first]], [[research/round1/get-help]], [[research/round1/web-blocking]], [[research/round1/visual]], [[research/round1/why-media]], [[research/round1/rune]].
> **Status (2026-12-13):** Steps 1–7, 2D and B1 are built and merged into `main`. Step 1b and side item R are still planned. Specs were changed step by step, each after that step's questions were answered (some overnight by the orchestrator, see the callout below). Each step's state is in the [Overview](#overview) table.
> **Next (2026-12-13):** the successor roadmap is [[10 Round 2 to release]] (Round 2, from today to the first App Store release, including Squads, [[11 Squads]]). New work is planned there, not here.
> Claims are marked **verified** (with a source) or **UNVERIFIED**. Platform facts that are still open are collected in [Disputed / unverified platform facts](#disputed--unverified-platform-facts). [[research/platform-facts]] is **not** edited by this plan; the proposed PF additions and corrections are listed there.

> [!warning] Overnight decisions (orchestrator, 2026-12-05 night) — owner may overturn any of these in the morning
> The owner was asleep and asked for autonomous progress. Recommended options were taken **except** where they would override an explicit owner wish.
> - **Step 1:** EN + DE · keep "Get help" as the way to open on purpose · Commit wait requires staying in Ungoon · minimum iOS 26.5 (slice F dropped).
> - **Step 2:** (B) straight to Home · real partner connection = **later (Step 2D)** — needs the owner's Sign in with Apple key and a hosted deploy, so not doable overnight · 36 h safety additions (a) and (b) = yes.
> - **Step 3:** yes/no outcome replaces the 1–5 score · all listed helplines.
> - **Step 4:** **local VPN: no** (owner decided 2026-12-13: no local VPN, Apple URL filter later) — only the VPN-independent parts are built (gambling list (A) Swiss legal first, M9 screen, picker explanation). Account type still to be checked by the owner.
> - **Step 5:** style **not picked** (owner's choice) — only the A/B/C picture board and the debug block-screen switch are prepared. Lockdown not red = yes. Mascot = nowhere.
> - **Step 6:** recommendations as written in the step.
> - The Mac was offline overnight: SwiftUI views are written on the NUC and type-checked only where Linux can; **Mac build + tests pending** for everything on branch `round1`.

> [!success] Owner decisions 2026-12-06
> - **Look:** Direction **A "Hearth"** from the design board (warm oat/cocoa, sage accent, ember only for Get help; levels = three dots filling up; SF Pro Rounded). Step 5 builds it.
> - **Website blocking:** **yes to Apple's URL filter** (new Step 7, planned in [[08 Step 7 URL filter]]). Local VPN is **not** pursued.
> - From the Mac's build-2 questions (orchestrator, owner may overturn): picks and own sites stay in the normal iPhone/iCloud backup — copy changes to "never sent to Ungoon" instead of "stays on this phone"; Commit allowance charged at the start of an open until real usage tracking exists; Team ID removed from tracked files.
> - **2026-12-07:** developer account is **Individual**; build 2 checklist done. Step 7 answers: server + domain yes (with conditions), careful porn list, partner alerts = switch-off at once, faults never, server/Apple problems as a quiet notification. Details in [[08 Step 7 URL filter]] §13.
> - **2026-12-07 (later):** Step 7 becomes a **Safari content blocker** (plan to be written); the URL filter ([[08 Step 7 URL filter]]) is deferred to a later update. Apple forum question posted.
> - **2026-12-07:** Safari blocker questions answered yes/yes/yes ([[09 Step 7 Safari blocker]] §13).
> - **2026-12-07 (evening):** Mac built and checked **build 3** (578 app tests, 394 core tests, 0 warnings, 253 screens in 6 modes, 34 walk fixes); the owner uploaded it with `xcodebuild -exportArchive` (Organizer's Distribute button did nothing). Owner decisions: T7 header "Leaves this phone (if signed in)"; body text stays the system label. Block-screen default style: decided after the phone check of build 3. Mac log `docs/log/2026-12-06-mac-step5.md`.

## How this round works

1. **One step at a time.** The owner sees only the questions for the step that comes next. Each step has **at most 3 questions**; everything else is written as "we will do X unless you say otherwise".
2. **Order inside a step:** owner answers → spec-keeper edits the vault (05 User Flows §1 inventory **first**, then PRD, Wireframes, Tech Architecture, Brief, OpenAPI, `docs/knowledge/INDEX.md`) → `scripts/sync-specs.sh` → NUC code (UngoonCore + backend, tested on Linux) → Mac build and tests (ios-build-verify) → TestFlight → owner runs the on-device checklist.
3. **Every step closes the same way** (the "close-out" in each section):
   - update this note's row for the step (status, and the corrected "depends on");
   - write the weekly-log entry ([[research/weekly-log]]);
   - write device results into the PF entries named in the step.
4. **Two gates for the whole round,** both asked in Step 1:
   - **Minimum iOS 26.5** (default). If the owner keeps 26.0–26.4 instead, Step 1 grows a notification path (slice F), and Steps 2 and 3 keep their "below 26.5" items. Under the default those items are deleted, and each step says so.
   - **Languages for the friends beta** (EN only, or EN + DE). Steps 3, 4 and 6 follow this answer; none of them asks it again.
5. **The owner checklists use plain observations** (what he taps, what he sees, a screenshot). Developer checks (cold or warm start, Info.plist, debug timers) are in a separate "developer checks (Mac)" list.

## Overview

| # | Step | Goal (one line) | Covers feedback | Size | Depends on | Status |
|---|---|---|---|---|---|---|
| 1 | **Shield → app flow works** | "Get help" on every block screen opens Ungoon on the right screen; Nudge pause and Commit wait + reason happen in the app; opening lifts the block for 10 min and the block comes back by itself | 3 (+ part of 1, 6) | M (L if iOS 26.0–26.4 is kept) | — | **shipped in TestFlight build 2 — merged into `main`** (branch `round1`, merge `09299ea`, 2026-12-06). Mac compile + tests (549 app / 381 core) and build 2 archive: log `docs/log/2026-12-05-mac-round1.md`. Owner's build 2 checklist done 2026-12-07 (per-check results not logged). Build 4 phone checks pass 2026-12-09: Get help opens the app, no false "Protection is off" after cold starts ([[research/weekly-log]] 2026-12-09; checklist in `docs/log/2026-12-08-mac-build4.md`). PF-10 / G11 device notes not yet written. NUC gate 2026-12-05: UngoonCore 250 tests, app typecheck 228 tests, `verify.sh` — log `docs/log/2026-12-05-round1-step1.md` |
| 1b | *Optional:* on-shield pause spike | Test whether "Open anyway" can work on the block screen itself (`.defer`, two taps) | 3 | S (spike) | 1 (run after Step 1's device test) | planned |
| 2 | **Home first, partner-only path, fixed 36 h** | New users reach Home without being forced through modules or a timer; supporters get a short path; Screen Time is asked only when first needed; check-in fixed at 36 h with no setting | 10, 12 | L (2A S · 2B M · 2C S/M) | 1 | **shipped in TestFlight build 2 — merged into `main`** (branch `round1`, merge `09299ea`, 2026-12-06; Mac log `docs/log/2026-12-05-mac-round1.md`; owner's build 2 checklist done 2026-12-07, per-check results not logged). Real-partner checks became possible with Step 2D: build 7 two-phone test 2026-12-11/12 — pairing PASS; partner page / 36 h line FAIL (no module states uploaded), fixed in build 8, which the owner accepted without the second-phone re-test (log `docs/log/2026-12-11-build7-phone-test.md`). ON-8 / TA-3a device notes not yet written. NUC gate 2026-12-05: UngoonCore 256, app typecheck 299, `verify.sh` pgTAP 330 / Deno 49 / OpenAPI lint — log `docs/log/2026-12-05-round1-step2.md` |
| 2D | *Conditional:* real partner connection | Real pairing, partner screens, 36 h alert, push, unlock requests (S8/S9) on two real phones | 10, 12, 13 (partner parts) | L | 2 | **done 2026-12-13** — merged into `main` (PR #12, `1831836`). Build 7 two-phone test 2026-12-11/12 (log `docs/log/2026-12-11-build7-phone-test.md`); build 8 (module states on the Partner page, partner-back PA-7, Requests list P9, Safari setup prompt WB-7, shield label fix, 10-min gap only between unlock requests) built + signed on GitHub's Macs, backend deployed 2026-12-12; owner accepted build 8 without the second-phone re-test (SE unavailable). Open for the App Store: Apple token revocation on account delete (`revoke-apple` deployed 2026-12-13, app side in build 9; no new key or secret needed, it reuses the APNs key, [[03 Tech Architecture]] §8.1). Earlier: build 7 on TestFlight 2026-12-11; built on NUC (build 6), backend deployed 2026-12-10 (code on `round1` / `nuc/build6`, commit `3d77b73` + build-5 merge `77aa859`; Linux gate green: UngoonCore 542, app 785, pgTAP 618, Deno 57, `verify.sh` exit 0; privacy review PASS). Sign in with Apple only; Apple token revocation on delete = App Store blocker. Plan `docs/archive/PLAN-BUILD6-NUC.md`, Mac hand-off `docs/archive/MAC-HANDOFF-BUILD6.md` |
| 3 | **One Get help everywhere** | One help screen (X1 · Get help) from every place; helplines for every module; "Get through the urge" with a yes/no outcome | 4, 6, 7, 13 | M | 1 (2D for partner parts) | **shipped in TestFlight build 2 — merged into `main`** (branch `round1`, merge `09299ea`, 2026-12-06; Mac log `docs/log/2026-12-05-mac-round1.md`; owner's build 2 checklist done 2026-12-07, per-check results not logged). On-device check 5 (partner push) became possible with Step 2D (builds 6–8); a device result is not logged. NUC gate 2026-12-05: UngoonCore 280, app typecheck 354, `verify.sh` pgTAP 330 / Deno 50 / OpenAPI lint, incl. `check-no-sos.sh` + `check-helplines-fresh.sh` — log `docs/log/2026-12-05-round1-step3.md` |
| 4 | **Website blocking** | Gambling list actually filled (40 sites, Swiss legal first); M9 screen; the picker's website list explained; local VPN question answered by the owner (no, 2026-12-13) | 5 | M | 1, 2 (copy aligned with 3) | **shipped in TestFlight build 2 — merged into `main`** (VPN-independent parts only; branch `round1`, merge `09299ea`, 2026-12-06; Mac log `docs/log/2026-12-05-mac-round1.md`; owner's build 2 checklist done 2026-12-07, per-check results not logged). Decision 2 = (A) and 40 + 10 decided overnight 2026-12-05; **4.1 decided 2026-12-13: no local VPN, URL filter later** (PF-32); account type **Individual** (2026-12-07). Built together with **B1** (see its row). Still open: the PF-13 device results (all rows "pending" in [[research/platform-facts]]). NUC gate 2026-12-05: UngoonCore 330, app typecheck 408, `verify.sh` pgTAP 330 / Deno 50 / OpenAPI lint; `backend/` and `api/` unchanged — log `docs/log/2026-12-05-round1-step4.md` |
| 5 | **New look** | One direction picked; shared tokens; readable block screens; one level-symbol family; new icon | 1, 2, 9, 11 | L (in slices) | per slice: 5a/5b —; 5c 1 + 3; 5d/5f 2; 5e 3; 5g — | **shipped in TestFlight build 3 (uploaded 2026-12-07) — merged into `main`** (merge `70f1583`; Mac log `docs/log/2026-12-06-mac-step5.md`; T7 + system body text went into build 4). Build 3 phone-check results and the block-screen default style (Hearth or "Off") are not recorded. Built on NUC 2026-12-06, committed on branch `round1`; direction **A "Hearth"** picked by the owner 2026-12-06. Slices: Hearth tokens in UngoonCore (interim teal / blue gone) · levels as three dots · the mark (open ring with a dot, `BrandMarkGeometry`, `BrandMarkRenderer`) · light Mist Hearth block screen with a Sage "Close" · app-wide look (Oat ground, cards, SF Pro Rounded type, Get help in Ember) · X2 always dark (`.preferredColorScheme` on the cover) · AccentColor Sage via `gen-colorsets.sh` · app icon via `gen-appicon.sh` (Any / Dark / Tinted) · TestFlight debug switch Hearth · B · C · Plain · build number 3 · copy "never sent to {{APP}}" instead of "stays on this phone" (O1-Page2, M9, M1/M2 Custom name, X4, S6, M7, T2; PRD PR-2). Review fixes 2026-12-06: M4 Sage check + KindIcon header, M7 counter without orange (NFR-8), Home mark without glass capsule. Linux gate green: UngoonCore 394 tests, app typecheck 529 tests, `check-no-sos` / `check-privacy-allowlist` / `check-why-media-guards`, String Catalog 707 keys all with German; `backend/` and `api/` unchanged, nothing deployed. **Mac done 2026-12-07:** compile, xcodegen, walk in 6 modes (253 screens, 578 app / 394 core tests, 0 warnings), icon check, archive of build 3 — Mac log `docs/log/2026-12-06-mac-step5.md`; hand-off `docs/archive/MAC-HANDOFF-STEP5.md`, NUC log `docs/log/2026-12-06-round1-step5.md`. **Still open:** the PF-33 device checks (not recorded). Second review round 2026-12-06: explicit colour scheme on the Get help cover (phone scheme passed in, no nil reset), dark error red #FF8A80 (NFR-8 on Cocoa), O1-Page2 "never sent to {{APP}}'s servers", toolbar buttons stay system (§2.2); app typecheck now 530 tests. Final gate 2026-12-06: UngoonCore 394, app typecheck 530, `verify.sh` pgTAP 330 / Deno 50 / OpenAPI lint (spec mirror in sync), no Supabase containers left. Earlier prep (2026-12-05, before the pick): candidate sets A / B / C, picture board [picture board](https://claude.ai/artifact/CaTtxMygRm4bmSoESehnFJ), log `docs/log/2026-12-05-round1-step5-prep.md` |
| 6 | **Photos and videos in your why** | Pick photos and short videos for your why; stored only on this phone; shown in Get help | 8 | M | 1, 3 | **shipped in TestFlight build 2 — merged into `main`** (branch `round1`, merge `09299ea`, 2026-12-06; specs applied 2026-12-05; decisions 6.1 = a, 6.2 = yes, decided overnight; erase screen is `T7-EraseNotes`, not T4; PF-34 written; code in four slices 6A–6D). Mac compile + AppTests + previews done (log `docs/log/2026-12-05-mac-round1.md`; AirPlay turned off for why videos). Owner's build 2 checklist done 2026-12-07, per-check results not logged. **Still open:** PF-34 device notes (import times, file sizes, blur check). NUC gate: UngoonCore 345, app typecheck 484, `verify.sh` incl. `check-why-media-guards.sh` — log `docs/log/2026-12-05-round1-step6.md` |
| 7 | **Big website list (Safari content blocker)** — [[09 Step 7 Safari blocker]] | ~47,000 porn and gambling sites (careful porn list + Swiss ESBK/Gespa) blocked in Safari by an on-device content blocker; VPN-proof, no server, €0; Ungoon never learns which sites. **Apple URL filter ([[08 Step 7 URL filter]]) deferred to a later update** (owner, 2026-12-07) | 5 (owner chose the Safari content blocker, 2026-12-07) | M (no Apple onboarding) | 4, B1 | **shipped in TestFlight build 5 (uploaded by the owner 2026-12-09) — merged into `main`** (via the build 5 merge `77aa859` and PR #12 `1831836`). Slices 1–4 built 2026-12-09 on the Mac (branch `mac/2026-12-09-build5`; the NUC's duplicate build was discarded, its fixes ported in `ca6dd96`); issue 11 built in the same build (`5774b9b`); logs `docs/log/2026-12-09-mac-build5.md`, `docs/log/2026-12-09-mac-build5-archive.md`. Backend part deployed to the hosted project 2026-12-10 (with build 6). Build 7 two-phone test 2026-12-12: the Safari extension switch is greyed out while a web filter is on, so checklist step 9 needs the alternate test (log `docs/log/2026-12-11-build7-phone-test.md`); other build 5 device results not logged. Owner decisions 2026-12-09: [[09 Step 7 Safari blocker]] §13. Apple's URL filter = lane U in [[10 Round 2 to release]] (ships 1.1) |
| R | Side item: "rune" | Identify the repo, answer the owner, close feedback #14 | 14 | XS | — | planned |
| B1 | Backlog: token expiry refresh | A blocked app or site must not silently stop being blocked after some days | (found in research) | S | 4 | **shipped in TestFlight build 2 with Step 4 — merged into `main`** (branch `round1`, merge `09299ea`; PRD MO-7, Flows FL-10 6a; daily refresh fallback and re-basing of open weakenings added in review). Mac compile 2026-12-06: `TokenExpiryMessage` and the three `refresh(_:)` overloads exist as written; the observer stays name-based (log `docs/log/2026-12-05-mac-round1.md`). Device points still **UNVERIFIED**: the observer fires on iOS; refreshed tokens are usable and survive the `FamilyActivitySelection` property-list round trip; no false "Re-pick needed" on the first launch after the update — log `docs/log/2026-12-05-round1-step4.md` |

**Already decided by the owner (2026-12-05), not asked again:** Home first (no forced module or timer; partner-only path) · check-in fixed at 36 h with no setting · one consistent "Get help" entry everywhere · why-media stays on the device · one step at a time.

## Shared conventions (fixed now, so steps do not collide)

> [!important] These settle naming, IDs and ownership questions between steps. Spec-keeper applies them in step order.

**Screen IDs.** The help screen is **X1 · Get help** from Step 1 on. S7 is never re-specified: it becomes a redirect note ("merged into X1-Shield-*"). X6 becomes the "Reach someone" block inside X1 (Step 3). Step 1 writes the shield states with their final names:

| Old / draft name | Final ID (written in Step 1) | Built in |
|---|---|---|
| S7-NudgeOpen | X1-Shield-Nudge | Step 1 |
| S7-NudgeCapReached | X1-Shield-CapReached | Step 1 |
| S7-CommitStart | X1-Shield-Commit | Step 1 |
| S7-Locked / S7-LockActive | X1-Shield-Lockdown-Solo / X1-Shield-LockActive | Step 1 |
| S7-RequestPending, S7-Paired | X1-Shield-Lockdown-Paired | Step 1 (disabled card until 2D + S8) |
| S7-Generic (slot not found, PF-09) | X1-Shield-Generic | Step 1 |
| X1 (SOS hub) | X1-Home-Paired / X1-Home-Solo | Step 3 |
| new Nudge pause | **S10** (next free S-ID; spec-keeper confirms) | Step 1 |

**Code names.** `App/Sources/Features/Help/` from Step 1 (`GetHelpView`, `GetHelpStore`). Routing is one root cover: `helpPresentation: HelpContext?` with `HelpOrigin` (`.shield(ShieldHandoff)` in Step 1; `.home`, `.settings`, `.module`, `.weakeningGate` added in Step 3). The hand-off kind is one case, `.getHelp`. Step 3 extends these files; it does not rename `SOSStore` onto the same name. The shield label is one constant, `ShieldCopy.getHelp`, in `Extensions/Shared`.

**Applying shields.** Step 1 creates `ShieldApplier` in `Extensions/Shared`, used by the app, the Monitor extension's re-shield and the self-check. Step 2's `FirstProtectionApplyStore` calls the adapter, which uses `ShieldApplier`; it never writes ManagedSettings itself. `ShieldApplier`, `openSession` and `endSession` touch only the per-slot shield stores (applications, web domains, categories). They **never** touch the `ungoon.web` store (adult filter, gambling list, own sites). A test checks that re-shielding leaves `webContent.blockedByFilter` unchanged.

**TestFlight debug row.** TestFlight builds are Release builds, so DEBUG-only switches never reach the owner's phone. Step 1 adds one hidden **Settings > Debug** row, compiled only under a `DEBUG_TESTFLIGHT` flag (TestFlight configuration only, never App Store). Rows: "Opens left today = 0" (Step 1), "Check-in reminder after 2 min" (Step 2), "Block-screen style Hearth · B · C · Plain" (Step 5). Removed before the first App Store build.

**Private on-device journal.** One definition in PRD PR-4: why text, why media, Commit reasons (Step 1) and urge answers (Step 3). All stay on the device (D7, PR-2). One erase function in AppModel covers all of them (built in Step 6, with a test that the snapshot holds none of them afterwards).

**Privacy blur.** One shared view modifier, applied inside the root of every full-screen cover or sheet that can show private content (X1, X4, the media viewer), not only on RootView (built in Step 6).

**Platform-fact IDs.** Allocated now, in step order: **PF-32** local VPN (Step 4) · **PF-33** shield rendering (Step 5) · **PF-34** why-media pipeline (Step 6) · **PF-35** Screen Time passcode lock (parked, from Step 2). The token-expiry note belongs to PF-07 (Step 4); Step 1 links to it. PF-12 edits happen in step order (1, then 3, then 5).

**App Review note.** Because "Get help" is also how you open a Nudge or Commit app on purpose, every TestFlight and App Store submission carries a reviewer note: "The block screen's 'Get help' button opens Ungoon. The first card lets the user open the app after a pause (Nudge) or a wait plus a reason (Commit); below it are tools for a strong urge and helplines." The X1 top card's title says it plainly: "Open {Module} after a pause".

---

## Step 1 — Shield → app flow works

**Covers:** feedback #3 (and the label part of #6; a code-drawn icon is an interim fix for #1). **Size:** M (L if iOS 26.0–26.4 is kept). **Depends on:** nothing. **Research:** [[research/round1/shield-flow]].

### Goal

On the owner's iPhone (iOS 27), tapping "Get help" on any block screen opens Ungoon on a help screen that matches the block. From there the user can do what the block promised: Nudge = a short pause, then open; Commit = wait, then write one sentence, then open; Lockdown = help, the lock date, and (once Step 2D exists) asking the partner. Opening lifts the block for 10 minutes, and the block comes back by itself.

Why it fails today (verified by reading the code, HEAD 91da599): the ShieldAction extension never returns `.openParentalControlsApp` (`ShieldActionExtension.swift:39-84`); it posts a notification without a payload and closes. The app routes Commit and Nudge hand-offs to the ordinary module page (`AppModel.swift:884-899`). The Nudge pause screen and the Commit reason screen do not exist, and nothing ever lifts a block (`UnlockEngine.decide` is not used by any view). That is why "the notification tap does nothing".

Scope rule: only what makes the path work end to end. The on-shield two-tap pause is Step 1b. The help screen is kept minimal so Step 3 can extend it. Styling waits for Step 5.

### Owner decisions (at most 3)

1. **Languages for the friends beta.** (a) English only; (b) English + German. *Recommendation: (b).* Your testers are in Basel and the helplines are German-speaking. Cost: every new screen needs German text that you read once. (This closes PRD line 605, which proposes EN + DE.)
2. **"Get help" is also the way to open an app on purpose.** Every block screen says "Close" and "Get help" (already decided). To open Instagram on purpose you tap **Get help**, then "Pause, then open", then open Instagram again. Is that OK, or should the button say something like "Get help / Open"? *Recommendation: keep "Get help".* The first card on the help screen is titled "Open Social after a pause", so the way in is obvious once you are there.
3. **Commit wait.** While you wait you must keep Ungoon open. If you leave for more than 10 minutes, the wait starts again. OK? *Recommendation: yes.* It stops "start the wait, go back to the game, come back later".

**We will do this unless you say otherwise:**
- **Minimum iOS 26.5.** On 26.5 and newer the block screen opens Ungoon directly, with no notification. Your phone runs iOS 27 and updates are free. If a tester can't update, we add the notification path later (slice F).
- Times and limits stay as they are in the rules code (`RuleConstants`): Nudge pause 8 s; Nudge opens per day = `RuleConstants` daily cap (the help screen shows "N opens left today", always read from that constant); Commit wait 30 s for the first open of the day, then 1, 2, 4, 8 and 15 minutes; reason at least 15 characters; every open lasts 10 minutes; Commit's allowance-used extension is 5 minutes.
- Opening lifts the block only for the app or website you tapped. If the block came from a whole category (for example "Social Networking"), the whole category opens, because iOS only tells us the category.
- The Nudge pause happens in Ungoon. Pausing on the block screen itself is tried later in Step 1b.
- Plain information, not a question: after the pause or wait, you open the app again from your Home Screen yourself. iPhone does not let Ungoon jump back into it. The done screen says "Open Social from your Home Screen. It stays open until 14:13." (it names the module, not the app).
- The block screen shows no note or photo. FL-03's "why excerpt on the shield" is **closed in this step**; your why is one tap away in Get help.

### Spec changes

All through spec-keeper, after the answers, 05 User Flows §1 first.
- **05 User Flows G2:** with 26.5+, delete "repo targets 26.0, both paths ship". Add: every hand-off record has a unique id; the app routes by id, never by slot.
- **G3:** submenus are iOS **26.4**, not iOS 27 (PF-12 correction). The S1–S3 secondary button is always "Get help" (`ShieldCopy.getHelp`).
- **G5 and S5:** "not used on 26.5+" (or, if 26.0–26.4 is kept: the notification carries only the hand-off id, and the extension waits for `add()` to finish before calling the completion handler).
- **G11:** name the re-shield mechanism: a one-off DeviceActivity schedule that starts when the open ends, at least 15 minutes long (`intervalTooShort`; the 15-min figure is **UNVERIFIED**, forum 783153). The Monitor extension re-applies the block when the interval starts. The app's self-check on every foreground is the safety net. Mark as the PF-18 reliability risk.
- **S1/S2/S3:** one state per level for Step 1: title, subtitle, "Close", "Get help". Subtitles may read app-written state from the App Group: "No opens left today" (S1-CapReached), "Locked until 3 Mar, 14:00" (S3-LockedUntil), "Request sent at 14:02" (S3-RequestPending). S1-Waiting/Ready and S2-Cooling/Ready move to "Step 1b, parked".
- **S6** becomes "Commit wait + reason (in the app)": S6-Cooling (counts only while Ungoon is in front; LV-4 leave-and-return rule unchanged), S6-Entry, S6-TooShort, S6-Done, S6-AllowanceUsed (5-min extension, LV-6). S6-Expired is dropped (the app owns the timer).
- **S7** becomes a redirect to **X1 · Get help**; write the X1-Shield-* states from the [ID table](#shared-conventions-fixed-now-so-steps-do-not-collide). Below the top card: "Get through the urge (10 min)" → X2, "Read my why" → X4, helplines (X6 content) for **every** module.
- **New S10 · Nudge pause:** S10-Breathing (8 s), S10-Ready ("Open for 10 min · N opens left today"), S10-Done.
- **FL-03 / FL-04 / FL-05:** rewrite to "shield → Get help → `.openParentalControlsApp` → X1 → S10 / S6 / (S8 later)". FL-03 step 1: remove the why excerpt (closed, see above).
- **Q4:** "parked (Step 1b)".
- **04 PRD:** LV-2 (pause in the app), LV-4 (cooldown counts while Ungoon is open), LV-5 (reason typed in S6, stored on the device only, PR-2; part of the private journal), UR-1 (entry via X1), SO-1 (same "Get help" entry on every level). Rule constants unchanged. Close line 605 with the language answer.
- **06 Wireframes §6:** S1–S3 with "Close / Get help"; new S6, X1-Shield-* and S10 wireframes; S5 marked "26.0–26.4 only" or removed.
- **03 Tech Architecture §4.5 and §6.1:** App Group keys `shield.handoffs` v2 (with id), `shield.session.<slot>`, `shield.subtitleState.<slot>`; deployment target 26.5; ADR note: ScreenTimeAdapter gains `openSession` / `endSession`.

### iOS changes

- **Slice A — hand-off record v2** (`Extensions/Shared/ShieldSharedState.swift`, `App/Sources/Model/ShieldHandoff.swift`): add `id: UUID` (old records decode with `decodeIfPresent` and get an id); `slot` becomes optional so an unmatched token still hands off; `target: Data?` holds the opaque token (App Group only, never in the snapshot or any Outbound payload, D7); `HandoffKind` collapses to `.getHelp` (old raw values still decode).
- **Slice A — pure policy in UngoonCore:** `ShieldButtonPolicy.outcome(for:directOpenAvailable:)` → `.close / .openApp / .notifyThenClose / .redraw`; submenu cases map to `.close`. Testable on Linux.
- **Slice A — ShieldAction extension:** primary → `.close`; secondary → write the hand-off first (synchronous), then `.openParentalControlsApp` under `if #available(iOS 26.5, *)`; all three submenu cases → `.close`; slot nil no longer closes silently. Fix the "iOS 27" comment. Delete `postHandoffNotification` (default) or move it to slice F.
- **Slice A — ShieldConfiguration extension:** secondary = `ShieldCopy.getHelp` on every level; titles "{Module}: pause first" / "{Module}: wait, then say why" / "{Module} is locked" (never "Pause" on Commit); subtitles read `shield.subtitleState.<slot>` (read only; writes from this extension are reportedly dropped, **UNVERIFIED**). Interim icon fix for #1: a **code-drawn** `.alwaysOriginal` image (a fixed-colour SF Symbol rendered to a `UIImage`, no asset), so Step 5c only swaps the drawing.
- **Slice B — routing** (`AppModel.swift`, `RootView.swift`): `takeShieldHandoffsNow()` runs at the top of `refresh()` (after the stored-state guard and `rollOverDays()`, before any network call) and in `launch()` before the first await. `helpPresentation: HelpContext?` (Identifiable by hand-off id, so the same module twice presents twice) replaces `handoffSlot`; remove `HomeStore.handoffDetail`, the `navigationDestination` at `M1HomeView.swift:79` and `clearHandoff`. RootView shows one `.fullScreenCover(item: $model.helpPresentation)`; routes wait until `onboardingComplete`. Keep the 10-minute stale filter. The existing SOS cover is folded into the same `helpPresentation` (no second cover, no dismiss-then-set workaround).
- **Slice C — X1-Shield (Get help, minimal):** `Features/Help/GetHelpView.swift` + `GetHelpStore.swift`. The top card comes from `UnlockEngine.decide` (its first real use): Nudge → "Open Social after a pause · N opens left today" → S10; cap reached → "No opens left today. It resets at midnight."; Commit → "Wait {n}, then write one sentence. Then it opens for 10 min." → S6; Lockdown paired → "Ask {partner} to open it", **disabled** with "Partner requests arrive in a later build" until Step 2D builds S8/S9; Lockdown solo → "Locked until 3 Mar, 14:00"; open → "Social is open until 14:13"; slot nil → "This block needs a refresh. Re-pick its apps in Ungoon." Rows below: "Get through the urge (10 min)", "Read my why", helplines for every module (pass `true` from here; Step 3 removes the flag). A `#Preview` per state.
- **Slice D — S10 and S6** (`Features/Help/NudgePauseView.swift`, `CommitReasonView.swift` + stores): S10 reuses `BreathingGuide`; "Open for 10 min" stays disabled until the pause is over; it calls `AppModel.openNudgeSession(route:)` (counts the open, lifts). S6 uses `CooldownRun` from `CommitCooldown.cooldown(forOpenIndex:)`, persisted per slot, paused on background and resumed on active; shows "Ready at 14:03" and a live countdown; then a text field with a live character count (≥ 15 trimmed characters); submit → `AppModel.openCommitSession(route:reason:)`; the reason stays in the snapshot only.
- **Slice E — lifting and re-shield behind the adapter seam:** `ScreenTimeAdapter.openSession(_ request: SessionRequest)` and `endSession(for:)`. Real adapter: remove only that token from the slot's store (no token → clear the module's store); write `shield.session.<slot>`; `stopMonitoring` then `startMonitoring(DeviceActivityName("ungoon.reshield.\(slot)"))` with a non-repeating schedule from `until`, ≥ 15 min; log errors. Monitor extension `intervalDidStart` for `ungoon.reshield.*` re-applies the slot through `ShieldApplier`, clears the session key and records a heartbeat. App self-check re-applies any expired session. The fake adapter records sessions for tests.
- **TestFlight debug row** (see shared conventions): "Opens left today = 0".
- **Slice F — only if 26.0–26.4 is kept:** notification with `identifier = handoff.id`, `userInfo["handoffID"]`, body "Tap for help."; completion only after `add` finishes (2-s timeout fallback); new `AppDelegate` as notification delegate; G5 copy when notifications are off; O7-ShieldHandoff pre-prompt kept only here.
- **project.yml / project.screentime.yml:** deployment target `26.5` for the app and all three extensions; bump `CURRENT_PROJECT_VERSION`; string catalog keys added (EN, plus DE if decision 1 = b); remove "Take your pause" / "Ready when you are" / "You're not alone".

### Backend / API changes

None. Hand-offs, sessions, reasons, opens and cooldowns are all on the device (D7). No new Outbound payload.

### Tests

- **UngoonCore (NUC, `swift test`):** `ShieldButtonPolicyTests` (primary always closes; secondary opens on 26.5+; submenu closes; notify-below-26.5 only with slice F). `CooldownRunForegroundTests` (background pauses the count; return within 10 min continues; return after 10 min restarts the same step; first open 30 s, then doubling to 15 min). `UnlockDecisionTests` additions for every X1-Shield top card.
- **App (Mac):** hand-off tests rewritten against `helpPresentation` — routes before any network call (suspended `FakePartnerService`), same slot twice presents twice, stale (> 10 min) ignored, nil slot → X1-Shield-Generic, held until `onboardingComplete`, legacy record without id decodes. `GetHelpStoreTests` (opens left, cap hides open, Commit starts the wait, Lockdown solo shows the date, Lockdown paired card disabled, helplines for every module). `CommitReasonStoreTests` (under 15 trimmed characters refused; submit opens 10 min; allowance-used gives 5 min; reason never in any Outbound payload — also in `PayloadPrivacyTests`). `NudgePauseStoreTests` (open disabled until the pause ends; open counts; session carries the target token). `SessionSafetyNetTests` (self-check re-applies an expired session; `endSession` clears the key; **re-shield leaves `webContent.blockedByFilter` unchanged**). Preview snapshots for every new state at default size and AX5. Re-run `AppModelTests` and `FakeRelaunchTests` (refresh order changed).

### On-device checks (owner, TestFlight, iOS 27)

Setup: Social at Nudge (with Instagram), Gaming at Commit, Gambling at Lockdown without a partner. Notifications for Ungoon **off**.
1. Open Instagram: the block screen says "Social: pause first" with "Close" and "Get help". The icon is clearly visible.
2. Tap "Get help": Ungoon opens straight on the help screen (no notification). The first card says "Open Social after a pause". Take a screenshot.
3. Tap it: about 8 seconds of breathing, then "Open for 10 min · N opens left today". Tap it, read "Open Social from your Home Screen…", open Instagram from the Home Screen: no block.
4. Leave Ungoon closed for 10–15 minutes. Instagram is blocked again. **Write down the minute it came back.**
5. Open Instagram and tap "Get help" twice in a row (go back to Instagram in between): the help screen appears both times, never a settings page.
6. Open Instagram a second time on the same day: the "opens left" number went down by one.
7. In Settings > Debug, set "Opens left today = 0". Open Instagram → "Get help": the card says "No opens left today" and has no open button.
8. Gaming: "Get help" → "Start the wait" (30 s the first time). Switch away for 1 minute and come back: the timer did not count while you were away. Write a few letters: you are told it's too short. Write a proper sentence: "Open for 10 min". The game opens from the Home Screen.
9. Gaming a second time that day: the wait is now 1 minute.
10. Gambling: "Get help" → "Locked until …" plus "Get through the urge", "Read my why" and helplines (SOS Spielsucht visible). There is no way to open it.
11. If "Get help" ever does not open Ungoon: screenshot the block screen and note your iOS version.

### Developer checks (Mac)

- Note for checks 2 and 5 whether Ungoon cold-started or resumed, and whether Instagram was closed or left in the background (`.openParentalControlsApp` behaviour is undocumented).
- Build both specs (simulator with fakes; device with `project.screentime.yml`); full test plan; screenshots of X1-Shield-*, S6, S10 in light, dark and AX5.
- One-off SDK check: grep `ManagedSettings.swiftinterface` in the Xcode 27.2 iPhoneOS SDK for `ShieldActionResponse` / `ShieldAction` cases with `@available(iOS 27` (docs show none; **UNVERIFIED** for the SDK).

### NUC vs Mac

- **NUC:** spec edits (spec-keeper); UngoonCore (`ShieldButtonPolicy`, `SessionRequest`, adapter protocol, fake adapter, tests with Swift 6.4.2); drafting the app and extension Swift (cannot compile on Linux); weekly log.
- **Mac (Xcode 27.2):** xcodegen for both specs and the deployment-target bump; simulator build and tests (ios-build-verify / MobileBuildMCP); SDK grep; signing, archive, TestFlight upload.
- **Owner:** 3 answers; on-device checklist with screenshots and the minute the block came back.

### Risks

- `.openParentalControlsApp` under **individual** authorization is not confirmed by Apple; the docs say "parental controls app". Evidence: one sec shipped it in v5.2.6 (App Store release notes, verified) — **UNVERIFIED** for Ungoon until check 2 passes. If it fails, slice F becomes mandatory even on 26.5+; its design is ready.
- Re-shield reliability (G11 / PF-18): the 15-minute minimum and the "re-calling `startMonitoring` on a live name breaks `intervalDidStart`" reports are **UNVERIFIED** forum reports. If the timer misses, an open stays open until the next Ungoon foreground. Check 4 measures this; a bad result undermines the product.
- Lifting a single app relies on tokens surviving the round-trip through the App Group. Tokens can expire on iOS 26.5+ (`TokenExpiryMessage`, verified API; see PF-07 / B1). Fallback: lift the whole module's store.
- "Get help" doubles as "open on purpose" (decision 2). Mitigations: the explicit top-card title, one label constant, the App Review note.
- Shield text can be stale until iOS re-asks the extension (forum 716340 / 766643, **UNVERIFIED**). Numbers the user relies on live in X1, not on the block screen.
- `refresh()` returns early while the snapshot is unreadable (device locked). Hand-off reading must not depend on the snapshot; it reads the App Group.

### Close-out

Update the Step 1 row; weekly log; write the device result into PF-10 ("works on iOS 27 with individual authorization: yes/no") and G11 (minute the block came back); decide with the owner whether to run Step 1b.

---

## Step 1b — Optional: on-shield pause spike

**Trigger:** after Step 1's device test, decided with the owner. **Size:** S (spike, one TestFlight build). **Depends on:** 1.

**Goal:** find out whether a Nudge pause can happen on the block screen itself: tap "Open anyway", the block screen redraws (`.defer`) as "Breathe… tap again in a few seconds", a second tap ~8 s later lifts the block — without switching to Ungoon. Commit could show "Ready at 14:03" the same way.

**What the spike tests on the owner's phone:** does `.defer` redraw reliably on iOS 27; can the ShieldAction extension lift the block and start the re-shield schedule by itself (Q4); does the shield read fresh App Group state on redraw (forum 716340 / 766643: cached text, **UNVERIFIED**). If all three hold, S1-Waiting/S1-Ready and S2-Cooling are specified and built as a normal step; otherwise Q4 is closed as "not possible" and the in-app pause stays.

**Owner question (only if the spike works):** "Do you want the pause on the block screen itself, or keep it in Ungoon?"

**Close-out:** record the result in Q4, PF-12 and this row.

---

## Step 2 — Home first, partner-only path, fixed 36 h check-in

**Covers:** feedback #10, #12. **Size:** L, in slices — 2A specs (S), 2B Home first + just-in-time Screen Time + supporter path (M), 2C fixed 36 h (S/M). Each slice can be its own TestFlight build. **Depends on:** 1. **Research:** [[research/round1/home-first]].

### Goal

On first launch a new user reaches Home in a few taps. No Screen Time prompt, no module setup and no lock-period timer is forced on them. Someone who only wants to support a friend gets a short path (enter code → sign in → confirm → Supporter Home) and never sees Screen Time or blocking screens. Screen Time access is asked "just in time", the first time the user protects something. The check-in alert is fixed at 36 h everywhere: no setting, and the server rejects any change.

### Owner decisions (at most 3)

1. **What comes right after the intro pages?** You asked for Home first. (B) Straight to Home, which shows "Protect your first app", "Add a partner" and "Supporting a friend? Enter a code". (A) One extra question first ("I want to cut back" / "I'm here to support a friend"), so supporters skip the blocking cards. *Recommendation: (B), because it is exactly what you asked for.* A adds a screen you did not ask for; pick it only if you want supporters to never see the blocking cards.
2. **The partner feature in the test app is pretend today.** Do you want to test with a real friend in the next build (about 1 extra week of work), or wait? *Recommendation: now.* Until it is built, pairing, the 36 h alert, "Message partner" and "Ask partner to unlock" cannot be tried on real phones. If you choose "wait", it becomes its own Step 2D before Step 3.
3. **Two safety additions to the fixed 36 h** (you asked for fixed 36 h with no setting; that is done either way). (a) No "hasn't checked in" alert to your partner before you have turned on any blocking. (b) A reminder on your phone about 6 h before the alert: "Open Ungoon so Ben knows you're okay." Yes / no to each? *Recommendation: yes to both.* Without (b), not opening the app for a day and a half sends your partner a scary false alarm.

**We will do this unless you say otherwise:**
- "Protect your first app" is the top card; "Add a partner" sits right under it with "With a partner, Gambling and Porn need no lock period".
- Supporters get the same "Get help" button as everyone (already decided: one consistent entry). Same label and destination; on the Supporter Home it may be drawn smaller (`GetHelpButton` style parameter), never hidden.
- Partners see the 36 h as plain information: "Ana's phone checks in at least every 36 h". *(Superseded 2026-12-05 by the PRD TA-3 review fix: "You're alerted if there's no check-in for 36 h", because the old wording promised phone timing, TA-3b.)*
- Invites use the 6-character code (copy, paste, type). *(Spec-keeper 2026-12-05: the built code is **8** characters, PA-1 and `create_invite`; specs keep 8.)* Links that open the app need a domain you own plus extra setup, so they come later. *Quick fact to send us:* do you own `ungoon.app`?
- The explanation screen before Apple's Screen Time prompt has one button, "Continue". You can still swipe it away to go back to Home.

### Spec changes

Order: 05 User Flows §1 first, then PRD, Wireframes, Tech Architecture, Brief, OpenAPI, INDEX.
- **05 §1 inventory:** O1 shrinks from 3 to 2 pages (the old page 3 honesty text moves to O2-PreAlert). Add **O2-PreAlert** (one "Continue" button; swipe-dismiss allowed, returns to Home). Add **O7-Partner** (notification ask for supporters, same one-button rule). Add **M1-Start** (no modules, not supporting anyone; three cards), **M1-Supporter** (no modules, supports ≥ 1 friend), **M1-NeedsAccess** (amber; module saved, Screen Time never approved). **M1-NoAccess** (red) only for "approved, then revoked" (T6). Retire M1-Empty and **T3** (check-in setting). Only if decision 1 = A: add **O0 · What brings you here?**.
- **FL-01** rewritten: O1 (2 pages) → Home (B) or O0 (A). **Every first-run outcome** (finish intro, cut back, support, skip) sets `onboardingComplete = true` and `firstRunIntent`.
- **New FL-01b "First protection (just in time)":** tapping "Protect your first app", "+", "Pick apps" or "Turn on" while Screen Time is not approved → O2-PreAlert → Apple's prompt. Allow → add module → M3 picker → apply + self-check for that module. Don't Allow → O3-Denied as a sheet; module saved as "needs access". Error → O2-Error. Never branch on `.denied` alone (a forum report says "Don't Allow" can leave `.notDetermined`, **UNVERIFIED**, forum 747915). With iOS 26.5+ (Step 1 default), **O7-ShieldHandoff is deleted** (no notifications are needed for block screens).
- **FL-09 supporter variant:** "Supporting a friend? Enter a code" (or O0 "support") → P4-Entry (code field + Paste button + "I don't have a code yet") → P2 sign in → P4-Confirm "Be {name}'s partner?" → O7-Partner → M1-Supporter.
- **FL-07:** "fixed at 36 h, shown to the partner as information, not settable"; T3 box removed. New steps if decision 3 = yes: device reminder at last heartbeat + 30 h; best-effort background check-in; watchdog skips users whose latest heartbeat has 0 enabled modules.
- **04 PRD:** ON-1 (no authorization at first launch), ON-2, ON-6 ("finish setting up my **first** module"), new **ON-7 Supporter-only start** (*applied 2026-12-05 as **ON-8**: ON-7 is the notification story and IDs are never reused*) (no Screen Time prompt, no module UI, no heartbeats, no T6). TA-3 → "fixed 36 h, not user-changeable; the server rejects changes"; new TA-3a (reminder at +30 h) and TA-3b (best-effort background heartbeat). Update PA-4, ST-4, Q2, PR-1 allowlist text.
- **06 Wireframes:** delete T3 and the T1 "Check-ins" row; P5 keeps "Last check-in … (alert after 36 h)" as information; new O2-PreAlert, O7-Partner, M1-Start, M1-Supporter, M1-NeedsAccess, the P1-NoPartner supporter variant; Lockdown without a partner offers "Add a partner first / Set a lock period / Lower to Commit".
- **03 Tech Architecture:** AR-6, §6.3 (`heartbeat_threshold_hours CHECK (= 36)`, no client grant; `threshold_prev_hours`, `threshold_raised_at` dormant), §7.3 (`threshold_raised` dormant), §8.3 grants, endpoint table, R-6, A4, A9; device pre-alert built (TA-3a).
- **00 Product Brief:** D6, F8, §4 → "fixed 36 h, partner sees it as info"; decision-log line 2026-12-05 for Home first + partner-only.
- **api/openapi.yaml:** threshold removed from ProfileCreate/ProfileUpdate; Profile and PartnerOverview mark it read-only, always 36; watchdog and PATCH descriptions updated; `threshold_raised` marked dormant.
- **INDEX.md:** remove T3, point to TA-3.

### iOS changes

- **Onboarding:** steps become `.explainer(page: 0...1)` → Home (B) or `.intent` (A) → `.supporter(...)`. Authorization, modules, why, applying and result leave the first-run path. `finishIntro()` sets `onboardingComplete = true` and `firstRunIntent` on **every** exit.
- **Supporter flow** (`Features/Onboarding/SupporterOnboardingView.swift`): reuses P4 and P2; SwiftUI `PasteButton` next to the code field (never read the pasteboard on appear); normalise the code (trim, uppercase); ends at O7-Partner → M1-Supporter.
- **AppModel:** persisted `firstRunIntent` and `everApprovedScreenTime` (old snapshots still decode); derived `isSupportingSomeone`.
- **Home variants:** `.start`, `.supporter`, `.needsAccess` added, `.empty` removed. Order: was approved and now not → `.noAccess`; modules but never approved → `.needsAccess`; then the existing protected/failing states; else supporter or start. The "+" button is always visible. New `M1StartCards` and `M1SupporterSection` (friend rows from P5 data, open requests, "Want help for yourself too? Set up ›"). `GetHelpButton` on every variant.
- **`ScreenTimeAccessGate`** (`@Observable`): `requestJustInTime() async -> .approved / .denied / .error / .cancelled`; shows O2PreAlertView as a sheet with exactly one "Continue" (swipe-dismiss → `.cancelled`, back to Home); reuses O3-Denied and O2-Error.
- **Add-module flow:** kind → level → gate → M3 picker → apply + self-check via `FirstProtectionApplyStore`, which calls the adapter (and so Step 1's `ShieldApplier`); it never writes ManagedSettings itself. The module is saved only after targets are picked; on deny it is saved disabled as "needs access". Lockdown without a partner offers three choices.
- **O7:** one "Continue" button; O7-ShieldHandoff trigger deleted (26.5+ default); O7-Partner variant added.
- **36 h cleanup:** delete `T3CheckInsView`, `CheckInsStore`, the T1 row, `setHeartbeatThreshold`; keep `heartbeatThresholdHours` decodable but ignored; `RuleConstants.heartbeatThresholdHours = 36` only (options array removed); remove T3 previews and strings.
- **Check-in reminder** (`App/Sources/Model/CheckInReminder.swift`, TA-3a): after each successful heartbeat, replace one pending notification `ungoon.checkin-reminder` at last heartbeat + 30 h: "Open Ungoon so {partner} knows you're okay." (no app or module name, D7). Only when paired and notifications are allowed; cancelled on unpair. Debug row "Check-in reminder after 2 min".
- **Background heartbeat** (TA-3b): `.backgroundTask(.appRefresh("ch.phish.ungoon.heartbeat"))`; request with `earliestBeginDate` ≈ now + 8 h after each foreground; Info.plist `UIBackgroundModes [fetch]` and `BGTaskSchedulerPermittedIdentifiers`. Copy never promises timing (Apple only guarantees "won't begin sooner", verified).
- Supporters never send heartbeats (unchanged rule: only when they have a partner themselves).
- **If decision 2 = now:** this slice also contains Step 2D's work (see below).

### Backend / API changes

- **Migration `20261205000100_fixed_heartbeat_threshold.sql`:**
  - data + constraint: set every profile to 36, clear `threshold_prev_hours` and `threshold_raised_at`; replace the CHECK with `= 36`; default stays 36;
  - grants: revoke insert/update on `profiles` from `authenticated`, re-grant only `display_name`, `discreet_notifications`, `partner_view` (closes the PostgREST path to 72 h, verified in `20261203000200_rls.sql:75-77`);
  - functions: drop the `profiles_threshold_guard` trigger and its function; `effective_threshold_hours()` returns 36 (same signature, so `watchdog_scan` and `partner_overview` compile unchanged); enum value `threshold_raised` stays dormant (Postgres has no `DROP VALUE`, verified: https://www.postgresql.org/docs/current/sql-altertype.html);
  - if decision 3a = yes: `watchdog_scan()` skips users whose newest heartbeat has 0 enabled modules (a user who never sent a heartbeat after pairing is still alerted at 36 h).
- `backend/privacy-allowlist.json`: threshold stays allowed, comment "constant 36". No Edge Function redeploy unless `validate.ts` changes.
- Deploy: local `supabase start` → `supabase test db` → `supabase stop` (check `ss -tlnp`) → `supabase db push` to project `hwgtpnseprzbciujfzaw` (no real users yet).
- **Backend test hook for the 36 h check (agent-run, service role):** a SQL snippet that moves one test user's latest heartbeat to 37 h ago and calls `watchdog_scan()`. Never shipped in the app.

### Tests

- **pgTAP:** threshold 72 fails the CHECK (23514); default 36; `authenticated` has no column privilege on the threshold; updating it as `authenticated` fails with 42501 and creates no `threshold_raised` event; `effective_threshold_hours` = 36; `partner_overview` returns 36; new `watchdog_skips_zero_module_users` (if 3a); a user with no modules can pair and read `partner_overview`.
- **Deno:** `shared_test.ts` green; fixtures use 36.
- **iOS:** two intro pages; finishing the intro (and the supporter path, and skip) sets `onboardingComplete == true`; cut-back path makes **no** authorization request (`requestAuthorizationCallCount == 0`); Home variant tests (start, supporter, needs access, no access only after revoke, "+" always visible); gate tests (approved → picker, denied → saved disabled, error → O2-Error, not shown when approved, pre-alert has one action and swipe returns `.cancelled`); add-module tests (nothing saved before targets; Lockdown without partner offers three choices; with partner skips them; `FirstProtectionApplyStore` writes through the adapter only); supporter tests (never requests Screen Time, sends no heartbeat, paste normalises, no T6); old snapshot with `heartbeatThresholdHours = 72` decodes; reminder tests (scheduled at +30 h, replaced not duplicated, none when unpaired or denied, cancelled on unpair, text has no app or module name). Preview snapshots for the new screens; T3 previews removed. UngoonCore: threshold is 36 and no options API exists.

### On-device checks (owner)

1. Delete Ungoon and install it again from TestFlight. You see 2 intro pages, then Home. No Screen Time question, no timer.
2. Home shows "Protect your first app", "Add a partner" and "Supporting a friend? Enter a code". No red banner. The "+" button is there.
3. Tap "Protect your first app": one explanation screen with one "Continue", then Apple's Screen Time question. Allow it, pick Gambling and its apps, and you land on Home with Gambling protected.
4. On a second fresh install, tap "Don't Allow": you see an explanation, and Home shows the module as "needs access" in amber (not red). "Allow…" takes you back.
5. Pick Gambling at Lockdown without a partner: you get three choices (add a partner / set a lock period / lower to Commit).
6. Settings has no "Check-ins" row anywhere.
7. In Settings > Debug, turn on "Check-in reminder after 2 min" (paired phone): within a few minutes you get "Open Ungoon so Ben knows you're okay". Opening Ungoon clears it.
8. *(Needs the real partner connection — decision 2 = now, or Step 2D.)* Phone A invites; phone B taps "Supporting a friend?", pastes the code, signs in and confirms. B never sees a Screen Time question and lands on a Home showing A. A gets "Ben is now your partner". On B, A's page shows "Last check-in …" and the 36 h line, with nothing to change.
9. *(Same condition.)* Put phone A (with a module on) in Airplane mode. We move its last check-in back to 37 h ago on the server; phone B gets "A's phone hasn't checked in". Repeat with A having no modules on: B gets nothing (if decision 3a = yes).

If the real partner connection is not built yet, checks 8–9 are covered only by the pgTAP tests until Step 2D; we will tell you so in the build notes.

### Developer checks (Mac)

Build both specs; simulator screenshots of the first-run path(s); check the built Info.plist for `BGTaskSchedulerPermittedIdentifiers`; device-test `PasteButton` shows no paste alert (verified only for `UIPasteControl`, **UNVERIFIED** for SwiftUI).

### NUC vs Mac

- **NUC:** spec edits; OpenAPI; migration + pgTAP + Deno, local Supabase then `db push`; the 36 h test hook (run by the agent); UngoonCore `RuleConstants`; drafting the app Swift.
- **Mac:** xcodegen with the new Info.plist keys; both builds; AppTests; screenshots; (2D) `supabase-swift` SPM, `SupabasePartnerService`, APNs; archive and TestFlight.
- **Owner:** 3 answers; the checklist; a second phone or a friend for checks 8–9.

### Risks

- Home-first users may never protect anything. Mitigation: "Protect your first app" is the top card. Activation is measured only on the device (D7).
- Re-prompt after "Don't Allow" is undocumented (forum 747915, **UNVERIFIED**, iOS 17-era). Whether a never-approved app appears in Settings > Screen Time is also **UNVERIFIED**. Check 4 decides the M1-NeedsAccess copy.
- Pre-alert: HIG says "Include only one button" titled like "Continue" (verified, HIG Privacy). HIG does not say whether the sheet may be swiped away (**UNVERIFIED**); we allow it so a mis-tap never forces the system alert. Reported 5.1.1(iv) rejections for "Not now" buttons (forum 817672) are **UNVERIFIED**. Applying the pre-alert rule to Screen Time (not named in the HIG list) is an inference (**UNVERIFIED**).
- False silence alarms: background refresh has no timing guarantee (verified) and is suppressed by Low Power Mode, force-quit or Background App Refresh off (**UNVERIFIED**). The +30 h reminder needs notification permission. Keep the "may have been removed" wording.
- Skipping zero-module users (3a): someone who turns everything off and deletes the app is not alerted. Acceptable only because turning modules off already notifies the partner; a test confirms weakening events still fire.
- Live migration: grant revoke and trigger drop ship with their tests; no shipped client writes the threshold (verified).
- Do not promise supporters "can't be switched off". The iOS 26.4 Screen Time passcode lock has bypass reports and is parked as PF-35.

### Close-out

Update this row (depends on: 1); weekly log; PF-35 parked entry; device results into ON-8 / TA-3a notes (ON-8 = the supporter story; see Spec changes).

> [!info] Close-out status (2026-12-05, NUC)
> Row updated (depends on: 1) · weekly-log entry written · PF-35 parked entry written in [[research/platform-facts]] · device results into ON-8 / TA-3a **pending** (Mac offline; no TestFlight yet). Build notes for the owner: `docs/log/2026-12-05-round1-step2.md` (checks 8–9 need Step 2D; until then they are covered only by pgTAP).

---

## Step 2D — Conditional: real partner connection

**Only if** Step 2 decision 2 = "wait". It then runs **before Step 3**. **Size:** L. **Depends on:** 2.

**Goal:** TestFlight uses `SupabasePartnerService` instead of `FakePartnerService` (`AppEnvironment.swift:46-51`), so pairing, partner screens, push, the 36 h alert and unlock requests work between two real phones.

**Scope:** `SupabasePartnerService` (pairing, `partner_overview`, `record_heartbeat`, unlock requests, notices) via `supabase-swift` (SPM, Mac); APNs token registration; **S8 · Unlock request** and **S9 · Unlock status** screens (no other step builds them); the Lockdown "Ask {partner}" card in X1 switches from disabled to live. No new endpoints: the existing RPCs are used. pgTAP: a user with no modules can pair and read `partner_overview`.

> [!info] Additions beyond "no new endpoints" (build 6, 2026-12-10)
> Wiring the live app found gaps; each addition is backed by a wireframe or story already in the specs, adds no table or column (brief D7) and is caller-only:
> - `delete_my_account`, `export_my_data` — T2 "Delete account" / "Export my data" (PR-4). No deletion or export RPC existed, so both rows would have failed live.
> - `register_device_token`, `unregister_device_token`, `claim_device` (direct `device_tokens` writes revoked) — O7-Partner just-in-time permission (ON-7, Tech Architecture §8.3): one install / one token belongs to one account.
> - `pairing` action `lookup` (`lookup_invite`) — P4-Confirm "Be Alex's partner?" names the inviter before accepting (PA-2); same failure budget as accept.
> - `withdraw_request` — S9-Waiting "Withdraw" (UR-2 / UR-4) and M2-RequestSent "Withdraw request" (LV-11).
> - `partner_overview.sos_count_30d` — P5 counts card "30 DAYS … hard moments" (SO-4, PA-4).

**On-device checks (two phones):** pair with a code; supporter Home shows the friend; A gets "Ben is now your partner"; Step 2 check 9 (36 h alert, and no alert without modules); from a Lockdown block, "Get help" → "Ask Ben to open it" → Ben's phone shows the request → Ben approves → the app opens for 10 min.

**Close-out:** row, weekly log, device results in UR-1 / FL-07.

> [!info] Status (2026-12-10, NUC)
> Built on the NUC as **build 6**: `LivePartnerService` over a `PartnerTransport` seam (tested on Linux), `SupabasePartnerTransport` + `AppleSignInCoordinator` (Mac only, `supabase-swift` exact 2.55.8, flag `UNGOON_LIVE_BACKEND` in the device spec only; Simulator stays on the fake), push token registration and tap routing, S8 / S9 screens, live X1 ask cards, M1 request banner, M7 ask, 431 push loc-keys + 79 UI strings (en + de, `check-push-keys.sh`). Backend migrations `20261210000100` / `20261210000200` and all 7 functions **deployed to the hosted project 2026-12-10**; Apple provider on (native only, no secret). **Pending:** Mac compile of the never-compiled files + archive, TestFlight, the two-phone checklist (plan §4), device results into UR-1 / FL-07. Row, weekly log done; Tech Architecture §8.1/§8.3/§9 and PRD PR-4 updated.
>
> **Update 2026-12-13:** done. Compiled and signed on GitHub's Macs; builds 6, 7 and 8 shipped; two-phone test of build 7 on 2026-12-11/12 (log `docs/log/2026-12-11-build7-phone-test.md`); owner accepted build 8 without the second-phone re-test; merged into `main` (PR #12, `1831836`). See the Overview row.

---

## Step 3 — One Get help everywhere

**Covers:** feedback #4, #6, #7, #13. **Size:** M (L only if Step 1's routing is missing). **Depends on:** 1; partner parts need 2D (or Step 2 decision 2 = now). **Research:** [[research/round1/get-help]].

### Goal

"SOS" disappears. One **Get help** entry looks and behaves the same on Home (all variants, including the Supporter Home), the module page, the weakening gate, Settings and every block screen. Every entry opens the same screen, **X1 · Get help**, which says in one line what it is for and offers: the shield's own card when you came from a block (built in Step 1), "Get through the urge · 10 min" with a plain purpose and a yes/no outcome instead of the reversed 1–5 score, your why, "Message {partner}", and Swiss helplines — **always**, for every module, ordered by context.

The helpline bug is verified: `SOSStore.swift:55` shows helplines only when `fromGambling` is true, and Home calls `openSOS()` with `fromGambling: false` (`AppModel.swift:744`). That is why the owner could not find the gambling hotline (#13).

The block-screen buttons ("Close" + "Get help") were decided once, in Step 1. This step does not ask again and does not add an "Options" menu.

### Owner decisions (at most 3)

1. **After the 10-minute guide:** replace the 1–5 score with "Did you get through it? Yes, I did / Not this time", plus an optional "The urge now: weaker / about the same / stronger"? *Recommendation: yes.* Studies show this method changes what you **do**, not how strong the urge feels (Bowen & Marlatt 2009; Kamboj et al. 2017 — verified, see research note), so "did you get through it" is the honest question. You then see "You got through 7 of 9 urges this month". It stays on your phone.
2. **Which helplines everyone sees** (from any module and from Home): SOS Spielsucht 0800 040 080 (gambling, 24 h, free) · Die Dargebotene Hand 143 (talk about anything, day and night) · Pro Juventute 147 (for young people) · SafeZone.ch (write instead of call) · and at the bottom "In danger right now? Call 144 (ambulance) or 112". Add or drop any? *Recommendation: all of them.* SOS Spielsucht comes first when you came from a gambling block; 143 first otherwise. We found no Swiss helpline just for porn or gaming.

**We will do this unless you say otherwise:**
- "SOS" is renamed "Get help" everywhere, including notifications and what your partner sees (already decided; on iPhone "SOS" already means calling emergency services — Apple support 104992, verified).
- The guide is called "Get through the urge · 10 min", with a visible "Stop" at any time and no shaming. 10 minutes is an assumption (no study supports an exact length).
- No "Spielsperre guide: coming later" line until it exists.
- Your partner sees "{name} is having a hard moment." instead of "SOS". Nothing else is sent.
- "Ask {partner} to unlock" stays disabled ("Partner requests arrive in a later build") until Step 2D (or Step 2 with decision 2 = now) has built S8/S9.

### Spec changes

- **05 User Flows §1:** X1 · Get help gains X1-Home-Paired / X1-Home-Solo (the X1-Shield-* states exist since Step 1). X6 is retired as a screen; its content is X1's "Reach someone" block. X3-Ask / X3-Saved re-specified. FL-03/04/05 already land on X1 (Step 1). With iOS 26.5+, **no S5 text change** is needed (S5 is unused).
- **04 PRD SO-1 "Get help entry points":** (a) the same label and destination on M1 (every variant; on M1-Supporter it may be drawn smaller, per Step 2), M2, M7, Settings and every block-screen state at every level; (b) on 26.5+ the block screen opens the app on X1 (PF-10); (c) the word "SOS" appears nowhere in the UI. Remove the PF-12 "button or submenu item" wording.
- **SO-2:** 10-minute guide (assumption noted); X3 asks the yes/no outcome + optional feeling, stored on the device; "You got through N of M urges this month"; "End early" still asks; the 1–5 rating is removed (old records count as sessions only).
- **SO-4:** label "Message {partner}" with the visible disclosure "Sam gets: '{name} is having a hard moment.' Nothing else." Payload unchanged.
- **SO-5 "Helplines for everyone":** shown from every entry; context order; emergency line always visible; one "what it's for" sentence each; a `checked` date re-verified before each release (PF-30); no backend event on tap.
- **PRD lines 226, 417 and PR-2:** "SOS" → "Get help"; add "urge outcomes, help origin and helpline taps" to the never-sent list and to the private journal (PR-4).
- **06 Wireframes:** SOSButton → GetHelpButton (label "Get help", lifebuoy icon, VoiceOver "Get help. Tools for a strong urge, your partner and helplines."); W-Q1 resolved; S7 section → pointer to X1; X1 redrawn (block 0 shield card, block 1 "Get through the urge", block 2 "Remember why", block 3 "Reach someone" with partner, helplines and the emergency footer); X2 prompts without promises ("Urges usually rise and fall. Notice where you feel it."); X3 redrawn; X6 removed.
- **03 Tech Architecture §7 "Never sent":** urge outcomes, help origin; helpline catalog is bundled, not fetched.
- **INDEX.md:** S7 / X1 / X6 / SO-* rows.

### iOS changes

Files are those created in Step 1 (`Features/Help/`); the old `Features/SOS/` folder is merged into it.
- **AppModel:** `SOSContext` removed; `HelpOrigin` gains `.home`, `.settings`, `.module(ModuleSlot)`, `.weakeningGate(ModuleSlot)`; `openSOS(fromGambling:)` → `openHelp(_:)`. Callers: `HomeStore`, `ModuleDetailStore`, `WeakeningGateStore`, `M7WeakeningGateView`, `SettingsStores`. No new routing code: Step 1's `helpPresentation` cover is reused.
- **UngoonCore `Help/HelplineCatalog.swift`:** `HelplineFile` v2 (moved from `HelplinesStore.swift`): `Helpline { id, name, purpose, audienceNote?, modules, primaryFor, channels (.phone / .chat / .whatsapp / .mail / .web), hours, free, anonymous, languages }`, separate `emergency`, strict validation (≥ 1 channel, dialable phone, https only, unique ids, emergency present), `ordered(for:)` (gambling → SOS Spielsucht first; otherwise 143 first).
- **UngoonCore `Help/UrgeOutcome.swift`:** `UrgeOutcome { gotThrough, notThisTime }`, `UrgeFeeling { weaker, same, stronger }`, `UrgeMonthSummary`. `UrgeRecord` gains `outcome` and `feeling`; keeps **decoding** the old `rating` and stops writing it.
- **`App/Resources/helplines.json` v2** with `checked`: SOS Spielsucht, Die Dargebotene Hand (143, chat/mail, EN line 0800 143 000 with its hours), Pro Juventute 147 (WhatsApp, mail, "for young people"), SafeZone.ch (web, "reply within 3 working days"), emergency 144 / 112. Each entry re-checked against the operator's site on build day.
- **GetHelpStore** phases `.hub / .guide / .outcome / .saved / .ping`; `showsHelplines` **deleted** (always shown — the bug fix); `contextCard` from Step 1 extended with `lowerLevel` (M7 / LV-11). Prompts reworded (no "already weaker", no "urges peak and pass").
- **Views:** `GetHelpView` (X1: title "Get help", purpose line "A strong urge feels urgent, but it rises and falls. Pick one thing below. You can close this any time.", footer "Ungoon isn't a crisis service. In danger right now? Call 144 or 112."), `UrgeGuideView` (X2), `UrgeOutcomeView` (X3: "Did you get through it?", "Only you see this.", "That's okay. Noticing it is a start." for Not this time, "Urge still strong? Get help" back to X1). X4 why views move unchanged into `Features/Help/` (Step 6 adds media).
- **`HelplineRow`** inside X1 replaces `X6HelplinesView`: name, purpose, Call / Chat / WhatsApp / Write; `openURL` / `tel:` only; fails closed (shows the emergency line plus "Helplines couldn't load").
- **`GetHelpButton`** (in `Components/Controls.swift`) replaces `SOSButton`: style parameter `.prominent` / `.link`; pink tint stays until Step 5 tokens. All call sites updated.
- **Partner message (X5):** "Message {name}" + disclosure line; "Back to help", "Close". `PartnerService.sendSOSPing` keeps its name and payload.
- **Extensions:** no label change (already `ShieldCopy.getHelp` since Step 1). The subtitle may add "Close it, or get help and choose what to do." where there is room (also the Step 5 fallback if "Get help" doesn't look tappable).
- **Strings:** all "SOS" keys removed; new keys incl. partner push `push.sos.*` texts. Languages per Step 1 decision 1.
- **Previews** for every X1-Home-*, X2 and X3 state, plus AX5, dark and Increase Contrast for X1.

### Backend / API changes

- No schema, RLS or contract change. `POST /functions/v1/sos` unchanged (internal name "sos" kept).
- `functions/_shared/push.ts:53`: partner-facing title `sos: "SOS"` → "Hard moment"; locKeys unchanged; update `shared_test.ts`.
- `api/openapi.yaml` 288–292: description wording only; run redocly lint.
- Explicitly **not** added: any event for help opened, helpline tapped or urge outcome (D7).

### Tests

- **UngoonCore:** `HelplineCatalogTests` (decodes bundled v2; rejects v1, no channel, non-https, duplicate id, missing emergency; gambling → SOS Spielsucht first; others → 143 first; every entry has a purpose). `UrgeOutcomeTests` (got-through over answered; skipped counts as a session only; legacy rating counts as session only; other months ignored).
- **App:** persistence (old snapshot with `rating` decodes; outcome/feeling round-trip; new records don't write `rating`). `FlowStoreTests` regression for #13: helplines from Home, from every module kind, gambling order. Context cards (Lockdown paired card **disabled** until 2D, solo shows the date, lock active shows lower-level card, Nudge pause card, Commit wait card, Home shows no card). X3 (end early still asks; "Not this time" saves without shame copy; "Urge still strong" returns to X1). Shield hand-off simulation (help origin, nil slot → generic card, same module twice). `OutboundPayloadPrivacyTests`: no outbound type has outcome, feeling, helpline id or help origin; the ping body equals today's `SosCreate`. Preview snapshots; no user-facing string contains "SOS".
- **Static (NUC script):** `grep '"SOS"'` in app and extensions returns only internal identifiers; release script fails if `helplines.json` `checked` is older than 90 days.
- **Backend:** `deno test` for the push title.

### On-device checks (owner)

1. Home shows a "Get help" button. The word "SOS" appears nowhere: not in the app, not on block screens, not in notifications.
2. Tap "Get help" on Home: one page with a one-line explanation, "Get through the urge · 10 min", your why, "Message {partner}" (or "Add a partner"), helplines with 143 first and SOS Spielsucht visible, and the emergency line at the bottom.
3. From a gambling block screen → "Get help": SOS Spielsucht is the first helpline. Tap "Call": the phone app opens with 0800 040 080.
4. Run the guide, tap "Stop" after a minute: you are asked "Did you get through it?". Answer "Yes, I did": you see "You got through 1 of 1 urge this month". "Urge still strong? Get help" brings you back.
5. *(Needs the real partner connection.)* Tap "Message Sam": Sam's phone shows "{name} is having a hard moment.", not "SOS". Otherwise we check this in the Simulator and tell you.
6. Turn on Airplane mode: the help page, guide and helplines still work (only the partner message says it will be sent later).

### Developer checks (Mac)

Screenshots of X1 (light, dark, AX5, Increase Contrast in **light** and dark: the 144 / 112 buttons are white on dark red, ≥ 4.5:1; added 2026-12-05, Step 3 review), X2, X3 (X3-Ask with a feeling picked: checkmark visible, unpicked buttons readable); VoiceOver pass on GetHelpButton and helpline rows, and on the phase changes X1 → X2 → X3 → X3-Saved / X5 (focus lands on the new header; "Ten minutes are up." is announced); Voice Control "Tap Website (German)", "Tap WhatsApp", "Tap weaker"; both builds; archive.

### NUC vs Mac

- **NUC:** spec edits; UngoonCore catalog + outcome + tests; `helplines.json` v2 content re-checked on operator sites; push title + Deno test; OpenAPI wording + lint; static scripts.
- **Mac:** SwiftUI views, store wiring, string catalog, previews, AppTests, screenshots, archive.
- **Owner:** 2 answers; checklist.

### Risks

- 143 and 147 are general support lines, not addiction specialists; listing them can suggest Ungoon offers crisis care. Mitigation: a purpose sentence per line and the footer. 147 is labelled "for young people", not an age. Ticino coverage of 0800 040 080 is press-sourced only (**UNVERIFIED**).
- The emergency numbers 144 and 112 are **UNVERIFIED** in this research (no official Swiss source fetched). Verify on an official source (BAG or cantonal emergency services) during the spec pass and record in PF-30.
- Helpline data goes stale. Mitigation: the `checked` date and the release gate.
- App Review 1.4.1 ("greater scrutiny" for medical apps, verified text): copy must not promise outcomes ("will pass", "science-backed"). The 10-minute length comes from smoking and alcohol studies; no gambling, gaming or porn RCT was found (**UNVERIFIED** gap).
- Shame after "Not this time" (criticism of competitors in press, **UNVERIFIED** secondary source): the owner reviews that copy.
- Old `UrgeRecord.rating` values must keep decoding, or upgraded users lose state (covered by tests).

### Close-out

Row; weekly log; PF-30 extended (143, 147, SafeZone verified URLs; 144/112 result; Ticino note); PF-12 note "submenu not used".

---

## Step 4 — Website blocking

**Covers:** feedback #5. **Size:** M. **Depends on:** 1 (block-screen copy for web tokens), 2 (add-module flow and just-in-time access); copy aligned with Step 3. **Research:** [[research/round1/web-blocking]].

### Goal

Porn and Gambling block websites honestly and visibly, using only the Apple APIs Ungoon already uses (ManagedSettings `webContent` filter plus picker tokens). No Network Extension, no server, no new App Review risk; nothing about websites leaves the phone (D7, PR-1, PR-2).

Today TestFlight 1 blocks **no gambling websites at all**: `GamblingList.domains` is an empty array (verified, `FamilyControlsScreenTimeAdapter.swift:177-178`). The step:
1. ships a curated, versioned list of 40 gambling domains, Swiss legal operators first;
2. builds the M9 "Web blocking" screen (specified, never built): Apple's adult filter, the list version and date, up to 10 of your own sites; removing a site or turning a filter off goes through the existing weakening gate;
3. explains the "random website list" in Apple's picker (it cannot be hidden);
4. records the facts for the local VPN question (PF-32; **decided by the owner 2026-12-13: no local VPN in v1, Apple URL filter later**) and what the large-list path is (Apple's URL filter, after v1).

### Before asking: one fact to check

Whether developer team `<TEAM_ID>` (owner's, kept out of git) is an **Individual** or **Organization** account. The repo (`docs/APPLE-ACCOUNT-DAY.md` §1) says "Individual enrolment is enough for the friends beta" and names no company, so it is **very likely Individual — UNVERIFIED**. Owner action (1 minute): developer.apple.com → Account → Membership details → "Entity type". We state the result as fact in question 1. **Checked 2026-12-07: Individual** (owner).

### Owner decisions (at most 3)

1. **No local VPN in version 1. OK?** In two sentences: a local VPN can be switched off with one tap in Settings (or by turning on any other VPN), and Apple's own engineers tell developers not to use one for blocking. Apple also only allows VPN apps from company developer accounts, and yours is {Individual/Organization — filled in after the check}. We use Apple's built-in adult filter plus 40 gambling sites and 10 of your own now, and Apple's newer large-list "URL filter" later. *Recommendation: OK.*
2. **Which gambling sites get the 40 slots first?** (A) First the legal Swiss online casinos and Swisslos / Loterie Romande betting sites, then the biggest foreign casinos. (B) Only the biggest foreign casinos. *Recommendation: (A).* Swiss internet providers already block the illegal foreign sites (unless you use iCloud Private Relay, a VPN or roaming), but never the legal Swiss ones. Those are the gap that matters.

**We will do this unless you say otherwise:**
- Apple allows 50 website entries: 40 for the gambling list + 10 of your own.
- When picking apps for Porn or Gambling, a line at the top of Apple's picker says: "Pick apps here. Adult sites are already blocked by Apple's filter. The Websites list only shows sites this phone has visited; you can ignore it."
- The adult filter is described honestly: "Catches most adult sites, not all. Add one it misses below."
- A blocked website shows Safari's own "restricted" page, not an Ungoon block screen, so "Get help" is not on it. We will not promise otherwise.
- A future large-list filter would need a small separate server and an Apple approval step. We will bring a concrete proposal (cost, hosting) only when that step is planned; nothing is asked now.

### Spec changes

- **PF-32 (new, see the disputed section):** local VPN — refuted for v1.
- **PF-16 rewrite** (still post-v1 spike), **PF-13** device-test sub-section, **PF-14** TN3134 quote, **PF-07** token-expiry note, **platform-facts §1 + §9 item 6** numbers: proposed text in [Disputed / unverified platform facts](#disputed--unverified-platform-facts).
- **00 Product Brief D9(b) + F4:** v1 list = 40 domains, ordered licensed Swiss online casinos → Swisslos / Loterie Romande betting (each domain checked on the operator's own site first) → largest ESBK / Gespa foreign brands; large lists → post-v1 URL filter (PF-16); local VPN ruled out (PF-32); owner decision date.
- **04 PRD:** WB-1 one line "Adult websites: blocked by Apple's filter" + "Catches most adult sites, not all.", coverage from the PF-13 device test; WB-2 list file `App/Resources/gambling-domains.json` (domain, priority, source, note; header version and checked), label "Swiss gambling sites + top foreign casinos (40)", 40/10 split ✅; WB-3 version and date on M9, list re-checked before every release; WB-4 ✅; new **WB-6** "Later: large-list URL filter" (Proposed): device never reveals visited sites to Ungoon; turning it off in Settings is detected on foreground and reported as a weakening count only. MO-3: picker web tokens (≤ 50) are separate from the 50 filter entries.
- **05 User Flows:** M3 picker text for Porn and Gambling; note that web blocks show Safari's page (no "Get help").
- **06 Wireframes:** M9-Default "Swiss gambling sites + top foreign casinos · 40 sites · List v1 · checked <date>"; M9-ListCapped "Top 40"; M9 Porn variant; M9-OwnSitesFull "You can add 10 sites. Remove one first."; M3-Picking text; state list.
- **03 Tech Architecture §4.4 / R-9:** list loaded from bundled JSON by `GamblingListLoader`; the `ungoon.web` store and the 50-entry budget unchanged and never touched by `ShieldApplier`; no Network Extension in v1; R-item for a post-v1 PIR server (would be a D8 hosting decision).

### iOS changes

- **UngoonCore `ScreenTime/GamblingList.swift`:** `GamblingListResource { version, checked, sources, entries }`, `Entry { domain, priority, source (.licensedCH / .lotteryCH / .esbk / .gespa / .manual), note }`, `GamblingListLoader.decode` and `orderedDomains` (sorted, normalised through `DomainValidator`).
- **`App/Resources/gambling-domains.json`** (version 1, ≥ 40 entries in the decided order), added to the app target in both XcodeGen specs.
- **`FamilyControlsScreenTimeAdapter.swift:175-179`:** replace the empty array with a lazy load via `GamblingListLoader`; decode failure or < 40 domains → `assertionFailure` in Debug, log and continue in Release.
- **`WebFilterPlan.swift`:** `filterDomainCap = 50` with a static check `gamblingDomainCap + customDomainCap == filterDomainCap`; expose list version, date and count.
- **New `Features/Modules/WebBlockingStore.swift` + `M9WebBlockingView.swift`:** states M9-Default (Porn and Gambling variants), M9-ListCapped, M9-InvalidDomain, M9-OwnSitesFull, M9-NoAccess (→ Step 2's just-in-time sheet when never approved, T6 only when revoked). Add a site = strengthening, no gate; remove a site or turn a filter off → M7 weakening gate (`.removeCustomDomain` / `.webFilterOff`). `DomainValidator.suggestion(for:)` turns "https://example.com/poker" into "example.com".
- **`M2ModuleDetailView`:** "Web blocking" row links to M9; labels "Apple adult filter", "Swiss + top foreign gambling sites (40)", "N of your own sites".
- **`FamilyActivityPickerHost.swift:23`:** `FamilyActivityPicker(headerText:footerText:selection:)` with the Porn/Gambling text (API verified in research); mirror in `FakeActivityPicker`.
- Check (no new code expected): Step 2's add-module flow applies `WebFilterSetting.defaultSetting(for:)` on the first Porn/Gambling apply.
- **Strings:** M9 and picker text (languages per Step 1).
- **Not in this step:** no NetworkExtension target or entitlement, no `NEVPNManager`, no ShieldConfiguration change. *(Changed at build time, 2026-12-05: token refresh (B1) was built in the same pass, on NUC, Mac build pending; see the B1 row and [Backlog B1](#backlog-b1--token-expiry-refresh-ios-265).)*

### Backend / API changes

None. Domain strings live only in the app's own UserDefaults ledger and ManagedSettings — never the backend; since Step 7 (build 5) also in the Safari rule file in the App Group (`blocker/rules.json`, [[09 Step 7 Safari blocker]]), never elsewhere in the App Group. `privacy-allowlist.json` and `check-privacy-allowlist.sh` unchanged and green.

### Tests

- **UngoonCore:** `GamblingListTests` (bundled list decodes; ≥ 40 valid unique domains; every domain survives `DomainValidator`; licensed Swiss rank first; header has version and date). Planner tests (caps sum to 50; Porn + Gambling + 10 own ≤ 50 entries; Gambling only = specific list of 40; Porn only = adult filter, no extras; own site already in list counts once; 11th own site throws). `ChangePolicyTests` (removing an own site is weakening; adding is not; list off = filter off; adult filter on = strengthening). `DomainValidatorTests` (suggestion strips scheme and path; rejects IPs and localhost). Payload privacy: web filters appear only as counts and booleans.
- **App:** `WebBlockingStoreTests` (add valid applies; invalid shows inline error; 11th shows "full"; remove and list-off route to the gate; no access shows M9-NoAccess); module detail labels; M9 previews (light, dark, AX5).

### On-device checks (owner)

1. Gambling on: mycasino.ch, jackpots.ch and one large foreign casino from the list do not open in Safari. Also try "www." and "m." in front and note whether they are blocked.
2. Porn on: a well-known adult site is blocked in Safari, a Safari private tab, Chrome (normal and incognito), Firefox and DuckDuckGo. Also open a link to it inside Instagram, Telegram and Discord. Note blocked / not blocked for each.
3. Porn and Gambling both on: both kinds of site are still blocked.
4. Module page → "Web blocking" shows the filter or list name, the list version and date, and "Your own sites".
5. Add your own site (a casino the list misses): it is blocked within a minute. "https://site.com/poker" gives a friendly message. An 11th site is refused with "Remove one first".
6. Removing one of your sites or turning the gambling list off asks for the same wait or partner approval as other weakening changes.
7. Picking apps for Porn or Gambling: a line at the top explains the Websites section.
8. Screenshot what a blocked website looks like.

### NUC vs Mac

- **NUC:** spec edits; UngoonCore code and tests; a candidate-list helper in `~/ungoon/scripts/gambling-list/` (ESBK PDF via `pdftotext`; Gespa txt verified against its `.sign` with `blocklist.gespa.ch.pub`; CSV with a source column); checking Swisslos / Loterie Romande domains on their own sites; a person picks the final 40.
- **Mac:** M9 view and store, adapter loader, picker header/footer, resource wiring in both specs, strings, screenshots, archive.
- **Owner:** account-type check; 2 answers; checklist.

### Risks

- Apple's adult filter is a black box: in-app browsers (Discord, Facebook, Telegram) and private tabs may not be covered, and there is no gambling category (**UNVERIFIED**). Mitigation: honest copy, own sites, real coverage recorded in PF-13.
- Whether blocking `example.com` also blocks `www.` / `m.` is undocumented (**UNVERIFIED**). If not, each brand needs two entries and real coverage halves. Check 1 decides before the 40 are final.
- The 50 cap may be global across all ManagedSettings stores, and going over reportedly disables web filtering silently (field report, **UNVERIFIED**). The planner never exceeds 50 filter entries; picker web tokens are a separate field capped by MO-3.
- Swisslos / Loterie Romande betting domains are not yet verified; none ships unchecked. Bundling official lists rests on an unconfirmed reading of copyright law (URG Art. 5, **UNVERIFIED**); v1 bundles only 40 hand-picked domains.
- Picked web tokens can expire on iOS 26.5+ (verified API) → B1.
- The owner saw a local VPN as the gold standard. BlockerX ships one from an organization account (Atmana Tech FZCO, App Store listing), which is not a model for an individual account.

### Close-out

Row; weekly log; PF-13 device results; PF-32 and PF-16 text written by spec-keeper; WB-1 coverage line.

---

## Backlog B1 — Token expiry refresh (iOS 26.5+)

**Symptom the owner would notice:** "a blocked app or website stops being blocked after some days, with no warning".
**Fact:** `ManagedSettingsStore.TokenExpiryMessage` and `refresh(_:)` exist from iOS 26.5 (verified, Apple documentation JSON, see [[research/round1/web-blocking]]). Picked app, web and category tokens can expire. This is also a likely cause of the PF-09 "slot == nil" case.
**Status (2026-12-13):** built with Step 4, compiled on the Mac and shipped in TestFlight build 2 (merged into `main`); device behaviour still **UNVERIFIED** (see the Overview row). Added in review: a once-a-day refresh on a foreground that does not depend on the message, and re-basing of an open weakening onto the refreshed tokens.
**Plan:** after Step 4, listen for the expiry message (app foreground + Monitor extension), refresh the tokens, re-apply through `ShieldApplier`, and show "Re-pick needed" on the module if refresh fails. Size S. Owner of the fact: PF-07.
**Device check:** hard to force; log every expiry message in a TestFlight-only debug list (counts only, no token data) and ask the owner after two weeks whether any module silently stopped blocking.

---

## Step 5 — New look

**Covers:** feedback #1, #2, #9, #11. **Size:** L overall, delivered in slices. **Depends on (per slice):** 5a tokens — none · 5b level symbols — none (the double-lock fix waits for the owner's screenshot) · 5c block screen — Steps 1 and 3 · 5d Home + module page — Step 2 · 5e Get help / urge — Step 3 · 5f onboarding — Step 2 · 5g app icon — none. **Research:** [[research/round1/visual]].

### Goal

A small, token-based visual system that the app **and** the block-screen extension share. It fixes the barely visible block-screen icon (#1), the white "Close" on a light-blue button next to plain text (#2), the red lock next to a grey lock (#9) and the "bland, like iOS Clock" look (#11).

Verified constraints:
- The block screen has 9 fields only: blur style, background colour, icon, title, subtitle, primary label and its colour, secondary label, submenu items (26.4+, text only). No fonts or layout (https://developer.apple.com/documentation/managedsettingsui/shieldconfiguration).
- HIG Color: light, dark and Increase Contrast variants for custom colours; don't redefine semantic system colours. HIG Accessibility: 4.5:1 for text up to 17 pt, 3:1 for 18 pt and larger or bold, in both appearances. HIG Branding: accent colour sparingly, for primary actions and status.
- How iOS renders the shield icon is undocumented (**UNVERIFIED**).
- Since the June 2025 HIG update, systemBlue is #0088FF (light) / #0091FF (dark), not #007AFF: the change itself is verified in the HIG change log, the exact hex values come from mirrors of that page. White on #0088FF is about 3.5:1 (local WCAG computation, verified). That this **alone** explains the light-blue button is **UNVERIFIED** until a device screenshot is colour-sampled (check 2 below); the blur behind the button may also lighten it.

### Owner decisions (at most 3)

> [!success] Answered 2026-12-06
> 1. **✅ Owner: Direction A "Hearth"** from the picture board (Oat / Cocoa / Stone / Sage / Mist, Ember only for Get help; SF Pro Rounded; levels = three dots filling up; mark = open ring with a dot). The name "Harbour" below is the plan's earlier working name for A and is **not** built; Hearth replaces it. 2. Lockdown not red = yes and 3. mascot nowhere stay as decided overnight; the ring-arc glyphs of decision 2 become the three level dots.
> **Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn):** the block screen is the board's light Mist surface with a Sage "Close" (not the "solid dark" default below), the same mark for every level, a dark app set derived from the board's urge screen, the app icon Sage on Oat. Specs applied 2026-12-06: brief D11, PRD NFR-8 / NFR-14 / PR-2 / Q16, Flows inventory, Wireframes §2 / §2.2 / §6 / §10 / §11 / W-Q9, Tech AR-13 / §6.1 / §11 / §13 / A11, PF-33.

One decision moment: you look at the **picture board** (a private page you open on your iPhone: [picture board](https://claude.ai/artifact/CaTtxMygRm4bmSoESehnFJ) (private claude.ai page "Ungoon — 3 design directions"; its bottom row "Block screens · §2.2" shows the same A / B / C block screens and level glyphs as the TestFlight switch; the upper rows are an earlier draft with other working names)) and, in the same TestFlight build, switch the **real block screen** between the three directions (Settings > Debug > "Block-screen style Hearth · B · C · Plain"). Then you answer:
1. **Which feeling?** A "Harbour" (calm, warm, deep teal and cream, grows out of today's icon), B "Night Watch" (dark, premium, indigo with amber), C "Buddy" (playful, yellow, two little friend figures), or a mix. *Recommendation: A, with B's solid dark surface on the block screen only.* It keeps your icon, it is the cheapest to build, it feels serious enough for porn and gambling, and a dark block screen is the most readable.
2. **Lockdown red?** Today red means both "a level you chose" and "something is broken". Use a deep brand colour plus a "sealed ring" shape for Lockdown, and keep red only for "not protected / error"? *Recommendation: yes.* Shape and word still tell levels apart for colour-blind users.
3. **A cartoon figure (mascot) anywhere?** Nowhere / only on the Partner tab / everywhere. *Recommendation: nowhere in v1* (if you pick C: only on the Partner tab, never on block screens or the porn and gambling modules).

**We will do this unless you say otherwise:** the app follows your phone's light/dark setting, while the block screen is always the same dark brand surface; today's teal ring icon is kept and refined (and becomes the three level symbols); no third-party UI libraries and no custom fonts.

**Two requests (not decisions):** send a screenshot of the "red lock next to a grey lock" (you saw it on Home; the code suggests the module page, so we need to know which); and answer the rune question in [[research/round1/rune]].

### Spec changes

- **00 Product Brief:** new decision **D11 "Visual identity"**: chosen direction, 3 tone words, "red = fault only", "one ring-mark family", "block screen = fixed dark brand surface", "no third-party UI libraries, no custom fonts (system .rounded/.serif only)", "no mascot on block screens"; log line.
- **04 PRD NFR-8:** "≥ 4.5:1 for text ≤ 17 pt and ≥ 3:1 for ≥ 18 pt or bold, in light, dark **and** Increase Contrast; colour never carries meaning alone; red only for faults". New **NFR-14** design tokens (app and ShieldConfiguration use the same set).
- **06 Wireframes §2:** level badges become the ring family (Nudge ⅓ arc, Commit ⅔ arc, Lockdown closed ring with filled centre, all in one brand ramp). A lock period is never a lock glyph: calendar glyph + "until 3 Mar" in secondary style. New **§2.2 Visual system** (token table with light/dark/high-contrast values and measured contrast pairs; type, spacing 4/8/12/16/24/32, radii 8/12/20, motion with Reduce Motion fallback). §2.1: ProtectionDot uses status tokens; GetHelpButton styled with `brand.accent` (label owned by Step 3); hero and empty-state icons scale with text.
- **§6 shared shield rules:** icon = full-colour ring mark with the level glyph, drawn in code, no dark variant; background = opaque `shield.surface` (same for every level); "Close" = `shield.button` / `shield.buttonLabel` ≥ 4.5:1; "Get help" label = `shield.secondaryLabel` ≥ 4.5:1. Texts stay owned by Steps 1 and 3.
- **§10 accessibility checklist:** Increase Contrast for every token; Bold Text; shield checked on a device in both system appearances; level glyphs distinguishable in greyscale. **§11:** `ShieldPreview` renders from the same `ShieldStyleSpec` as the real extension.
- **03 Tech Architecture:** tokens live in UngoonCore as plain sRGB values; a thin UIColor/Color adapter and `BrandMarkRenderer` in `Extensions/Shared`, compiled into the app and the ShieldConfiguration target; no large images or asset-catalog appearance variants in the shield (forum 720771).
- **PF-33** (shield rendering): see the disputed section.

### iOS changes

- **5a tokens:** UngoonCore `Design/BrandTokens.swift` (`BrandRGB`, `BrandAppearance` light/dark/lightHC/darkHC, `BrandToken` cases from §2.2, `ContrastMath.ratio` (WCAG 2), `LevelGlyphSpec`). AccentColor colour set generated by a NUC script (`scripts/gen-colorsets.sh`) so code and assets never drift. `Components/Theme.swift`: `Color.brand(_:)` resolving per appearance and contrast, `Spacing`, `Radius`, `Motion.spring(reduceMotion:)`, font helpers. Remove hard-coded `.pink`, `.blue`, `.orange`, `.red` and inline radii from `Controls.swift`.
- **5b level symbols (#9):** `Components/LevelGlyph.swift` (a `Shape`, `@ScaledMetric`, hidden from VoiceOver because LevelBadge supplies the text). `LevelBadge`, `ProtectionDot`, `StatusBanner` use tokens (red only for faults). Lock-period markers become `Label("until 3 Mar", systemImage: "calendar")` — in `M2ModuleDetailView`, `M6LockPeriodView`, `M7WeakeningGateView` **and** wherever the owner's screenshot shows the pair (also grep `M1HomeView` / `ModuleRow` for `lock.fill`).
- **5c block screen (#1, #2):** `Extensions/Shared/BrandUIKit.swift` (UIColor from tokens; `BrandMarkRenderer.image(level:size:)` drawn with `UIGraphicsImageRenderer`, 90 pt @3x = 270 px, cached per level and style, `.alwaysOriginal`, fixed appearance; first drafted at 180 pt, reduced 2026-12-05 for the extension's memory budget). It replaces Step 1's interim code-drawn icon — same call site, different drawing. ShieldConfiguration keeps Step 1/3 texts and changes only styling: blur style (light for Hearth), `shield.surface` background, the brand mark, fixed (non-dynamic) colours for title, subtitle, button, button label and secondary label. `ShieldStyle.resolve(level:variant:)` in UngoonCore (token IDs only, testable on Linux). Debug row "Block-screen style Hearth · B · C · Plain" (App Group key `debug.shieldStyleVariant`), removed when D11 is closed. In-app `ShieldPreview` renders from the same spec.
- **5d Home + module page** (after Step 2): brand surface under the system bars, brand mark in the header, cards with `Radius.l`; module page hero with a large LevelGlyph. System controls, pickers and sheets are not restyled.
- **5e Get help / urge** (after Step 3): in `Features/Help/` — `UrgeGuideView` clock font from tokens; the breathing ring is the brand ring (crossfade under Reduce Motion); `GetHelpButton` styled; `HeroSymbol` / `EmptyStateView` use scaled sizes.
- **5f onboarding** (after Step 2): intro pages and O2-PreAlert use the mark and surface tokens; the one-button rule stays.
- **5g app icon** (Mac): Icon Composer `.icon` (teal background layer, ring foreground layer, default/dark/mono); geometry matches `BrandMarkRenderer`.

### Backend / API changes

None. The debug variant key lives only in the App Group.

### Tests

- **UngoonCore:** contrast tests for every declared text/background pair in all 4 appearances (≥ 4.5, or ≥ 3.0 where marked large/bold); shield pairs ≥ 4.5; contrast maths matches known values (white on #0088FF ≈ 3.52, white on #007AFF ≈ 4.02, black on white = 21); no level token in the red hue band, `status.fault` is; neighbouring level tokens differ in greyscale; the three glyph specs differ; `ShieldStyle` same surface for all levels, unknown debug value falls back to the D11 choice.
- **App:** colours resolve per trait (light, dark, high contrast); LevelBadge VoiceOver reads the level and hides the glyph; module page with Lockdown + lock period shows exactly one level glyph and a calendar label.
- **Snapshots (Mac):** M1, M2, ShieldPreview S1/S3, X2 in light, dark, AX5 and Increase Contrast; reviewed by eye.

### On-device checks (owner)

1. The block-screen icon is clearly visible on every blocked app, in both light and dark phone settings.
2. "Close" is easy to read (light text on a dark, solid button). Take a screenshot of a block screen; we compare the button colour in the screenshot with the colour we set. If it is lighter, we darken it.
3. "Get help" under it: does it look like something you can tap? (If not, we use the fallback subtitle "Close it, or get help and choose what to do.")
4. The block screen looks the same for gaming, porn and gambling; only the small ring symbol and the words change.
5. The three level symbols look like one family. Lockdown is not red. Red appears only when something is wrong.
6. **Home list:** each module row shows one level symbol and no lock pair, in light and dark.
7. **Module page:** one level symbol and, for a lock period, a calendar line like "until 3 Mar".
8. The app no longer looks like stock iOS (brand colours, cards, the ring mark on Home and the module page).
9. With Increase Contrast on and the largest text size, everything stays readable and nothing is cut off.
10. The new home-screen icon looks right in default, dark and tinted modes.
11. Before deciding: switch the block screen between A, B and C in Settings > Debug.

### Developer checks (Mac)

Switch system appearance **after** a block screen is already set up and check the shield does not keep the old appearance (forum 720771, **UNVERIFIED** for iOS 27).

### NUC vs Mac

- **NUC:** spec edits; the picture board as one private HTML page (3 directions × Home with Nudge/Commit/Lockdown-with-lock-period, module page, S1 and S3 block screens drawn only in the template slots, urge screen; level-glyph row; icon sketch; light and dark); UngoonCore tokens, contrast maths, glyph spec, shield style and tests; `gen-colorsets`; Swift view drafts.
- **Mac:** xcodegen, builds, screenshots in all appearances, previews loop, Icon Composer, TestFlight with the debug row.
- **Owner:** the decision moment; the checklist. Block-screen behaviour can only be judged on the phone.

### Risks

- Shield rendering is undocumented (icon size and cropping, template re-tinting, how opaque the background stays through the blur, iOS 27 button styling). Every shield choice needs a device check; the debug switch exists for this.
- Appearance freeze (forum 720771, 2022, **UNVERIFIED** on iOS 27): mitigated by fixed colours and a code-drawn mark.
- An image the extension cannot load makes iOS silently show the default shield (forums 734995, 762306): the mark is drawn in code, small, no asset; the extension stays fast (forum 762431).
- A too-subtle level ramp mixes levels up: shape and word carry the meaning; greyscale test.
- Direction B may look like Opal; C has tone risk and the highest illustration cost. Competitor visual references (Finch, Headspace, Calm, Opal) are from general knowledge (**UNVERIFIED**) — check App Store screenshots before showing them to the owner.
- Brand colour overuse goes against HIG Branding: system controls and pickers stay unstyled.

### Close-out

Row; weekly log; D11 recorded; PF-33 device notes (icon visibility, sampled button colour, appearance switch result).

---

## Step 6 — Photos and videos in your why

**Covers:** feedback #8. **Size:** M. **Depends on:** 1 (routing to Get help), 3 (X1 "Remember why" block, `Features/Help/` layout). **Research:** [[research/round1/why-media]].

### Goal

Attach photos and short videos to the general why and to each module's why. Picked with Apple's photo picker (no permission prompt), stored only in the app's own protected storage, shown in X4 "Your why" and in X1's "Remember why" block. Never sent to Ungoon's backend, push, logs, the App Group or any extension (D7, PR-2). Also: fix the §6.1 drift (it says SwiftData; the code uses one JSON snapshot) and add the on-device erase of the whole private journal. Out of scope for v1: media on the block screen (the block screen shows no note or photo, closed in Step 1), in-app camera, media in onboarding.

### Owner decisions (at most 3)

1. **If you get a new phone, should your why photos come with you?** (a) No, they stay only on this phone: on a new phone you add them again (the originals are usually still in your Photos app). (b) Yes: they are then in your iCloud backup, like your other phone data. *Recommendation: (a), it matches "stays on this phone".* Either way Ungoon's own servers never get them. The app will only promise "Ungoon never uploads your notes, photos or videos".
2. **When you tap "Delete account", should Ungoon also erase everything private on this phone** — your why notes, photos and videos, your Commit reasons and your urge answers? And add a separate "Erase notes and photos on this phone" button in Settings? *Recommendation: yes to both.* Today "Delete account" leaves your note behind, which is surprising.

**We will do this unless you say otherwise:** up to 6 items for the main why and 3 per module, videos up to 60 seconds (longer ones are refused with a short message, no trimming screen); videos start muted (tap for sound); photos come only from your library (take a photo with the Camera app first if you want a new one).

### Spec changes

- **04 PRD SO-3:** media criteria (optional photos and videos per note; limits 6 / 3 / 60 s; system picker, no library permission, no camera in v1; stored on the device only, never in the App Group or extensions; each item deletable; deleting a module deletes its media; optional caption ≤ 120 characters for VoiceOver; never shown on a block screen).
- **PR-2:** never sent: "why notes and their photos, videos, thumbnails, captions and metadata"; also no derived data (count, size, has-media flag) leaves the device (Apple app-privacy-details page, verified).
- **PR-4:** the **private on-device journal** (why text, why media, Commit reasons, urge answers) and its erase: "Delete account" erases it (per decision 2); new Settings criterion "Erase notes and photos on this phone" (T4 ID confirmed via spec-lookup).
- **03 Tech Architecture §6.1:** History row corrected to `Application Support/ungoon-state.json` (`.completeFileProtection`, JSON snapshot, not SwiftData); new row `Application Support/WhyMedia/` (originals + `thumbs/`, `.complete` protection, app process only, not in the App Group, backup per decision 1); the snapshot holds references only. **§7:** add media to "never sent"; the App Store privacy label needs no "Photos or Videos" entry because the data stays on the device (verified, app-privacy-details).
- **05 User Flows §1:** X4-Media, X4-Importing, X4-ImportFailed (not downloaded from iCloud, video too long, unsupported, limit reached, write failed), X4-Viewer; T4-EraseNotes. O5 stays text only ("Add photos later in Your why"). FL-03 already closed (Step 1).
- **06 Wireframes X4:** media strip with an "Add photo or video" tile; Caption / Delete menu; viewer with Close, mute toggle, caption; AX5 and VoiceOver notes ("Photo 2 of 4, caption …"); X1 "Remember why" block (first text line + one thumbnail, the module's own media first when opened from its block screen). **§10:** "private content is hidden in the app switcher".
- **PF-34** (why-media pipeline): see the disputed section.

### iOS changes

File locations follow Step 3's layout (`Features/Help/`); no line numbers for files Step 3 touched.
- **UngoonCore `Notes/WhyMedia.swift`:** `WhyMediaRef` (id, kind, scope `.general` / `.module(slot)`, createdAt, durationSeconds?, caption?) — no bytes, URLs or asset identifiers; `WhyMediaRules` (6 / 3 / 60 s / 120 chars / 2048 px stills / 1280 px video; `canAdd`, `sweep` for refs without files and files without refs).
- **Snapshot:** optional `whyMedia: [WhyMediaRef]?` (old snapshots decode). Media bytes never go into the snapshot (each save rewrites the file and set-aside copies would multiply).
- **`Environment/WhyMediaStore.swift`:** protocol + `FileWhyMediaStore` (root `Application Support/WhyMedia/` with `thumbs/`; writes `[.atomic, .completeFileProtection]`; moved files and both folders get `.complete`; under decision 1(a) `isExcludedFromBackup = true` on the folder and again after every write, because Apple documents it can be reset) + in-memory fake; `AppEnvironment.media`.
- **No required-reason APIs** in media code (no file creation/modification dates, no free-space query; handle write errors instead). This avoids the disputed privacy-manifest reason codes; `PrivacyInfo.xcprivacy` stays unchanged. CI grep guard for those symbols in `WhyMedia*.swift`.
- **`Features/Help/WhyMediaImporter.swift`:** `PhotosPicker(selection:maxSelectionCount:matching: .any(of: [.images, .videos]), preferredItemEncoding: .current)` without a `photoLibrary` argument (no prompt, verified). Stills: load `Data`, downscale with ImageIO to 2048 px, re-encode JPEG without EXIF/GPS (test checks no GPS dictionary). Videos: a `FileRepresentation` Transferable that copies `received.file` **inside** the importing closure (verified: the file is only guaranteed there); duration check ≤ 60 s; export 1280×720 `.mov`; switch to `AVAssetWriter` with a bitrate if a 60-s clip exceeds about 25 MB (sizes **UNVERIFIED**); thumbnail via `AVAssetImageGenerator`. Behind a `MediaTranscoder` protocol. Errors map to `.notDownloaded` ("This photo is still in iCloud. Try again with internet."), `.unsupported`, `.tooLong`, `.limitReached`, `.writeFailed`; temp files deleted on every path.
- **AppModel:** `whyMedia`, `addWhyMedia`, `removeWhyMedia`, `setWhyMediaCaption`, `media(for:)`; `deleteModule` also removes that module's media; **`erasePrivateJournal()`** clears why text, module whys, why media (files via `env.media.removeAll()`), Commit reasons and urge records, then saves; `forgetAccountAndRecoveryCopies` calls it (decision 2); launch sweep runs only after a successful `.loaded` (never on `.unreadable`).
- **Why views** (X4 in `Features/Help/`): `.empty` only when text and media are both empty; `WhyMediaStrip`; `WhyMediaViewer` (paged; photos without zoom; videos with `VideoPlayer` + looper, muted at start, sound toggle; captions as accessibility labels; Reduce Motion respected). Footer "Ungoon never uploads your notes, photos or videos."
- **X1 "Remember why"** gets `WhyMediaThumbnail` (module scope first, else general) → viewer. The urge guide only gets a "Look at my why" button (no autoplay).
- **Privacy blur:** a shared `PrivateContentShield` view modifier applied **inside** the root of every cover or sheet that can show private content (X1, X4, the viewer), plus RootView — blur + brand mark whenever `scenePhase != .active`. A modifier on RootView alone does not cover full-screen covers.
- **Settings T4:** "Erase notes and photos on this phone" with a destructive confirmation.
- **Strings** (languages per Step 1); previews for X4-Media / Importing / ImportFailed and the viewer (photo, video), AX5 and dark.
- **project specs:** no new Info.plist keys, no camera, microphone or photo-library keys, no entitlement change; extensions untouched.

### Backend / API changes

None. Regression guard only: `PayloadPrivacyTests` and the allowlist test assert no outbound key matches media, photo, video, why, caption or thumb.

### Tests

- **UngoonCore:** limits 6 / 3; video over 60 s rejected; caption clamped to 120; sweep drops refs without files and reports orphan files; a ref carries no bytes or URL; no outbound payload has a `Data` or `URL` field; allowlist has no media keys.
- **App:** snapshot without `whyMedia` decodes; 20 refs stay under 8 KB; store writes file + thumbnail, removes both, `removeAll` empties the folder, protection attribute is `.complete`, backup exclusion set on folder and files (decision 1a); importer (downscale to 2048; no GPS/EXIF; movie copied inside the closure; load failure → "still in iCloud"; nil → unsupported; temp files removed on failure); AppModel (scope limits; deleting a module removes its media; **`erasePrivateJournal` leaves no why text, media refs, files, Commit reasons or urge records in the snapshot**; Delete account erases them; launch sweep skipped when state is unreadable); why variants; X1 prefers module media from that module's block screen. Static guards: no `WhyMedia` reference in `Services/` or `Extensions/`; no creation-date or free-space APIs in `WhyMedia*.swift`; no photo/camera keys in either spec.

### On-device checks (owner)

1. Your why → "Add photo or video": Apple's photo picker opens with no "Allow access to Photos" question.
2. Pick 2 photos and one 30-second video: they appear under your note within a few seconds, with a progress bar while the video is prepared.
3. Pick a video longer than 1 minute: "Videos can be up to 60 seconds", nothing added.
4. Airplane Mode on, pick a photo that is only in iCloud: "This photo is still in iCloud. Try again with internet."
5. Tap a video: full screen, muted, loops, one tap turns sound on, Close works.
6. From a block screen tap "Get help": "Remember why" shows your text and a photo (that module's photo first if it has one).
7. Swipe up to the app switcher **while a photo is open from the block screen → Get help path**: Ungoon's preview is blurred.
8. Delete one photo: gone. Delete a module: its photos are gone. Settings → "Erase notes and photos on this phone": everything is gone.
9. "Delete account", then open Ungoon again: "Your why" is empty and has no photos.
10. The block screen looks exactly as before: no photo, no note.
11. Settings → General → iPhone Storage → Ungoon grows by roughly the video sizes, not hundreds of MB.
12. Play music, open Your why and tap a video: the music keeps playing while the video is muted. With the Ring/Silent switch on silent, "Sound on" still plays the video's sound; Close lets the music resume. (Step 6 review, 2026-12-05.)
13. In the viewer, mute or unmute with the video player's own control: the top-bar sound toggle follows (VoiceOver reads "Sound, On" / "Sound, Off"). **UNVERIFIED** on iOS 27; if it does not follow, swap `VideoPlayer` for a controls-free `AVPlayerLayer` view.
14. Start importing a 60-s video, switch to another app for a few seconds, come back: the video is added (or "Couldn't save it. Try again.", never "This file type can't be used."). Start one again, go back, open Your why from Settings: it shows the same "Preparing video" and no "Add" tile.
15. Get help → X2 "Look at my why" → tap a video: it waits for ▶. Long-pressing is not needed: the "…" on each thumbnail offers Caption and Delete.
16. Airplane Mode on, pick a **video** that is only in iCloud: "This video is still in iCloud. Try again with internet." Note which errors `loadTransferable` throws (iCloud-only vs. a local item), for the error mapping (**UNVERIFIED**).

Backup exclusion cannot be checked on the phone; it is covered by `WhyMediaStoreTests`.

### NUC vs Mac

- **NUC:** spec edits; PF-34 text; UngoonCore `WhyMedia.swift` + tests; payload privacy additions; static guards.
- **Mac:** everything with PhotosUI, AVFoundation, AVKit, ImageIO (store, importer, views, blur modifier, Settings row, AppTests); simulator photo library seeded with HEIC, JPEG and MOV fixtures; archive.
- **Owner:** 2 answers; checklist with real HEIC, Live Photo, iCloud-only and 4K inputs.

### Risks

- If Step 3 slips, ship X4 media first and add the X1 thumbnail later.
- Backup exclusion is only a hint (Apple, verified); with 1(b) a copy sits in iCloud Backup, readable by Apple unless Advanced Data Protection is on (support.apple.com/102651, verified). App text promises only "Ungoon never uploads them".
- `.complete` protection makes files unreadable shortly after locking (about 10 s, **UNVERIFIED**): a video playing while the phone locks may stop. It also means no widget or extension can ever use the media — document this so nobody moves media into the App Group.
- Import edge cases (iCloud-only originals, Live Photos, ProRes/4K, HDR) and transcode time/size on iOS 27 are **UNVERIFIED**: every failure path has a visible state.
- The temporary video file exists only inside the importing closure (verified); an async copy silently loses the video.
- A sweep while state is unreadable could drop all refs: it runs only after `.loaded`.
- A partner or family photo during a porn or gambling urge may feel wrong: module-scoped media, no autoplay, nothing on the block screen.

### Close-out

Row; weekly log; PF-34 device notes (import times, file sizes, blur check).

---

## Side item R — "rune" (feedback #14)

**Research:** [[research/round1/rune]]. The repo is most likely **`anomalyco/rune`** ("Rune: Native UI framework"): a pre-release, GPU-rendered Rust UI framework with its own renderer, built for coding agents (renders headless to PNG), by Anomaly, the organisation behind `opencode` (verified via `gh api repos/anomalyco/rune`). Its iOS support is listed in the README, but a November 2026 write-up said iOS was not wired yet (**UNVERIFIED** today).

It cannot help Ungoon: block screens are drawn by iOS from 9 fixed fields (verified), and the app is SwiftUI with Apple's own pickers. Using rune would mean replacing SwiftUI with another renderer. A separate Claude Code skill pack, `Rune-kit/rune`, also exists and is not needed either.

**Owner question (yes/no):** "Is the rune you saw github.com/anomalyco/rune? If yes, we won't use it, because iOS draws block screens itself and the app is built with Apple's own toolkit." **Close-out:** record the answer here and mark feedback #14 closed. Size XS.

---

## Owner decisions, in order

> [!todo] Asked one step at a time. Each step's questions are shown only when that step is next.

**Step 1 — Shield → app flow** (plus the two round-wide gates)
- [x] 1.1 Languages for the friends beta: EN only / **EN + DE** (recommended). **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: EN + DE.
- [x] 1.2 "Get help" is also the way to open an app on purpose (Get help → pause → open). Keep the label "Get help"? (**recommended: yes**) **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: yes.
- [x] 1.3 Commit wait: keep Ungoon open; away more than 10 min restarts the wait. OK? (**recommended: yes**) **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: yes.
- [x] Default you can veto: minimum iOS 26.5 (Steps 2 and 3 then drop their notification work). **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: 26.5, slice F dropped.
- [ ] After the device test: run Step 1b (on-shield pause spike)? yes / no.

**Step 2 — Home first**
- [x] 2.1 After the intro: **straight to Home** (recommended, what you asked) / one extra question screen. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: (B) straight to Home.
- [x] 2.2 Real partner connection in the next build (+~1 week, **recommended**) / later (then Step 2D runs before Step 3). **Decided 2026-12-05 (overnight, orchestrator)**: later, as Step 2D; owner 2026-12-09: Step 2D = build 6; done 2026-12-13 (PR #12).
- [x] 2.3 Safety additions: (a) no alert before any blocking is on — yes/no; (b) reminder 6 h before the alert — yes/no (**recommended: yes, yes**). **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: yes, yes.
- [x] Quick fact: do you own `ungoon.app`? *(Obsolete 2026-12-16: the domain is `loggout.com`.)*

**Step 3 — One Get help**
- [x] 3.1 Replace the 1–5 score with "Did you get through it? Yes / Not this time" (**recommended: yes**). **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: yes.
- [x] 3.2 Helplines for everyone: SOS Spielsucht, 143, 147, SafeZone + "144 or 112" (**recommended: all**). **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: all.

**Step 4 — Website blocking**
- [x] Fact first: developer account "Entity type" (Individual / Organization) from developer.apple.com → Membership. **Checked 2026-12-07: Individual.**
- [x] 4.1 No local VPN in v1. **Decided by the owner 2026-12-13: no local VPN; Apple URL filter later.** Specs record the facts only (PF-32, PRD Q15, Flows Q14, Tech A10).
- [x] 4.2 Gambling list order: **Swiss legal sites first** (recommended) / foreign only. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: (A); applied to brief D9(b), PRD WB-2.

**Step 5 — New look** (one decision moment: picture board + block-screen switch on the phone)
- [x] 5.1 Direction: **A Harbour + dark block screen** (recommended) / B / C / mix. **✅ Owner 2026-12-06: Direction A "Hearth"** ("Harbour" was the working name); block screen = light Mist with a Sage "Close" (orchestrator 2026-12-06 — owner may overturn). Applied to brief D11.
- [x] 5.2 Lockdown not red, red only for errors (**recommended: yes**). **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: yes; applied to brief D11, PRD NFR-8, Wireframes §2 / §2.2 / §6.
- [x] 5.3 Mascot: **nowhere** (recommended) / Partner tab only / everywhere. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: nowhere; applied to brief D11, Wireframes §2.2.
- [ ] Request: screenshot of the red lock next to the grey lock.

**Step 6 — Photos and videos in your why**
- [x] 6.1 New phone: photos **stay only on this phone** (recommended) / come with you via iCloud backup. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: (a) stay on this phone (excluded from backup); applied to brief D7, PRD SO-3, Tech §6.1.
- [x] 6.2 "Delete account" also erases your private notes, photos, Commit reasons and urge answers on this phone, plus a separate erase button (**recommended: yes**). **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: yes to both; applied to PRD PR-4, Flows T2 / T7 (`T7-EraseNotes`; the plan's "T4" is Notifications).

**Side item R**
- [ ] R.1 Is the rune you saw github.com/anomalyco/rune? yes / no (link).

---

## Disputed / unverified platform facts

> [!warning] Nothing below is a settled fact. Each row says what would settle it. Sources accessed 2026-12-05; details and verifier notes are in the `research/round1/` notes.

| # | Claim | Status | Source | Settled by |
|---|---|---|---|---|
| U1 | `.openParentalControlsApp` works for an app using **individual** authorization (not a parent app) | **UNVERIFIED** (one sec ships it: release notes v5.2.6) | https://developer.apple.com/documentation/managedsettings/shieldactionresponse/openparentalcontrolsapp ; https://apps.apple.com/us/app/one-sec-screen-time-focus/id1532875441 | Step 1 check 2 |
| U2 | What happens to the blocked app and whether Ungoon cold- or warm-starts after `.openParentalControlsApp` | **UNVERIFIED** (undocumented) | same | Step 1 developer checks |
| U3 | DeviceActivity rejects intervals under 15 min; re-calling `startMonitoring` on a live name breaks `intervalDidStart` | `intervalTooShort` exists (verified); the 15-min value and the re-call bug are **UNVERIFIED** | https://developer.apple.com/documentation/deviceactivity/deviceactivitycenter/monitoringerror/intervaltooshort ; https://developer.apple.com/forums/thread/783153 | Step 1 check 4 |
| U4 | Writes from the ShieldConfiguration extension are dropped; shield text is cached until iOS re-asks | **UNVERIFIED** (forum reports) | https://developer.apple.com/forums/thread/716340 ; https://developer.apple.com/forums/thread/766643 | Step 1b spike |
| U5 | Shield submenu items (`first/second/thirdSecondarySubmenuItemPressed`) arrived in iOS 26.4, not 27; no new iOS 27 cases | 26.4 verified (DocC); "no new 27 cases" **UNVERIFIED** for the SDK | https://developer.apple.com/documentation/managedsettings/shieldaction | Step 1 SDK grep |
| U6 | HIG pre-alert: one button titled like "Continue"; **may the sheet be swiped away?**; does the rule cover Screen Time? | One button verified; swipe-dismiss not addressed (**UNVERIFIED**); Screen Time not named (inference) | https://developer.apple.com/design/human-interface-guidelines/privacy | Plan choice: one button, swipe allowed |
| U7 | 5.1.1(iv) rejections for "Not now" on pre-prompts | **UNVERIFIED** (forum 817672) | https://developer.apple.com/forums/thread/817672 | — (avoided by design) |
| U8 | "Don't Allow" can leave `.notDetermined`, so a re-prompt is possible; never-approved apps appear in Settings > Screen Time | **UNVERIFIED** | https://developer.apple.com/forums/thread/747915 | Step 2 check 4 |
| U9 | SwiftUI `PasteButton` avoids the paste alert like `UIPasteControl` | `UIPasteControl` verified; SwiftUI **UNVERIFIED** | https://developer.apple.com/documentation/uikit/uipastecontrol ; https://developer.apple.com/documentation/swiftui/pastebutton | Step 2 developer check |
| U10 | Background refresh: no timing guarantee; suppressed by Low Power Mode / force-quit / setting off | Guarantee: verified ("won't begin sooner"); suppression list **UNVERIFIED** | https://developer.apple.com/documentation/backgroundtasks/bgtaskrequest/earliestbegindate | Copy never promises timing |
| U11 | The 50-entry web filter cap is global across stores, and exceeding it silently disables filtering | **UNVERIFIED** (field report) | PF-07; https://developer.apple.com/documentation/managedsettings/webcontentsettings | Planner never exceeds 50 |
| U12 | Blocking `example.com` also blocks `www.` / `m.` | **UNVERIFIED** (undocumented) | https://developer.apple.com/documentation/managedsettings/webcontentsettings/filterpolicy | Step 4 check 1 |
| U13 | Apple's adult filter covers private tabs and in-app browsers | **UNVERIFIED** | third-party reports, see [[research/round1/web-blocking]] | Step 4 check 2 |
| U14 | Team `<TEAM_ID>` (owner's, kept out of git) is an Individual account | **UNVERIFIED** (repo doc implies it) | `docs/APPLE-ACCOUNT-DAY.md` §1 | Owner checks Membership |
| U15 | URL filter (NEURLFilter): individual-account teams get approved; `NSPIRConfiguration` required from iOS 27.3 | **UNVERIFIED** (forum 843546; one verifier vote) | https://developer.apple.com/forums/thread/843546 ; https://github.com/apple/pir-service-example | Only when a URL-filter step is planned |
| U16 | systemBlue #0088FF alone explains the light-blue "Close" | Value change verified (HIG change log; hex from mirrors); cause **UNVERIFIED** | https://developer.apple.com/design/human-interface-guidelines/color | Step 5 check 2 |
| U17 | Shield icon rendering (size, template re-tint) and the appearance freeze on iOS 27 | **UNVERIFIED** | https://developer.apple.com/forums/thread/720771 ; https://developer.apple.com/forums/thread/734995 | Step 5 checks 1, 11 + developer check |
| U18 | On iOS the App Group container is removed when the last app of the group is deleted | **Verified** (resolves the dispute): "Unlike in macOS, when all the apps in a given app group are removed from the device, the system detects this condition and removes the corresponding group directory as well." | https://developer.apple.com/documentation/foundation/filemanager/containerurl(forsecurityapplicationgroupidentifier:) | — |
| U19 | Privacy-manifest reason codes for file timestamps (DDA9.1 vs C617.1) and disk space (85F4.1 vs E174.1) | **DISPUTED** (conflicting verifier verdicts) | https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api | Avoided: media code uses none of these APIs |
| U20 | `isExcludedFromBackup` is advisory and can be reset | **Verified** | https://developer.apple.com/documentation/foundation/optimizing-your-app-s-data-for-icloud-backup | — |
| U21 | `.complete` files become unreadable about 10 s after locking | **UNVERIFIED** (timing) | https://developer.apple.com/documentation/foundation/fileprotectiontype | Step 6 device use |
| U22 | Swiss emergency numbers 144 (ambulance) and 112 | **UNVERIFIED** here (no official source fetched) | to fetch: BAG / cantonal emergency services | Step 3 spec pass → PF-30 |
| U23 | SOS Spielsucht 0800 040 080 covers Ticino | **UNVERIFIED** (press only) | [[research/round1/get-help]] | Operator check in Step 3 |
| U24 | Swisslos / Loterie Romande betting domains | **UNVERIFIED** | operator sites | Step 4 NUC check |
| U25 | Bundling official blocklists is allowed (URG Art. 5) | **UNVERIFIED** | — | v1 bundles only 40 hand-picked domains |
| U26 | A 10-minute urge-surfing guide helps for gambling, gaming or porn | **UNVERIFIED** (evidence from smoking/alcohol: Bowen & Marlatt 2009; Kamboj et al. 2017) | https://pubmed.ncbi.nlm.nih.gov/20025372/ | Recorded as an assumption |
| U27 | Which "rune" the owner meant | **UNVERIFIED** (anomalyco/rune most likely) | https://github.com/anomalyco/rune | Owner R.1 |

### Proposed PF additions and corrections (for spec-keeper; [[research/platform-facts]] is not edited by this plan)

| PF | Change | When |
|---|---|---|
| PF-07 | Add: `ManagedSettingsStore.TokenExpiryMessage` and `refresh(_:)` exist from iOS 26.5 (verified, Apple doc JSON); picked app, web and category tokens can expire; follow-up B1. Also: the 50-cap-is-global report stays **UNVERIFIED**. | Step 4 — **written 2026-12-05** |
| PF-09 | Add: token expiry (PF-07) is a likely cause of the "slot == nil" case; the shield now hands off with no slot instead of closing silently. | Step 1 (link only) |
| PF-10 | Add a "device-verified on iOS 27 with individual authorization: yes/no" line after Step 1 check 2. | Step 1 |
| PF-12 | **Correction:** submenu items are iOS **26.4**, not iOS 27 (verified, DocC). Add: Ungoon does not use the submenu (block screens show "Close" + "Get help"). | Steps 1, 3, 5 in order |
| PF-13 | Add a "device-test result" sub-section (browsers, private tabs, in-app browsers, `www.`/`m.` subdomains, what the block page looks like). Add: `.auto(_:except:)` exceptions override both the adult filter and the extra domains (verified). | Step 4 — **written 2026-12-05** (results pending the device test) |
| PF-14 | Add the TN3134 quote "In the Screen Time case, content filters are only supported on child devices" and DTS forum 827228 "by design". Reconfirms refuted. | Step 4 — **written 2026-12-05** |
| PF-16 | Rewrite (still post-v1 spike): URL filter provider listed for iOS 26.0 in TN3134; entitlement open to all paid teams (forum 827228); **before TestFlight** Apple OHTTP-relay onboarding + Identity & Trust registration (RFC 9458 key config, issuer directory, TXT `apple-url-filter=<bundle id>`, canary `www.apple.com/url-filter-test`, HTTP/2 gateway, bearer token); `NSPIRConfiguration` from iOS 27.3 (**UNVERIFIED**, one vote); covers WebKit and URLSession only; user approves with passcode and can switch it off; PIR shard visible to the server; Apple's `pir-service-example` "should not be run in production"; individual-team approval reported once (**UNVERIFIED**). **Correction:** not gated "only by the entitlement". | Step 4 — **written 2026-12-05** |
| PF-18 | Add Step 1's measured re-shield delay. | Step 1 |
| PF-30 | Extend: 143 (https://www.143.ch/), 147 (https://www.147.ch/de/), SafeZone (https://www.safezone.ch/) verified; 144 / 112 to verify on an official source; Ticino coverage of 0800 040 080 **UNVERIFIED**; `checked` date per release. | Step 3 |
| **PF-32 (new)** | Local VPN (`NEPacketTunnelProvider` DNS/SNI filter) — **refuted for v1.** TN3120: "Do not use a packet tunnel provider to implement a network content filter" and "… to intercept all DNS traffic on the system" (verified); Guideline 5.4: VPN apps "may only be offered by developers enrolled as an organization" (verified); a 2.5.1 rejection anecdote (forum 769161); only one enterprise VPN configuration can be enabled at a time, so any other VPN switches it off (verified, NETunnelProviderManager); "4.3(a) after org migration" single case (**UNVERIFIED**); remove the unsourced IPTV example. | Step 4 — **written 2026-12-05** as facts only: the verdict "refuted" is about Apple's supported use; **the v1 product decision stays open** (owner question 4.1) |
| **PF-33 (new)** | Shield rendering: the 9 ShieldConfiguration fields (verified); icon size, tinting and appearance undocumented; template SF Symbols likely re-tinted (**UNVERIFIED**); appearance freeze (forum 720771, **UNVERIFIED** on iOS 27); images must be in the extension bundle (forum 734995); iOS 26 systemBlue values (#0088FF / #0091FF; change log verified, hex from mirrors). Plus Step 5 device results. | Step 5 |
| **PF-34 (new)** | Why-media pipeline: PhotosPicker/PHPicker out of process, no permission or NSPhotoLibrary key without `photoLibrary: .shared()` (verified); `FileRepresentation` file valid only inside the importing closure (verified); image Transferable PNG/JPEG only, `loadTransferable` can fail offline for iCloud originals (verified); `isExcludedFromBackup` advisory (verified); App Group container removed with the last app of the group on iOS (verified quote, U18); reason codes disputed (U19, avoided); transcode time and size **UNVERIFIED**. | Step 6 |
| **PF-35 (new, parked)** | iOS 26.4 "Lock Screen Time access with passcode": has bypass reports; do not promise supporters that protection can't be switched off. | Step 2 — **parked entry written 2026-12-05** in [[research/platform-facts]] §4 |
| §1 + §9 item 6 | **Correction:** replace "~4,800" with ESBK 4,102 domain rows (list of 24 Nov 2026, PDF) + Gespa 1,041 (serial 20261124, signed txt) ≈ 5,100 (verified, counted 2026-12-05: https://www.esbk.admin.ch/de/nicht-bewilligte-online-spiele , https://blocklist.gespa.ch/gespa_blocklist.txt). Add: the official lists contain only unlicensed foreign offers; licensed Swiss operators (ESBK online-casino page: mycasino.ch, jackpots.ch, swiss4win.ch, starvegas.ch, pasino.ch, casino777.ch, casineo.ch, admiral.ch, 7melons.ch, online.swisscasinos.ch) are legal and not blocked by ISPs (verified). | Step 4 — **written 2026-12-05** (PF-28 correction + danger callout; brief D9(b) updated) |

---

## Related

- Next: [[10 Round 2 to release]] · [[11 Squads]]
- [[research/owner-feedback-2026-12-05-testflight1]] · [[research/platform-facts]] · [[research/weekly-log]]
- [[00 Product Brief]] · [[03 Tech Architecture]] · [[04 PRD]] · [[05 User Flows]] · [[06 Wireframes]]
- Research: [[research/round1/shield-flow]] · [[research/round1/home-first]] · [[research/round1/get-help]] · [[research/round1/web-blocking]] · [[research/round1/visual]] · [[research/round1/why-media]] · [[research/round1/rune]]
