---
type: log
created: 2026-12-03
updated: 2026-12-03
project: Ungoon
tags: [ungoon, log]
---

# Weekly log

Session notes for [[Ungoon/README|Ungoon]], newest at the bottom. One entry per session: what finished, open owner questions, next 3 tasks. Mac sessions write `docs/log/YYYY-MM-DD-mac.md` in the repo; the NUC folds them in here.

## 2026-12-03 — NUC — planning pack + Phase 0 build
- Finished:
  - **Planning pack** in this folder: [[00 Product Brief]] (D1–D10, F1–F10), [[02 Competitor Analysis]], [[03 Tech Architecture]], [[04 PRD]] (86 stories ON/MO/LV/WB/SC/PA/UR/TA/SO/ST/PR/NFR), [[05 User Flows]] (47 canonical screens O/M/S/P/X/T, FL-01…FL-10), [[06 Wireframes]] (173 state wireframes), [[research/platform-facts]] (PF-01…PF-31). 119 wikilinks, 0 unresolved.
  - **Repo `~/ungoon`** (local only, no commits yet, no GitHub repo): XcodeGen `apps/ios/project.yml` (Simulator, `FakeScreenTimeAdapter`) and `project.screentime.yml` (real FamilyControls adapter + 3 extensions, compiled only with `UNGOON_FAMILY_CONTROLS`); SPM package `UngoonCore` (rules engine, privacy payloads, adapter protocol); SwiftUI app shell for onboarding, modules, partner, SOS, settings (93 Swift files under `apps/ios`); Supabase CLI project in `backend/` (4 migrations, RLS, 7 Edge Functions incl. tamper watchdog cron); `api/openapi.yaml`; `.claude/` with 8 agents, 5 skills, hooks `repo-guard` (enforces `PHASE: 0`), `privacy-guard` (D7 name scan), `post-edit-swift`; ADR-0001 (adapter seam), ADR-0002 (Supabase); `docs/APPLE-ACCOUNT-DAY.md`; `docs/MAC-HANDOFF.md` + 9 `host:mac` issues in `docs/issues/`.
  - **Privacy (D7):** `backend/privacy-allowlist.json` lists every backend column (116) and matches the pgTAP list; the forbidden identity-field grep over `backend/` and `api/` found no defects. Nothing sent to the backend carries an app, site, domain or token.
  - **Done-criteria check, all PASS:** UngoonCore `swift test` 190 tests / 15 suites; `supabase start` + `db reset` (4 migrations + seed); `supabase test db` 246 pgTAP tests in 4 files; Deno tests 48 passed; `supabase stop` left no containers; `scripts/verify.sh` rc=0 (skips only the app build, which needs macOS + Xcode); `swiftc -parse` over 56 app/extension files, 0 failures; both `.xcstrings` and `.claude/settings.json` valid JSON; hooks executable.
  - Small fix: `__pycache__/` and `*.pyc` added to `.gitignore` (the privacy hook leaves a `.pyc` behind).
  - `docs/specs/` mirrored from this folder by `scripts/sync-specs.sh`; `docs/knowledge/INDEX.md` now maps every story and screen ID to its heading and to the code/test files that mention it. Stories with no repo reference yet: ON-1 (built as `O1ExplainerView`, just not tagged), NFR-1, NFR-2, NFR-5, NFR-10, NFR-11, NFR-12; screens M5, M9, M10, S4, S9.
  - Project index [[Ungoon/README|README]] created; [[05_Projects]] entry updated.
- Cost: none. No accounts created, nothing published, no Supabase cloud.
- Open questions for the owner:
  - **Apple Developer account (D4, blocking).** On the day it is active, follow `~/ungoon/docs/APPLE-ACCOUNT-DAY.md` and request the Family Controls distribution entitlement for every bundle ID the same day (1–6 weeks wait, PF-03). Confirm the bundle prefix `ch.phish.ungoon` (provisional, D1).
  - **Proposed brief decisions** D4, D7, D8, D9, D10, plus the 13 proposed brief edits in [[research/platform-facts]] §9 (none applied yet).
  - Brief §4: final name, heartbeat threshold (proposed 36 h, 24/36/48/72 h), partner sees per-module level or only the overall state (proposed: per module, with an opt-in "overall only").
  - [[03 Tech Architecture]] §14 A1–A9 (iOS 26.0 vs 26.5 minimum, DeviceActivityReport extension, `supabase-swift` vs hand-written client, retention 90 days, max 3 Custom modules, 40 + 10 domains, hosted region/plan).
  - [[04 PRD]] §9: Q7 (extension network calls, assumed no), Q9 (cooldown and allowance defaults), Q10–Q11, Q13 (age policy), Q14 (SOS-Spielsucht helplines in v1).
  - Create the GitHub repo `Yuwoii/ungoon` (private) so the orchestrator can push and `scripts/open-mac-issues.sh --yes` can open the `host:mac` issues.
- Next 3 tasks:
  1. Mac: first Simulator build of `project.yml`, fix compile errors in `App/`, run AppTests (54 store tests) and UngoonCore on Darwin (`docs/MAC-HANDOFF.md`, issues 01–02).
  2. Mac: Fake-adapter walk-through and preview screenshots (issues 03–04), then the accessibility pass (issue 09).
  3. NUC: fill the gaps from the INDEX map: screens M5 (schedule and limits), M9 (web blocking), M10 (streak history), S9 (unlock status); tag ON-1 in `O1ExplainerView`.

## 2026-12-03 — Family Controls (Distribution) approved, account-wide
- The distribution request on developer.apple.com was a single "Request entitlement" button with **no bundle-ID input**; Apple approved it **within minutes at account level** (email: "assigned to your account … you can now configure this capability for eligible apps"). This supersedes the open question above ("request … for every bundle ID", "1–6 weeks wait"): no per-ID requests, no wait, no longer the long pole.
- Remaining owner step: register the 5 App IDs + App Group, enable the managed capability **"Family Controls (Distribution)"** on each App ID (Certificates, Identifiers & Profiles → App ID → Additional / Managed Capabilities), refresh provisioning profiles. Docs updated: [[research/platform-facts]] PF-02/PF-03, [[00 Product Brief]] D4 + risk 1, [[03 Tech Architecture]], [[04 PRD]], [[Ungoon/README|README]], repo `docs/APPLE-ACCOUNT-DAY.md` and friends.

## 2026-12-04 (NUC + Mac)
**Finished:** hosted Supabase `ungoon` deployed (schema 0100–0400, 7 functions, watchdog cron, APNs key `2M6C6FQQCG` probed OK); Mac sessions 1+2 merged (Simulator build clean, 140 app tests on Mac / 138 on Linux, 191 core tests, Family Controls type-check passes, S5 DEBUG hand-off rows); unpairing is immediate at every level with a tamper-style alert (migration `20261204000100` retires `unpair_with_lockdown`, local only — not deployed yet); X6 helpline + M2 sent-request banner decided.
**Open owner questions:** in-app "unpaired" alert card (proposed: one-time Home card for both sides, server keeps who/what/when 30 days); deploy migration 20261204000100 + functions to hosted.
**Next 3:** (1) owner: macOS 27.2.1 + Xcode 27 on the Mac (iPhone is on iOS 27), data cable + Trust/Allow; (2) first device build with `project.screentime.yml` and the real adapter; (3) wire the app to the hosted backend (Sign in with Apple key needed).

## 2026-12-05 — NUC — Improvement Round 1 planned
**Finished:** [[07 Improvement Round 1]] rewritten as the in-depth plan (Steps 1–6, optional 1b, conditional 2D, side item R "rune", backlog B1 token expiry; shared conventions for IDs, routing, PF numbering PF-32..35; owner questions capped at 3 per step; disputed/unverified facts U1–U27 and proposed PF additions). Research notes in `research/round1/` (shield-flow, home-first, get-help, web-blocking, visual, why-media, rune). No spec, code or platform-facts edits.
**Open owner questions:** Step 1 only for now (languages EN/EN+DE; "Get help" also opens apps on purpose; Commit wait rule; veto on iOS 26.5 minimum).
**Next 3:** (1) owner answers Step 1; (2) spec-keeper applies Step 1 spec changes (05 §1 first); (3) NUC UngoonCore slice A + E, then Mac build and TestFlight.

## 2026-12-05 — NUC — Improvement Round 1 Step 1: spec pass + NUC build (Mac checks pending)
- Finished:
  - Step 1 spec changes applied (05 User Flows §1 first, then PRD, Wireframes, Tech Architecture; S7 → X1 · Get help with `X1-Shield-*`, new S10 Nudge pause, S6 in the app, G2 hand-off v2, G11 re-shield) and synced to `docs/specs/`.
  - NUC code on branch `round1` (not committed by this session): hand-off record v2 (id, optional slot, opaque target); UngoonCore `ShieldButtonPolicy`, `SessionRequest` / `ReshieldSchedule`, `ShieldLiftRules`, `ShieldTopCard`, adapter `openSession` / `endSession` / `openSessions`; `Extensions/Shared` `ShieldApplier` (with a shield-only store wrapper, so the apply / lift path cannot touch `ungoon.web`), `ShieldCopy`; ShieldAction answers `.openParentalControlsApp` on "Get help"; routing through one `helpPresentation` cover; `App/Sources/Features/Help/` X1 Get help, S10 Nudge pause, S6 Commit wait + reason; Monitor ext re-shield; EN + DE strings.
  - Review fixes: a second app or site of the same module during a live open now gets `X1-Shield-OpenToo` ("Open it too (until 14:13)", same end time, no open counted) instead of a wrong "open" card; S6-TooShort only after the field loses focus; VoiceOver announcements when the S10 pause and the S6 wait end (S6 also per minute); DE fixes ("It resets at midnight.", one partner term).
  - Linux checks green: UngoonCore `swift test` 250 tests; `scripts/app-typecheck-linux.sh` (store tests on Linux) green.
- Pending: **Mac** build of both specs and the full test plan (SwiftUI views and the FamilyControls code were written on the NUC and are not compiled yet); TestFlight; owner device checks 1–11. PF-10 (`.openParentalControlsApp` under individual authorization) and PF-18 / G11 (minute the block came back) stay open until those checks.
- Open questions for the owner: the overnight Step 1 decisions (EN + DE, "Get help" also opens on purpose, Commit wait needs Ungoon in front, iOS 26.5 minimum); whether opening a second app of the same module during an open should be free (current: yes, until the same time) or cost another open.
- Next 3 tasks: 1. Mac: xcodegen both specs, fix compile errors, run AppTests + previews (ios-build-verify). 2. Mac: archive + TestFlight with the App Review note. 3. Owner: Step 1 device checklist; then decide Step 1b.

## 2026-12-05 — NUC — Improvement Round 1 Step 2: Home first, supporter path, fixed 36 h (Mac checks pending)
- Finished:
  - Step 2 specs applied (05 §1 first: O2-PreAlert, O7-Partner, M1-Start / M1-Supporter / M1-NeedsAccess, FL-01b, FL-09b, ON-8, TA-3 fixed 36 h, TA-3a, TA-3b, T3 retired) and synced to `docs/specs/`.
  - NUC code on branch `round1` (not committed by this session): Home first (2 intro pages → Home), just-in-time Screen Time gate, add-module flow with O6 through the adapter, supporter path with `PasteButton`, check-in reminder (+30 h), best-effort background heartbeat, T3 code deleted; migration `20261205000100_fixed_heartbeat_threshold.sql` (local only, not deployed).
  - Review fixes: O3-Resume "Continue with {Module}" + "Not now"; module saved disabled the moment O3-Denied appears; Home banner offers to continue a waiting module after access is allowed in Settings; locked-device background run re-queues itself; cold background heartbeat keeps the stored self-check counts; no reminder with 0 modules on; supporter line "You're alerted if there's no check-in for 36 h" (hidden / replaced with 0 modules on); `PasteButton` closure nonisolated; Get help colour #C2185B (4.5:1+) and VoiceOver label; DE strings for the Step 2 screens; INDEX code map; PF-35 parked entry in [[research/platform-facts]].
  - Linux gate green: UngoonCore 256 tests; app typecheck 294 tests; `verify.sh` pgTAP 330 / Deno 49 / OpenAPI lint. Build notes: repo `docs/log/2026-12-05-round1-step2.md`.
- Pending: Mac build of both specs + AppTests + screenshots; built Info.plist check for `BGTaskSchedulerPermittedIdentifiers`; device Paste check (no paste alert, no crash); TestFlight; owner checks 1–7. **Checks 8–9 need Step 2D** and are covered only by pgTAP until then.
- Open questions for the owner: the overnight Step 2 decisions (B straight to Home, real partner connection later as Step 2D, 36 h additions a + b); the brief D6 still quotes the partner line as "checks in at least every 36 h" (owner-only text; proposed: "You're alerted if there's no check-in for 36 h"); do you own `ungoon.app`?
- Next 3 tasks: 1. Mac: xcodegen both specs, fix compile errors, AppTests + previews (ios-build-verify). 2. Mac: archive + TestFlight (Steps 1 + 2). 3. Owner: Step 2 device checklist 1–7; then Step 2D (Sign in with Apple key + hosted deploy) before Step 3.

## 2026-12-05 — NUC — Improvement Round 1 Step 3: one Get help everywhere (Mac checks pending)
- Finished:
  - Step 3 specs applied (05 §1 first: X1-Home-Paired / X1-Home-Solo, X6 retired into X1's "Reach someone" block, X3-Ask / X3-Saved; then PRD SO-1, SO-2, SO-4, SO-5, PR-2, PR-4; Wireframes GetHelpButton, X1–X3, X6 removed; Tech Architecture §7; Brief F9; INDEX) and synced to `docs/specs/`. PF-30 extended (143, 147, SafeZone, 144 / 112, Ticino note); PF-12 note "submenu not used".
  - NUC code on branch `round1` (not committed by this session): UngoonCore `HelplineCatalog` (v2, strict validation, context order) and `UrgeOutcome` (yes / no + optional feeling, month summary; old 1–5 ratings still decode as sessions); `helplines.json` v2 with `checked`; X1 · Get help from M1 (every variant, incl. M1-Supporter), M2, M7, T1, T6 and every block screen, helplines always shown (the #13 bug); X2 "Get through the urge · 10 min", X3 "Did you get through it?", X5 "Message {partner}" with its disclosure; "SOS" removed from the UI (partner push title "Hard moment"); `check-no-sos.sh` and `check-helplines-fresh.sh` in `verify.sh`.
  - Review fixes: P5 shows "Hard moments {n}" (the SO-4 message count the partner already gets), not "Urge guides" (a count the backend does not have and the user was never told about); PRD SO-2 now says no urge-guide data is shared. X3-Saved button "Urge still strong? Get help" (DE "Drang noch stark? Hilfe holen"; "Immer noch stark?" read as "are you still strong?"). An unanswered X3-Ask is kept on the device, so a kill there no longer loses the session (asked again within 1 h, later counted as skipped). A stale timer is no longer dropped under an open X1 (X2 froze at 10:00). `isInsideGetHelp` uses an explicit `nonisolated` EnvironmentKey instead of `@Entry` (MainActor default isolation). VoiceOver focus moves to each phase's header and "Ten minutes are up." is announced; Voice Control input labels on helpline and feeling buttons.
  - Linux gate green: UngoonCore 280 tests; app typecheck 354 tests; `verify.sh` pgTAP 330 / Deno 50 / OpenAPI lint. Build notes: repo `docs/log/2026-12-05-round1-step3.md`.
- Pending: Mac build of both specs + AppTests + screenshots (all SwiftUI views uncompiled); VoiceOver / Voice Control pass; TestFlight; owner checks 1–6. **Check 5 (partner sees "{name} is having a hard moment.") can only be tested in the Simulator or with the fake service until Step 2D.**
- Open questions for the owner: the overnight Step 3 decisions (yes / no outcome replaces the 1–5 score; all listed helplines); the P5 partner line is now "Hard moments {n}" (or drop it from P5 entirely?).
- Next 3 tasks: 1. Mac: xcodegen both specs, fix compile errors, AppTests + previews (ios-build-verify). 2. Mac: archive + TestFlight (Steps 1–3). 3. Owner: Step 3 device checklist 1–4 and 6; then Step 4 questions.
