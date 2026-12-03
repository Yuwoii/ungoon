---
title: "Mac: verify SystemNotificationPermissionClient compiles cleanly under the iOS 26 SDK concurrency annotations"
labels: host:mac
---
## Context
`apps/ios/App/Sources/Environment/SystemNotificationPermissionClient.swift` wraps `UNUserNotificationCenter`. A comment
there notes that a non-Sendable value crosses to the main actor and must be checked against the real Swift 6 +
iOS 26 SDK annotations. On the NUC this file is replaced by a Linux stand-in, so it has never been type-checked.

## Acceptance criteria
- [ ] The file compiles in Swift 6 mode with strict concurrency and no warnings.
- [ ] No `@preconcurrency` / `nonisolated(unsafe)` added unless justified in a code comment.
- [ ] In the Simulator, the permission pre-prompt (O7) → system prompt → status read works for allow and deny;
      T4-Allowed / T4-Denied show the right state.
