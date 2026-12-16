# Ungoon — agent context

**Loggout** (product name, owner 2026-12-16, `{{APP}}` in specs; code name **Ungoon** for repo, targets and bundle IDs — never rename those) is an iOS-first anti-addiction app for four vices
(social, gaming, gambling, porn, plus Custom) built around an **accountability partner**. Native **Swift 6 + SwiftUI**
client, Screen Time APIs (FamilyControls / ManagedSettings / DeviceActivity) for blocking, **Supabase** backend
(brief D8). Android comes later (Kotlin + Compose) from the same spec and `api/openapi.yaml`.

```
PHASE: 1 (Apple Developer account active 2026-12-03)
```
Phase 1 = the owner's paid Apple Developer Program membership is active (since 2026-12-03, brief D4). Phase 0
(everything before the account) is done. Rules now:
- **Simulator** builds keep using `apps/ios/project.yml` and the `FakeScreenTimeAdapter` (Screen Time does not work
  in the Simulator). Never add the Family Controls entitlement, a team ID or extension targets to `project.yml`;
  the `repo-guard` hook and `scripts/verify.sh` enforce this in every phase.
- **Device** builds use `apps/ios/project.screentime.yml` (real adapter behind `#if UNGOON_FAMILY_CONTROLS`, the
  extensions, entitlements; skill: `screen-time-adapter`). The team ID stays out of git (pass it at generate/build
  time, see `docs/APPLE-ACCOUNT-DAY.md` step 10).
- Registering IDs, enabling Family Controls (Distribution) on the 5 App IDs (entitlement granted account-wide
  2026-12-03), keys, App Store Connect and TestFlight are **owner**
  actions (Account Holder; checklist `docs/APPLE-ACCOUNT-DAY.md`). Agents never sign in to Apple portals.
- The bundle ID prefix `ch.phish.ungoon` is **final** (brief D1, 2026-12-03): app `ch.phish.ungoon`, extensions
  `ch.phish.ungoon.ShieldConfiguration`, `.ShieldAction`, `.DeviceActivityMonitor`, `.DeviceActivityReport`,
  App Group `group.ch.phish.ungoon`. Do not rename them.

## Read first
1. `docs/specs/00 Product Brief.md` — **the Brief wins over every other doc** (decisions D1–D11, v1 scope F1–F10,
   risks, open questions). `docs/specs/` is a read-only mirror of the vault folder
   `/mnt/data/samba/shared/obsidian/Personal/05_Projects/Ungoon/` (NUC only), resynced by `scripts/sync-specs.sh`.
   Never edit `docs/specs/`.
2. `docs/knowledge/INDEX.md` — map from IDs (D1–D11, F1–F10, PRD stories, screens, FL-01…FL-10 + FL-01b / FL-09b, PF-01…PF-35, PF-41, PF-42) to the exact doc section.
   Use the `spec-lookup` skill; do not read large specs whole.
3. `docs/decisions/` — ADRs (ADR-0001 Screen Time adapter seam, ADR-0002 Supabase backend, ADR-0003 Safari blocker adapter seam, ADR-0004 URL filter adapter seam (draft, lane U)).

## Hosts
| Host | What runs there |
|---|---|
| **Mac** (Apple Silicon MacBook, Tailscale `100.123.44.113`, user `phi`, checkout `~/Documents/projects/ungoon/ungoon`) | **Broken since about 2026-12-10, not available.** Was: Xcode 26.3, Simulator, MCPs `xcode` + `MobileBuildMCP`. |
| **GitHub Actions macOS runner** (`.github/workflows/ci.yml`, manual `workflow_dispatch`) | Xcode 27.2: device-spec compile + Simulator tests (input `ios`), signed export check without upload (`sign_check`, input `scheme`: `testflight` default or `store` = the App Store Release archive, R2-3), upload to App Store Connect (`upload`, **owner only**). Billed per minute. Xcode Cloud is not used. |
| **NUC** (`adguard-srv`, Linux) | Vault docs, backend (Supabase CLI project in `backend/`), `api/openapi.yaml`, `swift test` for `UngoonCore` (Swift 6.4.2 via swiftly: `. ~/.local/share/swiftly/env.sh` first) |

On the NUC you cannot build the app: do pure-Swift / docs / backend work, type-check Foundation-only app files with `scripts/app-typecheck-linux.sh`, and run anything that needs Xcode on the GitHub macOS runner (`gh workflow run ci.yml --ref <branch> -f ios=true`). Check the host with `uname` before running
Apple tooling. SwiftUI, UIKit and FamilyControls do not compile on Linux.

## Build and test
```bash
# Mac — Simulator build, no entitlement, FakeScreenTimeAdapter
cd apps/ios && xcodegen generate            # project.yml is the source of truth; *.xcodeproj is generated + gitignored
xcodebuild -project Ungoon.xcodeproj -scheme Ungoon -destination 'platform=iOS Simulator,name=iPhone 17' test
# Mac — Screen Time build for a real device (paid team + Family Controls capability; PHASE 1)
cd apps/ios && xcodegen generate --spec project.screentime.yml

# GitHub macOS runner (the MacBook is broken since about 2026-12-10)
gh workflow run ci.yml --ref <branch> -f ios=true          # device spec compile + Simulator tests (Xcode 27.2)
gh workflow run ci.yml --ref <branch> -f sign_check=true   # signed export check, never uploads
gh workflow run ci.yml --ref <branch> -f sign_check=true -f scheme=store   # same for the App Store (Release) archive
# -f upload=true = TestFlight upload: OWNER ONLY

# Both hosts
cd apps/ios/Packages/UngoonCore && swift test
scripts/verify.sh                           # everything this host can check

# Backend (NUC; local Docker stack only, never the hosted project)
cd backend && supabase start && supabase db reset && supabase test db
```

## Conventions
- Xcode 27.2 on the GitHub macOS runner (CI); 26.3+ also builds (the broken Mac had 26.3 / Swift 6.2.4, accepted 2026-12-04); Swift 6 language mode, strict concurrency. App target: default MainActor isolation +
  approachable concurrency. `UngoonCore` stays nonisolated and `Sendable`, Foundation only, no dependencies.
- SwiftUI + Observation (`@Observable` stores), no business logic in views, no third-party UI libraries.
  Skill: `swiftui-conventions`.
- Business rules (levels Nudge/Commit/Lockdown, cooldown growth, allowances, lock periods, streaks, unlock-request
  states, weakening rules from brief D5) live in `UngoonCore` with Swift Testing tests — never only in a view.
- Every Screen Time touchpoint goes through `protocol ScreenTimeAdapter` (ADR-0001). Views and stores never import
  FamilyControls / ManagedSettings / DeviceActivity directly.
- Swift Testing (`@Test`, `#expect`) for new tests. All UI strings in the String Catalog
  (`App/Resources/Localizable.xcstrings`) from day one; `{{APP}}` stays a token in specs, the catalog holds the name.
- Dynamic Type, VoiceOver labels, 44 pt targets, contrast ≥ 4.5:1, Reduce Motion respected.
- API contract: `api/openapi.yaml` (OpenAPI 3.1). Supabase schema: `backend/supabase/migrations/`, RLS on every table.
- `swift-format` + SwiftLint run from a hook after every `.swift` edit; fix what they report.

## Hard rules
- **PRIVACY (brief D6/D7):** the backend must **never** receive which app, site, domain or category/activity token
  was blocked or opened, no browsing data, no app identity, no screenshots, no usage timelines per app. Shared data =
  **counts, levels, states, timestamps only**. Any column, API field, push payload or log line that could carry app
  or site identity is a defect, even if "optional". Screen Time tokens never leave the device (not even hashed).
  The `privacy-guard` hook flags such names under `backend/`, `api/` and the client side of the boundary
  (`apps/ios/Packages/UngoonCore/Sources/UngoonCore/Privacy/` payload types, `apps/ios/App/Sources/Services/`
  backend clients; camelCase like `appName`, `bundleIdentifier`, `webDomain` blocks, `domain`/`url` warn). Every
  backend column is pinned with its type in `backend/privacy-allowlist.json` (pgTAP test 13 +
  `scripts/check-privacy-allowlist.sh`). The `privacy-reviewer` agent reviews every backend/API change. If a feature seems to need identity on the server, stop and ask the owner.
- **No third-party analytics, ad or tracking SDKs**, no crash reporters that upload data, no fingerprinting.
- **No outward-facing actions without the owner:** no sign-ups or hosted accounts (Supabase cloud, Apple, domains),
  no purchases, no publishing, no TestFlight/App Store, no emails. The repo is GitHub `Yuwoii/ungoon` (private); the
  orchestrator pushes `main` after verify passes; never `git push --force`. Supabase: hosted project `ungoon` (ref `hwgtpnseprzbciujfzaw`, eu-west-1, created by the owner 2026-12-04) is
  linked from `backend/`; develop and test on the **local** stack, and run `db push --remote` / `functions deploy`
  only when the owner asked for that deploy. Never put test users or seed data in the hosted DB (the pgTAP suite
  needs the local seed; run it locally). `DB_PASS` lives in `~/ungoon/.env` (600, gitignored).
- Never read or print secrets (`.env*`, `*.p8`, `*.p12`, keychain items, `supabase/.temp`).
- NUC root-disk rule: persisted data, dumps and outputs under `/mnt/data/ungoon/`; only code in `~/ungoon`.
- Never modify `~/rootframe` (it is the reference project, not a dependency).
- Commits: `git -c user.name=phish -c user.email=lachs.beschte@gmail.com commit …`, trailer
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. **Subagents never commit**; the orchestrator does.
- Every session ends with a dated entry in the vault `05_Projects/Ungoon/research/weekly-log.md` (NUC, via `spec-keeper`) or
  a `docs/log/YYYY-MM-DD-<host>.md` note that the NUC folds in (Mac): what finished, open owner questions, next 3 tasks.

## Agents, skills, workflows (`.claude/`)
- Agents: `ios-engineer` (Mac), `ios-ui-verifier` (Mac, read-only), `swift-core-engineer` (either host),
  `backend-engineer` (NUC, Supabase local), `spec-keeper` (NUC, vault), `app-review-auditor` (read-only),
  `apple-researcher` (read-only), `privacy-reviewer` (read-only, D7 enforcement).
- Skills: `spec-lookup`, `swiftui-conventions`, `ios-build-verify`, `vault-docs-style`, `screen-time-adapter`; from `supabase/agent-skills` (pinned in `skills-lock.json`): `supabase`, `supabase-postgres-best-practices`.
- Workflows: `review-changes`, `spec-gap`, `docs-sweep`, `fact-recheck`, `screen-build`.
- Hooks: `repo-guard.sh` (generated project + spec mirror are read-only), `privacy-guard.sh` (D7 field names under
  `backend/`, `api/`, UngoonCore `Privacy/`, App `Services/`), `post-edit-swift.sh` (lint / regenerate).

## Compact instructions
When compacting, keep: current task + acceptance criteria, files changed, failing test output (last 30 lines), open owner questions. Drop file dumps and spec text (re-read via `spec-lookup`).
Token rules and playbook: `docs/WORKING-EFFICIENTLY.md`. Quiet commands: `swift test 2>&1 | tail -20`; `scripts/verify.sh 2>&1 | tail -40`. Do not start Workflow/agent teams unless the owner asks.
