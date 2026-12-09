# Mac hand-off: build 5 (Safari content blocker + issue 11)

Written 2026-12-09 by the NUC orchestrator. For a Claude session on the Mac (`~/Documents/projects/ungoon/ungoon`).
The NUC part (slices 1, 2, 4 and the slice 3 code) is done and on `round1` / `nuc/round1` (commit `e444528` or
later). Nothing in slice 3 has been compiled with Xcode yet: you are the first compiler.

## 0. Merge
1. Commit or stash your issue 11 work in progress first.
2. `git fetch origin && git merge origin/round1` (or the pushed `nuc/round1`). The only expected overlap with
   issue 11 is `apps/ios/App/Resources/Localizable.xcstrings`: it is JSON, so merge by keeping **both** sides'
   keys (NUC added ~32 Safari keys after "Web blocking" and `push.web_blocker_off`). Validate with
   `python3 -m json.tool` afterwards.
3. Never merge `mac/2026-12-07-safari-spike`.

## 1. Issue 11 (yours, unchanged)
`docs/issues/11-clear-block-screen-wording.md` — white secondary label, per-level button + subtitle, Commit S6
reason typed during the wait, "Pause first" rename (user-facing only), level descriptions. The NUC did not touch
those paths.

## 2. Compile + run slice 3
`cd apps/ios && xcodegen generate` (Simulator) and `xcodegen generate --spec project.screentime.yml` (device).
Both must build. Fix compile errors in place and list them in your log note.

Files written on Linux and never compiled (highest risk first):
- `App/Sources/SafariBlocker/SafariContentBlockerAdapter.swift` (behind `UNGOON_FAMILY_CONTROLS`; completion-
  handler forms of `SFContentBlockerManager.getStateOfContentBlocker` / `reloadContentBlocker` and
  `SFSafariSettings.openExtensionsSettings`, copied from the spike; `rename(2)`; SFErrorDomain code 6 → rate limit)
- `App/Sources/SafariBlocker/SafariViewTestRunner.swift` (flag; `SFSafariViewController` sheet)
- `App/Sources/SafariBlocker/SafariBlockerMetaStore.swift` (App Group store behind the flag)
- `App/Sources/SafariBlocker/BundledSafariBlockerLists.swift` (`nonisolated struct Manifest`: check Swift 6.2.4
  accepts the decoding from a nonisolated context)
- `App/Sources/SafariBlocker/SafariBlockerController.swift` (`@concurrent private static func build`)
- `App/Sources/Features/Modules/SafariListStore.swift`, `M9SafariListSection.swift`, `M9WebBlockingView.swift`,
  `WebBlockingStore.swift`, `ModuleDetailStore.swift`, `App/Sources/Model/AppModel.swift`,
  `App/Sources/Environment/AppEnvironment.swift`, `PreviewData.swift` (uses `ReflowRow`, `SecondaryButton`,
  `StatusBanner(actionTitle:action:)`, `FitOrScroll` from their source signatures)
- `Extensions/SafariBlocker/ContentBlockerRequestHandler.swift`, `fallback.json`, `InfoPlist.xcstrings`,
  `Entitlements/SafariBlocker.entitlements`; target `SafariBlocker` in `project.screentime.yml` only.

Then: AppTests (incl. `SafariBlockerControllerTests`, `WebBlockingStoreTests`) and `swift test` in UngoonCore.
Previews of M9 (Safari section, setup sheet, browser tip) at default size, AX5 and dark mode.

Check in the built product:
- `Ungoon.app` contains `porn.txt`, `gambling.txt`, `manifest.json`, `porn-license.txt` (in `blocker/` or at the
  root; the loader tries both). Without them the Safari list is empty.
- `PlugIns/SafariBlocker.appex` exists, its display name is "Ungoon Web Blocker" (German: "Ungoon Web-Blocker").
- `project.yml` (Simulator) still has no extension targets and no entitlements.

## 3. Version
Raise `CURRENT_PROJECT_VERSION` to `"5"` in **both** `project.yml` and `project.screentime.yml`.

## 4. Device checks (note 09 §11, TestFlight part, plus issue 11)
Record the iOS version first. Use a German phone language once for the Settings labels: the app copy guesses
„Erweiterung erlauben" / „Beim privaten Surfen erlauben" — write down the real German labels.
1. Turn on Porn (or Gambling) → M9 shows the Safari section → setup sheet → "Open Settings" → switch on
   "Ungoon Web Blocker" → back in the app ~4 s later the "Test now" sheet runs once by itself → "blocking".
2. A listed site in Safari shows Safari's "content blocker" page. **Screenshot it** (the missing build 4 one).
3. Switch the extension off in Settings → M9 shows "switched off"; with a partner paired the partner gets
   "…Safari website list was switched off" (only after the backend deploy, see §6). On again → "restored".
4. "Test now" with the switch off → "not blocking". Tap "Open Settings" twice within 15 s → rate-limit message.
5. Delete + reinstall the app with the switch left on → first launch rebuilds the rules; "Test now" → blocking
   (not "backup only").
6. Add 11 own sites → the first 10 added also block in other browsers/apps, the 11th Safari only. Removing one of
   the 10 goes through the waiting period.
7. Other-browser tip in Porn/Gambling setup → "Pick browsers" opens the app picker.
8. Lock the phone for a while → heartbeat still carries the state (backend log shows `web_blocker_state`).
9. Issue 11 device checks (in the issue file) + contrast of the white label on the grey pill.

## 5. Archive
Archive build 5 from `project.screentime.yml` (team ID passed at generate/build time, never in git). The owner
uploads to TestFlight. **Do not hand it to testers before the backend deploy (§6).**

## 6. Backend deploy (owner decision, NUC runs it)
The hosted Edge Functions reject unknown fields, so a build 5 heartbeat (`web_blocker_state`) and the
`web_blocker_off` tamper report would fail against today's server → false "phone went quiet" alerts. Before
testers get build 5 the NUC must deploy (owner asks first): migrations `20261205000100`, `20261209000100`,
`20261209000200`, then the Edge Functions (`heartbeat`, `tamper-report`, `tamper-watchdog` and the others that
bundle `_shared/push.ts`). Testing on your own phone before the deploy is fine; expect heartbeat errors.

## 7. Close-out
`docs/log/YYYY-MM-DD-mac-build5.md`: compile fixes, test results, device results with iOS version, German
labels, screenshots in `docs/log/assets/`, open issues. Commit on a `mac/` branch and push to GitHub; the NUC
folds it in.
