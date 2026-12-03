---
title: "Mac: accessibility pass (largest Dynamic Type, dark mode, VoiceOver, 44 pt targets, Reduce Motion)"
labels: host:mac
---
## Context
CLAUDE.md conventions require Dynamic Type, VoiceOver labels, 44 pt hit targets, contrast ≥ 4.5:1 and Reduce Motion.
None of this can be checked on the NUC.

## Steps
Run the `ios-ui-verifier` agent over one state per screen (O1–O7, M1–M8, P1–P8, T1–T7, X1–X4) at the largest
accessibility text size, in dark mode, and with Reduce Motion on; read the `snapshot_ui` accessibility tree for
unlabeled controls.

## Acceptance criteria
- [ ] No truncated or clipped text at the largest Dynamic Type size (or each case filed).
- [ ] Every interactive control has an accessibility label; hit targets ≥ 44 pt.
- [ ] Contrast looks ≥ 4.5:1 in light and dark mode.
- [ ] Animations respect Reduce Motion (SOS breathing / X2 especially).
- [ ] Findings by severity in the log; screenshots under `artifacts/a11y/`.
