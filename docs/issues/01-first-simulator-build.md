---
title: "Mac: first Simulator build of the Phase 0 app (project.yml) and fix compile errors in App/"
labels: host:mac
---
> **Status: done (2026-12-04, Mac).** Log `docs/log/2026-12-04-mac.md` (merged f49f167). GitHub #1 still open (the owner closes it).

## Context
The iOS app shell was written on the NUC (Linux). Every `.swift` file in `apps/ios/App/Sources`, `AppTests` and
`Extensions` passes `swiftc -parse` (with and without `-D UNGOON_FAMILY_CONTROLS`), and the 27 Foundation-only files
type-check via `scripts/app-typecheck-linux.sh`, but **no SwiftUI view has ever been compiled**. A script check only
confirmed that the `store.` / `app.` / `PreviewData.` / `ModuleText.` / `Fmt.` members views use are declared.

## Steps
1. `bash scripts/bootstrap-mac.sh`, then `cd apps/ios && xcodegen generate` (plain `project.yml`; **not**
   `project.screentime.yml`).
2. Build for an iOS 26+ iPhone simulator via MobileBuildMCP `build_run_sim` (skill `ios-build-verify`) or
   `xcodebuild -project Ungoon.xcodeproj -scheme Ungoon -destination 'platform=iOS Simulator,name=iPhone 17' build`.
3. Fix errors in `App/Sources/**` until clean. Keep the `UngoonCore` public API stable; any unavoidable core change
   keeps `swift test` green. No business logic moves into views. No privacy-relevant fields added (brief D7).
4. Run SwiftLint (not installed on the NUC) and `xcrun swift-format lint` on every touched file.

## Acceptance criteria
- [ ] `xcodegen generate` (project.yml) + Simulator build succeed with zero errors and no new warnings
      (Swift 6 mode, strict concurrency, MainActor default isolation).
- [ ] `project.yml` unchanged: no entitlement, no team ID, no extension target, no `UNGOON_FAMILY_CONTROLS`.
- [ ] No `#Preview`, state variant or DEBUG simulation row removed to make it compile.
- [ ] Any `UngoonCore` change listed in the log; `cd apps/ios/Packages/UngoonCore && swift test` green.
- [ ] SwiftLint + swift-format clean on touched files.
- [ ] `docs/log/YYYY-MM-DD-mac.md` lists each fix (file + one line).
