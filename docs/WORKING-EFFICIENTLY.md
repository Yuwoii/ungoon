# Working efficiently (token budget)

Cost model: everything in the context is re-sent every turn. Cost = tokens in context x turns x parallel contexts.
Workflows and agent teams multiply the third factor (a team is ~7x a normal session).

## Layers (what loads when)
| Layer | Loads | Put here |
|---|---|---|
| `CLAUDE.md` (root) | every session | rules that apply to every task; keep < 200 lines |
| `apps/ios/CLAUDE.md`, `backend/CLAUDE.md` (add when needed) | when a file in that dir is touched | stack-specific conventions |
| `.claude/skills/*` | on demand | procedures (spec-lookup, ios-build-verify) |
| `docs/knowledge/INDEX.md` -> specs | on demand via `spec-lookup` | never read specs whole |
| subagents | own context, only the summary returns | noisy reads: logs, test output, research |

## Session rules
1. One task per session. `/rename` then `/clear` between tasks. Ask for `/compact <what to keep>` before breaks > 1 h.
2. Pick model + effort at session start; changing mid-session busts the cache.
3. `@file` mention instead of "the X file". Name the failing test/file instead of "tests are failing".
4. Quiet commands: `swift test 2>&1 | tail -20`, `xcodebuild ... -quiet 2>&1 | tail -40`, `git log --oneline -20`.
5. `/context` once at session start; `/mcp` disable what the task does not need (xcode/MobileBuildMCP are Mac only).
6. Default to inline work. Subagent only for verbose output. Workflow/ultracode only for a real fan-out
   (e.g. `review-changes` before a merge, `screen-build` for a whole screen) - at most one per session, scoped list.
7. Measure: `/usage` in session; across days run `npx ccusage@latest daily` yourself (it downloads a package).

## Model routing
- Opus/inherit: `ios-engineer`, `swift-core-engineer`, `backend-engineer`, `privacy-reviewer` (judgement-heavy).
- Sonnet: `apple-researcher`, `spec-keeper`, `app-review-auditor`, `ios-ui-verifier` (set 2026-12-10).
- Try `haiku` for pure lookups (spec-keeper vault edits) if Sonnet output is fine.

## Per-task playbook (Ungoon)
- Pure-Swift rule/logic: session in `UngoonCore`, `spec-lookup` for the D/F id, TDD, `swift test | tail`, commit. No agents.
- Backend/migration: `backend-engineer` once, then `privacy-reviewer` once. No workflow.
- New screen: write it on the NUC (views compile only on macOS), then build and Simulator-test it on GitHub's macOS runner (`ci.yml`, input `ios`); `screen-build` workflow only if > 3 views; else inline.
- Spec questions: `spec-lookup`, never open `docs/specs/*` whole.
- Session end: `docs/log/YYYY-MM-DD-<host>.md` (already a rule) = the handoff, so the next session starts from 20 lines, not history.

## Tools: verdict
- Already have, use them: skills, INDEX.md, swift-lsp plugin (symbol navigation), Context7.
- Measure first: ccusage. Output filters (rtk-style) and code indexes (repowise, claude-context, Serena) report
  16% (independent, output tokens) to 90%+ (vendor, retrieval only) - whole-bill gains are much smaller. Repo is
  small (~2k files); try one only if ccusage shows reads/tool output dominate.
- Not worth it here: Repomix --compress (breaks on non-TS), more MCP servers.
