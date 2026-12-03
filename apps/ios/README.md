# apps/ios

Native Swift 6 + SwiftUI app, generated with XcodeGen. `*.xcodeproj` and the `Info.plist` files are generated and
gitignored — edit the specs, never the project.

## Two specs
| Spec | When | What it builds |
|---|---|---|
| `project.yml` | Every phase — Simulator, CI, previews | App `Ungoon` + `UngoonTests`, package `UngoonCore`. No entitlements, no extensions. Screen Time = `FakeScreenTimeAdapter`. |
| `project.screentime.yml` | **PHASE 1** (now: paid team active since 2026-12-03 + Family Controls capability) — real device | Includes `project.yml`, adds `SWIFT_ACTIVE_COMPILATION_CONDITIONS = UNGOON_FAMILY_CONTROLS`, entitlements in `Entitlements/` (`com.apple.developer.family-controls` + App Group), and the extension targets ShieldConfiguration, ShieldAction, DeviceActivityMonitor from `Extensions/`. |

```bash
xcodegen generate                                   # Simulator (Fake adapter)
xcodebuild -project Ungoon.xcodeproj -scheme Ungoon -destination 'platform=iOS Simulator,name=iPhone 17' test
xcodegen generate --spec project.screentime.yml     # device, real adapter (both write Ungoon.xcodeproj)
```

- The `repo-guard` hook refuses Family Controls entitlements, the `UNGOON_FAMILY_CONTROLS` flag or a team ID in
  `project.yml` in every phase (it stays the Simulator spec).
- Real Screen Time code: `#if UNGOON_FAMILY_CONTROLS` only (skill `screen-time-adapter`, ADR-0001). The extensions
  are skeletons (principal classes exist, multi-step shields + monitor schedules are TODO Phase 1);
  `Extensions/Shared/` (App Group state, selection coding) is compiled into the app and all three extensions.
- On the NUC, `scripts/app-typecheck-linux.sh` type-checks (and runs AppTests for) every Foundation-only app file
  — stores, model, services, preview data — under Swift 6 + MainActor default isolation. Views need the Mac.
- Screen Time shields do not work in the Simulator, and TestFlight/App Store need Apple's Family Controls
  *distribution* entitlement (✅ granted account-wide 2026-12-03, brief D4) enabled as a capability on the App ID of
  the app **and each extension** (`docs/APPLE-ACCOUNT-DAY.md` step 6).
- **Final identifiers** (brief D1, 2026-12-03): bundle prefix `ch.phish.ungoon`, app `ch.phish.ungoon`, extensions
  `ch.phish.ungoon.{ShieldConfiguration,ShieldAction,DeviceActivityMonitor,DeviceActivityReport}` (the Report
  extension is not a target yet), tests `ch.phish.ungoon.tests` (not registered), App Group `group.ch.phish.ungoon`.
  They match the App IDs registered with the Family Controls (Distribution) capability; do not rename them.
- Minimum iOS 26.0, Xcode 27.x, Swift 6 language mode, strict concurrency, MainActor default isolation for the app
  and test targets (Proposed — owner to confirm, same as Rootframe).

Layout: `App/Sources` (code), `App/Resources/Localizable.xcstrings` (String Catalog), `AppTests/` (Swift Testing),
`Packages/UngoonCore/` (pure Swift, Linux-testable), `Entitlements/`, `Extensions/<Name>/`.
