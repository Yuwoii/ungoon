---
name: ios-build-verify
description: Mac only. The build → run → test → screenshot loop for apps/ios with XcodeGen and MobileBuildMCP, on the agent's own simulator, using the Simulator spec (project.yml, FakeScreenTimeAdapter). Use after every iOS change and before reporting any iOS task as done.
---
# iOS build + verify loop

Preconditions: `uname` is Darwin, `xcodegen` and the `MobileBuildMCP` MCP are available. On Linux, stop and say so
(only `UngoonCore` can be tested there: `. ~/.local/share/swiftly/env.sh && cd apps/ios/Packages/UngoonCore && swift test`).
Note (2026-12-13): the MacBook is broken since about 2026-12-10. Until it is back, iOS builds, Simulator tests and signed exports run on GitHub Actions macOS runners (`.github/workflows/ci.yml`, manual input `ios`; `sign_check` for a signed export; `upload` is owner-only; Xcode 27.2).

1. `cd apps/ios && xcodegen generate` (plain `project.yml`; never edit `Ungoon.xcodeproj` by hand). Do
   **not** generate from `project.screentime.yml` for Simulator work — it needs the Family Controls capability.
2. Simulator: use the UDID you were given. If none, `list_sims` and pick a shut-down iPhone that no other agent is
   using; record the UDID in your report. Max 2 simulators booted at once on this 16 GB Mac.
3. Set MobileBuildMCP session defaults (project `apps/ios/Ungoon.xcodeproj`, scheme `Ungoon`, simulator UDID),
   then `build_run_sim`. On failure read the first error, fix, rebuild — at most 5 rounds, then report.
4. `test_sim` for the scheme. Also `swift test` in `Packages/UngoonCore`.
5. `screenshot` and `snapshot_ui` for each state you touched → `artifacts/<ID>/<state>.png` and `.ui.txt`.
   For SwiftUI previews, Xcode MCP `RenderPreview` is an alternative when Xcode is open.
6. Report: build result, test counts (pass/fail), screenshot paths, warnings you introduced.

Shutting down: `shutdown` the simulator only if you booted it.
Device builds (Phase 1, account active since 2026-12-03): additionally `xcodegen generate --spec project.screentime.yml` and build for a real
device with the owner's team; Screen Time shields do not work in the Simulator.
