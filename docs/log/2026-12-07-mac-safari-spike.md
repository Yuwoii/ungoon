# 2026-12-07 — Mac: Step 7 slice 0, Safari blocker spike

Hand-off: `docs/MAC-HANDOFF-SAFARI-SPIKE.md`. Branch `mac/2026-12-07-safari-spike` (worktree
`../ungoon-safari-spike`, from `nuc/round1` at `65c0853`). Not pushed, never merged into `round1`.

## Status
- **All 12 tests were run on the owner's iPhone (iOS 27.2.1) on 2026-12-07 and 2026-12-08.** Results table below.
- **Pick: shape A (grouped `if-domain`). Largest size that loaded 20/20: 100k** (both shapes).
- **Hard gate (test 5) passes** for the main "Allow Extension" switch. **Three ways around the blocker are
  invisible to `isEnabled`:** the Private Browsing switch, a per-profile switch-off, and Safari's per-site
  "Turn Off Content Blockers" (tests 6, 7, 8).
- **Owner decisions (2026-12-08): all three recommendations accepted** (see "Owner decisions").
- **Not done:** a screenshot of the content-blocker error page and of the extension's Settings page (three other
  screenshots arrived, see "Screenshots"); a system-launched `BGTask` run was not observed; memory was not
  measured; only iOS 27.2.1 was tested (the app's minimum is 26.5).
- **Change of plan: TestFlight instead of a development build.** The owner's iPhone cannot connect to the Mac (its
  data link is broken), so a development install is not possible. The spike went out as TestFlight internal builds
  **1.0 (3.1)** and **1.0 (3.2)** (3.2 = same code plus a log-label fix; it served test 5d, "install a newer build
  over it"). Build number 4 stays free for the real build 4. The owner uploaded both; the agent did not.
- Without a cable there is no debugger and no Xcode memory gauge. What that changed:
  - Test 9 used a **"Locked-phone test"** button instead of `_simulateLaunchForTaskWithIdentifier`: the app takes a
    background-task assertion, the owner locks the phone, and 15 s later the app reads the state and reloads. The
    spike also runs the same check whenever iOS grants the real heartbeat background run, and on its own
    `BGAppRefreshTask` (`ch.phish.ungoon.safari-spike`) if iOS ever starts it.
  - Test 2 has no memory figures.
  - Results came back through the debug screen's "Copy whole log" button; the owner pasted the log after each test.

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
| 11 | VPN, Private Relay, DNS profile | **Still blocked in every case the owner tried.** `pokerstars.ch` in Safari: blocked with a VPN app on (Tailscale or similar), blocked with iCloud Private Relay on, and an AdGuard DNS profile "does nothing" (still blocked). The canary check ("Test now", sheet) also reported blocked 1/1 during this test (20:48). |
| 12 | Both protections on the same site (`bet365.com`, in Ungoon's gambling list and the Safari list) | **They work together, and the existing protection backs up the new one.** In Safari the **content-blocker page** shows first. After "Turn Off Content Blockers" on that page, **Ungoon's block screen** (ManagedSettings) shows instead of the site. In Chrome: Ungoon's block screen, as before. Nothing odd (no blank page, no flicker, no hang). The extension rows in Settings were **not** greyed out this time (2026-12-08, after the reinstall), so that earlier observation is not reproduced and its cause stays unknown. |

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
  not established. On 2026-12-08, after the reinstall and with Ungoon's web blocking set up again, the rows were
  **not** greyed out (test 12), so it is not simply "Ungoon's web filter is on".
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

## The pick
**Shape A (grouped `if-domain`, 5,000 domains per rule), as note 09 §5.3 expected.** Both shapes loaded every time
at every size tested, so the reported failures around 45k rules did not show on iOS 27.2.1 and the choice rests on
secondary points:

| | Shape A | Shape B |
|---|---|---|
| 47k domains | 11 rules, 841 KB | 47,001 rules, 5.8 MB |
| 100k domains | 21 rules, 1.8 MB | 100,001 rules, 12.4 MB (two thirds of the 150,000-rule cap) |
| Reload at 47k / 100k | 0.95 s / 1.97 s | 0.50 s / 1.05 s |
| Reload 20× | 47k 20/20, 100k 20/20 | 100k 40/40 (47k: one reload, ok) |
| Site inside an iframe elsewhere | not caught | caught |

- A stays far from the rule cap and writes a file seven times smaller; its reload is slower but still under 2 s.
- B stays the fallback if A ever misbehaves on another iOS version. It is proven to load at 100k.
- Largest size that loaded 20/20: **100k** for both. The planned 47k has room to more than double.
- Blocking was checked with shape A at 47k (test 3, including the last entry of the list). Blocking with shape B
  was not checked site by site.

## Note 09 §14: status of the unverified rows
| Fact | Status after the spike |
|---|---|
| Reliable load of ~47k domains | **Verified** on iOS 27.2.1: A 47k 20/20, A 100k 20/20, B 100k 40/40, no error 4097, no crash seen. Not tested on iOS 26.x. |
| `if-domain` matches the URL being opened for main-frame loads | **Verified** on the device (test 3): domain, `www.`, `m.` with a path, a Punycode entry, and entry 47,000 are blocked; `example.com` opens. |
| `isEnabled` reflects Private / profile / per-site switches | **Wrong.** It reflects only the main "Allow Extension" switch. Private Browsing off, a per-profile switch-off and the per-site content-blocker switches all leave it at "on" while the site opens (tests 6, 7, 8). |
| State/reload calls work in a BGTask run | **Still unknown for a system-launched `BGTask`.** Verified one step short of it: both calls work from the background with the phone locked and protected data unavailable (test 9). |
| Not applied in Chrome/Firefox/in-app web views | **Verified** (test 4): Chrome, Firefox and an in-app browser open the site; Safari, private tabs and links from Mail are covered. |
| Blocked page wording | **Verified as read out by the owner:** "Safari can't open the page. The error was: 'The URL was blocked by a content blocker.'" Screenshot still to come. |
| Settings path; per-profile toggles | The deep link lands on the extension's own page (switches "Allow Extension" and, once on, "Allow in Private Browsing"; no path shown). Per-profile switches exist (owner). The manual path was not written down. |
| Canary "Test now" detection | **Verified with a visible Safari sheet** (10/10, and it tells on from off). **Wrong for a hidden view:** every load times out. |

## Other findings for slice 3 and 4
- A reload returns "ok" while the extension is off; success does not prove the rules are loaded.
- Safari asks the extension for the rules by itself when the switch is turned on (3–4 s later). It did not ask
  again after a restart or an app update, and the rules stayed in force after the update.
- `openExtensionsSettings` is rate-limited (`SFErrorDomain 6`); about 15 s between calls worked.
- Delete and reinstall keeps the switch on, but the rule file is gone: the app reads "on" while only the fallback
  is loaded, until it writes the rules again. Slice 3 has to rebuild the rules on first launch.
- A listed address that forwards to an unlisted one (`bücher.de` → `buecher.de`) is only blocked at the first
  address. The list pipeline (slice 2) should include known forward targets.
- For a site that is also in the ManagedSettings list, the existing block screen catches it when Safari's own
  switch is used to get past the content blocker. For the big list (Safari blocker only) nothing catches it.

## For the NUC
- Fold this log into the vault and update note 09 §11 and §14 from the tables above.
- The partner-alert design (§7) can rely on `isEnabled` for the main switch only. The three invisible bypasses
  need wording in §3 "Honest limits" and a decision (owner question 1).
- The "Test now" design needs a visible Safari sheet (owner question 2).
- The canary URL `https://example.com/?ungoon-canary` puts the app's name in a request to a third-party host
  whenever the blocker is off (privacy review). Slice 3 should use a neutral token (owner question 3).
- The spike's extension only writes its marker if the app has created the App Group folder; the slice 3 extension
  must not depend on that.
- Branch `mac/2026-12-07-safari-spike` is not pushed and must not be merged into `round1`; fetch it over SSH. The
  extension and rule-builder code can be reused in slice 3.

## Owner decisions (2026-12-08: "run with recommendations")
1. **The three bypasses the app cannot see** (Private Browsing switch, per-profile switch, Safari's per-site
   "Turn Off Content Blockers"). Decided: alert the partner only for the main switch, which the app can see; say
   plainly in the app and to the partner that the big list is a Safari-only layer with these gaps; keep the most
   important sites in the ManagedSettings list, which still blocks when Safari's switch is used.
2. **The self-check needs a Safari sheet the user sees for about a second.** Decided: accepted; run it only when
   the user taps "Test now" and once after setup, not silently on every launch.
3. **The canary address.** Decided: slice 3 uses a neutral token without the app's name.

## Screenshots (owner, 2026-12-08, in `docs/log/assets/`, scaled down)
- `2026-12-08-safari-spike-ungoon-block-screen.png` (20:59): Ungoon's own block screen, "Gambling is locked /
  Locked until 7 Jan at 20:53", buttons Close and Get help.
- `2026-12-08-safari-spike-website-not-allowed.png` (21:00): Safari's page **"Website Not Allowed: 'bet365.com' is
  a restricted…"** behind the site-settings sheet "Settings for bet365.com", with the rows Request Desktop Website,
  Use Reader Automatically, **Use Content Blockers** (on) and Open Links in Profile.
- `2026-12-08-safari-spike-manage-extensions-greyed.png` (21:01, top bar and App Store recommendations cropped):
  Safari's **"Manage Extensions"** sheet. Every switch is on and dimmed, the other app's extensions and ours alike.
  Our row is labelled **"Ungoon"**, not "Ungoon Web Blocker". Footer: "You can manage extensions further in the
  Extensions section of Safari settings."
- Still missing: the content-blocker error page ("The URL was blocked by a content blocker") and the extension's
  Settings page with "Allow Extension".

What the screenshots add:
- **The greyed-out switches follow the gambling module.** The owner saw them greyed out again right after
  switching Ungoon's gambling module on (it was locked at 20:53); before that, on the same day, they were not
  greyed out. So Ungoon's own Screen Time web restriction most likely dims Safari's "Manage Extensions" switches.
  The Settings page reached through "Open setup" still let the owner switch the extension off on 2026-12-07, when
  the rows were greyed out too. Not tested: whether the Settings switch stays usable in every such state.
- **Open point for test 12.** The owner's answer was "content-blocker page first, then Ungoon's block screen after
  Turn Off Content Blockers". The 21:00 screenshot shows Safari's own "Website Not Allowed" page for `bet365.com`
  while "Use Content Blockers" is on for that site. So which page Safari shows for a site in both lists is not
  settled: it may depend on the order in which the two protections were switched on, or on the per-site switch
  having been used. The site was blocked in every case. Recheck in the TestFlight repeat (note 09 §11).

## Before build 4 goes on the phone
- In the spike screen tap "Remove rules (canary only)" and "Clear log". The phone still has spike build 3.2, the
  extension switched on and the 47k test list loaded.
- Paste the log once more if lines starting with "BG" or "HEARTBEAT-BG" have appeared: that would settle the last
  unknown of test 9.
- Two screenshots are still wanted: the content-blocker error page and the extension's Settings page.

## Next 3 tasks
1. Owner: the two missing screenshots; paste the log if "BG" lines appear.
2. NUC: fold the results into note 09 (§3, §7, §11, §14) and plan slice 1 (UngoonCore rule builder, shape A).
3. Mac, later: a second look at test 9 if a real background run shows up in the log, and one run on iOS 26.x if a
   device or a fixed data link becomes available.
