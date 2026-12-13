# NUC hand-off: build 6 on GitHub's Macs (2026-12-10)

> **Finished — kept for history (archived 2026-12-13).** Do not run this hand-off again. All its work is merged into `main`. The MacBook is broken since about 2026-12-10; iOS builds run on GitHub Actions (`.github/workflows/ci.yml`). Current state: `README.md`, `CLAUDE.md` and vault `07 Improvement Round 1`.

> **HOST GUARD: for the NUC only.** `hostname` must print `adguard-srv`, else stop and tell the owner.

## Situation
- The owner's MacBook died (SSH to it times out). The owner chose the GitHub Actions Mac job for build 6.
- This replaces the Mac route in `docs/archive/MAC-HANDOFF-BUILD6.md`, but that file is still the source for what was never
  compiled, the supabase-swift calls to check, the rules and the known gaps. Two-phone checklist: `docs/archive/PLAN-BUILD6-NUC.md` §4.
- Code: local branch `round1` = origin `round1` and `nuc/build6` (8cbfce7). Linux gates were green there
  (UngoonCore 542, AppTests 785, pgTAP 618, Deno 57, `verify.sh` 0). No Mac build 6 branch exists on origin.
- Hosted Supabase is fully deployed for build 6. Nothing to deploy.
- No Mac job has been run and `.github/workflows/ci.yml` is unchanged so far.

## Plan
| Step | Who | What |
|---|---|---|
| 1 Set up | agent | Adapt the `ios-macos` job in `ci.yml` on `nuc/build6` |
| 2 Build | agent | Device spec compiles; fix errors, repeat |
| 3 Test | agent | Simulator tests + `scripts/verify.sh` on the NUC |
| 4 Upload key | owner | Creates an App Store Connect key, pastes it into GitHub secrets. The agent gives exact clicks (Windows browser) and never sees it |
| 5 Signing check | agent | Signed export without upload; check the entitlements in the IPA |
| 6 Upload | owner | Presses "Run workflow" on GitHub |
| 7 Phone test | owner + friend | Sign-in first, then the two-phone checklist; the agent checks `profiles` on hosted |

**Approval:** steps 1–3 were proposed and await the owner's go: push the job, use up to 100 Mac minutes, send nothing
to Apple. The owner's go in the new session counts.

## Facts already checked
- **Dispatch:** a new workflow file cannot be dispatched until it is on `main`. `ci.yml` is on `main` with the
  `workflow_dispatch` input `ios`, so edit it on `nuc/build6` and run `gh workflow run ci.yml --ref nuc/build6 -f ios=true`.
  The Linux jobs run on dispatch too; skip them there to save minutes.
- **Runner:** use `runs-on: xcode-27` and select `/Applications/Xcode_27.2.app`. The image's default, 27.1, only has the
  iPhone Duo simulator; 27.2 has iPhone 17. The job's current `macos-latest` is Xcode 26.6.
- **Cost:** repo is private, Free plan assumed: $12/month, macOS $0.062/min, about 190 minutes. Remaining allowance is
  unknown (the `gh` token lacks the `user` scope).
- **Build order:** device compile first (`xcodegen generate --spec project.screentime.yml`, `generic/platform=iOS`,
  `CODE_SIGNING_ALLOWED=NO`), then Simulator tests on `project.yml`.
- **Push environment:** TestFlight is a Release config, so the app registers as `production` (`PushTokenStore.swift:19`).
- **Xcode Cloud:** ruled out for now (first setup needs Xcode on a Mac; our project is generated).
- **xtool** (owner's suggestion): try after build 6, possibly on the NUC; Family Controls support unconfirmed.

## Signing (step 5, untested)
- An unsigned archive loses its entitlements, and automatic signing on throwaway runners would pile up development
  certificates. First idea: ad-hoc signed archive, then `-exportArchive` with `-allowProvisioningUpdates` and the
  App Store Connect key (cloud-managed distribution signing; needs an Admin key).
- Fallback: the owner downloads a distribution certificate and five App Store profiles (app + 4 extensions).
- The IPA must have: app with family-controls, App Group, Sign in with Apple, `aps-environment` = production; the three
  Screen Time extensions with family-controls + App Group; SafariBlocker with the App Group only.
- Team ID and key go in GitHub secrets, never in git. Archive with the "Ungoon TestFlight" scheme.

## Limits
- Stop and tell the owner at 100 Mac minutes. Keep the 30-minute job timeout.
- Minimal compile fixes only, no behaviour or `api/openapi.yaml` changes; log each fix in
  `docs/log/2026-12-10-github-build6.md`.
- Nothing is uploaded to Apple by the agent. Never read or print secrets. Never `--force`. `~/ungoon/CLAUDE.md` applies.
- Plain language for the owner, at most 3 questions, each with a recommendation.
