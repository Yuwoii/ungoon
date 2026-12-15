---
type: index
status: draft
created: 2026-12-03
updated: 2026-12-15
project: Ungoon
app_name_token: "{{APP}}"
working_name: Ungoon
tags: [ungoon, index]
---

# Ungoon ({{APP}}, working name): index

iOS-first anti-addiction app for four vices (social, gaming, gambling, porn, plus Custom), built around an **accountability partner**. Strictness per vice (Nudge / Commit / Lockdown), partner unlock requests, tamper alerts, SOS. Solo, Basel.

> [!important] Read this first
> - [[00 Product Brief]] is the **single source of truth**. Where another document disagrees, the brief wins. Decisions are marked **✅ Decided (date)** or **Proposed — owner to confirm**.
> - **Privacy (D7) is a hard rule:** the backend never learns which app, site, domain or category was blocked or opened. Shared data = counts, levels, states, timestamps.
> - `{{APP}}` is the product-name token (working value **Ungoon**). The bundle prefix `ch.phish.ungoon` is **final** (D1, ✅ 2026-12-03): app + 4 extensions + App Group `group.ch.phish.ungoon`.
> - **Phase 1:** the paid **Apple Developer account is active since 2026-12-03** (D4). The Family Controls (Distribution) entitlement was approved account-wide within minutes on 2026-12-03. The 5 App IDs and the App Group are registered and "Family Controls (Distribution)" is enabled on each App ID (checklist, now reference only: `~/ungoon/docs/APPLE-ACCOUNT-DAY.md`). The Simulator still runs on a fake Screen Time adapter; the real FamilyControls code is compiled only behind `UNGOON_FAMILY_CONTROLS` (`project.screentime.yml`, device builds).

## At a glance

| | |
|---|---|
| Product | Native iPhone app, Screen Time APIs (FamilyControls / ManagedSettings / DeviceActivity, `.individual`); partner pairing, unlock requests, tamper alerts, SOS, streaks, Squads (v1 scope F1–F10 + F6b; F5 after release, ✅ owner 2026-12-13) |
| Stack | Swift 6 + SwiftUI + Observation, XcodeGen, Swift Testing, String Catalog; `UngoonCore` SPM package; **Supabase** backend (D8; hosted project `ungoon` since 2026-12-04, local CLI stack for tests); `api/openapi.yaml`. Android later (Kotlin + Compose) |
| Hosts | NUC (Linux): docs, `UngoonCore`, backend, specs · **GitHub Actions** macOS runners (`.github/workflows/ci.yml`, manual inputs `ios` / `sign_check` / `upload`, upload is owner-only; Xcode 27.2): iOS builds, Simulator tests, signed exports · Mac (`100.123.44.113`): broken since about 2026-12-10, not in use. Xcode Cloud is not used |
| Repo | `~/ungoon` on the NUC (GitHub `Yuwoii/ungoon`, private). Build work is merged into `main` (2026-12-13: `round1`, the Mac build-4/5 branches, `nuc/build6` via PR #12); only the Safari spike branches stay unmerged. Mac work items: `host:mac` issues #1–#11 (9 still open on GitHub, not re-checked since the Mac broke). `docs/specs/` mirrors this folder via `scripts/sync-specs.sh` |
| Phase | **1** since 2026-12-03: Apple Developer account active, 5 App IDs + App Group registered, Family Controls (Distribution) enabled. **Next: [[10 Round 2 to release]]** (Round 2, started 2026-12-13): R2-0 owner decisions ✅ 2026-12-13 (v1.0 free incl. Squads, F5 after release, no Squad age gate) → App Store blockers and fillers R2-1 … R2-9 (account delete live with `revoke-apple` + build 10 + RT-18, streak upload, store build path, streak history, invite domain, device sweep, legal pack) → Squads R2-11 ([[11 Squads]]) → submission R2-12. Apple URL filter = lane U, ships 1.1 |
| Status | Round 2 started 2026-12-13: Squads spec pass (slice K0) done in the vault; R2-1 in progress (`revoke-apple` deployed 2026-12-13). Improvement Round 1 Steps 1–6 + B1, Step 7 (Safari blocker, build 5) and Step 2D (real partner connection, builds 6–8) merged into `main` (2026-12-13). TestFlight: builds 1–7 uploaded (build 7 two-phone test 2026-12-11/12); build 8 built and signed on GitHub's Macs 2026-12-12 and accepted by the owner without the second-phone re-test. Hosted backend live (build 8 backend deployed 2026-12-12). Step 1b and side item R still optional / planned. Latest session: [[research/weekly-log]] |

## Documents

| # | Document | What it is | Status |
|---|---|---|---|
| 00 | [[00 Product Brief]] | Decisions D1–D11, v1 scope F1–F10 + F6b Squads, risks, open questions | D1–D9 ✅ decided 2026-12-03 (D6 heartbeat changed to fixed 36 h on 2026-12-05); D10 ✅ v1.0 free (2026-12-13; later Pro Proposed); D11 ✅ "Hearth" decided 2026-12-06; owner decision callouts 2026-12-09 … 2026-12-13 under §2; platform-facts §9 applied |
| 02 | [[02 Competitor Analysis]] | Social, porn, gambling, gaming blockers; Swiss apps; Spielsperre summary | Research |
| 03 | [[03 Tech Architecture]] | AR-* decisions, `ScreenTimeAdapter` seam, stores, rules engine, data model + privacy proof, flows, security, backend surface, risks, owner questions A1–A11 | Draft |
| 04 | [[04 PRD]] | Epics ON/MO/LV/WB/SC/PA/SQ/UR/TA/SO/ST + PR (privacy) + NFR, stories with Given/When/Then, traceability, open questions Q1–Q16 | Draft |
| 05 | [[05 User Flows]] | Ground rules G1–G11, **canonical screen inventory** (O/M/S/P/K/X/T, owns the IDs), FL-01…FL-11 | Draft |
| 06 | [[06 Wireframes]] | ASCII wireframe per screen state, same IDs as 05 §1 | Draft |
| 07 | [[07 Improvement Round 1]] | Roadmap from TestFlight build 1: Steps 1–7, 1b, 2D, B1, R; overview table with each step's status | Done except 1b and R (optional); successor: note 10 |
| 08 | [[08 Step 7 URL filter]] | Plan for the big list through Apple's URL filter | Deferred to a later update (owner, 2026-12-07) |
| 09 | [[09 Step 7 Safari blocker]] | Step 7 as an on-device Safari content blocker (lists v1, slices, owner decisions §13) | Built in build 5 |
| 10 | [[10 Round 2 to release]] | Roadmap from 2026-12-13 to the first App Store release: R2-0 … R2-12, Squads, URL filter lane U | Draft (R2-0 answered 2026-12-13) |
| 11 | [[11 Squads]] | Squads v1.0 design: stories SQ-1…SQ-16, screens K1–K6, data model, D7 proof, slices K0–K6, hand-off | Draft (K0 spec pass done 2026-12-13) |
| 12 | [[12 Legal and review pack]] | R2-9: privacy policy draft EN + DE, App Privacy label answers, age-rating draft, App Review notes, helplines status, ESBK/Gespa email draft, NFR-7 replacement | Draft 2026-12-15 (needs owner + legal review) |
| — | Feedback: [[research/owner-feedback-2026-12-05-testflight1]] | The owner's feedback points from TestFlight build 1 (input for 07) | 2026-12-05 |
| — | Research: [[research/platform-facts]] | Fact check PF-01…PF-35, PF-41, PF-42 (PF-36…PF-40 only proposed in [[08 Step 7 URL filter]] §15; iOS account, shields, tokens, web filter, DeviceActivity, Android, Spielsperre, local VPN, Safari content blocker); §9 = brief edits (applied 2026-12-03) | Fact check 2026-12-03, entries added since (PF-32 … PF-42) |
| — | Log: [[research/weekly-log]] | Session log: what finished, owner questions, next 3 tasks | Running |

Reading order: brief → 03 → 04 → 05 → 06, then [[07 Improvement Round 1]] (Round 1, done), [[10 Round 2 to release]] (current roadmap), [[11 Squads]] and [[09 Step 7 Safari blocker]]; platform facts override older UNVERIFIED claims (the brief only changes when the owner edits it).

## In the repo (`~/ungoon`)

| Path | What |
|---|---|
| `CLAUDE.md` | Agent context, `PHASE: 1` marker (read by the `repo-guard` hook and `scripts/verify.sh`) |
| `docs/knowledge/INDEX.md` | Map from every ID (D, F, stories, screens, FL, PF) to the doc heading and to the code/tests that mention it |
| `docs/decisions/` | ADR-0001 Screen Time adapter seam, ADR-0002 Supabase backend, ADR-0003 Safari blocker adapter seam |
| `docs/APPLE-ACCOUNT-DAY.md` | Owner checklist from Apple account day (IDs, App Group, Family Controls (Distribution) capability: done); reference only |
| `docs/issues/` | Text of the `host:mac` GitHub issues #1–#11 (GitHub is the status source) |
| `backend/privacy-allowlist.json` | Every backend column (PR-1), checked by pgTAP and `scripts/check-privacy-allowlist.sh` |
| `scripts/verify.sh` | Full NUC check (Swift tests, privacy scan, db reset + pgTAP, Deno, OpenAPI lint) |

## Open decisions for the owner

| # | Decision | Recommendation | Where |
|---|---|---|---|
| 1 | ~~**Family Controls distribution**~~ | ✅ Done: entitlement approved account-wide 2026-12-03; 5 App IDs + App Group registered, capability enabled on each | Brief D4 |
| 2 | **Name** | Keep "Ungoon" ({{APP}}) for development. The owner bought `loggout.de/.com/.store/.info` on 2026-12-10; whether "Loggout" is the app name is **not decided** (the privacy policy URL waits for it) | Brief §4, PRD Q1 |
| 3 | ~~**Hosted Supabase project**~~ | ✅ Done: project `ungoon` created 2026-12-04; schema, Edge Functions and the watchdog cron deployed (build 8 backend 2026-12-12) | Brief D8 |
| 4 | ~~**Pricing** (D10)~~ | ✅ Decided 2026-12-13 (owner): v1.0 free, Squads included; a later Pro stays Proposed | Brief D10 |
| 5 | Architecture questions A1–A11 (open with defaults: A3 client library, A5 retention, A6 Custom modules, A8 hosted region and plan; the rest are decided or moot) | Defaults in the table | [[03 Tech Architecture]] §14 |
| 6 | **App Store privacy label**: declare Health / Sensitive info for the module kinds? | Decide before the App Store submission (asked 2026-12-10) | [[research/weekly-log]] 2026-12-10 |

Decided 2026-12-03: D1 bundle prefix `ch.phish.ungoon` (final), D4 account active, D6 partner sees per-module levels (v1, not a setting) and heartbeat default 36 h (changed 2026-12-05: **fixed at 36 h**, not user-changeable), D7 privacy, D8 Supabase, D9 Swiss gambling flow, and all 13 platform-fact edits ([[research/platform-facts]] §9). Later: D11 "Hearth" (2026-12-06); no local VPN in v1, Apple URL filter later (question 4.1, 2026-12-13); Squads in v1.0, v1.0 free, F5 after release, no separate Squad age gate (R2-0, 2026-12-13).

---

*Wikilinks:* [[00 Product Brief]] · [[02 Competitor Analysis]] · [[03 Tech Architecture]] · [[04 PRD]] · [[05 User Flows]] · [[06 Wireframes]] · [[07 Improvement Round 1]] · [[08 Step 7 URL filter]] · [[09 Step 7 Safari blocker]] · [[10 Round 2 to release]] · [[11 Squads]] · [[research/platform-facts]] · [[research/weekly-log]] · [[05_Projects]]
