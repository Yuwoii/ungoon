# ADR-0003: Safari content blocker behind a `SafariBlockerAdapter` seam, rules built on the device (shape A)

- **Status:** Proposed (owner to confirm)
- **Date:** 2026-12-09
- **Deciders:** owner (phish); drafted by the build 5 core packet
- **Context docs:** `docs/specs/09 Step 7 Safari blocker.md` §3–§7, §9.1, §11 (Mac spike 2026-12-07/08, iOS 27.2.1);
  `docs/specs/00 Product Brief.md` D5, D7; ADR-0001 (the pattern this follows)

## Context
Screen Time's web filter holds 50 domains (PF-07, PF-13). Step 7 adds a big list (about 47,000 porn and gambling
sites plus up to 500 own sites) through a **Safari content blocker extension**. That is a different framework
(SafariServices: `SFContentBlockerManager`, `SFSafariSettings`) with a different failure model from Screen Time:

- It works only in Safari and `SFSafariViewController`, not in other browsers or in-app web views.
- The app can read **one** fact, `isEnabled`, which reflects only Safari's main "Allow Extension" switch.
- The extension target exists only in the device spec (`project.screentime.yml`), so the Simulator build has no
  content blocker, and SafariServices does not compile on Linux, where `UngoonCore` is tested.

The spike on the owner's iPhone found four things the design has to carry:

1. **A reload returns "ok" while the extension is off.** Before the switch was on, reloads succeeded in 0.01–0.02 s
   and Safari never asked the extension. Success of the reload call proves nothing.
2. **Three bypasses are invisible.** "Allow in Private Browsing" off, the extension off for one Safari profile, and
   Safari's per-site "Turn Off Content Blockers" each open a listed site while `isEnabled` stays on. ManagedSettings
   cannot lock these switches.
3. **Delete + reinstall keeps the switch on but loses the rule file.** The app reads "on" while only the
   extension's fallback is loaded.
4. `openExtensionsSettings` is **rate-limited** (`SFErrorDomain` 6): a call 7 s after the previous one failed, about
   15 s worked.

## Decision
1. All content blocker access goes through `protocol SafariBlockerAdapter: Sendable` in `UngoonCore`
   (`Sources/UngoonCore/SafariBlocker/`): `state()`, `apply(_ rules: Data)`, `openSettings()`, `hasStoredRules()`.
   No Apple type crosses the seam. It is a **separate seam** from `ScreenTimeAdapter`: other framework, other
   entitlement (App Group only, no Family Controls), other states, and the Screen Time layer must keep working
   when the Safari layer is off or broken.
2. `FakeSafariBlockerAdapter` (in `UngoonCore`) serves the Simulator, previews and tests. It plays the spike
   findings: reload "ok" while off, Safari pulling the stored file when the switch goes on, the missing rule file
   after a reinstall, the Settings rate limit.
3. The real adapter and the extension live in the app project, in `project.screentime.yml` only (never
   `project.yml`), compiled with the device flag. The adapter does one system call per method; every rule around
   it is a pure value in `UngoonCore` with the clock injected:
   - `SafariBlockerRules`: builds the rule file on the device from the bundled lists, the enabled categories and
     the own sites. Deterministic bytes, so "unchanged" means **no reload**.
   - `SafariBlockerSync.plan`: reload on first launch, when the rule file is missing although the switch reads on,
     and when the bytes changed; otherwise not. "Changed" is measured against the fingerprint of the last rules
     whose reload **worked**: it is cleared before every reload and stored again only after success, so a failed
     reload, or a process killed between writing the file and the reload, is always planned again.
   - `SafariBlockerReloadGate`: never two reloads in quick succession, one retry after 2 s, then a fault.
   - `SafariBlockerSettingsThrottle`: 15 s between Settings opens.
   - `SafariBlockerTamperClassifier`: the truth table of plan 09 §7.2.
4. **Because a reload proves nothing**, "the rules are loaded" is never concluded from `apply` succeeding. The app
   relies on `isEnabled` for the switch and on the visible "Test now" check (a canary address the **last** rule of
   the built file blocks, plus a control address that must load) for the rules. The extension's bundled
   `fallback.json` has a canary of its own with a different token, never in a built file: when the built canary
   opens, "Test now" loads the fallback canary too, and "only the fallback is active" (blocked there) makes the app
   reload the rules once. The canaries are requests to the reserved host `example.com` with neutral tokens that do
   not name the app.
5. **Because three bypasses are invisible**, the partner is alerted only for the main switch: off while Ungoon
   wants the list on and the switch was on at some time before (setup was completed). **Owner decision
   2026-12-09:** this includes a module that wants the list being turned on (again) while the switch is off; an
   "on" since the list became wanted is no longer required. When the list is no longer wanted, an open switch-off
   episode ends quietly (the heartbeat says `not_set_up`; the server closes the episode without a push). A fault (reload failed, rules rejected, state call
   failed) is shown to the user only. The app and the partner copy say plainly that the Safari list is a
   Safari-only layer with gaps; the most important sites stay in the Screen Time list too (the first 10 own sites,
   the 40 gambling sites, Apple's adult filter).
6. **Rule shape A:** grouped `if-domain` rules of 5,000 `*domain` entries each,
   `url-filter` ".*", action `block`, then the canary rule last. 47k domains are 11 rules and about 0.8 MB. **Shape B** (one `url-filter`
   per domain, AdGuard style, `resource-type: document`) is the documented fallback and is not built: it also
   catches iframes, but 47k rules is the size where developers reported reload failures, and the file is about
   seven times larger.
7. **Owner decision 2026-12-09:** the Safari list blocks all day for every enabled module (its categories and own
   sites); module schedules do not shape the Safari rules, and an open session or a partner grant does not lift
   them.
8. Sites, list names and categories never leave the device (D7). The only thing that may reach the backend is the
   state (`not set up`, `on`, `off`, `fault`), and "off" only while a switch-off episode is open, so the server
   can never alert a partner for a list that was never set up or that Ungoon itself turned off. The list types in
   `UngoonCore` are not `Encodable`.

## Consequences
- + The builder, the classifier, the reload and Settings rules and the fake run in `swift test` on Linux and macOS;
  the app's stores and views hold no blocker logic.
- + The Simulator build shows every state of the M9 row and the setup flow through the fake.
- + A failure of the Safari layer cannot take the Screen Time layer down, and the other way round.
- − The real adapter, the extension and "Test now" are verified on a device only (TestFlight; no cable link).
- − The honest limits stay: no detection of the Private Browsing, per-profile and per-site switches; no coverage
  outside Safari; no iframes with shape A; no custom block page.
- − `UngoonCore` carries its own SHA-256 (no CryptoKit on Linux, no dependencies) for the rules fingerprint and the
  list checks.
- − Only iOS 27.2.1 was tested on a device; iOS 26.x and a system-launched `BGTask` are still open (plan 09 §14).

## Alternatives considered
- **Extend `ScreenTimeAdapter`:** mixes two frameworks and two failure models behind one protocol, and every fake
  and test of the Screen Time seam would have to know about Safari; rejected.
- **Ship ready-made rule JSON in the bundle:** cannot hold own sites or follow category switches; rejected. The
  bundle ships plain domain lists and the app builds the rules.
- **Shape B now:** more rules, bigger file, closer to the reported failure size; kept as the fallback.
- **Trust the reload result:** disproved by the spike (finding 1); rejected.
- **Alert the partner on a fault too:** owner rule says no (a fault is not something the user did); rejected.
- **A Safari web extension with a custom block page:** needs website-access permission and is off in Private
  Browsing by default; parked (plan 09 §3).
