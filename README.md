# Ungoon

Working name (`{{APP}}` in copy). iOS-first anti-addiction app (social, gaming, gambling, porn) built around an
accountability partner. Native Swift 6 + SwiftUI, Screen Time APIs, Supabase backend.

**PHASE 0: no Apple Developer account yet.** Simulator builds with a fake Screen Time adapter; the real
FamilyControls code compiles only behind `UNGOON_FAMILY_CONTROLS` (`apps/ios/project.screentime.yml`).

Start with `CLAUDE.md`, then `docs/specs/00 Product Brief.md` (the Brief wins) and `docs/knowledge/INDEX.md`.

| Path | What |
|---|---|
| `apps/ios/` | XcodeGen specs (`project.yml`, `project.screentime.yml`), app, tests, extension placeholders — see `apps/ios/README.md` |
| `apps/ios/Packages/UngoonCore/` | Pure-Swift rules (Linux + macOS testable) |
| `backend/` | Supabase CLI project (local stack only in Phase 0) |
| `api/openapi.yaml` | Client ↔ backend contract (OpenAPI 3.1) |
| `docs/` | `specs/` (read-only vault mirror), `knowledge/INDEX.md`, `decisions/` (ADRs), `log/` |
| `scripts/` | `verify.sh`, `sync-specs.sh` (NUC), `bootstrap-mac.sh` (Mac) |
| `.claude/` | agents, skills, hooks, workflows |

- Mac setup: `bash scripts/bootstrap-mac.sh`
- Checks: `scripts/verify.sh`
- Specs: `scripts/sync-specs.sh` (NUC) mirrors the vault into `docs/specs/`

Privacy rule (brief D7): the backend only ever stores counts, levels, states and timestamps — never which app or
site was blocked or opened.
