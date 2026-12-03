---
title: "Mac: type-check the UNGOON_FAMILY_CONTROLS code against the iOS SDK (compile only, owner OK first)"
labels: host:mac
---
## Context
The real Screen Time code is only **parse-checked**: `App/Sources/ScreenTime/FamilyControlsScreenTimeAdapter.swift`,
`Extensions/Shared/ShieldSharedState.swift` (App Group state + `FamilyActivitySelectionCoding`), and the
ShieldConfiguration / ShieldAction / DeviceActivityMonitor extensions. All sit behind `#if UNGOON_FAMILY_CONTROLS`
and are wired in through `project.screentime.yml` only. CLAUDE.md reserves that spec for PHASE 1, so this issue
needs the **owner's OK** before running; it never signs, provisions or requests entitlements.

## Steps (compile only)
1. App target only, no spec change: from `apps/ios` after `xcodegen generate` (plain project.yml):
   `xcodebuild -project Ungoon.xcodeproj -scheme Ungoon -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO SWIFT_ACTIVE_COMPILATION_CONDITIONS='$(inherited) DEBUG UNGOON_FAMILY_CONTROLS' build`
   (this does not compile the extensions or `Extensions/Shared`).
2. Only with the owner's OK: `xcodegen generate --spec project.screentime.yml`, then
   `xcodebuild … -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build` to compile all targets, and
   immediately `xcodegen generate` again to restore the Simulator project.
3. Fix type errors in the flagged files only; do not touch `project.yml`, entitlements or bundle IDs (final, brief D1).

## Acceptance criteria
- [ ] The adapter compiles with the flag (step 1), no warnings.
- [ ] If the owner approved step 2: all three extensions + `Extensions/Shared` compile; the Phase 0 project is
      regenerated afterwards and still builds for the Simulator.
- [ ] No Screen Time token, app or site identity is written anywhere that is sent to the backend (D7).
- [ ] `project.yml` unchanged; result in the log.
