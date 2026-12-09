# ADR-0003: Safari content blocker behind a `SafariBlockerAdapter` seam, rule shape A

- **Status:** Proposed (owner to confirm)
- **Date:** 2026-12-09
- **Deciders:** owner (phish); drafted by the swift-core-engineer agent (build 5, WP1)
- **Context docs:** `docs/specs/09 Step 7 Safari blocker.md` §3–§7, §9.1, §10, §13; brief D6/D7; ADR-0001

## Context
Step 7 adds a big website list (~42k porn domains from the careful list + ~4,820 Swiss gambling domains + up to 500
own sites) that Screen Time cannot hold (`ungoon.web` takes 50 domains, PF-13). The chosen layer is a Safari
**content blocker** extension (`ch.phish.ungoon.SafariBlocker`): the app builds the rule JSON on the device, writes it
to the App Group (`group.ch.phish.ungoon/blocker/rules.json`) and asks Safari to reload; the extension only hands the
file to Safari. Its APIs (`SFContentBlockerManager`, `SFSafariSettings`) only exist on iOS, the extension needs the
device spec, and the Mac spike (2026-12-07/08, iOS 27.2.1, note 09 §9.1) found behaviour the API must absorb:

1. A reload returns "ok" even while the extension is off (Safari never asks then). Success proves nothing.
2. Safari pulls the rules by itself 3–4 s after the switch goes on, but not after a restart or an app update.
3. Delete + reinstall keeps the switch on but the rule file is gone: the extension serves its fallback (own canary only)
   while `isEnabled` reads on.
4. The extension must not depend on the app having created the App Group `blocker/` folder.
5. `openExtensionsSettings` is rate-limited (`SFErrorDomain` 6): ~15 s between calls worked, 7 s failed.
6. `isEnabled` sees only the main "Allow Extension" switch (read correctly on the first read after each change,
   device test 5). Private Browsing, per-profile and per-site switches are invisible.
7. A hidden `SFSafariViewController` cannot test the rules (every load times out); a visible sheet can (10/10).

## Decision
1. All content-blocker access goes through `protocol SafariBlockerAdapter: Sendable` in `UngoonCore`
   (`SafariBlocker/`), phrased in Ungoon terms: `state()`, `currentRules()`, `writeRules(_:)`, `reload()`,
   `openSettings()`. No Apple types cross the seam. It is separate from `ScreenTimeAdapter` (different framework,
   different failure model).
2. `SafariBlockerState` = `notSetUp`, `on`, `off`, `fault(SafariBlockerFault)`; its `wireValue`
   (`SafariBlockerStateKind`: `not_set_up`, `on`, `off`, `fault`) is the heartbeat enum `web_blocker_state`
   (`WireWebBlockerState` in `Privacy/Payloads.swift`). The fault detail (`state_call_failed`, `reload_failed`,
   `write_failed`) stays on the device.
3. Write + reload is one shared path, `applyRules(_:lastAppliedDigest:retryDelay:)` (protocol extension): skip only
   when the new bytes' SHA-256 equals the digest of the last **successful** reload (stored in `blocker/meta.json`,
   `SafariBlockerMeta.appliedRulesDigest`) and the file still holds them; otherwise write atomically, reload, retry
   once after 2 s, on a second failure put the previous file back as "last good" (or delete the new file when there
   was none) and report `fault`. Equal file bytes alone never count as "unchanged" (review H3, 2026-12-09): a process
   killed between write and reload, or a failed reload, would otherwise be lost for good. A missing file never
   equals the new bytes, so the same call rebuilds the rules on first launch after a reinstall (finding 3). The
   app also marks `rules.json` excluded from backup (rebuildable, holds the own sites). Reload success is never read as "rules active"
   (finding 1); only `state()` plus the visible "Test now" sheet tell that (finding 7).
4. "Switched off" vs "never set up" vs "fault" is decided by the pure `SafariBlockerTamperClassifier` (note 09
   §7.2 truth table) from a small stored `SafariBlockerRecord` (last definite state, partner alert open), the state
   read and `expectedEnabled`. The partner is told only when the main switch goes from on to off while Ungoon wants
   the blocker on (finding 6); a fault is user-only; restore is a quiet signal after an alert. The heartbeat value
   is `off` only in that alerted case, so the server rule (`off` → open episode) and the device agree. The switch is
   read on every check, even with a standing write/reload fault (a fault is reported only while the switch reads on,
   so a real switch-off is never hidden, review M1); a run that cannot read `meta.json` leaves `web_blocker_state`
   out of the heartbeat instead of sending `not_set_up` (which would close an open episode, review M2).
5. Rule **shape A** (owner decision 2026-12-08): grouped rules
   `{"trigger":{"url-filter":".*","if-domain":["*a.com",…]},"action":{"type":"block"}}` with at most 5,000
   domains each, then the built-rules canary as the **last** rule (Safari compiles the file as a whole, so a blocked
   canary proves this file is loaded). `SafariBlockerRules.build` normalises (IDNA → Punycode, lowercase, `www.`/`*.` stripped,
   `DomainValidator`), de-duplicates, drops subdomains of listed parents, sorts by bytes and writes the JSON by hand,
   so the same input gives the same bytes. `example.com` is never listed (it carries the "Test now" control load).
   **Shape B** (one `url-filter` per domain with `resource-type: document`) is the documented fallback only, not
   built.
6. Two canaries on a reserved domain with neutral tokens, never the app's name (owner decision 3): the built rules
   end with `https://example.com/?cb-7b1f3c`; `SafariBlockerRules.fallbackJSON`, byte-equal to the extension's
   bundled `fallback.json` (served when the App Group file is missing or unreadable, finding 4), holds only its own
   `https://example.com/?cb-fb-2e94d0` (review H2, 2026-12-09). "Test now" loads the built canary and the control
   page; when the built canary opened it also loads the fallback canary, so it tells "blocking" (full list) from
   "backup rules only" (`SafariBlockerTestResult.backupOnly`: M9 says so and the app forces a rebuild + reload) and
   "not blocking". "Nothing enabled" builds the built canary only.
7. `openSettings()` is guarded by `SafariSettingsOpenLimiter` (15 s, every call that reaches the system counts; a
   call refused by the limiter itself does not); the real adapter also
   maps `SFErrorDomain` 6 to `.settingsRateLimited(retryAfter:)` so the UI can say "wait a few seconds" (finding 5).
8. `FakeSafariBlockerAdapter` (actor) is the default for the Simulator, previews and tests. It models findings 1–3
   and 5: scenarios `notSetUp` / `on` / `off` / `fault`, reload "ok" while off, Safari pulling the file on switch-on,
   `simulateReinstall()` (file gone, fallback served), scripted reload / write / Settings failures.
9. The real `SafariContentBlockerAdapter` lives in the app target, compiled only with the device spec
   (`project.screentime.yml`), like ADR-0001. No domain, list or category ever leaves the device or appears in a
   log line (D7): logs carry counts, times, error codes and the list version only.

## Consequences
- + The rules, the truth table and the fake are built and tested on the NUC (`swift test`) before the Mac compiles
  slice 3; the extension stays a dumb file server (no parsing, no memory spike).
- + Shape A keeps 47k domains at 11 rules (~1 MB), 100k at 22 rules (~2 MB), far below WebKit's 150,000 rules.
- + Deterministic bytes plus the stored digest of the last successful reload make "unchanged → no reload" exact,
  which also avoids two reloads in quick succession.
- − Shape A does not block a listed site embedded as an iframe elsewhere (note 09 §3.4); its reload is slower than
  B's (~2 s at 100k on the spike phone).
- − Silent bypasses (Private Browsing, profile, per-site switches) stay invisible; copy says so (note 09 §3, §7.2).
- − `on` after a reinstall cannot be told from "rules loaded" without the visible test; the app rebuilds on launch.
- − Building is not free: on the NUC (x86_64 Linux) 47k + 500 own sites took 1.7 s in a debug build and 0.33 s
  optimised, 100k 3.8 s / 0.62 s (2026-12-09; phone numbers still to measure). The app builds off the main actor
  and only when the input changed.

## Alternatives considered
- **Shape B (per-domain `url-filter`):** also blocks iframes and reloaded faster on the spike (100k 40/40, ~1 s), but
  47k rules sits where developers reported reload failures (FB16477099) and the file is ~7× larger (5.8 MB at 47k).
  Kept as the fallback if A misbehaves on another iOS version.
- **Two extensions (Porn / Gambling + own):** more Settings switches to turn on and to watch; only if one extension
  fails to load.
- **Shipping pre-built rule JSON:** own sites and per-category switches would need several files; building on the
  device from the plain lists keeps one source and a small bundle.
- **Classifying in the real adapter:** "never set up" and "restore" need memory and owner rules that must be
  testable on Linux; kept in UngoonCore.
