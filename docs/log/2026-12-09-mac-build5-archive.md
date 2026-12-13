# 2026-12-09 — Mac: build 5 archived (not uploaded), issue 11 done, `origin/round1` not merged

Branch `mac/2026-12-09-build5`. Task list: `docs/archive/MAC-HANDOFF-BUILD5.md`. Nothing uploaded, nothing deployed,
`backend/` and `api/` unchanged in this session. Nothing of build 5 has run on a phone yet.

## Not merged: `origin/round1` holds a second Safari blocker (owner decision needed)
`origin/round1` moved from fbb4423 to 6b63d69 (8b5e7b0, e444528, 6b63d69). Those commits are the NUC's own
build 5 Safari blocker (slices 1–4, never compiled in Xcode), written in parallel to the Mac's waves 1–3 on this
branch. `git merge origin/round1` conflicts in 41 files (adapter, stores, payloads, migrations, bundled lists,
catalog, `project.screentime.yml`, `scripts/verify.sh`). The merge was aborted; this branch is unchanged by it.
Build 5 is built from the Mac implementation (compiled, tested, reviewed here). **Owner: decide which Safari
implementation `round1` keeps.** The backend half matters most: both sides wrote migrations with the same file
names; only the NUC can run them on a Supabase stack.

## Issue 11 (clear block-screen wording)
- **§1 White second button.** Hearth `shieldSecondaryLabel` = `#FFFFFF`. Grey pill measured from the device
  screenshot (`assets/2026-12-08-safari-spike-ungoon-block-screen.png`, copied from the spike branch): `#6A6B6A`,
  white on it ≈ 5.4:1 (test in `DesignTokenTests`). The Plain style's second label is white too (was system blue,
  1.5:1). **B and C left alone** as the issue says; by calculation they are 3.05:1 and 3.75:1 on that grey.
  `ShieldPreview` draws a grey pill.
- **§2 Per-level button + subtitle.** `ShieldCopyRules` (UngoonCore) picks the texts of the issue table;
  `ShieldCopy.getHelp` is gone. Numbers from `RuleConstants`. `shield.paired` is one boolean in the App Group
  (written on every partner change and at launch, removed when the pairing state is not known). ShieldAction
  extension unchanged. X1 keeps the title "Get help".
- **§3 Commit.** The reason field is editable while the wait runs; "Open for 10 min" needs the wait over **and**
  ≥ 15 trimmed characters (`ModuleRuntime.canCompleteCommitOpen`). The text survives background / relaunch inside
  the 10-min window, in the local snapshot only. X1: "Start {n} wait", "Wait {n} and write a reason. Then it opens
  for 10 min."
- **§4 Levels.** Nudge shows as "Pause first" / "Erst Pause" everywhere user-facing; raw value `nudge` unchanged.
  One-line descriptions on M1, M2 (Level row), M4, the add-module sheet, P5, P6.

### Decided by the agents beyond the issue text (owner: read these)
1. Any app-written state (no opens left, locked until, request sent …) switches the second button to
   "Open Ungoon" on **every** level, so "Open after 8 seconds" never shows when no opens are left.
2. Lockdown solo / unknown slot plain subtitle: "Open Ungoon for help with the urge." / „Öffne Ungoon für Hilfe
   gegen den Drang." (the old one said "Get help").
3. S6: heading "Write your reason while you wait.", footnote "The button works when the wait is over." /
   „Öffnen geht, sobald die Wartezeit vorbei ist."; new state `S6-Cooling-Ready`.
4. "At Pause first that means a short pause." / „Bei «Erst Pause» heisst das: eine kurze Pause."
5. The button reads "Start 30 sec wait" / "Start 2 min wait" (`Fmt.duration`), not the hyphenated "2-min".
6. All German lines for 2–4 and the X1 Commit card are agent wording.

## Review fixes (Simulator walk, code review, privacy-reviewer, app-review-auditor; diff since acbaa12)
- privacy-reviewer: **pass**, no blocker or should-fix. app-review-auditor: no blocker for TestFlight.
- M2 counted only the 10 Screen Time own sites; it now counts all own sites (12 → "12 of your own sites").
- M1 "Protection repaired" banner showed after the self-check cleared a leftover shield outside a schedule
  window; a clear is no longer a repair (`ShieldDiscrepancy.restoresProtection`).
- Settings › Licences said "none"; it now opens a Licences screen with the bundled `blocker/LICENSES.md` (MIT
  lists, ESBK / Gespa attribution).
- Setup sheet: "The list stays on this phone." → "The list is never sent to {app}. {app} never learns which
  sites you visit." (D7 copy rule: own sites are in the iPhone backup).
- M9 own sites: the add field slid under the keyboard after "Add"; the list now scrolls the add row into view.
- Left open (nits): a stale Commit draft stays on disk until the next S6 start for that slot; a failed partner
  refresh mid-session keeps the last `shield.paired`; "an 8-second pause" hardcodes the article; three debug rows
  still say "Simulate: shield Get help"; the shield preview board is English only and always shows Lockdown as
  paired; in the add-module sheet the level description sits under the module name.

## Tests
- UngoonCore `swift test`: 537 tests, all pass.
- AppTests (iPhone 17, iOS 27.2, via `scripts/verify.sh`): 711 tests, 710 pass, 1 skipped (`renderAllPreviews`).
- Device spec unsigned build: succeeded. `scripts/verify.sh`: exit 0 (skipped by the script on this Mac: config
  check (no PyYAML), Supabase local stack, Deno functions).
- Simulator `B4BAACF6` (iPhone 17) runs iOS 26.3.1, below the 26.5 minimum; it cannot run the app. Use
  `7F47B1BA` (iOS 27.2). The first walk installed the working-tree build on `7F47B1BA`, replacing what was there.

## Build 5 archive
- `artifacts/archive/Ungoon-build5.xcarchive`, copied to `~/Library/Developer/Xcode/Archives/2026-12-09/`.
  Scheme "Ungoon TestFlight", Release, version 1.0 (5). **ARCHIVE SUCCEEDED**, 0 compiler warnings (only the 5
  `appintentsmetadataprocessor` lines, as before).
- `PlugIns/`: DeviceActivityMonitor, ShieldAction, ShieldConfiguration, **SafariBlocker**.
- `SafariBlocker.appex`: `ch.phish.ungoon.SafariBlocker`, extension point `com.apple.Safari.content-blocker`,
  display name "Ungoon Web Blocker", build 5, entitlements **App Group only** (no Family Controls).
- App and the three Screen Time extensions: Family Controls + `group.ch.phish.ungoon`.
- App bundle `blocker/`: `manifest.json`, `gambling.txt`, `porn.txt`, `LICENSES.md`. No "Simulate:" strings in
  the binary. Signed for development; the distribution re-sign happens at export.
- **Upload (owner):**
  `xcodebuild -exportArchive -archivePath ~/Library/Developer/Xcode/Archives/2026-12-09/Ungoon-build5.xcarchive
  -exportOptionsPlist ~/Documents/projects/ungoon/ungoon/artifacts/archive/ExportOptions-upload.plist
  -exportPath /tmp/ungoon-b5-export -allowProvisioningUpdates`
- **The owner uploaded build 5 with that command (2026-12-09 22:00): "Uploaded Ungoon TestFlight", EXPORT
  SUCCEEDED.** Two earlier tries failed with "Failed to Use Accounts" (no signed-in account with App Store Connect
  access for the team in Xcode); it worked after the owner fixed the account in Xcode › Settings › Accounts.

## Simulator walk
Screenshots: `docs/log/assets/2026-12-09-build5-*.png`.
- Seen: M9 Not set up / On + "It works." / Switched off in Settings / Not working + "Try again"; own sites 1–10
  "Every browser and app", 11th "Safari only"; removal of a Safari-only site on paired Lockdown (M7 → M8 pending →
  M2 banner → cancel); M9 and M2 outside the schedule window show the real state; dark + AX5 on M9, the setup
  sheet and the M2 tip without clipping; accessibility labels. Issue 11: shield preview per level, S6 typing
  during the wait and gating, X1 Commit card, "Pause first" + descriptions.
- **Second look after the fixes (iPhone 17, iOS 27.2):** M9 add field stays above the keyboard over three adds and
  at AX5 (`…-fix-m9-*.png`); Licences screen fine in light, dark, AX5 and German (`…-fix-licences-*.png`). Minor,
  left open: the Licences screen shows `LICENSES.md` as raw Markdown with its hard line breaks and its developer
  notes ("built by `scripts/safari-blocker/pipeline.py`", "not legal advice from counsel"); the M9 hint
  "Use just the site …" can show on an empty field after Done at AX5.
- **Not reached:** the "wait a few seconds" message (the fake turns the switch on at the first tap); Test now
  "rules not active" and "could not check" (no debug control for the probe); German shield preview on screen;
  X1 for paired Lockdown while blocked; onboarding and partner-facing level texts; real VoiceOver, Reduce Motion,
  measured hit targets.

## Could not verify (device only)
White label on the real pill and whether the longer labels fit ("Give a reason to open", „Grund angeben und
öffnen", „Partner um Öffnen bitten"); B / C readability; the pill grey in dark mode; everything under "Device-only
code" in the hand-off. Owner device checklist: `docs/archive/MAC-HANDOFF-BUILD5.md`, plus the issue 11 acceptance points.

## Open owner questions
1. Which Safari blocker implementation does `round1` keep (Mac branch or NUC commits)?
2. Simulated pairing in TestFlight: the app says "Your partner was told …" / "Ask partner to open", but build 5
   has no backend client. Block pairing in TestFlight, hide the sentences, or say so in the TestFlight notes?
3. Styles B and C: white second label too, if unreadable on the phone?
4. The block screen always says 8 seconds; the pause is a per-module value (3–30 s, no editor yet). Write the
   per-slot pause to the App Group when an editor ships?
5. ESBK / Gespa (PF-29): was the email sent? Read the Licences screen wording.
6. The agent wordings listed above (EN + DE).

## Next 3 tasks
1. Owner: upload build 5, run the device checklist, paste logs.
2. Owner + NUC: settle the `round1` divergence; NUC runs the backend SQL / Edge Function tests on a local stack.
3. NUC: fold issue 11 into the vault (05 G3 / FL-03–05, 06 S1–S3 / S6 / X1, brief F3 / levels).
