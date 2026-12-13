# Mac hand-off — build 5: Safari blocker is built, issue 11 and the archive are left (2026-12-09)

> **Finished — kept for history (archived 2026-12-13).** Do not run this hand-off again. All its work is merged into `main`. The MacBook is broken since about 2026-12-10; iOS builds run on GitHub Actions (`.github/workflows/ci.yml`). Current state: `README.md`, `CLAUDE.md` and vault `07 Improvement Round 1`.

For a fresh Mac session. Branch **`mac/2026-12-09-build5`** (based on `round1` fbb4423).
`docs/archive/HANDOFF-BUILD5-SAFARI-NUC.md` was written for the NUC, but the owner ran it **on the Mac**, so slices 1–4 of
note 09 are already compiled and tested in Xcode. Session log: `docs/log/2026-12-09-mac-build5.md`.

## State
| Part | State |
|---|---|
| UngoonCore `SafariBlocker/` (seam, fake, shape A rules, classifier, sync) + ADR-0003 | built, 519 core tests green (Mac) |
| List pipeline `scripts/safari-blocker/` + lists v1 in `App/Resources/blocker/` | built and run: gambling 4,817, porn 41,346 keys |
| Extension `Extensions/SafariBlocker`, real adapter, app wiring, M9 row, setup sheet, Test now, own sites to 500 | built, 690 app tests green, device spec compiles unsigned |
| Backend (`web_blocker_off`, `heartbeats.web_blocker_state`) | written; **not run on a Supabase stack** (NUC job), not deployed |
| Issue 11 (clear block-screen wording) | **not started** |
| Build number | still **4** in both specs |
| Real iPhone | **nothing of build 5 has run on a phone** |

The app still uses `FakePartnerService`, so build 5 does not talk to the hosted backend. **No backend deploy is
needed for build 5.** It is needed before build 6 (real partner connection); see `backend/README.md`
"Not yet run / not yet deployed".

## Read first
- `docs/issues/11-clear-block-screen-wording.md` (your main task).
- `docs/specs/09 Step 7 Safari blocker.md` §6.4, §7.2, §9.1, §11 (TestFlight part).
- `docs/decisions/ADR-0003-safari-blocker-adapter-seam.md`.
- Memory: the iPhone has no cable link. Device tests go through TestFlight only; the owner pastes logs.

## Tasks
1. `git fetch`, `git switch mac/2026-12-09-build5`. If `origin/round1` has moved past fbb4423, merge it in.
2. **Issue 11.** It touches `ShieldCopy`, `BrandTokens`, the Commit S6 flow and the level names. The Safari work
   stayed out of those files.
3. **Simulator walk of what has no screenshot yet** (fake adapter; Settings › Debug has three "Simulate: Safari
   list …" buttons):
   - M9 row "Not working" + "Try again"; the "wait a few seconds" message (tap "Open Safari settings" twice
     within 15 s); Test now "rules not active" and "could not check".
   - Own sites past 10: rows say "Every browser and app" (first 10) or "Safari only".
   - Remove a Safari-only site on a paired Lockdown module: M7 → "Wait 24 hours" / "Ask partner", pending on
     M2/M8, cancel.
   - M9 outside a module's schedule window: the row now shows the real switch state, not "Off".
   - Dark, AX5 and VoiceOver on M9, the setup sheet and the M2 tip.
4. **Build number 5** in `project.yml` **and** `project.screentime.yml` (`ProjectBuildNumberTests`).
5. `scripts/verify.sh` (exit 0), then `privacy-reviewer` and `app-review-auditor` over the diff since the build 4
   archive.
6. **Archive build 5** with the "Ungoon TestFlight" scheme. Check in the archive: `PlugIns/SafariBlocker.appex`
   (extension point `com.apple.Safari.content-blocker`, App Group entitlement only, no Family Controls),
   `blocker/` with `manifest.json`, `gambling.txt`, `porn.txt`, `LICENSES.md` in the app bundle, 0 warnings.
   **Don't upload.** The owner uploads with `xcodebuild -exportArchive … -allowProvisioningUpdates` as for build 4.
   The App ID `ch.phish.ungoon.SafariBlocker` exists since the spike builds 3.1 / 3.2.
7. Log in `docs/log/` and the device checklist below for the owner.

## Device-only code (compiled, never run)
- `App/Sources/SafariBlocker/SafariContentBlockerAdapter.swift`: state read, temp file → rename → reload, previous
  file put back after a failed reload, `openExtensionsSettings`, rate limit → "wait a few seconds".
  The mapping of a rule compile error to `.rulesRejected` (WKErrorDomain 6) is a guess from the headers.
- `App/Sources/SafariBlocker/SafariViewProbeClient.swift`: the visible "Test now" Safari sheet (canary, then
  control load, then the fallback canary only when the canary opened; 10 s timeout each). After setup it is presented **on top of the setup sheet**.
- `Extensions/SafariBlocker/ContentBlockerRequestHandler.swift`: hands over `rules.json` or `fallback.json`.
- The switch read is bounded to 5 s (no answer = "Not working", never a partner alert).

## Owner device checklist for build 5 (iPhone, TestFlight)
Use sites that are on the list: `bet365.com`, `swisslos.ch`, `mycasino.ch`, `pornhub.com`. (`fc2.com` and
`readwrite.com` are held back on purpose.)
1. M9 › Safari list › **Set up** › "Open Safari settings" lands on the extension page. Turn on "Allow Extension"
   and "Allow in Private Browsing". Back in Ungoon the row turns "On" and the Safari test sheet shows for about
   1 s, then "It works."
2. German phone: do the setup texts name the two switches as iOS shows them? (The German labels are a guess.)
3. Note 09 §11 repeat: tests 1, 3, 4, 5, 11 and the page order of 12. No screenshots needed (owner, 2026-12-10).
4. Switch "Allow Extension" off in Settings, open Ungoon: row "Switched off in Settings" on the first read.
   Switch it on again: "On".
5. Tap "Open Safari settings" twice quickly: a "wait a few seconds" message, no dead button.
6. Add an 11th own site: it says "Safari only" and is blocked in Safari, not in Chrome.
7. Delete Ungoon, reinstall from TestFlight, open it once: the listed sites are blocked again without a new setup.
8. Leave the phone locked overnight with a module on, then paste any "BG" / "HEARTBEAT-BG" log lines (settles
   note 09 test 9: does the switch read work in a system background run?).

## Finish
- Commit on this branch (identity in `CLAUDE.md`), push the branch. Never force-push.
- Write `docs/log/<date>-mac-build5-archive.md`: what you fixed, what you could not verify, the checklist results.
