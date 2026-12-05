---
type: research
status: final
created: 2026-12-05
updated: 2026-12-05
project: Ungoon
tags: [ungoon, research, improvement-round-1, rune, design]
---
# Round 1 research: the "rune" design repo (owner feedback #14)

> [!summary] Side item R in [[07 Improvement Round 1]]. The owner mentioned a "rune" repo, roughly "like Electron but in Rust, better for AI", and asked whether it could help with design. Research done 2026-12-05 (sources accessed 2026-12-05).
> **Answer in one line:** it is most likely `anomalyco/rune`, a Rust UI framework with its own renderer. Ungoon should not use it, because iOS draws block screens itself and Ungoon's screens are built with Apple's SwiftUI. One yes/no question for the owner is at the end.

## Which repo it is

| Candidate | What it is | Status |
|---|---|---|
| **`anomalyco/rune`** — "Rune: Native UI framework" | A GPU-rendered UI framework written in Rust, with its own renderer, text, layout and spring animations, plus a component kit (`rune-kit`) and themes. Made by Anomaly, the organisation behind the `opencode` coding agent. Created 2026-10-22, about 9.5k stars on 2026-12-05. Pre-release ("pin a dev rev"). The README is aimed at coding agents: every app can run headless, so an agent can render to PNG, dump the element tree and drive it with scripted input. | verified — `gh api repos/anomalyco/rune` (README + metadata), `gh api repos/anomalyco/opencode`, https://github.com/anomalyco/rune |
| `Rune-kit/rune` | A small Claude Code skill pack (about 96 stars) with a "design" skill that writes `.rune/design-system.md`. | verified — `gh api repos/Rune-kit/rune`, https://www.skillsdirectory.com/skills/rune-kit-design |

The owner's description ("like Electron but in Rust, better for AI") fits `anomalyco/rune`. Anomaly does not use the word "Electron" itself. That it is the repo the owner saw is **UNVERIFIED** until he confirms.

## iOS support

- The README now lists iOS and links an `IOS.md` — verified (`gh api repos/anomalyco/rune`, 2026-12-05).
- A November 2026 write-up said iOS was "not wired yet" (https://braindetox.kr/en/posts/rune_rust_native_gpu_ui_framework.html). Whether iOS works today is **UNVERIFIED**.

## Can Ungoon use it?

| Question | Answer | Status |
|---|---|---|
| Can it draw Ungoon's block screens (shields)? | No. iOS draws the shield itself from 9 fields that the ShieldConfiguration extension returns (blur, background colour, icon, title, subtitle, two button labels, button colour, submenu items). No third-party renderer can draw there. | verified — https://developer.apple.com/documentation/managedsettingsui/shieldconfiguration |
| Can it draw the app's other screens? | Only by replacing SwiftUI with its own renderer. Ungoon's specs and code are SwiftUI (Dynamic Type, VoiceOver, Liquid Glass bars, Apple's pickers). The FamilyActivityPicker is an Apple SwiftUI view and must stay one. | verified for the picker (https://developer.apple.com/documentation/familycontrols/familyactivitypicker); the cost of mixing renderers is a judgement |
| Does it help with design decisions? | Not directly. Step 5 needs a direction, tokens and a level-symbol family, which are decisions, not a framework. The headless "render to PNG" idea is useful, but Ungoon already has SwiftUI previews and snapshot tests on the Mac. | judgement |
| Is the `Rune-kit/rune` skill pack useful? | Possibly as inspiration for a design-system document. Step 5 already writes one (06 Wireframes §2.2). Not needed. | judgement |

## Recommendation

Do not use either repo in v1. Record the answer and close owner feedback #14.

## Question for the owner (yes/no)

> Is the rune you saw **github.com/anomalyco/rune** (the Rust UI framework)? If yes, we will not use it, because iOS draws block screens itself and the app is built with Apple's own toolkit. If it was something else, send us the link.

## Sources (accessed 2026-12-05)

- https://github.com/anomalyco/rune (via `gh api repos/anomalyco/rune`)
- https://github.com/anomalyco/opencode (via `gh api repos/anomalyco/opencode`)
- https://github.com/Rune-kit/rune (via `gh api repos/Rune-kit/rune`)
- https://www.skillsdirectory.com/skills/rune-kit-design
- https://braindetox.kr/en/posts/rune_rust_native_gpu_ui_framework.html
- https://developer.apple.com/documentation/managedsettingsui/shieldconfiguration
- https://developer.apple.com/documentation/familycontrols/familyactivitypicker

## Related

- [[07 Improvement Round 1]]
- [[research/round1/visual]]
- [[research/owner-feedback-2026-12-05-testflight1]]
