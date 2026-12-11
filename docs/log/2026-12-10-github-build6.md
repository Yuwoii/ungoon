# 2026-12-10 — NUC: build 6 on GitHub's Macs (steps 1–3)

Branch `nuc/build6`. Hand-off: `docs/NUC-HANDOFF-BUILD6-GITHUB.md`. Nothing was sent to Apple, no secrets in the job.

## Job
`ios-macos` in `.github/workflows/ci.yml` (manual only): runner `xcode-27`, Xcode 27.2. It compiles the device spec
unsigned ("Ungoon TestFlight", TestFlight config), checks the built Info.plist keys and the four extensions, then
runs the Simulator tests. The Linux jobs are skipped on such a run. Logs are kept 7 days as artifact `ios-logs`.
Start: `gh workflow run ci.yml --ref nuc/build6 -f ios=true`.

## Fixes
| File | What | Why |
|---|---|---|
| `P5P6P7P8Views.swift` | `LevelDescription` moved inside `if let to` | build 5 / 6 merge: `to` is optional in build 6 |
| `SupabasePartnerTransport.swift` | whole file in `#if UNGOON_LIVE_BACKEND` | the Simulator spec has no Supabase package |
| `Localizable.xcstrings` | 40 German push texts „Erst Pause“ → «Erst Pause» | DE-12 rule, caught by `RewalkFixTests` |

## Runs
| Run | Result | Job time |
|---|---|---|
| 48646408857 | device compile: 1 error (P6) | 1 min 23 s |
| 48646797643 | device compile OK; Simulator: Supabase import | 2 min 13 s |
| 48647355616 | device OK; 824 of 825 Simulator tests pass (DE-12) | 5 min 37 s |
| 48648555222 | attempts 1–3: GitHub had no free Mac, nothing ran. **Attempt 4: all green, device build + 825 of 825 tests** | 5 min 28 s |

About 17 of the 100 Mac minutes used (each run rounded up).

## Other gates (NUC, on fcaa7db)
`verify.sh` exit 0 (UngoonCore 560, pgTAP 618, Deno 57, OpenAPI valid); Linux app type-check + AppTests 785.

## Signing check (step 5, 2026-12-11)
Owner added the App Store Connect key secrets (`ASC_*`); the agent added `APPLE_TEAM_ID`, which was missing.
Run 48840582965, 5 min 38 s, **passed first time**: unsigned archive, ad-hoc signed with the entitlements
(`scripts/ci-sign-check.sh`), cloud-signed export. App + 4 extensions: Apple Distribution signature, App Store profiles,
exact entitlements (push = production), build 6. Nothing uploaded. Start: `gh workflow run ci.yml --ref nuc/build6 -f sign_check=true`.
About 23 of 100 Mac minutes used.

Step 6: the `upload` box (owner only) reruns this and then uploads. The upload part is untested.

## Next
Steps 6–7: owner uploads, two-phone test.
