---
type: index
status: draft
created: 2026-12-03
updated: 2026-12-03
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
> - **Phase 1:** the paid **Apple Developer account is active since 2026-12-03** (D4). The Family Controls (Distribution) entitlement was approved account-wide within minutes on 2026-12-03. Next: register the 5 IDs and enable the "Family Controls (Distribution)" capability on each, then refresh profiles (`~/ungoon/docs/APPLE-ACCOUNT-DAY.md`). The Simulator still runs on a fake Screen Time adapter; the real FamilyControls code is compiled only behind `UNGOON_FAMILY_CONTROLS` (`project.screentime.yml`, device builds).

## At a glance

| | |
|---|---|
| Product | Native iPhone app, Screen Time APIs (FamilyControls / ManagedSettings / DeviceActivity, `.individual`); partner pairing, unlock requests, tamper alerts, SOS, streaks (v1 scope F1–F10) |
| Stack | Swift 6 + SwiftUI + Observation, XcodeGen, Swift Testing, String Catalog; `UngoonCore` SPM package; **Supabase** backend (D8, local CLI only in Phase 0); `api/openapi.yaml`. Android later (Kotlin + Compose) |
| Hosts | NUC (Linux): docs, `UngoonCore`, backend, specs · Mac (Tailscale `100.123.44.113`, checkout `~/Documents/projects/ungoon/ungoon`): Xcode builds, Simulator, previews, device builds |
| Repo | `~/ungoon` on the NUC (GitHub `Yuwoii/ungoon`, private; Mac work tracked as `host:mac` issues #1–#9). `docs/specs/` mirrors this folder via `scripts/sync-specs.sh` |
| Phase | **1 — Apple Developer account active** (2026-12-03). Checklist: `~/ungoon/docs/APPLE-ACCOUNT-DAY.md` (register IDs, enable Family Controls (Distribution) on the 5 App IDs, first device build) |
| Status | Planning pack done; Phase 0 build verified on the NUC 2026-12-03 (190 UngoonCore tests, 246 pgTAP, 48 Deno, `verify.sh` green); first Mac Simulator build pending |

## Documents

| # | Document | What it is | Status |
|---|---|---|---|
| 00 | [[00 Product Brief]] | Decisions D1–D11, v1 scope F1–F10, risks, open questions | D1–D9 ✅ decided 2026-12-03; D10 pricing Proposed; D11 visual identity: direction open, red-only-for-faults / ring family / no mascot decided overnight 2026-12-05; platform-facts §9 applied |
| 02 | [[02 Competitor Analysis]] | Social, porn, gambling, gaming blockers; Swiss apps; Spielsperre summary | Research |
| 03 | [[03 Tech Architecture]] | AR-* decisions, `ScreenTimeAdapter` seam, stores, rules engine, data model + privacy proof, flows, security, backend surface, risks, owner questions A1–A9 | Draft |
| 04 | [[04 PRD]] | Epics ON/MO/LV/WB/SC/PA/UR/TA/SO/ST + PR (privacy) + NFR, stories with Given/When/Then, traceability, open questions Q1–Q14 | Draft |
| 05 | [[05 User Flows]] | Ground rules G1–G11, **canonical screen inventory** (O/M/S/P/X/T, owns the IDs), FL-01…FL-10 | Draft |
| 06 | [[06 Wireframes]] | ASCII wireframe per screen state, same IDs as 05 §1 | Draft |
| — | Research: [[research/platform-facts]] | Fact check PF-01…PF-31 (iOS account, shields, tokens, web filter, DeviceActivity, Android, Spielsperre); §9 = brief edits (applied 2026-12-03) | Fact check 2026-12-03 |
| — | Log: [[research/weekly-log]] | Session log: what finished, owner questions, next 3 tasks | Running |

Reading order: brief → 03 → 04 → 05 → 06; platform facts override older UNVERIFIED claims (the brief only changes when the owner edits it).

## In the repo (`~/ungoon`)

| Path | What |
|---|---|
| `CLAUDE.md` | Agent context, `PHASE: 1` marker (read by the `repo-guard` hook and `scripts/verify.sh`) |
| `docs/knowledge/INDEX.md` | Map from every ID (D, F, stories, screens, FL, PF) to the doc heading and to the code/tests that mention it |
| `docs/decisions/` | ADR-0001 Screen Time adapter seam, ADR-0002 Supabase backend |
| `docs/APPLE-ACCOUNT-DAY.md` | Owner checklist now that the Apple account is active (IDs, Family Controls (Distribution) capability, first device build) |
| `docs/MAC-HANDOFF.md`, `docs/issues/` | Mac session prompt + 9 `host:mac` work items |
| `backend/privacy-allowlist.json` | Every backend column (PR-1), checked by pgTAP and `scripts/check-privacy-allowlist.sh` |
| `scripts/verify.sh` | Full NUC check (Swift tests, privacy scan, db reset + pgTAP, Deno, OpenAPI lint) |

## Open decisions for the owner

| # | Decision | Recommendation | Where |
|---|---|---|---|
| 1 | **Family Controls distribution** (blocking TestFlight) | ✅ Entitlement approved account-wide 2026-12-03 (minutes, PF-02/PF-03). Remaining: register the 5 IDs + App Group, enable the capability on each App ID, refresh profiles | Brief D4, `APPLE-ACCOUNT-DAY.md` |
| 2 | **Name** | Keep "Ungoon" for development; collision check before buying a domain | Brief §4, PRD Q1 |
| 3 | **Hosted Supabase project** | D8 is decided; creating the hosted project still needs a separate owner OK | Brief D8 |
| 4 | **Pricing** (D10) | Decide before store launch | Brief D10 |
| 5 | Architecture questions A1–A9 (iOS minimum, report extension, client library, retention, Custom modules, domain split, region) | Defaults in the table | [[03 Tech Architecture]] §14 |

Decided 2026-12-03: D1 bundle prefix `ch.phish.ungoon` (final), D4 account active, D6 partner sees per-module levels (v1, not a setting) and heartbeat default 36 h (24/36/48/72 h), D7 privacy, D8 Supabase, D9 Swiss gambling flow, and all 13 platform-fact edits ([[research/platform-facts]] §9).

---

*Wikilinks:* [[00 Product Brief]] · [[02 Competitor Analysis]] · [[03 Tech Architecture]] · [[04 PRD]] · [[05 User Flows]] · [[06 Wireframes]] · [[research/platform-facts]] · [[research/weekly-log]] · [[05_Projects]]
