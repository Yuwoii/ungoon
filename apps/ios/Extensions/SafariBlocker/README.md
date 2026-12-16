# SafariBlocker extension (runs only with project.screentime.yml)

Built only by `../../project.screentime.yml`. Extension point `com.apple.Safari.content-blocker`; principal class
`ContentBlockerRequestHandler` (`NSExtensionRequestHandling`). Bundle ID `ch.phish.ungoon.SafariBlocker` (final,
brief D1), display name "Loggout Web Blocker". Entitlement: App Group `group.ch.phish.ungoon` only, **no** Family
Controls. Plan: `docs/specs/09 Step 7 Safari blocker.md` §6.2; decision: ADR-0003.

Job: hand Safari one file.
- `<App Group>/blocker/rules.json`, written by the app (`SafariContentBlockerAdapter`), when it is there, readable
  and not empty;
- otherwise the bundled `fallback.json`: its own canary rule only (a token the app's rule file never has, so
  "Test now" can tell "only the fallback is active"). Its bytes equal UngoonCore's
  `SafariBlockerRules.fallbackOnly` (pinned by `AppTests/SafariBlockerBundleTests.swift`).

It never parses the rules, never uses the network, never logs and never writes a file. It does not link UngoonCore;
the App Group ID, the folder and the file name are repeated in the handler and pinned by the same test.

`PrivacyInfo.xcprivacy`: no tracking, no collected data, no required-reason API (the handler reads a file size, not
a timestamp).
