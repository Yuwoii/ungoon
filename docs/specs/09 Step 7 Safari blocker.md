---
type: plan
status: draft
created: 2026-12-07
updated: 2026-12-13
project: Ungoon
aliases: ["Step 7 Safari blocker", "Safari content blocker plan"]
tags: [ungoon, roadmap]
---
# Step 7: Big website list through a Safari content blocker

> [!summary] What this is
> Plan written 2026-12-07; built in build 5 (2026-12-09) and on TestFlight since then (see "Build status" below). The owner chose a **Safari content blocker** for Step 7 on 2026-12-07. The Apple URL filter plan in [[08 Step 7 URL filter]] is **deferred to a later update** and is not argued again here. This note reuses its list sources, list pipeline (§5), the "careful" porn list choice (§13 answer 2) and the partner-alert answers (§13 "Owner answers 2026-12-07").
> Research and sources: [[research/round1/safari-blocker]]. Earlier context: [[research/round1/web-blocking]], [[research/platform-facts]] (PF-07, PF-13..16), [[07 Improvement Round 1]] Step 4, repo `apps/ios/project.screentime.yml`, `apps/ios/App/Sources/ScreenTime/*`, `backend/supabase/migrations/20261203000100_core_schema.sql`.
> Facts are marked **verified** (source in the research note) or **UNVERIFIED**. Nothing is bought.

> [!warning] Correction 2026-12-12 (build 7 two-phone test): the switch is greyed out while a Screen Time web filter is on
> This note said the Safari extension switch "can be switched off, and Ungoon cannot lock the switch". On the owner's iPhone in the build 7 test (2026-12-12, iOS 26 as reported; repo `docs/log/2026-12-11-build7-phone-test.md`), **iOS greys out the Safari extension switches while a Screen Time web-content filter is active**, i.e. whenever any enabled module has a web filter (e.g. Gambling at any level, or Porn's adult filter). Checklist step 9 ("switch the extension off") could not be done. This is **iOS behaviour, not something {{APP}} sets**, and it is stronger than assumed. **✅ Decided 2026-12-12 (owner):** correct the spec (§1, §3, §6.4, §7.2, §11, §14); keep the switch-off alert for the case when no web filter is on; add the setup prompt and the "Open Safari extension settings" button ([[04 PRD]] WB-7). Still **UNVERIFIED**: whether the per-site "Turn Off Content Blockers" and per-profile switches are greyed out too, and whether this holds on every iOS version (the 2026-12-08 spike on iOS 27.2.1 saw the "Manage Extensions" switches dimmed but could still switch off through the extension's own Settings page, §9.1).

> [!important] Build status 2026-12-13
> Slices 1–4 were **built** 2026-12-09 (Mac, branch `mac/2026-12-09-build5`, plus the NUC fix round `ca6dd96`) and are merged into `main`: §9. Build 5 was uploaded to TestFlight on 2026-12-09, and the blocker is in every build since (builds 6–8). It has run on phones: the build 7 two-phone test (2026-12-12, repo `docs/log/2026-12-11-build7-phone-test.md`) found the greyed switch (correction above). The backend part was deployed to the hosted project on 2026-12-10 with build 6. Results of the build 5 device checklist (§11, TestFlight part) are not recorded. Owner decisions of 2026-12-09: §13.

> [!important] Spike done 2026-12-08 (slice 0, Mac + owner's iPhone, iOS 27.2.1)
> All 12 device tests ran on 2026-12-07 and 2026-12-08 (TestFlight internal builds 1.0 (3.1) and 1.0 (3.2), not a development build). Log: `docs/log/2026-12-07-mac-safari-spike.md` on branch `mac/2026-12-07-safari-spike` in the repo (screenshots in `docs/log/assets/`).
> - **Pick: shape A** (grouped `if-domain`, 5,000 domains per rule). 100k domains loaded 20/20 in both shapes; shape B stays the fallback (§5.3, §11).
> - **Hard gate passed** for the main "Allow Extension" switch: `isEnabled` saw every change (test 5).
> - **Three bypasses the app cannot see:** the Private Browsing switch, a per-profile switch-off, and Safari's per-site "Turn Off Content Blockers" (tests 6–8; §3, §7).
> - **Owner decisions 2026-12-08 ("run with recommendations"): all three accepted** — partner alert for the main switch only (§7.2), "Test now" with a visible Safari sheet (§6.4), neutral canary token (§6.4).
> - **Still open:** state/reload inside a system-launched `BGTask` not observed; no memory figures (no cable, no Xcode gauge); iOS 26.x untested (minimum is 26.5); two screenshots outstanding (blocked page, extension's Settings page): **dropped 2026-12-10 (owner): not needed**, the read-out text is enough.

---

## 1. In plain words

**What it does.** Ungoon adds a small part to Safari, a *content blocker*. It holds a long list of porn and gambling sites (about **47,000**: the careful porn list of ~42k plus the official Swiss gambling lists ESBK + Gespa of ~4.8k). When Safari is about to open one of them, Safari itself refuses. Your own sites can go on the list too, with no "10 sites" limit.

**What stays as it is.** Apple's adult filter, the 40 gambling sites, your 10 own sites and the apps you picked keep working through Screen Time exactly as today. They remain the **hard** layer. The Safari blocker is a **second, much bigger** layer on top.

**VPN-safe: yes.** The check happens inside Safari before anything goes onto the network. Another VPN app, a DNS setting or iCloud Private Relay cannot get around it (verified in Apple's browser engine source).

**No server, no Apple approval, no cost.** The list lives on the phone. Ungoon never learns which sites you visit, and nothing is sent anywhere. The lists come with app updates (about every quarter, like the Swiss list).

**What it does NOT do (honest list):**
- It works in **Safari** and in web pages that apps open "in Safari style" (the sheet with a Done button). It does **not** work in **Chrome, Firefox, Edge** or other browsers, and **not** inside apps that show web pages their own way (Instagram, TikTok, Discord, many messengers). Screen Time can still block those browser apps as apps (§2, owner question 1).
- **It can be switched off** when no Screen Time web filter is on (corrected 2026-12-12; Ungoon does not lock the switch itself):
  - the main switch in **Settings › Apps › Safari › Extensions**. **While any enabled module has a Screen Time web filter (e.g. Gambling at any level), iOS greys this switch out** and it cannot be turned off (build 7 phone test 2026-12-12). With no web filter on, it can be switched off; Ungoon **sees** this and tells the partner (your rule: switched off on purpose → partner told at once);
  - a switch **per website** inside Safari ("Turn Off Content Blockers" / "Use Content Blockers" for that site), a switch for **Private Browsing**, and a switch **per Safari profile**. Ungoon **cannot see** these (confirmed on the iPhone 2026-12-08, §3). This is the biggest honest limit: the Safari blocker is a strong speed bump, not a lock.
- A blocked site shows Safari's plain "can't open the page" message, not an Ungoon screen.
- The list cannot be updated without an app update in v1.

**Why it is still worth it:** today Screen Time can hold only 50 typed sites. With this layer, about 47,000 known porn and gambling sites are blocked in Safari, for free, VPN-proof, with no new server to keep alive. The hard Screen Time layer underneath stays.

**When:** shipped in TestFlight build 5 (uploaded 2026-12-09; no Apple approval step was needed). Size overall: **M**.

---

## 2. What it covers and what not

| Where | Covered? | Status |
|---|---|---|
| Safari, normal tabs | Yes | verified (Apple docs) |
| Safari Private Browsing | Yes by default; the user can turn it off per extension | verified (WebKit blog, WWDC23; device test 4: private tab blocked); the switch is **invisible** to Ungoon (device test 6, Mac spike 2026-12-07/08) |
| Safari profiles (iOS 17+) | Only profiles where the extension is turned on | On iOS 27.2.1 a new profile had the extension **on** by default (device test 7); a per-profile switch-off is **invisible** to `isEnabled` (Mac spike 2026-12-07/08) |
| In-app "Safari sheet" (`SFSafariViewController`) | Yes | verified (Apple docs: "supports … content blocking"); device test 4: link from Mail blocked |
| Other apps' own web views (`WKWebView`: Instagram, TikTok, Discord, Gmail …) | **No** | **verified** (device test 4, Mac spike 2026-12-07/08) |
| Chrome, Firefox, Edge, Brave, DuckDuckGo … on iOS | **No** (they are separate apps with their own web views) | **verified** for Chrome and Firefox (device test 4) |
| Apps that load content with plain networking | No | by design |
| VPN apps, DNS-over-HTTPS profiles, iCloud Private Relay | **Not affected**: blocking runs in WebKit before the request is made | verified (WebKit source `ContentExtensionsBackend::processContentRuleListsForLoad`) |
| iframes of a listed site embedded in another site | Not with the default rule shape (§5.3); can be added | design choice |

**Covering other browsers.** A Safari content blocker cannot reach them. What can:
1. Apple's `.auto` adult filter and the 50 Screen Time domains already apply system-wide (unchanged).
2. The Porn and Gambling modules can suggest **picking the other browser apps** in the Screen Time picker, so they get an app shield. Ungoon cannot pre-select apps (the picker only returns tokens), so the user picks them. Owner question 1.

---

## 3. Honest limits (for spec and copy)

1. **Three bypasses Ungoon cannot see.** `isEnabled` reflects only the main "Allow Extension" switch. Each of these opens a listed site while `isEnabled` stays "on" (verified, Mac spike 2026-12-07/08, iOS 27.2.1, tests 6–8):
   - the **"Allow in Private Browsing"** switch turned off → the site opens in a private tab;
   - the extension switched **off for one Safari profile** → the site opens in that profile only;
   - Safari's **per-site "Turn Off Content Blockers"** (page menu; also Website Settings › "Use Content Blockers") → the site opens. The owner saw no "Reload Without Content Blockers" item on iOS 27.2.1.

   ManagedSettings cannot lock these switches (its `SafariSettings` only covers cookies and AutoFill, verified). So these bypasses are **silent**. **Correction 2026-12-12:** iOS itself greys out the Safari extension switches in Settings while a Screen Time web-content filter is active (any enabled module with a web filter), seen on the phone in the build 7 test; {{APP}} does not set this and copy must not promise it. Whether the per-site and per-profile switches are locked too is **UNVERIFIED**. Copy says so plainly (owner decision 2026-12-08, §7.2). A site that is also in the ManagedSettings list is still caught by Ungoon's own block screen after the per-site switch (test 12); the big list alone is not.
2. **Main switch is visible, but only when Ungoon runs** (and it can only be switched off while no Screen Time web filter is on, see 1). `SFContentBlockerManager.getStateOfContentBlocker` gives `isEnabled` (verified; on the iPhone it read every switch-off and switch-on correctly on its first read after the app came back, test 5). The partner hears at the next foreground or background run of Ungoon, or after at most 36 h (existing TA-3 heartbeat). The call works from the background with the phone locked (test 9); inside a **system-launched** `BGTask` it is **still unknown**.
3. **Big lists can fail to load.** Developers report reload failures ("Couldn't communicate with a helper application", Cocoa error 4097) at about 45k `url-filter` rules on iOS 18 (FB16477099, Apple asked for a bug report; no fix stated) and an extension crash with a 20 MB rule file on iOS 17. The hard cap is **150,000 rules per extension** (WebKit source, verified). On iOS 27.2.1 both rule shapes loaded 100k domains 20/20 with no 4097 error (Mac spike 2026-12-07/08); iOS 26.x is untested.
4. **Other browsers and in-app web views are not covered** (verified, test 4): Chrome, Firefox and in-app browsers (Instagram, Discord) open a site that is only on the Safari list. **Iframes are not caught** by shape A: a listed site embedded in another page still loads (§5.3).
5. **No custom block page.** A content blocker can only block, hide, strip cookies or upgrade to https. Safari shows its own error: "Safari can't open the page. The error was: 'The URL was blocked by a content blocker.'" (as read out by the owner, test 3; screenshot dropped 2026-12-10, owner: not needed). (A Safari *web* extension could redirect to an Ungoon page, but needs website-access permission, is off in Private Browsing by default and shows a scary prompt: parked.)
6. **List lag.** New sites reach phones with the next app update (v1). Removing a wrongly blocked site also needs an update, or the user removes it with a per-site switch (which is a bypass, see 1).
7. **The filter does not catch everything.** Same sentence as WB-1.

---

## 4. Architecture

```mermaid
flowchart LR
  subgraph Phone["iPhone (iOS 26.5+)"]
    App["Ungoon app<br/>SafariBlockerAdapter (new seam)<br/>builds rules, reloads, reads isEnabled"]
    AG[("App Group group.ch.phish.ungoon<br/>blocker/rules.json (last good)<br/>blocker/meta.json (version, expectedEnabled)")]
    Ext["UngoonSafariBlocker extension<br/>com.apple.Safari.content-blocker<br/>returns rules.json"]
    Safari["Safari + SFSafariViewController<br/>(WebKit compiles rules to bytecode)"]
    MS["ManagedSettings layer (unchanged)<br/>.auto adult + 40 gambling + 10 own + picks"]
    App -- "write JSON, then reloadContentBlocker" --> AG
    Ext -- "reads" --> AG
    Ext -- "NSItemProvider(contentsOf: rules.json)" --> Safari
    App -. "getStateOfContentBlocker → isEnabled" .-> Safari
  end
  Bundle["App bundle: porn.txt, gambling.txt,<br/>manifest.json (sha256, counts, version)"] --> App
  App -- "heartbeat: web_blocker_state enum only" --> Supa["Supabase (unchanged role)"]
  Pipeline["NUC pipeline per release<br/>ESBK + Gespa + curated Swiss + porn list"] -- "lists ship in app release" --> Bundle
```

- **No network anywhere in the blocker.** The extension never sees URLs (Apple: "content blockers have no knowledge of users' history or the websites they visit", verified). The app sends only an enum in the heartbeat.
- **One extension** (`ch.phish.ungoon.SafariBlocker`) holds everything: ~47k domains fits far below the 150k cap, and every extra extension is one more Settings switch to turn on and to watch. Fallback if the spike shows load failures: split into two extensions (Porn / Gambling + own) — same code, second target.
- The app builds the rule JSON **on the device** from the bundled lists + enabled categories + own sites, writes it to the App Group, then calls `reloadContentBlocker`. The extension only hands the file to Safari (no parsing, so no memory spike in the extension).

---

## 5. List pipeline and rule format

### 5.1 Pipeline (NUC, reuse [[08 Step 7 URL filter]] §5 without Bloom/PIR)
New `scripts/safari-blocker/` (or an extension of `scripts/gambling-list/`). Outputs to `/mnt/data/ungoon/safari-blocker/<date>/` (root-disk rule), then copied into `apps/ios/App/Resources/blocker/` for a release.
1. **Fetch and verify** (unchanged from 08 §5 step 1): Gespa txt with RSA signature + pinned key; ESBK PDF sha256 + `pdftotext -layout` + date column check; porn list pinned by git commit SHA (StevenBlack / Sinfonietta porn, MIT); curated Swiss `gambling-domains.json` (licensedCH + lotteryCH).
2. **Content v1:** Gambling = curated Swiss + ESBK + Gespa (~4,820). Porn = the **careful** list (~42k, owner answer 2). The 937k list stays out.
3. **Normalise:** lowercase, IDNA → Punycode (WebKit **rejects** non-lowercase-ASCII domains in `if-domain` with `JSONDomainNotLowerCaseASCII`, verified in source), strip `www.`, drop keys whose parent is listed, Public Suffix List guard.
4. **Licensed Swiss sites are blocked too** (the Gambling module blocks all gambling; same as WB-2 today).
5. **Allowlist** (owner-reviewed false positives, reason per line) and **never-block guard** (Tranco top ~20k + hand list: Apple, Google, banks, Swiss government, news) — unchanged from 08.
6. **Diff guard + Discord review card** for the owner's ✅ (gambling ±15%, porn ±10%; every added/removed key listed). Unchanged from 08 §5 step 7.
7. **Output:** `porn.txt`, `gambling.txt` (one domain per line), `manifest.json` (list version, date, sha256 per file, counts). No rule JSON is shipped: the app builds it (§5.3). A CI check verifies the sha256s at build time and that no file is empty.
8. Licences: keep MIT notices for the porn list; ESBK/Gespa official rulings (URG Art. 5 reading, no counsel); no GPL lists.

Cadence: per app release; ESBK quarterly (late Feb, May, Aug, Nov).

### 5.2 On-device rule builder (UngoonCore, Linux-testable)
`SafariBlockerRules.build(categories:ownSites:lists:) -> Data`:
- input: enabled categories (from the module web filters already in `WebFilterLedger`), own sites (WB-4 list, can grow past 10 here), bundled lists;
- output: a JSON array, sorted, deduplicated, with a fixed **canary rule last** (§6.4 "Test now"; neutral token, no app name; built 2026-12-09 with the canary last, so a canary that blocks means the whole file loaded; the extension's `fallback.json` has a canary with a different token, §9 "Build 5");
- guarantees: rule count ≤ 150,000, every domain lowercase ASCII, deterministic bytes for the same input (so "unchanged" means no reload).

### 5.3 Rule shape (decided by the spike)
Two candidates, both measured on the device in slice 0 with 5k / 47k / 100k domains (load time, success rate over 20 reloads, memory):

> [!success] Picked 2026-12-08: shape A (Mac spike, iOS 27.2.1)
> Both shapes loaded at every size. Reload 20×: A 47k 20/20 (~0.95 s), A 100k 20/20 (~1.97 s), B 100k 40/40 (~1.05 s); no error 4097, no crash seen. A 47k = 11 rules, 841 KB; B 47k = 47,001 rules, 5.8 MB. A stays far from the 150k cap and writes a file about seven times smaller; its reload is slower but under 2 s. B is the fallback if A misbehaves on another iOS version. The planned 47k has room to more than double. No memory figures (no cable). Details: §11.

**A — grouped `if-domain` (picked):**
```json
{ "trigger": { "url-filter": ".*", "if-domain": ["*bet365.com", "*pokerstars.ch", "…"] },
  "action": { "type": "block" } }
```
In current WebKit, `if-domain` matches the **top document URL**, and for a main-frame navigation the top document URL **is** the URL being opened (verified in `ContentExtensionsBackend.cpp`), so this blocks navigation to the site and every load on its pages. `*` = domain and subdomains (verified). 47k domains become a handful of rules (chunks of e.g. 5,000), which avoids the reported 45k-rule reload failures. Does not catch the site embedded as an iframe elsewhere.

**B — one `url-filter` per domain (AdGuard style):**
```json
{ "trigger": { "url-filter": "^[^:]+://+([^:/]+\\.)?bet365\\.com[:/]", "resource-type": ["document"] },
  "action": { "type": "block" } }
```
Also blocks the site in iframes. 47k rules ≈ the size where developers saw reload failures (FB16477099), but on iOS 27.2.1 it loaded 100k 40/40. Fallback only; site-by-site blocking with B was not checked.

Rules with the same action are grouped together (Apple's performance advice, verified).

---

## 6. iOS changes

### 6.1 Seam (follows ADR-0001; new **ADR-0003** "Safari content blocker behind `SafariBlockerAdapter`")
`UngoonCore` (no Apple types):
- `protocol SafariBlockerAdapter: Sendable`: `state() async -> SafariBlockerState`, `apply(_ rules: Data) async throws(SafariBlockerError)`, `openSettings() async throws`.
- `enum SafariBlockerState { notSetUp, on, off, fault(SafariBlockerFault) }` — `notSetUp` = never seen on; `fault` = reload failed / rules rejected / state call failed.
- `FakeSafariBlockerAdapter` (Simulator, previews, tests): simulates Settings switch-off, reload failure, background-call failure.
- `SafariBlockerTamperClassifier` (§7.2) and `SafariBlockerRules` (§5.2).
- `ScreenTimeAdapter` stays separate (different framework, different failure model).

App target, `App/Sources/SafariBlocker/SafariContentBlockerAdapter.swift` (compiled with `UNGOON_FAMILY_CONTROLS`, i.e. only in the device spec):
- `SFContentBlockerManager.stateOfContentBlocker(withIdentifier:)` (async form, verified) → `isEnabled`.
- write `rules.json` atomically to the App Group (`blocker/rules.json.tmp` → rename), then `SFContentBlockerManager.reloadContentBlocker(withIdentifier:)` (async form, verified). On error: keep the previous file as "last good", retry once after 2 s, then report `fault`. Never two reloads in quick succession (developer report: a second reload shortly after a big one can be ignored).
- `SFSafariSettings.openExtensionsSettings(forIdentifiers: ["ch.phish.ungoon.SafariBlocker"])` (iOS 26.2+, foreground only, verified) opens Settings **directly on our extension's page** for setup and repair (confirmed on the device, test 1). It is rate-limited (`SFErrorDomain 6`), see §9.1.
- When: on launch/foreground (with the existing TA-5 self-check), after any web-filter change, after an app update (list version changed), and the state read in the BGTask heartbeat run.

### 6.2 Extension `apps/ios/Extensions/SafariBlocker/`
- Classic app extension (`app-extension` in XcodeGen is right here: content blockers live in `PlugIns/`), `NSExtensionPointIdentifier = com.apple.Safari.content-blocker`, principal class `$(PRODUCT_MODULE_NAME).ContentBlockerRequestHandler` (`NSExtensionRequestHandling`, verified in Apple's guide).
- `beginRequest(with:)`: `NSItemProvider(contentsOf: <App Group>/blocker/rules.json)`; if missing or unreadable, a bundled **canary-only** `fallback.json` (never an over-blocking default, never empty-and-silent). `context.completeRequest(returningItems:)`. Must not rely on the app having created the App Group `blocker/` folder (spike bug, §9.1).
- No networking, no logging of anything but "served rules version N".
- Entitlement: App Group `group.ch.phish.ungoon` only. **No** Family Controls entitlement needed.

### 6.3 Identifiers and specs
- New App ID **`ch.phish.ungoon.SafariBlocker`** with the App Groups capability (owner, Account Holder, like `APPLE-ACCOUNT-DAY.md`).
- Target goes into **`project.screentime.yml`** only (CLAUDE.md: no extensions in `project.yml`). Bundle display name "Ungoon Web Blocker" (what the user sees in Settings; EN+DE).
- `verify.sh`: `project.yml` must not contain the target; the screentime archive contains `PlugIns/SafariBlocker.appex` with the content-blocker point; list sha256s match `manifest.json`.
- No `NSPIRConfiguration`, no Network Extension entitlement (those belong to the deferred URL filter).

### 6.4 UI (M9 + module flow)
- One status row in M9, "Safari list (~47,000 sites)": Off · Not set up · On · Switched off in Settings · Not working.
- **Setup sheet** (just in time, from M9 or the Porn/Gambling module, never during onboarding): two lines + one button "Open Safari settings" (`openExtensionsSettings`), then "turn on Allow Extension, and Private Browsing". Return path re-reads the state.
  - **Changed 2026-12-12 (✅ owner, [[04 PRD]] WB-7, build 8):** the sheet (`M9-SafariSetup`) opens **right after** a module that wants the list is turned on while the list is "Not set up" or "Switched off" (in build 7 the user had to open the module to find it). The Safari list section always has a button **"Open Safari extension settings"**. Which API gets closest to the extension's switches is being researched; the spec states the behaviour only.
- M9 explains the limits in one short block: "Works in Safari. Not in Chrome or other browsers, and not inside other apps. Safari lets you switch it off for one site, for private tabs or for one profile; {{APP}} can't see that." Plus the list version and date (like WB-3). (Wording follows owner decision 1, 2026-12-08, §7.2.)
- M9 own-sites: own sites go into the Safari list too (no 10 limit there); the first 10 also stay in Screen Time (hard layer). Proposed cap for the Safari part: 500 own sites (keeps the UI sane). **Default decision, owner may overturn.**
- Turning a category **off** goes through the existing weakening gate (`web_filter_off` weaken change, LV-10/11, WB-5); removing an own site through `remove_custom_domain`. After the gate, rebuild + reload.
- **"Test now" self-check** (foreground only): presents an `SFSafariViewController` **as a visible sheet** on a canary URL that the canary rule blocks, plus a control load; `didCompleteInitialLoad` = false means blocked, a load means the rules are not active. The user sees the Safari sheet for about 1 s. Device test 10: **10/10**, and it tells on from off. A **hidden** view does not work: every load timed out after 12 s, on or off (Mac spike 2026-12-07/08, iOS 27.2.1).
  - **When it runs** (✅ Decided 2026-12-08, owner decision 2): only when the user taps "Test now", and once right after setup. **Never silently on launch.**
  - **Canary address** (✅ Decided 2026-12-08, owner decision 3): a request to a reserved domain (`example.com`) with a **neutral token that does not contain the app's name**. The spike's `https://example.com/?ungoon-canary` told a third-party host the app's name whenever the blocker was off (privacy review). No user data either way.
- Copy in EN + DE (NFR-9).

---

## 7. Detection and partner alerts (owner rules 2026-12-07)

### 7.1 Signals
| Signal | How | Seen by Ungoon? |
|---|---|---|
| Main switch off in Settings | `isEnabled == false` while `expectedEnabled` (App Group) is true | **Yes** (verified on the device, test 5: off and on both seen on the first read) |
| Rules failed to load (reload error, compile error) | error from `reloadContentBlocker` | Yes, but **a reload returns "ok" even while the extension is off** (§9.1), so success alone proves nothing |
| State call fails (e.g. in background) | error from `stateOfContentBlocker` | Yes |
| Private Browsing switch off | — | **No** (verified, device test 6) |
| Profile with the extension switched off | — | **No** (verified, device test 7) |
| Per-site "Turn Off Content Blockers" / "Use Content Blockers" off | — | **No** (verified, device test 8) |
| App deleted | 36 h heartbeat (TA-3) | Yes, via the server |

### 7.2 Rules (classifier truth table, tested in UngoonCore)
| Situation | User sees | Partner |
|---|---|---|
| Switched off in Settings (was on, Ungoon did not change it) | "Switched off in Settings" + repair button | **Told at once** at that run: "{name}'s Safari website list was switched off." No site, no category. (owner rule) |
| Fault (rules not loading, state call error) | "Not working" + "Try again" | **Not told** (owner rule: fault → no partner alert) |
| Service problem | — | Not applicable in v1: there is no Ungoon service in this design. If list downloads are added later (owner question 2), a download failure is a **quiet passive notification** to the partner ("… service has a problem. Nothing {name} did.") per the owner rule — needs `interruption-level: passive` and no sound in `push.ts` (today every push has `sound: default`) |
| Module that wants the list turned on (again) while the switch is off (setup was done before) | "Switched off in Settings" + repair button | **Told**, as for a switch-off (✅ Decided 2026-12-09, owner, §13) |
| List no longer wanted while a "switched off" episode is open | — | Episode **closed quietly**: the heartbeat says `not_set_up`, no push (decided 2026-12-09, orchestrator; the change itself reached the partner through the weakening gate) |
| Back on after "switched off" | "On" | Quiet "restored" (reuse `protection_restored`) |
| Any Screen Time web filter active (correction 2026-12-12) | — | iOS greys out the switch, so "switched off" cannot start while a web filter is on; the rows above apply when no web filter is active, or when the extension was already off before a module with a web filter came on (then the "module turned on while the switch is off" row fires) |
| Never set up | "Not set up" | Not told (it was never on) |

> [!success] ✅ Decided 2026-12-08 (owner decision 1, after the spike)
> - **The partner is alerted only for the main "Allow Extension" switch**, the only one `isEnabled` sees.
> - The app and the partner copy **say plainly** that the big list is a **Safari-only layer** with gaps: the Private Browsing switch, a per-profile switch-off and Safari's per-site "Turn Off Content Blockers" are not seen and not reported (§3).
> - **The most important sites stay in the ManagedSettings list too.** That layer still blocks when Safari's own switch is used (test 12: after "Turn Off Content Blockers", Ungoon's block screen showed instead of the site).

**Hard gate (device test 5): passed 2026-12-08** for the main switch. `isEnabled` read "off" after a Settings switch-off and "on" after switching back, on the first read each time; it stayed "on" after a restart and after an app update (Mac spike 2026-12-07/08, iOS 27.2.1). So "switched off" and "fault" can be told apart for the main switch. The old risk (it reads `true` after a switch-off) did not show.

### 7.3 Where it is detected
- Every foreground (with the TA-5 self-check) and in the existing BGTask heartbeat (`ch.phish.ungoon.heartbeat`, `BackgroundCheckIn`). The app writes `expectedEnabled` before any change it makes itself.
- The heartbeat carries `web_blocker_state`, so the **server** can raise "switched off" even if the app's own tamper report fails (same pattern as `auth_status` → `auth_revoked`, 03 Tech §7.3).
- Copy: the partner hears "the next time {{APP}} runs on the phone, or after at most 36 h".

---

## 8. Backend changes (enum-only, PR-1 / AR-8; migration + `privacy-allowlist.json` + pgTAP)

Fits D7: only states, never a site, list or category.
- `tamper_kind` += `web_blocker_off` (device-reported **and** heartbeat-derived). Partner-alerting like `auth_revoked`; one open episode per user (extend the `tamper_events_one_open_episode` partial index).
- `notification_type` += `web_blocker_off`. Restore reuses `protection_restored`.
- New enum `web_blocker_state` (`not_set_up`, `on`, `off`, `fault`); column `heartbeats.web_blocker_state web_blocker_state null` (null = old app versions). Server rule: `off` → open `web_blocker_off` episode; `on` → resolve it + `protection_restored`; `not_set_up` → resolve it **silently** (no push; decided 2026-12-09, orchestrator); `on` / `not_set_up` resolve only while **no other device** of the user still reports `off` (one heartbeat row per device); `fault` / null → nothing. *(As built 2026-12-09, migration `20261209000200`; was "`fault` / `not_set_up` → nothing".)*
- `report_tamper_event` accepts the new kind (it already rejects only `heartbeat_missing` / `threshold_raised`).
- `api/openapi.yaml`: `Heartbeat.web_blocker_state`, `TamperReport.kind` enum; `HeartbeatPayload` / `TamperEventKind` in `UngoonCore/Privacy/Payloads.swift` + `OutboundPayloadKeys.allowlist`; `push.ts` loc-key `push.web_blocker_off` (EN+DE).
- **Name clash avoided:** `weaken_change` already has `web_filter_off` (a module's web filter turned off *in the app*, a weakening). The new kind is a different thing (Safari's switch), hence `web_blocker_*`.
- `privacy-reviewer` agent reviews; developed and tested on the **local** Supabase stack only; `db push --remote` only when the owner asks.
- Deferred URL-filter enums (08 §6.3) are **not** added now.

---

## 9. Slices

| # | Slice | Size | Where | Gate |
|---|---|---|---|---|
| 0 | ✅ **Done 2026-12-08.** **Spike**: minimal content-blocker target in a branch of `project.screentime.yml`, rule shapes A and B with 5k / 47k / 100k domains (generated on the NUC); device tests 1–12 (§11). Registers App ID `ch.phish.ungoon.SafariBlocker` | S–M | Mac + owner's iPhone | owner registers the App ID (or Xcode does it); free |
| 1 | ✅ **Built 2026-12-09 on the Mac** (branch `mac/2026-12-09-build5`, compiled in Xcode; NUC fix round `ca6dd96` on top). UngoonCore `SafariBlocker/`: `SafariBlockerAdapter` + fake, shape A rule builder (5,000 domains per rule, canary rule **last**, byte-stable), list model, tamper classifier (§7.2), sync / reload / Settings-throttle bookkeeping, row status, "Test now" classification; ADR-0003 (Proposed). UngoonCore 526 tests green on Linux (NUC, after the fix round) | S | Mac (NUC fix round) | parallel to 0 |
| 2 | ✅ **Built and run 2026-12-09 on the Mac.** Pipeline `scripts/safari-blocker/` (fetch / verify, guards, `check-lists.py` in `verify.sh`): Gespa signature verified (serial 20261124), ESBK PDF of 2026-11-24, porn list pinned by commit. Lists v1 in `App/Resources/blocker/` with a sha256 manifest: **gambling 4,817, porn 41,346** domains (46,163 → 11 rules, about 859 KB). Porn sort as shipped: about 386 big sites confirmed (`confirmed-block.tsv`), 247 rows / about 930 names held back (`allowlist.tsv`), both from domain names only (owner 2026-12-09: ship as sorted, §13). Rebuilt byte-identical on Linux (NUC) | M | Mac (NUC re-check) | parallel to 0 |
| 3 | ✅ **Built 2026-12-09 on the Mac, in build 5 (TestFlight, uploaded 2026-12-09) and on phones since then** (build 7 two-phone test 2026-12-12). Extension `Extensions/SafariBlocker` (device spec only, App Group entitlement only), real adapter behind `UNGOON_FAMILY_CONTROLS`, `SafariBlockerCoordinator`, heartbeat `web_blocker_state`, one `web_blocker_off` report per episode, M9 "Safari list" row (five states), setup sheet, "Test now", "Pick browsers" tip, own sites up to 500, EN + DE. AppTests 690 on the Mac; after the NUC fix round 656 AppTests type-checked on Linux. Issue 11, build number 5 and the archive were done on the Mac 2026-12-09 (repo `docs/log/2026-12-09-mac-build5-archive.md`; owner device checklist in `docs/archive/MAC-HANDOFF-BUILD5.md`) | M | Mac | 0 results (rule shape, device test 5) |
| 4 | ✅ **Built 2026-12-09; deployed to the hosted project 2026-12-10 with build 6.** Migrations `20261209000100` (enum values) and `20261209000200` (column, index, functions), pgTAP `50_web_blocker.test.sql`, Edge Function validation + push loc-key, OpenAPI, payloads, privacy allowlist. On the NUC's local Supabase stack after the fix round: pgTAP 435, deno 56. Build 5 itself needed no deploy (it still used the fake partner service) | S | Mac (NUC local stack) | device test 5 (hard gate for partner copy) |
| 5 | ✅ TestFlight **build 5** with the blocker, uploaded 2026-12-09 (repo `docs/log/2026-12-09-mac-build5-archive.md`). Owner on-device checklist (§11 TestFlight part): results not recorded (unverified). The build 7 two-phone test (2026-12-12) covered the switch-off step and found the greyed switch. (Build 4 shipped 2026-12-08 with only the issue-10 fix.) | S | Mac + owner | 3 + 4 |
| 6 | *Later, owner question 2:* signed list download without an app update | M | NUC + Mac | separate decision |
| 7 | *Later:* other-browser suggestion polish, Safari web-extension block page, unparking the URL filter (08) | — | — | separate decisions |

Total for v1 (slices 0–5): **M** overall, about **1–2 weeks** of agent work plus the Mac/owner test days. No waiting on Apple.

> [!info] Build 5: what ships (2026-12-09)
> - **One build, from the Mac.** Slices 1–4 were built twice by mistake on 2026-12-09. The Mac's version (branch `mac/2026-12-09-build5`, compiled in Xcode) is kept; the NUC's parallel version was discarded. The NUC then ported its review fixes and the owner's decisions onto the Mac's version (commit `ca6dd96`; checked on Linux: UngoonCore 526, AppTests 656, pgTAP 435 on the local Supabase stack, deno 56). Repo: `docs/log/2026-12-09-mac-build5.md`, `docs/decisions/ADR-0003-safari-blocker-adapter-seam.md`, `docs/archive/MAC-HANDOFF-BUILD5.md`.
> - **Own sites:** up to 500 in Safari; the first 10 also block in Screen Time (every browser and app), the others say "Safari only". Removing a Safari-only own site on a Lockdown module goes through the existing wait-24-hours / Ask-partner path.
> - **Two test tokens** (decided 2026-12-09, orchestrator): the built rules end with their canary; the extension's bundled `fallback.json` has a canary with a different token that never appears in a built file. When the built canary opens, "Test now" also loads the fallback canary: blocked there = **"only the backup rules are active"**, and the app reloads the rules once. After setup the check waits about 4 s for Safari, retries once, and runs only if the user comes back from Settings within 10 minutes.
> - **Reloads:** "unchanged" is measured against the fingerprint of the last rules whose reload worked (cleared before each reload, stored only after success), so a failed reload or a process killed in between is always tried again.
> - **Server** (decided 2026-12-09, orchestrator): a `not_set_up` heartbeat silently closes an open `web_blocker_off` episode (§8). With several devices an episode closes only when no other device still reports `off`.
> - **Owner decisions 2026-12-09** (porn list as sorted, Safari list all day, partner told when a module comes back with the switch off): §13.

### 9.1 Spike findings for slices 2, 3 and 4 (Mac spike 2026-12-07/08, iOS 27.2.1)
- **A reload returns "ok" even when the extension is off.** Before the switch was on, reloads succeeded in 0.01–0.02 s and Safari never asked the extension. Only `isEnabled` plus a block test prove the rules are loaded.
- **Safari pulls the rules itself 3–4 s after the switch goes on**, without the app. It did **not** ask again after a phone restart or an app update; the old rules stayed in force after the update.
- **`openExtensionsSettings` is rate-limited** (`SFErrorDomain 6`, `SFErrorMaximumAttemptsExceeded`). About 15 s between calls worked; a call 7 s after the previous one failed and nothing opened. Slice 3 handles the error (e.g. "wait a few seconds") instead of a dead button.
- **Delete + reinstall keeps the switch on, but the rule file is gone.** The app reads "on" while only the canary fallback is loaded. Slice 3 **rebuilds and reloads the rules on first launch**. A fresh install alone cannot tell "never set up" from "on".
- **Redirect targets must be on the list.** `bücher.de` forwards to `buecher.de`; only the first address was blocked. The list pipeline (slice 2) adds known forward targets.
- **The extension must not depend on the app having created the App Group `blocker/` folder** (spike bug: its marker file was only written if the folder existed).
- **Reusable code:** the spike's extension and rule builder are on branch `mac/2026-12-07-safari-spike` (GitHub, never merged into `round1`); slice 3 can reuse them.
- Side note: Safari's "Manage Extensions" switches showed dimmed while Ungoon's gambling module was on (screenshot 2026-12-08). The Settings page reached through "Open setup" still let the owner switch the extension off. Not tested in every state.
  - **Follow-up 2026-12-12 (build 7 phone test):** with a web-filter module on, the extension switch was greyed out and step 9 could not be done. Treated as iOS behaviour (✅ owner 2026-12-12, see the correction callout at the top); the 2026-12-08 path through "Open setup" is not confirmed again.

---

## 10. Tests

- **UngoonCore (NUC):** rule builder (count ≤ 150k, lowercase ASCII/Punycode only, `*` prefix, dedupe, deterministic bytes, canary last, category on/off, own sites merged and capped); classifier truth table (§7.2, incl. Ungoon's own change, never set up, restore, state-call error = fault not off); fake adapter state machine; payload contract for the new enum.
- **Pipeline:** Gespa signature fail → abort, last good kept; ESBK sanity; diff guard; never-block guard; licensed Swiss keys present; manifest sha256s.
- **Backend:** pgTAP for enum, column, one-open-episode, heartbeat-derived episode + resolve; allowlist check; `report_tamper_event` accepts the kind.
- **Lint/build:** extension only in the screentime spec; appex in `PlugIns/` with `com.apple.Safari.content-blocker`; App Group on app and appex; list sha256s match; no URL/domain in any log line (`check-privacy-allowlist.sh` style grep on the new files).
- **AppTests:** M9 row renders all states from the fake; setup sheet; partner copy never contains a domain or category; rebuild + reload after a weakening; no reload when rules bytes are unchanged.

---

## 11. On-device checklist (Mac + owner; real iPhone; record the iOS version first)

> [!info] Results 2026-12-07/08 (Mac spike, owner's iPhone, iOS 27.2.1)
> Run on TestFlight internal builds 1.0 (3.1) and 1.0 (3.2), not a development build: the phone's cable link to the Mac is broken, so there was no debugger and no Xcode memory gauge. **Pick: shape A (grouped `if-domain`, 5,000 per rule). 100k loaded 20/20 for both shapes; shape B is the fallback.** The planned 47k has room to more than double. Full log: `docs/log/2026-12-07-mac-safari-spike.md` (branch `mac/2026-12-07-safari-spike`).

Spike (planned as a development build; ran on TestFlight builds 3.1/3.2):
1. Setup: `openExtensionsSettings` lands on our extension page; write down the exact Settings path and labels (Allow Extension, Private Browsing, profiles).
   → **Pass.** Lands on the extension's own page: "Ungoon", one switch **"Allow Extension"**; once on, a second switch **"Allow in Private Browsing"**. No path shown, nothing about profiles. Rate-limited (§9.1). Screenshot dropped 2026-12-10 (owner).
2. Rule shape A vs B at 5k / 47k / 100k: reload time, success in 20 reloads, any 4097 error, any extension crash. Pick the shape.
   → **Pass, both shapes, every size.** A 47k 20/20 (~0.95 s), A 100k 20/20 (~1.97 s), B 100k 40/40 (~1.05 s); no 4097, no crash seen. Not run 20×: 5k and B 47k. No memory figures. **Pick A** (§5.3).
3. Blocking: `bet365.com` blocks `www.`, `m.`, paths; a Punycode domain; what the blocked page looks like (screenshot for copy).
   → **Pass** (shape A, 47k): domain, `www.`, `m.` with a path, `bücher.de` (Punycode), the canary and entry 47,000 blocked; `example.com` opens. Page: "Safari can't open the page. The error was: 'The URL was blocked by a content blocker.'" (read out; screenshot dropped 2026-12-10 by the owner).
4. Coverage: Safari normal, Safari private, `SFSafariViewController` (e.g. a link from Mail or an app using the Safari sheet), Chrome, Firefox, an in-app browser (Instagram/Discord), a link tapped in WhatsApp/Telegram.
   → **As expected.** Blocked: Safari private tab, link from Mail. Not covered: Chrome, Firefox, in-app browser. WhatsApp/Telegram "as expected" (not noted whether handed to Safari).
5. **`isEnabled` after**: (a) Settings switch-off, (b) switch back on, (c) reboot, (d) app update. **Hard gate for partner copy (slice 4).**
   → **Pass (hard gate met).** (a) "off" on the first read; (b) "on", and Safari re-pulled the rules by itself 3 s later; (c) "on"; (d) "on" after 3.2 over 3.1.
6. Private Browsing switch off → does `isEnabled` change? Is a listed site then open in a private tab?
   → **Fail for detection:** `isEnabled` stays "on"; the site opens in a private tab. Invisible bypass (§3).
7. Create a new Safari profile → is the extension on there? Does `isEnabled` change?
   → New profile: extension **on** by default, site blocked. Switched off for that profile only: site opens there, `isEnabled` stays "on". **Invisible bypass** (§3).
8. Per-site: "Turn off Content Blockers" and "Reload Without Content Blockers" on a blocked page — does it open? Does anything observable change for Ungoon?
   → **Fail for detection:** "Turn Off Content Blockers" (and Website Settings › "Use Content Blockers") opens the site; `isEnabled` stays "on". No "Reload Without Content Blockers" item seen. Invisible bypass (§3).
9. `stateOfContentBlocker` and `reloadContentBlocker` inside a BGTask run (locked phone): work or error?
   → **Partial.** Both work from the background with the phone locked and protected data unavailable (reload ok in 1.06 s, the extension really served the file). Tested with a background-task assertion, **not** a system-launched `BGTask`: that run was never observed. **Still unknown.**
10. "Test now" canary in a hidden `SFSafariViewController`: reliable 10/10?
   → **Hidden: fail** (every load timed out after 12 s). **Visible sheet: pass 10/10** (~1 s), tells on from off. Design changed (§6.4).
11. VPN check: another VPN app on + a DNS-over-HTTPS profile + iCloud Private Relay → still blocked.
   → **Pass.** Blocked with a VPN app, with iCloud Private Relay, and with an AdGuard DNS profile.
12. Coexistence with the ManagedSettings `.auto` filter + 50 domains (both block; which error page wins).
   → **Pass, they back each other up** (`bet365.com`, in both lists). In Safari the content-blocker page showed first; after "Turn Off Content Blockers", Ungoon's block screen. Chrome: Ungoon's block screen. A later screenshot showed Safari's "Website Not Allowed" page instead, so which page wins is **not settled**; the site was blocked every time. Recheck in the TestFlight repeat.

**Alternate test for two-phone checklist step 9** (repo `docs/archive/PLAN-BUILD6-NUC.md` §4; added 2026-12-12, because the switch is greyed out while a web filter is on): (a) turn off every module with a web filter, so the switch can move; (b) switch the {{APP}} Safari extension **off** in Settings; (c) turn **Gambling on** (any level) → the partner gets "{name}'s Safari website list was switched off." (the "module turned on while the switch is off" rule, §7.2); (d) turn Gambling off again at **Pause first (Nudge) or Commit** (so the weakening gate is short), switch the extension **on**, open {{APP}} → the partner gets "protection restored".

TestFlight (build 5): repeat 1, 3, 4, 5, 11 and the page order of 12; delete the app → partner gets the 36 h alert (existing). Still wanted from the spike (the two screenshots were dropped by the owner 2026-12-10): any "BG" / "HEARTBEAT-BG" log lines (would settle test 9), and one run on iOS 26.x if a device is available. Status 2026-12-13: build 5 was uploaded 2026-12-09, but results of this repeat are not recorded in the repo logs or the weekly log (unverified); the spike build 3.2 has since been replaced by builds 4–8.

---

## 12. Costs

- **€0.** No server, no domain, no Apple fee beyond the existing membership, no per-use cost. List hosting not needed in v1 (lists ship in the app).
- Later list download (slice 6): a static file host is free or a few francs a month; decided only if the owner wants it.
- Ongoing work: one pipeline run + review card per app release (~1 h agent time + one owner ✅), one OS-cycle check per year.

---

## 13. Owner questions (max 3)

> [!success] Owner answers 2026-12-07: **yes, yes, yes**
> 1. Porn and Gambling modules offer an optional tip to shield other browser apps (Chrome etc.) through Apple's picker.
> 2. Lists update with app updates only for now.
> 3. The silent per-site, private-tab and profile switches are accepted and stated honestly in the app; Screen Time stays the hard lock.
> Next: the owner registers App ID `ch.phish.ungoon.SafariBlocker` (App Groups → `group.ch.phish.ungoon`), then slice 0 (spike) on the Mac.

> [!success] ✅ Decided 2026-12-09 (owner, after the build 5 log)
> 1. **Porn list: ship the build's sort, no review by hand.** About 386 big sites are confirmed and kept in the list (`scripts/safari-blocker/confirmed-block.tsv`); about 930 unclear names (247 rows, e.g. general sites, escort / dating / adult AI chat, `readwrite.com` from the ESBK list) are held back (`allowlist.tsv`). Both were sorted from domain names only. Lists v1: gambling 4,817, porn 41,346. (Mac log question 1.)
> 2. **The Safari list blocks all day** for every enabled Porn or Gambling module (its list and own sites). Module schedules, open sessions and partner grants do not change it; the apps (Screen Time) still follow them. (Mac log questions 3 and 4: a schedule starting while the app is closed no longer leaves Safari open; nothing has to put the list back after a session.)
> 3. **Partner told when a module comes back with the switch off:** if a module that wants the Safari list is turned on (again) while Safari's switch is off, and setup was completed before, the partner is told as for a switch-off. A fault stays the user's only. (Mac log question 2.)
>
> Also decided 2026-12-09 by the orchestrator (owner may overturn): a list no longer wanted closes an open switch-off episode quietly (Mac log question 5; §7.2, §8); with several devices an episode closes only when no other device still reports `off`; the fallback rules carry their own canary ("backup only" detection, §9).

> [!question] Open owner questions after build 5 (from the Mac log, 2026-12-09)
> - ~~**Restore push wording**~~ **Decided 2026-12-10 (owner): no own wording.** The Safari list's "back on" keeps the generic `protection_restored` sentence. (Mac log Q6.)
> - ~~**Own App Group**~~ **Decided 2026-12-10 (owner): keep the shared App Group** `group.ch.phish.ungoon` for the rule file. Least-privilege gain is small (on-device only, own code); a new group means a portal registration, entitlement change and a riskier build. Revisit only if App Review asks. (Q7.)
> - **Small items** (Q8): the "Pick browsers" tip sits on the module screen, not in the add-module flow; M9 shows two "List v1" lines on Gambling; the Safari section is hidden while Screen Time access is missing; German switch names in the setup text are a guess; the extension has no German name; own sites with non-ASCII letters are refused; `example.com` as an own site makes "Test now" inconclusive; reload spacing is 2 s.

*Asked 2026-12-07; answered yes / yes / yes (callout above). Kept as asked.*

1. **Other browsers.** The Safari list does not work in Chrome, Firefox, Edge or inside other apps. Should the Porn and Gambling modules **suggest blocking other browser apps** (you pick them in Apple's picker; Ungoon cannot pick them for you)?
   **Recommendation: yes**, as a one-line tip with a "Pick browsers" button in the module's setup, not forced. Apple's adult filter and the 50 Screen Time sites keep working in every browser anyway.
2. **List updates.** Lists come with app updates (about every 3 months, €0), or should Ungoon later download new lists by itself (needs a small file host; the phone fetches the same file as every other phone, so nothing about you is revealed)?
   **Recommendation: app updates only for now.** Revisit if the Swiss list changes faster than we ship.
3. **The silent switches.** Safari lets anyone switch content blockers off for one site, for private tabs or for a profile, and Ungoon most likely cannot see it (we confirm on the iPhone). Do you accept that limit, stated honestly in the app ("Safari lets you switch it off for one site; {{APP}} can't see that"), with the Screen Time layer staying the hard lock?
   **Recommendation: yes.** It is still the biggest step possible without a server, and it costs nothing. If the iPhone test shows Ungoon *can* see the private-tab switch, it is treated like the main switch (partner told at once).

(Default decisions, owner may overturn: one extension for everything; own sites go into the Safari list too, up to 500, with the first 10 also in Screen Time; rule shape chosen by the spike.)

---

## 14. Disputed / unverified facts

| Fact | Status |
|---|---|
| Rule cap 150,000 per extension | **verified** (WebKit source `maxRuleCount = 150000`; Apple engineer on forums) |
| Reliable load of ~47k domains | **Verified** (Mac spike 2026-12-07/08, iOS 27.2.1, test 2): A 47k 20/20, A 100k 20/20, B 100k 40/40, no error 4097, no crash seen. The FB16477099 failures at 45k rules on iOS 18 did not show. Not tested on iOS 26.x; no memory figures |
| `if-domain` matches the URL being opened for main-frame loads | **Verified** in WebKit `main` source and on the device (Mac spike 2026-12-07/08, iOS 27.2.1, test 3): domain, `www.`, `m.` with a path, Punycode entry and entry 47,000 blocked |
| Content blockers on by default in Private Browsing | **verified** (WebKit blog, WWDC23-10119); private tab blocked on the device (test 4) |
| `isEnabled` reflects Private / profile / per-site switches | **Wrong** (Mac spike 2026-12-07/08, iOS 27.2.1, tests 6–8). It reflects only the main "Allow Extension" switch (test 5); the three others leave it "on" while the site opens |
| State/reload calls work in a BGTask run | **Still unknown** for a system-launched `BGTask`. Verified one step short: both calls work from the background with the phone locked and protected data unavailable (Mac spike 2026-12-07/08, iOS 27.2.1, test 9) |
| Not applied in Chrome/Firefox/in-app web views | **Verified** (Mac spike 2026-12-07/08, iOS 27.2.1, test 4): Chrome, Firefox and an in-app browser open the site |
| Blocked page wording | **Verified as read out by the owner** (Mac spike 2026-12-07/08, iOS 27.2.1, test 3): "Safari can't open the page. The error was: 'The URL was blocked by a content blocker.'" Screenshot dropped 2026-12-10 (owner: the read-out text is enough) |
| Settings path Settings › Apps › Safari › Extensions; per-profile toggles | **verified** (Apple iPhone User Guide). Device (Mac spike 2026-12-07/08, iOS 27.2.1, test 1): the deep link lands on the extension's own page ("Allow Extension", then "Allow in Private Browsing"); per-profile switches exist (owner). Manual path **still unknown** (not written down) |
| No ManagedSettings control over Safari extensions | **verified** (`SafariSettings` = cookies + AutoFill only) |
| Safari extension switches greyed out while a Screen Time web-content filter is active | **Observed on the device** (build 7 phone test 2026-12-12, owner's iPhone, iOS 26 as reported): with Gambling on, the extension switch could not be moved. No Apple documentation found (**UNVERIFIED** as a documented rule); per-site and per-profile switches not checked; differs from the 2026-12-08 spike note (§9.1) |
| App Review: no account-type restriction for content blockers | **verified** as far as the guidelines go (4.4.2 has none; 5.4 organisation rule is for VPN apps); no reviewer statement |
| Canary "Test now" detection | **Verified with a visible Safari sheet** (10/10, tells on from off); **Wrong for a hidden view** (every load times out) (Mac spike 2026-12-07/08, iOS 27.2.1, test 10) |

The spike tests ran only on **iOS 27.2.1**. The app's minimum is **26.5**, so every spike "verified on the device" row above is still open for iOS 26.x. (The greyed-switch row comes from the build 7 test, iOS 26 as reported.)

---

## 15. Platform-fact updates (applied 2026-12-09)

> [!info] Applied 2026-12-09 by spec-keeper: PF-41 and PF-42 in [[research/platform-facts]], PF-07 / PF-16 notes, [[04 PRD]] WB-4 / WB-6, [[05 User Flows]] FL-10, [[03 Tech Architecture]] §6.1 / §6.4 / R-14. The list below is kept as written.

- **New PF-41:** Safari content blocker: ≤ 150,000 rules per extension; app builds rules in the App Group and calls `reloadContentBlocker`; `isEnabled` via `getStateOfContentBlocker`; `openExtensionsSettings` iOS 26.2+; applies to Safari + `SFSafariViewController` only; runs in WebKit before networking, so VPN/DoH/Private Relay cannot bypass it — **verified**; reload of ~47k (and 100k) **verified on iOS 27.2.1** (Mac spike 2026-12-07/08); calls inside a system-launched `BGTask` **still unknown**.
- **New PF-42:** Safari per-site / Private Browsing / profile switches for content blockers exist and cannot be locked by ManagedSettings — **verified**; they are **not observable**: `isEnabled` stays on (verified, Mac spike 2026-12-07/08, iOS 27.2.1, device tests 6–8). *(Note 2026-12-12: iOS itself greys out the extension switches while a Screen Time web filter is active; PF-42 updated.)*
- **PF-07:** add "the Safari content blocker has no 50-entry limit (150k rules per extension)".
- **PF-16:** add "deferred 2026-12-07 in favour of the Safari content blocker ([[09 Step 7 Safari blocker]])".

Spec changes (applied 2026-12-09): PRD WB-6 becomes "Safari list (Step 7)"; WB-4 own sites gain the Safari part; FL-10 gains the setup sheet and the tamper rule; 03 Tech R-14 points here; ADR-0003; privacy allowlist gains `heartbeats.web_blocker_state`.
