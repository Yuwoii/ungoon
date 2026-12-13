# NUC hand-off: build 7 phone test (2026-12-11)

> **Finished — kept for history (archived 2026-12-13).** Do not run this hand-off again. All its work is merged into `main`. The MacBook is broken since about 2026-12-10; iOS builds run on GitHub Actions (`.github/workflows/ci.yml`). Current state: `README.md`, `CLAUDE.md` and vault `07 Improvement Round 1`.

> **HOST GUARD: for the NUC only.** `hostname` must print `adguard-srv`, else stop and tell the owner.

## Situation
- The owner's MacBook is dead; iOS builds run on GitHub's Macs (`ios-macos` + `ios-sign-check` in `.github/workflows/ci.yml`).
  Details and every run: `docs/log/2026-12-10-github-build6.md`.
- **Build 7** = build 6 (real partner connection, Round 1 Step 2D) + fixed Sign in with Apple button. Uploaded to
  TestFlight by the owner 2026-12-11 (run 48855720425). Branch `nuc/build6`, open PR #12 into `main` (do not merge
  without the owner). `round1` / `main` not updated yet.
- Build 6's button did nothing (artwork label with hit testing off); proven with Simulator taps, fixed in `P2P3P4Views.swift`.
- Hosted Supabase: Apple provider on, sign-ups allowed (checked via `/auth/v1/settings`). Not yet checked: whether a
  `profiles` row exists. `supabase db query --linked` needs `supabase login` (an owner action); find another
  read-only path, or ask the owner to run `! supabase login`.
- About 58 of the 100 Mac minutes approved for build 6/7 are used (own count). Ask the owner before going past 100.

## Plan
| Step | Who | What |
|---|---|---|
| 1 | owner | Install 1.0 (7) from TestFlight; Settings › Partner › Add a partner → Continue with Apple → name |
| 2 | agent | Confirm one `auth.users` + `profiles` row on hosted (read-only, print counts/timestamps only, never names) |
| 3 | owner + friend | Two-phone checklist `docs/archive/PLAN-BUILD6-NUC.md` §4 (steps 1–11); the agent does step 8 (back-date check-in, run watchdog) only when the owner asks |
| 4 | agent | Fix what fails: minimal fixes, Simulator tests + `ios-sign-check` on GitHub, `scripts/verify.sh`; raise the build number in both specs; the owner uploads (Run workflow → `nuc/build6` → tick only the UPLOAD box) |
| 5 | agent | After a green phone test: propose merging `nuc/build6` into `round1` / `main` (owner's go) and update the 2D row in `07 Improvement Round 1.md` |

## Rules
- Nothing is uploaded to Apple by the agent; the `upload` box is the owner's. Never read or print secrets; never `--force`.
- No test users or seed data in the hosted DB. Personal data from the hosted DB never goes into logs, chat or git.
- Log in `docs/log/`, weekly-log entry in the vault, `scripts/sync-specs.sh`. `~/ungoon/CLAUDE.md` applies.
- Plain language for the owner, at most 3 questions, each with a recommendation.
- Known gaps (not for this test): Apple token revocation on "Delete account" (App Store blocker); deprecated
  `init()` at `AppleSignInCoordinator.swift:92`; `actions/checkout@v4` Node 20 warning.
