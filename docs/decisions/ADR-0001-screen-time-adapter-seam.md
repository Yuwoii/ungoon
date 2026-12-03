# ADR-0001: Screen Time behind a `ScreenTimeAdapter` seam, real code behind `UNGOON_FAMILY_CONTROLS`

- **Status:** Proposed (owner to confirm)
- **Date:** 2026-12-03
- **Deciders:** owner (phish); drafted by the scaffolding agent
- **Context docs:** `docs/specs/00 Product Brief.md` D4, D5, D7, F1–F5, F8, §3 risks 1–3; skill `screen-time-adapter`

## Context
The blocking core of Ungoon uses Apple's Screen Time frameworks (FamilyControls, ManagedSettings,
ManagedSettingsUI, DeviceActivity) plus three app extensions. On 2026-12-03 the owner has **no Apple Developer
Program membership** (brief D4). The Family Controls capability is expected to need a paid team (UNVERIFIED), shields
do not work in the Simulator, and App Store/TestFlight builds need Apple's distribution entitlement for the app and
every extension. Meanwhile most of v1 (onboarding, modules and levels, partner, SOS, streaks, backend) does not
depend on Screen Time and should be built now. The brief also warns that the Screen Time APIs fail silently and that
tokens rotate (§3 risk 2), so the app needs a self-check anyway.

## Decision
1. All Screen Time access goes through `protocol ScreenTimeAdapter: Sendable` in `UngoonCore`, phrased in Ungoon
   terms (authorisation status + changes, per-module selection IDs and counts, apply/lift shields per level, web
   filters, schedules, applied-shield self-check). No Apple types cross the seam.
2. `FakeScreenTimeAdapter` (in `UngoonCore`) is the default: Simulator, previews, `AppTests`, `UngoonCoreTests`, CI.
   It can simulate denial, revocation and silently missing shields.
3. `FamilyControlsScreenTimeAdapter` and the `FamilyActivityPicker` wrapper live in the app target, wholly inside
   `#if UNGOON_FAMILY_CONTROLS`.
4. Two XcodeGen specs: `apps/ios/project.yml` (Phase 0: no entitlements, no extensions, no flag) and
   `apps/ios/project.screentime.yml` (includes the first; adds the flag, Family Controls + App Group entitlements and
   the ShieldConfiguration / ShieldAction / DeviceActivityMonitor extensions). A hook keeps the first one clean.
5. Screen Time tokens and selections never leave the device (brief D7); only module IDs, levels, states, counts and
   timestamps cross the seam to the network layer.

## Consequences
- + The whole app shell and the rules are buildable, testable and reviewable before the account exists; Phase 1 is
  "flip the spec", not a refactor.
- + The self-check (expected vs applied shields) and tamper detection are designed in from the start and testable
  with the fake.
- − The real adapter and extensions cannot be compiled on the NUC or verified in the Simulator; they get device
  checks only in Phase 1. Two specs must stay in step (bundle IDs, deployment target).
- − Identifiers (`ch.phish.ungoon…`, `group.ch.phish.ungoon`) must stay identical in both specs and the
  entitlement files. (Update 2026-12-03: the account exists and brief D1 made the prefix final, so no rename is
  needed.)

## Alternatives considered
- **Build the extensions into `project.yml` now:** breaks Simulator/CI builds without a team; rejected.
- **Wait for the account:** blocks most v1 work for an unknown entitlement wait; rejected.
- **Runtime feature flag instead of a compile flag:** would still link FamilyControls and need the entitlement to
  sign; rejected.
