---
name: screen-time-adapter
description: The ScreenTimeAdapter seam (ADR-0001) — how every FamilyControls / ManagedSettings / DeviceActivity touchpoint is hidden behind a protocol, the FakeScreenTimeAdapter for Simulator and tests, the real adapter behind the UNGOON_FAMILY_CONTROLS build flag, the two XcodeGen specs, and the privacy rule for tokens. Use whenever code touches authorisation, shields, app/category/web selection, schedules or the extensions.
---
# Screen Time adapter seam

**Why:** Screen Time shields do not work in the Simulator, and the Family Controls capability can only be signed
by a paid team. The account is active since 2026-12-03 (brief D4, `PHASE: 1`), so device builds are possible, but
everything else (onboarding, modules, levels, partner, SOS, streaks, backend) must stay buildable and testable in
the Simulator and on Linux without it.

## The seam
- `protocol ScreenTimeAdapter: Sendable` lives in `UngoonCore` (Foundation only). It speaks in Ungoon terms, never
  in Apple types:
  - authorisation: `authorizationStatus`, `requestAuthorization()` (`.individual`), a stream of status changes
    (revocation feeds tamper alerts, F8);
  - selection: per module an opaque `SelectionID` + `selectionCount` (for the 50-token warning, F2, verified PF-07) —
    the real `FamilyActivitySelection` is stored on-device by the real adapter, keyed by that ID;
  - shields: `apply(moduleID:level:)`, `lift(moduleID:until:)` (unlock request, F7), `appliedShields()` for the
    launch self-check (risk 2);
  - web: adult filter on/off, gambling domain list on/off (F4);
  - schedules: `startMonitoring(schedule:)` / `stopMonitoring` (F5).
- `FakeScreenTimeAdapter` (in `UngoonCore`) is an in-memory actor with scriptable states (authorised / denied /
  revoked, shield applied / silently missing) for previews, `AppTests`, `UngoonCoreTests` and the Simulator.
- `FamilyControlsScreenTimeAdapter` lives in `apps/ios/App/Sources/ScreenTime/`; the **whole file** is wrapped in
  `#if UNGOON_FAMILY_CONTROLS … #endif`, so it imports FamilyControls / ManagedSettings / DeviceActivity only when
  the flag is set. The app picks the adapter at the root:
  ```swift
  #if UNGOON_FAMILY_CONTROLS
  let screenTime: any ScreenTimeAdapter = FamilyControlsScreenTimeAdapter()
  #else
  let screenTime: any ScreenTimeAdapter = FakeScreenTimeAdapter()
  #endif
  ```
- The `FamilyActivityPicker` view is wrapped the same way (`FamilyActivityPickerHost.swift`); without the flag (Simulator) a fake picker returns a count only.

## The two XcodeGen specs
| Spec | Use | Flag | Extensions | Entitlements |
|---|---|---|---|---|
| `apps/ios/project.yml` | Simulator, CI (every phase) | — | none | none |
| `apps/ios/project.screentime.yml` (`include: project.yml`) | Phase 1, real device, paid team | `UNGOON_FAMILY_CONTROLS` | ShieldConfiguration, ShieldAction, DeviceActivityMonitor, SafariBlocker (App Group only, ADR-0003) | `com.apple.developer.family-controls` + App Group (final IDs, brief D1) |

Generate: `xcodegen generate` vs `xcodegen generate --spec project.screentime.yml` (both write `Ungoon.xcodeproj`).
The `repo-guard` hook keeps the entitlement and the flag out of `project.yml` in every phase.

## Extensions (`apps/ios/Extensions/<Name>/`, shared code in `Extensions/Shared/`)
- **ShieldConfiguration** — the shield UI per level (Nudge pause, Commit cooldown text, Lockdown).
- **ShieldAction** — button handling (Open anyway / Close, cooldown, "Ask partner" → writes a request into the App
  Group for the app to send).
- **DeviceActivityMonitor** — schedules, allowances, interval events, heartbeat into the App Group.
- **SafariBlocker** — Safari content blocker (Step 7, build 5); App Group only, no Family Controls; its seam is described in ADR-0003 (status Proposed).
Extensions talk to the app only via the App Group container; they never make network calls with app identity.

## Privacy (brief D7)
`ApplicationToken`, `ActivityCategoryToken`, `WebDomainToken` and selections **never leave the device** — not to
Supabase, not in push payloads, not in logs, not hashed. The backend sees module IDs, levels, states, counts and
timestamps only. `privacy-reviewer` checks this.

## Testing
Business rules against `FakeScreenTimeAdapter` in `UngoonCoreTests` (Linux + Mac). Real-adapter behaviour can only
be verified on a device in Phase 1; record those checks as open items in `docs/log/`.
