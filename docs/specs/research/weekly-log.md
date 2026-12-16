---
type: log
created: 2026-12-03
updated: 2026-12-16
project: Ungoon
tags: [ungoon, log]
---

# Weekly log

Session notes for [[Ungoon/README|Ungoon]], newest at the bottom. One entry per session: what finished, open owner questions, next 3 tasks. Mac sessions write `docs/log/YYYY-MM-DD-mac.md` in the repo; the NUC folds them in here.

## 2026-12-03 — NUC — planning pack + Phase 0 build
- Finished:
  - **Planning pack** in this folder: [[00 Product Brief]] (D1–D10, F1–F10), [[02 Competitor Analysis]], [[03 Tech Architecture]], [[04 PRD]] (86 stories ON/MO/LV/WB/SC/PA/UR/TA/SO/ST/PR/NFR), [[05 User Flows]] (47 canonical screens O/M/S/P/X/T, FL-01…FL-10), [[06 Wireframes]] (173 state wireframes), [[research/platform-facts]] (PF-01…PF-31). 119 wikilinks, 0 unresolved.
  - **Repo `~/ungoon`** (local only, no commits yet, no GitHub repo): XcodeGen `apps/ios/project.yml` (Simulator, `FakeScreenTimeAdapter`) and `project.screentime.yml` (real FamilyControls adapter + 3 extensions, compiled only with `UNGOON_FAMILY_CONTROLS`); SPM package `UngoonCore` (rules engine, privacy payloads, adapter protocol); SwiftUI app shell for onboarding, modules, partner, SOS, settings (93 Swift files under `apps/ios`); Supabase CLI project in `backend/` (4 migrations, RLS, 7 Edge Functions incl. tamper watchdog cron); `api/openapi.yaml`; `.claude/` with 8 agents, 5 skills, hooks `repo-guard` (enforces `PHASE: 0`), `privacy-guard` (D7 name scan), `post-edit-swift`; ADR-0001 (adapter seam), ADR-0002 (Supabase); `docs/APPLE-ACCOUNT-DAY.md`; `docs/archive/MAC-HANDOFF.md` + 9 `host:mac` issues in `docs/issues/`.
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
  1. Mac: first Simulator build of `project.yml`, fix compile errors in `App/`, run AppTests (54 store tests) and UngoonCore on Darwin (`docs/archive/MAC-HANDOFF.md`, issues 01–02).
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

## 2026-12-05 — NUC — Improvement Round 1 Step 4: website blocking (VPN-independent parts) + B1 token refresh (Mac checks pending)
- Finished:
  - Step 4 specs applied (Brief D9(b) + F4; PRD MO-2, MO-3, MO-7, WB-1 … WB-4, new WB-6 later; Flows M3, M9, S4, FL-10 6a; Wireframes M3, M9, T7; Tech Architecture §4.4, R-3, R-14; PF-07, PF-13 (device results pending), PF-14, PF-16, PF-28 numbers, PF-32 facts) and synced to `docs/specs/`.
  - NUC code on branch `round1` (not committed by this session): `gambling-domains.json` v1 with 40 domains, Swiss legal first (decision 4.2 = A); UngoonCore `GamblingListLoader` and the 50 = 40 + 10 budget; the real adapter loads the list (build 1 shipped an empty one); M9 · Web blocking screen and store; M2 "Web blocking" row; picker header for Porn and Gambling; T7 list line; NUC helper `scripts/gambling-list/`. **Backlog B1 was built in the same pass** (token-expiry listener, refresh, "Needs re-picking", TestFlight Debug row "Token expiries").
  - Review fixes: a new list version now reaches phones that already had Gambling on (`reconcileWebPlan()` on every foreground; the self-check could not see a stale list); a token refresh no longer silently drops a pending 24 h change or "Ask partner" request (re-based onto the refreshed tokens); B1 daily refresh fallback that does not depend on the expiry message; picker header says "already blocked" only while that filter is on; M9 (−) VoiceOver hint true for every gate; DE "sperren" throughout M9.
  - Linux gate green: UngoonCore 329 tests; app typecheck 404 tests; `verify.sh` not needed (no `backend/` or `api/` change). Build notes: repo `docs/log/2026-12-05-round1-step4.md`.
- Pending: Mac build of both specs + AppTests + screenshots (all SwiftUI uncompiled); B1 Mac/device TODOs (expiry observer compiles and fires, `refresh(&…)` compiles and returns usable tokens, refreshed tokens survive the selection round trip; no false "Re-pick needed" on first launch); TestFlight; owner on-device checks 1–8 and the **PF-13 device results**.
- Open questions for the owner: **4.1 local VPN in v1** (still open; plan recommends against, PF-32); **account type** (developer.apple.com → Membership → Entity type); the overnight 4.2 decision (A) and building B1 together with Step 4.
- Next 3 tasks: 1. Mac: xcodegen both specs, fix compile errors (B1 hunks first), AppTests + previews (ios-build-verify). 2. Mac: archive + TestFlight (Steps 1–4). 3. Owner: Step 4 device checklist 1–8 (results into PF-13), answer 4.1 and the account-type check; then Step 5 questions.

## 2026-12-05 — NUC — Improvement Round 1 Step 5 prep: new look, comparison tools only (Mac checks pending)
- Finished:
  - Step 5 prep specs applied (Brief D11 with the direction **open**; PRD NFR-8 + new NFR-14, Q16; Wireframes §2, new §2.2 (three candidate token sets, candidate block screens, interim teal ramp, debug switch), §6, §10, §11, M2-Locked / M6-Active / M7-LockActive; Tech Architecture AR-13; PF-33) and synced to `docs/specs/`.
  - NUC code on branch `round1` (not committed by this session), in four slices: UngoonCore tokens + contrast maths + level-glyph spec + `ShieldStyle`; app theme (`BrandResolution`, `Theme`), `LevelGlyph`, `ModuleBadgeContent` and the lock-period calendar line; TestFlight Settings › Debug "Block-screen style" Off · A · B · C (App Group `debug.shieldStyleVariant`); block-screen ring mark (`BrandMarkRenderer`), ShieldConfiguration styled from one `ShieldStyleSpec`, DEBUG / TestFlight `ShieldPreview`.
  - Review fixes: M2-Locked shows the lock date once (the locked banner is the calendar line, no second line under the header; store `lockLineCount` + AppTest); Off block screen passes the named system colours unchanged (`UIColor.shield(_:)` factory, no closure-based dynamic colour across the process boundary); shield mark drawn at 90 pt @3x (270 px) and cached; `Color.brand` and `BrandColor` agree on the accent; M2-Locked wireframe Level row without a lock glyph; picture board linked and given a "Block screens · §2.2" row with the same values as the code: [picture board](https://claude.ai/artifact/CaTtxMygRm4bmSoESehnFJ).
  - Linux gate green: UngoonCore 379 tests; app typecheck 513 tests; `verify.sh` PASS (pgTAP 330, Deno 50, OpenAPI lint). `backend/` and `api/` unchanged, nothing deployed. Build notes: repo `docs/log/2026-12-05-round1-step5-prep.md`.
- Pending: Mac build of both specs (first compile of `BrandUIKit.swift`, the extension mapping, `Theme`, `LevelGlyph`, `ShieldPreview`), AppTests + previews in light / dark / AX5 / Increase Contrast; TestFlight with the debug row; owner on-device check 11 and block-screen checks 1–5; PF-33 device notes (rendered icon size, re-tinting, surface opacity, sampled "Close" colour, Off following light / dark).
- Open questions for the owner: **5.1 direction** (A "Harbour", B "Night Watch", C "Buddy" or a mix; plan recommends A with B's dark block screen) — look at the picture board's bottom row and switch the real block screen; the overnight decisions 5.2 = yes (ring-mark family, Lockdown never red) and 5.3 = no mascot anywhere; the screenshot of the "red lock next to a grey lock".
- Next 3 tasks: 1. Mac: xcodegen both specs, fix compile errors (`BrandUIKit.swift` and the ShieldConfiguration mapping first), AppTests + previews (ios-build-verify). 2. Mac: archive + TestFlight (Steps 1–6 with the debug switch). 3. Owner: pick 5.1 on the phone, then build 5c–5g for the chosen direction.

## 2026-12-05 — NUC — Improvement Round 1 Step 6: photos and videos in your why (Mac checks pending)
- Finished:
  - Step 6 specs applied earlier the same night (PRD SO-3, PR-2, PR-4; Flows X4, X1, T7 `T7-EraseNotes` / `T7-Erased`; Wireframes X4, X1 block 2, X2, T7, §10; Tech Architecture §6.1 / §7; PF-34) and synced to `docs/specs/`.
  - NUC code on branch `round1` (not committed by this session), in four slices: UngoonCore `WhyMedia` (references only, limits 6 / 3 / 60 s / 120-character caption, sweep); `WhyMediaStore` (only on this phone, complete file protection, left out of the backup); AppModel why-media API and the **one** private-journal erase (Delete account + T7 "Erase notes and photos on this phone"); importer (Apple's picker without library access, photos re-encoded without GPS / EXIF, videos exported to 1280 px); X4 media strip, Caption sheet, full-screen viewer; privacy blur inside every cover that shows private content; X1 "Remember why" shows one thumbnail (that module's own media first) that opens the viewer without autoplay; X2 "Look at my why" link; EN + DE strings.
  - New static guard `scripts/check-why-media-guards.sh` in `verify.sh`: no why media in `Services/` or the extensions, no file-date or free-space APIs in why-media code, no `photoLibrary:`, no photo / camera / microphone keys, both privacy manifests pinned.
  - Linux gate green: UngoonCore 345 tests; app typecheck 474 tests; `verify.sh` pgTAP 330 / Deno 50 / OpenAPI lint. `backend/` and `api/` unchanged, nothing deployed. Build notes: repo `docs/log/2026-12-05-round1-step6.md`.
- Pending: Mac build of both specs (first compile of all PhotosUI / AVFoundation / AVKit / ImageIO code and every Step 6 view), the ImageIO no-GPS test, AppTests + previews; video size check (switch to `AVAssetWriter` if a 60-s clip is above about 25 MB, **UNVERIFIED**); TestFlight; owner on-device checks 1–16 and the **PF-34 device notes** (import times, file sizes, blur check).
- Open questions for the owner: the overnight Step 6 decisions (6.1 = a: media stays only on this phone, not in the backup; 6.2 = yes: Delete account also erases the private journal, plus the T7 erase button); videos opened from Get help wait for ▶ (X4's own viewer starts them muted) — keep that?
- Next 3 tasks: 1. Mac: xcodegen both specs, fix compile errors (importer and viewer first), AppTests + previews (ios-build-verify). 2. Mac: archive + TestFlight (Steps 1–4 and 6). 3. Owner: Step 6 device checklist 1–16 with real HEIC, Live Photo, iCloud-only and 4K inputs (results into PF-34); then Step 5 questions.

## 2026-12-06 — NUC — Improvement Round 1 Step 5: Hearth (Mac checks pending)
- Finished:
  - Direction **A "Hearth"** picked by the owner. Step 5 specs applied (Brief D11; PRD NFR-8, NFR-14, PR-2, MO-4, WB-4, Q16; Flows inventory; Wireframes §2, §2.1, §2.2 rewritten for Hearth, §6, §10, §11, W-Q9, O1-Page2, M9; Tech Architecture AR-13, §6.1, §11, §13, A11; PF-33) and synced to `docs/specs/`.
  - NUC code on branch `round1` (not committed by this session), in four code slices:
    - 5.1 Hearth tokens in UngoonCore (interim teal and blue gone), levels as three dots.
    - 5.2 the app-wide look (Oat ground, cards, SF Pro Rounded, Get help in Ember, KindIcon, AccentColor Sage via `gen-colorsets.sh`), with X2 always dark.
    - 5.3 a light Mist block screen with a Sage "Close" and the code-drawn mark (the same for every level and style), plus the TestFlight debug switch Hearth · B · C · Plain.
    - 5.4 the app icon via `gen-appicon.sh` (Any / Dark / Tinted), copy that says "never sent to {{APP}}" instead of "stays on this phone", and build number 3.
  - Review fixes:
    - M4 Sage check; M7 counter without orange; Home mark without a glass capsule.
    - The Get help cover always gets an explicit colour scheme, with the phone's scheme passed in from RootView or T6 (no `nil` reset after X2).
    - Dark error red is #FF8A80 (#FFA59E with Increase Contrast) instead of the system red, which was 4.44:1 on Cocoa.
    - O1-Page2 now says "never sent to {{APP}}'s servers" (EN + DE).
    - Spec fixes: the X2 ground is #1E1916 with Cocoa cards; toolbar buttons stay system, not round `surface.fill` buttons; the `BrandMarkRenderer` signature matches the code.
  - Linux gate green: UngoonCore 394 tests; app typecheck 530 tests (529 at hand-off, plus the error-red contrast test); `check-no-sos`, `check-privacy-allowlist` and `check-why-media-guards` pass; String Catalog 707 keys, all with German. `backend/` and `api/` are unchanged and nothing was deployed. Build notes are in repo `docs/log/2026-12-06-round1-step5.md`; the Mac hand-off is `docs/archive/MAC-HANDOFF-STEP5.md`.
- Pending on the Mac:
  - First compile of every SwiftUI and UIKit change, and xcodegen of both specs.
  - AppTests and previews, then the walk in light, dark, AX5 and Increase Contrast. It includes X2 → X3 → hub → Home on a light-mode phone and the dark error red.
  - Icon check, then the archive of build 3 (not uploaded).
  - Owner PF-33 device checks: icon visibility, a sampled "Close" colour, the appearance switch.
- Open questions for the owner:
  - The orchestrator's Hearth decisions: the light Mist block screen (dark Cocoa fallback if it glares), one mark for every level, the derived dark set with X2 always dark, and the app icon Sage on Oat.
  - Is it OK that the Home "+" stays the system toolbar button?
- Next 3 tasks:
  1. Mac: xcodegen both specs, fix compile errors, AppTests and the four-mode walk (ios-build-verify).
  2. Mac: archive build 3 with the "Ungoon TestFlight" scheme; the owner uploads it.
  3. Owner: Step 5 device checklist (results into PF-33). Then Step 7 (URL filter, [[08 Step 7 URL filter]]).

## 2026-12-07 — NUC: build 3 done, Step 7 becomes a Safari blocker, spike hand-off
- Finished:
  - Account type is Individual. Step 7 changed from the Apple URL filter ([[08 Step 7 URL filter]], deferred, forum question posted) to a **Safari content blocker** ([[09 Step 7 Safari blocker]]); owner answered its 3 questions yes / yes / yes.
  - Mac built, checked and archived **build 3** (578 app tests, 394 core tests, 0 warnings, 253 screens in 6 modes); the owner uploaded it with `xcodebuild -exportArchive`. Mac commits fetched into `round1`.
  - Owner decisions: T7 header "Leaves this phone (if signed in)"; body text stays the system label (Wireframes §2.2). Wireframes O5-Empty and M10 now say "never sent to {{APP}}"; note 07 debug row names Hearth · B · C · Plain.
  - Hand-off for slice 0 (Safari blocker spike on the owner's iPhone): `docs/archive/MAC-HANDOFF-SAFARI-SPIKE.md`, test list from `scripts/safari-blocker/spike-domains.py`.
- Open questions for the owner:
  - Block-screen default style (Hearth or "Off") after checking build 3 on the phone.
  - The other Hearth questions (one mark for every level, derived dark colours, the icon, the Home "+").
- Next 3 tasks:
  1. Owner: build 3 phone checks (Mac log "On the phone"), register App ID `ch.phish.ungoon.SafariBlocker`.
  2. Mac + owner: Safari blocker spike, 12 device tests.
  3. NUC: slice 1 (UngoonCore seam, rule builder, classifier) in parallel, if the owner agrees.

## 2026-12-08 — NUC: build 4 uploaded, Safari spike done, Apple forum answer
- Finished:
  - Mac: issue 10 bug A fixed (settled Screen Time read at launch, PF-06), build 4 archived; owner uploaded it 2026-12-08 22:59. UngoonCore 406 tests (re-run on the NUC), app 590 tests pass. `round1` fast-forwarded to `39c1968` and pushed.
  - Mac + owner: Safari blocker spike, all 12 device tests on iOS 27.2.1 (TestFlight 3.1/3.2). Pick: shape A, 100k loads 20/20. Three bypasses invisible to `isEnabled`; owner accepted all three recommendations. Folded into note 09. Spike branch pushed to GitHub as `mac/2026-12-07-safari-spike` (never merged).
  - Apple DTS forum answer: no known restriction for Individual teams on NE URL filters, Individual teams have been onboarded, 5.4 does not seem to apply; no guarantee. Key-config/relay question unanswered. Note 08 §13/§14.
  - The Safari blocker ships in build 5 (note 09 §9).
- Open owner questions:
  - Build 4 phone checklist (Mac log `docs/log/2026-12-08-mac-build4.md`), incl. 20 cold starts and Get help 10/10.
  - Build 3 checklist results still unrecorded; block-screen default style (Hearth vs Off).
  - Two spike screenshots (blocked page, extension Settings page).
- Next 3 tasks:
  1. Owner: build 4 phone checks.
  2. NUC: Safari blocker slices 1, 2, 4 (UngoonCore rule builder shape A, list pipeline incl. redirect targets).
  3. Mac: slice 3 (extension + app wiring) from the spike code, then build 5.

## 2026-12-09 — NUC: build 4 checks pass, block-screen wording decided
- Finished: owner ran the build 4 phone checks: **all pass** (no false "Protection is off" after cold starts, real switch-off and both T6 buttons work, Get help opens the app). Extension Settings screenshot added; the content-blocker page screenshot is dropped (build 4 has no extension; redo on build 5 if wanted).
- Owner decisions: block-screen second button per level with white text, no opens-left count, Commit reason typed during the wait, Nudge renamed "Pause first", one-line level descriptions. Repo issue 11 (Mac, build 5); brief callout under F3.
- Build 5 = Safari blocker (slices 1–4) + issue 11.
- Owner 2026-12-09: **order = Safari first** (build 5), **real partner connection (Step 2D) = build 6**. A second tester with an iPhone is already invited to TestFlight.
- Next 3 tasks:
  1. NUC: Safari blocker slices 1, 2, 4.
  2. Mac: issue 11, then slice 3 and build 5.
  3. NUC: spec sweep for the level rename and the new block-screen texts (05, 06, brief F3/D5).

## 2026-12-09 (later) — NUC — build 5 Safari blocker: built twice, Mac version kept, NUC fix round on top
- Finished:
  - **Duplicate build.** Slices 1–4 of [[09 Step 7 Safari blocker]] were built twice by mistake: on the Mac (branch `mac/2026-12-09-build5`, compiled in Xcode; log `docs/log/2026-12-09-mac-build5.md`) and on the NUC. The **Mac's version is kept**; the NUC's parallel version is discarded (merged away in `0b4f62c`, branch `build5-merge`).
  - **NUC fix round on the Mac's version** (`ca6dd96`): distinct canary in the fallback rules ("backup only" detection → one reload), reload fingerprint cleared before each reload, setup test waits ~4 s, retries once and expires after 10 min, Safari list all day, partner told when a module comes back with the switch off, `not_set_up` closes the episode silently, multi-device guard, privacy negative tests, Linux type-check fixes. Checked on the NUC: UngoonCore 526, AppTests 656 (Linux type-check), pgTAP 435 on the local Supabase stack, deno 56, list pipeline byte-identical on Linux.
  - Shipped lists v1: gambling **4,817**, porn **41,346** domains (11 rules, ~859 KB).
  - Slice 3 = written and compiled on the Mac, **not yet on a phone**. Slice 4 = **local only, not deployed**. **No deploy needed for build 5** (the app still uses the fake partner service). Before build 6: migrations `20261205000100`, `20261209000100`, `20261209000200`, then the functions.
  - Vault: note 09 (§9 slices, build-5 callout, §7.2, §8, §13 decisions, §15 applied), 00 brief (F4, D9(b), decisions callout), 04 PRD (WB-4, WB-6), 05 FL-10 (steps 10–11), 03 Tech (§6.1 `blocker/` row + App Group sentences, §6.4 rows, R-14), 07 Step 7 row, platform facts PF-41 / PF-42 (+ PF-07, PF-16 notes).
- Owner decisions 2026-12-09: (1) porn list ships as sorted (~386 big sites kept, ~930 unclear names held back), no review by hand; (2) Safari list blocks all day for every enabled Porn / Gambling module (schedules, sessions, partner grants don't change it; apps still follow them); (3) module turned on again while the Safari switch is off → partner told (a fault stays user-only). Orchestrator: `not_set_up` closes an open episode quietly; several devices → closes only when none is still `off`; distinct fallback canary.
- Mac log owner questions: Q1 answered (decision 1), Q2 answered (decision 3), Q3 answered (decision 2), Q4 answered (decision 2: a session or grant doesn't lift the Safari list), Q5 answered (orchestrator: close quietly).
- Open questions for the owner:
  1. Own wording for the Safari list's "restored" push, or keep the generic `protection_restored`? (Q6)
  2. Own App Group for the rule file, or keep the shared one? (Q7)
  3. Small items (Q8): tip placement, two "List v1" lines on Gambling, German switch names / extension name, non-ASCII own sites, `example.com` as own site, 2 s reload spacing.
- Next 3 tasks:
  1. Mac: issue 11, build number 5, archive build 5 (`docs/archive/MAC-HANDOFF-BUILD5.md`).
  2. Owner: upload build 5, run the device checklist (handoff), paste any "HEARTBEAT-BG" lines.
  3. NUC: backend deploy before build 6 (migrations, then functions), when the owner says yes; `push.auth_revoked` / `push.protection_restored` into the String Catalog.

## 2026-12-10 — NUC — build 6: real partner connection (Step 2D) built, backend deployed
- Finished:
  - **Build 6 written on the NUC** (commit `3d77b73`, build 5 merged in `77aa859`; branches `round1` and `nuc/build6`): live partner service over a `PartnerTransport` seam, Sign in with Apple (native, no secret), push token registration + tap routing, S8 / S9 unlock screens, live X1 ask cards, M1 request banner, M7 ask, delete-account copy, privacy manifest data types; 431 push loc-keys + 79 UI strings (en + de). Gates: UngoonCore 542, app (Linux) 785, pgTAP 618, Deno 57, `verify.sh` exit 0; privacy review PASS, app-review findings fixed.
  - **Hosted backend deployed** (owner-approved): migrations `20261205000100` … `20261210000200`, all 7 functions; Apple provider on (Client ID `ch.phish.ungoon`, no secret). New beyond "no new endpoints", each tied to a wireframe: delete / export (T2, PR-4), device-token RPCs + `claim_device` (O7-Partner, ON-7), invite `lookup` (P4-Confirm), `withdraw_request` (S9-Waiting, M2-RequestSent), `sos_count_30d` (P5).
  - Owner decisions: shared App Group kept (Q7); no own restore push wording (Q6); build-4 screenshots dropped; backend deploys approved; Sign in with Apple only for build 6; `loggout.de/.com/.store/.info` bought, app name not decided.
  - Vault: 07 Step 2D row + status, 03 Tech §8.1 / §8.2 / §8.3 / §9, 04 PRD PR-4 status, 00 brief decisions callout + changelog.
- Open questions for the owner:
  1. App Store privacy label: declare **Health / Sensitive info** for the module kinds?
  2. Should the M1 banner for a **denied** request be dismissable?
  3. German wording, check on the phone: "Nie, welche App es ist.", "bleibt auf Lockdown", "„Erst Pause“" in push texts.
  4. Is "Loggout" the app name?
- Next 3 tasks:
  1. Mac: compile the never-compiled files, build and archive build 6 (`docs/archive/MAC-HANDOFF-BUILD6.md`); NUC checks the `profiles` row after the first sign-in.
  2. Owner + friend: two-phone test (`docs/archive/PLAN-BUILD6-NUC.md` §4); results into UR-1 / FL-07.
  3. App Store blockers: Sign in with Apple token revocation on delete (SIWA key + `revoke-apple` function) and the privacy label.

## 2026-12-10 — NUC — build 6 compiled and tested on GitHub's Macs (steps 1–3)
- Finished: manual `ios-macos` job on `nuc/build6` (Xcode 27.2, replaces the broken MacBook). Device build compiles with all four extensions; Simulator 825 of 825 tests; `verify.sh` green. Three small fixes: P6 level line, Supabase file only in the device build, German quotes in 40 push texts. About 17 of 100 Mac minutes. Nothing sent to Apple. Details: repo `docs/log/2026-12-10-github-build6.md`.
- Open for the owner: create the App Store Connect key and store it as GitHub secrets.
- Next 3 tasks: (1) owner: upload key; (2) agent: signed export check without upload; (3) owner: upload, then the two-phone test.

## 2026-12-11 — NUC — build 6 signing check passed on GitHub's Macs (step 5)
- Finished: the owner added the App Store Connect key to GitHub; signed export without upload passed first time (app + 4 extensions, entitlements exact, push = production). Details: repo `docs/log/2026-12-10-github-build6.md`. Nothing sent to TestFlight yet.
- Open questions for the owner: none; the upload (step 6) is theirs.
- Next 3 tasks: owner uploads build 6; sign-in test on a phone; two-phone checklist (`docs/archive/PLAN-BUILD6-NUC.md` §4).

## 2026-12-11 (later) — NUC — build 7 uploaded (Sign in with Apple fix)
- Finished: build 6 uploaded by the owner; its "Continue with Apple" button did nothing (no tap area). Fixed, proven with Simulator taps, tests 825/825, signing check ok; the owner uploaded **build 7**. Log `docs/log/2026-12-10-github-build6.md`.
- Open questions for the owner: does sign-in work on build 7?
- Next 3 tasks: confirm the `profiles` row on hosted; two-phone checklist; merge `nuc/build6` after a green test. Hand-off `docs/archive/NUC-HANDOFF-BUILD7-PHONE-TEST.md`.

## 2026-12-12 — NUC — build 7 two-phone test: results, owner decisions, build 8 in progress
- Finished: two-phone test of build 7 (~19:28–19:48 UTC; log repo `docs/log/2026-12-11-build7-phone-test.md`). **Pass:** Sign in with Apple, pairing by code + paired push, unlock approve, unpair warning + alert, reinstall alert. **Fail / not run:** partner page empty (the app never uploaded module states), "weakened" pushed when apps were added, waiting screen updated 10–15 s after the push, a second unlock request within 10 min refused (as specced), Safari extension switch greyed out (step 9 not possible), Settings › Account sign-in never reached the invite, P3 always said "offline", block-screen second button blank in light mode on an SE.
- Owner decisions recorded (✅ 2026-12-12) in the brief, [[04 PRD]], [[05 User Flows]], [[06 Wireframes]], [[09 Step 7 Safari blocker]], [[research/platform-facts]] PF-42, [[03 Tech Architecture]]: UR-4 10-min gap only between unlock requests (6 per rolling 24 h kept); spec 09 corrected (iOS greys out the switch while a web filter is on; alternate step 9 test); new **WB-7** Safari setup prompt + "Open Safari extension settings"; new **UR-7** Requests list (screen **P9**, tab badge); new **PA-7** partner-back request (7-day expiry, `P1-AskedBack`); build 8 fixes noted (module-state upload, no "weakened" for additions, S9 refresh on push, button contrast, T2 → P3, `P3-Error`, P8-Lockdown text).
- Build 8 in progress (backend + iOS agents in parallel).
- Open questions for the owner: which API opens the Safari extension settings best (research running); does the greyed switch also lock the per-site and per-profile switches (check on the phone).
- Next 3 tasks: 1. build 8 (module-state upload RPC, partner-back + Requests list, UR-4 gap change, the fixes) with tests; 2. rerun the two-phone checklist with the alternate step 9; 3. merge `nuc/build6` after a green run.

## 2026-12-13 (NUC)
- **Finished:** Step 2D done: PR #12 (`nuc/build6`, builds 6–8) merged into `main` (`1831836`). Owner accepted build 8 without the second-phone re-test. Owner question 4.1 closed: no local VPN in v1, Apple URL filter later (Brief F4, PRD Q15, Flows Q14, Tech A10, PF-32 row).
- **Open owner questions:** pricing model (StoreKit, pre-launch).
- **Next 3:** Apple token revocation on account delete (App Store blocker); App Store clean-up (remove TestFlight Debug section, privacy manifest + labels, deprecated sign-in init); listing + screenshots.

## 2026-12-13 (later) — NUC — docs cleanup
- Finished: full docs cleanup (one workflow pass: 11 auditors, two independent checkers per group, ~250 verified fixes). Current-state text in every vault note, the repo README, `CLAUDE.md`, agents/skills, INDEX, `api/openapi.yaml` and `backend/README.md` now matches today: Phase 1, all work merged into `main`, builds run on GitHub's Macs (MacBook broken), build 8 latest, App Store blockers listed. Ten finished hand-offs moved to repo `docs/archive/` (links updated). GitHub issues #1, #2, #4, #5, #6 closed as done; #3, #9, #10, #11 stay open (not fully proven). Vault backup: `/mnt/data/ungoon/backups/vault-ungoon-20261213-pre-cleanup.tgz`.
- Open questions for the owner: pricing (D10); app name; Sensitive info on the privacy label.
- Next 3 tasks: 1. Apple token revocation on account delete. 2. App Store clean-up of the store build. 3. Listing + screenshots.

## 2026-12-13 (evening) — NUC — Apple sign-in removed on "Delete account" (built, not deployed)
- Finished: App Store guideline 5.1.1(v). New Edge Function `revoke-apple` (backend) and the Apple sheet in T2 "Delete account" (iOS). For an Apple account, "Delete everything" shows the Apple sheet once more; the function swaps the fresh one-time code at Apple, checks it is the caller's own Apple ID and revokes the token; then pairings end and the account is deleted. Cancelling the sheet deletes nothing. If revoking fails, the account is still deleted and T2-Deleted says how to remove {{APP}} in iPhone Settings. Nothing from Apple is stored; no code or token is logged. Docs updated: [[03 Tech Architecture]] §8.1 + §9, [[04 PRD]] PR-4, [[05 User Flows]] T2 + FL-09 step 12, [[07 Improvement Round 1]], README, repo `docs/APPLE-ACCOUNT-DAY.md` (step 8.2, RT-18, step 13), `backend/README.md`, INDEX.
- **Not deployed yet.** It needs the owner's Sign in with Apple key. Until the function secrets are set, `revoke-apple` answers 503 and deletion still works (without revoking).
- Open questions for the owner: none new; pricing (D10), app name and the Sensitive-info privacy label stay open.
- Next 3 tasks: 1. owner: create the SIWA key, put the `.p8` in `/mnt/data/ungoon/secrets`, set `APPLE_SIWA_KEY_ID`, `APPLE_SIWA_PRIVATE_KEY`, `APPLE_TEAM_ID`, `APPLE_CLIENT_ID` on the hosted project (`docs/APPLE-ACCOUNT-DAY.md` step 8.2), then approve the `revoke-apple` deploy. 2. RT-18 on a phone with the next TestFlight build. 3. App Store clean-up of the store build (TestFlight Debug section, privacy label, deprecated sign-in init).
- 2026-12-13 Correction: no new Apple key or secrets needed; revoke-apple reuses the APNs key/secrets; only check: is SIWA ticked on key 2M6C6FQQCG.
- 2026-12-13 Deployed revoke-apple v1 (owner said deploy; PR #13 merged 20de4ba). App side ships in build 9; then RT-18.

## 2026-12-13 (night) — NUC — Round 2 started
- Finished: owner decisions of 2026-12-13 recorded (R2-0 in [[10 Round 2 to release]]): **Squads move into v1.0**, before the first App Store release (overrides "Squads v1.1"); **v1.0 is free**, Squads included, no Pro gate; **F5 schedules and allowances (M5) after release**; **no separate Squad age gate** (the app's minimum age comes from Apple's questionnaire in R2-9); Apple URL filter = lane U, ships 1.1. Squads spec pass K0 ([[11 Squads]] §12) done in the vault: [[05 User Flows]] (block K: K1–K6, FL-11, P1 Squad section, `P4-Squad` / `P4-InSquad`, live T1 "Squad" row, M5 after release), [[04 PRD]] (F6b Epic SQ: SQ-1 … SQ-16, §7, §8, PR-1/PR-4/PR-5/PR-6, SC status, Q13), [[06 Wireframes]] (§7a K · Squads, P4 boxes, T1, M5 note, index), [[03 Tech Architecture]] (§6.3 squad data model replaces the stubs, §6.4, §8.2–§8.4, §9, R-14/A10), [[00 Product Brief]] (F6b row, "Later" line with Spielsperre still v1.1, D6, D7, D10, callout, changelog), README (rows 10 and 11, Phase, Status), [[07 Improvement Round 1]] (points to note 10). Squad enum, table and RPC names are frozen as in [[11 Squads]] §5/§7 (no `p_adult`). Vault backup: `/mnt/data/ungoon/backups/vault-ungoon-20261213-pre-k0.tgz`.
- Not done yet: repo docs (`api/openapi.yaml`, `docs/knowledge/INDEX.md`, `docs/decisions/ADR-0002`) and `scripts/sync-specs.sh` (left for the repo pass, so the `docs/specs/` mirror is behind the vault until then).
- Open questions for the owner: none new. Still open: app name and domain (deadline before R2-6, latest Squads K5); "Sensitive Info" on the privacy label (before R2-12); Supabase plan (before R2-12); group challenges (asked when R2-11 is next). Owner actions this week: SIWA tick on key `2M6C6FQQCG`, ESBK/Gespa email, 2 more internal testers, Mac-minute budget.
- Next 3 tasks: 1. Repo pass: OpenAPI, INDEX and ADR-0002 edits, then `scripts/sync-specs.sh`. 2. R2-2 streak upload (`publish_streak_counts`) and R2-3 store build path on the NUC. 3. Squads K1 (migrations, RPCs, pgTAP `80_squads.test.sql`) and K3 (`SquadRules`) on their own branch.

## 2026-12-15 — NUC — Round 2 batch 2 started
- Finished: owner decision ✅ 2026-12-15 recorded: **the squad screen is live** (`squad_overview()` returns the current state on every open; check-ins, shared moods, the encouragement line and streaks show at once); **only pushes** (rough week, cheer, week complete) wait for the 18:00 Europe/Zurich digest. Reworded [[11 Squads]] (new callout, D4, SQ-5, §6 item 4 no longer claims the squad cannot learn when someone answered, §7 reader, K6 copy), [[04 PRD]] (callout, SQ-5, SQ-8, SQ-13, ST-3, PR-6), [[03 Tech Architecture]] (callout, §6.3 `streak_counts`, §6.4 metadata note, §8.2), [[05 User Flows]] (K1, K6 copy, FL-11 rule 2), [[06 Wireframes]] (K1 "Live", K4-Confirm and K6 copy). Also recorded in [[11 Squads]]: **D14** `share_streak` default on is intended (brief D6's opt-in clause is about the struggling signal) and **D15** ending a pairing deletes the requester's per-kind `streak_counts` (ST-3; R2-2 `end_partnership`). New note **[[12 Legal and review pack]]** (R2-9 draft): privacy policy EN + DE, App Privacy label table from `privacy-allowlist.json` (Sensitive Info left open; found: the manifest declares Other Diagnostic Data but the §12 label draft says Diagnostics No), age-rating draft (likely 13+, UNVERIFIED), App Review notes with 4 demo options, helplines status (gate fails from 2027-03-05; spot check of 0800 040 080 and 147 ok), ESBK/Gespa email draft for the owner, NFR-7 replacement proposal. Vault backup: `/mnt/data/ungoon/backups/vault-ungoon-20261215-pre-batch2.tgz`.
- Not done: `scripts/sync-specs.sh` and the repo Squads policy draft (`docs/privacy/squads-label-and-policy-draft.md` still says nobody learns the time of day; K6/K4 copy changed in the spec) — vault-only task, left for the next repo pass.
- Open questions for the owner: minimum age in the policy (16 / 18 / follow store rating); explicit consent for module kinds shared with a partner (legal review L2); review demo plan (12 §4, default: video + single-user path); who reviews the legal text and the controller details; still open: Sensitive Info vs Health on the label, R2-9 Q1–Q3, app name and policy URL, group challenges. ESBK/Gespa email: no record of sending yet (draft in 12 §6).
- Next 3 tasks: 1. Repo pass: `scripts/sync-specs.sh`, align the Squads policy draft and K4/K6 strings with the live-screen copy. 2. Owner: send the ESBK/Gespa email and answer R2-9 Q1–Q3 + the four new questions. 3. R2-12 prep: fix the label draft (Diagnostics Yes, Email row), full helpline re-check and `checked` bump.

## 2026-12-15 — NUC — Round 2 batch 2 finished

**Finished**
- R2-5 M10 streak history (on device only), branch `nuc/r2-5-history`. Also fixes streaks capping at 90 days (baseline fold). GitHub Mac run 49530182759 green: 881 tests.
- Squads K2 (Edge Function `squad`, `push.squad_*`, digest) and K4 (SquadService/Store, `squad_stats` day-close publisher, K1 placeholder), branch `nuc/squads`. pgTAP 936, Deno 96. Mac run 49530187686 green: 896 tests. Not deployed to hosted.
- URL filter U1 seam + ADR-0004 draft, U2 normaliser + `scripts/url-filter/`, branch `nuc/url-filter`.
- Note 12 Legal and review pack (draft); live squad screen wording across 03/04/05/06/11.
- `scripts/verify.sh` green on all three branches; all pushed.

**Open owner questions**
- Note 12: minimum age in the policy; explicit consent for sharing module kinds (L2); review demo option; legal reviewer + controller details.
- Privacy manifest declares Other Diagnostic Data vs label draft "Diagnostics No".
- Skip `squad_stats` upload while "share my streak" is off?
- URL filter: removing the configuration in Settings counts as a switch-off?

**Next 3**
1. Owner: upload build 9, RT-18.
2. K5 Squad screens on `nuc/squads`.
3. Merge build 9 → main, then the feature branches.

## 2026-12-15 — NUC — Round 2 batch 3 (Squads K5, owner answers)

**Finished**
- Owner answers recorded: policy age = store rating; kind-sharing consent (PA-8 / R2-13, design Proposed); review demo = video + single-user path; owner reviews the legal text; label declares Other Diagnostic Data; no `squad_stats` upload while sharing is off (D16); deleting the URL filter configuration tells the partner.
- Build 9 merged into `main` (`91fb0c8`), `scripts/verify.sh` green. `project.yml` build number corrected to 9.
- Squads K5 screens K1–K6 + D16 on `nuc/squads`, reviewed and fixed. Linux: core 653, app 883 tests. Mac run follows the commit.

**Known gaps in K5**
- No P1 section / T1 row yet: K1 opens only from a squad push.
- Report is hidden until a contact address exists (App Review 1.2 blocker).
- Week-complete card needs `last_complete_week` in `squad_overview`; "shown once" flags and the own weekly answer are in memory only; Sunday 18:00 reminder not built.
- K3 is a sheet, the wireframe pushes it.

**Next 3**
1. Squad entry points (P1, T1), persistence, reminder, `last_complete_week`.
2. R2-13 consent step.
3. Owner: upload build 9, RT-18, contact address, app name.

## 2026-12-15 — NUC — Round 2 batch 4 (Squads entry points and reminder)

**Finished** (branch `nuc/squads`, not deployed to hosted)
- K5 screens: GitHub Mac run 49541868492 green (923 tests).
- Squad entries on P1 and T1; `last_complete_week` + `next_owner_id` in `squad_overview()` (migration `20261215000100`); weekly answer and shown-once flags survive a relaunch; Sunday 18:00 local reminder. Reviewed, 4 MED found, 3 fixed. Linux: core 656, app 903, pgTAP 947, Deno 96. Mac run follows the commit.

**Open owner questions**
- Consent step design (PA-8 / R2-13): confirm before it is built.
- Notification pre-prompt after creating or joining a squad (recommended: yes; needs EN+DE copy).
- T7 erase text does not mention the weekly squad answer, which is erased too.

**Next 3**
1. Owner: upload build 9, RT-18, contact address.
2. R2-13 consent step, after the owner confirms.
3. K6: owner approval to deploy the Squads backend, then the 3-phone test.

## 2026-12-15 — NUC — `nuc/build10` integration branch

**Finished**
- Squads Mac run 49553504863 green (943 tests).
- `nuc/build10` = `nuc/squads` + `nuc/url-filter` + `nuc/r2-5-history`, pushed. `scripts/verify.sh` green (core 732, pgTAP 947, Deno 96), Mac run 49556991403 green (962 tests). Build number still 9; raise it in both project specs after build 9 is uploaded.

**Waiting on the owner**
- Upload build 9; approve the hosted deploy of the Squads backend (4 migrations + functions); confirm PA-8 / R2-13; contact address.

## 2026-12-15 — NUC — Squads backend live, Round 2 batch 5 (partner consent R2-13)

**Finished**
- Squads backend deployed to the hosted project (owner approved): migrations `20261214000100/0200/0300`, `20261215000100`; `squad` new, 7 functions updated. Checked: calls without a token get 401, RLS on, both cron jobs active, first watchdog run after the deploy 200. The squad flow itself is not yet tried on a phone.
- R2-13 built on `nuc/build10`: P10-Ask, P10-NewKind, T7 switch, server masking (migration `20261215000200`, **not deployed**). Review found 2 HIGH (a yes also covered kinds the sheet never listed; P10 could block Get help), both fixed, plus 4 MED (one only narrowed, see below).
- Notification pre-prompt after the first squad create or join (O7-Squad); T7 erase text names the weekly squad answer.
- Linux, checks run one by one: core 748, app 972, pgTAP 992, Deno 99. Mac run follows the commit.

**Known limits**
- Two phones on one account: a yes on one can show kinds the other uploads until that phone's next refresh.
- Sheets, Get help over P10, VoiceOver and Dynamic Type need a look on a device.

**Open owner questions**
- When to deploy `20261215000200` (recommended: right before build 10, all phones updated the same day).
- The two-phone limit above, and the PA-8 rules and copy still marked Proposed.

**Next 3**
1. Owner: upload build 9 (run 49580071784 got no GitHub Mac runner, nothing was built), RT-18, contact address.
2. After that: build number 10, signing check, deploy R2-13 with the owner's OK.
3. 3-phone squad test across a Sunday to Monday.

## 2026-12-15 (night) — NUC — Partner consent live on hosted, build 10 ready to upload

**Finished**
- Build 9 is skipped (owner): its content ships in build 10. Build number 10 set on `nuc/build10` (`5b4c036`).
- GitHub had no free Mac runners from about 15:45 to 23:27 UTC (its own note: capacity constraints for macOS arm64). Not our code or account; retried until one was free.
- Mac runs on `5b4c036`: device compile + Simulator tests green (49673824344, 1012 app tests), signed export check green (49674774570). Nothing uploaded.
- R2-13 deployed to hosted (owner approved, after both runs passed): migration `20261215000200` at 23:39 UTC, then all nine functions. Checked: every profile is `overall` and that is the default, new functions not callable by `anon`, calls without a token get 401, RLS on for every public table, watchdog 23:45 UTC returned 200.

**Not checked yet**
- The consent screens on a real phone, Get help over P10, VoiceOver, Dynamic Type; the squad flow on the hosted project.

**Open owner questions**
- Accept for v1.0 that with two phones on one account a yes can show kinds the other uploads until that phone's next refresh? PA-8 rules and copy are still marked Proposed.

**Next 3**
1. Owner: upload build 10 from `nuc/build10`, update all test phones the same day (partners on older builds cannot answer requests in the app).
2. Owner: RT-18 (account delete) and the two-phone consent check on build 10; contact address.
3. 3-phone squad test across a Sunday to Monday; then merge `nuc/build10` into `main`.

## 2026-12-16 — NUC — Build 9 uploaded instead of build 10

**Finished**
- Owner decision: the two-phone limit (one account on two phones, PA-8 rule 10) is accepted for v1.0.
- Build 10 upload (run 49757138727, `nuc/build10`): build and signing fine, the upload to Apple timed out.
- Rerun 49760156373 was started on `main`, so it uploaded **build 9** (no Squads, no consent screens). It does no harm: number 10 is still free. But build 9 cannot ask for the consent, so do not test with it.
- **Build 10 uploaded** to App Store Connect 10:02 UTC (run 49768722291, `nuc/build10` `b1491e4`, at the owner's request). Apple's processing not checked from here.

**Next 3**
1. Owner: once TestFlight shows build 10, update all test phones the same day.
2. Owner: RT-18 and the two-phone consent check on build 10; contact address.
3. 3-phone squad test across a Sunday to Monday; then merge `nuc/build10` into `main`.

## 2026-12-16 (later) — NUC — Contact address, Report on, name collision

**Finished**
- Contact address: `support@loggout.com` (owner: loggout domain + Cloudflare Email Routing as for chat-recap; Resend only if the app ever has to send mail). Squad **Report** switched on in code on `nuc/build10`, build number 11. 972 app tests pass on Linux; no Mac run yet.
- Name check: "LogOut – Screen Time Blocker" already exists in our category (Brief §4).

**Blocked on the owner**
- `loggout.com` is still on IONOS name servers. **Do not upload build 11 before a test mail to the address arrives.**

**Open owner questions**
- App name: Loggout or another one.

**Next 3**
1. Owner: move `loggout.com` to Cloudflare, Email Routing on, send a test mail.
2. Owner: build 10 phone checks.
3. After the name decision: rename, privacy page, invite links (R2-6).

## 2026-12-16 (evening) — NUC — Name Loggout, App Review check

**Decided (owner):** the app is called **Loggout**. The owner knows "LogOut – Screen Time Blocker" and keeps the name.

**Finished (`nuc/build10`, build 11, not uploaded)**
- Rename in all visible text; code name, targets and bundle IDs stay Ungoon. Invite host `loggout.com` (links still off).
- App Review check with the `appstore-review` checklist (3 read-only reviewers): 0 critical, 14 warnings, some overlapping. Fixed in the app:
  - sign-in screen said "a name and a login. Nothing else."; it now lists what the server stores (partner and squad wording)
  - someone who is only a friend's partner can end it on P5 ("Stop being {name}'s partner") and report a problem
  - contact address in Settings → Privacy; the address is shown when Mail cannot open
  - "Restart the iPhone" tip removed (2.4.4); emergency numbers named as Swiss (1.4)
  - joining a squad shows the relapse line and that the streak is shared by default; the Block text says both stay in the squad
  - consent screen says the server stores the kinds either way; Sensitive Info in the privacy manifest
- Backend migration `20261216000100` (**deployed 2026-12-16 15:45 UTC, owner-approved**; nothing had to be deleted): module states go when a pairing ends, ended pairings are deleted after 90 days, abusive names refused.
- Policy draft and review notes corrected (12 §1, §4).

**Accepted or open, not changed**
- Pushes can name a module kind when the user agreed and turned Discreet off (4.5.4, low).
- Private person as seller of a sensitive-data app (5.1.1(ix), low to medium).
- Store countries: helplines are Swiss only.
- Blocked members still see each other until one leaves (text now says so).

**Blocked on the owner**
- ~~Email Routing and test mail~~ ✅ done 2026-12-16 (MX on Cloudflare, owner's test mail arrived).
- GitHub billing: runs on `main` do not start ("recent account payments have failed or your spending limit needs to be increased"); two Mac runs got no runner. December usage of this repo so far: 162 Mac + 214 Linux minutes, about $11.3 of the $12 a free account includes (macOS $0.062/min, Linux $0.006/min).

**Next 3**
1. Mac runs (`ios`, `sign_check`) on `nuc/build10`.
2. Upload build 11 once the Mac runs pass (mail is live).
3. Privacy page and invite links on `loggout.com` (R2-6, R2-12).
