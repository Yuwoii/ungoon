# Mac hand-off — Step 7 slice 0: Safari blocker spike (2026-12-07)

> **Finished — kept for history (archived 2026-12-13).** Do not run this hand-off again. All its work is merged into `main`. The MacBook is broken since about 2026-12-10; iOS builds run on GitHub Actions (`.github/workflows/ci.yml`). Current state: `README.md`, `CLAUDE.md` and vault `07 Improvement Round 1`.

**Goal:** find out on the owner's real iPhone whether a Safari content blocker can carry about 47,000 blocked sites,
which rule shape loads reliably, and what the app can see when the user switches it off. These results decide
slice 3 (app integration) and slice 4 (partner alerts). **This is a throw-away test build, not build 4.**

Plan: vault `05_Projects/Ungoon/09 Step 7 Safari blocker.md` (mirrored in `docs/specs/`). Read §4, §5.3, §6.2,
§6.3, §11 and §14 first.

## Before you start
- Branch: create `mac/2026-12-07-safari-spike` from `round1` **in a new worktree**. Never merge it into
  `round1`; we only keep the results (and later reuse the extension code in slice 3).
- The owner registers the App ID `ch.phish.ungoon.SafariBlocker` with **App Groups** ticked and
  `group.ch.phish.ungoon` assigned. If it isn't there yet, Xcode's automatic signing may create it; tell the owner
  either way.
- Build 3 is uploaded. Its phone checks (`docs/log/2026-12-06-mac-step5.md`, "On the phone") run separately in
  TestFlight. Don't install the spike over the TestFlight app on the same phone without saying so: the
  development build replaces it. Recommended order: owner does the build 3 phone checks first, then the spike.
- If Organizer's Distribute button does nothing again, use `xcodebuild -exportArchive` (see the step 5 log). The
  spike is a development build, so it shouldn't need that.

## Build the spike
1. **Extension target** `SafariBlocker` in `apps/ios/project.screentime.yml` **only** (never `project.yml`):
   - type `app-extension`, bundle id `ch.phish.ungoon.SafariBlocker`, embedded in the app's `PlugIns/`;
   - `NSExtensionPointIdentifier` = `com.apple.Safari.content-blocker`, principal class
     `$(PRODUCT_MODULE_NAME).ContentBlockerRequestHandler`;
   - entitlement: App Group `group.ch.phish.ungoon` only (no Family Controls, no Network Extension);
   - display name "Ungoon Web Blocker";
   - `beginRequest(with:)` serves `<App Group>/blocker/rules.json`; if it's missing, a bundled `fallback.json`
     with only the canary rule below. No networking, no logging of domains.
2. **Test list:** run `python3 scripts/safari-blocker/spike-domains.py <out>/spike-domains.txt` and bundle the
   file in the app (spike only). It has 100,000 lowercase domains. The first three are real and must end up blocked:
   `bet365.com`, `pokerstars.ch`, `xn--bcher-kva.de` (bücher.de).
3. **Canary rule** (always first): block `https://example.com/?ungoon-canary`
   (`"url-filter": "^https?://example\\.com/.*ungoon-canary"`). Plain `example.com` must still open.
4. **Debug screen** in the app (spike only): pick shape **A** or **B** and size **5k / 47k / 100k** (the first N
   lines of the list). It builds the JSON **on the device**, writes it atomically to the App Group
   (`rules.json.tmp` → rename), calls `SFContentBlockerManager.reloadContentBlocker(withIdentifier:)` and shows:
   build time, reload time, success or the error (domain + code), and `stateOfContentBlocker(...).isEnabled`.
   Add buttons for "Reload 20×" (with a 3 s gap; count successes), "Open setup"
   (`SFSafariSettings.openExtensionsSettings(forIdentifiers:)`) and "Test now" (load the canary URL in a hidden
   `SFSafariViewController` or the method you find works; report blocked or not).
   - Shape A: `{"trigger":{"url-filter":".*","if-domain":["*bet365.com", …]},"action":{"type":"block"}}`, with
     5,000 domains per rule.
   - Shape B: one rule per domain,
     `{"trigger":{"url-filter":"^[^:]+://+([^:/]+\\.)?bet365\\.com[:/]","resource-type":["document"]},"action":{"type":"block"}}`.
5. A BGTask hook for test 9 (state + reload inside a background run; trigger it from the debugger with
   `_simulateLaunchForTaskWithIdentifier`).
6. Archive check: `PlugIns/SafariBlocker.appex` is in the app, with the content-blocker point and the App Group.

## Tests on the owner's iPhone
Write down the iOS version first. These are §11 of note 09, in plain words for the owner:

| # | Test | Write down |
|---|---|---|
| 1 | Tap "Open setup". | Does it land on our extension's page? The exact Settings path and switch names (Allow Extension, Private Browsing, profiles). Screenshot. |
| 2 | Shape A and B at 5k, 47k and 100k: one reload each, then "Reload 20×". Also note memory if Xcode shows it. | Build time, reload time, successes out of 20, any error 4097, any extension crash. **Pick the shape.** |
| 3 | In Safari open `bet365.com`, `www.bet365.com`, `m.bet365.com/en`, `pokerstars.ch`, `bücher.de`, then `example.com` (must open). | Blocked or not. Screenshot of the blocked page (we need its wording for copy). |
| 4 | Open `bet365.com` in: Safari private tab, a link from Mail (Safari sheet), Chrome, Firefox, Instagram or Discord in-app browser, a link in WhatsApp or Telegram. | Blocked or not, per place. |
| 5 | **Hard gate.** Read `isEnabled` after: (a) switching the extension off in Settings, (b) switching it back on, (c) restarting the phone, (d) installing a newer build over it. | The value each time. Does it update at once or only after the app returns to the foreground? |
| 6 | Switch off the extension's Private Browsing setting. | Does `isEnabled` change? Is `bet365.com` open in a private tab? |
| 7 | Create a new Safari profile. | Is the extension on there? Does `isEnabled` change? |
| 8 | On a blocked page: "Turn off Content Blockers" and "Reload Without Content Blockers" (in the page menu). | Does the site open? Does anything change that the app can see? |
| 9 | Run the BGTask hook with the phone locked. | Do state and reload work, or which error? |
| 10 | "Test now" 10 times. | Blocked 10/10? |
| 11 | Switch on a VPN app (Tailscale is fine), and iCloud Private Relay if available; a DNS-over-HTTPS profile if easy. | Still blocked? |
| 12 | With Ungoon's existing protection set up (adult filter + 50 domains), open `bet365.com` (in both lists). | Which block page shows? Anything odd? |

## Done means
- The results table above filled in, in `docs/log/2026-12-07-mac-safari-spike.md`, plus the screenshots
  (blocked page, Settings path) in `docs/log/assets/` (no personal data in them).
- A clear pick: shape A or B, and the largest size that loaded 20/20.
- For each "UNVERIFIED" row in note 09 §14: verified, wrong, or still unknown.
- Commits on `mac/2026-12-07-safari-spike`, not pushed (the NUC fetches them over SSH).
- Questions for the owner: at most 3, each with a recommendation.
