---
title: "Mac: render and screenshot every #Preview variant (ios-ui-verifier)"
labels: host:mac
---
> **Status: done (2026-12-04, Mac).** 127 / 127 previews via `AppTests/PreviewSnapshotTests.swift`. Log `docs/log/2026-12-04-mac.md`. GitHub #3 still open (the owner closes it).

## Context
About 130 `#Preview` blocks cover the screen states O1–O7, M1–M8, P1–P8, T1–T7, X1–X4 (list:
`grep -rn '#Preview' apps/ios/App/Sources`). They run on `PreviewData` (DEBUG-only, fakes, fixed clock). None has
been rendered yet.

## Steps
1. With Xcode open, render each preview through the Xcode MCP `RenderPreview` (fallback: reach the same state in the
   Simulator and screenshot it).
2. Hand the list to the **`ios-ui-verifier`** agent (read-only) with the simulator UDID; it saves
   `artifacts/previews/<PreviewName>.png` and returns findings `{severity: block|major|minor, check, evidence, spec reference}`.
3. Check copy against the spec (levels Nudge / Commit / Lockdown, module names), no shaming copy, and that no
   partner-facing screen (P5–P8, P1-Paired/Mutual) shows an app or site name (brief D6/D7).

## Acceptance criteria
- [ ] Every `#Preview` renders without crashing; failures listed with the error.
- [ ] One screenshot per preview under `artifacts/previews/`.
- [ ] ios-ui-verifier findings recorded in the log by severity; `block` findings fixed or turned into follow-up issues.
- [ ] No partner-facing preview reveals app/site identity.
