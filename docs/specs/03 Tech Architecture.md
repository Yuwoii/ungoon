---
type: tech-architecture
status: draft
created: 2026-12-03
updated: 2026-12-15
project: Ungoon
app_name_token: "{{APP}}"
working_name: Ungoon
aliases: ["Tech Architecture", "Architecture"]
tags: [ungoon, architecture, ios, supabase, screen-time, privacy]
---

# 03 Tech Architecture: {{APP}} v1 (iPhone)

> [!important] Follows the brief
> This document turns [[00 Product Brief]] and [[04 PRD]] into a buildable architecture. Where they disagree, **the brief wins**, then the PRD. Every design choice here is **Proposed — owner to confirm** unless it repeats a ✅ decision from the brief. Platform claims come from [[research/platform-facts]] (PF-01 … PF-35, PF-41, PF-42; PF-01 … PF-31 checked 2026-12-03, later facts carry their own dates); anything not covered there is marked **UNVERIFIED**.

> [!info] Phase 1: Apple Developer account active since 2026-12-03 (brief D4)
> A free Personal Team **cannot** use Family Controls (PF-01, refuted); the paid team now exists. Simulator builds keep using `FakeScreenTimeAdapter` (`apps/ios/project.yml`). The real adapter and the extensions compile only with the build flag `UNGOON_FAMILY_CONTROLS` through `apps/ios/project.screentime.yml`, for development-signed device builds. The Family Controls (Distribution) entitlement was granted account-wide on 2026-12-03 (PF-02, PF-03); The capability is enabled on the 5 App IDs and the TestFlight builds are signed with it (from build 6 on, built and signed on GitHub's macOS runners, since the MacBook broke around 2026-12-10). The bundle ID prefix `ch.phish.ungoon` and the App Group `group.ch.phish.ungoon` are **final** (brief D1, ✅ 2026-12-03).

> [!info] How platform facts changed the design
> Boxes marked **⚑ PF-xx** below show where a verified or refuted platform fact changed a choice. The short list is in §13.

> [!important] Improvement Round 1, Step 2 (2026-12-05): fixed 36 h check-in, Home first
> Applied from [[07 Improvement Round 1#Step 2 — Home first, partner-only path, fixed 36 h check-in]] (slices 2A–2C). **✅ Decided 2026-12-05 (owner):** the check-in threshold is **fixed at 36 h**, not user-changeable, and the server rejects changes; Home first, Screen Time asked just in time. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: no silence alert while the newest heartbeat reports 0 enabled modules (3a); a device-side reminder at last heartbeat + 30 h and a best-effort background heartbeat (3b); real partner connection later (Step 2D). Backend changes are **new migrations, tested on the local stack only** (no hosted deploy in this step). Changed: AR-6, §6.3, §6.4, §7.2, §7.3, §8.2 grants, §9, R-6, A4, A9.

> [!important] Improvement Round 1, Step 3 (2026-12-05): one Get help everywhere
> Applied from [[07 Improvement Round 1#Step 3 — One Get help everywhere]]. **✅ Decided 2026-12-05 (owner):** one "Get help" entry everywhere; "SOS" leaves the UI. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: urge outcome (yes/no + optional feeling) replaces the 1–5 rating · all listed helplines. **No schema, RLS or contract change**: `POST /functions/v1/sos` and `send_sos` keep their internal names and payload; only the partner-facing push title changes ("SOS" → "Hard moment"). Changed here: §6 "Never sent" (urge outcomes and feelings, help origin, helpline taps), the on-device data table, bundled `helplines.json` v2 (§13 PF-30), the module layout (`Features/Help/`).

> [!important] Improvement Round 1, Step 4 (2026-12-05): website blocking, the parts that do not depend on the VPN question
> Applied from [[07 Improvement Round 1#Step 4 — Website blocking]]. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: Swiss legal gambling sites first (decision 2 = A) · 40 list + 10 own sites. **Closed 2026-12-13 (owner, question 4.1):** no local VPN in v1; Apple URL filter later (A10, PF-32). The Step 4 build adds **no** Network Extension target, entitlement or `NEVPNManager`; every part below works with or without a later VPN. **No backend, schema or contract change**: domain strings live only in the app's own ledger and ManagedSettings, never the backend; since Step 7 (build 5, 2026-12-09) also the Safari rule file in the App Group (§6.1 `blocker/` row). Changed: AR-11, §4.4 (bundled list via `GamblingListLoader`, 50-entry check), §6.1, R-3 (Backlog B1 token refresh), new R-14, §13, §14 A7 + A10.

> [!important] Improvement Round 1, Step 6 (2026-12-05): photos and videos in your why
> Applied from [[07 Improvement Round 1#Step 6 — Photos and videos in your why]] and [[research/round1/why-media]]. **✅ Decided 2026-12-05 (owner):** why media stays on the device. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: decision 1 = **(a)** `WhyMedia/` is **excluded from backup** · decision 2 = "Delete account" also runs the private-journal erase, plus a separate Settings erase (T7). **No backend, schema, API or contract change**; no new Info.plist key, entitlement or privacy-manifest reason; extensions untouched. Changed here: §6.1 (History row **corrected**: the app keeps one JSON snapshot, not SwiftData; new `WhyMedia/` row), §6.4 "Never sent" (media and anything derived from it), §13 (PF-34).

> [!important] Improvement Round 1, Step 5 (2026-12-06): new look "Hearth"
> Applied from [[07 Improvement Round 1#Step 5 — New look]]. **✅ Decided 2026-12-06 (owner):** direction A **"Hearth"** (brief D11). **Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn)**: light Mist block screen with a Sage "Close", one mark for every level, a dark app set, the app icon. **No backend, schema, API or contract change.** Changed here: AR-13 (one Hearth set; B / C only for the debug switch), the §3 Design box (level dots, new tokens, mark without level, AccentColor + AppIcon generation, debug default), §6.1 (backup facts corrected), §11 test row, §13 PF-33 row, §14 A11 closed.

> [!important] Improvement Round 1, Step 5 prep (2026-12-05): new look, preparation only
> Applied from [[07 Improvement Round 1#Step 5 — New look]] and [[research/round1/visual]]. **Open (owner question 5.1, not decided):** the visual direction (brief D11); nothing app-wide changes look. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: Lockdown not red, red only for faults, one ring-mark family (decision 2) · no mascot (decision 3). **No backend, schema, API or contract change**; the debug variant lives only in the App Group. Changed here: new AR-13 (design tokens), §3 (token files and the shared UIKit adapter), §11 (contrast and style tests), §13 (PF-33), §14 A11.

> [!important] Round 2 (2026-12-13): Squads data model for v1.0 (designed, not built)
> Applied from [[11 Squads]] §5–§7 (slice K0) and [[10 Round 2 to release]]. **✅ Decided 2026-12-13 (owner):** Squads move into v1.0, free, no separate age gate (no `p_adult` parameter). The enum values, table names and RPC names below are **frozen** for slice K1/K2. Changed here: §6.3 (squad enums and tables replace the v1.1 stubs; `notification_outbox.week_count`), §6.4 (new rows; Exception 1 now reaches up to 7 squad members), §8.2 (direct squad grants revoked), §8.3 (squad push taps), §8.4 (squad limits), §9 (planned squad surface; "Squads endpoints (v1.1)" removed), R-14 and A10 (lane U pointer). Nothing here is built yet: the migrations are written in K1.

> [!important] Squads follow-up (2026-12-15): live squad screen
> **✅ Decided 2026-12-15 (owner):** `squad_overview()` is a live reader (current rows on every call); only the rough-week, cheer and week-complete **pushes** wait for the 18:00 Europe/Zurich digest. Changed here: §6.4 metadata note (no longer claims the squad cannot learn when someone answered), the `streak_counts` row in §6.3 (unpairing deletes the requester's rows, R2-2) and §8.2 (`squad_overview()` is live). Source: [[11 Squads]] §6 item 4, D14, D15.

**Related:** [[00 Product Brief]] · [[02 Competitor Analysis]] · [[04 PRD]] · [[05 User Flows]] · [[06 Wireframes]] · [[research/platform-facts]] · repo `~/ungoon` (`CLAUDE.md`, `apps/ios/README.md`, skill `screen-time-adapter`)

---

## 1. Architecture decisions at a glance

| ID | Decision | Status | Drives |
|---|---|---|---|
| AR-1 | **Device is the source of truth** for blocking. The backend only coordinates the partner (requests, alerts, streak counts). Blocking works offline and when the backend is down | Proposed | brief D7, D8, NFR-2, NFR-4 |
| AR-2 | Every Screen Time call goes through `protocol ScreenTimeAdapter` in UngoonCore, which speaks in **opaque handles**, never in Apple types. Fake adapter for Simulator builds (in Phase 0: all builds), real adapter behind `UNGOON_FAMILY_CONTROLS` | Proposed (ADR-0001) | NFR-6, PF-01 |
| AR-3 | All rules (levels, cooldowns, caps, lock periods, weakening, streaks, unlock decisions, expected shield plan) are **pure functions in UngoonCore** over a persisted state value. App and extensions call the same functions | Proposed | NFR-5, PRD §5 |
| AR-4 | Extensions share state with the app **only through the App Group container**: one snapshot written by the app, one append-only journal per process. **No networking and no Supabase client in extensions** | Proposed | ⚑ PF-17, NFR-1 |
| AR-5 | One named `ManagedSettingsStore` per module, plus one web-filter store and one reserved guard store (≤ 12 stores of the 50 allowed) | Proposed | ⚑ PF-08 |
| AR-6 | The **server heartbeat is the primary tamper signal**. Revocation is detected both on device and server-side (from the `auth_status` in the heartbeat). The silence threshold is a **constant 36 h** (no setting; the server rejects changes); no silence alert while the newest heartbeat reports 0 enabled modules; the device reminds the user at last heartbeat + 30 h (TA-3a) and tries a background heartbeat (TA-3b) (§7.3) | Proposed; fixed 36 h ✅ Decided 2026-12-05 (owner); zero-module skip and reminder **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)** | ⚑ PF-05, PF-06 |
| AR-7 | Backend = **Supabase**: Auth (Sign in with Apple; email only on the local stack for tests, §8.1), Postgres with RLS on every table, Realtime, Edge Functions. **Hosted project `ungoon`** since 2026-12-04 (owner-approved deploys, latest = build 8 on 2026-12-12); the local CLI stack stays for tests | brief D8 ✅ 2026-12-03; hosted project created 2026-12-04; Sign in with Apple only in the live build ✅ 2026-12-10 (owner) | NFR-2, NFR-10 |
| AR-8 | Backend schema is on a **field allowlist** (§7.3). Only counts, levels, states, enums and timestamps cross the boundary. A CI check fails on any column outside the list | Proposed | brief D7, PR-1 |
| AR-9 | Push goes through a **transactional outbox** (`notification_outbox`, written by the definer functions in the same transaction as the state change) drained by the Edge Functions' shared sender (`_shared/push.ts` + `_shared/apns.ts`, APNs token auth) and retried by the watchdog. Payloads carry display name, event type and module kind at most | Proposed | PR-5, NFR-3 |
| AR-10 | Typed reasons, waits, unlock requests and Get help (was "SOS") happen **in the app**. Every block screen's secondary button "Get help" writes a hand-off record (with a unique id) and answers `.openParentalControlsApp`; the app routes by id to **X1 · Get help**. Minimum iOS **26.5**, so there is no notification path | **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)** (Step 1) | ⚑ PF-10, PF-12 |
| AR-11 | No content-filter or DNS-proxy extension in iOS v1 (not available with `.individual`, PF-14, PF-15). Web blocking = Apple adult filter + a curated list of 40 gambling domains (bundled `gambling-domains.json`) + up to 10 own sites + picker tokens. No **local VPN** in v1 (owner 2026-12-13, question 4.1 closed; A10, PF-32); no Network Extension | Proposed; 40 + 10 **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**; no VPN (owner 2026-12-13) | ⚑ PF-13, PF-14, PF-15, PF-16, brief D9(b) |
| AR-12 | Time-based rules use a **trusted clock** (monotonic uptime within a boot, server time when online) so clock changes neither shorten a lock nor reset a day | Proposed | LV-8, SC-6 |
| AR-13 | **One design-token set in UngoonCore** as plain sRGB values (Foundation only): **Hearth** app-wide (light, dark and both Increase Contrast sets), plus block-screen sets B / C kept only for the TestFlight debug switch (2026-12-06; the A "Harbour" set and the interim ramp are removed); a thin SwiftUI adapter in the app and a thin UIKit adapter + code-drawn brand mark in `Extensions/Shared`, compiled into the app **and** the ShieldConfiguration extension. No asset-catalog appearance variants or large images in the shield; block-screen colours are fixed (§3 box) | Hearth ✅ Decided 2026-12-06 (owner, brief D11); red-only-for-faults **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**; level dots ✅ 2026-12-06 | NFR-8, NFR-14, ⚑ PF-33 |

---

## 2. System context

```mermaid
flowchart TB
  subgraph Phone["User's iPhone"]
    App["{{APP}} app<br/>SwiftUI + Observation"]
    SCX["ShieldConfiguration ext<br/>draws the shield"]
    SAX["ShieldAction ext<br/>handles shield buttons"]
    DAM["DeviceActivityMonitor ext<br/>schedules, thresholds, re-shield"]
    REP["DeviceActivityReport ext<br/>optional, on-device usage view"]
    Core["UngoonCore<br/>pure Swift, linked into all five"]
    AG[("App Group container<br/>group.ch.phish.ungoon<br/>snapshot, journals, selections")]
    KC[("Keychain<br/>auth session, app only")]
    STF["Screen Time<br/>FamilyControls, ManagedSettings, DeviceActivity"]
  end

  subgraph Supa["Supabase (hosted project ungoon since 2026-12-04; local CLI stack for tests, D8)"]
    Auth["Auth<br/>Sign in with Apple (email: local tests only)"]
    Rest["PostgREST + RPC"]
    RT["Realtime"]
    PG[("Postgres + RLS<br/>allowlisted columns only")]
    subgraph EF["Edge Functions (Deno)"]
      F1["unlock-request"]
      F2["unlock-respond"]
      F3["heartbeat"]
      F4["tamper-watchdog<br/>cron every 15 min"]
      F5["tamper-report, pairing, sos<br/>+ shared push sender (outbox)"]
      F6["revoke-apple<br/>(deployed 2026-12-13)"]
    end
    Cron["pg_cron + pg_net"]
  end

  APNs["Apple Push Notification service"]
  SIWA["Apple ID<br/>Sign in with Apple"]
  Partner["Partner's iPhone<br/>same {{APP}} app"]

  App --- Core
  SCX --- Core
  SAX --- Core
  DAM --- Core
  App <--> AG
  SCX --> AG
  SAX <--> AG
  DAM <--> AG
  App --> STF
  SAX --> STF
  DAM --> STF
  STF -. shield shown .-> SCX
  STF -. button pressed .-> SAX
  STF -. interval and threshold callbacks .-> DAM
  App --> KC
  App -- "HTTPS, JWT<br/>counts, levels, states, timestamps" --> EF
  App -- "HTTPS, JWT, RLS" --> Rest
  App <-- "websocket, RLS" --> RT
  App --> Auth
  Auth --> SIWA
  EF --> PG
  Rest --> PG
  RT --> PG
  Cron --> F4
  F1 --> F5
  F2 --> F5
  F3 --> F5
  F4 --> F5
  F5 --> APNs
  F6 -. "revoke token on delete" .-> SIWA
  APNs --> Partner
  APNs --> App
  Partner -- "HTTPS, JWT" --> EF
```

**Trust boundary:** everything inside *User's iPhone* may know which apps and sites are involved (as opaque tokens). Nothing that crosses an arrow out of the phone may. §7 proves this field by field.

### 2.1 Targets and bundle IDs (final, brief D1 ✅ 2026-12-03)

| Target | Bundle ID | Built by | Phase |
|---|---|---|---|
| App | `ch.phish.ungoon` | `project.yml` (Fake) and `project.screentime.yml` (real) | 0 (Simulator) / 1 (device) |
| ShieldConfiguration | `ch.phish.ungoon.ShieldConfiguration` | `project.screentime.yml` | 1 |
| ShieldAction | `ch.phish.ungoon.ShieldAction` | `project.screentime.yml` | 1 |
| DeviceActivityMonitor | `ch.phish.ungoon.DeviceActivityMonitor` | `project.screentime.yml` | 1 |
| DeviceActivityReport | `ch.phish.ungoon.DeviceActivityReport` | `project.screentime.yml` (not yet added) | 1 |
| SafariBlocker (Step 7, build 5) | `ch.phish.ungoon.SafariBlocker` | `project.screentime.yml` (App Groups only, no Family Controls, ADR-0003) | 1 |

> [!info] ⚑ PF-02
> The Family Controls **distribution** entitlement was **assigned to the whole account on 2026-12-03**, within minutes of one "Request entitlement" click (no bundle-ID input; PF-02, PF-03 observed). The capability still has to be **enabled on each App ID** that uses Screen Time, so the set stays fixed at **5 IDs (app + at most 4 extensions)** (brief D1). Done: the 5 IDs are registered with "Family Controls (Distribution)" enabled and the profiles refreshed (brief D4, `docs/APPLE-ACCOUNT-DAY.md`); TestFlight builds are signed with them. The Phase 0 justification text was not needed.

The Report extension renders usage charts inside the app only (Apple runs it sandboxed without network). Its ID is one of the 5 the brief fixes (D1), so it is registered and gets the Family Controls (Distribution) capability with the others; if it is not ready when the other four ship, the target is simply not shipped yet.

---

## 3. Repository layout (`~/ungoon`)

```text
~/ungoon
├── .github/workflows/ci.yml       Linux checks on push to main and on pull requests; manual macOS jobs (inputs ios / sign_check / upload; upload is owner-only), Xcode 27.2
├── CLAUDE.md                     agent context, PHASE line, hard rules
├── README.md
├── api/openapi.yaml              client ⇄ backend contract (OpenAPI 3.1), linted with redocly
├── apps/ios/
│   ├── project.yml               Simulator spec: app + tests, no entitlements, no extensions, Fake adapter
│   ├── project.screentime.yml    device spec: include project.yml + flag + entitlements + extensions
│   ├── Entitlements/             family-controls + App Group plists (used only by the screentime spec)
│   ├── App/Sources/
│   │   ├── UngoonApp.swift       composition root, picks the adapter (#if UNGOON_FAMILY_CONTROLS)
│   │   ├── Features/             Onboarding, Modules, Levels, Partner, Unlock, Help (Get help; was SOS, merged 2026-12-05), Streaks, Settings
│   │   ├── Stores/               @Observable stores, thin, call UngoonCore
│   │   ├── Backend/              BackendClient (Auth, functions, PostgREST, Realtime), Outbox sender
│   │   ├── Push/                 APNs registration, notification categories and actions
│   │   └── ScreenTime/           FamilyControlsScreenTimeAdapter + picker wrapper (whole files #if flag)
│   ├── App/Resources/            Localizable.xcstrings, bundled blocklists (gambling-domains.json), helplines.json
│   ├── AppTests/                 app-level tests with FakeScreenTimeAdapter
│   ├── Extensions/
│   │   ├── ShieldConfiguration/  ShieldConfigurationDataSource subclass (thin)
│   │   ├── ShieldAction/         ShieldActionDelegate subclass (thin)
│   │   ├── Shared/               ShieldApplier, ShieldCopy, ShieldSharedState; BrandUIKit (UIColor from tokens + BrandMarkRenderer; Step 5 prep), in the app and the extensions
│   │   ├── SafariBlocker/        Safari content blocker (Step 7, build 5; App Group rule file, ADR-0003)
│   │   └── DeviceActivityMonitor/ DeviceActivityMonitor subclass (thin)
│   └── Packages/UngoonCore/      Swift package, Foundation only, builds and tests on Linux
│       ├── Sources/UngoonCore/
│       │   ├── Model/            Module, Level, Schedule, Allowance, LockPeriod, IDs, handles
│       │   ├── Rules/            RulesEngine, Cooldown, Weakening, LockPeriod, Streaks, UnlockPolicy
│       │   ├── Plan/             ExpectedShieldPlan, SelfCheck
│       │   ├── Time/             TrustedClock, LocalDay
│       │   ├── Persistence/      Snapshot, Journal, AppGroupStore (file I/O, single writer per file)
│       │   ├── Design/           BrandTokens (BrandRGB, BrandAppearance, BrandToken, BrandPalette: Hearth + debug B/C), ContrastMath, LevelGlyphSpec (dots), BrandMarkGeometry, ShieldStyle (Step 5)
│       │   ├── ScreenTime/       ScreenTimeAdapter protocol, FakeScreenTimeAdapter
│       │   └── Outbound/         allowlisted payload types (PR-1), Outbox queue
│       └── Tests/UngoonCoreTests/ Swift Testing
├── backend/                      Supabase CLI project (local stack for tests; deployed to hosted project `ungoon`, D8)
│   └── supabase/
│       ├── config.toml
│       ├── migrations/           schema + RLS, one file per change
│       ├── tests/                pgTAP (supabase test db)
│       ├── functions/            pairing, unlock-request, unlock-respond, heartbeat, tamper-report, sos, tamper-watchdog, _shared/ (push, apns, validate, log)
│       ├── privacy-allowlist.json table → column → type allowlist (§7.3), read by the CI check
│       └── seed.sql              two fake users, one pairing (no real data)
├── scripts/                      verify.sh, sync-specs.sh, check-privacy-allowlist.sh and other check-* guards, gen-* asset scripts, ci-sign-check.sh
├── docs/
│   ├── specs/                    READ-ONLY mirror of this vault folder (sync-specs.sh)
│   ├── decisions/                ADRs (ADR-0001 adapter seam, ADR-0002 Supabase, ADR-0003 Safari blocker seam)
│   ├── knowledge/INDEX.md        ID → doc section map
│   └── log/                      dated session notes (Mac → folded into the vault)
└── .claude/                      agents, skills, hooks (privacy-guard, repo-guard), workflows
```

**Dependency rule:** `Extensions → UngoonCore`, `App → UngoonCore`, never the other way. UngoonCore imports Foundation only, has no package dependencies and is `Sendable`/nonisolated, so `swift test` runs on the NUC (Swift 6.4.2). The app target may use one backend client library; whether that is the official `supabase-swift` (MIT, no analytics) or a thin `URLSession` client generated from `api/openapi.yaml` is **Proposed — owner to confirm** (recommendation: `supabase-swift` for Auth and Realtime only, in the app target only, never in an extension).

> [!info] Design tokens and the block-screen style (Step 5 prep 2026-12-05, Hearth since 2026-12-06; ⚑ PF-33)
> - **UngoonCore `Design/`** (Linux-tested, no UI imports): `BrandRGB` (sRGB, 0–1), `BrandAppearance` (`.light`, `.dark`, `.lightHighContrast`, `.darkHighContrast`), `BrandToken` (names and Hearth values in [[06 Wireframes]] §2.2, incl. `surface.tint`, `surface.fill`, `surface.separator` since 2026-12-06), `ContrastMath.ratio` (WCAG 2 relative luminance), `LevelGlyphSpec` (three dots, 1 / 2 / 3 filled; unfilled = ring in the same colour; same dot size and spacing), `BrandMarkGeometry` (the open ring with a dot: one geometry for the block-screen icon, the app icon and the privacy blur), `ShieldStyle.resolve(level:variant:)` (returns token IDs only; the same surface and the same mark for every level) and `ShieldStyleVariant` (parses the App Group string; missing, `"A"` or unknown → **Hearth**; `"off"` → Plain). The interim teal ramp and the A "Harbour" set are removed (2026-12-06).
> - **App:** `Components/Theme.swift` (`Color.brand(_:)` resolving by `colorScheme` and `colorSchemeContrast`; `Spacing`, `Radius`, `Motion.spring(reduceMotion:)`) and `Components/LevelGlyph.swift` (a `Shape`, `@ScaledMetric`, hidden from VoiceOver). `.fontDesign(.rounded)` is set once on the root view. The **AccentColor** colour set (Sage, with dark and Increase Contrast values) and the **AppIcon** (Any / Dark / Tinted, 1024 px, from `BrandMarkGeometry`) are generated from UngoonCore by NUC scripts, so code and assets never drift; the build-2 interim blue accent is removed.
> - **Extensions/Shared `BrandUIKit.swift`:** fixed `UIColor`s from the tokens and `BrandMarkRenderer.image(disk:ring:size:)` / `image(for: ShieldStyleSpec)`, drawn with `UIGraphicsImageRenderer` (90 pt at @3x = 270 px, cached per colours and size in an `NSCache`; since 2026-12-06 every style (Hearth, B, C, Plain) draws the same mark for every level, so there is no level parameter; colours via `UIColor.shield(_:)`, which returns the named system colour itself for Off), returned `.alwaysOriginal`, no appearance variant. It replaces Step 1's interim icon at the same call site. Compiled into the app (for `ShieldPreview`) and the ShieldConfiguration target.
> - **Why no assets in the shield:** an image the extension cannot load makes iOS show the default shield (forums 734995, 762306, **UNVERIFIED**), and the shield icon reportedly keeps the appearance it had when monitoring started (forum 720771, **UNVERIFIED** on iOS 27). Fixed colours and a code-drawn mark avoid both.
> - **Debug variant:** the app writes `debug.shieldStyleVariant` (`"B"`/`"C"`/`"off"`; removed = Hearth) to the App Group from the TestFlight Settings › Debug row; the ShieldConfiguration extension only reads it, and only in builds compiled with `DEBUG_TESTFLIGHT` (or `DEBUG`); App Store builds ignore it. Nothing is sent to the backend.

> [!info] ⚑ PF-17: extension size
> The monitor extension has a reported ~6 MB memory limit. If linking all of UngoonCore threatens it, split a tiny `UngoonRules` target (Model, Rules, Time, Persistence read side) out of the package for the extensions. The split is a package change only; call sites stay the same.

---

## 4. The ScreenTimeAdapter seam (NFR-6, ADR-0001)

### 4.1 Protocol (UngoonCore)

The protocol talks in {{APP}} terms. Apple tokens never appear in its signatures, so UngoonCore compiles on Linux and the rules engine cannot leak them.

```swift
/// Opaque, device-local handle for one module's picked targets (a FamilyActivitySelection in the real adapter).
public struct TargetSetHandle: Hashable, Codable, Sendable { public let id: UUID }

/// Opaque, device-local reference to ONE target (an app, category or domain token).
/// Derived on device (salted hash of the token data). Never part of any Outbound type.
public struct TargetRef: Hashable, Codable, Sendable { public let raw: Data }

public struct TargetCounts: Equatable, Codable, Sendable {
  public var apps: Int, categories: Int, webDomains: Int
}

public enum ScreenTimeAuthorization: String, Codable, Sendable { case approved, denied, notDetermined }

public protocol ScreenTimeAdapter: Sendable {
  // Authorisation (PF-05/06: call request on every launch/foreground, then read the status)
  func requestAuthorization() async -> ScreenTimeAuthorization
  func authorizationStatus() async -> ScreenTimeAuthorization

  // Selections stay inside the adapter; the core only sees handles and counts
  func counts(for handle: TargetSetHandle) async -> TargetCounts?      // nil = unknown or voided (PF-09)
  func deleteSelection(_ handle: TargetSetHandle) async

  // Shields: declarative and idempotent. The adapter makes the stores match the plan.
  func apply(_ plan: ShieldPlan) async throws(ScreenTimeError)
  func appliedState() async -> AppliedShieldState                         // for the self-check (TA-5)

  // Schedules (DeviceActivity)
  func startMonitoring(_ schedules: [MonitorSchedule]) async throws(ScreenTimeError)
  func stopMonitoring(_ names: Set<MonitorName>) async
  func activeMonitors() async -> Set<MonitorName>

  // Opens (Step 1, 2026-12-05): lift one target (or the module) for a while, and end that again.
  // The real adapter removes only that token from the slot's store (no token → clears the module's store),
  // writes `shield.session.<slot>` and starts the one-off re-shield monitor `ungoon.reshield.<slot>` (G11).
  func openSession(_ request: SessionRequest) async throws(ScreenTimeError)
  func endSession(for slot: ModuleSlot) async      // re-applies the slot via ShieldApplier, clears the session key
}

public enum ScreenTimeError: Error, Sendable {
  case notAuthorized, tokenCapExceeded(TargetCounts), unknownHandle(TargetSetHandle),
       intervalTooShort, storeFailure(String)
}
```

> [!info] ADR note (2026-12-05, Improvement Round 1 Step 1): the seam gains `openSession` / `endSession`
> `SessionRequest` (UngoonCore) carries the module slot, an optional opaque target reference (the token bytes stay in the App Group and never reach UngoonCore's outbound types, brief D7), the start and the end time. `FakeScreenTimeAdapter` records sessions for tests. App, Monitor ext re-shield and self-check all apply shields through one helper, `ShieldApplier` (`Extensions/Shared`). `ShieldApplier`, `openSession` and `endSession` touch **only the per-slot stores** (applications, categories, web domains), **never** `ungoon.web`; a test checks that re-shielding leaves `webContent.blockedByFilter` unchanged.

`ShieldPlan` is computed by UngoonCore (§5.3): per module a store name, which handle to shield, per-target exceptions (`TargetRef` with an expiry, for Nudge sessions), and one web-filter policy. The picker (`FamilyActivityPicker`) is a SwiftUI view, so it lives in the app behind a small `TargetPicker` view protocol; it returns a `TargetSetHandle` and `TargetCounts`, never tokens.

### 4.2 Two implementations

| | `FakeScreenTimeAdapter` | `FamilyControlsScreenTimeAdapter` |
|---|---|---|
| Lives in | UngoonCore (`ScreenTime/`) | `apps/ios/App/Sources/ScreenTime/`, whole file inside `#if UNGOON_FAMILY_CONTROLS` |
| Used by | Simulator, previews, `AppTests`, `UngoonCoreTests` (Linux + Mac) | Device builds from `project.screentime.yml` (Phase 1) |
| Storage | in-memory actor | `ManagedSettingsStore(named:)`, `DeviceActivityCenter`, encoded selections in the App Group |
| Token cap | **enforces 50 per type, global across stores** (⚑ PF-07) | validates before writing, same rule |
| Scriptable faults | `revokeSilently` (status flips, no event, shields drop: ⚑ PF-05/06), `dropCallbacks(rate)` and `lateCallbacks(delay)` (⚑ PF-18), `loseShield(module)` (risk 2), `rotateTokens(handle)` / `voidAllTokens` (⚑ PF-09), `intervalTooShort` below 15 min (§10 R-5) | — (real behaviour) |

Composition root (`UngoonApp.swift`):

```swift
#if UNGOON_FAMILY_CONTROLS
let screenTime: any ScreenTimeAdapter = FamilyControlsScreenTimeAdapter()   // App Group `group.ch.phish.ungoon` (brief D1)
#else
let screenTime: any ScreenTimeAdapter = FakeScreenTimeAdapter()
#endif
```

### 4.3 The two XcodeGen specs

| Spec | Command | Flag | Extensions | Entitlements | Who can build |
|---|---|---|---|---|---|
| `project.yml` | `xcodegen generate` | — | none | none | Anyone, Simulator (fake Screen Time adapter) |
| `project.screentime.yml` (`include: project.yml`) | `xcodegen generate --spec project.screentime.yml` | `UNGOON_FAMILY_CONTROLS` on app + extensions | ShieldConfiguration, ShieldAction, DeviceActivityMonitor (+ Report if kept) | `com.apple.developer.family-controls`, `com.apple.security.application-groups` | Paid team only (Phase 1) |

The `repo-guard` hook keeps the flag, the entitlement and literal team IDs out of `project.yml` in every phase (it no longer reads the `PHASE` line; `CLAUDE.md` says `PHASE: 1`).

### 4.4 Store layout (⚑ PF-08)

| Store name | Holds | Cleared by |
|---|---|---|
| `ungoon.module.social` / `.gaming` / `.gambling` / `.porn` | `shield.applications`, `shield.applicationCategories`, `shield.webDomains` for that module (never `webContent`) | that module's plan only |
| `ungoon.module.custom_1` … `ungoon.module.custom_3` | same, Custom modules (max 3, PRD MO-1, Proposed). The suffix is the `ModuleSlot` raw value | same |
| `ungoon.web` | `webContent.blockedByFilter` (adult filter + string domains) for **all** modules | web plan only |
| `ungoon.guard` | reserved: Get help "lock everything for 1 h" (Proposed), future cross-module settings | its own plan |

"The most restrictive setting wins" across stores, so overlapping targets in two modules (MO-6) are shielded while either module shields them; the shield extension picks the stricter module's presentation. An **open** (Nudge session, Commit open or extension; Step 1) removes only the tapped token from that module's store (no usable token → the module's store is cleared) and `ShieldApplier` re-applies the slot when the open ends (G11). Partner-approved unlocks (Step 2D, build 6) are built on the same open path: `AppModel.applyUnlockApproval` calls `openSession` with kind `.partnerGrant` for the whole module, and the monitor re-shields at the end (G11). `isActive = false` on the module's store (26.5+, PF-08) is not used today; it remains an option so nothing has to be re-written at expiry. Opens never touch `ungoon.web`.

> [!info] ⚑ PF-13: one web store
> `WebDomain(domain:)` strings work only inside `webContent.blockedByFilter` (`.auto(…)` = adult filter plus extra domains, or `.specific(…)`, max 50), while `shield.webDomains` needs picker tokens. Because the merge rule between an `.auto` policy in one store and a `.specific` policy in another is **UNVERIFIED**, all string-based web blocking lives in **one** store, computed by UngoonCore: Porn on → `.auto(gamblingDomains + customDomains)`; only Gambling on → `.specific(gamblingDomains + customDomains)`. The 50-domain cap is shared, so the curated gambling list is capped at **40** and custom domains (WB-4) at **10** across all modules (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**). `WebFilterPlanner` holds `filterDomainCap = 50` with a check that `gamblingDomainCap + customDomainCap == filterDomainCap`, so the two numbers cannot drift. Picker web-domain **tokens** (`shield.webDomains`, ≤ 50, MO-3) are a separate budget and never counted here.
>
> Implementation: `WebFilterPlanner.plan(filters:gamblingDomains:)` in UngoonCore (pure, tested) turns the web filters of every module that is applied right now into a `WebFilterPlan` (`off` · `auto(extraDomains)` · `specific(domains)`). The real adapter keeps each applied module's filter in an app-sandbox ledger (device-only, so a relaunch never drops another module's contribution), recomputes the plan on every `applyShield` / `clearShield` and writes it to `ungoon.web`; the cap is checked across modules **before** anything is written. `Module.validate()` rejects more than 10 custom domains in one module and `WebFilterPlanner.validateCustomDomains` checks the total at edit time. The self-check counts a module's filter as applied when it is in the ledger and `ungoon.web` holds a policy.
>
> **Gambling list (Step 4, 2026-12-05):** `App/Resources/gambling-domains.json` (header `version`, `checked`, `sources`; entries `domain`, `priority`, `source` = `licensedCH` · `lotteryCH` · `esbk` · `gespa` · `manual`, optional `note`) is part of the app target in **both** XcodeGen specs. UngoonCore `GamblingListLoader.decode` turns it into a `GamblingListResource`; `orderedDomains` sorts by priority and normalises every domain through `DomainValidator`. The real adapter loads it lazily (replacing today's empty `GamblingList.domains`); a decode failure or fewer than 40 valid domains → `assertionFailure` in Debug, a log line (no domain in it) and blocking with what is valid in Release. The list version, checked date and count are exposed for M9 and T7. **List updates (review fix 2026-12-05):** every `ungoon.web` write also stores the list version it used (`UserDefaults` `ungoon.web.gamblingListVersion`, app sandbox); on every foreground, before the self-check, `ScreenTimeAdapter.reconcileWebPlan()` re-writes `ungoon.web` from the ledger when an applied module uses the list and the stored version differs from the bundled one (an unreadable bundle never replaces a working list). The self-check alone cannot see a stale list, because the store still holds a policy. `ShieldApplier`, `openSession` and `endSession` **never** touch `ungoon.web` (Shared conventions of the round; a test checks that re-shielding leaves `webContent.blockedByFilter` unchanged).

### 4.5 Deployment target

**Minimum iOS 26.5** for the app and all three extensions, in **both** XcodeGen specs (`project.yml`, `project.screentime.yml`). **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**; this answers A1. On 26.5+ the block screen opens {{APP}} directly (PF-10), stores have `isActive` (PF-08) and tokens report expiry (`TokenExpiryMessage`, PF-07 / PF-09, backlog B1). The local-notification fallback paths (S5, G5, `O7-ShieldHandoff`) are therefore not built. They come back only as "slice F" if a tester cannot update, or if `.openParentalControlsApp` turns out not to work under **individual** authorization (works on the owner's phone: the build 4 check "Get help opens the app" passed, weekly log 2026-12-09; one sec ships it, release notes v5.2.6, accessed 2026-12-05). The owner's test phone runs iOS 27.

---

## 5. Rules engine (UngoonCore)

### 5.1 Shape

The engine is a set of **pure functions** over value types. No I/O, no clock reads, no Apple types. Callers pass the state and a trusted instant in and get a decision out; they then perform side effects (adapter calls, journal writes, outbox entries).

```swift
public struct DeviceState: Codable, Sendable {   // folded from snapshot + journals (§6.2)
  public var modules: [ModuleID: ModuleConfig]   // level, handle, schedule, allowance, caps, lock period
  public var day: DayCounters                    // opens, closes, cooldown steps, used minutes, extensions per module
  public var sessions: [TargetSession]           // Nudge/Commit per-target lifts with expiry
  public var unlocks: [ActiveUnlock]             // partner-approved module lifts with expiry
  public var pendingWeakenings: [PendingWeakening]
  public var streaks: [ModuleID: Streak]
  public var callbacks: CallbackLedger           // last DeviceActivity callback per monitor (PF-18)
  public var clock: TrustedClockCheckpoint
}

public enum RulesEngine {
  public static func cooldown(forOpenIndex i: Int) -> Duration                       // LV-4
  public static func decide(_ r: AccessRequest, in s: DeviceState, at t: TrustedInstant) -> AccessDecision
  public static func classify(_ old: ModuleConfig, _ new: ModuleConfig) -> ChangeClass    // LV-9, LV-10
  public static func weakeningPath(for m: ModuleID, in s: DeviceState, at t: TrustedInstant) -> WeakeningPath
  public static func validateLockPeriod(_ p: LockPeriodChange, current: LockPeriod?) -> Result<LockPeriod, RuleError>
  public static func unlockAllowed(_ m: ModuleID, history: UnlockHistory, at t: TrustedInstant) -> UnlockLimitResult
  public static func closeDay(_ d: LocalDay, log: DayLog, levels: LevelTimeline) -> DayResult  // ST-2
  public static func expectedShieldPlan(_ s: DeviceState, at t: TrustedInstant) -> ShieldPlan
  public static func selfCheck(expected: ShieldPlan, applied: AppliedShieldState) -> [Mismatch]
  public static func validateTargets(_ all: [ModuleID: TargetCounts]) -> Result<Void, RuleError> // PF-07
}
```

### 5.2 Rules (numbers are the PRD's Proposed defaults)

| Rule | Function | Behaviour | PRD |
|---|---|---|---|
| Levels | `ModuleConfig.level` | Nudge / Commit / Lockdown per module | LV-1 |
| Nudge pause + choice | `decide` | 8 s pause (3–30 s), then Close or Open anyway; open → per-target session of 10 min | LV-2 |
| Open cap | `decide` | 10 opens per local day (1–50); at cap only Close / Ask partner / Get help | LV-3 |
| Growing cooldown | `cooldown(forOpenIndex:)` | `min(30 s × 2^i, 15 min)`; step resets at local midnight; leaving < 10 min resumes the remaining time | LV-4 |
| Typed reason | `decide` → `.requireReason(min: 15)` | handled in the app (⚑ PF-12) | LV-5 |
| Allowance | `decide` + monitor threshold | 0–480 min (5-min steps); used up → cooldown + reason grants a 5-min extension, day not clean | LV-6, SC-3 |
| Lockdown | `decide` → `.denied(.lockdown)` | no open path; offers Close, Ask partner (if paired), Get help | LV-7 |
| Lock periods | `validateLockPeriod` | 1–365 days; extend only; shorten, pause or end → `RuleError.lockPeriodNotShortenable` | LV-8 |
| Strengthening | `classify` → `.strengthening` | applies immediately | LV-9 |
| Weakening | `classify` → `.weakening(kinds)`, `weakeningPath` | Nudge: pause; Commit: cooldown (counts as an open) + reason; Lockdown: partner approval or 24 h delay; active lock period: `.blocked(until:)` | LV-10, LV-11 |
| Solo Lockdown | `validate(module:partnered:)` | Lockdown without a partner requires a lock period | LV-12 |
| Schedules | `expectedShieldPlan` | ≤ 4 windows per module, midnight-crossing windows valid; default "Always" | SC-1, SC-2 |
| Unlock limits (mirror) | `unlockAllowed` | 1 pending per module, 6 per rolling 24 h (unlock + weakening), ≥ 10 min since the last **unlock** request across modules (weakening requests: no gap; ✅ owner 2026-12-12); backend is authoritative | UR-4 |
| Streaks | `closeDay` | clean / assisted / broken / frozen per ST-2; stricter level's rule wins on a mixed day; revocation breaks all | ST-1, ST-2, ST-5 |
| Token cap | `validateTargets` | ≤ 50 apps, ≤ 50 categories, ≤ 50 web-domain tokens summed across modules; warn at 40 | MO-3, ⚑ PF-07 |
| Unknown token | `decide` with `moduleID == nil` | generic shield at the strictest enabled level, offer "Re-pick apps" | MO-7, ⚑ PF-09 |

`AccessDecision` is a closed enum (`allowSession(until:)`, `waitCooldown(until:)`, `requireReason(min:)`, `denied(DenyReason, offers:)`), and each case maps to exactly one shield presentation and one `ShieldActionResponse`. The `@unknown default` path in extensions returns `.close`, never `fatalError` (⚑ PF-10).

### 5.3 Expected-vs-applied self-check (TA-5, NFR-7, brief risk 2)

`expectedShieldPlan(state, at:)` is the single statement of "what should be blocked right now". Everything that changes shields (app, ShieldAction, monitor) writes **the plan**, not ad-hoc store edits, so the self-check can compare like with like.

1. Run on launch, foreground, `BGAppRefreshTask` and every monitor callback.
2. `adapter.requestAuthorization()` then `authorizationStatus()` (⚑ PF-06: the status publisher often does not fire).
3. Fold the snapshot and journals into `DeviceState` (§6.2); advance the trusted clock.
4. `expected = expectedShieldPlan(state, now)`; `applied = adapter.appliedState()`.
5. `mismatches = selfCheck(expected, applied)` compares per store: shield on/off, target counts per type, store active flag, web policy kind and domain count.
6. If mismatches: `adapter.apply(expected)`, re-read, re-compare. Repaired → "Protection repaired" + local counter. Still wrong → module shows "Not protected" with fix steps.
7. Reconcile missed DeviceActivity callbacks (⚑ PF-18): for each monitor, compare the `CallbackLedger` timestamp with when the schedule says a callback was due; if missed, apply the plan now and count a local `missedCallback`. **A single miss never alerts the partner.**
8. Only counts leave the device: the heartbeat's `shields_expected_count` / `shields_applied_count` (§6.3) and, after a failed repair, a `selfcheck_mismatch` tamper event with `mismatch_count` (never which targets).

### 5.4 Trusted clock (LV-8, SC-6)

| Situation | Rule |
|---|---|
| Anchor | `TimeReference` keeps one anchor `(time, uptime, bootID, isServerTime)`. `uptime` = Darwin `CLOCK_MONOTONIC` (keeps counting during sleep; `ProcessInfo.systemUptime` does **not** and must not be used); `bootID` = `kern.bootsessionuuid` |
| First launch | no anchor yet: the device clock is used and becomes the first anchor |
| Same boot | `trustedNow = anchor.time + (uptime − anchor.uptime)`. The wall clock is **ignored**: forward or back changes nothing and trusted time never freezes. `needsTimeConfirmation` is true when the device clock is > 2 min ahead |
| Online / confirmation | a trusted time — the backend's server time, or an HTTPS `Date` header from {{APP}}'s own endpoint (works without an account) — replaces the anchor in **both** directions (`recordServerTime`) |
| After a reboot, unconfirmed | only `uptime` seconds are known to have passed: `trustedNow = anchor.time + uptime`. Any forward wall-clock jump waits for confirmation, so a lock end, a matured weakening or a day reset is deferred until then (fail-safe: stricter, never looser) |
| Day boundaries | the stored day ends at a trusted instant fixed when it began (local midnight in that moment's time zone); a day opened by a rollover lasts ≥ 20 h; days skipped while the app did not run are filled in as days without events (SC-4, ST-1) |

The anchor lives in the snapshot so extensions use the same reference. This is the "exact mechanism" LV-8 asks for. *Proposed — owner to confirm.* Implementation: `UngoonCore/Rules/Time.swift`, regression tests in `ScheduleAndTimeTests` (forward-then-back, +30 days, reboot).

Related rule-engine guards (core review, 2026-12-03): `ChangePolicy.gate` rejects a change of module slot, checks a new lock period against trusted `now` (`LockPeriod.validateNew`) and an extension with `LockPeriod.extended`; `PendingChange` stores its `base` module and is dropped (not applied) when the module changed; `UnlockGrant` runs from the trusted apply time; decoded `LockPeriod` / `UnlockGrant` re-run their bounds checks.

### 5.5 How extensions call the engine

Each extension is a thin shell (< 150 lines target) around one engine call:

| Extension | Trigger | Engine call | Side effects it may do |
|---|---|---|---|
| ShieldConfiguration | iOS shows a shield for a token | map token → `ModuleID` (adapter lookup in encoded selections; strictest on overlap; `nil` if unknown) → `decide(.present(module, target), state, now)` | none (read-only; writes from this extension are reportedly dropped, **UNVERIFIED**). Returns icon (code-drawn, `.alwaysOriginal`), title, subtitle, primary "Close" and secondary `ShieldCopy.getHelp` on every level (⚑ PF-12); the subtitle may read `shield.subtitleState.<slot>` |
| ShieldAction | user taps a shield button (submenu cases are unused and answer `.close`) | `ShieldButtonPolicy.outcome(for:directOpenAvailable:)` (UngoonCore, pure) | primary → `.close`; secondary → write the hand-off record (v2, with id) synchronously, then `.openParentalControlsApp` (⚑ PF-10; minimum iOS 26.5). A token in no module still hands off with `slot = nil`. No notification, no shield lifting here (an on-shield pause is parked, Step 1b) |
| DeviceActivityMonitor | `intervalDidStart/End`, `eventDidReachThreshold`, warnings | record callback timestamp; `expectedShieldPlan(state, now)` | apply plan; on `intervalDidStart` for `ungoon.reshield.<slot>` re-apply that slot through `ShieldApplier`, clear `shield.session.<slot>`, record a heartbeat (G11); append journal; schedule a local notification (allowance warning SC-5, names the module only) |
| DeviceActivityReport | the app shows a report view | none (display only) | none; the data stays in Apple's sandbox |

Extensions never write the snapshot, never open a network connection and never hold the auth session.

---

## 6. Data model

### 6.1 On device (App Group + app sandbox)

| Item | Where | Format | Writer | Readers | Leaves device? |
|---|---|---|---|---|---|
| Snapshot (`DeviceState` base, schema version, sequence number) | App Group `state/v1/snapshot.json` | Codable JSON, atomic replace, target < 32 KB | app only | app + all extensions | **No** |
| Journals (opens, closes, cooldown starts, threshold hits, interval starts/ends, button presses) | App Group `journal/<process>.jsonl` | append-only, one file per process | that process only | app (folds and compacts), extensions (fold since snapshot seq) | **No** |
| Selections (`FamilyActivitySelection` per `TargetSetHandle`) | App Group `selections/<uuid>.plist` | `PropertyListEncoder` of the selection, opaque bytes | app (picker) | real adapter in app + extensions | **No**, not even hashed. In the normal iPhone / iCloud backup (corrected 2026-12-06: this row said `isExcludedFromBackup = true`, but the code never set it; Mac build-2 question 1 = option (c), **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: accepted, copy says "never sent to {{APP}}"; whether restored tokens still work on a new phone is **UNVERIFIED**, the "re-pick needed" path covers it) |
| `TargetRef` salt | App Group `selections/.salt` | 32 random bytes | app | adapter | **No** |
| Hand-offs `shield.handoffs` (**v2**, 2026-12-05) | App Group `UserDefaults` | list of records `{id: UUID, slot: ModuleSlot?, kind: .getHelp, target: Data?, createdAt}`; v1 records (no id) decode with a generated id; old kind values decode to `.getHelp` | ShieldAction ext | app (routes by `id`, ignores records > 10 min old) | **No**. `target` is the opaque token, App Group only: never in the snapshot or any `Outbound*` type |
| Open sessions `shield.session.<slot>` | App Group `UserDefaults` | `{until, target?: Data, kind}` per slot | app (`openSession`) | Monitor ext (clears at re-shield), app self-check (re-applies if expired) | **No** |
| Block-screen subtitle state `shield.subtitleState.<slot>` | App Group `UserDefaults` | small enum + values ("No opens left today" and "Today's minutes are used", each with the end of its local day; lock end; request time). Self-expiring: the extension shows a day-bound state past its day, or a passed lock end, as plain (it cannot rewrite the key) | app | ShieldConfiguration ext (read only) | **No** |
| Outbox (queued backend payloads with original timestamps, NFR-4) | App Group `outbox/` | allowlisted `Outbound*` types only | app; ShieldAction may enqueue an *intent* (e.g. "user wants to ask partner"), never a payload | app | Yes, **only allowlisted fields** (§7) |
| History (reasons LV-5, part of the private on-device journal (PRD PR-4), "why" notes SO-3, **why-media references** (`WhyMediaRef`: id, kind, scope, date, duration, caption; **no bytes, file URLs or photo-library identifiers**; Step 6), urge outcomes and feelings SO-2 (old 1–5 ratings still decode, never written since 2026-12-05), Custom labels MO-4, custom domains WB-4 (since Step 7 also copied into the Safari rule file, `blocker/` row below; never the backend), 90-day day log ST-6) | app sandbox `Application Support/ungoon-state.json` (not the App Group) | **one Codable JSON snapshot** (`DeviceSnapshot`), written `.atomic` + `.completeFileProtection`; an undecodable file is set aside as `ungoon-state.unreadable-<n>.json` (at most 3 copies). **Corrected 2026-12-05 (Step 6):** this row said "SwiftData store"; the app has never used SwiftData. In the normal iPhone backup (accepted 2026-12-06: picks, Custom labels and own sites are covered by the copy "never sent to {{APP}}", PRD PR-2) | app | app | **No** (PR-2) |
| Why media (photos and videos of SO-3, Step 6) | app sandbox `Application Support/WhyMedia/` (originals) + `WhyMedia/thumbs/` (thumbnails); **not** the App Group | stills: JPEG ≤ 2048 px, re-encoded without EXIF / GPS; videos: re-encoded ≤ 1280 px `.mov` (sizes **UNVERIFIED**, PF-34); files `<uuid>.<ext>`; each write `[.atomic, .completeFileProtection]`, both folders and every moved file `.complete`; **`isExcludedFromBackup = true`** on the folder and again after every write (decision 1 = a; Apple: advisory and can be reset, PF-34) | app (`FileWhyMediaStore`) | **app only** (no extension can ever read it: `.complete` plus not in the App Group) | **No**, not even counts or sizes (PR-2) |
| Safari blocker files `blocker/` (Step 7, build 5, 2026-12-09; [[09 Step 7 Safari blocker]], ADR-0003) | App Group `blocker/rules.json` + `blocker/meta.json` | `rules.json`: content-blocker JSON (shape A) **built on the device** from the bundled lists and the user's own sites (WB-4, up to 500), replaced atomically before each reload; `meta.json`: flags, list version, rules fingerprint. `completeUntilFirstUserAuthentication` (readable after first unlock); in the normal iPhone backup | app | SafariBlocker extension (`rules.json` only; bundled `fallback.json` when it is missing); app | **No**, never sent. Only the state enum `heartbeats.web_blocker_state` reaches the backend (§6.4) |
| Auth session (access + refresh token) | Keychain, app-only access group | Supabase session | app | app | to Supabase only |
| Bundled data (gambling domains: `gambling-domains.json` v1, 40 used, with a `checked` date; helplines: `helplines.json` v2 with a `checked` date, validated by UngoonCore `HelplineCatalog`; bundled, **never fetched**) | app bundle | JSON | release build | app → plan | **No** |

File protection: App Group files use `completeUntilFirstUserAuthentication` so the monitor extension can run while the phone is locked. SwiftData is **not** used anywhere (the app keeps one JSON snapshot; extensions must stay small, ⚑ PF-17, and multi-process store access is a known source of corruption). App-only private files (the snapshot, `WhyMedia/`) use `.complete`: unreadable shortly after the phone locks (about 10 s, **UNVERIFIED**), so a video playing while the phone locks may stop. Never move why media into the App Group to make it reachable by a widget or extension.

**Why media rules (Step 6).** The snapshot holds references only: media bytes never go into it (every save rewrites the whole file, and the set-aside recovery copies would multiply them). A launch **sweep** drops references without a file and deletes files without a reference, and runs **only after a successful `.loaded`** (never on `.unreadable` or `.damaged`, which would drop every reference). Media code uses **no required-reason APIs** (no file creation / modification dates, no free-space query; write errors are handled instead), so `PrivacyInfo.xcprivacy` is unchanged and the disputed reason codes (PF-34) are avoided; a CI grep guards `WhyMedia*.swift`. **Private-journal erase** (PRD PR-4): one `AppModel` function clears why text, module whys, why-media references and files (`WhyMediaStore.removeAll()`), Commit reasons and urge records, saves, and removes the set-aside copies; "Delete account" (T2) and "Erase notes and photos on this phone" (T7) both call it. **Privacy blur:** one shared view modifier, applied inside the root of every full-screen cover or sheet that can show private content (X1, X4, the media viewer) and on the root view, hides it whenever `scenePhase != .active`.

### 6.2 Concurrency across processes

- **Single writer per file.** The app is the only snapshot writer; each extension appends only to its own journal. No file locking is needed beyond atomic rename.
- **Fold rule.** `DeviceState = fold(snapshot, journals where event.seq > snapshot.seq)`. Readers ignore a partial last line.
- **Compaction.** On foreground the app folds all journals into a new snapshot (new `seq`), then truncates each journal by atomic rename. An extension that appended during compaction is caught on the next fold (events carry a per-process monotonic counter).
- **Schema versioning.** `state/v1/`; a migration writes `v2/` and leaves `v1/` until all processes read `v2`.

### 6.3 Backend tables (Supabase Postgres)

> [!info] Source of this section
> Regenerated on 2026-12-03 from the **built** migrations (`backend/supabase/migrations/20261203000100…000400`) and `api/openapi.yaml`; additions from later migrations up to `20261212000100_build8.sql` are noted inline. The column list is pinned, with types, in `backend/privacy-allowlist.json` and checked against the live schema by pgTAP test 13 (`supabase/tests/00_privacy_and_grants.test.sql`). Items designed but not built are in the **Planned** list at the end. If this table and the migrations disagree, the migrations are right and this section is stale.

All tables: `enable row level security` and `force row level security`. Enums are Postgres enums, so free values cannot slip in. `authenticated` has no direct DML on the state-machine tables; writes go through `SECURITY DEFINER` functions (§9).

```text
enums (built)
  module_kind        = social | gaming | gambling | porn | custom
  protection_level   = nudge | commit | lockdown                      (declared weakest → strongest, so `<` = weaker)
  partnership_status = pending | active | ended
  unlock_status      = pending | approved | denied | expired | cancelled
  unlock_reason_code = work | talking | other
  auth_status        = approved | denied | not_determined
  request_kind       = unlock | weakening
  weaken_change      = lower_level | disable_module | delete_module | remove_targets | raise_allowance | raise_open_cap
                       | narrow_schedule | shorten_pause | shorten_cooldown | web_filter_off | remove_custom_domain
                       -- unpairing is not a weakening (PA-5, decided 2026-12-04); a retired 12th value is still in
                       -- the Postgres type (enum values cannot be dropped) but CHECK constraints reject it
                       -- (migration 20261204000100); API, validate.ts and UngoonCore no longer list it
  partner_view       = per_module | overall      -- per_module (brief D6); overall = used without kind consent from R2-13 (PA-8, 2026-12-15)
  tamper_kind        = auth_revoked | heartbeat_missing | module_weakened | weakening_started | weakening_cancelled
                       | threshold_raised | selfcheck_mismatch | web_blocker_off
                       -- web_blocker_off since build 5 (20261209000100)
                       -- threshold_raised is dormant since 2026-12-05 (fixed 36 h); the value stays (no DROP VALUE)
  notification_type  = unlock_requested | unlock_approved | unlock_denied | unlock_expired | weakening_requested
                       | weakening_approved | weakening_denied | weakening_expired | partner_paired | partner_unpaired
                       | auth_revoked | heartbeat_missing | back_online | protection_restored | module_weakened
                       | weakening_started | weakening_cancelled | threshold_raised | sos | web_blocker_off | partner_back_requested
                       -- web_blocker_off build 5; partner_back_requested build 8 (20261212000100)
                       -- threshold_raised: dormant since 2026-12-05 (nothing writes it any more)
  web_blocker_state  = not_set_up | on | off | fault      -- build 5, heartbeats.web_blocker_state
  apns_environment   = sandbox | production
  squad_role         = owner | member

enums (planned, Squads slice K1; frozen 2026-12-13, [[11 Squads]] §5)
  notification_type += squad_member_joined | squad_rough_week | squad_cheer | squad_removed | squad_week_complete
                       -- added in an enum-only migration first (`alter type … add value if not exists`); permanent
  squad_week_mood    = good | mixed | rough      -- null = "Just checking in" or not shared
```

Module identity everywhere is `module_kind` + `module_slot`: slot **0** for the four presets, **1–3** for Custom modules (PRD MO-1, *Proposed*; CHECK on every table that has a slot). The Custom **label** never leaves the device (MO-4).

| Table | Columns (built) | Notes |
|---|---|---|
| `profiles` | `id uuid PK = auth.users.id`, `display_name text CHECK (1–30 chars after trim, single line)`, `heartbeat_threshold_hours smallint CHECK (= 36) DEFAULT 36` (fixed since 2026-12-05; no client grant), `threshold_prev_hours smallint NULL` and `threshold_raised_at timestamptz NULL` (dormant, always null), `discreet_notifications bool DEFAULT false`, `partner_view partner_view DEFAULT 'per_module'` (**R2-13: default `'overall'`**, existing rows reset to `'overall'`, PA-8 rule 2), `created_at`, `updated_at` | display name is the only user-typed text (PR-2; 30 chars = PRD ON-5). Since 2026-12-05 the threshold is a constant: the trigger `profiles_threshold_guard` and its function are dropped, `threshold_prev_*` are cleared and dormant, and `effective_threshold_hours()` returns 36 (same signature, so `watchdog_scan` and `partner_overview` compile unchanged) (TA-3) |
| `device_tokens` | `user_id`, `device_id uuid` (opaque per-install UUID), `apns_token text CHECK hex 64–200`, `apns_env apns_environment`, `updated_at`; PK `(user_id, device_id)` | owner + service role only, never the partner (§8.3) |
| `partnerships` | `id`, `requester_id` (protected user), `partner_id NULL` (until accepted), `status partnership_status`, `invite_code_sha256 text NULL CHECK hex 64`, `invite_expires_at NULL`, `mutual bool`, `created_at`, `accepted_at`, `ended_at`, `ended_by` | **one table for invites and pairings**: a `pending` row is the invite (hash of the 8-character code; the plain code is returned once and never stored). Unique: one pending and one active row per requester (PA-1, PA-6); mutual = two rows in opposite directions (PA-3); ≤ 5 users per partner checked in `accept_invite`. Since build 8 a `pending` row without a code hash can also be a PA-7 partner-back request (requester = the active partner, `partner_id` set, 7-day expiry, migration 20261212000100). |
| `invite_attempts` | `id bigint`, `user_id`, `attempted_at`, `succeeded bool` | PA-2 rate limit (10 failures / h, global brake). Server-internal, no client grant |
| `unlock_requests` | `id`, `requester_id`, `partner_id`, `partnership_id`, `request_kind request_kind`, `module_kind`, `module_slot`, `level protection_level` (current), `requested_minutes smallint IN (5,15,30,60) NULL`, `weaken_change weaken_change NULL`, `level_to protection_level NULL`, `reason_code unlock_reason_code NULL`, `status unlock_status`, `granted_minutes smallint IN (5,15,30,60) NULL`, `created_at`, `expires_at`, `responded_at` | UR-1…UR-6 **and** LV-11 "Ask partner" weakenings (`request_kind = 'weakening'`, `weaken_change`, `level_to` only for `lower_level`). Unique: one `pending` per `(requester_id, module_kind, module_slot)` (UR-4) |
| `heartbeats` | `user_id`, `device_id uuid`, `sent_at` (device clock, informational), `received_at` (server clock; the watchdog uses only this, SC-6), `auth_status auth_status`, `shields_expected_count smallint`, `shields_applied_count smallint` (TA-5 self-check, counts only), `enabled_nudge_count`, `enabled_commit_count`, `enabled_lockdown_count smallint`, `app_version text CHECK ~ '^[0-9]{1,4}(\.[0-9]{1,4}){0,3}( \([0-9]{1,8}\))?$'`; PK `(user_id, device_id)`, `web_blocker_state web_blocker_state NULL` (build 5, migration 20261209000200; null = app before build 5) | **one row per device, overwritten**; no history (data minimisation). The partner never reads it directly, only `partner_overview()` |
| `module_states` | `user_id`, `module_kind`, `module_slot`, `enabled bool`, `level protection_level`, `lock_until timestamptz NULL`, `updated_at`; PK `(user_id, module_kind, module_slot)` | PA-4 / ST-4. Owner writes under RLS; the partner reads only through `partner_modules()`, which returns aggregates without kinds or levels when `partner_view = 'overall'` |
| `streak_counts` | `user_id`, `module_kind`, `module_slot`, `current_streak int`, `best_streak int` (0–36600, best ≥ current), `as_of_date date`, `updated_at`; PK `(user_id, module_kind, module_slot)` | ST-3. When an active pairing ends, `end_partnership` deletes the **requester's** rows in the same transaction (R2-2, migration `20261213000100_streak_upload.sql`; ✅ recorded 2026-12-15, [[11 Squads]] D15) |
| `tamper_events` | `id`, `user_id`, `kind tamper_kind`, `module_kind NULL`, `module_slot NULL`, `weaken_change NULL`, `level_from NULL`, `level_to NULL`, `effective_at NULL` (24 h weakening apply time), `hours_from`, `hours_to NULL` (threshold raised), `mismatch_count smallint NULL` (self-check, count only), `detected_at` (device time for client events, server time otherwise), `received_at`, `resolved_at NULL` (episode end) | TA-1, TA-3, TA-4, TA-5, TA-7, LV-11. CHECKs tie every optional column to its kind; one **open** episode per user for `auth_revoked` / `heartbeat_missing`. Partner reads through `partner_tamper_events()` |
| `sos_pings` | `id`, `user_id`, `module_kind NULL` (opt-in, default null), `created_at` | SO-4; ≤ 1 per 10 min (*Proposed*) |
| `notification_outbox` | `id bigint`, `type notification_type`, `recipient_id`, `subject_id`, `module_owner_id`, `module_kind NULL`, `weaken_change NULL`, `level_from`, `level_to NULL`, `minutes smallint NULL`, `hours_from`, `hours_to NULL`, `request_id uuid NULL`, `event_id uuid NULL`, `created_at`, `claimed_at NULL`, `attempts smallint`, `sent_at NULL` | server-internal, no client grant. Written in the same transaction as the state change; drained by the Edge Functions and by the watchdog (retries). Push text is built from loc-keys + display name + these enums/numbers (PR-5) |
| `partner_notices` | `id uuid`, `recipient_id uuid → auth.users ON DELETE CASCADE`, `kind text CHECK IN ('partner_unpaired')`, `counterpart_name text CHECK (1–30 chars after trim, single line)`, `occurred_at`, `dismissed_at NULL`, `created_at` | PA-5 (✅ Decided 2026-12-04): one-time Home card M1-UnpairedCard for the person who did **not** unpair. Written only by `end_partnership` in the same transaction as the `partner_unpaired` push (one row, for the counterpart, never the caller; none for a withdrawn invite). `counterpart_name` is a snapshot of the unpairing person's display name, because the recipient loses read access to that profile at unpair. Recipient-only SELECT, no client DML; read via `list_partner_notices()`, dismissed via `dismiss_partner_notice(id)`. Migrations `20261204000200`, `20261204000300` |
| `squads` (stub built; **v1.0 schema planned, K1**) | built stub: `id`, `created_by`, `created_at`. **K1 (frozen 2026-12-13, [[11 Squads]] §5):** `created_by` becomes nullable `ON DELETE SET NULL` (today the cascade at `core_schema.sql:146` deletes the squad for everyone when its creator deletes their account); add `active_since date`, `streak_weeks smallint NOT NULL DEFAULT 0 CHECK (0–5300)`, `best_streak_weeks smallint` (≥ `streak_weeks`), `last_complete_week date` | SQ-1, SQ-4, SQ-7. No name or free text by design ("{owner}'s squad"). Squad streak updated in the same transaction as the answer (no streak cron); the reader shows 0 if `last_complete_week` is before the previous Monday |
| `squad_members` (stub built; **v1.0 schema planned, K1**) | built stub: `squad_id`, `user_id`, `role squad_role`, `share_struggling_signal bool DEFAULT false`, `joined_at`. **K1:** add `share_streak bool NOT NULL DEFAULT true`; unique index on `user_id` (one squad per user); partial unique index: one `owner` per squad; AFTER DELETE trigger promotes the earliest `joined_at` when the owner leaves and deletes an empty squad | SQ-4, SQ-8, SQ-10, SQ-13. `share_struggling_signal` = the K6 "Let my squad see my weekly answer" switch (opt-in, brief D6). The cap (members + open codes ≤ 8) is enforced in the definer functions under `pg_advisory_xact_lock(hashtext(squad_id::text))` |
| `squad_invites` (**planned, K1**) | `id`, `squad_id` (cascade), `created_by` (cascade), `code_sha256 text CHECK ~ '^[0-9a-f]{64}$' UNIQUE`, `expires_at`, `used_at NULL` | SQ-2. 24 h, single use, ≤ 3 open per squad; codes unique across `partnerships` and `squad_invites` |
| `squad_week_checkins` (**planned, K1**) | `user_id` (cascade), `squad_id` (cascade), `week_start date CHECK (extract(isodow from week_start) = 1)`, `mood squad_week_mood NULL`, `rough_pushed bool NOT NULL DEFAULT false`; PK `(user_id, week_start)` | SQ-6, SQ-8. **No timestamp.** `mood` is null unless the member's switch was on; turning the switch off nulls it for the current and previous week |
| `squad_stats` (**planned, K1**) | `user_id` PK (cascade), `overall_current int CHECK (0–36600)`, `overall_best int` (≥ current), `as_of date`, `updated_at` | SQ-16. **No module kind**: the highest current streak across all of the user's modules. Written by `publish_squad_stats`; deleted when the user leaves. `updated_at` is never shown to members |
| `squad_cheers` (**planned, K1**) | `squad_id` (cascade), `from_user` (cascade), `to_user` (cascade), `cheered_on date`, `pushed bool DEFAULT false`; PK `(from_user, to_user, cheered_on)`; CHECK `from_user <> to_user` | SQ-9. Day grain only |
| `squad_removals` (**planned, K1**) | `squad_id` (cascade), `user_id` (cascade), `removed_on date`; PK `(squad_id, user_id)` | SQ-11. 30-day rejoin bar |
| `user_blocks` (**planned, K1**) | `blocker_id` (cascade), `blocked_id` (cascade), `created_at`; PK `(blocker_id, blocked_id)`; CHECK they differ | SQ-12. Never exported to the blocked person |

**`notification_outbox` for squads (planned, K1):** a new typed column `week_count smallint CHECK (1–5300)`, null unless `type = 'squad_week_complete'` (`minutes` is checked 1–72 and cannot be reused; a jsonb payload would break PR-1). A CHECK makes `module_kind`, `weaken_change`, `level_from`, `level_to` and `minutes` null for every `squad_*` type. `squad_removed` uses `subject_id = module_owner_id = recipient`. For `squad_*` rows `created_at` is truncated to the day, and sent rows are deleted right after delivery, not kept 30 days.

Retention (*Proposed*): the watchdog's pass deletes `tamper_events` (closed episodes and one-off kinds), non-pending `unlock_requests` and `sos_pings` older than **90 days**; UR-6 counts for 7/30 days fit inside that. `partner_notices` (✅ Decided 2026-12-04, owner) are deleted **30 days** after `created_at`, dismissed or not, by their own daily `pg_cron` job `ungoon-partner-notices-retention` (03:17 UTC, `ungoon_private.prune_partner_notices()`). Account deletion (PR-4) cascades every row from `profiles.id` (`partner_notices` from `auth.users`). **Squads (planned, K1):** a new `ungoon_private.prune_squads()` on the same daily schedule (not inside `prune_partner_notices()`): Weekly check-ins with `week_start` before the current Monday − 14 days, cheers after 14 days, invites 1 day after expiry, removals after 30 days, sent `squad_*` outbox rows at once; blocks stay until unblock or account delete; `squad_stats` is deleted when the user leaves. Every user FK in the new squad tables is `ON DELETE CASCADE`.

> [!todo] Planned (designed, not built yet)
> - ~~**PR-4 `delete_account` / `export_my_data`** RPCs~~ — built and deployed 2026-12-10 as `delete_my_account` / `export_my_data` (§9). Sign in with Apple token revocation on delete: `revoke-apple` **deployed 2026-12-13**; the app side ships in build 10 (build 9 was skipped; no new key or secret needed: it reuses the APNs key; §8.1).
> - **UR-3 apply tracking** (`applied_at` / `apply_by` on `unlock_requests`, a `mark_applied` RPC); the 10-min apply window is enforced on device only (UngoonCore `UnlockGrant`).
> - **Generic rate-limit table** (`rate_limits`): not needed so far; limits are counted from `invite_attempts`, `unlock_requests`, `tamper_events` and `sos_pings` inside the definer functions.
> - **Squads** (v1.0, ✅ owner 2026-12-13; slices K1/K2 of [[10 Round 2 to release]] R2-11): the squad rows above, the enum migration, the outbox column, `prune_squads()` and the API in §9. Design: [[11 Squads]].

### 6.4 Privacy boundary (brief D7, PR-1): field-by-field proof

> [!important] Rule
> A column crosses the boundary only if its **type** makes app, site, domain, category or token identity impossible to store. Enums, booleans, bounded integers, timestamps, UUIDs of **people** or rows, and regex-constrained strings qualify. Free `text`, `jsonb`, `bytea`, arrays and xml do not, with the listed exceptions. This table covers **every built column**; the authoritative machine-checked list is `backend/privacy-allowlist.json`.

| Table.column | Type | Why it cannot carry app/site identity |
|---|---|---|
| `*.id`, `*.user_id`, `requester_id`, `partner_id`, `partnership_id`, `ended_by`, `created_by`, `squad_id`, `recipient_id`, `subject_id`, `module_owner_id`, `request_id`, `event_id` | uuid / bigint | identities of **people** who signed up or paired, or of rows; no app data |
| `*_at`, `created_at`, `updated_at`, `as_of_date`, `invite_expires_at`, `lock_until`, `effective_at` | timestamptz / date | time only (see metadata note below) |
| `profiles.display_name` | text, 1–30 chars, single line | **Exception 1.** User-chosen name, needed for pushes. A user could type an app name; that is their own disclosure, not app telemetry. Never filled by code. Since Squads (v1.0, 2026-12-13) it is also shown to up to 7 squad members, only through `squad_overview()` (never through a `profiles` policy) |
| `partner_notices.counterpart_name` | text, 1–30 chars, single line | **Exception 1a.** A copy of Exception 1 (the unpairing person's own display name at that moment), copied by `end_partnership`, never by a client; readable only by the recipient, deleted after 30 days |
| `partner_notices.kind` | text, CHECK IN (`partner_unpaired`) | closed value set (one value); no module, level, app or site |
| `profiles.heartbeat_threshold_hours`, `threshold_prev_hours`, `discreet_notifications`, `partner_view` | smallint = 36 (constant since 2026-12-05; `threshold_prev_hours` dormant, null) / bool / enum | closed value sets |
| `device_tokens.device_id`, `heartbeats.device_id` | uuid | random per-install UUID made by {{APP}}; not a hardware ID, says nothing about other apps |
| `device_tokens.apns_token` | text, hex 64–200 | **Exception 2.** APNs routing token issued by Apple for {{APP}} itself; reveals nothing about other apps |
| `device_tokens.apns_env` | enum | |
| `partnerships.invite_code_sha256` | text, hex 64 | **Exception 3.** Hash of a random server-generated code; no user input |
| `partnerships.status`, `mutual` | enum / bool | state |
| `invite_attempts.succeeded` | bool | state |
| `module_kind` (in `unlock_requests`, `module_states`, `streak_counts`, `tamper_events`, `sos_pings`, `notification_outbox`) | enum | one of 5 vice categories the brief shares by design ("unlock Gaming"); never an app or a category **token**. Sensitive (reveals e.g. a gambling problem): readable only by the user and, **with the user's consent (PA-8, from R2-13)**, the **active** partner; pushes say "a module" when `discreet_notifications` is on or `partner_view = 'overall'` |
| `module_slot` (same tables) | smallint, 0 or 1–3 | position only; the Custom **label** stays on device (MO-4) |
| `level`, `level_from`, `level_to` | enum | state |
| `module_states.enabled` | bool | state |
| `unlock_requests.request_kind`, `status`, `reason_code` | enum | preset code only; typed reasons stay on device (LV-5, PR-2) |
| `unlock_requests.requested_minutes`, `granted_minutes` | smallint in {5,15,30,60} | duration |
| `weaken_change` (in `unlock_requests`, `tamper_events`, `notification_outbox`) | enum | the **kind** of change, e.g. `remove_targets` says that targets were removed, never which |
| `heartbeats.auth_status` | enum | state |
| `heartbeats.web_blocker_state` | enum `not_set_up` / `on` / `off` / `fault`, nullable (null = app version before build 5) | state of the Safari content blocker only (Step 7, migration `20261209000200`); it cannot name a list, a web address, a count or a kind of content. pgTAP exempts exactly this name with this type from the "web" name check |
| `heartbeats.shields_expected_count`, `shields_applied_count` | smallint 0–1000 | TA-5 counts of the user's own shield entries (how many tokens are expected vs applied), never which ones |
| `heartbeats.enabled_nudge_count`, `enabled_commit_count`, `enabled_lockdown_count` | smallint 0–50 | counts |
| `heartbeats.app_version` | text, regex `1.2.3 (456)` | **Exception 4.** {{APP}}'s own version, not another app's; digits, dots and a build number only |
| `streak_counts.current_streak`, `best_streak` | int | counts |
| `tamper_events.kind`, `hours_from`, `hours_to`, `mismatch_count` | enum / smallint in set / smallint 1–1000 | state change kinds and counts. Kind `web_blocker_off` (build 5) = Safari's switch for the list was turned off: kind and times only, CHECK constraints refuse a module, level or count on it |
| `notification_outbox.type`, `minutes`, `hours_from`, `hours_to`, `attempts` | enum / bounded smallint | delivery bookkeeping (type `web_blocker_off` since build 5; its push names no list or site) |
| `squad_members.role`, `share_struggling_signal`, `share_streak` (planned) | enum / bool | state |
| `squads.active_since`, `last_complete_week` (planned) | date | week boundaries only |
| `squads.streak_weeks`, `best_streak_weeks` (planned) | smallint 0–5300 | counts of weeks |
| `squad_invites.code_sha256` (planned) | text, hex 64 | **Exception 3a.** Same as Exception 3: hash of a random server-generated squad code |
| `squad_invites.expires_at`, `used_at` (planned) | timestamptz | time only |
| `squad_week_checkins.week_start` (planned) | date, always a Monday | ISO week only, no time of day |
| `squad_week_checkins.mood` (planned) | enum `good` / `mixed` / `rough`, nullable | a wellbeing state, stored **only** with the member's consent and nulled when it is withdrawn; never a module, app or site. Declared on the privacy label (PR-6) |
| `squad_week_checkins.rough_pushed`, `squad_cheers.pushed` (planned) | bool | delivery bookkeeping |
| `squad_stats.overall_current`, `overall_best` (planned) | int 0–36600 | counts, **kind-free** (no `module_kind` column) |
| `squad_stats.as_of`, `squad_cheers.cheered_on`, `squad_removals.removed_on` (planned) | date | day only |
| `user_blocks.blocker_id`, `blocked_id` (planned) | uuid | identities of people |
| `notification_outbox.week_count` (planned) | smallint 1–5300 | a week count, only for `squad_week_complete` |

**Never sent (enforced by type and test):** `ApplicationToken`, `ActivityCategoryToken`, `WebDomainToken`, `FamilyActivitySelection`, `TargetRef`, `TargetSetHandle`, bundle IDs of other apps, domains (bundled or custom), Custom labels, reasons, "why" notes, **why photos and videos, their thumbnails, captions and metadata, and anything derived from them (count, size, duration, a "has media" flag)** (Step 6, 2026-12-05; `PayloadPrivacyTests` and the allowlist test assert no outbound key matches media, photo, video, why, caption or thumb; no outbound payload has a `Data` or `URL` field), urge ratings and urge outcomes / feelings (SO-2), help origin (where Get help was opened from), helpline taps (no event exists for opening help, tapping a helpline or answering X3; added 2026-12-05), any module kind, level or protection state in a **squad** table or squad push (added 2026-12-13), schedules, allowance minutes, per-target open counts, usage minutes, screenshots, browsing data.

**Enforcement, in five layers:**
1. **Types (UngoonCore).** Outbound payloads are dedicated structs in `Sources/UngoonCore/Privacy/Payloads.swift` whose fields are only enums, integers and dates. No `[String: Any]`, no `Data`, no free `String` except `displayName` and the validated client version. `PayloadPrivacyTests` encodes every payload and asserts the key set equals `OutboundPayloadKeys.allowlist`.
2. **Schema (Postgres).** Enums, `CHECK` constraints, no `json`/`jsonb`/`bytea`/`xml`/array columns (pgTAP test 2), the exact text-column allowlist (test 3), and **every column with its type** equal to `backend/privacy-allowlist.json` (test 13); `ungoon_private` holds no tables (test 14).
3. **CI.** `scripts/check-privacy-allowlist.sh` (run by `scripts/verify.sh`) fails if the JSON and the pgTAP list differ, so a new column needs both edits plus a row here. The `privacy-guard` hook blocks identity-carrying names (`bundle_id`, `app_name`, `web_domain`, … and camelCase `appName`, `bundleIdentifier`, `webDomain`) at edit time under `backend/`, `api/`, `UngoonCore/…/Privacy/` and `App/Sources/Services/`, and warns on weaker ones (`url`, `domain`, `host`, `category`).
4. **API.** Every Edge Function rejects unknown request fields (`400 invalid_input`); push payloads use only loc-keys, the display name and numbers.
5. **Logs.** Edge Functions log through `_shared/log.ts` (event type, status, enum-like values only; never bodies, names, ids or tokens). Supabase still records client IP addresses at its edge; that is personal data (not app identity) and goes into the privacy policy (PR-6).

**App Store privacy label (Step 6).** Why media is processed only on the device, so the label needs **no** "Photos or Videos" entry: "Data that is processed only on device is not 'collected' and does not need to be disclosed" ([App privacy details](https://developer.apple.com/app-store/app-privacy-details/), verified (accessed 2026-12-05)).

**Metadata note.** Timestamps of unlock requests and "hard moment" messages (internally SOS pings) reveal *when* someone struggled with a vice category. That is in scope of what the brief shares (requests, states, timestamps) and the user sees it in onboarding. **Squads (planned, 2026-12-13)** keep time coarser on purpose: check-ins by week, cheers and removals by day, `squad_*` outbox rows day-truncated and deleted on delivery, and cheer, rough-week and week-complete pushes sent in one daily 18:00 Europe/Zurich digest, so **no stored row and no push** carries the time of day someone answered. **The squad screen is live** (✅ owner 2026-12-15): `squad_overview()` returns the current state on every call, so a member who opens K1 before and after a friend's answer learns it happened in between. That is accepted; the docs and the privacy policy must not claim otherwise. Request times in Supabase's edge logs (layer 5) are outside the schema and are named in the privacy policy ([[11 Squads]] §6 item 4).

---

## 7. Key flows

### 7.1 Unlock request (UR-1 … UR-3)

```mermaid
sequenceDiagram
  autonumber
  actor U as User
  participant SA as ShieldAction ext
  participant AG as App Group
  participant App as User's app
  participant Core as UngoonCore
  participant EF as Edge Functions
  participant DB as Postgres
  participant APNs
  participant P as Partner's app
  participant DAM as Monitor ext

  U->>SA: taps Get help on a Lockdown shield
  SA->>Core: ShieldButtonPolicy.outcome(secondary)
  Core-->>SA: openApp
  SA->>AG: write hand-off record (id, module slot)
  SA-->>U: openParentalControlsApp (minimum iOS 26.5)
  U->>App: X1 Get help, Ask partner (Step 2D), picks 15 min + preset reason
  App->>Core: unlockAllowed(module, history, now)
  Core-->>App: allowed
  App->>EF: POST unlock-request (kind, module kind and slot, minutes, reason code)
  EF->>DB: check limits, cancel old pending, insert pending row + outbox row
  EF->>APNs: drain outbox to partner tokens (name, module kind, minutes)
  APNs-->>P: notification with Approve, Deny, Approve for
  P->>EF: POST unlock-respond (approve 15) after device authentication
  EF->>DB: set approved, granted_minutes, responded_at + outbox row
  EF->>APNs: drain outbox to requester (result)
  APNs-->>App: approved (or Realtime row change)
  App->>DB: GET own request row (RLS), verify status approved
  App->>Core: apply approval, compute expiry from server time
  App->>App: adapter.apply(plan with unlock), start monitor unlock-id ending at expiry
  Note over App: apply tracking (mark_applied) is Planned, §6.3
  Note over DAM: at expiry
  DAM->>Core: expectedShieldPlan(state, now)
  DAM->>DAM: re-apply shield, record callback time
  Note over App: on next foreground the self-check re-applies if the callback was missed
```

Rules: the push is a **hint**; the app always re-reads the row before lifting (UR-3). The approval window starts when it is applied but must be applied within 10 min of the decision, so the open time ends at `applied_at + granted_minutes`, and an approval not applied by `responded_at + 10 min` expires unused (UngoonCore `UnlockGrant`; server-side apply tracking is Planned, §6.3). Partner actions use `UNNotificationActionOptions.authenticationRequired`, so a locked phone on a table cannot approve. A Lockdown weakening (LV-11) uses the same table with `request_kind = 'weakening'` and a `weaken_change`; approval applies the change and the app reports `module_weakened`.

Built so far (build 8): the push opens P6, where the partner answers; notification action buttons are not built yet (§8.3).

### 7.2 Tamper watchdog, revocation and the push outbox (TA-1 … TA-3)

**Durable outbox.** Every database function that must tell someone (pairing, unpairing, request created / answered / expired, revocation, restore, back online, silence, weakening, threshold raise, SOS) inserts one `notification_outbox` row per recipient **in the same transaction** as the state change. Recipients are the partners active **when the event happened** (`accepted_at <= detected_at`), so a later partner is never pushed about an earlier pairing's events. The Edge Function that made the call drains rows caused by its caller right away (`claim_notifications(subject)` → APNs → `finish_notifications`); the watchdog drains everything left. A claim is a 5-minute lease taken with `FOR UPDATE SKIP LOCKED`, so two drainers never send the same row; failed sends are released and retried (≤ 10 attempts, ≤ 7 days). Consequence: calling a database function directly through `/rest/v1/rpc/…` (bypassing the Edge Function) still alerts the partner within one watchdog run.

```mermaid
sequenceDiagram
  autonumber
  participant App as User's app
  participant HB as heartbeat fn
  participant DB as Postgres
  participant Cron as pg_cron every 15 min
  participant WD as tamper-watchdog fn
  participant P as Partner's app

  App->>App: launch, foreground, or BGAppRefreshTask
  App->>HB: POST heartbeat (auth_status, app_version, counts per level, shield counts)
  HB->>DB: record_heartbeat (upsert per device, read previous auth_status)
  alt previous approved and now not approved
    DB->>DB: insert tamper_event auth_revoked + outbox rows
  else open heartbeat_missing episode
    DB->>DB: resolve it; withdraw an unsent alert, else queue back_online
  else open auth_revoked episode and approved again
    DB->>DB: resolve it; queue protection_restored if the partner was or will be told
  end
  HB->>DB: claim_notifications(caller)
  HB-->>P: APNs pushes
  HB->>DB: finish_notifications(sent, retry)

  Cron->>WD: invoke with vault cron secret
  WD->>DB: watchdog_scan: expire requests, open heartbeat_missing for users silent past 36 h whose newest heartbeat has ≥ 1 enabled module (or none since pairing), retention
  WD->>DB: claim_notifications(all), lease 5 min
  WD-->>P: APNs pushes
  WD->>DB: finish_notifications(sent, retry)
```

Not built yet: the server-side pre-alert background push at *threshold − 6 h* (§7.3) and the APNs `410` hint.

### 7.3 Heartbeat threshold (brief D6; fixed 36 h ✅ 2026-12-05)

| Item | Design |
|---|---|
| Threshold | **36 h, fixed** (brief D6, PRD TA-3; ✅ Decided 2026-12-05, owner, replacing the 24 / 36 / 48 / 72 h choice of 2026-12-03): one expected daily check-in plus 12 h grace. No setting in the app; the partner sees it as information ("You're alerted if there's no check-in for 36 h"; hidden while the friend has no module on, decision 3a) |
| Server enforcement | migration `20261205000100_fixed_heartbeat_threshold.sql` (deployed to the hosted project 2026-12-10, owner-approved): every profile set to 36, `threshold_prev_hours` / `threshold_raised_at` cleared; CHECK replaced with `= 36` (default stays 36); `authenticated` loses insert/update on `profiles` and is re-granted **insert** (`id`, `display_name`, `discreet_notifications`, `partner_view`) and **update** (`display_name`, `discreet_notifications`, `partner_view`) only — `id` stays in the insert grant because the app creates its own profile row (closes the PostgREST path to 72 h that `20261203000200_rls.sql:75-77` opened); trigger `profiles_threshold_guard` and its function dropped; `effective_threshold_hours()` returns 36 with the same signature; enum value `threshold_raised` stays **dormant** (Postgres has no `DROP VALUE`, verified: https://www.postgresql.org/docs/current/sql-altertype.html, accessed 2026-12-05) |
| No alert before protection | **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)** (decision 3a): `watchdog_scan()` skips a user whose **newest** heartbeat reports 0 enabled modules (`enabled_nudge_count + enabled_commit_count + enabled_lockdown_count = 0`). A user who never sent a heartbeat after pairing is still alerted at 36 h. Weakening events (TA-4) still fire when modules are turned off; a pgTAP test checks both |
| Heartbeat sources | app launch; foreground (≤ 1 per 15 min); `BGAppRefreshTask` `ch.phish.ungoon.heartbeat` (TA-3b: requested after each foreground with `earliestBeginDate` ≈ now + 8 h; Info.plist `UIBackgroundModes` `[fetch]` and `BGTaskSchedulerPermittedIdentifiers`; Apple guarantees only "won't begin sooner", verified, https://developer.apple.com/documentation/backgroundtasks/bgtaskrequest/earliestbegindate, accessed 2026-12-05; suppressed by Low Power Mode, force-quit or Background App Refresh off, **UNVERIFIED**); response to the watchdog's background push (not built). Supporters (no partner of their own) send none |
| Pre-alert, device side (**built in Step 2**, TA-3a) | `App/Sources/Model/CheckInReminder.swift`: after each successful heartbeat the app **replaces** one pending local notification `ungoon.checkin-reminder` at *last heartbeat + 30 h* (= 36 h − 6 h): "Open {{APP}} so {partner} knows you're okay." No app or module name (D7). Only when paired and notifications are allowed; cancelled on unpair. Deleting the app removes its pending notifications, so a deleted app cannot remind anyone. TestFlight debug row: "Check-in reminder after 2 min" |
| Pre-alert, server side | not built: at *36 h − 6 h* the watchdog would send one background push to the user's device; silent pushes are throttled by iOS, so this lowers false alarms but proves nothing |
| Alert | one per silence episode, worded as *possible* ("may have been removed"), never certain; "back online" clears it |
| APNs `410 Unregistered` | logged and shown to the partner as extra context only; its timing after an uninstall is **UNVERIFIED**, so it never triggers an alert by itself |
| Streaks | silence alone does not reset streaks (ST-5) |
| Server-side revocation | derived from `auth_status` in heartbeats, so revocation is caught even when the on-device publisher is silent (⚑ PF-05/06) |
| Expected false-alarm cases | phone off or flat for > 36 h, no network abroad, user ignores the +30 h reminder (or notifications are off) and background refresh does not run. Copy never promises timing |
| Agent-only test hook | a service-role SQL snippet moves one test user's newest heartbeat to 37 h ago and calls `watchdog_scan()`; local stack only, never shipped in the app |

### 7.4 Weakening at Lockdown with a 24 h delay (LV-11)

The pending change sits in the snapshot with `applyAt = trustedNow + 24 h`; `weakening_started` goes to the backend (partner told at start), the app or monitor applies it when `trustedNow ≥ applyAt`, then `module_weakened` is sent. The trusted clock (§5.4) stops a clock change from skipping the delay.

---

## 8. Security

### 8.1 Auth

- **Sign in with Apple** (native `ASAuthorizationAppleIDProvider` → Supabase `signInWithIdToken` with a hashed nonce: a fresh 32-byte nonce per attempt, SHA-256 hex to Apple, raw value to Supabase). **Build 6 (2026-12-10): native only.** The hosted Apple provider lists Client ID `ch.phish.ungoon` and has **no** secret key and no Services ID, so there is no 6-monthly key rotation (Supabase auth-apple docs, accessed 2026-12-10). Display name comes from P2; Apple's `fullName` is only a prefill. Cancelling the Apple sheet returns silently.
- **Email: off in the live build** (build 6, ✅ Decided 2026-12-10, owner: Sign in with Apple only). Supabase's built-in mailer is rate-limited and for testing only, and a magic link needs a domain {{APP}} does not own yet. The local stack still uses the 6-digit email OTP for tests. Revisit together with Android (no native Sign in with Apple).
- Account only when pairing (ON-4, ON-5). Access token 1 h, rotating refresh token, stored in the Keychain with an app-only access group; extensions never see it.
- The app talks to Supabase only with the public anon (publishable) key from Info.plist (`UngoonSupabaseURL`, `UngoonSupabaseAnonKey`); RLS is the protection. A `sb_secret_…` / service-role key is refused at launch. The live service sits behind the `PartnerTransport` seam and is switched on only by the `UNGOON_LIVE_BACKEND` flag in the device spec; the Simulator build stays on `FakePartnerService`.
- Account deletion (PR-4) is the caller-only RPC `delete_my_account` (build 6, deployed 2026-12-10): it ends open pairings through the PA-5 path (partner gets the M1-UnpairedCard notice), then deletes the `auth.users` row (cascade). Not yet proven on the hosted project: the `auth.users` delete (two-phone test step 11).
- **Sign in with Apple token revocation on delete** (guideline 5.1.1(v), App Store blocker; TestFlight does not need it). **Deployed 2026-12-13 (`revoke-apple` v1); the app side ships in TestFlight build 10 (build 9 was skipped). It needs no new key or secret: it reuses the APNs key `2M6C6FQQCG`** (`docs/APPLE-ACCOUNT-DAY.md` step 8.2). How it works:
  1. In T2, after "Delete everything", the app shows the Apple sheet once more. This gives a fresh one-time authorization code (Apple: single use, valid 5 minutes). If the user cancels the sheet, **nothing is deleted** and T2-DeleteConfirm is shown again.
  2. The app sends the code to the Edge Function `revoke-apple` (caller's JWT). The function checks that the caller signed up with Apple (their own identities, read with a user-scoped client; it holds no service-role key), makes a short-lived client secret (ES256, 5 minutes) from the Apple key, swaps the code for tokens at Apple (`/auth/token`), checks that the returned ID token belongs to the caller's Apple ID and to `ch.phish.ungoon`, and then revokes the refresh token (`/auth/revoke`). If the Apple ID does not match, it revokes nothing (403).
  3. Then the app ends open pairings, calls `delete_my_account` and signs out, as before.
- **Revocation never blocks deletion.** If `revoke-apple` fails (offline, Apple error, or the key is not set yet: `503 not_configured`), the account is deleted anyway, and T2-Deleted adds one line telling the user how to remove {{APP}} from Sign in with Apple in iPhone Settings themselves. The function logs a fixed code only (`revoke_apple.failed` + `code`, or `revoke_apple.done` + `kind`), never the code, a token, the Apple ID or the user id. Nothing Apple-related is stored on the server.
- Function secrets: **no new secret is needed.** `revoke-apple` reuses the APNs secrets already on the hosted project (`APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_PRIVATE_KEY`, and `APNS_TOPIC` = `ch.phish.ungoon` as the client ID; `_shared/apple.ts` `appleConfigFromEnv`). `APPLE_SIWA_KEY_ID`, `APPLE_SIWA_PRIVATE_KEY`, `APPLE_TEAM_ID` and `APPLE_CLIENT_ID` are only optional overrides. The only open check: is **Sign in with Apple** ticked on key `2M6C6FQQCG`? If not, Apple answers `invalid_client`, the function logs `exchange_rejected` and deletion still works; the fix is a key with Sign in with Apple ticked, set as the `APPLE_SIWA_*` overrides by the NUC with the owner's OK. Local email test accounts are not Apple users: the app skips the sheet and the function for them.

### 8.2 RLS model

Helpers (security definer, `search_path = ''`): `ungoon_private.is_active_partner_of(user)` and `ungoon_private.active_partnership_since(user)` (the current pairing's `accepted_at`).

**Partners never read module data straight from the tables.** They call definer functions that check the active pairing, start at its `accepted_at` (a new partner never sees an earlier pairing's history) and honour `partner_view`. v1 always uses `per_module` (brief D6: the partner sees each module's level); `overall` (aggregates only, no module kinds, change kinds or levels) stays in the schema; the app does not offer it yet. **From R2-13 (PA-8, ✅ owner 2026-12-15)** it applies until the user consents to showing module kinds. The functions: `partner_overview()`, `partner_modules(user)`, `partner_tamper_events(user, limit)`, `unlock_request_counts(user)`.

> [!note] Closed in R2-13 (migration `20261215000200_partner_view_consent.sql`, built on `nuc/build10`, **deployed to the hosted project 2026-12-15** with all nine functions)
> Before it, open requests showed the module kind to the partner whatever `partner_view` said. The migration:
> - sets every profile to `overall`, makes it the default, and masks everything unless the value is `per_module` (`ungoon_private.shows_kinds()`);
> - lets the partner read pending `unlock_requests` rows directly only under `per_module`. `partner_requests()` returns the open requests in both views, with `module_kind`, `module_slot`, `level`, `weaken_change` and `level_to` null under `overall`;
> - masks the same fields in the `unlock-respond` reply;
> - tells `web_blocker_off` as a neutral `module_weakened` under `overall`, with `resolved_at` null and no `protection_restored` push (a real weakening has neither);
> - resets the requester to `overall` in `end_partnership`;
> - makes `partner_modules()` ignore rows from before the current pairing;
> - adds `my_partner_sharing()`: the caller's own view and the kinds a partner could read in this pairing (nothing new is stored).
>
> The server knows only the current view, not which kinds were agreed; the app enforces that (PA-8 rules 1, 3, 4). A view that is not stored yet is flagged in the app's heartbeat context file, so the Safari list state is not sent meanwhile. Deploy order: migration, at once every function that bundles `_shared`, then the app build.

| Table | own | partner | writes |
|---|---|---|---|
| `profiles` | read, insert (`id`, `display_name`, `discreet_notifications`, `partner_view`), update (`display_name`, `discreet_notifications`, `partner_view`) only; since 2026-12-05 there is **no** grant on `heartbeat_threshold_hours`, so a change fails with 42501) | read active counterpart | direct; the threshold is the constant 36 (§7.3); dormant `threshold_prev_*` columns have no grant |
| `partnerships` | rows where you are requester | active rows where you are partner | `pairing` function only |
| `invite_attempts`, `notification_outbox` | none | none | definer functions; service role drains the outbox |
| `partner_notices` | read own (recipient; also after the pairing ended) | none | `end_partnership` inserts; `dismiss_partner_notice` sets `dismissed_at`; cron deletes after 30 days |
| `module_states`, `streak_counts` | read, insert, update, delete | — (via `partner_modules()`) | `module_states`: `publish_module_states` RPC (build 8; a direct upsert fails on the column grants); `streak_counts`: direct |
| `unlock_requests` | all own | **pending** requests addressed to you, current pairing (from R2-13 only with `partner_view = 'per_module'`; otherwise through `partner_requests()`, without kind or level) | `unlock-request` / `unlock-respond` only |
| `heartbeats` | own | — (last check-in via `partner_overview()`) | `heartbeat` only |
| `tamper_events` | own | — (via `partner_tamper_events()`) | `tamper-report`, heartbeat, watchdog |
| `sos_pings` | own | — (`partner_overview().last_sos_at` + push) | `sos` only |
| `device_tokens` | read own rows only | — | **RPCs only** since build 6 (2026-12-10): `register_device_token`, `unregister_device_token`, `claim_device`; direct writes revoked |
| `squads`, `squad_members` | **none** (planned, K1: the direct `grant select` at `rls.sql:82` is revoked; the policies and `is_squad_member` stay as defence in depth) | — | definer functions only; members read through `squad_overview()` (live: current rows on every call, ✅ 2026-12-15) |
| `squad_invites`, `squad_week_checkins`, `squad_stats`, `squad_cheers`, `squad_removals`, `user_blocks` (planned) | none | none | definer functions only (the `squad` Edge Function's RPCs and `publish_squad_stats`); display names reach other members only through `squad_overview()`. **Never** add a `profiles` policy based on `is_squad_member` (`profiles` also holds `partner_view`, `discreet_notifications` and the threshold) |

Ending a pairing removes access at once because every partner check requires `status = 'active'` (PA-5 RLS test). Either side may end it at any time and at every level (✅ Decided 2026-12-04, no LV-11 gate); the other side gets the tamper-style `partner_unpaired` push (thread `partner`, category `TAMPER_ALERT`, name only). `anon` has no grants on any table. Partners therefore have no Realtime feed of tamper events; they get a push and refetch.

### 8.3 Push token handling

- Registered after the just-in-time permission (ON-7) and only when signed in; one row per app install (`device_id` = a stable install UUID); token as lowercase hex; `apns_env` = sandbox for debug builds, production otherwise (TestFlight uses production APNs).
- **Written only through RPCs** (build 6, 2026-12-10): `register_device_token` (also removes rows of *other* accounts with the same install or token: one install / one token belongs to one account), `unregister_device_token` (sign-out, unpair to none) and `claim_device` (after every sign-in, so a previous account on this phone stops getting pushes here even if it signed out offline). `authenticated` has no direct write privilege on the table any more; SELECT of own rows stays.
- Never returned to other users; the shared push sender reads tokens with the service role.
- `410 Unregistered` / `400 BadDeviceToken` → the token row is deleted (service role); sign-out deletes the device's row via `unregister_device_token`.
- Push taps route by `type` / `request_id`: partner's unlock request → P6, `unlock_approved` / `denied` → S9, tamper kinds → P7. No Approve / Deny buttons on the notification itself yet. **Squads (planned, K2):** every `squad_*` push opens K1 (`squad_removed` → K1-Removed); APNs category `SQUAD`, no actions; keys `push.squad_member_joined`, `push.squad_rough_week` (+ `.discreet`, unnamed, when the subject has discreet notifications on), `push.squad_cheer`, `push.squad_removed`, `push.squad_week_complete` (en + de; built without `kindKey`).
- APNs auth key (`.p8`), key ID and team ID live only in Supabase secrets (NFR-10). The owner created them (`docs/APPLE-ACCOUNT-DAY.md` step 7) and they are set as function secrets on the hosted project (checked 2026-12-10, §9); without them (local stack) the push sender's **log driver** records the would-be payload in the local database for tests.
- APNs topic = the app bundle ID `ch.phish.ungoon` (final, brief D1).
- Lock-screen wording uses `loc-key` + `loc-args` so text is localised on the device; payload fields: `type`, `request_id` or `event_id`, `display_name`, `module_kind` (omitted when `discreet_notifications`). Nothing else (PR-5).
- `discreet_notifications` is written by the app (`PATCH /rest/v1/profiles`) right after the account is created (ON-5, before the first pairing), on every T4 change, and once per launch while signed in (retried on the next foreground if offline). `push-sender` treats a missing profile as discreet.

### 8.4 Rate limits (server authoritative, mirrored in UngoonCore for UI)

| Action | Limit (Proposed) | Where |
|---|---|---|
| Unlock and weakening requests | 1 pending per module, 6 per rolling 24 h, ≥ 10 min apart **between unlock requests only** (✅ owner 2026-12-12; weakening requests have no gap), 30 min expiry | `create_request` + partial unique index |
| Invite accept | verified accounts only (confirmed email / Apple, not anonymous); 10 failures per account per hour → 1 h lock, serialised with an advisory lock; global brake: 300 failures per hour across all accounts; one generic error for expired/used/unknown | `accept_invite` + `invite_attempts` |
| Invite create | a new invite revokes older ones; 24 h, single use | `create_invite` |
| "Hard moment" message (internally SOS ping) | 1 per 10 min | `send_sos` |
| Squad invite / join (planned, K1) | ≤ 3 open codes per squad, members + open codes ≤ 8, 24 h, single use; joins share the PA-2 brakes (`invite_attempts`: 10 failures per account per hour, 300 overall); one generic `invalid_code` for expired / used / full / removed < 30 days / blocked | `squad_invite_create`, `squad_join` |
| Squad cheer (planned, K1) | 1 per sender → recipient per day, 20 per squad per day | `squad_cheer` |
| Weekly check-in (planned, K1) | one row per user per ISO week; accepted only for the current ISO week ±1 day against `now()` | `squad_checkin` |
| Tamper events from device | offline-queued events up to 30 days old; second open `auth_revoked` is deduped | `report_tamper_event` |
| Tamper alerts | one per episode; partner pushes durable via the outbox (§7.2) | database functions |
| Auth (OTP, sign-in) | Supabase Auth built-in limits; hosted Auth must keep email confirmation on | Auth config |

Edge Functions verify the user JWT (`verify_jwt = true`) except `tamper-watchdog` (vault-held cron secret header, called only by `pg_net`).

> [!warning] Local stack ports
> The Supabase CLI publishes 54321/54322 on all interfaces and Docker bypasses UFW; run the stack only while working (`scripts/verify.sh` stops a stack it started), or apply `backend/scripts/lan-guard.sh` (owner decision).

---

## 9. Backend surface (maps to `api/openapi.yaml`)

Built and deployed on the hosted project `ungoon` (first deploy 2026-12-04; later deploys 2026-12-10 and 2026-12-12 for build 8, and 2026-12-13 for `revoke-apple` alone: 13 migrations, 8 Edge Functions, §8.1); the local stack is for tests. Edge Functions validate the body, call one `SECURITY DEFINER` function under the caller's JWT, then drain `notification_outbox` to APNs; the same functions are reachable as `/rest/v1/rpc/…`, and because notifications are queued in the same transaction, a direct RPC call still notifies.

| Endpoint | Caller | Purpose | DB function |
|---|---|---|---|
| `POST /functions/v1/pairing` (`action`: `create_invite` / `lookup` / `accept` / `end` / `request_back` / `respond_back` / `cancel_back`) | app | PA-1 invite (8-char code, 24 h), PA-2 lookup (build 6, P4-Confirm names the inviter; same failure budget as accept, writes nothing else) and accept (rate-limited, verified accounts only), PA-3 mutual, PA-5 unpair, PA-6 limits, PA-7 partner-back request (build 8, 7-day expiry, push `partner_back_requested`) | `create_invite`, `lookup_invite`, `accept_invite`, `end_partnership`, `request_partner_back`, `respond_partner_back`, `cancel_partner_back` |
| `POST /functions/v1/unlock-request` | requester app | UR-1 unlock request or LV-11 "Ask partner" weakening request; UR-4 limits (1 pending per module, ≥ 10 min since the last unlock request (unlock only, 2026-12-12), ≤ 6 per rolling 24 h) | `create_unlock_request`, `create_weakening_request` |
| `POST /functions/v1/unlock-respond` | partner app | UR-2 approve / deny / approve for N min | `respond_unlock_request` |
| `POST /functions/v1/heartbeat` | app | TA-2 check-in (one row per device); ends silence / revocation episodes; returns server time (SC-6) | `record_heartbeat` |
| `POST /functions/v1/tamper-report` | app | TA-1 revocation, TA-4 / LV-11 weakening events, TA-5 self-check mismatch count | `report_tamper_event` |
| `POST /functions/v1/sos` | app | SO-4 one-tap ping (optional module kind) | `send_sos` |
| `POST /functions/v1/revoke-apple` | app (Apple users) | PR-4 Sign in with Apple token revocation during T2 "Delete account" (§8.1): body `authorization_code` only; 200 `revoked`, 409 not an Apple user, 403 other Apple ID, 502 Apple failed, 503 key not set. **Deployed 2026-12-13** | none (calls Apple; no database access) |
| `POST /functions/v1/tamper-watchdog` | `pg_cron` via `pg_net`, every 15 min (cron secret) | TA-3 silence alerts, UR-4 expiry, outbox retries, 90-day retention | `watchdog_scan`, `claim_notifications`, `finish_notifications` (service role only) |
| `POST /rest/v1/rpc/list_partner_notices`, `/rpc/dismiss_partner_notice` | app (whoever did not unpair) | PA-5 M1-UnpairedCard: undismissed notices newest first (`id`, `kind`, `counterpart_name`, `occurred_at`); "Got it" (own rows only, idempotent, else `UG_NOT_FOUND`) | `list_partner_notices`, `dismiss_partner_notice` |
| `GET/POST/PATCH /rest/v1/profiles` | app | own profile: display name, discreet notifications, partner view; `heartbeat_threshold_hours` is **read-only, always 36** (no column grant since 2026-12-05) | RLS + column grants |
| `GET /rest/v1/device_tokens`; `POST /rest/v1/rpc/register_device_token`, `/rpc/unregister_device_token`, `/rpc/claim_device` | app | own APNs tokens (ON-7, O7-Partner); writes only via the RPCs (build 6) | RLS + definer functions |
| `POST /rest/v1/rpc/withdraw_request` | requester app | UR-2 / UR-4 S9-Waiting "Withdraw", LV-11 M2-RequestSent "Withdraw request" (build 6): cancels the caller's own pending request | `withdraw_request` |
| `POST /rest/v1/rpc/export_my_data`, `/rpc/delete_my_account` | app | PR-4 T2 "Export my data" / "Delete account" (build 6): caller only; export excludes the APNs token, invite hash and auth secrets | definer functions |
| `GET /rest/v1/partnerships`, `/unlock_requests`, `/tamper_events` | both apps | read own / counterpart rows (RLS; no direct writes) | RLS |
| `GET /rest/v1/module_states`, `/streak_counts`; `POST /rest/v1/rpc/publish_module_states` | app | own module states via `publish_module_states` (build 8: replaces the caller's full set; kind, slot, enabled, level, lock_until only; direct upsert deprecated) and closed-day streaks (PA-4, ST-3) | RLS + definer function |
| `POST /rest/v1/rpc/request_partner_back`, `/rpc/respond_partner_back`, `/rpc/cancel_partner_back`, `/rpc/pending_partner_back` | both apps | PA-7 partner-back request and its list (build 8) | same names |
| `POST /rest/v1/rpc/my_partner_sharing` (R2-13) | protected user's app | PA-8: own `partner_view` and the kinds the partner could read; own data only | definer function |
| `POST /rest/v1/rpc/partner_requests` (R2-13) | partner app | UR-2 / LV-11 / PA-8: open requests, module fields null without consent | definer function |
| `POST /rest/v1/rpc/partner_overview`, `partner_modules`, `partner_tamper_events`, `unlock_request_counts` | partner app | PA-4 / ST-4 / UR-6 views: last check-in, authorisation state, per-module or overall states, recent alerts, 7/30-day counts; `partner_overview.sos_count_30d` (build 6, P5 "hard moments" count, SO-4) | definer functions |
| Realtime `postgres_changes` on `unlock_requests`, `tamper_events` | both apps in foreground | **not built yet**: no table is in the Realtime publication; the app polls while waiting (`UnlockStatusStore`, 5 s) and refreshes on push | — |

> [!todo] Planned (not in `api/openapi.yaml` yet)
> - ~~`delete_account` / `export_my_data` (PR-4)~~ — built and deployed 2026-12-10 as `delete_my_account` / `export_my_data` (see table). `revoke-apple` (Sign in with Apple token revocation on delete, App Store blocker): **deployed 2026-12-13 and in `api/openapi.yaml` (see table)**: no new key or secret needed (it reuses the APNs key); left: the Sign in with Apple checkbox on key `2M6C6FQQCG`, build 9 with the app side and RT-18 (§8.1).
> - `mark_applied` for UR-3 apply tracking (§6.3 Planned).
> - **Squads (v1.0, planned, slices K1/K2; names frozen 2026-12-13, [[11 Squads]] §7):** `POST /functions/v1/squad` (`action`: `create` / `invite` / `join` / `leave` / `remove` / `checkin` / `set_sharing` / `cheer` / `block` / `unblock`; cloned from `pairing`, unknown fields rejected, enum-only logs) calling `squad_create()`, `squad_invite_create()`, `squad_join(p_hash)`, `squad_leave()`, `squad_remove_member(p_user)`, `squad_checkin(p_week_start, p_mood)`, `squad_set_sharing(p_share_streak, p_signal)`, `squad_cheer(p_user)`, `user_block(p_user)`, `user_unblock(p_user)`; reader `POST /rest/v1/rpc/squad_overview` (definer, `stable`, pinned columns; non-members `UG_NOT_FOUND`); `POST /rest/v1/rpc/publish_squad_stats` (`p_current`, `p_best`, `p_as_of`; refuses non-members); `lookup_invite` gains `kind: partner | squad`; the 18:00 Europe/Zurich digest job (`ungoon_private.squad_queue_digest()`, heartbeat-cron pattern); `export_my_data` and `delete_my_account` extended (SQ-15).
> - ~~Real APNs sending~~ **Live:** `_shared/apns.ts` sends for real on the hosted project (function secrets `APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_TOPIC`, `APNS_PRIVATE_KEY` set; checked 2026-12-10). Without them it logs `push.skipped` / `apns_not_configured` (local stack).

---

## 10. Reliability risks and mitigations

| ID | Risk | Source | Mitigation |
|---|---|---|---|
| R-1 | One Settings toggle revokes authorisation and drops every shield; the status publisher often stays silent | ⚑ PF-05, PF-06 | request + read status on every launch/foreground; heartbeat carries `auth_state`; server derives revocation; Fake simulates silent revocation |
| R-2 | DeviceActivity callbacks dropped or late (Apple-acknowledged FB13884981, FB13556935) | ⚑ PF-18 | callback ledger, reconcile on foreground / BG refresh, plan is re-applied idempotently; never alert the partner on one miss; Fake has drop and delay modes |
| R-3 | Tokens voided, expired or rotated (FB14111223) | ⚑ PF-09 | handles not tokens in the core; unknown-token generic shield; 26.5+ `TokenExpiryMessage` → `refresh`; "Re-pick apps" flow (MO-7); counts drop to 0 → self-check flags it. **Backlog B1 (specified 2026-12-05):** the app (only writer of the selection, R-8) observes `TokenExpiryMessage` while running, calls `ManagedSettingsStore.refresh(_:)` (per token type; `static func refresh(_ tokens: inout [ApplicationToken]) throws`, iOS 26.5, verified in Apple's documentation JSON, accessed 2026-12-05) for that module's tokens, saves the refreshed selection and re-applies through `ShieldApplier`; a throw → `M1-NeedsRepick` "Re-pick needed". TestFlight Debug list "Token expiries": counts and dates only. The Monitor ext does not refresh (single writer). What the message carries is **UNVERIFIED**. **Built 2026-12-05, compiled on the Mac in the Round 1 build (`docs/log/2026-12-05-mac-round1.md`):** the real adapter observes the message by its `Notification.Name` (the Mac tested the typed `messages(of:for:)` observer and kept the name-based one; whether the message fires on a phone is **UNVERIFIED**); fallback: `AppModel` runs the same refresh once a day on a foreground; open weakenings (pending change, "Ask partner" request) are re-based onto the refreshed tokens |
| R-4 | Monitor extension ~6 MB memory | ⚑ PF-17 | no network, no SwiftData, small snapshot (< 32 KB), streaming journal fold, optional `UngoonRules` split; memory check in the device test plan |
| R-5 | `DeviceActivitySchedule` rejects short intervals (`intervalTooShort`, verified API); the **15-min** minimum is **UNVERIFIED** (forum 783153); re-calling `startMonitoring` on a live name reportedly breaks `intervalDidStart` (**UNVERIFIED**) | field reports; PF-18 | re-shield schedule `ungoon.reshield.<slot>` is one-off, **starts when the open ends**, ≥ 15 min long; `stopMonitoring` before `startMonitoring`; `intervalDidStart` re-applies (G11); safety net: self-check on every foreground. Step 1 device check 4 measures the delay (PF-18) |
| R-6 | `BGAppRefreshTask` is not guaranteed | iOS behaviour | fixed 36 h threshold; device reminder at last heartbeat + 30 h (TA-3a, built in Step 2); best-effort background heartbeat (TA-3b); no alert while the newest heartbeat reports 0 modules; "possible" wording; server pre-alert push not built |
| R-7 | Clock or time-zone tricks | SC-6 | trusted clock (§5.4) |
| R-8 | App Group write races between processes | design | single writer per file, atomic rename, sequence numbers |
| R-9 | Merge semantics between stores ("most restrictive wins") for web policies | ⚑ PF-08, PF-13 | single `ungoon.web` store |
| R-10 | Some system apps cannot be shielded (Phone, Settings, Messages, Safari app, Find My …) | ⚑ PF-11 | the picker shows them but the UI explains they cannot be blocked; Safari pages are still covered by the web filter; copy never says "tamper-proof" (⚑ PF-04) |
| R-11 | Shield UI cannot take text or show a live countdown; shield text can be stale until iOS asks again (**UNVERIFIED**, forum 716340 / 766643) | ⚑ PF-12 | block screens show only "Close" + "Get help"; waits, reasons and unlock UI are in the app (X1, S6, S10), where the numbers the user relies on live; on-shield `.defer` pause parked (Step 1b) |
| R-12 | Backend down or partner unreachable | NFR-2, UR-5 | blocking is local; requests expire, no auto-approve; Get help and the 24 h path remain |
| R-13 | Supabase free tier pauses idle projects (**UNVERIFIED**; the hosted project is on the free tier since 2026-12-04, check before real users) | D8 | a paused backend means no unlocks; budget for a paid plan or keep-alive before real users (owner decision) |
| R-14 | *Changed 2026-12-09:* the large list now ships in build 5 through an on-device Safari content blocker, no server ([[09 Step 7 Safari blocker]], PRD WB-6, PF-41, PF-42); this risk applies only to the deferred URL filter for other browsers and apps. Post-v1 URL-filter lists need Apple's URL filter **plus a private PIR server** and Apple's relay onboarding; hosting it is a new D8 decision, and Apple's sample server "should not be run in production" | ⚑ PF-16 | nothing in v1; a costed proposal (hosting, onboarding steps) goes to the owner only when WB-6 is planned. Until then: adult filter + 40 + 10 + picker tokens, honest copy ("Catches most adult sites, not all.") Since 2026-12-13 the URL filter is **lane U** of [[10 Round 2 to release]] and ships as **1.1**, never on the v1.0 path |

The self-check (§5.3) is the general safety net for R-1 to R-5. Release gate NFR-7: no release if "Protection repaired" appears on more than 5 % of beta launches without a known cause.

---

## 11. Testing strategy

| Layer | Host | Tool | What |
|---|---|---|---|
| Design tokens | NUC (Linux) + CI (Linux job) | `swift test` | contrast of every declared Hearth pair × 4 appearances and of every shield pair (Hearth, B, C) (NFR-8, NFR-14); contrast maths against known values (white on #0088FF ≈ 3.52, white on #007AFF ≈ 4.02, black on white = 21); no `level.*` in the red hue band, `status.fault` in it, `brand.accent` ≠ `status.fault`; the glyph specs have 1 / 2 / 3 filled dots; `ShieldStyle` gives the same surface and mark for every level; missing / `"A"` / unknown debug value → Hearth, `"off"` → Plain (Step 5, 2026-12-06) |
| UngoonCore rules | NUC (Linux) + CI (Linux job) | `swift test` (Swift Testing) | every PRD rule marked UngoonCore (NFR-5): cooldown indices 0–8, lock period bounds and no-shorten, weakening classification, ST-2 per level, midnight crossing windows, UTC−10…UTC+14 day closing, trusted-clock jumps, token cap 50/40, plan + self-check against Fake fault modes |
| Privacy | NUC (Linux) + CI (Linux job) | `swift test` | encode every `Outbound*` payload, assert key set = allowlist, no token data (PR-1) |
| Schema + RLS | NUC | `supabase test db` (pgTAP) | each policy in §8.2 for owner / partner / stranger / ex-partner / anon; unique indexes (one pending, one partner); retention; deletion cascade |
| Privacy allowlist | NUC, CI | `scripts/check-privacy-allowlist.sh` | migrations vs `privacy-allowlist.json` |
| Edge Functions | NUC | `deno test` | limits, supersede, expiry, revocation derivation, watchdog thresholds with a fake clock, push payload shape via the log driver |
| Contract | NUC | `redocly lint api/openapi.yaml` | spec valid; functions match it |
| App | GitHub Actions macOS runner (`ci.yml`, manual input `ios`, Xcode 27.2; the MacBook is broken since about 2026-12-10) | `xcodebuild test` in the Simulator with `FakeScreenTimeAdapter` | onboarding, modules, levels UI, partner flows with `FakePartnerService` (the Simulator build has no live backend, §8.1) |
| Real Screen Time | iPhone, Phase 1 only | manual device plan in `docs/log/` | shields appear within 1 s, re-shield within 1 min (SC-1, UR-3), interval minimum (R-5), extension memory (R-4), revocation detection (R-1), unshieldable apps (R-10) |

`scripts/verify.sh` runs whatever the current host can run.

---

## 12. Hosting and environments

| Stage | Backend | Push | Who decides |
|---|---|---|---|
| Phase 0 (done) | Supabase CLI local stack (`supabase start`, Docker) on the NUC; ports bound to `127.0.0.1` only (verify, since Docker bypasses UFW); reach it from the Mac over an SSH tunnel; dumps and exports under `/mnt/data/ungoon/` | log driver | ✅ CLAUDE.md |
| **Phase 1 (now, Apple account active 2026-12-03)** | **hosted Supabase project `ungoon`** (EU `eu-west-1`, free tier; created 2026-12-04, owner-approved deploys, latest 2026-12-12 for build 8); TestFlight builds use it from build 6 on; the local CLI stack stays for tests | APNs production (TestFlight), keys set on the hosted project 2026-12-10 | owner |
| Friends beta | the same hosted project (approved under brief D8); paid plan if the free tier pauses (R-13) | APNs production | **owner decides the plan (A8, R-13)** |
| Later | self-hosted Supabase is possible (portable schema), but never on the homelab for the live service (NFR-2) | — | owner |

Nothing in this document creates a hosted account, links a project or deploys a function.

---

## 13. Platform facts that changed the design

| Fact | Change |
|---|---|
| PF-01 Personal Team cannot use Family Controls | all Phase 0 builds use the Fake adapter; real adapter behind `UNGOON_FAMILY_CONTROLS` (§4) |
| PF-02 entitlement per bundle ID (superseded 2026-12-03: account-level grant) | 5 final IDs (brief D1), ≤ 4 extensions; capability "Family Controls (Distribution)" enabled on each App ID (§2.1) |
| PF-04 no uninstall protection | partner + heartbeat is the deterrent; no "tamper-proof" wording (§7.2, R-10) |
| PF-05/06 silent revocation | request + read on every launch; server derives revocation from heartbeats (AR-6) |
| PF-07 50 tokens per type | global cap validated in UngoonCore and Fake (§5.2) |
| PF-08 50 named stores | one store per module + web + guard; partner unlocks are built on `openSession` (`.partnerGrant`); `isActive` (26.5+) remains an option, not used today (§4.4) |
| PF-09 perishable tokens | handles, unknown-token shield, re-pick flow (§4.1, R-3) |
| PF-10 open app from shield on 26.5+ | `.openParentalControlsApp` only; minimum iOS 26.5, no notification fallback (§4.5, §5.5; 2026-12-05) |
| PF-11 unshieldable system apps | UI explanation, web filter covers Safari pages (R-10) |
| PF-12 fixed shield template (submenus since iOS 26.4) | "Close" + "Get help" on every block screen, no submenu; reason, waits and unlock UI in the app (AR-10) |
| PF-33 shield rendering undocumented | code-drawn `.alwaysOriginal` mark, fixed (non-dynamic) colours, an opaque Mist surface the same for every level (fallback: dark Cocoa surface if it glares, only `shield.*` values change); every choice is checked on a device; TestFlight debug switch Hearth / B / C / Plain (AR-13; Step 5, 2026-12-06) |
| PF-13 string domains only in `webContent` | single web store, 40 gambling + 10 own sites, bundled `gambling-domains.json` (§4.4); device coverage of the adult filter recorded by Step 4 check 2 |
| PF-14/15/16 no network filter | no content-filter or DNS-proxy extension in v1; `NEURLFilter` is a post-v1 spike (AR-11, R-14, PRD WB-6) |
| PF-32 local VPN (packet tunnel) | facts recorded 2026-12-05 (TN3120, Guideline 5.4, one-VPN-at-a-time); **v1: no** (owner, 2026-12-13; A10); the Step 4 build adds no Network Extension |
| PF-17 ~6 MB extension memory | no network or SwiftData in extensions, small snapshot (AR-4) |
| PF-18 unreliable callbacks | callback ledger + reconcile, no partner alert on one miss (§5.3) |
| D9(b) list cannot ship on iOS | ESBK/Gespa lists (4,102 + 1,041 ≈ 5,100 domains, counted 2026-12-05, PF-28) are not applied in v1; curated 40 (licensed Swiss casinos → Swisslos / Loterie Romande → largest foreign brands) + adult filter + picker tokens. Brief D9(b) revised on 2026-12-03 and 2026-12-05 |
| PF-34 why-media pipeline | `PhotosPicker` without a `photoLibrary` argument (no permission, no `NSPhotoLibrary*` key); video copied **inside** the `FileRepresentation` importing closure; offline iCloud originals → a visible "still in iCloud" error; `WhyMedia/` app-only, `.complete`, excluded from backup (advisory, re-set after every write); no required-reason APIs (§6.1; Step 6, 2026-12-05) |
| PF-30 helpline | bundled `helplines.json` v2 (SOS Spielsucht, 143, 147, SafeZone.ch, separate emergency 144 / 112; `checked` date, release fails if older than 90 days), shown for every module; opened as `tel:` / https from the device only; no backend involvement, never fetched (Step 3, 2026-12-05) |
| PF-31 one sec evidence | Nudge keeps a real dismiss choice, not just a message |

---

## 14. Open questions for the owner

| # | Question | Proposed default |
|---|---|---|
| A1 | ~~Minimum iOS 26.0 or 26.5?~~ | **26.5** — **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)** (§4.5) |
| A2 | ~~Keep the DeviceActivityReport extension (5th entitlement request)?~~ | ✅ Decided 2026-12-03: yes, it is one of the 5 IDs in brief D1 |
| A3 | `supabase-swift` in the app target, or a hand-written client? | Recommendation: `supabase-swift` for Auth + Realtime, app target only. Built in build 6 (no owner decision recorded): `supabase-swift` 2.55.8 for Auth + Keychain session only, app target of the device spec only; partner calls are plain Foundation (`LivePartnerService`); no Realtime yet |
| A4 | Heartbeat threshold default and pre-alert design | ✅ Threshold **fixed at 36 h**, no setting (owner, 2026-12-05; was 24/36/48/72 h on 2026-12-03). Device pre-alert at +30 h: **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)** (TA-3a, §7.3); server pre-alert push not built |
| A5 | Retention for requests, events and pings | 90 days |
| A6 | Max Custom modules | 3 (PRD MO-1; UngoonCore `RuleConstants.maxCustomModules`; DB slot 1–3) |
| A7 | ~~Gambling domain list size vs custom domains~~ | 40 + 10 within the 50 cap — **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)** (Step 4) |
| A8 | Hosted region and plan when the beta starts | Region: hosted project `ungoon` created 2026-12-04 in EU `eu-west-1`, free tier. **Open:** paid plan if idle pausing applies (R-13) |
| A9 | ~~Raising the heartbeat threshold counts as weakening?~~ | **Moot** (2026-12-05): the threshold cannot be changed; `threshold_raised` is dormant |
| A10 | ~~Local VPN (`NEPacketTunnelProvider` DNS / SNI filter) in v1? The owner asked for it.~~ **✅ Decided 2026-12-13 (owner): no local VPN in v1; Apple URL filter later** (owner question 4.1 in [[07 Improvement Round 1]]) | No, as the plan recommended (PF-32: TN3120, Guideline 5.4 organization-only, switched off by any other VPN). Apple's URL filter = lane U in [[10 Round 2 to release]] (ships 1.1) |
| A11 | ~~Visual direction A / B / C / mix (brief D11)?~~ **✅ Decided 2026-12-06 (owner): A "Hearth"** | Built in Step 5 (AR-13); block screen = light Mist with a Sage "Close" (orchestrator, owner may overturn) |

---

*Wikilinks:* [[00 Product Brief]] · [[02 Competitor Analysis]] · [[04 PRD]] · [[05 User Flows]] · [[06 Wireframes]] · [[research/platform-facts]]
