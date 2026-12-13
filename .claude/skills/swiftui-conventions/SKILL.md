---
name: swiftui-conventions
description: Ungoon's SwiftUI architecture and style rules — module layout, @Observable stores, injected clients (incl. ScreenTimeAdapter), state variants and previews, accessibility, strings, concurrency, testing. Use whenever writing or reviewing Swift in apps/ios.
---
# SwiftUI conventions (Proposed — owner to confirm)

**Layout**
- `apps/ios/App/Sources/` — app entry, root navigation, dependency container (`AppEnvironment`).
- `apps/ios/App/Sources/Features/<Area>/…` — one folder per area (today: Onboarding, Modules, Partner, Unlock, Help, Settings); file names carry the feature / screen ID (`F9UrgeTimerView.swift`).
- `apps/ios/App/Sources/ScreenTime/` — `FamilyControlsScreenTimeAdapter` (whole file inside
  `#if UNGOON_FAMILY_CONTROLS`). The protocol + fake live in `UngoonCore` (skill `screen-time-adapter`).
- `apps/ios/Extensions/<Name>/` — ShieldConfiguration, ShieldAction, DeviceActivityMonitor, SafariBlocker (+ `Shared/`); only built by
  `project.screentime.yml`.
- `Packages/UngoonCore` — pure rules + API models (Linux-testable).

**State**
- One `@Observable @MainActor final class <Feature>Store` per screen; views read it, call intents, never do I/O.
- Every state variant (loading, error, denied authorisation, shield active, partner pending …) is an enum case of
  the store's state and has a `#Preview`.
- Side effects go through protocol-typed clients injected at the root (`ScreenTimeAdapter`, API, push, clock), so
  previews, tests and the Simulator use fakes.

**Concurrency**
- App target: Swift 6 mode, default MainActor isolation, approachable concurrency. Use `@concurrent` for work that
  must leave the main actor. No `DispatchQueue`, no `@unchecked Sendable` without a comment explaining why.

**UI**
- System components first (NavigationStack, sheets with detents, `SignInWithAppleButton`, `FamilyActivityPicker`
  behind the adapter). No third-party UI libraries.
- Text from the String Catalog (`String(localized:)` / `LocalizedStringKey`). Tone: supportive, never shaming.
- Explain *why* before any system prompt (Screen Time authorisation, notifications) — brief F1.
- Accessibility: labels on every control and image, `.accessibilityElement(children:)` for composite rows, Dynamic
  Type up to AX5 without truncation, `@Environment(\.accessibilityReduceMotion)` respected, hit targets ≥ 44 pt.
- Never show, log or send an app/site name outside the device's own UI (brief D7).

**Testing**
- Swift Testing `@Test` + `#expect`; rules tested in `UngoonCore`, store logic in `AppTests` with fakes.

When an external skill (SwiftUI Expert, Swift Concurrency) disagrees with this file, this file wins for Ungoon.
