---
type: plan
status: draft
created: 2026-12-07
updated: 2026-12-07
project: Ungoon
aliases: ["Step 7 Safari blocker", "Safari content blocker plan"]
tags: [ungoon, roadmap]
---
# Step 7: Big website list through a Safari content blocker

> [!summary] What this is
> Plan only, 2026-12-07. The owner chose a **Safari content blocker** for Step 7 on 2026-12-07. The Apple URL filter plan in [[08 Step 7 URL filter]] is **deferred to a later update** and is not argued again here. This note reuses its list sources, list pipeline (§5), the "careful" porn list choice (§13 answer 2) and the partner-alert answers (§13 "Owner answers 2026-12-07").
> Research and sources: [[research/round1/safari-blocker]]. Earlier context: [[research/round1/web-blocking]], [[research/platform-facts]] (PF-07, PF-13..16), [[07 Improvement Round 1]] Step 4, repo `apps/ios/project.screentime.yml`, `apps/ios/App/Sources/ScreenTime/*`, `backend/supabase/migrations/20261203000100_core_schema.sql`.
> Facts are marked **verified** (source in the research note) or **UNVERIFIED**. Nothing is built, no spec has changed, nothing is bought.

---

## 1. In plain words

**What it does.** Ungoon adds a small part to Safari, a *content blocker*. It holds a long list of porn and gambling sites (about **47,000**: the careful porn list of ~42k plus the official Swiss gambling lists ESBK + Gespa of ~4.8k). When Safari is about to open one of them, Safari itself refuses. Your own sites can go on the list too, with no "10 sites" limit.

**What stays as it is.** Apple's adult filter, the 40 gambling sites, your 10 own sites and the apps you picked keep working through Screen Time exactly as today. They remain the **hard** layer. The Safari blocker is a **second, much bigger** layer on top.

**VPN-safe: yes.** The check happens inside Safari before anything goes onto the network. Another VPN app, a DNS setting or iCloud Private Relay cannot get around it (verified in Apple's browser engine source).

**No server, no Apple approval, no cost.** The list lives on the phone. Ungoon never learns which sites you visit, and nothing is sent anywhere. The lists come with app updates (about every quarter, like the Swiss list).

**What it does NOT do (honest list):**
- It works in **Safari** and in web pages that apps open "in Safari style" (the sheet with a Done button). It does **not** work in **Chrome, Firefox, Edge** or other browsers, and **not** inside apps that show web pages their own way (Instagram, TikTok, Discord, many messengers). Screen Time can still block those browser apps as apps (§2, owner question 1).
- **It can be switched off**, and Ungoon cannot lock the switch:
  - the main switch in **Settings › Apps › Safari › Extensions**. Ungoon **sees** this one and tells the partner (your rule: switched off on purpose → partner told at once);
  - a switch **per website** inside Safari ("Turn off Content Blockers" / "Use Content Blockers" for that site), a switch for **Private Browsing**, and a switch **per Safari profile**. Ungoon very likely **cannot see** these (to be confirmed on the iPhone). This is the biggest honest limit: the Safari blocker is a strong speed bump, not a lock.
- A blocked site shows Safari's plain "can't open the page" message, not an Ungoon screen.
- The list cannot be updated without an app update in v1.

**Why it is still worth it:** today Screen Time can hold only 50 typed sites. With this layer, about 47,000 known porn and gambling sites are blocked in Safari, for free, VPN-proof, with no new server to keep alive. The hard Screen Time layer underneath stays.

**When:** a first test build on the Mac within days; TestFlight in the same week as the code is ready (no Apple approval step). Size overall: **M**.

---

## 2. What it covers and what not

| Where | Covered? | Status |
|---|---|---|
| Safari, normal tabs | Yes | verified (Apple docs) |
| Safari Private Browsing | Yes by default; the user can turn it off per extension | verified (WebKit blog, WWDC23); visibility to Ungoon **UNVERIFIED** (device test 6) |
| Safari profiles (iOS 17+) | Only profiles where the extension is turned on; a new profile may start with it off | Apple Mac docs: "extensions are turned off for each new profile"; iPhone: "turn on the extension for each profile" (verified); whether `isEnabled` reflects profiles **UNVERIFIED** (device test 7) |
| In-app "Safari sheet" (`SFSafariViewController`) | Yes | verified (Apple docs: "supports … content blocking") |
| Other apps' own web views (`WKWebView`: Instagram, TikTok, Discord, Gmail …) | **No** | inference from the API design (apps load their own `WKContentRuleList`); device test 4 |
| Chrome, Firefox, Edge, Brave, DuckDuckGo … on iOS | **No** (they are separate apps with their own web views) | inference, device test 4 |
| Apps that load content with plain networking | No | by design |
| VPN apps, DNS-over-HTTPS profiles, iCloud Private Relay | **Not affected**: blocking runs in WebKit before the request is made | verified (WebKit source `ContentExtensionsBackend::processContentRuleListsForLoad`) |
| iframes of a listed site embedded in another site | Not with the default rule shape (§5.3); can be added | design choice |

**Covering other browsers.** A Safari content blocker cannot reach them. What can:
1. Apple's `.auto` adult filter and the 50 Screen Time domains already apply system-wide (unchanged).
2. The Porn and Gambling modules can suggest **picking the other browser apps** in the Screen Time picker, so they get an app shield. Ungoon cannot pre-select apps (the picker only returns tokens), so the user picks them. Owner question 1.

---

## 3. Honest limits (for spec and copy)

1. **Per-site, private and profile switches.** Safari lets the user turn content blockers off for one site (page menu, or long-press reload → "Reload Without Content Blockers"), for Private Browsing, or for a profile. No public API reads these switches; ManagedSettings cannot lock them (its `SafariSettings` only covers cookies and AutoFill, verified). So these bypasses are **silent**. Copy says so plainly.
2. **Main switch is visible, but only when Ungoon runs.** `SFContentBlockerManager.getStateOfContentBlocker` gives `isEnabled` (verified). The partner hears at the next foreground or background run of Ungoon, or after at most 36 h (existing TA-3 heartbeat). Whether the call works in a background run is **UNVERIFIED** (device test 9).
3. **Big lists can fail to load.** Developers report reload failures ("Couldn't communicate with a helper application", Cocoa error 4097) at about 45k `url-filter` rules on iOS 18 (FB16477099, Apple asked for a bug report; no fix stated) and an extension crash with a 20 MB rule file on iOS 17. The hard cap is **150,000 rules per extension** (WebKit source, verified). The spike (slice 0) measures our real lists in two rule shapes and picks the one that loads reliably (§5.3).
4. **No custom block page.** A content blocker can only block, hide, strip cookies or upgrade to https. Safari shows its own error. (A Safari *web* extension could redirect to an Ungoon page, but needs website-access permission, is off in Private Browsing by default and shows a scary prompt: parked.)
5. **List lag.** New sites reach phones with the next app update (v1). Removing a wrongly blocked site also needs an update, or the user removes it with a per-site switch (which is a bypass, see 1).
6. **The filter does not catch everything.** Same sentence as WB-1.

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
- output: a JSON array, sorted, deduplicated, with a fixed **canary rule** first (§7, self-test);
- guarantees: rule count ≤ 150,000, every domain lowercase ASCII, deterministic bytes for the same input (so "unchanged" means no reload).

### 5.3 Rule shape (decided by the spike)
Two candidates, both measured on the device in slice 0 with 5k / 47k / 100k domains (load time, success rate over 20 reloads, memory):

**A — grouped `if-domain` (expected winner):**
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
Also blocks the site in iframes. 47k rules ≈ the size where developers saw reload failures (FB16477099). Fallback only.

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
- `SFSafariSettings.openExtensionsSettings(forIdentifiers: ["ch.phish.ungoon.SafariBlocker"])` (iOS 26.2+, foreground only, verified) opens Settings **directly on our extension's page** for setup and repair.
- When: on launch/foreground (with the existing TA-5 self-check), after any web-filter change, after an app update (list version changed), and the state read in the BGTask heartbeat run.

### 6.2 Extension `apps/ios/Extensions/SafariBlocker/`
- Classic app extension (`app-extension` in XcodeGen is right here: content blockers live in `PlugIns/`), `NSExtensionPointIdentifier = com.apple.Safari.content-blocker`, principal class `$(PRODUCT_MODULE_NAME).ContentBlockerRequestHandler` (`NSExtensionRequestHandling`, verified in Apple's guide).
- `beginRequest(with:)`: `NSItemProvider(contentsOf: <App Group>/blocker/rules.json)`; if missing or unreadable, a bundled **canary-only** `fallback.json` (never an over-blocking default, never empty-and-silent). `context.completeRequest(returningItems:)`.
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
- M9 explains the limits in one short block: "Works in Safari. Not in Chrome or other browsers, and not inside other apps. Safari lets you switch it off for one site; {{APP}} can't see that." Plus the list version and date (like WB-3).
- M9 own-sites: own sites go into the Safari list too (no 10 limit there); the first 10 also stay in Screen Time (hard layer). Proposed cap for the Safari part: 500 own sites (keeps the UI sane). **Default decision, owner may overturn.**
- Turning a category **off** goes through the existing weakening gate (`web_filter_off` weaken change, LV-10/11, WB-5); removing an own site through `remove_custom_domain`. After the gate, rebuild + reload.
- Optional "Test now" button (foreground only): opens a hidden `SFSafariViewController` on a canary URL that the canary rule blocks; a load means the rules are not active. Pattern used by Firefox Focus (developer code). Content: a request to `https://example.com/?ungoon-canary-<fixed>` — reserved domain, no user data. **UNVERIFIED** reliability; ship only if device test 10 is stable.
- Copy in EN + DE (NFR-9).

---

## 7. Detection and partner alerts (owner rules 2026-12-07)

### 7.1 Signals
| Signal | How | Seen by Ungoon? |
|---|---|---|
| Main switch off in Settings | `isEnabled == false` while `expectedEnabled` (App Group) is true | **Yes** (verified API; behaviour with profiles UNVERIFIED) |
| Rules failed to load (reload error, compile error) | error from `reloadContentBlocker` | Yes |
| State call fails (e.g. in background) | error from `stateOfContentBlocker` | Yes |
| Private Browsing switch off | — | **Probably no** (device test 6) |
| Profile without the extension | — | **Probably no** (device test 7) |
| Per-site "Use Content Blockers" off / "Reload Without Content Blockers" | — | **No** (no API) |
| App deleted | 36 h heartbeat (TA-3) | Yes, via the server |

### 7.2 Rules (classifier truth table, tested in UngoonCore)
| Situation | User sees | Partner |
|---|---|---|
| Switched off in Settings (was on, Ungoon did not change it) | "Switched off in Settings" + repair button | **Told at once** at that run: "{name}'s Safari website list was switched off." No site, no category. (owner rule) |
| Fault (rules not loading, state call error) | "Not working" + "Try again" | **Not told** (owner rule: fault → no partner alert) |
| Service problem | — | Not applicable in v1: there is no Ungoon service in this design. If list downloads are added later (owner question 2), a download failure is a **quiet passive notification** to the partner ("… service has a problem. Nothing {name} did.") per the owner rule — needs `interruption-level: passive` and no sound in `push.ts` (today every push has `sound: default`) |
| Back on after "switched off" | "On" | Quiet "restored" (reuse `protection_restored`) |
| Never set up | "Not set up" | Not told (it was never on) |

**Open risk, stated to the owner (same as in 08):** if `isEnabled` turns out to read `true` after a Settings switch-off, or `false` when the state call merely fails, "switched off" and "fault" would mix. Device test 5 is the hard gate; if they cannot be told apart, the partner rule needs a new owner answer before any partner copy ships.

### 7.3 Where it is detected
- Every foreground (with the TA-5 self-check) and in the existing BGTask heartbeat (`ch.phish.ungoon.heartbeat`, `BackgroundCheckIn`). The app writes `expectedEnabled` before any change it makes itself.
- The heartbeat carries `web_blocker_state`, so the **server** can raise "switched off" even if the app's own tamper report fails (same pattern as `auth_status` → `auth_revoked`, 03 Tech §7.3).
- Copy: the partner hears "the next time {{APP}} runs on the phone, or after at most 36 h".

---

## 8. Backend changes (enum-only, PR-1 / AR-8; migration + `privacy-allowlist.json` + pgTAP)

Fits D7: only states, never a site, list or category.
- `tamper_kind` += `web_blocker_off` (device-reported **and** heartbeat-derived). Partner-alerting like `auth_revoked`; one open episode per user (extend the `tamper_events_one_open_episode` partial index).
- `notification_type` += `web_blocker_off`. Restore reuses `protection_restored`.
- New enum `web_blocker_state` (`not_set_up`, `on`, `off`, `fault`); column `heartbeats.web_blocker_state web_blocker_state null` (null = old app versions). Server rule: `off` → open `web_blocker_off` episode; `on` → resolve it + `protection_restored`; `fault` / `not_set_up` → nothing.
- `report_tamper_event` accepts the new kind (it already rejects only `heartbeat_missing` / `threshold_raised`).
- `api/openapi.yaml`: `Heartbeat.web_blocker_state`, `TamperReport.kind` enum; `HeartbeatPayload` / `TamperEventKind` in `UngoonCore/Privacy/Payloads.swift` + `OutboundPayloadKeys.allowlist`; `push.ts` loc-key `push.web_blocker_off` (EN+DE).
- **Name clash avoided:** `weaken_change` already has `web_filter_off` (a module's web filter turned off *in the app*, a weakening). The new kind is a different thing (Safari's switch), hence `web_blocker_*`.
- `privacy-reviewer` agent reviews; developed and tested on the **local** Supabase stack only; `db push --remote` only when the owner asks.
- Deferred URL-filter enums (08 §6.3) are **not** added now.

---

## 9. Slices

| # | Slice | Size | Where | Gate |
|---|---|---|---|---|
| 0 | **Spike**: minimal content-blocker target in a branch of `project.screentime.yml`, rule shapes A and B with 5k / 47k / 100k domains (generated on the NUC); device tests 1–12 (§11). Registers App ID `ch.phish.ungoon.SafariBlocker` | S–M | Mac + owner's iPhone | owner registers the App ID (or Xcode does it); free |
| 1 | UngoonCore: `SafariBlockerAdapter`, state, fake, `SafariBlockerRules` builder, tamper classifier, normaliser reuse, ADR-0003 | S | NUC | parallel to 0 |
| 2 | List pipeline `scripts/safari-blocker/` (fetch/verify, normalise, guards, diff card, manifest, sha check) — mostly reuse of 08 §5 design | M | NUC | parallel to 0 |
| 3 | App integration: extension target, App Group file I/O, real adapter, reload/state calls, M9 row, setup sheet, own-sites Safari part, weakening wiring, BGTask state read, EN+DE copy, `verify.sh` checks | M | NUC writes code; Mac compiles and runs | 0 results (rule shape, device test 5) |
| 4 | Backend enums + heartbeat column + server rule + OpenAPI + payloads + push loc-key, pgTAP | S | NUC (local stack) | device test 5 (hard gate for partner copy) |
| 5 | TestFlight build 4 with the blocker; owner on-device checklist (§11 TestFlight part) | S | Mac + owner | 3 + 4 |
| 6 | *Later, owner question 2:* signed list download without an app update | M | NUC + Mac | separate decision |
| 7 | *Later:* other-browser suggestion polish, Safari web-extension block page, unparking the URL filter (08) | — | — | separate decisions |

Total for v1 (slices 0–5): **M** overall, about **1–2 weeks** of agent work plus the Mac/owner test days. No waiting on Apple.

---

## 10. Tests

- **UngoonCore (NUC):** rule builder (count ≤ 150k, lowercase ASCII/Punycode only, `*` prefix, dedupe, deterministic bytes, canary first, category on/off, own sites merged and capped); classifier truth table (§7.2, incl. Ungoon's own change, never set up, restore, state-call error = fault not off); fake adapter state machine; payload contract for the new enum.
- **Pipeline:** Gespa signature fail → abort, last good kept; ESBK sanity; diff guard; never-block guard; licensed Swiss keys present; manifest sha256s.
- **Backend:** pgTAP for enum, column, one-open-episode, heartbeat-derived episode + resolve; allowlist check; `report_tamper_event` accepts the kind.
- **Lint/build:** extension only in the screentime spec; appex in `PlugIns/` with `com.apple.Safari.content-blocker`; App Group on app and appex; list sha256s match; no URL/domain in any log line (`check-privacy-allowlist.sh` style grep on the new files).
- **AppTests:** M9 row renders all states from the fake; setup sheet; partner copy never contains a domain or category; rebuild + reload after a weakening; no reload when rules bytes are unchanged.

---

## 11. On-device checklist (Mac + owner; real iPhone; record the iOS version first)

Spike (development build):
1. Setup: `openExtensionsSettings` lands on our extension page; write down the exact Settings path and labels (Allow Extension, Private Browsing, profiles).
2. Rule shape A vs B at 5k / 47k / 100k: reload time, success in 20 reloads, any 4097 error, any extension crash. Pick the shape.
3. Blocking: `bet365.com` blocks `www.`, `m.`, paths; a Punycode domain; what the blocked page looks like (screenshot for copy).
4. Coverage: Safari normal, Safari private, `SFSafariViewController` (e.g. a link from Mail or an app using the Safari sheet), Chrome, Firefox, an in-app browser (Instagram/Discord), a link tapped in WhatsApp/Telegram.
5. **`isEnabled` after**: (a) Settings switch-off, (b) switch back on, (c) reboot, (d) app update. **Hard gate for partner copy (slice 4).**
6. Private Browsing switch off → does `isEnabled` change? Is a listed site then open in a private tab?
7. Create a new Safari profile → is the extension on there? Does `isEnabled` change?
8. Per-site: "Turn off Content Blockers" and "Reload Without Content Blockers" on a blocked page — does it open? Does anything observable change for Ungoon?
9. `stateOfContentBlocker` and `reloadContentBlocker` inside a BGTask run (locked phone): work or error?
10. "Test now" canary in a hidden `SFSafariViewController`: reliable 10/10?
11. VPN check: another VPN app on + a DNS-over-HTTPS profile + iCloud Private Relay → still blocked.
12. Coexistence with the ManagedSettings `.auto` filter + 50 domains (both block; which error page wins).

TestFlight: repeat 1, 3, 4, 5, 11; delete the app → partner gets the 36 h alert (existing).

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
| Reliable load of ~47k domains | **UNVERIFIED**; developer report of failures at 45k `url-filter` rules on iOS 18 (FB16477099) → spike test 2 |
| `if-domain` matches the URL being opened for main-frame loads | **verified** in WebKit `main` source; behaviour on iOS 26.5/27 build → device test 3 |
| Content blockers on by default in Private Browsing | **verified** (WebKit blog, WWDC23-10119) |
| `isEnabled` reflects Private / profile / per-site switches | **UNVERIFIED** (device tests 5–8) |
| State/reload calls work in a BGTask run | **UNVERIFIED** (device test 9) |
| Not applied in Chrome/Firefox/in-app web views | inference from API design; device test 4 |
| Blocked page wording | **UNVERIFIED** (device test 3) |
| Settings path Settings › Apps › Safari › Extensions; per-profile toggles | **verified** (Apple iPhone User Guide) |
| No ManagedSettings control over Safari extensions | **verified** (`SafariSettings` = cookies + AutoFill only) |
| App Review: no account-type restriction for content blockers | **verified** as far as the guidelines go (4.4.2 has none; 5.4 organisation rule is for VPN apps); no reviewer statement |
| Canary "Test now" detection | developer pattern (Firefox Focus); **UNVERIFIED** |

---

## 15. Proposed platform-fact updates (not applied; spec-keeper applies after owner answers)

- **New PF-41:** Safari content blocker: ≤ 150,000 rules per extension; app builds rules in the App Group and calls `reloadContentBlocker`; `isEnabled` via `getStateOfContentBlocker`; `openExtensionsSettings` iOS 26.2+; applies to Safari + `SFSafariViewController` only; runs in WebKit before networking, so VPN/DoH/Private Relay cannot bypass it — **verified**; reload reliability at ~47k and background calls **UNVERIFIED**.
- **New PF-42:** Safari per-site / Private Browsing / profile switches for content blockers exist and cannot be locked by ManagedSettings — **verified**; whether they are observable — **UNVERIFIED** (device tests 6–8).
- **PF-07:** add "the Safari content blocker has no 50-entry limit (150k rules per extension)".
- **PF-16:** add "deferred 2026-12-07 in favour of the Safari content blocker ([[09 Step 7 Safari blocker]])".

Spec changes after the owner answers (not applied now): PRD WB-6 becomes "Safari list (Step 7)"; WB-4 own sites gain the Safari part; FL-10 gains the setup sheet and the tamper rule; 03 Tech R-14 points here; ADR-0003; privacy allowlist gains `heartbeats.web_blocker_state`.
