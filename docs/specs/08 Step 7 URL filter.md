---
type: plan
status: draft
created: 2026-12-06
updated: 2026-12-15
project: Ungoon
aliases: ["Step 7 URL filter", "URL filter plan"]
tags: [ungoon, roadmap]
---
# Step 7: Big website list through Apple's URL filter

> [!summary] What this is
> Plan only, written 2026-12-06. **Deferred 2026-12-07 (owner):** Step 7 became a Safari content blocker ([[09 Step 7 Safari blocker]], in TestFlight since build 5); this URL filter moves to a later update (§13). **Closed 2026-12-13 (owner, question 4.1):** no local VPN in v1, Apple URL filter later. Before the deferral the owner had said **yes** to Apple's URL filter for porn and gambling sites. This plan was written to replace risk **R-14**'s "nothing in v1" in [[03 Tech Architecture]]; R-14 now points to note 09 and covers only this deferred filter. Nothing of this plan runs on a phone and nothing is bought; since 2026-12-15 the U1 seam (ADR-0004 draft) and the U2 normaliser exist as code on branch `nuc/url-filter` ([[10 Round 2 to release]] lane U).
> Research and all sources: [[research/round1/url-filter]]. Earlier context: [[research/round1/web-blocking]], [[research/platform-facts]] (PF-07, PF-14..16, PF-32), [[07 Improvement Round 1]] Step 4 + Backlog B1, [[03 Tech Architecture]] (AR-1, AR-4, AR-8, D7, D8, R-13, R-14), repo `docs/decisions/ADR-0001-screen-time-adapter-seam.md`, `apps/ios/App/Sources/ScreenTime/*`, `apps/ios/project.screentime.yml`.
> Claims are marked **verified** (source in the research note) or **UNVERIFIED**. A critic pass (2026-12-06, 47 issues) is folded into the plan below; nothing from it is left as a side list.

---

## 1. Goal in plain words

Today Ungoon blocks websites with Apple's adult filter, 40 gambling sites, 10 of your own sites and the sites you pick. That is the most Screen Time allows (50 typed sites per phone, PF-07).

Step 7 adds a second layer with no size limit: Apple's **URL filter**. It works in Safari, in apps that show web pages with Apple's web view, and in apps that load pages with Apple's standard networking. It can block **thousands of porn and gambling sites**: the full official Swiss gambling blacklists (ESBK + Gespa) plus a curated porn list.

**Ungoon's servers never learn which site you visited or which account asked.** The phone checks most sites itself. Only for a possible match does it ask our server, with an encrypted question the server cannot read, sent through Apple's relay. Our server can see that *some* phone hit something on the list, and roughly when. We keep no logs of that.

What does not change:
- Web blocking stays a hard block at every level.
- The Screen Time layer stays on as the instant, offline fallback. It keeps blocking even when the URL filter does not.
- Your own sites never leave the phone.

What is new for the user:
- One extra Apple consent: allow the filter, enter the passcode, confirm in Settings.
- A blocked site shows Safari's plain "couldn't load" error, not an Ungoon screen.
- If the filter is switched off or stops working, the partner is told (rules in §6).

Said honestly (goes into the spec and copy):
- **List updates ship with app updates in v1**, about every quarter (the ESBK rhythm). Weekly updates without an app update come later (slice 9). Removing a wrongly blocked site *can* happen without an app update (§5 step 9).
- **If Ungoon's filter server is down when a phone restarts, the big list stops working on that phone until the server is back.** The Screen Time layer keeps blocking. This is why the server gets an uptime target, monitoring and a rebuild runbook (§3).
- The filter does not catch everything.

**When it can reach testers:** a development build from the Mac can run it within days. TestFlight and App Store builds can use it only after Apple has *onboarded* our server: **4 to 10+ weeks** of waiting, no SLA, and Apple's year-end closure in between (§9 calendar). Realistic earliest TestFlight with the filter: **February to March 2027**. *(Timeline as planned 2026-12-06. Deferred 2026-12-07 by the owner, so there is no date now; it restarts from slice 0 when the URL filter is unparked.)*

---

## 2. Architecture

```mermaid
flowchart LR
  subgraph Phone["iPhone (iOS 26.5+)"]
    Safari["Safari / WKWebView / URLSession apps"]
    NE["iOS URL filter (system, neagent)"]
    Ext["UngoonURLFilter extension (ExtensionKit)<br/>NEURLFilterControlProvider<br/>returns Bloom prefilter"]
    App["Ungoon app<br/>NEURLFilterAdapter (UrlFilterAdapter seam)<br/>state check: foreground + BGTask heartbeat"]
    MS["ManagedSettings layer (unchanged)<br/>adult .auto + 40 gambling + own sites + picker tokens"]
    AG[("App Group<br/>expected-enabled flag,<br/>enabled categories")]
    Safari --> NE
    NE -- "1. Bloom check (local)" --> Ext
    App <--> AG
    Ext <--> AG
    Safari --> MS
  end
  NE -- "2. Bloom hits only:<br/>PIR query + Privacy Pass token" --> Relay["Apple OHTTP relay<br/>(sees IP, not content)"]
  NE -- "token refill<br/>(relayed or direct: UNVERIFIED)" --> Caddy
  subgraph VPS["Dedicated VPS (D8 sub-decision), only Caddy publishes :443"]
    Caddy["Caddy: TLS + HTTP/2, no access log"]
    GW["gateway.&lt;domain&gt;<br/>OHTTP gateway"]
    PIR["PIRService (hardened fork)<br/>/key + /queries internal only"]
    Issuer["issuer.&lt;domain&gt;<br/>Privacy Pass issuer"]
    Caddy --> GW
    Caddy --> Issuer
    Caddy -- "pir.&lt;domain&gt;: GET /config only" --> PIR
    GW -- "internal network" --> PIR
  end
  Relay --> Caddy
  Pipeline["NUC pipeline (per release)<br/>ESBK + Gespa + curated Swiss + porn list<br/>→ signed Bloom files + PIR DB"] -- "upload-only key, signature checked, SIGHUP" --> PIR
  Pipeline -- "Bloom files ship in app release" --> Ext
  App -- "heartbeat: web_filter_state enum only" --> Supa["Supabase (unchanged role)<br/>+ url_filter_service_status, dataset version, kill flag"]
  Probe["NUC synthetic probe + external uptime check"] -.-> Caddy
```

Key properties (verified unless marked):
- The app and the extension are **never in the filtering path** and never see URLs. The extension only hands the system a Bloom filter.
- A Bloom miss is allowed at once with no network. Only a Bloom hit becomes an encrypted PIR query through Apple's relay.
- One NEURLFilter configuration per app (`NEURLFilterManager.shared`) and one PIR use case. Porn and gambling share one PIR database.
- The PIR service's heavy endpoints (`/key`, `/queries`) are reachable **only from the gateway**, on an internal Docker network (§3).

---

## 3. Server

### 3.1 What has to run (verified: Apple Onboarding.md + WWDC25-234)

| Host | Software | Role |
|---|---|---|
| `gateway.<domain>` | `cloudflare/privacy-gateway-server-go` (BSD-3, "reference implementation, use in production at your own risk"), pinned commit | OHTTP gateway. **Must speak HTTP/2** (Caddy in front). Key config served as RFC 9458 **binary** `application/ohttp-keys` (Apple rejected JSON in one onboarding; format test in §10). Fixed `SEED_SECRET_KEY` from a secret file, never regenerated. `TARGET_REWRITES` / `ALLOWED_TARGET_ORIGINS` = the internal PIR service only; no forwarding anywhere else. Never logs inner requests |
| `pir.<domain>` | Hardened fork of `apple/pir-service-example` (Swift, Apache-2.0, "should not be run in production"), pinned to an upstream commit | PIR server, use case **`ch.phish.ungoon.url.filtering`**. Caddy exposes only `GET /config` publicly (plus whatever Apple's validation needs: spike question Q14). `/key` and `/queries` only from the gateway. **`/report` route and `reportDirectory` removed from the code.** DNS TXT `apple-url-filter=ch.phish.ungoon` (the **app** bundle ID; DTS said the form's "extension bundle ID" wording is wrong) |
| `issuer.<domain>` | Privacy Pass module of the same fork | `/.well-known/private-token-issuer-directory` (≤ 16,384 bytes, no redirect), `POST /issue`; legacy `/token-key-for-user-token` returns **the same key to every caller** |
| all | Caddy | Let's Encrypt TLS, HTTP/2, :443, subdomains only (no paths since iOS 26.4, no trailing slash). **No access log** on any host (error log only, no request headers) |

Every container except Caddy sits on an internal Docker network with **no published port**. Docker bypasses UFW (homelab gotcha), so isolation comes from not publishing ports, not from firewall rules.

### 3.2 Changes the fork needs (the example's gaps are verified in its source)
1. **Persistent issuer RSA key** loaded read-only from disk (the example makes a new key on every start, which voids every cached week-long token). Rotation procedure in §3.6.
2. Persistent **nonce (double-spend) store** with expiry. It holds no device or user value, so it may be backed up.
3. **Evaluation keys in memory only**: size-capped LRU with TTL, delete after use (iOS 27.3 sends per-request keys, ~700 KB measured for Live Caller ID; NEURLFilter sizes UNVERIFIED). A restart forces re-uploads, which is accepted. Nothing that holds a `User-Identifier` is written to disk.
4. **Bearer tokens as a list** (app token(s) + a separate Apple validation token), so a token can be added in an app update while the old one stays valid (§3.5).
5. Abuse limits (§3.5), `/healthz` that turns green only after the PIR DB is loaded, SIGHUP hot reload, log level `warn`, and a **redaction test** that fails if `Authorization`, `User-Identifier` or a request body appears in any log line.
6. **`User-Identifier` is never logged, never stored on disk, never in metrics** together with timestamps or counters. It exists only as the in-memory index from key to evaluation key.
7. **iOS 27.3 rules from day one**: power-of-two shard count, ≤ 65,536 shards, per-request evaluation keys accepted, no user tiers (first valid key in the directory).
8. A short README listing the patch set against upstream, so monthly upstream reviews stay cheap.

### 3.3 Invariants (written into the URL-filter ADR, checked daily by the monitor)
- **`shardCount` is 1** (at most 4 if the spike shows 1 is too slow). The server sees the shard index, so few shards keep that leak at ≤ 2 bits. This is a promise the device cannot check; the daily monitor (§3.7) checks the public `GET /config` and alerts if `shardCount > 4`.
- **One active issuer key** (two only during a planned rotation). The monitor alerts on more, or on a key change outside a planned rotation.
- `/report` returns 404.
- Never-change list (changing any of these likely means re-onboarding, 4–10+ weeks, plus an app update during which installed apps fail): **the domain, the three hostnames, the TXT record, the canary key, the gateway key seed, the Apple validation token, the use-case name.** Changing provider only changes A/AAAA records and is fine.

### 3.4 Where: recommendation (needs a D8 sub-decision)
**Recommend a dedicated small VPS: Hetzner Cloud CX23 (2 vCPU, 4 GB, Germany), about €6/month incl. IPv4 (price checked 2026-12-02, UNVERIFIED today), plus a domain the owner controls.** Nothing else runs on it.
- **Not hosted Supabase:** PIRService is a stateful Swift server, and Apple needs dedicated subdomains on :443 with no paths. Edge Function URLs (`/functions/v1/…`) cannot do that.
- **Not the IONOS VPS:** it runs a deliberately exposed honeypot, has 3.8 GB RAM and no swap. Usable only for a throwaway HTTPS staging test if LAN http fails in the spike.
- **Not the homelab NUC for production:** residential uptime, and D8 put the product backend off the homelab. The NUC *is* used for the permanent **staging copy** (§3.8), the pipeline and one of the two monitors.
- **AWS eu-central-2 (Zurich)** is the alternative if Hetzner's sign-up ID check stalls or a Swiss location matters (the owner has an AWS account; pricier, UNVERIFIED). Moving later is cheap only because the hostnames stay the same.
- Data on the server: no accounts, no stored IPs, no URLs in clear, no `User-Identifier` on disk. The data-location question is light, but the privacy policy still names the new processor (§4.6).

**Domain:** RDAP on 2026-12-06 returned "not found" for `ungoon.app` (looks buyable; price UNVERIFIED, `.app` can carry premium or higher renewal prices). Buy it **once, for 5–10 years, with auto-renew and registrar lock**, and make sure the card and e-mail on the registrar cannot lapse. It is a long-term commitment because of the never-change list. The domain is a **prerequisite** for fixing the invite link (the Mac found the invite pointed at `ungoon.app`, which we do not own), not the fix itself: invite links also need universal links (an AASA file + Associated Domains entitlement), separate work. Invite and universal-link hosting must **not** live on the PIR VPS (§7.9).

DNS: its **own Cloudflare zone**, separate from the homelab zone; records for `gateway.`, `pir.`, `issuer.` are **DNS-only (grey cloud)** so no third party terminates TLS or sees request timing. No homelab tunnel, Access or cache-rule patterns. The homelab CF token is read-only on zones and agent-run DNS changes are blocked on this host, so **every DNS step is an owner click** (O6).

### 3.5 Tokens and abuse (engineering decision, written into the URL-filter ADR)
How tokens work (verified, Authentication.md + HTTPEndpoints.md): the device gets one-time Privacy Pass tokens from our issuer using a bearer token; PIR requests carry only those one-time tokens. So the PIR service cannot rate-limit per client; only the issuer can, keyed on the bearer token or on the source IP.

**Chosen for v1: option B, one shared app-wide token, treated as public.**
- It ships in every binary and can be extracted. It is kept for the life of the app; the fork accepts a **list** of tokens, so a new one can be added in an app update while the old one stays valid until old versions are gone.
- Apple gets a **separate validation token** that never rotates, so app-token changes never touch the onboarding form.
- Abuse limits: a **global issuance ceiling** well above fleet need, a **per-IP issuance cap held in memory only** (no persisted IPs; works only if refills arrive direct from devices, Q12), a CPU/concurrency budget with a queue on `/queries`, and an alert on issuance spikes. `/queries` and `/key` are only reachable through the gateway, so only Apple's relay (with its own size and rate limits) can reach them.
- Accepted cost: anyone can query our PIR. Harmless for privacy, because the list is public anyway. The real risk is a flood that exhausts capacity; because filters need the server at start-up, that would switch filtering off for phones that restart during the attack. Load-test this in slice 4.

**Rejected for v1, kept as the upgrade path: option A, per-install pseudonymous tokens** minted once per install after an App Attest assertion, by a small mint endpoint on the VPS (not Supabase), storing only `hash(token)`, issue day and counters. It allows per-install limits and revocation but creates a per-install weekly volume record, and the mint must never happen at the same moment as a Supabase call. Trigger to switch: an issuance-spike alert that the global ceiling cannot absorb. Needs an app update.

### 3.6 Secrets and keys
| Secret | If stolen | If lost | Handling |
|---|---|---|---|
| Issuer RSA private key | attacker mints unlimited tokens (abuse/DoS, no privacy loss) | fleet-wide token failure → filter off at next start | generated offline, mode 600, mounted read-only. Encrypted backup (`age`) to **two** places, never on Samba, Nextcloud or MinIO (Termix rule). Restore tested once before onboarding. **Rotation**: rarely (yearly or after compromise). Generate new key → publish directory as **[new, old]** → keep verifying the old key ≥ 8 days → remove it. Scripted as a cron with a dry-run mode and a Discord alert; integration test: directory < 16 KB with two keys, old-key token still verifies after rotation |
| Gateway `SEED_SECRET_KEY` | with captured traffic, attacker strips the OHTTP layer and sees inner metadata (tokens, `User-Identifier`, sizes), not URLs | every request fails to decrypt → fleet-wide fail-open at next start | long-lived, secret file, never regenerated on redeploy, encrypted off-box backup (same rule). **No rotation until Apple answers** whether key-config changes need re-onboarding and how long the relay caches it (forum/DTS question in slice 0) |
| App token(s), Apple validation token | app token is public by design; validation token only lets someone pass as Apple's checker | — | in the fork's token list; validation token separate and permanent |

### 3.7 Monitoring and uptime
- **Uptime target 99.5%** (under ~3.6 h down per month). Reason: an outage during a phone restart switches that phone's big list off.
- **End-to-end synthetic probe every 5 min from the NUC** (Prometheus job, Discord alert, then docs-keeper): fetch the issuer directory (size < 16 KB, no redirect), get a token with the shared token, encapsulate a `/queries` request through our own gateway for the **canary** (expect 1) and for one known-absent key (expect 0), check ALPN `h2` on the gateway, and check the gateway key-config bytes are unchanged.
- **External check** so a NUC or home-internet outage is noticed too: free-tier external uptime checker on the three plain URLs plus a dead-man ping from the probe (e.g. Healthchecks.io). UNVERIFIED free-tier limits.
- **Daily invariant check** (§3.3): `shardCount`, number of issuer keys, key change outside rotation, server dataset version equals the last pipeline publish.
- Other alerts: TLS cert expiring within 14 days, disk > 80%, issuer-key file missing or changed, domain expiring within 60 days, billing alert at the provider.
- The NUC probes only these URLs. **No detailed metrics scrape of the VPS into the NUC's Prometheus**, and VPS logs and Supabase logs are never exported to the same place (no-join rule, §7.4).
- Alert-to-fix expectation for a non-technical owner: an alert goes to Discord; the NUC Claude session diagnoses and proposes the fix; owner approves anything that costs money or touches DNS. Target: acknowledged within 12 h, fixed within 24 h.

### 3.8 Operations
- **Host baseline:** nothing else on the box; SSH only over Tailscale (no public sshd); provider account with 2FA; containers non-root, read-only rootfs, `cap_drop: ALL`, `no-new-privileges`, memory and pids limits; images built from pinned upstream commits and deployed by **image digest**, with the previous digest kept for a one-command rollback (same pattern as the reel-studio rollback tags).
- **Patching:** unattended-upgrades on, **automatic reboot off**. Reboots only in a weekly quiet window (Tue 03:00 Zurich) with a Discord note before and after. Docker restart policies + healthchecks so Caddy answers 503 until the PIR DB is loaded; cold-start time measured in the spike.
- **Logs and disk:** Docker logging driver `local`, 3 × 10 MB; Caddy error log only; gateway never logs inner requests; disk alert at 80%.
- **Backups:** provider backups on (about +20%, ~€1.2/month). Safe because evaluation keys and `User-Identifier` are memory-only and the nonce store is not linkable. Plus a **"rebuild the VPS from scratch in under 1 h" runbook** (compose, secrets restore, current dataset, DNS), tested once before onboarding.
- **Staging:** a permanent staging copy of the exact production compose on the NUC (same image digests, dataset pinned to the production version), bound to `192.168.1.10` only, data under `/mnt/data/ungoon/url-filter-staging/` (root-disk rule). Development-signed builds point at it (dev builds skip the relay). **Rule:** every server change runs on staging plus one development-build device (start, canary block, restart survival) before production. The owner approves the clone and Swift build on the NUC up front (the permission classifier blocked it in the research pass).
- **Freeze during onboarding:** from the O7 submission until "Successfully Onboarded", no dataset, parameter or key changes (pipeline in dry-run). Canary and validation token stay forever. A **pre-submission script** rechecks everything Apple checks: h2, binary key config, directory < 16 KB with no redirect, TXT record, canary = 1, full OHTTP round trip.
- **Watching Apple:** a NUC cron diffs `apple/pir-service-example` OSChanges.md, Onboarding.md, Authentication.md and the swift-homomorphic-encryption releases weekly and posts changes to Discord. Upstream reviewed monthly and at each iOS beta 1 and x.3 beta (27.3-style changes come with test profiles ahead of time).
- **Exit plan:** a Supabase feature flag the app reads at launch makes it call `removeFromPreferences()`. To drop the filter (or as a kill switch after a compromise): flip the flag, ship/wait for adoption, then shut the server down. A lapsed bill or card would otherwise leave every install pointing at a dead server.

### 3.9 Who runs it, effort and cost
- Setup: the NUC Claude session (compose, Caddy, scripts, runbooks); owner approves purchases, DNS and the first SSH key on the new VPS.
- Ongoing: **about 2–4 h/month** in steady state (pipeline reviews, patch windows, alerts), **plus 1–2 days per Apple OS cycle** (26.4, 27.0 and 27.3 each changed rules within about a year), plus unplanned incidents. Done by the NUC agent with owner approvals.
- **Recurring cost:** VPS + IPv4 ~€6, backups ~€1.2, VAT if charged → **about €8–9/month**. Domain about **CHF 15–30/year**, paid several years ahead (`.app` price UNVERIFIED). External uptime check €0 (free tier). **Apple: €0** (relay and onboarding are free), **no per-query cost**.
- Load is tiny: queries happen only on Bloom hits. Apple's tuning doc for 100k rows: query ~28 KB, response 11–23 KB, ~50–65 ms server CPU.

---

## 4. iOS changes

### 4.1 Seam (follows ADR-0001; new ADR "URL filter behind `UrlFilterAdapter`", next free number when built; ADR-0003 is taken by the Safari blocker seam since 2026-12-09)
`UngoonCore` (no Apple types, NUC-buildable):
- `protocol UrlFilterAdapter: Sendable`: `status() async -> UrlFilterState`, `install(_ config: UrlFilterConfig) async throws`, `setEnabled(_ on: Bool) async throws`, `remove() async throws`, `resetCache() async throws`, `statusChanges() -> AsyncStream<UrlFilterState>`.
- `enum UrlFilterState { notSetUp, off, starting, running, failed(UrlFilterFault) }`; `UrlFilterFault` holds Ungoon-level reasons (`serverNotReady`, `extensionFailed`, `invalidConfig`, `unknown`).
- `FakeUrlFilterAdapter` (default for Simulator, previews, tests): simulates a Settings switch-off, a fault loop, a service outage and app deletion.
- `UrlFilterTamperClassifier` (rules in §6).
- `ScreenTimeAdapter` stays a **separate protocol**; different framework, different failure model.
- The URL-filter ADR also records: the shard and single-key invariants (§3.3), option B tokens (§3.5), and the **no-join rule** (§7.4).

App target, inside `#if UNGOON_URL_FILTER`, `App/Sources/UrlFilter/NEURLFilterAdapter.swift`:
1. `NEURLFilterManager.shared.loadFromPreferences()`.
2. `setConfiguration(pirServerURL:pirPrivacyPassIssuerURL:pirAuthenticationToken:controlProviderBundleIdentifier: "ch.phish.ungoon.URLFilter")`.
3. `shouldFailClosed = true` (scope disputed, device test 7) and `prefilterFetchInterval = 2700` set explicitly (docs disagree on the default: 86400 s vs 45 min).
4. `isEnabled = true`, `localizedDescription`, `saveToPreferences()`; `.configurationUnchanged` counts as success.
- Read `isEnabled`, `status`, `lastDisconnectError` (may be stale); observe `handleStatusChange()` / `handleConfigChange()`.
- **Never** set `reportEndpoint`, `reportFormat` or `reportInterval` (iOS 27+, would POST blocked URLs). CI lint fails on those names, and on iOS 27+ the app asserts at runtime that `reportEndpoint == nil` after loading preferences.
- No `urlParsingConfiguration` or regex in v1 (iOS 27 only; excluded components become a `%*` placeholder that could break bare-domain keys, UNVERIFIED). The default parser already walks parent domains.
- `refreshPIRParameters()` / `resetPIRCache()` are called **only** when the dataset version (read from Supabase) changes or after a weakening, and then only from a BGTask **after a random delay of hours**, never in the same moment as Supabase traffic (§7.4).

### 4.2 Extension `apps/ios/Extensions/URLFilter/`
- **ExtensionKit** extension embedded in the app's **`Extensions/`** folder (not `PlugIns/`), `EXAppExtensionAttributes/EXExtensionPointIdentifier = com.apple.networkextension.url-filter-control`. In XcodeGen use the `extensionkit-extension` product type (or an explicit copy-files phase to `$(EXTENSIONS_FOLDER_PATH)`); a plain `app-extension` lands in `PlugIns/` and neagent may never find it (`extensionNotFound`), which looks exactly like an Apple-side fault.
- `@main final class UngoonURLFilterProvider: NEURLFilterControlProvider` with `start()`, `stop(reason:)`, `fetchPrefilter(existingPrefilterTag:)`, all `async throws`.
- Bundles one Bloom file per category (`porn.bloom`, `gambling.bloom`, same bitCount, hashCount, seed).
- `fetchPrefilter` reads enabled categories from the App Group, ORs the matching files, returns `NEURLFilterPrefilter(data: .smallFilter(data) or .temporaryFilepath(url), tag: sha256, bitCount:, hashCount:, murmurSeed:)`. First call must be non-nil; return **nil** when the tag is unchanged.
- `stop(reason:)` writes a best-effort timestamp to the App Group (hint only; reason is always `.none` per a developer measurement, not called on app deletion).
- No networking in the extension (AR-4 holds).

### 4.3 Identifiers, entitlements, Info.plist
- New App ID **`ch.phish.ungoon.URLFilter`** with the Network Extensions capability (owner, O3).
- `com.apple.developer.networking.networkextension = [url-filter-provider]` on **both** app and extension; not a separate capability request. App Group `group.ch.phish.ungoon` added to the extension. **Not** added to the DeviceActivityMonitor extension.
- **App** Info.plist: `NSPIRConfiguration` = { `PIRServerURL` = `https://pir.<domain>`, `PrivacyPassIssuerURL` = `https://issuer.<domain>` }, host only, equal to the runtime values (enforced from 27.3). Fed from a per-configuration build setting so a development build can point at the staging server. Whether `http://<ip>:<port>` still passes on 27.3+ dev installs is **UNVERIFIED** (spike Q2).

### 4.4 Specs and build checks
- New **`apps/ios/project.urlfilter.yml`** = `project.screentime.yml` + flag + extension + entitlement. TestFlight and App Store builds keep using `project.screentime.yml` until Apple shows **"Successfully Onboarded"** (otherwise the build ships a filter stuck in `serverSetupIncomplete`).
- `verify.sh` / archive checks (same style as the Mac's BGTask Info.plist check):
  - a `project.screentime.yml` archive: `codesign -d --entitlements` must **not** contain `com.apple.developer.networking.networkextension`;
  - a `project.urlfilter.yml` archive: the app and the appex both show `url-filter-provider`; the bundle has `Extensions/UngoonURLFilter.appex` with the ExtensionKit point identifier;
  - Release and TestFlight `NSPIRConfiguration` equals the production https hosts exactly: no `http`, no IP literal, no port;
  - the Info.plist hosts equal the runtime config constant.
- Adding the Network Extensions capability to the main App ID changes its provisioning profile; harmless for builds 3/4 as long as the screentime spec carries no NE entitlement (checked above).

### 4.5 UI (M9 + module flow)
- One status row, "Big list (Apple URL filter)": Off · Waiting for setup · On · Switched off in Settings · Not working · Service problem (not your phone).
- Just-in-time setup sheet from M9 or the Porn/Gambling flow. **Never during onboarding.** Return path after Settings re-checks the state.
- M9 shows the dataset version, its date and the shard count (privacy transparency).
- M9 states that a fault breaks the commitment the same way as switching the filter off (§6).
- Copy in EN + DE (NFR-9; `verify.sh` already fails on a key without German).
- Turning a category **off** goes through the weakening gate (LV-10/11, WB-5); after the gate the app calls `resetCache()` and re-saves, because a cached "block" answer and an un-refetched prefilter could keep the site blocked. Copy promises no exact delay: **"can take up to a day"** until device tests 11–12 have measured it. Turning a category **on** applies the ManagedSettings part at once; the big list follows within the fetch interval.

### 4.6 App Review and privacy (release slice)
- **Never submit a urlfilter build for App Store review before "Successfully Onboarded" plus a passing TestFlight run with server-side token enforcement on.** The server must stay live and unchanged during review.
- Reviewer-note template: what the filter does, the passcode + Settings consent flow, the fact that no URL leaves the phone in clear.
- Privacy policy update: new processor (Hetzner, Germany), what it handles (encrypted queries, possibly device IPs at token refill, no logs kept). App Privacy label re-checked.

---

## 5. List pipeline (NUC, extends `~/ungoon/scripts/gambling-list/`)

New `scripts/url-filter/`. Outputs to `/mnt/data/ungoon/url-filter/<date>/` (root-disk rule). **Runs per app release** until slice 9 (weekly Bloom download) exists, plus out of band for false-positive removals only. Any fetch, verify or parse failure **keeps the last good dataset** and alerts; it never publishes partial data.

1. **Fetch and verify**
   - Gespa txt: RSA-2048/SHA-256 signature plus pinned key hash ("Verified OK" today). A Gespa key change is a manual re-pin with its own alert.
   - ESBK PDF: sha256, newest dated file, `pdftotext -layout`, date column required on every row.
   - Community porn list pinned by git commit SHA (could be rewritten or disappear: last good copy kept).
   - Curated legal-Swiss entries from `apps/ios/App/Resources/gambling-domains.json` (licensedCH + lotteryCH, 16 entries).
2. **Content v1**
   - **Gambling** = curated Swiss + ESBK + Gespa, about 4,820 keys. Not Block List Project gambling (misses 44% of the Swiss list, blocks sports-news and score sites).
   - **Porn** = StevenBlack/Sinfonietta porn (MIT, about 42k keys after normalising), on top of Apple's `.auto` filter, which stays on.
   - The big Block List Project list (about 937k) only after a review pass (owner decision 2).
3. **Normalise:** lowercase, IDNA→Punycode, strip leading `www.`, drop keys whose parent is listed, Public Suffix List guard, no wildcards or regex.
4. **Allowlist:** owner-reviewed false-positive file in the repo, a reason per line.
5. **Never-block guard:** any key in the Tranco top ~20k or in a hand-kept "never block" list (Apple, Google, banks, Swiss government, news) is held unless explicitly on the reviewed list.
6. **Canary:** `www.apple.com/url-filter-test` = 1 written literally, plus `apple.com/url-filter-test` until Apple confirms which form validation uses. Kept forever.
7. **Diff guard per category:** gambling ±15% (normal in ESBK quarter months), porn ±10%; hold if any licensedCH/lotteryCH key or the canary is missing. **Every added and removed key** is listed in a human-readable diff. The NUC Claude session reviews it and posts a summary card (counts, sample adds and removes, Tranco hits) to a Discord channel for the owner's ✅, the same pattern as the Script/draft cards. Counts alone are not enough.
8. **Build**
   - Bloom per category with Apple's exact scheme: FNV-1a 32 as h1, seeded MurmurHash3 32 as h2, `(h1 &+ i &* h2) % bitCount`, UInt32 wraparound, UTF-8. Same bitCount, hashCount and seed everywhere, sized for the **union** at p ≈ 1e-5 (~0.2 MB for 47k keys, ~3 MB at 1M; far below the ~90 MiB neagent kill in a forum report).
   - Swift implementation in UngoonCore. **Test vectors come from Apple's BloomFilterTool on the Mac** (sample code, likely macOS-only): run it on a fixed 20-URL list and commit the plist and txtpb as fixtures. The NUC implementation depends on those fixtures.
   - PIR `input.txtpb` (value `"1"`) → `PIRProcessDatabase` with `requirePowerOfTwoShardCount: true` and **shardCount 1** (§3.3).
   - **Sign** the artefacts on the NUC: DB + manifest (sha256, key count, shard count, dataset version).
9. **Publish**
   - Upload with an **upload-only SSH key with a forced command** (like the honeypot `hpw` key). The VPS verifies the signature and the invariants (canary present, licensed Swiss keys present, `shardCount ≤ 4`) before SIGHUP. Tested on staging first (§3.8).
   - The PIR DB is a **superset of every Bloom filter still in use**: keys are deleted only after app versions that ship them are gone. CI check: every key in the shipped Bloom filter is in the PIR DB, or is a documented allowlist removal (a Bloom key missing from PIR would be a silent bypass).
   - Out of band, **only false-positive removals**: deploy the PIR DB, bump the dataset version in Supabase; apps call `resetCache()` after a random delay of hours. Unblocking a wrongly blocked site then takes hours, not a release cycle.
   - Bloom files ship with the next app release. New domains (e.g. new ESBK entries) wait for that release until slice 9.
10. M9 shows the dataset version and date.

Cadence: ESBK quarterly (late Feb, May, Aug, Nov), Gespa irregular, porn list per release. Rotate the device prefilter at most weekly (a forum report says old prefilters are not freed).

Legal reuse: ESBK/Gespa lists are official rulings, very likely free under URG Art. 5 (legal reading, not counsel). Keep MIT notices; no GPL lists (HaGeZi, OISD).

---

## 6. Tamper and partner alert

### 6.1 Detection
- The app reads `isEnabled`, `status`, `lastDisconnectError` on every launch and foreground **and in the existing BGTask heartbeat** (`ch.phish.ungoon.heartbeat`, `SystemBackgroundRefreshScheduler` / `BackgroundCheckIn`). Every heartbeat carries `web_filter_state`. Whether `loadFromPreferences` works in a background launch is spike question Q8.
- No DeviceActivityMonitor path (it would need the NE entitlement on that extension; loading preferences from an extension is undocumented).
- Before any change Ungoon makes itself, the app writes `expectedEnabled` to the App Group.
- The extension's `stop()` timestamp is a hint only. App deletion removes the configuration without stop(); the only signal is the **36 h heartbeat (TA-3)**.
- So the partner hears **the next time Ungoon runs (foreground or background), or after at most 36 h**. The copy says exactly that.

### 6.2 Rules (classifier truth table, §10)
- `isEnabled == false` while `expectedEnabled == true` → **switched off** → partner push at that run: "{name}'s website filter was switched off." No site, no category.
- **Configuration removed** (deleted under Settings › General › VPN & Device Management while {{APP}} expects it on and last saw it on) → also **switched off**: partner alert once, heartbeat `off`, M9 offers setup again (**✅ owner 2026-12-15**; as in the ADR-0004 draft on branch `nuc/url-filter`). Deleting the app cannot look like this, because the App Group (and the expected state) goes with the app; app deletion stays the 36 h heartbeat case (§6.1). The exact Settings path is **UNVERIFIED** (device test 1 records it).
- `status` not running while `isEnabled == true` → **fault**. The user sees "Not working" at once.
  - Partner told after **4 h** of continuous fault (owner decision 3; range 2–6 h), worded neutrally: "{name}'s website filter isn't working right now."
  - **Repeated faults** (more than 2 in 7 days, however short, including faults right after a reboot or while another VPN is active) escalate to the partner as a weakening signal (count only, no detail).
  - A fault is **device-side** when the server probe is green at the same time; that wording goes into the partner message.
- `url_filter_service_status` (Supabase, §6.3) not `ok` → the fault clock stops, no partner escalation, the user sees "Ungoon's website filter service has a problem, not your phone." This prevents a server or Apple-relay outage from sending a flood of partner alerts.
- Back to running → "restored" notification.

**Hard gate:** no partner-alert copy and no backend migration for this section ships before the spike (device test 5) has recorded `isEnabled`, `status` and `lastDisconnectError` for (a) a Settings switch-off, (b) an in-app disable, (c) server down, (d) a reboot while offline, (e) the configuration deleted in Settings. **If (a) cannot be told apart from (c)/(d)**, fall back to one neutral rule: expected-enabled + any not-running state for more than the grace period → "{name}'s website filter isn't running", and tell the owner (decision 3 already covers it).

### 6.3 Backend (enum-only, fits PR-1 / AR-8 allowlist; migration + `privacy-allowlist.json` + pgTAP)
- `tamper_kind` += `web_filter_off`, `web_filter_fault`
- notification types += `web_filter_off`, `web_filter_fault`, `web_filter_restored`
- `heartbeat.web_filter_state` enum `on | off | fault | not_set_up`
- service-wide (not per user): `url_filter_service_status` enum `ok | degraded | outage` (set by the monitor or by hand), `url_filter_dataset_version`, `url_filter_kill` flag (exit plan §3.8)

Revoking Screen Time (TA-1) and switching the URL filter off are independent switches; each has its own detection.

Later, separate owner decision (not now): `denyAppRemoval` during Lockdown (only a speed bump under `.individual`; one report says it got stuck after revocation).

---

## 7. Privacy (D7) argument

D7: the backend never learns app or site identity.

1. **No site leaves the phone in clear.** A Bloom miss is decided on the device. A Bloom hit goes out as a homomorphically encrypted keyword-PIR query; the server computes on ciphertext (verified, PrivacyExplanation.md).
2. **PIR queries are relayed.** They pass Apple's OHTTP relay, so our gateway never sees the device IP, and Apple's relay never sees the content (verified). **Token refills may reach our issuer directly** (UNVERIFIED, Q12; only a TestFlight build after onboarding can answer it, because dev builds skip the relay). Until answered, we assume the issuer sees device IPs. From iOS 27 the refill batch size follows the device's average use, so the issuer **may see a device IP and roughly how often that device hits listed sites, never which sites, and never the Ungoon account.** We keep no IP logs.
3. **Queries are pseudonymous per device, unlinkable to the Ungoon account.** `/config`, `/key` and `/queries` carry a pseudorandom `User-Identifier` header the server needs to find the evaluation key, and the uploaded key is stable until rotated. So the server *could* build a per-device hit history. We prevent that: `User-Identifier` lives only in memory, is never logged, never on disk, never in metrics; keys are deleted after use (27.3 single-use keys help). How often iOS rotates `User-Identifier` is UNVERIFIED (Q13).
4. **No-join rule** (the URL-filter ADR + ops runbook): the same operator runs Supabase and the VPS, so timing could link them. Therefore: PIR cache resets, parameter refreshes and any future token mint never run in the same moment as Supabase traffic (BGTask, random delay of hours); the VPS stores no IPs, no `User-Identifier`, and at most hour-granular aggregate counts; VPS and Supabase logs are never exported to the same place.
5. **Small residual leaks, stated honestly:** the server sees the **shard index** (with shardCount 1, nothing; ≤ 2 bits at 4) and **that** a Bloom hit happened, and when. The small bound depends on Ungoon keeping few shards, which the daily monitor checks (§3.3) and M9 shows.
6. **Reporting off on both sides:** never set `reportEndpoint` (lint + runtime assert); the server has no `/report` route at all (test asserts 404).
7. **Own sites stay out of the server.** A URL is blocked only if the shared database contains it, so uploading a personal site would reveal it and block it for everyone. Own sites stay in ManagedSettings `blockedByFilter` (device only); their storage follows the owner's answer to the Mac's **backup question 1**.
8. **Supabase gets only enums** (§6.3).
9. **Host separation** (D8): a later Bloom download (slice 9) always fetches **all** category files, unauthenticated, from a static no-log host separate from Supabase auth and from the PIR VPS, after a random delay, never with the heartbeat. Invite pages and `apple-app-site-association` live on another host or subdomain, never on the PIR VPS.
10. **Log policy (one line in the spec):** no access logs on any VPS host; error logs carry no request headers or bodies; Docker logs rotate at 3 × 10 MB; a test greps logs after a synthetic query session.
11. **Spec and copy wording:** "Ungoon's servers never learn which site you visited or which account asked. They can see that some phone hit something on the blocklist, and roughly when. We keep no logs of that." Plus: "The filter doesn't catch everything." The issuer-IP sentence stays marked UNVERIFIED until Q12 is answered.

---

## 8. What the OWNER must do

> [!note] Paused 2026-12-07: the URL filter is deferred (§13). These actions apply when it is unparked. References to build 2 and to the Mac reflect 2026-12-06; the MacBook has been broken since about 2026-12-10 and builds now run on GitHub's macOS runners.

| # | Owner action | When |
|---|---|---|
| O1 | developer.apple.com/account → Membership details: tell us the **Entity type** (Individual or Organization) | ✅ done 2026-12-07: **Individual** (§13) |
| O2 | Ask Apple in **three places** (we draft the text): (a) a Developer Forums post tagged *Network Extension* (DTS engineers answer URL-filter threads there), (b) a **DTS code-level support request**, (c) App Store Connect → Contact Us. Question: "Can an Individual team register a URL Filter in CloudKit Console Identity & Trust and ship it on the App Store?" The forum post also asks whether gateway key-config changes need re-onboarding and how long the relay caches it. **Timebox 14 days** (until ~20 Dec). No answer → go ahead anyway (§9, slice 0) | forum post ✅ 2026-12-07, Apple DTS answered 2026-12-08 (§13; key-config part unanswered); DTS request and App Store Connect contact not recorded |
| O3 | Register App ID `ch.phish.ungoon.URLFilter` with Network Extensions (or let Xcode do it during the spike) | spike |
| O4 | **Device for the spike.** Best: a spare iPhone. Otherwise first finish build 2's on-device checklist, because the spike installs a development build with the same bundle ID **over the TestFlight build 2** until you reinstall from TestFlight. Steps: plug into the Mac, let Xcode register the device (UDID), turn on **Developer Mode** (Settings → Privacy & Security; needs a restart), trust the developer profile. Tell us the exact iOS version (26.5.x, 27.x, or a beta with the 27.3 test profile): the rules differ | spike |
| O5 | Approve the D8 sub-decision and pay: VPS (Hetzner; may ask for ID verification, allow a few days) + domain (5–10 years, auto-renew, registrar lock, a card that will not expire unnoticed). Turn on 2FA and billing alerts; add a backup payment method | after slice 0 |
| O6 | DNS clicks with our step text: create the new zone in Cloudflare, add A/AAAA for `gateway`, `pir`, `issuer` (**grey cloud / DNS only**) and the TXT `apple-url-filter=ch.phish.ungoon` on `pir`. First SSH key on the VPS (we give the line to paste) | server slice |
| O7 | CloudKit Console → Identity & Trust → URL filter form, as **Account Holder** in a browser. The NUC produces a field-by-field sheet to copy: bundle ID `ch.phish.ungoon`, the exact **gateway key-config URL** and gateway URL, issuer URL, service URL, the **validation** bearer token, sizes (inner sizes + headroom, with the inline-key note; the form says 30 kB average), average RPS per continent. Production bundle ID only, only while everything is live and the pre-submission script is green | server live |
| O8 | Watch the status: "In Review" → "Approved" (**not enough**, gives `serverSetupIncomplete` loops) → "**Successfully Onboarded**". Then tell us | weeks |
| O9 | Run the on-device checklist (§11) on the TestFlight build | after O8 |
| O10 | ✅ or ❌ on each list-change card in Discord (§5 step 7) | per release |

**If Apple refuses an Individual team:** either (a) stay on the ManagedSettings layer only (today's 50-site limit, honest copy), or (b) the owner sets up an organisation: register a company (e.g. a GmbH or a sole-proprietorship entry in the commercial register; costs and time vary, UNVERIFIED), get a free **D-U-N-S number** (Apple says up to about 2 weeks, UNVERIFIED), then migrate the developer account (Apple Developer Support; days to weeks). Realistic total: 1–2 months and a few hundred francs or more. That would be a new owner decision then, not now.

---

## 9. Slices (order, size, where)

| # | Slice | Size | Where | Gate |
|---|---|---|---|---|
| 0 | O1 + O2. Evidence note: a competitor (SuperBlocker) ships under a personal name, **weak evidence** (its account type is unconfirmed) | S | owner | start today; 14-day timebox. No answer → continue: the server costs ~€9/month and the Identity & Trust submission is itself the real eligibility test |
| 1 | **Development-build spike.** Minimal ExtensionKit extension + `NEURLFilterAdapter` under `project.urlfilter.yml`; upstream pir-service-example **on the Mac**, same Wi-Fi as the phone, over http (fallback: a throwaway HTTPS subdomain via Caddy on the IONOS VPS, staging only); tiny list (Gespa + canary + 2 test porn domains). The spike server keeps no request logs and is stopped afterwards; test list only, owner's own device only. Answers Q1–Q16 and device tests 1–12 (§11). Measures DB size, RAM, cold-start time, query and key sizes for 5k / 47k / 1M keys | M | Mac | O3, O4; free, no domain, no onboarding |
| 1a | **Hard gate after the spike:** device test 7/7b (server down + reboot with `shouldFailClosed = true`) recorded, and device test 5 recorded. Results go to the owner before any money is spent | — | — | slice 1 |
| 2 | Core seam: `UrlFilterAdapter`, `UrlFilterState`, fake, `UrlFilterTamperClassifier`, Bloom builder, the URL-filter ADR. **Bloom test vectors are a Mac step** (BloomFilterTool on 20 URLs → fixtures); the NUC part depends on them | S | Mac (vectors) + NUC | parallel to 1 |
| 3 | List pipeline (§5): signing, never-block guard, per-category diff guard, Discord review card, Bloom ⊆ PIR check | M | NUC | parallel to 1 |
| 4 | Production server: VPS, domain, Caddy, gateway, hardened PIRService fork, internal network, secrets + off-box backups, staging copy on the NUC, synthetic probe + external check, daily invariant check, abuse load test, gateway key-config format test, rebuild runbook tested once, then docs-keeper | L | NUC → VPS | slice 0 done (answer or timebox) + 1a + O5 + O6 |
| 5 | Onboarding: pre-submission script green, then O7; freeze until onboarded | S work / **4–10+ weeks wait** | owner + NUC sheet | 4 live |
| 6 | App integration: M9 row, setup sheet, return path, BGTask state read, tamper wiring, backend enum migration incl. service status + dataset version + kill flag, EN+DE copy, report lint + runtime assert, archive/Info.plist checks | M | NUC + Mac build | 1a (device test 5 hard gate) |
| 7 | TestFlight with `project.urlfilter.yml`, internal testers only, **server-side Privacy Pass enforcement ON** (a forum team saw TestFlight never fetch tokens). Measures Q12 (issuer source IPs) | S | Mac + owner | O8 "Successfully Onboarded" |
| 8 | App Store release: reviewer note, privacy policy + App Privacy label, server frozen during review | S | Mac + owner | 7 passed |
| 9 | Later: weekly Bloom download (all categories, static no-log host); per-category OR toggles; slot re-split (e.g. 20 Swiss fallback + 30 own); private per-user unblock spike; `denyAppRemoval`; option A tokens if abuse appears | M each | — | separate decisions |

Meanwhile, the app ships with the ManagedSettings layer plus the Safari content blocker ([[09 Step 7 Safari blocker]], since build 5).

**Calendar (as planned 2026-12-06; void since the deferral on 2026-12-07, no new date):**
- Dec 2026: slice 0 (answer or timebox by ~20 Dec), slice 1 spike on the Mac, slices 2–3 in parallel.
- Late Dec / early Jan: slice 4 if slice 0 and 1a allow it. **If O7 is submitted after about 18 Dec, expect no movement until after Apple's holiday closure** (Apple's year-end shutdown is usually about 22–28 Dec, UNVERIFIED for 2026).
- Jan 2027: submit O7; slice 6 in parallel.
- **Feb–Mar 2027 at the earliest:** "Successfully Onboarded" → TestFlight with the filter (slice 7). App Store (slice 8) after that.

---

## 10. Tests

- **UngoonCore (NUC):**
  - Classifier truth table: switched off · fault < grace · fault > grace · repeated faults (> 2 in 7 days) · fault after reboot/VPN · fault while service status ≠ ok (suppressed) · device-side fault · restored · app-initiated change · neutral fallback rule.
  - Fake adapter state machine incl. outage and deletion.
  - Bloom builder bit-exact against the BloomFilterTool fixtures (UInt32 wrap); OR-combine equals union-built filter.
  - Normaliser: www strip, Punycode, parent prune, PSL guard, canary present.
- **Pipeline:** Gespa signature fail → abort, last good kept; ESBK row-count/date sanity; per-category diff guard holds; never-block/Tranco guard holds; licensedCH keys present; every Bloom key is in the PIR DB; signature verified on the VPS side before reload.
- **Backend:** pgTAP for the new enums and service-wide flags; allowlist CI check passes; heartbeat accepts `web_filter_state`.
- **Lint / build:** grep fails on `reportEndpoint|reportFormat|reportInterval`; `NSPIRConfiguration` host equals the runtime constant; Release/TestFlight plist has production https hosts only (no http, IP, port); screentime archive has **no** NE entitlement, urlfilter archive has it on app + appex; appex sits in `Extensions/` with the ExtensionKit point identifier.
- **AppTests:** M9 row renders all 6 states from the fake; setup sheet flow; partner copy never contains a domain; `resetCache()` called after a weakening; no PIR reset in the same run as a Supabase call.
- **Server (staging, then production):**
  - `/config` reachable unauthenticated; `/key` and `/queries` **not** reachable directly on `pir.<domain>`, only through the gateway; gateway refuses other targets.
  - Gateway key config: Content-Type `application/ohttp-keys`, parses per RFC 9458 §3 (2-byte length prefix + key config), full OHTTP round trip to `/config` with a client library (e.g. swift-nio-oblivious-http or ohttp-go).
  - Issuer directory < 16 KB with no redirect, also with two keys; old-key token still verifies after rotation; restart keeps the issuer key.
  - `openssl s_client -alpn h2` on the gateway; canary returns 1, absent key returns 0.
  - `POST /report` → 404.
  - Log redaction test after a synthetic query session (no `Authorization`, `User-Identifier`, body; no access log lines).
  - Abuse load test: issuance flood hits the ceiling, `/queries` queue holds, real-client probe stays green.
  - Rebuild-from-scratch runbook run once.

---

## 11. On-device checks (real iPhone only; the Simulator is not supported)

Spike (development build; record the device's iOS version first):
1. Allow → passcode → Settings flow; write down the **exact Settings path and label** (app name or "URLFilter"?).
2. `bet365.com` key blocks `www.`, `m.` and paths; a `www.` key on purpose (expect it to fail); `example.co.uk`.
3. Safari, private tab, Chrome, Firefox, an in-app browser (Instagram/Discord), a URLSession app.
4. **Links tapped in WhatsApp, Telegram, Instagram, Discord** (iOS 26.0 bypass bug; fix status unknown).
5. Record `isEnabled`, `status`, `lastDisconnectError` (and whether `stop()` runs) for (a) Settings switch-off, (b) in-app disable, (c) server down, (d) reboot while offline, (e) **delete the configuration in Settings** (added 2026-12-15: it must read as a switch-off, §6.2). **Hard gate for slice 6.**
6. Turn it back on from the app: passcode and Settings detour again?
7. Server down with `shouldFailClosed = true`: only listed sites blocked, or all browsing? Repeat across a **reboot**. **Hard gate before slice 4 money.**
7b. Reboot in **airplane mode**, then go online: does the filter recover by itself, and how fast? Same with **another VPN app** active, and with a DNS-blocker profile that blocks Apple's relay.
8. Coexistence with the ManagedSettings `.auto` filter + `blockedByFilter`, and with another VPN app on.
9. Trailing slash vs none in the server URL.
10. App update and reboot: filter still running; prefilter tag behaviour.
11. Disable a category: how long until a listed site in it loads?
12. Does a re-save trigger `fetchPrefilter` at once?

TestFlight (after onboarding): repeat 1, 3, 4, 5, 7, 7b; delete the app and confirm the 36 h heartbeat alert reaches the partner; measure Q12 (issuer source IPs) and Q13.

### Spike questions
| Q | Question |
|---|---|
| Q1 | Does the app + extension layout from §4.2 load at all (no `extensionNotFound`)? |
| Q2 | Does an `http://<ip>:<port>` dev URL work on the device's iOS version (27.3+ host-only rule)? |
| Q3 | Any Local Network prompt or ATS block for neagent talking to a LAN host? |
| Q4–Q7 | Device tests 5, 7, 7b, 12 above |
| Q8 | Does `loadFromPreferences` work in a background (BGTask) launch? |
| Q9 | Server cold-start time with 47k / 1M keys |
| Q10 | DB size, RAM, query and evaluation-key sizes |
| Q11 | Is shardCount 1 fast enough at 47k and 1M keys? |
| Q12 | Do `/issue` and `/token-key` requests arrive from Apple relay addresses or device IPs? (TestFlight only) |
| Q13 | How often does `User-Identifier` rotate on 26.5 and 27.x? |
| Q14 | Does Apple's validation call the PIR service directly or only through the gateway? |
| Q15 | Does `refreshPIRParameters()` / `resetPIRCache()` cause immediate network traffic? |
| Q16 | Settings label/path; private tab; messenger links (tests 1, 3, 4) |

---

## 12. Risks

- **Individual account:** eligibility for onboarding and review is undocumented. Guideline 5.4 (organisation-only) names VPN services and `NEVPNManager`, not URL filters, but mentions "content blocking" apps; a reviewer could apply it by analogy. Slice 0 asks in three places with a timebox; §8 has the "if refused" branch. **Update 2026-12-08:** Apple DTS on the forums knows of no such restriction and of Individual teams that were onboarded (§13), not a guarantee.
- **Apple onboarding:** no SLA, 3 weeks to 2+ months per bundle ID in reports, holiday closure; "Approved" is not "Onboarded"; one onboarded team still failed in TestFlight (FB25196629, open).
- **Start-up dependency (fail-open in practice):** if gateway, issuer or PIR server is down when a filter starts (reboot, re-enable, app or OS update, config save), developer reports say the session loops with `serverSetupIncomplete` and **filters nothing**, even with fail-closed set. Mitigated by the 99.5% target, two monitors, staging, patch windows, rebuild runbook, and the Screen Time layer underneath. Device tests 7/7b decide how bad it is.
- **Deliberate bypass by causing a fault** (block Apple's relay with a DNS-blocker or VPN, airplane mode across a reboot): mitigated by the short grace period, repeat escalation and device-side fault wording (§6.2), not prevented.
- **Abuse with the public shared token:** issuance or query floods could stall start-ups fleet-wide; mitigated by global and in-memory per-IP caps, gateway-only routing, the load test, and the option A upgrade path.
- **Operator-side privacy:** the D7 bound depends on Ungoon keeping shardCount low, one issuer key and no logs; checked daily by the monitor, not enforced by the device.
- **Fault vs tamper** may not be distinguishable (device test 5); then the neutral fallback rule applies.
- **Blocked page:** Safari's generic error only, no Get help on it; only copy can help.
- **Coverage:** WebKit + URLSession only; messenger-link bypass may still exist.
- **Maintenance:** both server parts are labelled "not for production"; upstream has no stable release (1.1.0-beta.1, Apr 2025; `main` tracks the OS). Budget in §3.9; automated upstream watch.
- **Key loss** (issuer or gateway seed) = fleet-wide outage at next start; encrypted off-box backups in two places, restore tested.
- **Lock-in:** domain and hostnames are effectively permanent once onboarded (§3.3).
- **Memory:** reported neagent leak per prefilter swap; small files, rare rotation.
- **List quality and supply chain:** a bad upstream commit could block a bank or Google for everyone; never-block guard, per-key review card, signed artefacts.
- **Lag:** new domains wait for an app release until slice 9; disabling a category "can take up to a day".
- **Server lapse:** unpaid bill → every install points at a dead server; billing alerts, backup card, kill flag and exit plan.

---

## 13. Owner decisions (max 3)

> [!warning] Owner decision 2026-12-07: URL filter deferred
> The owner chose a **Safari content blocker** (on-device list, no server, no Apple onboarding, works inside Safari's engine so another VPN can't get around it) for now. The URL filter in this note moves to a **later update**. No server or domain is bought now. The forum question (O2) was posted anyway on 2026-12-07; its answer is still worth keeping for the later update.

> [!info] Apple's forum answer (owner, 2026-12-08)
> An Apple engineer (DTS) answered: they know of **no restriction** that stops Individual teams from using the URL filter, they know of **Individual teams that were onboarded**, and they cannot see how Guideline 5.4 (VPN apps) would apply to NE URL filters. They added that they are **not involved** in onboarding or App Review, so it is no guarantee. The second part of the question (do gateway key-config changes need re-onboarding, how long the relay caches it) was **not answered**; the "no key rotation" rule in §5 stays. The Individual account is no longer the blocker for the later URL filter update. The decisions below stay on file for when the URL filter comes back.

> [!success] Owner answers 2026-12-07
> Developer account: **Individual** (checked by the owner), so O2 (the Apple question) is now the critical path.
> 1. **Yes**: server + domain, under the stated conditions (Apple answer or 14 days, and the restart test passes).
> 2. **Careful list** (~42k).
> 3. **Changed from the recommendation:**
>    - Switched off on purpose → partner told at once (as recommended).
>    - **Stopped working (fault) → no partner alert at all.** The user still sees "Not working" at once. The "4 h" and "more than twice a week" escalations are dropped.
>    - **Server or Apple-relay problem → the partner IS told, as a quiet notification** (`interruptionLevel = .passive`, no sound, not time-sensitive), e.g. "Ungoon's website filter service has a problem right now. Nothing {name} did." Plus a quiet "restored" when it is back.
>    - Open risk, told to the owner: a deliberate trick (e.g. another VPN app knocking the filter out) can look like a fault and would then reach nobody. If the Mac test (device test 5) shows "switched off" and "broken" cannot be told apart, the neutral fallback in §6.2 needs a new owner answer, because "fault = no alert" would also silence real switch-offs.
> §6.2 and §6.3 are to be updated to this when Step 7 is built (notification type `web_filter_service_problem` at passive level; `web_filter_fault` stays user-only).

> [!success] ✅ Owner 2026-12-15: a removed configuration is a switch-off; the filter runs nowhere yet
> - **Removing the URL-filter configuration in iPhone Settings counts as a deliberate switch-off**, and the partner is told (§6.2; as in the ADR-0004 draft, `nuc/url-filter`). Device test 5 gains case (e) "delete the configuration in Settings" (§11).
> - **Status:** the filter is **not running anywhere**. No PIR server exists and nothing is bought. Server, neutral domain and Apple onboarding are lane **U4** in [[10 Round 2 to release]], still parked to about **January 2027** (after gate 1a). Built so far, not on any phone: U1 seam + ADR-0004 draft and U2 normaliser on branch `nuc/url-filter` (weekly log 2026-12-15).

1. **Hosting and domain (D8 sub-decision).** May the website filter run on its own small rented server (Hetzner in Germany, about **€8–9 a month** incl. backups) with a domain you buy (**ungoon.app**, about CHF 15–30 a year, bought for 5–10 years)? It holds no personal data and cannot see sites. The domain is a **long-term commitment**: once Apple has approved the server, changing the domain or its names means weeks of new approval.
   **Recommendation: yes**, after slice 0 (Apple's answer, or 14 days without one) and after the free Mac test shows the filter survives a restart acceptably (gate 1a). The Mac test goes ahead now.
2. **How big the porn list is.** The careful list (about 42,000 sites, very few mistakes) or the huge one (about 940,000 sites, more coverage, but it also blocks things like character.ai, Tinder and RedNote unless we clean it)?
   **Recommendation: the careful list now.** Apple's adult filter stays on underneath. Re-evaluate the big list after a cleanup pass. Gambling uses the official Swiss lists plus the licensed Swiss sites either way.
3. **When does the partner hear about the filter?** The partner hears the next time Ungoon runs on the phone (in the foreground or in the background), or after at most 36 h.
   **Recommendation:** switched off yourself → the partner is told at once ("website filter was switched off", never which site). Stopped working → you see "Not working" at once; the partner hears after **4 hours** ("isn't working right now"), and at once if it happens more than twice in a week. If our server or Apple has a problem, nobody is alarmed. If the phone cannot tell "switched off" from "broken" (we find out in the Mac test), both use the neutral "isn't running" message after 4 hours.

(Parked, not decided now: category on/off inside the big list, re-splitting the 50 local slots, blocking app deletion in Lockdown, private unblock of a wrongly blocked site, per-install tokens.)

---

## 14. Disputed / unverified facts

| Fact | Status |
|---|---|
| Individual team can onboard and pass review | **partly-true** (Apple DTS forum answer 2026-12-08: no known restriction for Individual teams, Individual teams have been onboarded, Guideline 5.4 does not seem to apply to NE URL filters; **not a guarantee**, the engineer is not part of onboarding or App Review) |
| `prefilterFetchInterval` default: 86400 s (API page) vs 45 min (sample article) | **Disputed**; set explicitly |
| PrefilterData cases are `.smallFilter` / `.temporaryFilepath` (not `.data`) | Verified |
| `shouldFailClosed` scope: Bloom hits only vs all traffic on start-up/extension failure | **Disputed**; device tests 7/7b |
| Filter needs the server at start-up; failure = no filtering | Developer reports (843796, 850649), **UNVERIFIED** as Apple behaviour |
| Settings switch-off shows as `isEnabled == false` | **UNVERIFIED** (device test 5, hard gate) |
| `loadFromPreferences` works in a BGTask launch | **UNVERIFIED** (Q8) |
| Token refills (`/issue`, `/token-key`) go through Apple's relay | **UNVERIFIED** (Q12, TestFlight only) |
| `User-Identifier` rotation period | **UNVERIFIED** (Q13) |
| Apple validation calls PIR directly or via gateway | **UNVERIFIED** (Q14) |
| `refreshPIRParameters` / `resetPIRCache` cause immediate traffic | **UNVERIFIED** (Q15) |
| Relay caches the gateway key config; key-config change needs re-onboarding | **UNVERIFIED** (asked in O2) |
| `privacy-gateway-server-go` key-config output is exactly what Apple expects (JSON rejected; 56-bit/7-byte header confusion in thread 827166) | **UNVERIFIED**; format test in §10 |
| XcodeGen `app-extension` lands in `PlugIns/`; URL filter must be ExtensionKit in `Extensions/` | Apple sample layout verified; neagent behaviour with `PlugIns/` **UNVERIFIED** (Q1) |
| iOS Settings path and label for the filter | **UNVERIFIED** |
| Messenger-link bypass (iOS 26.0) fixed | **UNVERIFIED** |
| Trailing slash in server URL | **Disputed** |
| `www.`-prefixed keys never match; full leftmost host not generated | Inferred, **UNVERIFIED** |
| Multi-label public suffixes (co.uk) in the domain walk | **Undocumented** |
| Coexistence with ManagedSettings filter / other VPN; one URL filter per device | **UNVERIFIED** |
| http + port for dev installs on 27.3+ | **UNVERIFIED** (Q2) |
| Per-request evaluation-key size for NEURLFilter (~700 KB is Live Caller ID) | **UNVERIFIED** (Q10) |
| Relay request size limit ~1 MB | **UNVERIFIED** |
| Neagent keeps old prefilters | Developer report only |
| Re-save forces an immediate prefilter refetch | **Undocumented** (device test 12) |
| Hetzner price, ID check; ungoon.app price/availability (RDAP 404 on 2026-12-06) | **UNVERIFIED** |
| Apple holiday closure dates 2026; D-U-N-S lead time | **UNVERIFIED** |
| Per-category OR of Bloom filters; private unblock via device-built Bloom | Design inference, **UNVERIFIED** |
| URG Art. 5 covers ESBK/Gespa lists | Legal reading, no counsel |
| `denyAppRemoval` enforced under `.individual` | Conflicting forum reports |
| MDM `URLFilterParameters` "needs supervision" | **Refuted**; irrelevant |

---

## 15. Proposed platform-fact updates (not applied; apply only when the URL filter is unparked)

*Overtaken: PF-16 got a 'deferred 2026-12-07' note instead (applied 2026-12-09 via [[09 Step 7 Safari blocker]] §15); question 4.1 was closed 2026-12-13: no local VPN in v1, Apple URL filter later.*

- **PF-16** (`NEURLFilterManager` works without MDM): keep **partly-true**; change the consequence from "post-v1 research spike only" to "Step 7: production path planned — own PIR/OHTTP/Privacy Pass server on a dedicated VPS, Apple onboarding per bundle ID (Approved ≠ Successfully Onboarded), ExtensionKit control provider, `NSPIRConfiguration` in the app Info.plist (27.3)". Add sources: neurlfiltermanager, filtering-traffic-by-url, WWDC25-234, pir-service-example Onboarding.md/OSChanges.md.
- **PF-32** (local VPN): consequence "owner question 4.1 **answered 2026-12-06: no local VPN; URL filter instead** ([[08 Step 7 URL filter]])".
- **PF-07** (50 per type): add "the URL filter has no list-size limit; Bloom prefilter ~0.2 MB at 47k keys".
- **PF-14 / PF-15:** no change; add a cross-reference that the URL filter is the supported alternative.
- **New PF-36:** URL filter start-up needs the server; on failure the session loops and filters nothing despite `shouldFailClosed` — **UNVERIFIED** (developer reports 843796, 850649); settled by device tests 7/7b.
- **New PF-37:** URL filter extension must be an ExtensionKit extension in `Extensions/` with point `com.apple.networkextension.url-filter-control`; entitlement `url-filter-provider` on app and extension — **verified** (Apple sample); `PlugIns/` behaviour UNVERIFIED.
- **New PF-38:** Settings switch-off is observable as `isEnabled == false`; `loadFromPreferences` works in a background launch — **UNVERIFIED** (device test 5, Q8).
- **New PF-39:** token refills are/aren't relayed; `User-Identifier` rotation period — **UNVERIFIED** (Q12, Q13).
- **New PF-40:** iOS 27.3 server rules (power-of-two shards ≤ 65,536, per-request evaluation keys, no tiers, `NSPIRConfiguration` host-only) — **verified** (OSChanges.md).

Spec changes that follow once the owner answers §13 (not applied now): [[03 Tech Architecture]] R-14 superseded by this step; D8 sub-decision; AR list gains the URL-filter seam (the URL-filter ADR); PRD WB-6 moves from post-v1 to Step 7; Flows FL-10 gains the setup sheet and the tamper rules; privacy allowlist gains the enums in §6.3. *(Overtaken 2026-12-07/09: Step 7 became the Safari content blocker; R-14 and PRD WB-6 now point to [[09 Step 7 Safari blocker]]. The changes above apply only if the URL filter is unparked.)*
