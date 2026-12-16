---
type: plan
status: draft
created: 2026-12-13
updated: 2026-12-15
project: Ungoon
aliases: ["Round 2", "Round 2 roadmap"]
tags: [ungoon, roadmap, round-2, release]
---
# Round 2: from today to the first App Store release

> [!success] ✅ 2026-12-13: Squads move before the first App Store release
> Owner decision in the planning session of 2026-12-13 (recorded 2026-12-13 night in the brief §2 callout and [[research/weekly-log]] by the K0 spec pass). It overrides [[00 Product Brief]] §2 "Later" ("Squads (v1.1)"), [[04 PRD]] §8 (Squads row "v1.1 … stub only") and [[03 Tech Architecture]] §9 ("Squads endpoints (v1.1)"). The owner also said: fill the roadmap first, that has higher priority than Squads. The Squads design is in [[11 Squads]].

> [!success] ✅ 2026-12-15 (later): owner answers to the R2-9 legal-pack questions (batch 3)
> Recorded in [[12 Legal and review pack]] (top callout), [[11 Squads]] D16, [[04 PRD]] PA-8 and [[08 Step 7 URL filter]] §13. (1) Policy minimum age = the App Store age rating. (2) Legal L2: our recommendation adopted, an explicit, separate consent before module kinds reach a partner, withdrawable in Settings; new build step **R2-13**. (3) Privacy label: **Sensitive Info Yes**, Other Diagnostic Data Yes, Crash and Performance Data No (closes the batch 2 label question and R2-9 Q3). (4) App Review demo: video + single-user path, no demo accounts in the hosted DB. (5) Legal text reviewer = the owner; controller = the owner as a private person (details stay placeholders). (6) No `squad_stats` upload while "Share my streak" is off. (7) URL filter: removing its configuration in iPhone Settings counts as a switch-off and the partner is told; the filter runs nowhere yet (no PIR server; U4 stays parked to about January 2027).

> [!success] ✅ 2026-12-15 (batch 5): consent design, squad notification ask, erase text
> The owner said yes to three recommendations. (1) **R2-13:** before pairing the app asks whether the partner may see which areas the user is working on, and asks once more when a new kind of module is added; without consent the partner still gets alerts but sees only the overall state; a switch in Settings (T7) withdraws it ([[04 PRD]] PA-8). (2) After a successful squad create or join the notification pre-prompt is offered once, only if permission was never asked (`O7-Squad`, [[11 Squads]] D17). (3) The erase confirmation in Settings also names the weekly squad answer ([[06 Wireframes]] T7-EraseNotes).

> [!summary] What this is
> The roadmap after [[07 Improvement Round 1]] (Steps 1–7, 2D and B1 are merged; 1b and R stay optional). It answers three questions: what is left before release, where Squads go, and when and where the Apple URL filter ([[08 Step 7 URL filter]]) goes.
> - **The roadmap was not empty.** Two v1 features from the brief were never built: F5 schedules and allowances (screen M5) and F10 streak history (screen M10). The streak upload ST-3 is missing, so the partner sees 0 streaks. About 10 App Store blockers are open.
> - **Order:** decisions (R2-0) → blockers and fillers (R2-1 … R2-9) → Squads (R2-11, NUC-only parts may start earlier) → partner consent for module kinds (R2-13, added 2026-12-15) → release (R2-12).
> - **URL filter:** not in v1.0. It ships as **1.1**. The Apple-independent NUC work and the device spike run in parallel with Squads (lane U), so Apple's 4–10+ week onboarding wait overlaps the v1.0 work.
> Written read-only: another agent was working in `~/ungoon` (branch `feat/apple-revoke` @ `64a3bf4`). Nothing in the repo or in existing notes was changed. Doc edits are listed for the spec-keeper at the end.
> Claims are marked **verified** (source) or **UNVERIFIED**. Repo paths are relative to `~/ungoon`.

---

## How this round works

Same rules as [[07 Improvement Round 1]] "How this round works", with three additions:
1. **One step at a time, at most 3 owner questions per step** (07 rule 1). Questions that several steps share are asked **once**, in R2-0. Everything else is "we do X unless you say otherwise".
2. **Order inside a step** (07 rule 2): owner answers → spec-keeper (05 §1 inventory first, then PRD, 06, 03, Brief, OpenAPI, `docs/knowledge/INDEX.md`) → `scripts/sync-specs.sh` → NUC code (UngoonCore + backend, Linux) → GitHub macOS runner (`gh workflow run ci.yml`) → TestFlight (owner) → owner device checklist.
3. **Hosts:** NUC (`adguard-srv`) for specs, backend (local Supabase stack only, then `supabase stop`), UngoonCore, Linux app typecheck, CI scripts and drafts. **GitHub macOS runners** for compile, Simulator, sign and upload (upload is owner only). The MacBook is broken since about 2026-12-10 (repo `CLAUDE.md` Hosts) and is not planned for anything except lane U3 (see there). Owner/phone for secrets, deploy approvals, device checks, testers and submission.
4. **Parallel work rule:** fillers have priority (first claim on GitHub Mac runs and owner phone time), but NUC-only work on Squads (K0–K3 in [[11 Squads]]) may run on its own branch while fillers wait on Mac runs. **No hosted deploy and no Mac run for Squads until R2-2 … R2-6 are closed.**

## Overview

| # | Step | Goal (one line) | Size | Depends on | Status |
|---|---|---|---|---|---|
| R2-0 | **Owner decision batch 1** | Pricing at launch, F5 build or descope, age policy: one message, before code starts. Plus owner actions (testers, Mac minutes, ESBK email) | XS | — | ✅ answered 2026-12-13 (callout in R2-0); owner actions still open |
| R2-1 | **Account delete live** | `revoke-apple` deployed; RT-18 and the hosted `auth.users` delete proven on a phone | S | ✅ key `2M6C6FQQCG` has Sign in with Apple (owner, 2026-12-15) | in progress: `revoke-apple` deployed 2026-12-13; app side from build 9 on; RT-18 on build 10 |
| R2-2 | **Streak upload (ST-3)** | The app uploads `streak_counts` for paired users, so the partner sees real streaks. Stand-alone v1 bug fix | S | — | planned |
| R2-3 | **App Store build path** | CI can archive the `Ungoon` (Release) scheme; TestFlight-only code and placeholders out of the store build; deprecated sign-in init fixed | S–M | — | planned |
| R2-4 | **Schedules and allowances (F5, M5)** | Time windows and allowances that the Monitor enforces, **or** descope with honest copy | L (XS if descoped) | R2-0 | ✅ descoped 2026-12-13: XS copy fix only, M5 after release |
| R2-5 | **Streak history (F10, M10)** | 90-day calendar per module, on-device only | M | R2-2 (same calculator) | planned |
| R2-6 | **Invite link domain** | Invite links on a domain the owner owns, with universal links, or code-only sharing | S | ~~app name/domain~~ ✅ Loggout, `loggout.com` (2026-12-16); domain must move to Cloudflare first | planned |
| R2-7 | **Device proof sweep** | PF-13, PF-18/G11, PF-41 on 26.x, PF-42, #10/#11, B1 points: logged results | S | next TestFlight build (R2-2/R2-3) | planned |
| R2-8 | **Accessibility and previews** | Issue #9 (NFR-8) and #3 (every preview renders), once, after the Squads screens exist | M | R2-3, Squads K5 | planned |
| R2-9 | **Legal and compliance pack** | Privacy policy draft, ESBK/Gespa licence email (sent in R2-0 week), helplines, age rating, review notes, NFR-7 gate | M | R2-0 | planned |
| R2-10 | **StoreKit / Pro (conditional)** | Only if the owner picks "Pro at launch" in R2-0 | L | R2-0 | not built (✅ 2026-12-13: v1.0 free) |
| R2-11 | **Squads** — [[11 Squads]] | 3–8 friends: own overall streaks, a weekly squad streak, a Weekly check-in, an opt-in "rough week" signal, cheers. Counts and states only (D6, D7) | L (slices K0–K6) | R2-0; R2-2 … R2-6 closed before its hosted deploy and Mac runs | in progress: built (K0–K5), backend deployed to hosted 2026-12-15; app side on `nuc/build10`, 3-phone test open |
| R2-12 | **Release freeze and submission** | Final privacy label and policy, store build, screenshots, EN+DE listing, review video, submit | M | R2-1 … R2-11, R2-13 | planned |
| R2-13 | **Partner consent for module kinds (legal L2)** | Explicit, separate consent before module kinds reach a partner, withdrawable in Settings (PA-8, P10, FL-09c) | S–M | R2-9 (✅ 2026-12-15); before R2-12 | built and deployed to hosted 2026-12-15; app side in build 10, uploaded to App Store Connect 2026-12-16; two-phone check open (owner) |
| U | **Apple URL filter lane (ships 1.1)** — [[08 Step 7 URL filter]] | NUC seam now; device spike when a Mac path exists; server and Apple onboarding in January; 1.1 after onboarding | XL, spread over time | own gates, never on the v1.0 path | planned (parallel lane, owner may say "after v1.0") |

**Priority order for agents:**
- R2-0 → R2-1, R2-2, R2-3 in parallel.
- Then R2-4, R2-5, R2-6 and R2-9 in parallel (R2-5 does not wait for R2-4).
- R2-7 on the first TestFlight build that has R2-2/R2-3.
- R2-11 Squads: K0–K3 may start on the NUC as soon as R2-0 is answered; K4 onward and every Mac run and hosted deploy after R2-2 … R2-6 are closed.
- R2-8 after Squads K5 (one accessibility pass, not two).
- R2-13 (consent) any time before R2-12; it touches the pairing screens, so not in the same Mac run as Squads K5 if avoidable.
- R2-12 last.
- Lane U slices U1/U2 on the NUC when agents are idle, after R2-3.

**Rough calendar (estimate, UNVERIFIED):** R2-0 … R2-3 this week and next; fillers to early January; Squads January; one real week boundary in the 3-phone test (+1 calendar week); submission late January / February 2027. Apple's year-end closure for 2026 is UNVERIFIED; it matters only for lane U's O7 form, not for v1.0.

---

## R2-0 — Owner decision batch 1 (now)

> [!success] ✅ Owner decisions 2026-12-13 (later)
> 1. **v1.0 is free, Squads included. No Pro gate on Squads.** R2-10 is not built for v1.0; brief D10 "Pro … squads" goes.
> 2. **F5 (M5 schedules and allowances) moves to after release.** R2-4 becomes the XS descope: honest copy, nothing promised.
> 3. **No 18+ gate for Squads.** Squads follow the app's own minimum age; no separate age confirm (K2-AgeConfirm and `p_adult` are dropped). The app's age rating is set in R2-9 with Apple's questionnaire.

- **Goal:** unblock the steps that change scope. These are the only questions that gate code.
- **Why:**
  - Pricing D10 is still "Proposed (decide before store launch)" ([[00 Product Brief]] §D10) and lists squads in Pro.
  - Age policy Q13 is tied to pricing ([[04 PRD]] §9 Q13: "Decide with pricing before store launch").
  - F5 is v1 scope ([[00 Product Brief]] §2 F5) but not built: `apps/ios/Extensions/DeviceActivityMonitor/DeviceActivityMonitorExtension.swift:12-13` still has "TODO Phase 1: apply/lift each module's store" (verified 2026-12-13).
  - The Squads decision of 2026-12-13 (owner, this session) makes all three urgent.
- **Size / host:** XS, owner.
- **Questions (3), all answered ✅ 2026-12-13 (see callout above):**
  1. **Pricing at launch:** v1.0 all free, Pro/StoreKit in a later update (no R2-10)? Or Pro at launch (R2-10 becomes a blocker; needs the Paid Apps agreement, banking and tax in App Store Connect; that process is UNVERIFIED in our docs)? *This also answers whether Squads are free in v1.0.*
  2. **F5 schedules and allowances:** build M5 before release (R2-4 = L)? Or ship v1.0 with the current behaviour (default schedule is `.always` in code, `ModuleDetailStore.swift:153`; Commit allowance charged at the start of an open until real usage tracking exists, 07 callout "Owner decisions 2026-12-06") and move M5 to 1.x?
  3. **Age policy (PRD Q13) for v1.0:** 18+ for the whole app (or at least for Squads), or a free under-18 option as D10 proposes? Squads put people in groups built around porn and gambling modules.
- **Defaults (we do X unless you say otherwise):**
  - ✅ 2026-12-13: v1.0 is free, Squads included, no Pro gate on Squads.
  - ✅ 2026-12-13: F5 descoped to after release. The M2 read-only "Schedule" row and the allowance copy (`ModuleDetailStore.swift:152`) are rewritten so they promise nothing.
  - ~~Squads are 18+~~ → ✅ 2026-12-13: no Squad age gate; app age rating set in R2-9.
- **Owner actions this week (not questions):**
  - ✅ 2026-12-15: Sign in with Apple is ticked on key `2M6C6FQQCG`. No new key or secret: `revoke-apple` reuses the APNs key and secrets (R2-1; `docs/APPLE-ACCOUNT-DAY.md` §8.2).
  - Send the ESBK/Gespa licence email ([[research/platform-facts]] PF-29: "before store launch"; no record of it was found). It has external response time, so it goes now, not in R2-9.
  - Add at least 2 more internal testers with their own iPhones and Apple IDs (Squads need 3 phones; there are 2 today; internal testers need no Beta App Review, `docs/APPLE-ACCOUNT-DAY.md` §12 item 2).
  - Approve a GitHub Mac-minute budget for Round 2: about **13–20 runs, roughly 70–160 minutes** (5–8 min/run, `docs/log/2026-12-10-github-build6.md`). The last tally was ~58 of 100 after build 7 (`docs/archive/NUC-HANDOFF-BUILD7-PHONE-TEST.md:17`); build 8 and later runs are not tallied. The first R2-2/R2-3 run log starts a fresh tally line.
- **Batch 2 (already open, not re-asked; these are deadlines):**
  - ✅ **Decided 2026-12-16: name Loggout, domain `loggout.com`.** Was: **App name and domain** ([[00 Product Brief]] §4, [[04 PRD]] Q1; `loggout.*` bought 2026-12-10). **Deadline: before R2-6 starts, and at the latest before Squads K5.** It gates R2-6 invite links, the privacy policy URL (R2-9/R2-12) and any external TestFlight (external testers need Beta App Review and a policy URL, `docs/APPLE-ACCOUNT-DAY.md` §12 items 2 and 6). Squads add a new factor: up to 7 squad members learn the app's name ([[11 Squads]] privacy note).
  - ~~**Privacy label "Sensitive Info"** for module kinds~~ **✅ 2026-12-15: Yes** (module kind and Weekly mood; Health No; [[12 Legal and review pack]] §2).
  - **Supabase paid plan** if idle pausing applies ([[03 Tech Architecture]] R-13; pausing UNVERIFIED). Deadline: R2-12.
- **Close-out:** weekly-log entry with the answers; record the Squads decision in the weekly log and the brief (spec-keeper, see Proposed edits).

## R2-1 — Account delete live

- **Goal:** Apple token revocation on delete works on the hosted project, and the hosted `auth.users` delete is proven.
- **Why:**
  - App Review Guideline 5.1.1(v), cited in [[04 PRD]] PR-4 status.
  - `revoke-apple` was built 2026-12-13 (`483a8a1`) and deployed 2026-12-13 (PR #13, `20de4ba`); the app side ships from build 9 on (README "Phase").
  - [[04 PRD]] PR-4: "not yet proven on the hosted project: the auth.users delete (two-phone test step 11)".
  - Build 8 was accepted without the second-phone re-test ([[07 Improvement Round 1]] row 2D).
- **Size / host:** S. Key ready (✅ 2026-12-15) → NUC deploy, owner approves (repo `CLAUDE.md` hard rules) → phone RT-18.
- **Questions:** none.
- **Default:** deploy as soon as the secrets are set. The owner runs RT-18 and step 11 with a throwaway Apple ID account on one phone.

## R2-2 — Streak upload (ST-3)

- **Goal:** the app writes `streak_counts` the way it writes module states, so the partner's P5 shows real streaks.
- **Why:**
  - [[04 PRD]] ST-3/ST-4 are v1. No file under `apps/ios/App/Sources` writes `streak_counts` (grep, 2026-12-13). `LivePartnerService.swift:649-658` falls back to 0. The gap was logged in `docs/log/2026-12-11-build7-phone-test.md:43` ("Same gap for `streak_counts`").
  - `StreakCountPayload` exists only in UngoonCore `Privacy/Payloads.swift:307` and its tests.
- **Link to Squads:** **none on the data side.** Squads do **not** read `streak_counts`; they use a kind-free `squad_stats` row ([[11 Squads]] D7), because ST-3 limits the per-kind upload to paired users. The only shared thing is the day-close hook (`AppModel.swift:300-302, 473-475`). R2-2 builds that hook so it can take a second publisher later.
- **Size / host:** S. NUC (UngoonCore + app service + Linux typecheck + pgTAP for the RPC), then one GitHub Mac compile, then the next TestFlight build.
- **Questions:** none (ST-3 is decided: counts only, paired users, D7).
- **Default:**
  - A `publish_streak_counts(p_counts jsonb)` definer RPC that replaces the whole set with one `updated_at`, mirroring `publish_module_states` (`backend/supabase/migrations/20261212000100_build8.sql:34-110`).
  - The RPC refuses callers who have no active partnership (server-side check; today the gate is only client-side, `AppModel.swift:2019, 2036`).
  - Uploaded on the same triggers as module states (on change, right after pairing, once per launch).
  - `privacy-reviewer` pass. pgTAP in a new file (not `70_build8.test.sql`).

## R2-3 — App Store build path and cleanup

- **Goal:** a store archive without TestFlight-only code, without placeholder text and without the deprecated init.
- **Why (citations checked 2026-12-13):**
  - CI archives only the "Ungoon TestFlight" scheme (`.github/workflows/ci.yml:135-136`). `apps/ios/project.yml:86-95` already defines an `Ungoon` (Release) scheme, documented at `:14` as the App Store archive scheme, and `:12-16` says the TestFlight config is "removed before the first App Store build". So the scheme exists; only CI lacks a store path.
  - TestFlight-only code sits behind `#if DEBUG || DEBUG_TESTFLIGHT` in `AppModel.swift:223`, `Components/ShieldPreview.swift:12` and `ShieldPreviewContent.swift:7`. It must compile out of the store build.
  - T7 says "Privacy policy — coming before release" (`SettingsViews.swift:679-682`).
  - `ASPresentationAnchor()` (= `UIWindow.init()`) in `AppleSignInCoordinator.swift` (README "Phase" says :92).
  - The `actions/checkout@v4` Node 20 warning (`docs/archive/NUC-HANDOFF-BUILD7-PHONE-TEST.md:34`).
- **Size / host:** S–M. NUC edits + 1–2 GitHub Mac runs.
- **Questions:** none.
- **Default:** add a `scheme: store|testflight` input to `ci.yml` and `scripts/ci-sign-check.sh`. TestFlight keeps its Debug section; the store build has none. The privacy row links the final URL once batch 2 names it. The "Squads, coming soon" row (`SettingsViews.swift:55-62`) stays until Squads K5 replaces it.

## R2-4 — Schedules and allowances (F5, screen M5)

Only if R2-0 Q2 says "build before release".
- **Goal:** the M5 editor (time windows per module); the Monitor applies and lifts each module's store at interval start and end; allowance threshold events; [[04 PRD]] SC-1 … SC-6.
- **Why:** [[00 Product Brief]] §2 F5 is v1. Today the "Schedule" row and the "min/day" allowance suggest features that do not exist.
- **Platform limits:** DeviceActivity callbacks can be dropped or late (FB13884981, Brief F5 and risk 2); the monitor extension has about 6 MB of memory (field reports, PF-17); the minimum interval is 15 minutes (`intervalTooShort`, Apple forum 783153, cited in `DeviceActivityMonitorExtension.swift:5`). PF-18 itself is "callbacks are not reliable: refuted"; the re-shield delay after an interval is still UNVERIFIED (R2-7).
- **Size / host:** L. NUC (UngoonCore rules + views, Linux tests), GitHub Macs (compile, Simulator), phone.
- **Questions:** at most one, about the minimum window length (15 min).
- **Default if descoped:** M2/M5 copy rewritten to "always on" (XS); SC stories marked 1.x in [[04 PRD]] §8; the INDEX row updated.

## R2-5 — Streak history (F10, screen M10)

- **Goal:** the 90-day calendar per module ([[05 User Flows]] §1 M10; [[04 PRD]] ST-6, UR-6).
- **Why:** [[00 Product Brief]] §2 F10 is v1. Home already shows streaks. `docs/knowledge/INDEX.md:355` says M10 (and M5) have no code.
- **Size / host:** M. NUC + GitHub Macs. On-device data only, no backend.
- **Questions:** none.
- **Default:** built from local `StreakCalculator` history. Nothing new is uploaded. First descope candidate if the owner wants a faster release (say so in R2-0).

## R2-6 — Invite link domain

- **Goal:** invite links on a domain the owner owns, with associated domains and universal links, or plain code-only sharing.
- ✅ **2026-12-16:** host in code is now `loggout.com`; the page and universal links are still to build.
- **Why (before that):** `AppBrand.swift:9` set `inviteLinkHost = "ungoon.app"`, used in every shared invite (`LivePartnerService.swift:321`). [[06 Wireframes]] W-Q7: "placeholder, decide with the final name". The 07 Step 2 question "do you own `ungoon.app`?" was never answered. No associated-domains setup exists in the repo (grep). Squad invites reuse this link.
- **Size / host:** S. Owner (domain, DNS) + NUC + one GitHub Mac run.
- **Questions:** none new (batch 2).
- **Default:** a `loggout.*` domain the owner already holds. It must **not** be the URL-filter domain (08 §7 item 9: no invite/AASA hosting on the PIR host; see lane U4). ✅ Host = `loggout.com` (2026-12-16). Until the page answers, links fall back to code-only sharing.

## R2-7 — Device proof sweep (owner, phone)

- **Goal:** turn "pending / UNVERIFIED" into logged results before the listing makes claims.
- **Items:** PF-13 web filter rows (decide the `www.`/`m.` duplicates, 07 U12); PF-18/G11 re-shield delay; PF-41 Safari blocker on iOS 26.x (only 27.2.1 tested; minimum is 26.5); PF-42 (does the greyed switch also lock per-site switches?); #10/#11 close-out; B1 token-expiry points (07 B1 row); PF-33/PF-34 when convenient; write-up of the build 2/3/5 per-check results (07 rows "per-check results not logged").
- **Size / host:** S. Owner phone on the first TestFlight build with R2-2/R2-3 (not held back by R2-4). NUC writes the logs and PF rows.
- **Questions:** none.
- **Default:** one checklist doc; results into [[research/platform-facts]] and the weekly log.

## R2-8 — Accessibility and previews

- **Goal:** close #9 (AX5, dark, VoiceOver, 44 pt, Reduce Motion; NFR-8 is v1) and #3 (every `#Preview` renders; also feeds screenshots).
- **When:** after Squads K5, so new screens (M5/M10 if built, K1–K6) are covered in **one** pass.
- **Size / host:** M. GitHub Macs (Simulator), phone for VoiceOver. Whether preview rendering works on the runner is UNVERIFIED.
- **Questions:** none.

## R2-9 — Legal and compliance pack

- **Goal:** everything Apple and the law need that is not code.
- **Items:**
  - Privacy policy draft from `backend/privacy-allowlist.json` ([[04 PRD]] PR-6; `docs/APPLE-ACCOUNT-DAY.md` §12.5). Final only in R2-12, after Squads, which add data. Squad rows are drafted in Squads K1 ([[11 Squads]] §Privacy label).
  - Name the Supabase processor and DPA for eu-west-1.
  - ESBK/Gespa licence email: **already sent in R2-0 week**; R2-9 only files the answer.
  - Helpline re-check: PF-30 Ticino coverage UNVERIFIED; `helplines.json` "checked" 2026-12-05 fails after 90 days.
  - Age-rating answers (follow R2-0 Q3).
  - App Review notes and a demo path for partner and squad features (2–3 Sign in with Apple accounts; whether Apple requires a demo path is UNVERIFIED).
  - Listing copy makes no treatment claims (07 U26 UNVERIFIED; [[05 User Flows]] X2 "promises nothing").
  - NFR-7 gate ("no release if 'Protection repaired' > 5 % of beta launches") cannot be measured without analytics (D7).
  - Crash policy PR-3 ("Proposed — owner to confirm"; no MetricKit code).
  - DSA trader status for EU distribution (UNVERIFIED).
- **Size / host:** M. NUC drafts in the vault; the owner sends and confirms.
- **Draft 2026-12-15:** [[12 Legal and review pack]] (policy EN + DE, label table, age rating, review notes, helplines, ESBK/Gespa email, NFR-7 proposal). Needs owner and legal review; final in R2-12.
- **Answered 2026-12-15 (owner, batch 3):** minimum age = store rating; L2 consent step (→ **R2-13**); review demo = video + single-user path, no demo accounts in the hosted DB; legal reviewer = the owner, controller = the owner as a private person; label Sensitive Info Yes. Details in [[12 Legal and review pack]].
- **Questions (asked when R2-9 is next):**
  1. NFR-7: replace with "owner reads T5 on all tester phones before submission", or keep as written? (open)
  2. One yes/no for all "Proposed" defaults: PRD Q9 timers, ST-2/ST-5, PR-4 90-day retention, PR-5 discreet notifications, Flows Q6/Q7/Q11/Q12. (open)
  3. ~~Crash reporting: Apple's built-in crash reports only, no MetricKit, label Diagnostics = No?~~ **✅ 2026-12-15:** Diagnostics → Other Diagnostic Data **Yes** (heartbeats, matches `PrivacyInfo.xcprivacy`); Crash and Performance Data **No**; repo draft fixed in commit `2e1145d`. [[04 PRD]] PR-3 still says "Apple's own crash reports / MetricKit only (Proposed)": with Crash Data No, no MetricKit upload is built.
- **Defaults:** as in each question's first option.

## R2-10 — StoreKit / Pro (conditional)

- **Goal:** paywall, subscription, restore. Only if R2-0 Q1 = "Pro at launch".
- **Why:** D10 lists "Lockdown periods, squads, AI coach" in Pro ([[00 Product Brief]] §D10).
- **Size / host:** L. NUC + GitHub Macs + owner's App Store Connect agreements.
- **Default:** not built.

## R2-11 — Squads

Full design, stories, data model and hand-off: **[[11 Squads]]**. Summary here only, so the two notes cannot drift.
- **Scope:** one squad per user, 3–8 members (Forming below 3), no squad name ("{owner}'s squad"), own overall streaks (kind-free), a weekly squad streak, a Weekly check-in (Good / Mixed / Rough / Just checking in), an opt-in "rough week" signal, cheers, leave / remove / block / report. Group challenges cut to the first update (the one Squads question). No chat, free text, leaderboard or partner powers.
- **Slices:** K0 spec pass · K1 backend · K2 Edge Function + push · K3 UngoonCore rules · K4 service + store · K5 views · K6 hosted deploy + 3-phone test across a real week boundary. (R2-2 is the streak fix, not a Squads slice.)
- **Host rules:** K0–K3 on the NUC on their own branch, may start after R2-0. K4–K6, every GitHub Mac run and the hosted deploy only after R2-2 … R2-6 are closed. Mac runs about 5–8 (in the R2-0 budget).
- **Question:** only the group-challenges question, asked when R2-11 is next. Pricing and age are R2-0 Q1/Q3.
- **Calendar:** start the K6 TestFlight by a Friday so one Sunday→Monday boundary falls inside the test; that adds about one calendar week before R2-12.

## R2-12 — Release freeze and submission

1. Final App Privacy label (Sensitive Info Yes, Other Diagnostic Data Yes, Crash Data No, ✅ 2026-12-15, + the Squads rows) and privacy policy at its URL (`docs/APPLE-ACCOUNT-DAY.md` §12.5); the owner fills the controller placeholders and reviews the text.
2. Fix the stale "Email Address — Yes" draft row (Sign in with Apple only, D8).
3. Re-check `PrivacyInfo.xcprivacy`.
4. Store build through the R2-3 path; RT-18 and the device checklist on that exact build.
5. Screenshots: the GitHub Simulator uses the fake Screen Time adapter, so the owner captures real block screens on the phone.
6. EN+DE listing (NFR-9) and review notes from R2-9, with the **review video** of the partner and squad flows (owner records it on this build; no demo accounts in the hosted DB, ✅ 2026-12-15).
7. Submit (owner).
- **Size / host:** M. Owner + NUC + 1–2 GitHub Mac runs. **Questions:** none beyond batch 2.

## R2-13 — Partner consent for module kinds (legal L2)

- **Goal:** module kinds reach a partner only after an explicit, separate yes, withdrawable in Settings (✅ owner 2026-12-15, our recommendation adopted; [[12 Legal and review pack]] §1 L2).
- **Design (behaviour ✅ owner 2026-12-15; wording and the PA-8 rules 1–11 Proposed):** [[04 PRD]] PA-8, [[05 User Flows]] P10 + FL-09c, [[06 Wireframes]] P10. Without consent the partner gets the existing "overall state only" view (`profiles.partner_view = 'overall'`, P5-OverallOnly); the module is not hidden, so tamper and silence alerts still work.
- **Items:** P10-Ask before P3 and before a PA-7 request; P10-NewKind once per new kind; T7 switch; write `partner_view` before the first module-state upload; P5-OverallOnly wired; existing paired testers see P10-Ask once; EN + DE strings; tests (UngoonCore payload tests, pgTAP for the `overall` read path, which exists today but is unused).
- **Server (one migration + functions, deployed before the app build; owner approves the deploy):** default `partner_view = 'overall'` and reset all existing profiles to it; close the `unlock_requests` gap with `partner_requests()`; neutral `unlock-respond` reply and `web_blocker_off`; `end_partnership` resets the consent ([[03 Tech Architecture]] §7 warning callout). Older builds keep working, but their users cannot say yes and a partner on an older build no longer sees open requests of a friend without consent in the app (the push still comes). A consent record only if legal review asks for it (L2 (ii)).
- **Size / host:** S–M. NUC + 1–2 GitHub Mac runs; one two-phone check (owner).
- **Deployed 2026-12-15 (owner approved).** Partners on build 9 or older cannot answer requests in the app from anyone who has not agreed (at first everyone) until both phones run build 10 (uploaded 2026-12-16): update all phones the same day.

---

## URL filter: when and where (lane U, ships as 1.1)

### Already decided (not re-asked)
- Deferred 2026-12-07; Step 7 became the Safari content blocker ([[08 Step 7 URL filter]] §13 warning callout; [[09 Step 7 Safari blocker]]).
- 2026-12-13: no local VPN in v1, Apple URL filter later ([[00 Product Brief]] D9(b)/F4, [[04 PRD]] Q15, PF-32).
- Owner answers of 2026-12-07 still hold (08 §13): server + domain yes, but only after Apple's answer (or 14 days) **and** after gate 1a; careful porn list; partner alerts = switch-off at once, filter fault never, service problem as the passive `web_filter_service_problem`.
- ✅ 2026-12-15: **removing the URL-filter configuration in iPhone Settings counts as a deliberate switch-off**, so the partner is told (as built in the ADR-0004 draft on `nuc/url-filter`); device test 5 gains a "delete the configuration" case (08 §11). **The filter runs nowhere yet:** no PIR server exists; U4 (server, neutral domain, Apple onboarding) stays parked to about January 2027.
- Individual account: Apple DTS answered on the forums 2026-12-08 that Individual teams have been onboarded (08 §13 "Apple's forum answer"; not a guarantee).

### Timing options

| Option | What | Earliest 1.1 / store | Verdict |
|---|---|---|---|
| A | Hold v1.0 until onboarding is done | v1.0 about March–April 2027 (estimate; 08 §9 calendar is void) | No. Delays Squads and release, and makes the first review riskier (Network Extension on a first Screen Time app from an Individual account) |
| **B** | **Start the Apple-independent work and the spike now, in parallel with Squads; ship as 1.1** | 1.1 about February–April 2027 (estimate, UNVERIFIED) | **Recommended.** The 4–10+ week onboarding wait (08 §9 slice 5) overlaps the v1.0 work |
| C | Park until v1.0 is out | 1.1 about 2.5–4 months after release | Fallback. If gate 1a cannot run by mid January, B becomes C and nothing is lost |

### Sub-steps

| # | Sub-step | Size | Host | Starts | Gate |
|---|---|---|---|---|---|
| U1 | Seam: `protocol UrlFilterAdapter` + Fake + tamper classifier in `UngoonCore/UrlFilter/`; new **ADR-0004** (ADR-0003 is the Safari blocker) (08 §4.1). The **prefilter builder** is gated: its Bloom test vectors come from Apple's BloomFilterTool on a Mac (08 §5 step 8, §9 slice 2); a GitHub-runner run of that tool is UNVERIFIED | S–M | NUC (seam, fake, classifier); Mac or runner (test vectors) | after R2-3, when NUC agents are idle | owner unpark (B) |
| U2 | List pipeline: a new `scripts/url-filter/` as 08 §5's body says, outputs to `/mnt/data/ungoon/url-filter/<date>/`. **Proposal (not in any doc):** read the same source snapshot as `scripts/safari-blocker/` so both layers ship one list version (09 §5.1 reused 08 §5's steps) | S | NUC | with U1 | owner unpark (B) |
| U3 | **Dev-build spike (slice 1, gate 1a):** device tests 5, 7, 7b, 8 plus a new "greyed switch" test (PF-42 analogue; 08 §14 UNVERIFIED). App on the phone: Mac repair, or a GitHub runner building a development-signed app installed over the air (UNVERIFIED without a Mac, incl. Developer Mode). **Spike server: NUC staging** (08 §3.8), the owner approves its Swift build once (research url-filter §6). The 08 §9 "on the Mac, same Wi-Fi" option is out while the Mac is broken | S (once a Mac path exists) | owner + Mac/runner + phone + NUC | as soon as possible | none before spend; it **is** gate 1a |
| U4 | **Apple onboarding:** server (Hetzner CX23, about €8–9/month incl. backups, 08 §13 Q1, price UNVERIFIED), its own Cloudflare zone with 3 DNS-only hostnames and TXT `apple-url-filter=ch.phish.ungoon` (never changeable after onboarding, 08 §3.3), App ID `ch.phish.ungoon.URLFilter` (O3), CloudKit Identity & Trust form (O7), wait for "Successfully Onboarded" (O8) | M + 4–10+ weeks wait | owner (purchase, DNS, form) + NUC | after gate 1a; realistically January 2027 | gate 1a + domain |
| U5 | App wiring (slice 6): `NEURLFilterAdapter` behind `#if UNGOON_URL_FILTER`; ExtensionKit extension in `apps/ios/Extensions/URLFilter/` (extension point `com.apple.networkextension.url-filter-control`; proposed PF-37); M9 status row; backend `url_filter_off` and `heartbeats.url_filter_state` (**not** `web_filter_off`, which clashes with the existing `weaken_change` value; follow `20261209000100_web_blocker_enums.sql`); passive `web_filter_service_problem`; separate `project.urlfilter.yml`; Brief D1 App ID table update | M | NUC + GitHub Macs | during the onboarding wait | — |
| U6 | TestFlight with the filter only after onboarding, then 1.1. **Never submit a URL-filter build before onboarding plus a passing TestFlight run** (08 §4.6) | S | owner | after U4 | Successfully Onboarded |

### Rules and risks for lane U
- **The spike overwrites the TestFlight app.** 08 §8 O4: the dev build installs with the same bundle ID over the TestFlight build, which also drops the live Screen Time setup and pairing on that phone. Use a **spare iPhone** (O4's preference). Otherwise run U3 outside the R2-7 sweep and the Squads K6 test window.
- **Riskiest unknown:** the URL filter alongside the Screen Time web filter and a VPN, and "one URL filter per device" (08 §14, test 8, UNVERIFIED). Answer it in U3 before any spend.
- **The Safari blocker stays** after 1.1 (VPN-proof, offline, PF-41).
- **The v1.0 store build keeps `project.screentime.yml`.** Lane U never touches the v1.0 path.
- **Domain (privacy):** users never see these hostnames, but anyone reading the network's DNS logs does (household, employer). A brand-named host such as `issuer.loggout.*` tells them the device runs a porn/gambling filter app (08 §7 item 2: the issuer may see device IPs, UNVERIFIED). So the default is a **neutral, non-brand domain in its own zone** (08 §3.3/§3.4). Cloudflare subdomain (child) zones may be Enterprise-only (UNVERIFIED), another reason for a separate domain. It must differ from the R2-6 invite/AASA host (08 §7 item 9).

### Owner questions for lane U (when it is next)
1. **Start lane U now (B, default) or after v1.0 (C)?** B is recommended; it costs nothing until U4.
2. *(At U4 only, after gate 1a)* Buy a neutral, non-brand domain for the URL-filter servers now (default, about €10/year, UNVERIFIED), independent of the app name?

**Default for U3:** keep the Mac-repair route as the plan; try the runner over-the-air route once (one GitHub run) unless the owner says otherwise.

---

## What the owner must decide, and by when

| When | Decision or action | Gates | Source |
|---|---|---|---|
| ~~**This week (R2-0)**~~ ✅ answered 2026-12-13 | Pricing at launch (D10, incl. Squads free), F5 build or descope, age policy Q13 | R2-4, R2-10, R2-11 | Brief §D10, PRD Q13, Brief §2 F5 |
| This week (owner actions) | ~~SIWA checkbox~~ ✅ 2026-12-15; ESBK/Gespa email; ≥2 more internal testers; Mac-minute budget (13–20 runs) | R2-1, R2-9, R2-11, all Mac steps | APPLE-ACCOUNT-DAY §8.2, §12.2; PF-29 |
| Before R2-6 / at the latest Squads K5 | ~~App name and domain~~ ✅ Loggout, `loggout.com` (2026-12-16) | R2-6, R2-9 policy URL, external TestFlight | Brief §4, PRD Q1 |
| Before R2-12 | ~~"Sensitive Info" label~~ ✅ 2026-12-15; Supabase plan; controller details in the policy; review video | R2-12 | APPLE-ACCOUNT-DAY §12.5, Tech R-13, [[12 Legal and review pack]] |
| When R2-9 is next | NFR-7 replacement; one yes/no on the Proposed defaults; ~~crash policy~~ ✅ 2026-12-15 | R2-12 | PRD NFR-7, Q9, PR-3/4/5 |
| ~~When R2-13 is next~~ ✅ 2026-12-15 | ~~Confirm the consent design (PA-8, P10)~~ | R2-13 | [[04 PRD]] PA-8 |
| When R2-11 is next | Group challenges: cut to the first update (default) or one preset | R2-11 scope | Brief D6; [[11 Squads]] |
| When lane U is next | Lane U now (B) or after v1.0 (C) | U1–U3 | 08 §13, §15 |
| Mid January 2027 | URL-filter domain + VPS (only after gate 1a) | U4 | 08 §13 answer 1 |

**Not re-asked (already decided):** no local VPN, URL filter later (2026-12-13) · Sign in with Apple only · fixed 36 h heartbeat · partner sees per-module levels, 1:1 · bundle prefix `ch.phish.ungoon` · Individual account · EN+DE (NFR-9) · Safari blocker lists (09 §13) · Squads before release (2026-12-13).

---

## Proposed edits to existing docs

For the **spec-keeper**, to apply once the agent now working in `~/ungoon` is done and the owner has answered R2-0. **Applied 2026-12-13 (night) by the K0 spec pass**, adjusted to the R2-0 answers (F5 after release; Q13: no Squad age gate), except item 7 (repo docs, left for the repo pass). Order follows 07 rule 2. Squad-specific spec edits are listed in [[11 Squads]] §K0; this list covers the roadmap and the brief-level lines.

1. **[[research/weekly-log]]** — new 2026-12-13 entry: "Owner: Squads move before the first App Store release (overrides v1.1). Roadmap [[10 Round 2 to release]], design [[11 Squads]]. URL filter = 1.1, lane U."
2. **[[00 Product Brief]]**
   - §2 "Later" line (:176) → "**Later:** Spielsperre flow (v1.1), Apple URL filter (1.1, [[08 Step 7 URL filter]], Apple lane started in parallel, see [[10 Round 2 to release]] lane U), Android (v2), an AI coach on Claude Haiku that can never see browsing data (v2), pricing/StoreKit (pre-launch), and a possible "overall state only" partner privacy option (D6)." **Keep the Spielsperre flow at v1.1**; only Squads leave the line.
   - New callout under §2: "✅ 2026-12-13 (owner): Squads move into v1.0, before the first App Store release ([[11 Squads]])."
   - §D6 Squad bullet: add "v1.0 scope: [[11 Squads]]; group challenges in the first update" (after the challenges question is answered).
   - §D7 list of what the backend stores: add "squad memberships, Weekly check-ins (the mood only if the person opted in to share it), kind-free overall streak counts for squad members".
   - §D10: after R2-0 Q1, record "Squads free in v1.0; a later Pro may gate creating extras, never joining" (only if the owner keeps the default).
   - §D1 App ID table: note `ch.phish.ungoon.SafariBlocker` (already outdated: "at most 4 extensions" vs 5+ App IDs) and the future `ch.phish.ungoon.URLFilter` (lane U5).
3. **[[04 PRD]]**
   - §8 "Out of scope v1": delete the Squads row (:821).
   - §6: new "F6b · Epic SQ: Squads" (SQ-1 … SQ-16 from [[11 Squads]]); §7 traceability row.
   - §6 F5 (SC-1 … SC-6) and F10 (ST-6): mark "1.x" if R2-0 descopes them; §7 traceability line for F5 (:796) accordingly.
   - PR-1 summary: add squad data classes. PR-4: export/delete include squad rows; "blocks made against me are not exported". PR-6: label/policy rows for squads.
   - §9 Q13: record the R2-0 answer.
4. **[[07 Improvement Round 1]]**
   - Summary callout and "Related": add "Next: [[10 Round 2 to release]]".
   - Step 7 row: add "URL filter = lane U in [[10 Round 2 to release]] (1.1)".
5. **README** documents table: add rows
   - `| 10 | [[10 Round 2 to release]] | Roadmap from 2026-12-13 to the first App Store release: R2-0 … R2-12, Squads, URL filter lane U | Draft |`
   - `| 11 | [[11 Squads]] | Squads v1.0 design: stories SQ-1…SQ-16, screens K1–K6, data model, D7 proof, slices K0–K6, hand-off | Draft |`
   - "Phase" row: "Next: [[10 Round 2 to release]]". Reading order: add 10 after 07.
6. **[[03 Tech Architecture]]**
   - §6.3 stubs (:517-518): replace "v1.1 … no API" with the [[11 Squads]] §Data model tables.
   - §6.4 allowlist (:535, :562): add every new column; Exception 1 now covers display names shown to up to 7 squad members.
   - §8.2 RLS table (:721): `squads`, `squad_members` → "no direct access; definer reader `squad_overview()` only".
   - §9 (:784) and the API list (:526): remove "Squads endpoints / API (v1.1)".
   - R-14 / A10: add the lane U pointer.
7. **Repo (spec-keeper's repo pass, later, not by this note):** `docs/knowledge/INDEX.md` (:39, :60, :355), `docs/decisions/ADR-0002` (:9, :20), `api/openapi.yaml` (:1855, :1918), `docs/APPLE-ACCOUNT-DAY.md` §12 step 5 label draft (squad rows, drop the stale email row).

---

## Review notes

Three reviews (privacy, facts, sequencing) ran on the draft. Fixed:
- **High (facts H1, sequencing H1/H2):** the roadmap's Squads defaults contradicted the design (3 squads vs one, 7-day vs 30-day bar, real-time "rough day" tap vs weekly answer, "modules-on count" shown vs never shown, two meanings of "S0", Mac-run counts). R2-11 now only summarises [[11 Squads]]. R2-0 keeps 3 questions; pricing, age and F5 are asked there once; R2-11 asks only the challenges question.
- **High (facts H2, sequencing H3):** R2-2 no longer claims Squads read `streak_counts`. It ships `publish_streak_counts` only; `publish_squad_stats` moved into Squads K1/K4.
- **High (facts H3):** the Squads decision is cited as "owner, 2026-12-13, this session; not yet recorded", with a recording task.
- **High (sequencing H4):** app name/domain now has a deadline (before R2-6, latest K5).
- **Med:** U1 split (prefilter vectors need a Mac or runner); U2 follows 08 §5's `scripts/url-filter/` and marks the shared snapshot as a proposal; spare-phone rule for the spike (08 §8 O4); explicit owner unpark question (B vs C); U3 spike server = NUC staging; neutral non-brand URL-filter domain (privacy + Cloudflare child-zone UNVERIFIED); Mac budget raised to 13–20 runs as an owner action; R2-5/R2-6/R2-9 parallel with R2-4; R2-7/R2-8 no longer gate Squads, one a11y pass after K5; week-boundary test timing; ESBK email moved to R2-0 week.
- **Low:** corrected citations (`ci.yml:135-136`, the `DEBUG_TESTFLIGHT` files instead of `LicencesView.swift:43`, `project.yml:86-95` scheme exists, forum 783153 for the 15-min minimum, 07 callout wording, "Sensitive Info" without "/ Health", 08 §3.3 never-change list, 08 §13 for the price); Spielsperre kept at v1.1 in the brief edit.
- **Rejected:** none of the high/med findings. Squad-level findings are handled in [[11 Squads]] "Review notes".

## Related
[[00 Product Brief]] · [[04 PRD]] · [[05 User Flows]] · [[07 Improvement Round 1]] · [[08 Step 7 URL filter]] · [[09 Step 7 Safari blocker]] · [[11 Squads]] · [[research/platform-facts]] · [[research/weekly-log]]
