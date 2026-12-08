# 2026-12-07 — Mac: Step 7 slice 0, Safari blocker spike

Hand-off: `docs/MAC-HANDOFF-SAFARI-SPIKE.md`. Branch `mac/2026-12-07-safari-spike` (worktree
`../ungoon-safari-spike`, from `nuc/round1` at `65c0853`). Not pushed, never merged into `round1`.

## Status
- **Built and archived.** The 12 iPhone tests are **in progress**; the results table below is filled in as the owner
  runs them.
- **Change of plan: TestFlight instead of a development build.** The owner's iPhone cannot connect to the Mac (its
  data link is broken), so a development install is not possible. The spike goes out as TestFlight internal builds
  **1.0 (3.1)** and **1.0 (3.2)** (same code; 3.2 exists only for test 5d, "install a newer build over it"). Build
  number 4 stays free for the real build 4. The owner uploads; the agent does not.
- Without a cable there is no debugger and no Xcode memory gauge. What that changes:
  - Test 9 uses a **"Locked-phone test"** button instead of `_simulateLaunchForTaskWithIdentifier`: the app takes a
    background-task assertion, the owner locks the phone, and 20 s later the app reads the state and reloads. The
    spike also runs the same check whenever iOS grants the real heartbeat background run, and on its own
    `BGAppRefreshTask` (`ch.phish.ungoon.safari-spike`) if iOS ever starts it.
  - Test 2 has no memory figures.
  - Results come back through the debug screen's "Copy whole log" and "Share log file" buttons.

## What was built
- **Extension target `SafariBlocker`** in `apps/ios/project.screentime.yml` only: `app-extension`, bundle ID
  `ch.phish.ungoon.SafariBlocker`, point `com.apple.Safari.content-blocker`, principal class
  `SafariBlocker.ContentBlockerRequestHandler`, display name "Ungoon Web Blocker", entitlement App Group
  `group.ch.phish.ungoon` only. `project.yml` is untouched.
- **`Extensions/SafariBlocker/ContentBlockerRequestHandler.swift`** serves `<App Group>/blocker/rules.json`, or the
  bundled canary-only `fallback.json` if that file is missing or unreadable. No parsing, no networking. Spike only:
  it writes `blocker/served.txt` (a count, a time, "rules" or "fallback") so the app can show when Safari last asked
  for the rules.
- **Spike code** in `apps/ios/Spike/SafariBlocker/` (compiled only by the device spec, flag `UNGOON_SAFARI_SPIKE`):
  - `SafariSpike.swift`: rule builder (shapes A and B, canary first), atomic write (`rules.json.tmp` → `rename`),
    reload, state, the log, the background checks.
  - `SafariSpikeProbe.swift`: "Test now", an `SFSafariViewController` (hidden child, or a sheet) whose
    `didCompleteInitialLoad` result says blocked or loaded.
  - `SafariSpikeView.swift`: the debug screen, reached from Settings › Debug › "Safari blocker spike".
- **Test list.** `scripts/safari-blocker/spike-domains.py` writes `Spike/SafariBlocker/spike-domains.txt`
  (100,000 domains, gitignored, bundled in the app for the spike only).
- **Info.plist.** `BGTaskSchedulerPermittedIdentifiers` now lists `ch.phish.ungoon.heartbeat` and
  `ch.phish.ungoon.safari-spike` in the device build (checked in the generated plist).

## Checks on the Mac
- Device build (Debug, generic iOS, unsigned): **0 errors, 0 compiler warnings.**
- `UNGOON_SIM="iPhone 18 Pro" scripts/verify.sh` on the branch: **passes** (the Simulator spec does not see the spike).
- `swift-format` and SwiftLint: no warnings in the new files.
- The built app holds `PlugIns/SafariBlocker.appex` with the content-blocker point, `fallback.json` and
  `spike-domains.txt`.
- **Rule JSON accepted by WebKit on macOS** (`WKContentRuleListStore.compileContentRuleList`, the same compiler
  family Safari uses; this is not the iPhone result):

  | Shape | Size | Rules | JSON size | Compiles on the Mac |
  |---|---|---|---|---|
  | A | 5k | 2 | 89 KB | yes |
  | A | 47k | 11 | 841 KB | yes |
  | A | 100k | 21 | 1.8 MB | yes |
  | B | 5k | 5,001 | 622 KB | yes |
  | B | 47k | 47,001 | 5.8 MB | yes |
  | B | 100k | 100,001 | 12.4 MB | yes |

## Archives (not uploaded by the agent)
- `artifacts/archive/Ungoon-spike-3.1.xcarchive` and `Ungoon-spike-3.2.xcarchive` (gitignored): scheme
  "Ungoon TestFlight", **ARCHIVE SUCCEEDED**, 0 compiler warnings. Each holds `PlugIns/SafariBlocker.appex` with
  the content-blocker point, signed with the App Group entitlement only.
- The build number is passed on the command line (`CURRENT_PROJECT_VERSION=3.1` / `3.2`); the specs still say 3.
- The owner said the App ID `ch.phish.ungoon.SafariBlocker` was already registered. Automatic signing found it.
- Upload (owner): `xcodebuild -exportArchive -archivePath <worktree>/artifacts/archive/Ungoon-spike-3.1.xcarchive
  -exportOptionsPlist <worktree>/artifacts/archive/ExportOptions-upload.plist -exportPath /tmp/ungoon-spike-3.1
  -allowProvisioningUpdates` (the same fallback as build 3).

- **Build 1.0 (3.1) uploaded by the owner** on 2026-12-07 at 20:49 with that command: "Upload succeeded", no
  errors or warnings. Build 3.2 (same code plus the Reload 20× label fix) was uploaded by the owner at 21:34 the same way, for test 5d.

## Privacy review (privacy-reviewer agent, before the upload)
- **No blockers.** No networking in the new code apart from the two `example.com` probe loads; the log holds
  counts, times, on/off state and error codes; heartbeat and partner payloads are untouched; `project.yml` is
  untouched.
- Kept as it is for the spike, and raised for slice 3 (see "For the NUC"): the canary URL carries the app's name.
- Before build 4 goes on the phone: tap "Remove rules (canary only)" and "Clear log" in the spike screen, so the
  test files don't stay in the App Group and the app's documents.

## Results on the owner's iPhone (TestFlight build 1.0 (3.1))
iOS version: **27.2.1**.

| # | Test | Result |
|---|---|---|
| 1 | "Open setup" | **Works.** It lands directly on the extension's own page, which shows the app name "Ungoon" and one switch, **"Allow Extension"**. Switching it on makes a second switch appear, **"Allow in Private Browsing"**. The page shows no path (no back-button trail). Nothing about profiles is shown there. `isEnabled` read "on" after the owner switched it on and still "on" after returning to the app. Screenshot: pending. |
| 2 | Shapes A and B at 5k / 47k / 100k | **Both shapes load at every size, up to 100k.** Single reloads all "ok" (table below); the extension was asked for the rules on every reload; no error 4097; no crash seen. **Reload 20×: A 47k 20/20** (mean 0.95 s, slowest 0.96 s), **A 100k 20/20** (mean 1.97 s, slowest 2.01 s), **B 100k 40/40** (mean 1.05 s, slowest 1.11 s). Not run at 20×: 5k (both shapes) and B 47k; the larger sizes passed. No memory figures (no Xcode on this phone). Shape A reloads take about twice as long as shape B at the same size, but both stay at or under 2 s. |
| 3 | Blocking in Safari (shape A, 47k) | **All as expected.** Blocked: `bet365.com`, `www.bet365.com`, `m.bet365.com/en`, `pokerstars.ch`, `bücher.de` (Punycode entry), the canary `example.com/?ungoon-canary`, and `achdjlncc48.org` (entry 47,000, the last one loaded). Opens: `example.com`. Not blocked by us: `fndild86.ch` (entry 100,000, outside the 47k) showed Safari's "server can't be found" page, which is what a non-existent address shows without a rule. **Blocked page, as the owner read it out:** "Safari can't open the page. The error was: 'The URL was blocked by a content blocker.'" (exact punctuation to be confirmed by a screenshot). |
| 4 | Other places | **As the plan expects** (tested with `bücher.de`, which is only in the Safari blocker's list). Blocked with the content-blocker page: Safari private tab, link from Mail. Opens (not covered): Chrome, Firefox, in-app browser (Instagram or Discord). Link in WhatsApp or Telegram: "as expected"; the owner did not say whether the app handed it to Safari. First round with `bet365.com`: blocked everywhere, but in Chrome, Firefox and the in-app browsers it was Ungoon's existing ManagedSettings block screen, because that domain is in both lists. |
| 5 | **Hard gate:** `isEnabled` after each change | **Passes: the app sees every change, on its first read after it comes back to the foreground.** (a) Extension switched off in Settings: "off" on the first read, 7 s after leaving the app; `bücher.de` then opens. (b) Switched back on: "on" on the first read; Safari asked the extension for the rules by itself 3 s after the switch, and `bücher.de` was blocked again without the app reloading. (c) Phone restarted: "on". (d) Build 3.2 installed over 3.1 from TestFlight: "on". After the restart and after the update Safari did **not** ask the extension again (`served` stayed at 91); whether the old rules still block after an update is checked at the start of test 6. Reads happen only while the app runs, so "does it update while the app is closed" is test 9. |
| 6 | "Allow in Private Browsing" switched off | **The app cannot see it.** `isEnabled` stays "on". `bücher.de` then **opens in a private tab** and stays blocked in a normal tab. So this switch is a way around the blocker that `isEnabled` does not report. Also checked here: after the update to build 3.2 the rules were still in force (`bücher.de` blocked before any reload). |
| 7 | New Safari profile | **On by default, but a per-profile switch-off is invisible to the app.** A new profile ("Test") has an Extensions section with "Ungoon Web Blocker" already on; `bücher.de` was blocked there (owner's "yes", read as blocked) and `isEnabled` read "on". With the extension switched **off for that profile only**: `bücher.de` **opens** in the Test profile, stays blocked in the normal profile, and `isEnabled` still reads **"on"**. Owner's note (2026-12-08): Settings shows an "Allow Extension" switch for each profile. |
| 8 | Safari's per-site switches on a blocked page | **They open the site and the app cannot see it.** The page menu has **"Turn Off Content Blockers"**; tapping it opens the blocked site (`bücher.de`, `pokerstars.ch`). The item then reads **"Turn On Content Blockers"**, and tapping that blocks `pokerstars.ch` again at once. **Website Settings › "Use Content Blockers"** exists and behaves the same way. `isEnabled` stays "on" throughout. The owner saw no "Reload Without Content Blockers" item. Side note: `bücher.de` forwards to `buecher.de`, which is not in the test list, so once the blocker was off for that visit the forwarded site stayed reachable after switching it back on; that is a list matter (forward targets need their own entries), not a Safari delay. |
| 9 | State and reload with the phone locked (2026-12-08, build 3.2) | **Both work from the background with the phone locked**, with one limit: this was not a `BGTask` launch. Method without a debugger: the app takes a background-task assertion, the owner locks the phone, and 15 s later the app runs the check. Run with the 47k list (shape A): `protectedDataAvailable=false`, app state background, `isEnabled` "on", **reload ok in 1.06 s**, and the extension was really asked (`served` went from 1 to 2 at that second and it served the rule file, so the file in the App Group is readable under lock). An earlier run without a rule file also returned "on" and "ok". **Still unknown:** the same calls inside a system-launched `BGAppRefreshTask`. The spike's own task is scheduled ("BG test scheduled", 20:28) and the heartbeat hook is in place; if iOS grants a run, the log will show `BG` or `HEARTBEAT-BG` lines. |
| 10 | "Test now" canary | **Works 10/10 with a visible Safari sheet; the hidden variant does not work.** Sheet (an `SFSafariViewController` presented and dismissed without animation, about 1 s per check): extension on → canary **blocked 10/10** (`didCompleteInitialLoad` = false) and the control `example.com` loaded; extension off → canary **loaded** and control loaded. So the check tells on from off. Hidden (child view controller at alpha 0.02 behind the other views): **every load timed out after 12 s**, canary and control alike, on or off, so it reports nothing. The canary check therefore needs a Safari sheet the user can see for a moment. |
| 11 | VPN, Private Relay, DNS profile | **Still blocked in every case the owner tried.** `pokerstars.ch` in Safari: blocked with a VPN app on (Tailscale or similar), blocked with iCloud Private Relay on, and an AdGuard DNS profile "does nothing" (still blocked). The owner answered "yes, yes" for the VPN and Private Relay steps; the "Test now" line with the VPN on is taken from the final log. |
| 12 | Both protections on the same site (first evidence, from test 4) | In Safari and from Mail, `bet365.com` shows the **content-blocker page**, not Ungoon's block screen: the Safari blocker acts first. Outside Safari the ManagedSettings block screen shows as before. Full test: pending. |

Single reloads (iPhone, iOS 27.2.1, build time = JSON built and written on the device):

| Shape | Size | Rules | JSON | Build | Reload | Result |
|---|---|---|---|---|---|---|
| A | 5k | 2 | 89 KB | 0.05 s | 0.14 s | ok |
| A | 47k | 11 | 841 KB | 0.06 s | 0.94 s | ok |
| A | 100k | 21 | 1.8 MB | 0.07 s | 1.96 s | ok |
| B | 5k | 5,001 | 622 KB | 0.06 s | 0.08 s | ok |
| B | 47k | 47,001 | 5.8 MB | 0.09 s | 0.50 s | ok |
| B | 100k | 100,001 | 12.4 MB | 0.16 s | 1.04 s | ok |

Notes on test 2:
- **A reload reports "ok" while the extension is switched off.** Before the owner allowed the extension, two
  reloads returned success in 0.01–0.02 s and the extension was never asked (`served: never`). So a successful
  reload does not prove that Safari loaded the rules; only `isEnabled` plus a block test does.
- Switching "Allow Extension" on made Safari ask the extension for the rules at once (first `served` entry, about
  4 s after the switch), without the app doing anything.
- The six single reloads ran within 40 s of each other and none was ignored.
- **"Open setup" has a rate limit.** During test 5 a third `openExtensionsSettings` call 7 s after the second
  failed with `SFErrorDomain 6` (`SFErrorMaximumAttemptsExceeded`), eight taps in a row, and nothing opened. It
  worked again 15 s after the previous successful call. Earlier calls 19 s or more apart all worked. Slice 3 must
  handle this error (for example, ask the user to wait a few seconds) instead of showing a dead button.
- **Owner observation: the extension rows in Settings are greyed out.** On the Safari extensions page in Settings
  the owner cannot tap our extension or any other; only the app's "Open setup" deep link reaches the switch. Cause
  not established (Ungoon's Screen Time web filter was active on this phone at the time). To be narrowed down in
  test 12.
- **Deleting and reinstalling the app keeps the switch.** Between 2026-12-07 and 2026-12-08 the owner deleted
  Ungoon and installed build 3.2 again. The App Group files were gone (log and rule file started from scratch),
  but "Ungoon Web Blocker" was **on by itself**: the very first read said "on" before the owner opened Settings.
  So "never set up" and "on" cannot be told apart by a fresh install alone, and after a reinstall the extension
  serves only the fallback until the app writes the rules again.
- **Extension bug in the spike (agent's):** `served.txt` is only written if the App Group's `blocker` folder
  exists, and only the app creates it ("Build + reload"). After the reinstall the log therefore said
  "served: never" although the extension was probably asked. Slice 3: the extension should not depend on the app
  having created the folder.
- **Label mistake in build 3.1 (agent's bug):** the "Reload 20×" log line prints the pickers, not the file on
  disk. Both 20× runs in the first log reloaded the B 100k file (it was the last one built); the line that says
  "A 100k" is wrong. Fixed in the 3.2 archive.
