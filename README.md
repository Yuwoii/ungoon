# Ungoon

Product name **Loggout** (owner, 2026-12-16; `{{APP}}` in specs). Code name **Ungoon**: repo, targets, bundle IDs. iOS-first anti-addiction app (social, gaming, gambling, porn) built around an
accountability partner. Native Swift 6 + SwiftUI, Screen Time APIs, Supabase backend.

**PHASE 1 since 2026-12-03** (paid Apple Developer account, Family Controls (Distribution) enabled on the App IDs).
Device and TestFlight builds use `apps/ios/project.screentime.yml` (real FamilyControls code behind
`UNGOON_FAMILY_CONTROLS`). Simulator builds keep `project.yml` with the fake Screen Time adapter. iOS builds run on
GitHub Actions macOS runners (`.github/workflows/ci.yml`). Latest upload: build 10 (TestFlight, 2026-12-16).

Start with `CLAUDE.md`, then `docs/specs/00 Product Brief.md` (the Brief wins) and `docs/knowledge/INDEX.md`.

| Path | What |
|---|---|
| `apps/ios/` | XcodeGen specs (`project.yml`, `project.screentime.yml`), app, tests, extensions (ShieldConfiguration, ShieldAction, DeviceActivityMonitor, SafariBlocker) — see `apps/ios/README.md` |
| `apps/ios/Packages/UngoonCore/` | Pure-Swift rules (Linux + macOS testable) |
| `backend/` | Supabase CLI project: hosted project `ungoon` (since 2026-12-04, deploys only on the owner's request); local stack for development and tests — see `backend/README.md` |
| `api/openapi.yaml` | Client ↔ backend contract (OpenAPI 3.1) |
| `docs/` | `specs/` (read-only vault mirror), `knowledge/INDEX.md`, `decisions/` (ADR-0001…0003), `log/` (dated session logs), `APPLE-ACCOUNT-DAY.md`, `WORKING-EFFICIENTLY.md`; `issues/` (text of the `host:mac` GitHub issues), `archive/` (finished hand-offs and plans, history only) |
| `scripts/` | `verify.sh`, `sync-specs.sh` (NUC), `app-typecheck-linux.sh` (NUC), `ci-sign-check.sh` (CI), `bootstrap-mac.sh` (Mac) |
| `.github/workflows/ci.yml` | Linux checks on pushes to `main` and on pull requests; manual macOS jobs: `ios` (build + Simulator tests), `sign_check` (input `scheme`: `testflight` or `store`), `upload` (owner only) |
| `.claude/` | agents, skills, hooks, workflows |

- Mac setup: `bash scripts/bootstrap-mac.sh`
- Checks: `scripts/verify.sh`
- Specs: `scripts/sync-specs.sh` (NUC) mirrors the vault into `docs/specs/`

Privacy rule (brief D7): the backend only ever stores counts, levels, states and timestamps — never which app or
site was blocked or opened.
