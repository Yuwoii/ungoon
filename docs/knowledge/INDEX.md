# Knowledge index

Look things up here first, then read only the named section. Files are in `docs/specs/` (read-only mirror of the
vault folder `05_Projects/Ungoon`, synced by `scripts/sync-specs.sh`). Line numbers drift; search for the heading or
the ID. Maintained by the `spec-keeper` agent (last full update 2026-12-03: platform-fact pass, then the ID → heading → code map at the end, generated after the Phase 0 build; Improvement Round 1 Step 1 IDs added 2026-12-05; Step 2 IDs added 2026-12-05; Step 3 IDs and headings added 2026-12-05; Step 4 (VPN-independent parts) IDs added 2026-12-05).

## Precedence
`00 Product Brief.md` > `04 PRD.md` > `03 Tech Architecture.md` > `05 User Flows.md` > `06 Wireframes.md` >
`02 Competitor Analysis.md`. Platform facts come from `research/platform-facts.md`; where it contradicts an older
claim in 02 or an UNVERIFIED note elsewhere, the PF entry is the current fact (the brief itself is changed only by
the owner; proposed brief edits sit in platform-facts §9).
"✅ Decided (date)" is final; "Proposed — owner to confirm" is not. **UNVERIFIED** facts need `apple-researcher`.

## Files
| File | What | Size | How to read |
|---|---|---|---|
| `00 Product Brief.md` | Decisions D1–D10, v1 scope F1–F10, risks, open questions | ~10 KB | whole |
| `02 Competitor Analysis.md` | Market research, Spielsperre summary | ~5 KB | whole |
| `03 Tech Architecture.md` | AR-* decisions, ScreenTimeAdapter seam, stores, rules engine, data model, privacy proof, flows, security, backend surface, risks R-*, open questions A1–A10 | ~60 KB | by `##` section |
| `04 PRD.md` | Epics + user stories with Given/When/Then | ~60 KB | by story heading |
| `05 User Flows.md` | Ground rules G1–G11, canonical screen inventory, FL-01…FL-10 | ~63 KB | by section |
| `06 Wireframes.md` | ASCII wireframes per screen state (same IDs as 05 §1) | ~180 KB | by state heading only |
| `research/platform-facts.md` | Fact check PF-01…PF-32 (+ PF-35 parked) with verdicts and design impact | ~60 KB | by PF heading |
| `README.md` | Vault project index: doc list, status, open owner decisions | ~6 KB | whole |
| `research/weekly-log.md` | Session log: what finished, owner questions, next 3 tasks | small | newest entry |

## Decisions (`00 Product Brief.md` §1)
| ID | Topic | Status (2026-12-03) | Heading |
|---|---|---|---|
| D1 | Name and identifiers (working name, `{{APP}}` token, final prefix `ch.phish.ungoon`, 5 bundle IDs + App Group) | ✅ Decided | `### D1. Name` |
| D2 | Audience and stage (friends beta → store-ready) | ✅ Decided | `### D2. Audience and stage` |
| D3 | Platforms and stack (iOS Swift/SwiftUI first, Android later) | ✅ Decided | `### D3. Platforms and stack` |
| D4 | Apple Developer account (active 2026-12-03; Family Controls (Distribution) granted account-wide 2026-12-03; next: enable it on the 5 App IDs) | ✅ Decided | `### D4. Apple Developer account` |
| D5 | Strictness per vice: Nudge / Commit / Lockdown, weakening rule | ✅ Decided | `### D5. Strictness` |
| D6 | Partner and social layer (unlock requests, tamper alerts, SOS, squads; per-module partner view; heartbeat 36 h) | ✅ Decided | `### D6. Partner and social layer` |
| D7 | Privacy position (on-device data, no third-party analytics) | ✅ Decided — enforced as a hard rule | `### D7. Privacy position` |
| D8 | Backend: Supabase (hosted project needs a separate owner OK) | ✅ Decided | `### D8. Backend` |
| D9 | Swiss gambling flow (Spielsperre; curated list of **40** gambling domains, Swiss legal first + 10 own sites (overnight 2026-12-05); local VPN **open**, owner Q 4.1; helpline 0800 040 080) | ✅ Decided | `### D9. Swiss gambling flow` |
| D10 | Pricing | Proposed | `### D10. Pricing` |

## v1 scope (`00 Product Brief.md` §2 table)
| ID | Feature | PRD epic | Where it lands |
|---|---|---|---|
| F1 | Onboarding + Screen Time authorisation | ON | app + `ScreenTimeAdapter` |
| F2 | Modules + FamilyActivityPicker — cap **50 tokens per type** (PF-07), perishable tokens (PF-09) | MO | app + adapter; cap constant in `UngoonCore` |
| F3 | Levels Nudge / Commit / Lockdown | LV | `UngoonCore` rules + ShieldConfiguration/ShieldAction |
| F4 | Web blocking (Porn, Gambling) — string domains work **only** in `webContent.blockedByFilter`, max 50 shared (PF-13, answered) → 40 gambling + 10 own sites (Decided 2026-12-05 overnight, owner may overturn); bundled `App/Resources/gambling-domains.json` via `GamblingListLoader`; M9 screen; large lists = WB-6 (later); local VPN open (PF-32) | WB | adapter, one web store (03 §4.4) |
| F5 | Schedules and allowances | SC | DeviceActivityMonitor |
| F6 | Partner pairing | PA | backend + app |
| F7 | Unlock requests | UR | backend + push + adapter |
| F8 | Tamper alerts (revocation, heartbeat watchdog) | TA | adapter + backend cron |
| F9 | Get help / urge mode (was "SOS"; renamed 2026-12-05) | SO | app + push |
| F10 | Streaks (counts only shared) | ST | `UngoonCore` + backend |
| — | Privacy (D7), non-functional | PR, NFR | all |
| — | Later: Squads v1.1, Spielsperre v1.1, Android v2, AI coach v2, pricing | — | Brief §2 "Later", PRD §8 |

## PRD story IDs (`04 PRD.md` §6)
- Epic headings: `### F<n> · Epic <XX>: <title>` (PR and NFR: `### Epic PR: …`, `### Epic NFR: …`).
- Story headings: `#### <ID> <title> — v1 · <components>`, e.g. `#### UR-4 Request limits and expiry`. Grep
  `^#### UR-4 ` (note the trailing space, so `UR-4` does not match `UR-40`).
- Prefixes: ON (F1), MO (F2), LV (F3), WB (F4), SC (F5), PA (F6), UR (F7), TA (F8), SO (F9), ST (F10), PR, NFR.
- Traceability brief ↔ stories: PRD §7. Out of scope: §8. Open questions Q1–Q14: §9.

## Screens and flows (`05 User Flows.md`)
- Ground rules G1–G11: §0 table (`| G2 |` …). G2 = "Get help" writes a hand-off record (unique id) and opens the app directly (`.openParentalControlsApp`; minimum iOS 26.5 since 2026-12-05, no notification path). G11 = re-shield (`ungoon.reshield.<slot>`, ≥ 15 min, starts when the open ends).
- **Canonical screen inventory: §1** (`## 1. Canonical screen inventory`). Screen IDs O1–O7, M1–M10, S1–S10,
  P1–P8, X1–X6, T1–T7; states are `<ID>-<State>` (e.g. `S8-LimitReached`). 06 Wireframes uses the same IDs, one
  `#### <ID>-<State>` heading each.
- **Improvement Round 1 Step 1 (2026-12-05):** S5 not used (minimum iOS 26.5; reserved for "slice F"); S6 = Commit wait +
  reason in the app; S7 → redirect, merged into **X1 · Get help** (`X1-Shield-Nudge`, `-CapReached`, `-Commit`,
  `-Lockdown-Paired`, `-Lockdown-Solo`, `-LockActive`, `-Open`, `-Generic`); new **S10 · Nudge pause**; S1-Waiting/Ready and
  S2-Cooling/Ready parked (Step 1b). Plan: `07 Improvement Round 1.md` (`## Step 1 — Shield → app flow works`).
- **Improvement Round 1 Step 2 (2026-12-05):** Home first. O1 = 2 pages (`O1-Page3` retired → `O2-PreAlert`, one
  "Continue"); O4 retired (add-module flow from Home); O5 off the first-run path; O6 per module; O7 one "Continue"
  (`O7-Partner` also ends the supporter path). M1: new `M1-Start`, `M1-Supporter`, `M1-NeedsAccess` (amber);
  `M1-Empty` retired; `M1-NoAccess` only after a revoke. `M4-NeedsLockPeriod` = three choices. **T3 retired**
  (check-in fixed at 36 h → PRD TA-3). New flows **FL-01b** (just-in-time Screen Time) and **FL-09b** (supporter
  path); FL-07 adds the +30 h reminder (TA-3a), background check-in (TA-3b) and the zero-module skip. Plan:
  `## Step 2 — Home first, partner-only path, fixed 36 h check-in`.
- **Improvement Round 1 Step 3 (2026-12-05):** one "Get help" everywhere; "SOS" not shown in the UI (internal names
  `sos`, `send_sos`, `P7-SOS` kept). X1 = blocks 0–3 (context card · "Get through the urge · 10 min" · "Remember why" ·
  "Reach someone": partner, helplines for every module, footer "144 or 112"); `X1-Home-Paired` / `X1-Home-Solo` replace
  `X1-Paired` / `X1-Solo` / `X1-Gambling`; **X6 retired** (→ X1 block 3); X3 = yes/no outcome + optional feeling (1–5
  removed); X5 = "Message {partner}"; FL-08 renamed "Get help". GetHelpButton replaces SOSButton (06 §2.1). Plan:
  `## Step 3 — One Get help everywhere`.
- Flows: open questions Q1–Q13 in §13 (Q13 = may `O2-PreAlert` be swiped away, HIG).

| Flow | Heading |
|---|---|
| FL-01 | `## 3. FL-01 Onboarding` |
| FL-01b | `### FL-01b First protection (just in time)` (inside §3) |
| FL-02 | `## 4. FL-02 Module setup` |
| FL-03 | `## 5. FL-03 Nudge shield` |
| FL-04 | `## 6. FL-04 Commit shield` |
| FL-05 | `## 7. FL-05 Lockdown shield and unlock request` |
| FL-06 | `## 8. FL-06 Weakening a module` |
| FL-07 | `## 9. FL-07 Tamper alert` |
| FL-08 | `## 10. FL-08 Get help` (was "FL-08 SOS") |
| FL-09 | `## 11. FL-09 Partner pairing and unpairing` |
| FL-09b | `### FL-09b Supporter path (partner-only start)` (inside §11) |
| FL-10 | `## 12. FL-10 Shield self-check` |

## Architecture (`03 Tech Architecture.md`)
| Topic | Section |
|---|---|
| Decisions AR-* | `## 1. Architecture decisions at a glance` |
| Targets, bundle IDs (final) | `### 2.1 Targets and bundle IDs` |
| `ScreenTimeAdapter` seam, two XcodeGen specs | `## 4.` (`### 4.1` … `### 4.3`) |
| Named stores, web store, 50-domain budget | `### 4.4 Store layout` |
| Rules engine, self-check, trusted clock | `## 5.` |
| On-device data, backend tables (built + Planned) | `## 6.` (`### 6.1`, `### 6.3`) |
| Privacy proof per column (PR-1) — mirrors `backend/privacy-allowlist.json` | `### 6.4` |
| PA-5 unpaired Home card: `partner_notices` table, 30-day retention cron, `list_partner_notices` / `dismiss_partner_notice` (✅ 2026-12-04) | `### 6.3` (table row + Retention), `### 6.4`, `### 8.2`, `## 9.`; screen `#### M1-UnpairedCard` (06 Wireframes), FL-09 step 11a (05 User Flows) |
| Unlock, tamper, heartbeat threshold (fixed 36 h since 2026-12-05; device reminder TA-3a, background check-in TA-3b, zero-module skip: `### 7.3`), 24 h weakening | `## 7.` |
| Auth, RLS, push tokens, rate limits | `## 8.` |
| Endpoints (built + Planned) | `## 9. Backend surface` |
| Risks R-* (R-14 URL-filter server) / tests / hosting / PF impact / owner questions A1–A10 (A10 local VPN, open) | `## 10.` … `## 14.` |

## Platform facts (`research/platform-facts.md`)
- Summary table of **PF-01 … PF-32**: `## 1. Summary table` (`| PF-07 |` …). Detail: `### PF-07 …` headings in
  §3 (iOS account/authorisation PF-01–06), §4 (shields/tokens PF-07–13, PF-35 parked), §5 (network/DeviceActivity PF-14–18; **PF-32 local VPN** sits after PF-16),
  §6 (Android PF-19–22), §7 (Spielsperre PF-23–30), §8 (one sec evidence PF-31).
- §2: status of every UNVERIFIED item in the brief and 02. §9: brief edits (all 13 approved and applied 2026-12-03).
- Most-used: PF-07 token cap 50/type · PF-08 50 named stores · PF-09 tokens rotate · PF-10 shield opens the app on
  26.5+ · PF-12 shield = 2 buttons + ≤ 3 submenu items (26.4+) · PF-13 string domains only in the web filter (≤ 50) ·
  PF-14 no `NEFilterDataProvider` with `.individual` · PF-16 URL filter (post-v1; not gated only by the entitlement) ·
  PF-32 local VPN: unsupported use per TN3120, organization-only per 5.4; **v1 decision open** (owner Q 4.1).
- PF-13 has a "Device-test result" table (Step 4 checks; pending). PF-28 corrected: ESBK 4,102 + Gespa 1,041 ≈ 5,100.

## Other sections
| Topic | File § |
|---|---|
| Platform risks (entitlement wait, API reliability → launch self-check, revocation, Android policy) | Brief §3 |
| Open questions (name, pricing; heartbeat threshold now fixed at 36 h, partner sees per-module level) | Brief §4, PRD §9 |
| Competitors (social, porn, gambling, gaming, Swiss apps) | `02 Competitor Analysis.md` same-named `##` sections |
| Swiss Spielsperre | `research/platform-facts.md` §7 (PF-23…PF-30); older summary in 02 |
| Swiss helplines + emergency numbers (Get help) | `research/platform-facts.md` `### PF-30 Helpline: verified` (extended 2026-12-05: 143, 147, SafeZone.ch, 144/112 verified; Ticino UNVERIFIED) |

## Repo decisions and enforcement
| Item | Topic |
|---|---|
| `docs/decisions/ADR-0001-screen-time-adapter-seam.md` | `ScreenTimeAdapter` protocol, fake, `UNGOON_FAMILY_CONTROLS`, two XcodeGen specs |
| `docs/decisions/ADR-0002-supabase-backend.md` | Supabase, local-only in Phase 0, privacy-minimal schema |
| `backend/privacy-allowlist.json` | PR-1: every backend column + type; pgTAP test 13 + `scripts/check-privacy-allowlist.sh` |
| `.claude/hooks/privacy-guard.sh` | D7 name scan: `backend/`, `api/`, `UngoonCore/…/Privacy/`, `App/Sources/Services/` |

## ID → doc heading → code (generated 2026-12-03)

Built by grepping the PRD/flow/wireframe headings in `docs/specs/` and every `ID` mention in `apps/`, `backend/`, `api/`,
`scripts/`, `.claude/` (story IDs anywhere, incl. ranges like `LV-4…LV-6`; screen IDs as `<ID>-<State>` anywhere or bare in
comments). A file listed here mentions the ID; it does not prove the story is complete. "—" = nothing in the repo yet.
Path prefixes: `Core/` = `apps/ios/Packages/UngoonCore/Sources/UngoonCore/`, `CoreTests/` = `…/Tests/UngoonCoreTests/`,
`App/` = `apps/ios/App/Sources/`, `AppTests/` = `apps/ios/AppTests/`, `Ext/` = `apps/ios/Extensions/`, `mig/` =
`backend/supabase/migrations/`, `pgTAP/` = `backend/supabase/tests/`, `fn/` = `backend/supabase/functions/`.

### PRD stories (`04 PRD.md` §6; grep `^#### <ID> ` with the trailing space)

| ID | Heading (`04 PRD.md`) | `03 Tech Architecture.md` | Code | Tests |
|---|---|---|---|---|
| ON-1 | `#### ON-1 Why-first explainer` | — | — | — |
| ON-2 | `#### ON-2 Request `.individual` authorisation` | — | `App/Features/Onboarding/AuthorizationStore.swift`, `App/Model/AppModel.swift`, `App/ScreenTime/FamilyControlsScreenTimeAdapter.swift`, `Core/ScreenTime/ScreenTimeAdapter.swift` | — |
| ON-3 | `#### ON-3 Handle denial` | — | `App/Features/Onboarding/OnboardingStore.swift` | — |
| ON-4 | `#### ON-4 Local-first start, no account needed` | §8.1 | `App/Features/Onboarding/OnboardingStore.swift`, `App/Features/Settings/SettingsStores.swift` | — |
| ON-5 | `#### ON-5 Create an account when pairing` | §6.3, §8.1, §8.3 | `api/openapi.yaml`, `App/Features/Partner/PartnerStores.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Model/AppModel.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift`, `mig/20261203000100_core_schema.sql` | `AppTests/AppModelTests.swift`, `pgTAP/01_constraints.test.sql` |
| ON-6 | `#### ON-6 First module setup from defaults` | — | `App/Features/Onboarding/OnboardingStore.swift`, `Core/Rules/Level.swift`, `Core/Rules/Module.swift` | `CoreTests/LevelAndModuleTests.swift` |
| ON-7 | `#### ON-7 Just-in-time notification permission` | §8.3 | `api/openapi.yaml`, `App/Environment/LocalStateStorage.swift`, `App/Environment/NotificationPermissionClient.swift`, `App/Features/Onboarding/O7PrePromptView.swift`, `App/Features/Onboarding/PrePromptStore.swift`, `App/Features/Partner/PartnerStores.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Features/Settings/SettingsViews.swift`, `App/Model/AppModel.swift` | — |
| ON-8 | `#### ON-8 Supporter-only start` (added 2026-12-05) | — | `App/Features/Onboarding/SupporterOnboardingStore.swift`, `App/Features/Onboarding/SupporterOnboardingView.swift`, `App/Features/Modules/M1StartViews.swift`, `App/Features/Modules/HomeStore.swift`, `App/Model/AppModel.swift` | `AppTests/SupporterPathTests.swift`, `AppTests/CheckInReminderTests.swift` (`SupporterCheckInTests`) |
| MO-1 | `#### MO-1 Preset modules plus Custom` | §4.4, §6.3, §14 | `api/openapi.yaml`, `App/Model/AppModel.swift`, `Core/Rules/Level.swift`, `Core/Rules/Module.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/RuleError.swift`, `fn/_shared/validate.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000300_functions.sql` | `CoreTests/LevelAndModuleTests.swift`, `fn/tests/shared_test.ts`, `pgTAP/01_constraints.test.sql` |
| MO-2 | `#### MO-2 Pick targets with FamilyActivityPicker` | — | `App/Features/Modules/TargetPickerStore.swift`, `App/ScreenTime/FamilyActivityPickerHost.swift`, `Core/Rules/ChangePolicy.swift`, `Core/Rules/Module.swift`, `Core/ScreenTime/ShieldTargets.swift` | — |
| MO-3 | `#### MO-3 Token cap warning` | §5.2 | `App/Features/Modules/M3TargetPickerView.swift`, `App/Features/Modules/TargetPickerStore.swift`, `Core/Rules/Module.swift`, `Core/ScreenTime/ShieldTargets.swift` | `CoreTests/LockPeriodAndLimitTests.swift` |
| MO-4 | `#### MO-4 Custom module label stays on device` | §6.1, §6.3, §6.4 | `api/openapi.yaml`, `App/Components/ModuleText.swift`, `App/Features/Modules/HomeStore.swift`, `App/Features/Help/GetHelpStore.swift`, `Core/Rules/Level.swift`, `Core/Rules/Module.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/RuleError.swift`, `mig/20261203000100_core_schema.sql` | `CoreTests/PayloadPrivacyTests.swift` |
| MO-5 | `#### MO-5 Disable or delete a module` | — | `App/Features/Modules/ModuleDetailStore.swift`, `App/Features/Modules/WeakeningRequest.swift`, `App/Model/AppModel.swift`, `Core/Rules/ChangePolicy.swift`, `Core/ScreenTime/ScreenTimeAdapter.swift` | `CoreTests/ChangePolicyTests.swift` |
| MO-6 | `#### MO-6 Overlapping targets` | §4.4 | `Ext/Shared/ShieldSharedState.swift`, `Core/Rules/Level.swift`, `Core/Rules/UnlockDecision.swift` | — |
| MO-7 | `#### MO-7 Recover from rotated or empty tokens` (+ Backlog B1 token-expiry refresh, iOS 26.5+, 2026-12-05; Flows FL-10 step 6a; 03 R-3) | §5.2, §10 | `App/Features/Modules/HomeStore.swift`, `App/Features/Settings/SettingsStores.swift`, `Core/ScreenTime/ScreenTimeAdapter.swift`, `Core/ScreenTime/ShieldSelfCheck.swift` | — |
| LV-1 | `#### LV-1 Choose a level per module` | §5.2 | `Core/Rules/Level.swift`, `fn/_shared/validate.ts`, `mig/20261203000100_core_schema.sql` | `CoreTests/LevelAndModuleTests.swift` |
| LV-2 | `#### LV-2 Nudge: pause, then a choice (in the app)` | §5.2 | `Core/Rules/ChangePolicy.swift`, `Core/Rules/Level.swift`, `Core/Rules/Module.swift`, `Core/Rules/ModuleRuntime.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/RuleError.swift`, `Core/Rules/UnlockDecision.swift`, `Core/ScreenTime/ShieldSelfCheck.swift` | `CoreTests/UnlockDecisionTests.swift` |
| LV-3 | `#### LV-3 Nudge: daily open cap` | §5.2 | `Core/Rules/Level.swift`, `Core/Rules/Module.swift`, `Core/Rules/ModuleRuntime.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/RuleError.swift`, `Core/Rules/UnlockDecision.swift` | `CoreTests/UnlockDecisionTests.swift` |
| LV-4 | `#### LV-4 Commit: growing cooldown` | §5.1, §5.2 | `App/Features/Modules/ModuleDetailStore.swift`, `Core/Rules/ChangePolicy.swift`, `Core/Rules/Cooldown.swift`, `Core/Rules/Level.swift`, `Core/Rules/Module.swift`, `Core/Rules/ModuleRuntime.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/RuleError.swift`, `Core/Rules/UnlockDecision.swift`, `Core/ScreenTime/ShieldSelfCheck.swift` | `CoreTests/CooldownTests.swift`, `CoreTests/UnlockDecisionTests.swift` |
| LV-5 | `#### LV-5 Commit: typed reason` | §5.2, §6.1, §6.4 | `api/openapi.yaml`, `Core/Rules/ChangePolicy.swift`, `Core/Rules/Level.swift`, `Core/Rules/ModuleRuntime.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/RuleError.swift`, `Core/Rules/UnlockDecision.swift`, `mig/20261203000100_core_schema.sql` | `CoreTests/UnlockDecisionTests.swift` |
| LV-6 | `#### LV-6 Commit: after the allowance is used` | §5.2 | `Core/Rules/Level.swift`, `Core/Rules/ModuleRuntime.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/RuleError.swift`, `Core/Rules/Streaks.swift`, `Core/Rules/UnlockDecision.swift`, `Core/ScreenTime/ShieldSelfCheck.swift` | `CoreTests/UnlockDecisionTests.swift` |
| LV-7 | `#### LV-7 Lockdown: hard shield` | §5.2 | `App/ScreenTime/FamilyControlsScreenTimeAdapter.swift`, `Core/Rules/Level.swift`, `Core/Rules/RuleError.swift`, `Core/Rules/UnlockDecision.swift`, `Core/ScreenTime/ScreenTimeAdapter.swift` | `CoreTests/UnlockDecisionTests.swift` |
| LV-8 | `#### LV-8 Lockdown: lock period 1 day to 1 year, non-shortenable` | §1, §5.2, §5.4 | `api/openapi.yaml`, `App/Features/Modules/LevelPickerStore.swift`, `App/Features/Modules/LockPeriodStore.swift`, `App/Features/Onboarding/OnboardingStore.swift`, `App/Model/AppModel.swift`, `Core/Rules/ChangePolicy.swift`, `Core/Rules/Level.swift`, `Core/Rules/Module.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/RuleError.swift`, `Core/Rules/Time.swift`, `Core/Rules/UnlockDecision.swift`, `mig/20261203000100_core_schema.sql` | `CoreTests/ChangePolicyTests.swift`, `CoreTests/LockPeriodAndLimitTests.swift`, `CoreTests/ScheduleAndTimeTests.swift` |
| LV-9 | `#### LV-9 Strengthening is immediate` | §5.1, §5.2 | `App/Features/Modules/LevelPickerStore.swift`, `App/Features/Modules/ModuleDetailStore.swift`, `App/Model/AppModel.swift`, `Core/Rules/ChangePolicy.swift`, `Core/Rules/Level.swift`, `Core/Rules/Schedule.swift`, `Core/Rules/UnlockDecision.swift`, `mig/20261203000100_core_schema.sql` | `CoreTests/ChangePolicyTests.swift` |
| LV-10 | `#### LV-10 Weakening follows the current level` | §5.1, §5.2 | `api/openapi.yaml`, `App/Features/Modules/LevelPickerStore.swift`, `App/Features/Modules/WeakeningGateStore.swift`, `App/Model/AppModel.swift`, `Core/Privacy/Payloads.swift`, `Core/Rules/ChangePolicy.swift`, `Core/Rules/Level.swift`, `Core/Rules/ModuleRuntime.swift`, `Core/Rules/Schedule.swift`, `fn/_shared/validate.ts`, `mig/20261203000100_core_schema.sql` | `CoreTests/ChangePolicyTests.swift`, `CoreTests/ReviewRegressionTests.swift` |
| LV-11 | `#### LV-11 Weakening at Lockdown: partner approval or 24 h delay` | §5.2, §6.3, §7.1, §7.4, §9 | `api/openapi.yaml`, `App/Features/Modules/LevelPickerStore.swift`, `App/Features/Modules/WeakeningGateStore.swift`, `App/Features/Partner/PartnerStores.swift`, `App/Model/AppModel.swift`, `Core/Privacy/Payloads.swift`, `Core/Rules/ChangePolicy.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/RuleError.swift`, `fn/_shared/errors.ts`, `fn/_shared/push.ts`, `fn/_shared/validate.ts`, `fn/tamper-report/handler.ts`, `fn/unlock-request/handler.ts`, `fn/unlock-respond/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000300_functions.sql` | `AppTests/AppModelTests.swift`, `CoreTests/ChangePolicyTests.swift`, `fn/tests/handlers_test.ts`, `fn/tests/shared_test.ts`, `pgTAP/01_constraints.test.sql`, `pgTAP/20_functions.test.sql` |
| LV-12 | `#### LV-12 Lockdown without a partner needs a lock period` | §5.2 | `App/Features/Modules/HomeStore.swift`, `App/Features/Modules/LevelPickerStore.swift`, `App/Features/Modules/ModuleDetailStore.swift`, `App/Features/Onboarding/OnboardingStore.swift`, `App/Features/Partner/PartnerStores.swift`, `App/Model/AppModel.swift`, `Core/Rules/ChangePolicy.swift`, `Core/Rules/Module.swift`, `Core/Rules/RuleError.swift`, `Core/Rules/UnlockDecision.swift` | `AppTests/FlowStoreTests.swift`, `CoreTests/ChangePolicyTests.swift` |
| WB-1 | `#### WB-1 Adult web filter for the Porn module` | — | `App/Features/Modules/ModuleDetailStore.swift`, `App/ScreenTime/FamilyControlsScreenTimeAdapter.swift`, `Core/Rules/Module.swift`, `Core/ScreenTime/ShieldTargets.swift`, `Core/ScreenTime/WebFilterPlan.swift` | — |
| WB-2 | `#### WB-2 Shipped gambling domain list` (2026-12-05: `gambling-domains.json` schema, order (A) Swiss legal first, label "Swiss gambling sites + top foreign casinos (40)") | §4.4 | `App/Features/Modules/ModuleDetailStore.swift`, `App/ScreenTime/FamilyControlsScreenTimeAdapter.swift`, `Core/Rules/Module.swift`, `Core/ScreenTime/ShieldTargets.swift`, `Core/ScreenTime/WebFilterPlan.swift` | — |
| WB-3 | `#### WB-3 Blocklist updates through app releases` | — | `App/Features/Settings/SettingsViews.swift`, `Core/Rules/Module.swift` | — |
| WB-4 | `#### WB-4 Custom blocked domains` | §4.4, §6.1 | `App/Features/Modules/ModuleDetailStore.swift`, `Core/Rules/Module.swift`, `Core/ScreenTime/ShieldTargets.swift`, `Core/ScreenTime/WebFilterPlan.swift` | `CoreTests/LockPeriodAndLimitTests.swift` |
| WB-5 | `#### WB-5 Web filter is hard; turning it off follows the level` | — | `Core/Rules/ChangePolicy.swift`, `Core/Rules/Module.swift`, `Core/ScreenTime/ShieldTargets.swift` | `CoreTests/ChangePolicyTests.swift`, `CoreTests/LockPeriodAndLimitTests.swift` |
| WB-6 | `#### WB-6 Later: large-list URL filter` (post-v1, Proposed; added 2026-12-05) | R-14, §13 | — (nothing in v1) | — |
| SC-1 | `#### SC-1 Schedule windows per module` | §5.2, §11 | `Ext/DeviceActivityMonitor/DeviceActivityMonitorExtension.swift`, `Core/Rules/Module.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/RuleError.swift`, `Core/Rules/Schedule.swift`, `Core/Rules/UnlockDecision.swift`, `Core/ScreenTime/ShieldSelfCheck.swift` | `CoreTests/ScheduleAndTimeTests.swift` |
| SC-2 | `#### SC-2 Always-on by default` | §5.2 | `Core/Rules/Module.swift`, `Core/Rules/Schedule.swift` | `CoreTests/ScheduleAndTimeTests.swift` |
| SC-3 | `#### SC-3 Daily allowance in minutes` | §5.2 | `Ext/DeviceActivityMonitor/DeviceActivityMonitorExtension.swift`, `Core/Rules/Module.swift`, `Core/Rules/ModuleRuntime.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/RuleError.swift` | `CoreTests/UnlockDecisionTests.swift` |
| SC-4 | `#### SC-4 Reset at local midnight` | §5.4 | `Core/Rules/Cooldown.swift`, `Core/Rules/ModuleRuntime.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/Streaks.swift`, `Core/Rules/Time.swift` | `CoreTests/ScheduleAndTimeTests.swift`, `CoreTests/UnlockDecisionTests.swift` |
| SC-5 | `#### SC-5 Allowance warning` | §5.5 | `Core/Rules/RuleConstants.swift` | — |
| SC-6 | `#### SC-6 Clock and time-zone tampering` | §1, §5.4, §6.3, §9, §10 | `api/openapi.yaml`, `App/Environment/AppClock.swift`, `App/Model/AppModel.swift`, `Core/Rules/ChangePolicy.swift`, `Core/Rules/Cooldown.swift`, `Core/Rules/Module.swift`, `Core/Rules/ModuleRuntime.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/Time.swift`, `Core/Rules/UnlockDecision.swift`, `fn/_shared/errors.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000300_functions.sql` | `CoreTests/ScheduleAndTimeTests.swift`, `CoreTests/UnlockDecisionTests.swift`, `pgTAP/20_functions.test.sql` |
| PA-1 | `#### PA-1 Create an invite` | §6.3, §9 | `api/openapi.yaml`, `App/Features/Partner/PartnerStores.swift`, `App/Services/PartnerService.swift`, `fn/_shared/validate.ts`, `fn/pairing/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000300_functions.sql` | `pgTAP/20_functions.test.sql` |
| PA-2 | `#### PA-2 Accept an invite` | §6.3, §9 | `api/openapi.yaml`, `App/Features/Partner/P2P3P4Views.swift`, `App/Features/Partner/PartnerStores.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift`, `fn/_shared/push.ts`, `fn/_shared/validate.ts`, `fn/pairing/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000200_rls.sql`, `mig/20261203000300_functions.sql` | `pgTAP/01_constraints.test.sql`, `pgTAP/20_functions.test.sql` |
| PA-3 | `#### PA-3 Mutual pairing` | §6.3, §9 | `api/openapi.yaml`, `App/Features/Partner/PartnerStores.swift`, `App/Services/PartnerService.swift`, `fn/pairing/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000300_functions.sql` | `pgTAP/20_functions.test.sql` |
| PA-4 | `#### PA-4 Partner view: states only` | §6.3, §9 | `api/openapi.yaml`, `App/Components/ModuleText.swift`, `App/Features/Partner/PartnerStores.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Features/Settings/SettingsViews.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift`, `fn/_shared/push.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000200_rls.sql`, `mig/20261203000300_functions.sql` | `fn/tests/handlers_test.ts`, `fn/tests/shared_test.ts`, `pgTAP/01_constraints.test.sql`, `pgTAP/10_rls.test.sql` |
| PA-5 | `#### PA-5 Unpair` | §8.2, §9 | `api/openapi.yaml`, `App/Features/Partner/PartnerStores.swift`, `App/Model/AppModel.swift`, `App/Services/PartnerService.swift`, `Core/Rules/ChangePolicy.swift`, `fn/_shared/push.ts`, `fn/_shared/validate.ts`, `fn/pairing/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000200_rls.sql`, `mig/20261203000300_functions.sql`, `mig/20261204000100_retire_unpair_with_lockdown.sql`, `mig/20261204000200_partner_notices.sql`, `mig/20261204000300_end_partnership_notice.sql`, `backend/privacy-allowlist.json` | `AppTests/UnpairTests.swift`, `AppTests/UnpairLeftoverTests.swift`, `CoreTests/ChangePolicyTests.swift`, `fn/tests/shared_test.ts`, `fn/tests/handlers_test.ts`, `pgTAP/10_rls.test.sql`, `pgTAP/20_functions.test.sql`, `pgTAP/30_partner_notices.test.sql` |
| PA-6 | `#### PA-6 One partner per user in v1` | §6.3, §9 | `api/openapi.yaml`, `App/Features/Partner/PartnerStores.swift`, `App/Services/PartnerService.swift`, `fn/_shared/errors.ts`, `fn/pairing/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000300_functions.sql` | `pgTAP/01_constraints.test.sql`, `pgTAP/20_functions.test.sql` |
| UR-1 | `#### UR-1 Send an unlock request` | §6.3, §7.1, §9 | `api/openapi.yaml`, `Core/Privacy/Payloads.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/RuleError.swift`, `Core/Rules/UnlockDecision.swift`, `Core/Rules/UnlockRequests.swift`, `fn/_shared/errors.ts`, `fn/_shared/validate.ts`, `fn/unlock-request/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000300_functions.sql` | `CoreTests/PayloadPrivacyTests.swift`, `CoreTests/UnlockRequestAndStreakTests.swift`, `fn/tests/shared_test.ts`, `pgTAP/01_constraints.test.sql`, `pgTAP/20_functions.test.sql` |
| UR-2 | `#### UR-2 Partner approves or denies` | §6.3, §7.1, §9 | `api/openapi.yaml`, `App/Features/Partner/PartnerStores.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/RuleError.swift`, `Core/Rules/UnlockRequests.swift`, `fn/_shared/errors.ts`, `fn/_shared/push.ts`, `fn/_shared/validate.ts`, `fn/unlock-request/handler.ts`, `fn/unlock-respond/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000200_rls.sql`, `mig/20261203000300_functions.sql` | `CoreTests/UnlockRequestAndStreakTests.swift`, `fn/tests/handlers_test.ts`, `fn/tests/shared_test.ts`, `pgTAP/20_functions.test.sql` |
| UR-3 | `#### UR-3 Apply an approval and re-shield on expiry` | §6.3, §7.1, §9, §11 | `api/openapi.yaml`, `Core/Rules/ModuleRuntime.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/RuleError.swift`, `Core/Rules/UnlockDecision.swift`, `Core/Rules/UnlockRequests.swift`, `Core/ScreenTime/ScreenTimeAdapter.swift`, `Core/ScreenTime/ShieldSelfCheck.swift` | `CoreTests/UnlockRequestAndStreakTests.swift` |
| UR-4 | `#### UR-4 Request limits and expiry` | §5.2, §6.3, §9 | `api/openapi.yaml`, `App/Features/Partner/PartnerStores.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/RuleError.swift`, `Core/Rules/UnlockRequests.swift`, `fn/_shared/errors.ts`, `fn/_shared/push.ts`, `fn/tamper-watchdog/handler.ts`, `fn/unlock-request/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000300_functions.sql`, `mig/20261203000400_watchdog_cron.sql` | `CoreTests/UnlockRequestAndStreakTests.swift`, `fn/tests/handlers_test.ts`, `pgTAP/01_constraints.test.sql`, `pgTAP/20_functions.test.sql` |
| UR-5 | `#### UR-5 Partner unreachable` | §6.3, §10 | — | `CoreTests/UnlockRequestAndStreakTests.swift` |
| UR-6 | `#### UR-6 Unlock history as counts` | §6.3, §9 | `api/openapi.yaml`, `App/Features/Partner/PartnerStores.swift`, `Core/Rules/UnlockRequests.swift`, `mig/20261203000100_core_schema.sql`, `mig/20261203000200_rls.sql`, `mig/20261203000300_functions.sql` | `CoreTests/UnlockRequestAndStreakTests.swift`, `pgTAP/10_rls.test.sql`, `pgTAP/20_functions.test.sql` |
| TA-1 | `#### TA-1 Detect revoked authorisation` | §6.3, §7.2, §9 | `api/openapi.yaml`, `App/Environment/LocalStateStorage.swift`, `App/Features/Partner/PartnerStores.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Model/AppModel.swift`, `App/ScreenTime/FamilyControlsScreenTimeAdapter.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift`, `Core/Privacy/Payloads.swift`, `Core/ScreenTime/ScreenTimeAdapter.swift`, `Core/ScreenTime/ShieldSelfCheck.swift`, `fn/_shared/push.ts`, `fn/_shared/validate.ts`, `fn/heartbeat/handler.ts`, `fn/tamper-report/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000300_functions.sql` | `AppTests/AppModelTests.swift`, `fn/tests/shared_test.ts`, `pgTAP/20_functions.test.sql` |
| TA-2 | `#### TA-2 Heartbeat` | §7.2, §9 | `api/openapi.yaml`, `App/Environment/LocalStateStorage.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Features/Settings/SettingsViews.swift`, `App/Model/AppModel.swift`, `App/Services/PartnerService.swift`, `Ext/DeviceActivityMonitor/DeviceActivityMonitorExtension.swift`, `Ext/Shared/ShieldSharedState.swift`, `Core/Privacy/Payloads.swift`, `Core/ScreenTime/ScreenTimeAdapter.swift`, `Core/ScreenTime/ShieldSelfCheck.swift`, `fn/_shared/validate.ts`, `fn/heartbeat/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000300_functions.sql` | `CoreTests/PayloadPrivacyTests.swift`, `fn/tests/shared_test.ts`, `pgTAP/01_constraints.test.sql`, `pgTAP/20_functions.test.sql` |
| TA-3 | `#### TA-3 Silence watchdog` | §6.3, §7.2, §7.3, §9 | `api/openapi.yaml`, `App/Features/Partner/PartnerStores.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Features/Settings/SettingsViews.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift`, `Core/Privacy/Payloads.swift`, `Core/Rules/RuleConstants.swift`, `fn/_shared/push.ts`, `fn/heartbeat/handler.ts`, `fn/tamper-watchdog/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000300_functions.sql`, `mig/20261203000400_watchdog_cron.sql`, `backend/supabase/seed.sql` | `pgTAP/01_constraints.test.sql`, `pgTAP/20_functions.test.sql` |
| TA-3a | `#### TA-3a Check-in reminder on the phone` (added 2026-12-05) | §7.3 | `App/Model/CheckInReminder.swift`, `App/Environment/SystemLocalNotificationScheduler.swift`, `App/Model/AppModel.swift` (`scheduleCheckInReminder`) | `AppTests/CheckInReminderTests.swift` |
| TA-3b | `#### TA-3b Best-effort background check-in` (added 2026-12-05) | §7.3 | `App/Model/BackgroundCheckIn.swift`, `App/Environment/SystemBackgroundRefreshScheduler.swift`, `App/App/UngoonApp.swift`, `App/Model/AppModel.swift` (`backgroundCheckIn`) | `AppTests/CheckInReminderTests.swift` (`BackgroundCheckInTests`) |
| TA-4 | `#### TA-4 Module weakened alert` | §6.3, §9 | `api/openapi.yaml`, `App/Features/Partner/PartnerStores.swift`, `App/Model/AppModel.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift`, `Core/Privacy/Payloads.swift`, `Core/Rules/RuleError.swift`, `fn/_shared/push.ts`, `fn/_shared/validate.ts`, `fn/tamper-report/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000300_functions.sql` | `fn/tests/handlers_test.ts`, `fn/tests/shared_test.ts`, `pgTAP/01_constraints.test.sql`, `pgTAP/20_functions.test.sql` |
| TA-5 | `#### TA-5 Shield self-check on every launch` | §4.1, §5.3, §6.3, §6.4, §9 | `api/openapi.yaml`, `App/Features/Modules/ModuleDetailStore.swift`, `App/Features/Onboarding/OnboardingStore.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Model/AppModel.swift`, `App/Model/ProtectionStatus.swift`, `App/ScreenTime/FamilyControlsScreenTimeAdapter.swift`, `Core/Privacy/Payloads.swift`, `Core/ScreenTime/ScreenTimeAdapter.swift`, `Core/ScreenTime/ShieldSelfCheck.swift`, `fn/_shared/validate.ts`, `fn/tamper-report/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000300_functions.sql` | `AppTests/AppModelTests.swift`, `AppTests/FlowStoreTests.swift`, `CoreTests/SelfCheckAndAdapterTests.swift`, `pgTAP/20_functions.test.sql` |
| TA-6 | `#### TA-6 Alert content and partner actions` | — | `api/openapi.yaml`, `App/Features/Partner/PartnerStores.swift`, `App/Model/AppModel.swift`, `App/Services/PartnerModels.swift`, `fn/_shared/push.ts`, `fn/tamper-report/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000200_rls.sql`, `mig/20261203000300_functions.sql` | `AppTests/AppModelTests.swift`, `fn/tests/shared_test.ts`, `pgTAP/10_rls.test.sql` |
| TA-7 | `#### TA-7 Re-authorise after revocation` | §6.3 | `api/openapi.yaml`, `App/Features/Modules/HomeStore.swift`, `App/Features/Partner/PartnerStores.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Model/AppModel.swift`, `App/Services/PartnerModels.swift`, `Core/ScreenTime/ShieldSelfCheck.swift`, `fn/_shared/push.ts`, `fn/heartbeat/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000300_functions.sql` | `pgTAP/20_functions.test.sql` |
| SO-1 | `#### SO-1 Get help entry points` (was "SOS entry points"; same label on M1, M2, M7, T1, every block screen; no "SOS" in the UI) | — | `App/Components/Controls.swift`, `App/Features/Help/GetHelpStore.swift`, `App/Model/AppModel.swift`, `scripts/check-no-sos.sh` | `AppTests/GetHelpEverywhereTests.swift` |
| SO-2 | `#### SO-2 10-minute urge guide` (was "urge-surfing timer"; yes/no outcome + optional feeling replaces 1–5, 2026-12-05) | §6.1 | `App/Features/Help/UrgeGuideView.swift`, `App/Features/Help/UrgeOutcomeView.swift`, `App/Features/Help/GetHelpStore.swift`, `App/Model/AppModel.swift` | — |
| SO-3 | `#### SO-3 My "why" note` | §6.1 | `App/Features/Help/WhyStore.swift`, `App/Model/AppModel.swift` | — |
| SO-4 | `#### SO-4 One-tap partner message` (was "partner ping"; "Message {partner}" + disclosure, payload unchanged) | §6.3, §9 | `api/openapi.yaml`, `App/Features/Partner/PartnerStores.swift`, `App/Features/Help/GetHelpStore.swift`, `App/Model/AppModel.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift`, `fn/_shared/push.ts`, `fn/_shared/validate.ts`, `fn/sos/handler.ts`, `mig/20261203000100_core_schema.sql`, `mig/20261203000200_rls.sql`, `mig/20261203000300_functions.sql` | `fn/tests/handlers_test.ts`, `fn/tests/shared_test.ts`, `pgTAP/20_functions.test.sql` |
| SO-5 | `#### SO-5 Helplines for everyone` (was "Gambling helplines"; SOS Spielsucht, 143, 147, SafeZone.ch, 144/112; every module) | — | `App/Features/Help/GetHelpStore.swift`, `App/Features/Help/HelplineRow.swift`, `App/Features/Help/HelplinesStore.swift`, `App/Model/AppModel.swift` | `AppTests/HelplineTests.swift`, `AppTests/GetHelpEverywhereTests.swift` |
| ST-1 | `#### ST-1 Per-module streaks` | §5.2, §5.4 | `App/Model/AppModel.swift`, `Core/Rules/ModuleRuntime.swift`, `Core/Rules/RuleConstants.swift`, `Core/Rules/Streaks.swift`, `mig/20261203000100_core_schema.sql` | `CoreTests/ReviewRegressionTests.swift`, `CoreTests/UnlockRequestAndStreakTests.swift`, `pgTAP/01_constraints.test.sql` |
| ST-2 | `#### ST-2 Clean-day rules per level` | §5.1, §5.2, §11 | `Core/Rules/Level.swift`, `Core/Rules/ModuleRuntime.swift`, `Core/Rules/Streaks.swift` | `CoreTests/UnlockRequestAndStreakTests.swift` |
| ST-3 | `#### ST-3 Only counts are shared` | §6.3, §9 | `api/openapi.yaml`, `App/Environment/LocalStateStorage.swift`, `Core/Privacy/Payloads.swift`, `Core/Rules/Time.swift`, `mig/20261203000100_core_schema.sql` | `CoreTests/PayloadPrivacyTests.swift`, `CoreTests/UnlockRequestAndStreakTests.swift`, `pgTAP/10_rls.test.sql` |
| ST-4 | `#### ST-4 Partner sees streaks` | §6.3, §9 | `api/openapi.yaml`, `App/Features/Partner/PartnerStores.swift`, `mig/20261203000100_core_schema.sql`, `mig/20261203000200_rls.sql`, `mig/20261203000300_functions.sql` | `CoreTests/UnlockRequestAndStreakTests.swift`, `pgTAP/10_rls.test.sql` |
| ST-5 | `#### ST-5 Tamper breaks streaks` | §5.2, §7.3 | `App/Features/Settings/SettingsStores.swift`, `Core/Rules/ModuleRuntime.swift`, `Core/Rules/Streaks.swift` | `CoreTests/UnlockRequestAndStreakTests.swift` |
| ST-6 | `#### ST-6 Streak history on device` | §6.1 | `Core/Rules/RuleConstants.swift`, `Core/Rules/Streaks.swift` | `CoreTests/UnlockRequestAndStreakTests.swift` |
| PR-1 | `#### PR-1 Backend field allowlist` | §1, §3, §6.4, §11 | `.claude/hooks/privacy_guard.py`, `api/openapi.yaml`, `App/Features/Modules/WeakeningGateStore.swift`, `App/Features/Partner/PartnerStores.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Features/Settings/SettingsViews.swift`, `App/Services/FakePartnerService.swift`, `App/Services/PartnerModels.swift`, `Core/Privacy/Payloads.swift`, `Core/Rules/Level.swift`, `Core/Rules/Module.swift`, `Core/Rules/RuleError.swift`, `Core/ScreenTime/ShieldSelfCheck.swift`, `Core/ScreenTime/ShieldTargets.swift`, `backend/privacy-allowlist.json`, `fn/_shared/log.ts`, `fn/_shared/push.ts`, `fn/_shared/validate.ts`, `mig/20261203000100_core_schema.sql`, `scripts/check-privacy-allowlist.sh` | `AppTests/AppModelTests.swift`, `AppTests/TestHarness.swift`, `CoreTests/PayloadPrivacyTests.swift`, `fn/tests/shared_test.ts`, `pgTAP/00_privacy_and_grants.test.sql` |
| PR-2 | `#### PR-2 No free text leaves the device except the display name` | §6.1, §6.3, §6.4 | `.claude/hooks/privacy_guard.py`, `api/openapi.yaml`, `App/Environment/LocalStateStorage.swift`, `App/Features/Modules/WeakeningGateStore.swift`, `App/Features/Help/GetHelpStore.swift`, `App/Model/AppModel.swift`, `App/ScreenTime/FamilyControlsScreenTimeAdapter.swift`, `Core/Privacy/Payloads.swift`, `Core/Rules/Level.swift`, `Core/Rules/ModuleRuntime.swift`, `Core/Rules/UnlockRequests.swift`, `Core/ScreenTime/ShieldTargets.swift`, `Core/ScreenTime/WebFilterPlan.swift`, `fn/_shared/push.ts`, `mig/20261203000100_core_schema.sql` | `CoreTests/PayloadPrivacyTests.swift`, `pgTAP/00_privacy_and_grants.test.sql`, `pgTAP/01_constraints.test.sql` |
| PR-3 | `#### PR-3 No third-party analytics or ad SDKs` | — | `App/Features/Settings/SettingsViews.swift` | — |
| PR-4 | `#### PR-4 Account deletion and export` | §6.3, §8.1, §9 | `App/Features/Settings/SettingsStores.swift`, `App/Services/PartnerService.swift` | — |
| PR-5 | `#### PR-5 Push payloads carry no identity` | §1, §6.3, §8.3 | `api/openapi.yaml`, `App/Features/Settings/SettingsStores.swift`, `App/Features/Settings/SettingsViews.swift`, `App/Model/AppModel.swift`, `App/Services/FakePartnerService.swift`, `App/Services/PartnerService.swift`, `Ext/ShieldAction/ShieldActionExtension.swift`, `fn/_shared/push.ts`, `mig/20261203000100_core_schema.sql` | `AppTests/AppModelTests.swift`, `fn/tests/handlers_test.ts`, `fn/tests/shared_test.ts` |
| PR-6 | `#### PR-6 Privacy policy and App Privacy answers match reality` | §6.4 | `App/Features/Settings/SettingsStores.swift`, `App/Features/Settings/SettingsViews.swift` | — |
| NFR-1 | `#### NFR-1 Extension constraints` | §1 | — | — |
| NFR-2 | `#### NFR-2 Backend availability independent of the homelab` | §1, §10, §12 | — | — |
| NFR-3 | `#### NFR-3 Notification latency` | §1 | `fn/_shared/apns.ts` | — |
| NFR-4 | `#### NFR-4 Offline behaviour` | §1, §6.1 | `App/Model/AppModel.swift`, `Core/Privacy/Payloads.swift` | — |
| NFR-5 | `#### NFR-5 Code quality and toolchain` | §1, §11 | — | — |
| NFR-6 | `#### NFR-6 ScreenTimeAdapter seam` | §1, §4 | `App/Environment/AppEnvironment.swift`, `App/Features/Onboarding/AuthorizationStore.swift`, `App/Features/Settings/SettingsViews.swift`, `App/Model/AppModel.swift`, `App/ScreenTime/FamilyControlsScreenTimeAdapter.swift`, `Core/ScreenTime/ScreenTimeAdapter.swift`, `Core/ScreenTime/ShieldTargets.swift` | `CoreTests/SelfCheckAndAdapterTests.swift` |
| NFR-7 | `#### NFR-7 Reliability self-check` | §5.3, §10 | `App/Features/Settings/SettingsStores.swift` | — |
| NFR-8 | `#### NFR-8 Accessibility` | — | `App/Components/Controls.swift`, `App/Features/Modules/M1HomeView.swift` | — |
| NFR-9 | `#### NFR-9 Localisation` | — | `fn/_shared/push.ts` | — |
| NFR-10 | `#### NFR-10 Security` | §1, §8.3 | — | — |
| NFR-11 | `#### NFR-11 Battery and performance` | — | — | — |
| NFR-12 | `#### NFR-12 App Review readiness` | — | — | — |
| NFR-13 | `#### NFR-13 Bundle IDs` | — | `fn/_shared/apns.ts` | — |

### Screens (`05 User Flows.md` §1 inventory row; `06 Wireframes.md` `### <ID> · …`, states as `#### <ID>-<State>`)

| ID | Screen | 05 §1 table | 06 heading | Flows (05) | Code | Tests |
|---|---|---|---|---|---|---|
| O1 | Why-first explainer | `### O · Onboarding` | `### O1 · Why-first explainer` | FL-01 | `App/App/RootView.swift`, `App/Features/Onboarding/OnboardingFlowView.swift`, `App/Features/Onboarding/OnboardingStore.swift`, `App/Previews/PreviewData.swift` | — |
| O2 | Screen Time request | `### O · Onboarding` | `### O2 · Screen Time request` | FL-01 | `App/App/RootView.swift`, `App/Environment/AppEnvironment.swift`, `App/Features/Modules/HomeStore.swift`, `App/Features/Onboarding/AuthorizationStore.swift`, `App/Features/Onboarding/O2AuthorizationView.swift`, `App/Features/Onboarding/OnboardingFlowView.swift`, `App/Features/Onboarding/OnboardingStore.swift`, `App/Model/AppModel.swift`, `App/Previews/PreviewData.swift`, `App/ScreenTime/FamilyControlsScreenTimeAdapter.swift` | — |
| O3 | Screen Time is off | `### O · Onboarding` | `### O3 · Screen Time is off` | FL-01, FL-07 | `App/App/RootView.swift`, `App/Features/Onboarding/AuthorizationStore.swift`, `App/Features/Onboarding/OnboardingFlowView.swift`, `App/Features/Onboarding/OnboardingStore.swift`, `App/Previews/PreviewData.swift`, `App/ScreenTime/FamilyControlsScreenTimeAdapter.swift` | — |
| O4 | ~~First module setup~~ (retired 2026-12-05; add-module flow FL-01b) | `### O · Onboarding` | `### ~~O4 · First module setup~~` (retired note) | FL-01 | `App/App/RootView.swift`, `App/Features/Modules/HomeStore.swift`, `App/Features/Modules/LockPeriodStore.swift`, `App/Features/Onboarding/OnboardingFlowView.swift`, `App/Features/Onboarding/OnboardingStore.swift`, `App/Model/AppModel.swift` | `AppTests/FlowStoreTests.swift` |
| O5 | Your why (optional) | `### O · Onboarding` | `### O5 · Your why (optional)` | FL-01 | `App/App/RootView.swift`, `App/Features/Onboarding/OnboardingFlowView.swift`, `App/Features/Onboarding/OnboardingStore.swift`, `App/Model/AppModel.swift` | — |
| O6 | Applying protection | `### O · Onboarding` | `### O6 · Applying protection` | FL-01 | `App/App/RootView.swift`, `App/Features/Onboarding/OnboardingFlowView.swift`, `App/Features/Onboarding/OnboardingStore.swift`, `App/Model/AppModel.swift`, `App/Previews/PreviewData.swift` | `AppTests/FlowStoreTests.swift` |
| O7 | Notification pre-prompt | `### O · Onboarding` | `### O7 · Notification pre-prompt` | FL-01, FL-02, FL-09 | `App/Environment/LocalStateStorage.swift`, `App/Environment/NotificationPermissionClient.swift`, `App/Features/Onboarding/O7PrePromptView.swift`, `App/Features/Onboarding/OnboardingStore.swift`, `App/Features/Onboarding/PrePromptStore.swift`, `App/Model/AppModel.swift` | — |
| M1 | Home | `### M · Modules` | `### M1 · Home` | FL-01, FL-02, FL-07, FL-08, FL-09, FL-10 | `App/App/RootView.swift`, `App/Components/Controls.swift`, `App/Environment/LocalStateStorage.swift`, `App/Features/Modules/HomeStore.swift`, `App/Features/Modules/M1HomeView.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Model/AppModel.swift`, `App/Model/ProtectionStatus.swift`, `App/Previews/PreviewData.swift` | `AppTests/AppModelTests.swift` |
| M2 | Module detail | `### M · Modules` | `### M2 · Module detail` | FL-01, FL-02, FL-06, FL-10 | `App/Features/Modules/HomeStore.swift`, `App/Features/Modules/M2ModuleDetailView.swift`, `App/Features/Modules/M8PendingChangeView.swift`, `App/Features/Modules/ModuleDetailStore.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Model/AppModel.swift`, `App/Model/ProtectionStatus.swift` | — |
| M3 | Target picker | `### M · Modules` | `### M3 · Target picker` | FL-01, FL-02, FL-10 | `App/Features/Modules/M2ModuleDetailView.swift`, `App/Features/Modules/M3TargetPickerView.swift`, `App/Features/Modules/ModuleDetailStore.swift`, `App/Features/Modules/TargetPickerStore.swift`, `App/Features/Onboarding/OnboardingStore.swift`, `App/Model/FakeSelection.swift` | — |
| M4 | Level picker | `### M · Modules` | `### M4 · Level picker` | FL-02, FL-06 | `App/Components/ModuleText.swift`, `App/Features/Modules/LevelPickerStore.swift`, `App/Features/Modules/LockPeriodStore.swift`, `App/Features/Modules/M4LevelPickerView.swift` | — |
| M5 | Schedule and limits | `### M · Modules` | `### M5 · Schedule and limits` | FL-02, FL-06 | — | — |
| M6 | Lock period | `### M · Modules` | `### M6 · Lock period` | FL-01, FL-02, FL-05 | `App/Features/Modules/LockPeriodStore.swift`, `App/Features/Modules/M6LockPeriodView.swift` | — |
| M7 | Weakening gate | `### M · Modules` | `### M7 · Weakening gate` | FL-06 | `App/Features/Modules/LevelPickerStore.swift`, `App/Features/Modules/M7WeakeningGateView.swift`, `App/Features/Modules/M8PendingChangeView.swift`, `App/Features/Modules/ModuleDetailStore.swift`, `App/Features/Modules/TargetPickerStore.swift`, `App/Features/Modules/WeakeningGateStore.swift`, `App/Features/Modules/WeakeningRequest.swift`, `App/Previews/PreviewData.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift` | `AppTests/ModuleStoreTests.swift` |
| M8 | Pending change | `### M · Modules` | `### M8 · Pending change` | FL-06, FL-09 | `App/Features/Modules/M8PendingChangeView.swift`, `App/Features/Modules/WeakeningGateStore.swift`, `App/Model/AppModel.swift` | `AppTests/ModuleStoreTests.swift` |
| M9 | Web blocking (re-specified 2026-12-05, Step 4: Porn / Gambling / Custom variants, `M9-ListCapped` "Top 40", new `M9-OwnSitesFull`, `M9-NoAccess` → FL-01b gate or T6) | `### M · Modules` | `### M9 · Web blocking` | FL-02, FL-06 | — (Step 4 code pending) | — |
| M10 | Streak history | `### M · Modules` | `### M10 · Streak history` | FL-05 | — | — |
| S1 | Nudge shield (Shield ext) | `### S · Shields and unlocks` | `### S1 · Nudge shield` | FL-03 | `App/Model/ShieldHandoff.swift`, `Ext/Shared/ShieldSharedState.swift`, `Ext/ShieldAction/ShieldActionExtension.swift`, `Ext/ShieldConfiguration/ShieldConfigurationExtension.swift` | — |
| S2 | Commit shield (Shield ext) | `### S · Shields and unlocks` | `### S2 · Commit shield` | FL-04 | `App/Model/ShieldHandoff.swift`, `Ext/ShieldAction/ShieldActionExtension.swift`, `Ext/ShieldConfiguration/ShieldConfigurationExtension.swift` | — |
| S3 | Lockdown shield (Shield ext) | `### S · Shields and unlocks` | `### S3 · Lockdown shield` | FL-05 | `App/Model/ShieldHandoff.swift`, `Ext/Shared/ShieldSharedState.swift`, `Ext/ShieldAction/ShieldActionExtension.swift`, `Ext/ShieldConfiguration/ShieldConfigurationExtension.swift` | — |
| S4 | Web block | `### S · Shields and unlocks` | `### S4 · Web block` | — | — | — |
| S5 | Hand-off notification (not used since 2026-12-05) | `### S · Shields and unlocks` | `### S5 · Hand-off notification` | — | `App/Environment/AppEnvironment.swift`, `App/Features/Modules/HomeStore.swift`, `App/Model/AppModel.swift`, `App/Model/ShieldHandoff.swift`, `Ext/Shared/ShieldSharedState.swift`, `Ext/ShieldAction/ShieldActionExtension.swift` | `AppTests/AppModelTests.swift` |
| S6 | Commit wait + reason (in the app) | `### S · Shields and unlocks` | `### S6 · Commit wait + reason` | FL-04 | `App/Features/Help/CommitReasonView.swift`, `App/Features/Help/CommitReasonStore.swift`, `App/Features/Help/GetHelpStore.swift`, `App/Model/AppModel.swift`, `App/Model/OpenSession.swift`, `Core/Rules/Cooldown.swift`, `Core/Rules/ModuleRuntime.swift`, `Core/ScreenTime/SessionRequest.swift` | `AppTests/CommitReasonStoreTests.swift`, `AppTests/JournalPrivacyTests.swift`, `CoreTests/CooldownRunForegroundTests.swift`, `CoreTests/CooldownTests.swift`, `CoreTests/PayloadPrivacyTests.swift` |
| S7 | → merged into X1 · Get help (2026-12-05) | `### S · Shields and unlocks` | `### S7 · Shield help sheet → merged into X1 · Get help` | — | `App/Model/AppModel.swift`, `App/Model/ShieldHandoff.swift`, `Ext/Shared/ShieldSharedState.swift`, `Ext/ShieldAction/ShieldActionExtension.swift` | — |
| S8 | Unlock request | `### S · Shields and unlocks` | `### S8 · Unlock request composer` | FL-05 | `App/Services/PartnerService.swift` | — |
| S9 | Unlock status | `### S · Shields and unlocks` | `### S9 · Unlock status` | FL-05 | — | — |
| S10 | Nudge pause (in the app; new 2026-12-05) | `### S · Shields and unlocks` | `### S10 · Nudge pause` | FL-03 | `App/Features/Help/NudgePauseView.swift`, `App/Features/Help/NudgePauseStore.swift`, `App/Features/Help/GetHelpStore.swift`, `App/Model/AppModel.swift`, `App/Model/OpenSession.swift`, `Core/ScreenTime/SessionRequest.swift` | `AppTests/NudgePauseStoreTests.swift`, `AppTests/SessionSafetyNetTests.swift` |
| P1 | Partner hub | `### P · Partner` | `### P1 · Partner hub` | FL-01, FL-05, FL-09 | `App/App/RootView.swift`, `App/Features/Partner/P1PartnerHubView.swift`, `App/Features/Partner/PartnerStores.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Model/AppModel.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift` | — |
| P2 | Sign in | `### P · Partner` | `### P2 · Sign in at pairing` | FL-09 | `App/Features/Partner/P2P3P4Views.swift`, `App/Features/Partner/PartnerStores.swift`, `App/Model/AppModel.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift` | — |
| P3 | Invite | `### P · Partner` | `### P3 · Invite` | FL-09 | `App/Features/Partner/P2P3P4Views.swift`, `App/Features/Partner/PartnerStores.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift` | — |
| P4 | Accept invite | `### P · Partner` | `### P4 · Accept invite` | FL-09 | `App/Features/Partner/P2P3P4Views.swift`, `App/Features/Partner/PartnerStores.swift`, `App/Services/FakePartnerService.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift` | `AppTests/FlowStoreTests.swift` |
| P5 | Friend overview | `### P · Partner` | `### P5 · Friend overview` | FL-05, FL-07, FL-09 | `api/openapi.yaml`, `App/Features/Partner/P5P6P7P8Views.swift`, `App/Features/Partner/PartnerStores.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift`, `mig/20261203000300_functions.sql` | — |
| P6 | Request decision | `### P · Partner` | `### P6 · Request decision` | FL-05, FL-06 | `App/Features/Partner/P5P6P7P8Views.swift`, `App/Features/Partner/PartnerStores.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift` | `AppTests/FlowStoreTests.swift` |
| P7 | Alerts | `### P · Partner` | `### P7 · Alerts feed` | FL-06, FL-07, FL-08, FL-09 | `App/Features/Partner/P5P6P7P8Views.swift`, `App/Features/Partner/PartnerStores.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift` | `AppTests/UnpairTests.swift` |
| P8 | Unpair | `### P · Partner` | `### P8 · Unpair` | FL-06, FL-09 | `App/Features/Partner/P5P6P7P8Views.swift`, `App/Features/Partner/PartnerStores.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift` | `AppTests/FlowStoreTests.swift`, `AppTests/UnpairTests.swift`, `AppTests/UnpairLeftoverTests.swift` |
| X1 | Get help (was SOS hub; `X1-Shield-*` states incl. `X1-Shield-OpenToo`; `X1-Home-Paired` / `X1-Home-Solo` since Step 3, replacing `X1-Paired` / `X1-Solo` / `X1-Gambling`; blocks 0–3 incl. helplines + emergency footer) | `### X · Get help (was "SOS"; renamed 2026-12-05, Step 3)` | `### X1 · Get help` | FL-03, FL-04, FL-05, FL-08 | `App/Features/Help/GetHelpView.swift`, `App/Features/Help/GetHelpStore.swift`, `App/App/RootView.swift`, `App/Model/AppModel.swift`, `App/Model/ShieldHandoff.swift`, `App/Model/OpenSession.swift`, `Core/Rules/ShieldTopCard.swift`, `Core/Rules/UnlockDecision.swift`, `App/Features/Help/HelplineRow.swift`, `App/Features/Help/HelplinesStore.swift`, `App/Components/Controls.swift`, `App/Features/Help/GetHelpStore.swift` | `AppTests/GetHelpStoreTests.swift`, `AppTests/AppModelTests.swift`, `AppTests/FlowStoreTests.swift`, `AppTests/ShieldHandoffSimulationTests.swift`, `CoreTests/UnlockDecisionTests.swift` |
| X2 | Urge guide "Get through the urge · 10 min" | `### X · Get help (was "SOS"; renamed 2026-12-05, Step 3)` | `### X2 · 10-minute urge timer` | FL-08 | `App/Features/Help/UrgeGuideView.swift`, `App/Features/Help/BreathingGuide.swift`, `App/Features/Help/GetHelpStore.swift`, `App/Model/AppModel.swift` | `AppTests/FlowStoreTests.swift` |
| X3 | Urge check-out ("Did you get through it?" yes/no + optional feeling; re-specified 2026-12-05) | `### X · Get help (was "SOS"; renamed 2026-12-05, Step 3)` | `### X3 · Urge check-out` | FL-08 | `App/Environment/LocalStateStorage.swift`, `App/Features/Help/UrgeOutcomeView.swift`, `App/Features/Help/GetHelpStore.swift`, `App/Model/AppModel.swift` | — |
| X4 | My why | `### X · Get help (was "SOS"; renamed 2026-12-05, Step 3)` | `### X4 · My why` | FL-01, FL-08 | `App/Features/Help/X4WhyView.swift`, `App/Features/Help/WhyStore.swift`, `App/Features/Help/GetHelpStore.swift`, `App/Model/AppModel.swift` | — |
| X5 | Message partner (was "Ping partner") | `### X · Get help (was "SOS"; renamed 2026-12-05, Step 3)` | `### X5 · Message partner result` | FL-08 | `App/Features/Help/PartnerMessageView.swift`, `App/Features/Help/GetHelpStore.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Model/AppModel.swift`, `App/Services/FakePartnerService.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift` | `AppTests/FlowStoreTests.swift` |
| X6 | → retired 2026-12-05 (Step 3): content is X1 block 3 "Reach someone" | `### X · Get help (was "SOS"; renamed 2026-12-05, Step 3)` | `### X6 · Gambling helplines → removed (2026-12-05, Step 3)` | FL-08 | `App/Features/Help/HelplineRow.swift`, `App/Features/Help/HelplinesStore.swift`, `App/Features/Help/GetHelpStore.swift` | — |
| T1 | Settings | `### T · Settings` | `### T1 · Settings home` | — | `App/App/AppBrand.swift`, `App/App/RootView.swift`, `App/Environment/AppEnvironment.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Features/Settings/SettingsViews.swift`, `App/Services/FakePartnerService.swift` | — |
| T2 | Account | `### T · Settings` | `### T2 · Account` | FL-01, FL-09 | `App/Features/Settings/SettingsStores.swift`, `App/Features/Settings/SettingsViews.swift`, `App/Services/PartnerModels.swift`, `App/Services/PartnerService.swift` | `AppTests/FlowStoreTests.swift` |
| T3 | ~~Check-ins~~ **retired 2026-12-05** (fixed 36 h, no setting) → see PRD `#### TA-3 Silence watchdog` | `### T · Settings` (struck row) | `### ~~T3 · Check-ins~~` (retired note) | — | deleted in Step 2 (`T3CheckInsView`, `CheckInsStore`, the T1 row and `setHeartbeatThreshold` are gone) | — |
| T4 | Notifications | `### T · Settings` | `### T4 · Notifications and discreet mode` | FL-01, FL-02 | `App/Environment/LocalStateStorage.swift`, `App/Environment/NotificationPermissionClient.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Features/Settings/SettingsViews.swift`, `App/Model/AppModel.swift`, `App/Services/PartnerService.swift` | — |
| T5 | Protection status | `### T · Settings` | `### T5 · Protection status` | FL-01, FL-10 | `App/Environment/LocalStateStorage.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Features/Settings/SettingsViews.swift`, `App/Model/ProtectionStatus.swift` | — |
| T6 | Protection off | `### T · Settings` | `### T6 · Protection off takeover` | FL-01, FL-02, FL-07, FL-10 | `App/App/RootView.swift`, `App/Features/Modules/HomeStore.swift`, `App/Features/Settings/SettingsStores.swift`, `App/Features/Settings/SettingsViews.swift`, `App/Model/AppModel.swift` | `AppTests/FlowStoreTests.swift` |
| T7 | Privacy and about | `### T · Settings` | `### T7 · Privacy and about` | — | `App/Features/Settings/SettingsStores.swift`, `App/Features/Settings/SettingsViews.swift`, `App/ScreenTime/FamilyControlsScreenTimeAdapter.swift` | — |

### Round 1 Step 2 code (added 2026-12-05)

| ID | What | Code | Tests |
|---|---|---|---|
| O2-PreAlert, O3-Denied (sheet), O3-Resume / FL-01b | Just-in-time Screen Time gate and the add-module flow (kind → M4 → gate → M3 → O6); "Don't Allow" saves the module disabled as soon as O3-Denied shows; Home offers O3-Resume when access was allowed later in Settings | `App/Features/Onboarding/ScreenTimeAccessGate.swift`, `App/Features/Onboarding/O2PreAlertView.swift`, `App/Features/Modules/AddModuleFlowStore.swift`, `App/Features/Modules/FirstProtectionApplyStore.swift`, `App/Features/Modules/FirstProtectionApplyView.swift`, `App/Features/Modules/HomeStore.swift` (`resumeModule`) | `AppTests/HomeFirstGateTests.swift`, `AppTests/FirstRunTests.swift` |
| M1-Start, M1-Supporter, M1-NeedsAccess | Home variants; Get help on every variant (`GetHelpButton`, `.compact` on M1-Supporter) | `App/Features/Modules/M1StartViews.swift`, `App/Features/Modules/HomeStore.swift`, `App/Features/Modules/M1HomeView.swift`, `App/Components/GetHelpStyle.swift`, `App/Components/Controls.swift` | `AppTests/HomeFirstGateTests.swift` |
| FL-09b | Supporter path (P4-Entry with Paste → P2 → P4-Confirm → O7-Partner → M1-Supporter) | `App/Features/Onboarding/SupporterOnboardingStore.swift`, `App/Features/Onboarding/SupporterOnboardingView.swift`, `App/Features/Partner/P2P3P4Views.swift` | `AppTests/SupporterPathTests.swift` |
| TA-3a | Check-in reminder at last heartbeat + 30 h (not with 0 modules on) | `App/Model/CheckInReminder.swift`, `App/Environment/SystemLocalNotificationScheduler.swift` | `AppTests/CheckInReminderTests.swift` |
| TA-3b | Best-effort background heartbeat `ch.phish.ungoon.heartbeat` | `App/Model/BackgroundCheckIn.swift`, `App/Environment/SystemBackgroundRefreshScheduler.swift`, `App/App/UngoonApp.swift` | `AppTests/CheckInReminderTests.swift` |
| TA-3 (server) | Fixed 36 h: CHECK (= 36), column grants, guard trigger dropped, watchdog skips 0-module users (3a) | `mig/20261205000100_fixed_heartbeat_threshold.sql` | `pgTAP/40_fixed_threshold.test.sql` |

### Ground rules with code (`05 User Flows.md` §0, `| G<n> |`)

| ID | Topic | Code | Tests |
|---|---|---|---|
| G2 | "Get help" hand-off record v2 (id, optional slot, opaque target) → `.openParentalControlsApp` → X1 | `Core/ScreenTime/ShieldButtonPolicy.swift`, `Core/ScreenTime/ShieldHandoffRecord.swift`, `Ext/Shared/ShieldSharedState.swift`, `Ext/Shared/ShieldCopy.swift`, `Ext/ShieldAction/ShieldActionExtension.swift`, `Ext/ShieldConfiguration/ShieldConfigurationExtension.swift`, `App/Model/ShieldHandoff.swift`, `App/Model/AppModel.swift` (`takeShieldHandoffsNow`), `App/App/RootView.swift` | `CoreTests/ShieldButtonPolicyTests.swift`, `CoreTests/ShieldHandoffRecordTests.swift`, `AppTests/ShieldHandoffSimulationTests.swift`, `AppTests/AppModelTests.swift` |
| G11 | Opens lift one target; re-shield `ungoon.reshield.<slot>`; self-check safety net | `Core/ScreenTime/SessionRequest.swift` (`ReshieldSchedule`), `Core/ScreenTime/ShieldLiftRules.swift`, `Core/ScreenTime/ShieldSelfCheck.swift`, `Core/ScreenTime/ShieldSubtitleRules.swift`, `Core/ScreenTime/ScreenTimeAdapter.swift` (`openSession` / `endSession`), `Ext/Shared/ShieldApplier.swift` (`ShieldOnlyStore`), `Ext/DeviceActivityMonitor/DeviceActivityMonitorExtension.swift`, `App/ScreenTime/FamilyControlsScreenTimeAdapter.swift`, `App/Model/OpenSession.swift` (`LiftedTargets`), `App/Model/AppModel.swift` | `CoreTests/ShieldLiftRulesTests.swift`, `CoreTests/ShieldSubtitleRulesTests.swift`, `CoreTests/SelfCheckAndAdapterTests.swift`, `AppTests/SessionSafetyNetTests.swift`, `AppTests/GetHelpStoreTests.swift` |

No repo reference yet: stories ON-1, NFR-1, NFR-2, NFR-5, NFR-10, NFR-11, NFR-12; screens M5, M9, M10, S4, S9.
