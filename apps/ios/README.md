# apps/ios

Native Swift 6 + SwiftUI app, generated with XcodeGen. `*.xcodeproj` and the `Info.plist` files are generated and
gitignored — edit the specs, never the project.

## Two specs
| Spec | When | What it builds |
|---|---|---|
| `project.yml` | Every phase — Simulator, CI, previews | App `Ungoon` + `UngoonTests`, package `UngoonCore`. No entitlements, no extensions. Screen Time = `FakeScreenTimeAdapter`. |
| `project.screentime.yml` | **PHASE 1** (paid team active since 2026-12-03 + Family Controls capability) — real device, TestFlight | Includes `project.yml`, adds `SWIFT_ACTIVE_COMPILATION_CONDITIONS = UNGOON_FAMILY_CONTROLS UNGOON_LIVE_BACKEND` on the app, the `supabase-swift` package (build 6, live backend), entitlements in `Entitlements/` (`com.apple.developer.family-controls` + App Group; the app also Sign in with Apple + push), the Screen Time extension targets ShieldConfiguration, ShieldAction, DeviceActivityMonitor and the Safari content blocker extension SafariBlocker (Step 7, build 5: App Group only, no Family Controls; ADR-0003) from `Extensions/`. |

```bash
xcodegen generate                                   # Simulator (Fake adapter)
xcodebuild -project Ungoon.xcodeproj -scheme Ungoon -destination 'platform=iOS Simulator,name=iPhone 17' test
xcodegen generate --spec project.screentime.yml     # device, real adapter (both write Ungoon.xcodeproj)
```

- The `repo-guard` hook refuses Family Controls entitlements, the `UNGOON_FAMILY_CONTROLS` flag or a team ID in
  `project.yml` in every phase (it stays the Simulator spec).
- Real Screen Time code: `#if UNGOON_FAMILY_CONTROLS` only (skill `screen-time-adapter`, ADR-0001).
  `Extensions/Shared/` (App Group state, selection coding, `ShieldApplier`, `ShieldCopy.getHelp`) is compiled into
  the app and all three extensions.
- **Shield → app flow** (Improvement Round 1 Step 1; flows G2, G3, G11): every block screen shows "Close" and
  "Get help". "Get help" writes a v2 hand-off (id, optional slot, opaque token) into the App Group, then answers
  `.openParentalControlsApp`; the app routes it to X1 · Get help. An open (`openSession`) lifts only that token (or
  the module's whole per-slot store for a category) and starts a one-off `ungoon.reshield.<slot>` monitor
  (≥ 15 min, from the end of the open); the Monitor extension re-applies the slot through `ShieldApplier` when it
  starts, and the launch self-check is the safety net. Per-slot stores only: the shared web store is never touched
  by opens. On-shield pauses (Step 1b) and monitor schedules/allowances are still TODO.
- On the NUC, `scripts/app-typecheck-linux.sh` type-checks (and runs AppTests for) every Foundation-only app file
  — stores, model, services, preview data — under Swift 6 + MainActor default isolation. Views need the Mac.
- Screen Time shields do not work in the Simulator, and TestFlight/App Store need Apple's Family Controls
  *distribution* entitlement (✅ granted account-wide 2026-12-03, brief D4) enabled as a capability on the App ID of
  the app **and each extension** (`docs/APPLE-ACCOUNT-DAY.md` step 6).
- **Final identifiers** (brief D1, 2026-12-03): bundle prefix `ch.phish.ungoon`, app `ch.phish.ungoon`, extensions
  `ch.phish.ungoon.{ShieldConfiguration,ShieldAction,DeviceActivityMonitor,DeviceActivityReport}` (the Report
  extension is not a target yet), tests `ch.phish.ungoon.tests` (not registered), App Group `group.ch.phish.ungoon`.
  They match the App IDs registered with the Family Controls (Distribution) capability; do not rename them.
  The Safari content blocker (Step 7) has its own App ID `ch.phish.ungoon.SafariBlocker` (App Groups only, no Family
  Controls; exists since the Safari spike builds).
- **TestFlight debug rows** (Improvement Round 1, shared conventions): build configuration `TestFlight` (a Release
  build plus the flag `DEBUG_TESTFLIGHT`) and scheme **`Ungoon TestFlight`** (archive = TestFlight). Archive TestFlight
  uploads with that scheme; it shows Settings > Debug ("Opens left today = 0"). App Store archives use the `Ungoon`
  scheme (archive = Release, no flag). The rows and the configuration are removed before the first App Store build.
- Minimum iOS 26.5 (app and all four extensions; architecture §4.5), Xcode 27.x, Swift 6 language mode, strict concurrency, MainActor default isolation for the app
  and test targets (Proposed — owner to confirm, same as Rootframe).

Layout: `App/Sources` (code), `App/Resources/Localizable.xcstrings` (String Catalog), `AppTests/` (Swift Testing),
`Packages/UngoonCore/` (pure Swift, Linux-testable), `Entitlements/`, `Extensions/<Name>/`.
