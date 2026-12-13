# Hand-off: build 5 — Safari content blocker, NUC part (slices 1–4)

> **Finished — kept for history (archived 2026-12-13).** Do not run this hand-off again. All its work is merged into `main`. The MacBook is broken since about 2026-12-10; iOS builds run on GitHub Actions (`.github/workflows/ci.yml`). Current state: `README.md`, `CLAUDE.md` and vault `07 Improvement Round 1`.

For a **fresh Claude Opus session on the NUC** (`~/ungoon`, branch `round1`), acting as **orchestrator**. It spawns
one subagent per work packet (WP) in the waves below, reviews, verifies, commits and hands the Mac its part.
Written 2026-12-09.

## 0. Read first (in this order, do not read whole specs)
1. `CLAUDE.md` (hard rules: privacy D6/D7, no outward actions, commit identity, subagents never commit).
2. `docs/specs/09 Step 7 Safari blocker.md` — **the plan**. Sections: §4 architecture, §5 pipeline + rule builder +
   rule shape, §6 iOS, §7 detection + classifier truth table, §8 backend, §9 slices + **§9.1 spike findings**,
   §10 tests, §11 device checklist, §13 owner answers, §14 facts.
3. Spike log (device results, reusable code): `git show origin/mac/2026-12-07-safari-spike:docs/log/2026-12-07-mac-safari-spike.md`;
   the spike's extension + rule builder code is on that branch (`git diff origin/round1...origin/mac/2026-12-07-safari-spike --stat`).
   **Never merge that branch.** Copy what is useful.
4. `docs/decisions/ADR-0001-screen-time-adapter-seam.md` (the pattern ADR-0003 follows).
5. `docs/issues/11-clear-block-screen-wording.md` — also in build 5, but **Mac-owned**; do not implement it here,
   only avoid conflicts (it touches `ShieldCopy`, `BrandTokens`, the Commit S6 flow, level names).
6. Skills: `spec-lookup`, `screen-time-adapter`, `swiftui-conventions`, `vault-docs-style`, `supabase`.

## 1. Locked decisions (owner, do not re-ask)
- Order: **build 5 = Safari blocker + issue 11**; real partner connection (Step 2D) = build 6.
- Rule shape **A**: grouped `if-domain`, **5,000 domains per rule**, plus the canary rule. Shape B = documented
  fallback only (not built).
- Porn list = the **careful list** (~42k); gambling = Swiss ESBK + Gespa + licensed Swiss sites as in note 08 §5.
  Lists ship **with app updates only** (no download).
- Own sites go into the Safari list too (≤ 500); the first 10 also in Screen Time (default decision §13).
- One extension (`ch.phish.ungoon.SafariBlocker`, display name "Ungoon Web Blocker"; App ID registered by the owner).
- **Partner alert only for the main "Allow Extension" switch** (the only one `isEnabled` sees). Private Browsing,
  per-profile and per-site switches are invisible and are stated honestly in the app and to the partner
  (§3, §7.2 decided callout). Fault → user-only, no partner alert (note 08 §13 owner answer 3 carries over).
- "Test now" uses a **visible Safari sheet** (~1 s), only on the user's tap and once after setup; never silently.
  Canary uses a **neutral token without the app's name**.
- Other-browser tip with "Pick browsers" button in Porn and Gambling module setup (§13 answer 1).

## 2. Spike findings that are requirements (from §9.1)
- A reload returning "ok" does **not** prove rules are loaded (also "ok" when the extension is off).
- Delete + reinstall keeps the switch on but the rule file is gone → **rebuild rules on first launch**.
- The extension must **not** depend on the app having created the App Group folder (fallback = canary-only rules).
- `openExtensionsSettings` is rate-limited (`SFErrorDomain 6`) → ≥ 15 s between calls.
- Redirect targets (e.g. `bücher.de` → `buecher.de`) must be in the list → pipeline adds known forward targets.
- Safari asks for rules by itself 3–4 s after switch-on, not after restart/update.
- System-launched `BGTask` reload is **unverified**; state/reload work in background with the phone locked.

## 3. Work packets

| WP | Slice | What | Owns (files) | Agent | Exit |
|---|---|---|---|---|---|
| 1 | 1 | UngoonCore: `SafariBlockerAdapter` protocol + `SafariBlockerState`, `FakeSafariBlockerAdapter` (scriptable: on/off/fault/not_set_up, reload ok-while-off, missing file), `SafariBlockerRules` builder (shape A, 5k/rule, canary, own sites, dedupe, Punycode via existing normaliser in `ScreenTime/`), tamper classifier per §7.2 truth table, **ADR-0003** | `UngoonCore/Sources/UngoonCore/SafariBlocker/**`, its tests, `docs/decisions/ADR-0003-*.md` | swift-core-engineer | `swift test` green; truth-table test per row; builder output byte-stable for a fixed input; 47k & 100k build time measured in a test |
| 2 | 2 | List pipeline `scripts/safari-blocker/`: fetch/verify, normalise, guards (min/max counts, allowlist of must-not-block), redirect-target add, diff card, manifest + sha256, output into the app bundle resource path chosen in §6; reuse `scripts/gambling-list/` and note 08 §5 design (no Bloom/PIR). Stdlib Python or the repo's existing tooling; deterministic | `scripts/safari-blocker/**` (keep `spike-domains.py`), bundle list files, `verify.sh` check (sha matches manifest) | general-purpose | re-run gives identical bytes; guards fail loudly; `verify.sh` green. Raw downloads go under `/mnt/data/ungoon/` (root-disk rule), never into git except the final lists |
| 3 | 4 | Backend per §8: enums, `heartbeats.web_blocker_state`, server rule, `report_tamper_event`, one-open-episode index, OpenAPI, `Payloads.swift` + `OutboundPayloadKeys.allowlist`, push loc-key EN+DE, `privacy-allowlist.json`, pgTAP | `backend/supabase/migrations/<new>`, `backend/supabase/functions/**`, `backend/privacy-allowlist.json`, `api/openapi.yaml`, `UngoonCore/Privacy/**` | backend-engineer, then **privacy-reviewer** | local stack only: `supabase start && db reset && test db` green, then `supabase stop` (check `ss -tlnp`). **No `db push --remote`, no `functions deploy`** — the owner asks for the deploy separately (the Round 1 step 2 migration `20261205000100` is also still undeployed; list both in the hand-back) |
| 4 | 3 | App + extension code written on the NUC for the Mac to compile: `Extensions/SafariBlocker/` (reads the App Group rule file, canary fallback), `project.screentime.yml` target + entitlements (**never** `project.yml`), real adapter behind `UNGOON_FAMILY_CONTROLS`-style flag, App Group file I/O, reload/state calls, M9 row, setup sheet, "Test now" sheet, other-browser tip, own-sites Safari part, weakening wiring, heartbeat `web_blocker_state`, BGTask state read, EN+DE strings in the catalog | `apps/ios/App/**` (Safari parts only), `apps/ios/Extensions/SafariBlocker/**`, `project.screentime.yml` | general-purpose (iOS-aware), after WP1 | `scripts/app-typecheck-linux.sh` as far as it reaches; `verify.sh` green; a file list for the Mac; touches no issue-11 code paths |

## 4. Waves
- **Wave 1 (parallel):** WP1, WP2, WP3.
- **Wave 2:** WP4 (needs WP1's API; WP3's payload field).
- **Wave 3:** `review-changes` workflow over the whole diff; `privacy-reviewer` over backend + payloads + App
  Services; fix findings; `scripts/verify.sh` exit 0; UngoonCore `swift test` green.
- **Close-out (orchestrator):**
  1. Commit on `round1` (identity in CLAUDE.md), push `origin round1`, push to the Mac as `nuc/round1`
     (`git push phi@100.123.44.113:Documents/projects/ungoon/ungoon round1:nuc/round1`).
  2. Write `docs/archive/MAC-HANDOFF-BUILD5.md`: merge `nuc/round1`; do **issue 11**; compile + run slice 3 (file list,
     what is untested); AppTests; device checklist note 09 §11 TestFlight part + issue 11 device checks + the
     missing content-blocker screenshot; archive build 5 (owner uploads).
  3. Vault via `vault-docs-style`: note 09 slice rows 1/2/4 → built, §9 status; `07 Improvement Round 1` Step 7
     row; weekly-log entry; `scripts/sync-specs.sh`.
  4. Tell the owner, in plain language, the one-line prompt for the Mac session and whether a backend deploy is
     needed before build 5 goes to TestFlight (ask, do not deploy).

## 5. Don'ts
- No outward actions (no deploy, no Apple portal, no domain, no TestFlight). No `git push --force`.
- No site, domain, list or category ever in a backend column, payload, push or log line (D7). The heartbeat
  carries only the state enum.
- Do not edit `docs/specs/` (mirror) or `project.yml`. Do not merge the spike branch.
- Do not read secrets (`.env*`, `*.p8`).
