---
type: research
status: fact-check
created: 2026-12-03
updated: 2026-12-13
project: Ungoon
app_name_token: "{{APP}}"
working_name: Ungoon
aliases: ["Platform Facts", "Fact check 2026-12-03"]
tags: [ungoon, research, platform, ios, screen-time, android, play-policy, spielsperre, fact-check]
---

# Platform facts: fact check of the research pass (2026-12-03)

> [!important] Follows the brief
> [[00 Product Brief]] stays the single source of truth. This note **does not change it**. It records what 4 research agents verified or refuted on 2026-12-03 and lists the edits it proposed to [[00 Product Brief]] (section 9). The owner approved all of them on 2026-12-03 and they have been **applied** to the brief.
> Input: the UNVERIFIED items and platform claims in [[02 Competitor Analysis]], plus the "verify" notes in the brief (D4, F2, F4).

> [!info] Verdict key
> **verified** = confirmed from a primary source (Apple / Google / Fedlex docs, Apple staff on the forums, the paper itself). **refuted** = the claim is false as written. **partly-true** = true in part, or true only via non-Apple/non-official field reports. **still-unverified** = no primary source found.
> Forum reports by non-Apple developers are marked "field report". iOS version gates (26.4, 26.5) are as documented on 2026-12-03.

> [!warning] Privacy rule (brief D7) applies to every design impact below
> Nothing in this note may lead to the backend receiving an app, site, domain, category token, exclusion status or browsing data. Shared data = counts, levels, states, timestamps.

---

## 1. Summary table

| ID | Claim | Verdict | Design impact | Source |
|---|---|---|---|---|
| PF-01 | Family Controls runs on a device with a free Personal Team | **refuted** | No device Screen Time until the paid account exists; Fake adapter for all of Phase 0 | [Supported capabilities](https://developer.apple.com/help/account/reference/supported-capabilities-ios) |
| PF-02 | Distribution entitlement is requested per bundle ID (app + each extension) | **superseded** (observed 2026-12-03: one account-level grant) | Still 5 bundle IDs; "Family Controls (Distribution)" is enabled on each of the 5 App IDs (Phase 1, 2026-12-03). No per-ID requests | [Requesting the entitlement](https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement) |
| PF-03 | Typical wait for distribution approval | **observed** (approved within minutes, 2026-12-03) | No wait left; the capability is enabled on the 5 App IDs and TestFlight builds run | [Forum 809190](https://developer.apple.com/forums/thread/809190) |
| PF-04 | `.individual` gives uninstall protection | **refuted** | Partner is the only deterrent; "protection ended" is a first-class event; never say "tamper-proof" | [requestAuthorization(for:)](https://developer.apple.com/documentation/familycontrols/authorizationcenter/requestauthorization(for:)) |
| PF-05 | One Settings toggle revokes and shields drop at once | **partly-true** | Assume it; show "protection off since …" + heartbeat "stale" | [Forum 820796](https://developer.apple.com/forums/thread/820796) |
| PF-06 | Revocation is reliably observable via `authorizationStatus` | **partly-true** (unreliable) | Re-check on every launch/foreground; heartbeat is primary; Fake must simulate silent revocation | [authorizationStatus](https://developer.apple.com/documentation/familycontrols/authorizationcenter/authorizationstatus) |
| PF-07 | Shield sets capped at exactly 50 tokens per type | **verified** (50, documented) | Hard limit 50 in the domain model; validate before write; assume global across stores | [ShieldSettings.applications](https://developer.apple.com/documentation/managedsettings/shieldsettings/applications-swift.property) |
| PF-08 | Max 50 named ManagedSettingsStores | **verified** (WWDC22) | One store per vice + one for partner lock; most restrictive wins | [WWDC22 110336](https://developer.apple.com/videos/play/wwdc2022/110336/) |
| PF-09 | Tokens rotate / change | **verified** | Tokens are perishable: expiry handler (26.5+), unknown-token fallback, "re-pick apps" flow | [TokenExpiryMessage](https://developer.apple.com/tutorials/data/documentation/managedsettings/managedsettingsstore/tokenexpirymessage.json) |
| PF-10 | ShieldAction cannot open the host app | **refuted** (since iOS 26.5) | `.openParentalControlsApp` on 26.5+; notification fallback below | [ShieldActionResponse](https://developer.apple.com/documentation/managedsettings/shieldactionresponse) |
| PF-11 | System apps can be shielded | **partly-true** (some cannot) | Never promise blocking Phone, Settings, Messages, Safari app, Find My…; Ungoon is always exempt | [gertrude #826](https://github.com/gertrude-app/gertrude/issues/826) (field report) |
| PF-12 | ShieldConfiguration is text + buttons only | **verified** | Icon, title, subtitle, 2 buttons, ≤3 submenu items (26.4+); rich flows happen in the app | [ShieldConfiguration](https://developer.apple.com/tutorials/data/documentation/managedsettingsui/shieldconfiguration.json) |
| PF-13 | `WebDomain(domain:)` from strings works for shields and the web filter | **partly-true** | Strings work ONLY in `webContent.blockedByFilter` (max 50); `shield.webDomains` needs picker tokens | [FilterPolicy](https://developer.apple.com/documentation/managedsettings/webcontentsettings/filterpolicy) |
| PF-14 | `NEFilterDataProvider` usable with `.individual` on unsupervised devices | **refuted** | No content-filter extension in v1; dev builds work but production fails (trap) | [TN3134](https://developer.apple.com/documentation/technotes/tn3134-network-extension-provider-deployment) |
| PF-15 | `NEDNSProxyProvider` usable by a consumer app, unmanaged | **refuted** | No on-device DNS filtering on iOS; remote resolver would break D7 | [TN3134](https://developer.apple.com/documentation/technotes/tn3134-network-extension-provider-deployment) |
| PF-16 | iOS 26 `NEURLFilterManager` works without MDM | **partly-true** (rewritten 2026-12-05) | Post-v1 research spike only (needs own PIR server, Apple relay onboarding, account registration; not gated only by the entitlement) | [URL Filters](https://developer.apple.com/documentation/networkextension/url-filters) |
| PF-17 | DeviceActivityMonitor extension has ~6 MB memory limit | **partly-true** (field reports, not documented) | Minimal extension: no networking, no Supabase, small App Group blob | [Forum 823431](https://developer.apple.com/forums/thread/823431) |
| PF-18 | DeviceActivity callbacks are reliable | **refuted** | Reconcile on foreground; show uncertainty; never alert partner on one missed event | [Forum 756959](https://developer.apple.com/forums/thread/756959) |
| PF-19 | Play: AccessibilityService needs declaration + video + prominent disclosure | **verified** | Android: disclosure screen + review video; no `isAccessibilityTool` | [Play answer 10964491](https://support.google.com/googleplay/android-developer/answer/10964491?hl=en) |
| PF-20 | Play forbids blocking uninstall via Accessibility (except parental/enterprise) | **verified** | Android tamper = detect-and-notify only | [Play answer 16585319](https://support.google.com/googleplay/android-developer/answer/16585319?hl=en) |
| PF-21 | Play allows VpnService for local DNS filtering with a declaration | **partly-true** (grey area) | Needs an **Organization** account (D-U-N-S); out of Android v1 | [Play answer 12564964](https://support.google.com/googleplay/android-developer/answer/12564964?hl=en) |
| PF-22 | UsageStats + overlay needs no special Play declaration | **partly-true** | Lowest-risk Android path; package names stay on device | [Manifest.permission](https://developer.android.com/reference/android/Manifest.permission) |
| PF-23 | Spielsperre: who requests / who imposes / third parties | **verified** | Self-request at operators; partner can only *report* to an operator; app never imposes | [BGS Art. 80](https://www.fedlex.admin.ch/eli/cc/2018/795/de) |
| PF-24 | Spielsperre covers casinos, online casinos, Swisslos, Loterie Romande | **partly-true** | Swisslos/LoRo only for **online** channels; retail unverified | [BGS Art. 80(4)](https://www.fedlex.admin.ch/eli/cc/2018/795/de) |
| PF-25 | Liechtenstein casinos recognise Swiss exclusions since 2025 | **verified** (since 7 Jan 2025) | Can state it in copy | [BJ international](https://www.bj.admin.ch/de/international-geldspiel) |
| PF-26 | Indefinite; lift after 3 months at the earliest | **verified** (voluntary exclusions) | Accurate "hard lock" framing; lifting needs a recognised specialist | [VGS Art. 84](https://fedlex.data.admin.ch/filestore/fedlex.data.admin.ch/eli/cc/2018/796/20240101/de/html/fedlex-data-admin-ch-eli-cc-2018-796-20240101-de-html-2.html) |
| PF-27 | There is a central Spielsperre register | **partly-true** | Operator-run, not public; Ungoon never checks status | [BGS Art. 82](https://www.fedlex.admin.ch/eli/cc/2018/795/de) |
| PF-28 | ESBK + Gespa publish blocklists, ISPs DNS-block them | **verified** (ESBK 4,102 + Gespa 1,041 ≈ 5,100 domains, counted 2026-12-05; ESBK PDF only, Gespa also a signed txt) | Supplement only; misses licensed Swiss sites; on-device only | [ESBK](https://esbk.admin.ch/en/unauthorised-online-games), [Gespa](https://gespa.ch/en/fighting-illegal-gambling/access-blocking) |
| PF-29 | Ungoon may ship the ESBK/Gespa lists | **partly-true** (licence inferred, URG Art. 5) | Attribute source + list dates; owner sends confirmation email | [URG Art. 5](https://fedlex.data.admin.ch/filestore/fedlex.data.admin.ch/eli/cc/1993/1798_1798_1798/20250701/de/html/fedlex-data-admin-ch-eli-cc-1993-1798_1798_1798-20250701-de-html-7.html) |
| PF-30 | SOS-Spielsucht helpline | **verified**: 0800 040 080 (24 h, free, anonymous) | Single number DE+FR (+FL); device-only tel:/URL links | [sos-spielsucht.ch](https://www.sos-spielsucht.ch/de/) |
| PF-31 | one sec PNAS 2023: −57 % opens, dismiss option strongest | **verified** (with caveats) | Intercept with one-tap dismiss + short delay; reflection message alone is not evidence-backed | [PNAS e2213114120](https://www.pnas.org/doi/10.1073/pnas.2213114120) |
| PF-32 | A local VPN (`NEPacketTunnelProvider` DNS / SNI filter) is a supported way for a consumer app to block sites | **refuted** as a supported use (TN3120; Guideline 5.4 organization-only); technically deployable on unsupervised iPhones (TN3134) | No local VPN in v1: **✅ Decided 2026-12-13 (owner)**, Apple URL filter in a later update (question 4.1 closed, [[07 Improvement Round 1]] Step 4); the Step 4 build adds no Network Extension | [TN3120](https://developer.apple.com/documentation/technotes/tn3120-expected-use-cases-for-network-extension-packet-tunnel-providers) |
| PF-33 | iOS draws the block screen from our `ShieldConfiguration` in a documented, predictable way | **partly-true**: the 9 fields are **verified**; icon size, tinting, cropping and appearance handling are undocumented (**UNVERIFIED**) | Code-drawn `.alwaysOriginal` mark (same for every level), fixed colours, opaque light Mist surface (Hearth, 2026-12-06; was dark in the prep); every shield choice checked on a device; TestFlight debug switch Hearth / B / C / Plain ([[06 Wireframes]] §2.2; Round 1 Step 5) | [ShieldConfiguration](https://developer.apple.com/tutorials/data/documentation/managedsettingsui/shieldconfiguration.json) |
| PF-34 | Why media (photos, videos) can be picked, stored and shown on the device without a library permission and without reaching extensions, backup or the backend | **verified** for the picker, the file-protection classes, the backup hint and the privacy label; transcode time and size **UNVERIFIED**; privacy-manifest reason codes **disputed** (avoided) | `PhotosPicker` without `photoLibrary`, no `NSPhotoLibrary*` key; copy the video inside the importing closure; `WhyMedia/` app-only, `.complete`, excluded from backup; no required-reason APIs ([[04 PRD]] SO-3, [[03 Tech Architecture]] §6.1; Round 1 Step 6) | [PhotoKit privacy](https://developer.apple.com/documentation/photokit/delivering-an-enhanced-privacy-experience-in-your-photos-app) |
| PF-35 | The Screen Time passcode can lock "Apps with Screen Time access" (iOS 26.4) | **parked, UNVERIFIED** (forum and vendor reports only) | Not used by {{APP}} v1; never promise protection can't be switched off | [forum 821959](https://developer.apple.com/forums/thread/821959) |
| PF-41 | A Safari content blocker can hold a large site list (~47k) on an unsupervised iPhone, VPN-proof, without a server | **verified** (150,000 rules per extension; 47k and 100k loaded 20/20 on iOS 27.2.1); calls inside a system-launched `BGTask` **UNVERIFIED** | Step 7 big list in Safari (build 5): rules built on the device in the App Group, `reloadContentBlocker`, `isEnabled`; Safari + `SFSafariViewController` only | [SFContentBlockerManager](https://developer.apple.com/documentation/safariservices/sfcontentblockermanager), [[09 Step 7 Safari blocker]] §11 (added 2026-12-09) |
| PF-42 | Safari's per-site, Private Browsing and per-profile content-blocker switches can be locked or observed | **refuted**: they exist, cannot be locked by ManagedSettings and are not observable (`isEnabled` stays on) | Partner alert only for the main "Allow Extension" switch; copy states the gaps; most important sites stay in Screen Time | [SafariSettings](https://developer.apple.com/documentation/managedsettings/safarisettings), [[09 Step 7 Safari blocker]] §3 (added 2026-12-09) |

PF-36 … PF-40 are only proposed in [[08 Step 7 URL filter]] §15 and not applied (URL filter deferred); IDs are never reused.

> [!danger] The finding that changes the most
> **PF-07 + PF-13 + PF-14 + PF-15 together:** on iOS with `.individual` authorisation, a plain-string domain list can only go into `webContent.blockedByFilter`, which takes **at most 50 domains**. There is no content filter or DNS proxy available. So the ESBK/Gespa lists (4,102 + 1,041 ≈ 5,100 domains, counted 2026-12-05; was "~4,800") **cannot be applied on iOS v1** as brief D9(b) assumed. v1 can do: Apple's adult filter (`.auto`) + ≤50 curated gambling domains + user-picked web-domain tokens (≤50) + category tokens. Larger lists for every browser need the iOS 26 URL filter (PF-16, deferred to a later update). Since build 5 (2026-12-09), a large list runs in Safari only, through the Safari content blocker (PF-41).

---

## 2. Status of UNVERIFIED and "verify" items

| Where | Item as written | Now | Note |
|---|---|---|---|
| [[02 Competitor Analysis]] §Platform facts/iOS | "`NEFilterDataProvider` probably needs `.child` authorisation or a supervised device (UNVERIFIED)" | **VERIFIED** (claim true) | PF-14. Production builds with `.individual` fail (`NEConfigurationErrorDomain Code=10`); only `.child` in an iCloud family or supervision. |
| [[00 Product Brief]] F2 | "capped at about 50 per shield set (UNVERIFIED)" | **VERIFIED** | PF-07. Exactly 50 per type, documented. "Fails silently" and "shared across stores" remain field reports. |
| [[00 Product Brief]] F4 | "verify that `WebDomain` can be built from strings" | **PARTLY TRUE** | PF-13. Yes for the web content filter (≤50), no for `shield.webDomains`. |
| [[00 Product Brief]] D4 | "free personal teams probably cannot sign it — verify" | **VERIFIED** (they cannot) | PF-01. |
| [[02 Competitor Analysis]] iOS "Shield cannot open your own app" | (stated as fact) | **REFUTED** for iOS 26.5+ | PF-10. `.openParentalControlsApp`. |
| [[02 Competitor Analysis]] iOS "System apps cannot be shielded" | (stated as fact) | **PARTLY TRUE** | PF-11. A fixed set cannot; the exact list is field-reported per iOS version. |
| [[02 Competitor Analysis]] iOS "tokens … rotate" | (stated as fact) | **VERIFIED** | PF-09. Revocation voids tokens; 26.5 adds expiry; a rotation bug (FB14111223) existed since 17.5.1. |
| [[02 Competitor Analysis]] Android "VpnService allowed with a declaration" | (stated as fact) | **PARTLY TRUE** | PF-21. Also needs an Organization developer account. |
| [[02 Competitor Analysis]] Spielsperre "Third parties: family … can trigger it" | (stated as fact) | **PARTLY TRUE** | PF-23. Third parties can only report; the operator decides. Fachstellen/Sozialbehörden reports *do* oblige an exclusion. |
| [[02 Competitor Analysis]] Spielsperre "covers … Swisslos and Loterie Romande" | (stated as fact) | **PARTLY TRUE** | PF-24. Online channels only. |
| [[02 Competitor Analysis]] Spielsperre "central register run by the casinos" | (stated as fact) | **PARTLY TRUE** | PF-27. Each operator keeps one and shares; a joint one is allowed, its existence unconfirmed. |
| [[02 Competitor Analysis]] Spielsperre source "esbk.admin.ch/de/spielsperre" | (cited) | **NOT FOUND** | No dedicated ESBK procedure page was found; requests go to operators. Cite Fedlex instead. |
| [[02 Competitor Analysis]] one sec PNAS | (stated as fact) | **VERIFIED** | PF-31. |
| [[00 Product Brief]] §3 risk 1 (approval time) | (no figure) | **RESOLVED** (2026-12-03) | PF-03. Approved within minutes, account-wide. No Apple SLA in general. |

---

## 3. iOS: account, entitlement and authorisation

### PF-01 Free Personal Team cannot use Family Controls: refuted
- Apple's capability table lists "Family Controls (development)" with a check **only** in the paid ADP column; not under the free "Apple Developer" account or ADEP.
- Apple DTS (Quinn, Oct 2025) quotes the Xcode error *"Personal development teams … do not support the Family Controls (Development) capability"* and says there is "no supported way". Only workaround: join someone else's paid team.
- A paid team gets the **development** variant without a request.
- Screen Time authorisation does not work in the Simulator.
- **Design impact:** real FamilyControls / ManagedSettings / DeviceActivity code stays behind `UNGOON_FAMILY_CONTROLS`; `FakeScreenTimeAdapter` drives every Phase 0 build and test. First on-device Screen Time test = the day the 99 USD membership is active (development-signed builds work at once).
- Sources: [supported capabilities](https://developer.apple.com/help/account/reference/supported-capabilities-ios), [forum 803362](https://developer.apple.com/forums/thread/803362), [configuring Family Controls](https://developer.apple.com/documentation/xcode/configuring-family-controls)

### PF-02 Distribution entitlement per bundle ID: superseded (account-level grant observed 2026-12-03)

> [!success] Observed 2026-12-03 (Apple email to the Account Holder)
> The request on developer.apple.com was a single **"Request entitlement"** button with **no bundle-ID input**. Apple approved it within minutes at **account level**: *"The entitlement for Family Controls (Distribution) has been assigned to your account, and you can now configure this capability for eligible apps. If you're enrolled as an organization, Admins on your team can also use this capability."*
> **Superseded:** the per-bundle-ID request flow and the per-ID approval lag below (kept as history). **Remaining step:** enable the managed capability **"Family Controls (Distribution)"** on each of the 5 App IDs (app + 4 extensions) in Certificates, Identifiers & Profiles (App ID → Additional / Managed Capabilities), then regenerate the provisioning profiles.

*History (research pass, before 2026-12-03):*
- Apple: *"If your app includes a Screen Time API app extension such as Device Activity Monitor, Device Activity Report, Shield Action, or Shield Configuration, submit the same request for the extension."* Request form: <https://developer.apple.com/contact/request/family-controls-distribution> or the Capability Requests tab.
- Only the **Account Holder** can submit. Approval shows as **Assigned**; "Provisioning Support" lists covered distribution methods (development, Ad Hoc, App Store/TestFlight). Update each extension's provisioning profile.
- Field report (Dec 2025): main app approved, Shield Configuration extension still "Submitted" after 2+ weeks → approvals are per bundle ID in practice.
- **Design impact:** fix the 5 bundle IDs under the prefix `ch.phish.ungoon` (final since 2026-12-03, brief D1) (app + ShieldConfiguration + ShieldAction + DeviceActivityMonitor + DeviceActivityReport). Keep extensions ≤4. Write the request justification in Phase 0: self-control for an individual adult, partner accountability, no app identity leaves the device. TestFlight blocked until all 5 are Assigned.
- Sources: [requesting the entitlement](https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement), [configuring Family Controls](https://developer.apple.com/documentation/xcode/configuring-family-controls), [FamilyControls](https://developer.apple.com/documentation/familycontrols), [forum 809208](https://developer.apple.com/forums/thread/809208)

### PF-03 Approval wait: observed 2026-12-03 (minutes)

> [!success] Observed 2026-12-03
> Approved within minutes of pressing "Request entitlement", for the whole account (PF-02). The **1–6 week budget below is superseded** for this account; no Apple SLA exists in general.

*History (research pass, before 2026-12-03):*
- No Apple timeline or SLA. DTS (Feb 2026) only advises a code-level support ticket with Team ID and bundle IDs if no response.
- Field reports: ~1 day for all four (Dec 2025) up to 2+ weeks for one extension; others 3–4.5 weeks or longer.
- **Design impact:** budget **1–6 weeks** from account creation to the first Screen Time TestFlight. Device testing with development signing continues meanwhile.
- Sources: [forum 809190](https://developer.apple.com/forums/thread/809190), [forum 809208](https://developer.apple.com/forums/thread/809208)

### PF-04 No uninstall protection with `.individual`: refuted
- `requestAuthorization(for:)`: after an individual authorises, *"the system removes any restrictions that prevent the user from bypassing parental controls so the user can delete an authorized app or sign out of iCloud as needed."* Anti-circumvention applies only to child users authorised by a guardian. Individual authorisation needs Face ID / Touch ID.
- **Design impact:** the partner is the only real deterrent (confirms brief D6). "Protection ended" (revocation detected or heartbeat missed) is a first-class event shared as state + timestamp. Never call {{APP}} tamper-proof.
- Sources: [requestAuthorization(for:)](https://developer.apple.com/documentation/familycontrols/authorizationcenter/requestauthorization(for:)), [FamilyControls](https://developer.apple.com/documentation/familycontrols), [revokeAuthorization](https://developer.apple.com/documentation/familycontrols/authorizationcenter/revokeauthorization(completionhandler:))

### PF-05 One-toggle revocation drops all shields: partly-true
- Apple documents that status can change from external events in Settings; it does not spell out the individual path.
- Field report (Mar 2026, iOS 26.x): Settings > Screen Time > Apps With Screen Time Access, or Settings > Apps > [App]; *"All ManagedSettingsStore restrictions are lifted immediately"*; MDM cannot block the per-app toggle. Consistent with `revokeAuthorization` docs.
- **Design impact:** assume one toggle silently removes every shield. Partner view: "protection off since <timestamp>" (derived on device next launch) or "unknown / stale" (server heartbeat gap). No app identity.
- Sources: [authorizationStatus](https://developer.apple.com/documentation/familycontrols/authorizationcenter/authorizationstatus), [forum 820796](https://developer.apple.com/forums/thread/820796)

### PF-06 Revocation detection: partly-true, unreliable
- Documented: subscribe to `authorizationStatus` or observe `AuthorizationCenter`; read on main queue; *"The initial value is always notDetermined."*
- Field reports (Mar 2026, Feb 2025, no Apple answer): the publisher does not emit on Settings revocation unless a debugger is attached, even on foreground. No supported background revocation notification found; whether a DeviceActivityMonitor extension notices is unknown.
- **Design impact:** on each launch/foreground call `requestAuthorization(for: .individual)` (silent once approved) then read the status; anything but `.approved` = revoked. Add a shield self-check where possible. Pair with a server heartbeat (brief F8). `ScreenTimeAdapter` exposes `authorizationState() async` + a re-verify call; `FakeScreenTimeAdapter` can simulate **silent revocation**. Validate on a real device without debugger once the account exists.
- **Device observation (owner, build 3, 2026-12-07):** once after a cold start the first read was not `.approved` on a phone with access on; the app showed a false "Protection is off" (T6). Could not be reproduced (issue 10).
- **Implemented (build 4, 2026-12-08, Mac `0d559aa`/`acbaa12`):** "settled read". `.approved` counts at once; any other answer is read again every 300 ms up to 10 times (~3 s) and counts only if still not approved. Read only, never `requestAuthorization`. Used for the first read of every launch on a phone that was approved before, and for both background heartbeat paths; never-approved phones keep a single read. Cost: a real switch-off shows T6 ~3 s after opening (owner accepted). Checked on build 4: **passed** (owner, 2026-12-09, [[research/weekly-log]]): no false "Protection is off" after cold starts, and a real switch-off with both T6 buttons works.
- Sources: [authorizationStatus](https://developer.apple.com/documentation/familycontrols/authorizationcenter/authorizationstatus), [AuthorizationCenter](https://developer.apple.com/documentation/familycontrols/authorizationcenter), [forum 820796](https://developer.apple.com/forums/thread/820796), [forum 774474](https://developer.apple.com/forums/thread/774474)

---

## 4. iOS: ManagedSettings, shields and tokens

### PF-07 50 tokens per shield type: verified
- `ShieldSettings.applications`: *"up to 50 application tokens at once."* `webDomains`: 50. `applicationCategories`: 50 category tokens + 50 app-token exceptions. `webDomainCategories`: 50 + 50 exceptions.
- Still-unverified (third-party only): exceeding 50 fails silently (property reads nil, nothing shielded); the cap is shared across named stores.
- **Design impact:** 50 is a hard limit in UngoonCore's domain model. Selection UI validates counts and nudges toward category tokens for Social and Gaming. Adapter checks before writing and returns an error. Assume the cap is global until a device proves otherwise. Fake adapter enforces 50.
- **Step 4 note (2026-12-05):** `ManagedSettingsStore.TokenExpiryMessage` (posted in NotificationCenter, "Use these messages to refresh tokens in your database that are expired") and `static func refresh(_ tokens: inout [ApplicationToken]) throws` exist from iOS 26.5 (verified, Apple documentation JSON, accessed 2026-12-05); picked app, web and category tokens can expire (detail in PF-09). Follow-up: Backlog B1, specified in [[05 User Flows]] FL-10 step 6a and [[04 PRD]] MO-7. Still **UNVERIFIED**: that the 50 cap is global across stores and that going over it silently disables web filtering (field report; plan U11). The planner never exceeds 50 filter entries; picker web tokens are a separate field (MO-3).
- **Step 7 note (2026-12-09):** the Safari content blocker has **no** 50-entry limit (150,000 rules per extension, PF-41); build 5 puts about 46,000 domains there, in Safari only. The 50-entry web filter stays the hard layer for every browser and app.
- Sources: [applications](https://developer.apple.com/documentation/managedsettings/shieldsettings/applications-swift.property), [webDomains](https://developer.apple.com/tutorials/data/documentation/managedsettings/shieldsettings/webdomains-swift.property.json), [applicationCategories](https://developer.apple.com/tutorials/data/documentation/managedsettings/shieldsettings/applicationcategories-swift.property.json), [webDomainCategories](https://developer.apple.com/tutorials/data/documentation/managedsettings/shieldsettings/webdomaincategories-swift.property.json), field: [Medium](https://medium.com/@yosshi4486/limitations-of-screen-time-related-apis-3ebf7c371962), [flint-app research](https://github.com/Prakashmaheshwaran/flint-app/blob/main/docs/research/02-ios-technical-strategy.md)

### PF-08 Up to 50 named stores: verified
- WWDC22 110336: *"up to 50 Managed Settings Stores per process"*, shared with all extensions; *"The most restrictive setting always wins."* `init(named:)` iOS 16+. iOS 26.5 adds `stores`, `deleteStores(_:)`, `deleteStore()`, `isActive`.
- **Design impact:** fixed set of named stores: one per vice (social, gaming, gambling, porn, custom) + one for partner lock / emergency. Each vice clears independently with `clearAllSettings`. On 26.5+ `isActive` can pause a store without losing it.
- Sources: [WWDC22 110336](https://developer.apple.com/videos/play/wwdc2022/110336/), [ManagedSettingsStore](https://developer.apple.com/tutorials/data/documentation/managedsettings/managedsettingsstore.json), [init(named:)](https://developer.apple.com/tutorials/data/documentation/managedsettings/managedsettingsstore/init(named:).json), [isActive](https://developer.apple.com/tutorials/data/documentation/managedsettings/managedsettingsstore/isactive.json), [stores](https://developer.apple.com/tutorials/data/documentation/managedsettings/managedsettingsstore/stores.json)

### PF-09 Tokens rotate / expire: verified
- (a) Revoking authorisation voids all tokens. (b) iOS 26.5: `ManagedSettingsStore.TokenExpiryMessage` via NotificationCenter + static `refresh(_:)` overloads. (c) Bug since 17.5.1: extensions received tokens not matching the picker's (FB14111223, DTS: no code workaround; user must re-pick). Duplicate FB14082790 shown as "Resolved: iOS 26.4" on OpenRadar (community, not Apple-confirmed). Expiry timing undocumented.
- **Design impact:** tokens are perishable: 26.5+ expiry handler → `refresh`; generic shield for unknown tokens, never crash; "re-pick your apps" recovery flow; authorisation-revoked state. Tokens stay on device, never a long-term key, never sent to the backend.
- **Step 1 note (2026-12-05):** token expiry (PF-07 / backlog B1) is a likely cause of the "slot == nil" case (a shielded token that matches no module). The block screen now hands off with no slot (→ `X1-Shield-Generic`, "re-pick its apps") instead of closing silently ([[07 Improvement Round 1]] Step 1).
- Sources: [FamilyActivitySelection](https://developer.apple.com/tutorials/data/documentation/familycontrols/familyactivityselection.json), [TokenExpiryMessage](https://developer.apple.com/tutorials/data/documentation/managedsettings/managedsettingsstore/tokenexpirymessage.json), [refresh(_:)](https://developer.apple.com/tutorials/data/documentation/managedsettings/managedsettingsstore/refresh(_:)-65mti.json), [forum 758325](https://developer.apple.com/forums/thread/758325), [OpenRadar FB14082790](http://openradar.me/FB14082790), [riedel.wtf 2024](https://riedel.wtf/state-of-the-screen-time-api-2024/)

### PF-10 ShieldAction can open the app on iOS 26.5+: refuted
- `ShieldActionResponse`: `.close`, `.defer`, `.none`, and **`.openParentalControlsApp`** (iOS/iPadOS/Mac Catalyst 26.5+). `ShieldAction` cases: `primaryButtonPressed`, `secondaryButtonPressed`, plus `first/second/thirdSecondarySubmenuItemPressed` (26.4+). Before 26.5: local-notification workaround only.
- **Design impact:** shield buttons such as "Talk to my partner" / urge check open {{APP}} directly behind `#available(iOS 26.5, *)`; older iOS → `.defer`/`.close` + local notification. Adapter models all 4 responses + 3 submenu actions. `@unknown default` returns `.close`, never `fatalError`.
- **Step 1 update (2026-12-05):** minimum iOS raised to **26.5** (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**), so {{APP}} uses only `.openParentalControlsApp` (no notification fallback). That it works for an app with **individual** authorization (not a parent app) was **UNVERIFIED** in the research pass; one sec ships it (App Store release notes v5.2.6, accessed 2026-12-05). **Device check passed:** "Get help" on the block screen opens {{APP}} (owner's build 4 phone checks, all pass, 2026-12-09, [[research/weekly-log]]; repo `docs/log/2026-12-08-mac-build4.md` checklist). The iOS version is not recorded in the log.
- Sources: [ShieldActionResponse](https://developer.apple.com/documentation/managedsettings/shieldactionresponse), [openParentalControlsApp](https://developer.apple.com/tutorials/data/documentation/managedsettings/shieldactionresponse/openparentalcontrolsapp.json), [submenu item](https://developer.apple.com/tutorials/data/documentation/managedsettings/shieldaction/firstsecondarysubmenuitempressed.json), [ShieldActionDelegate](https://developer.apple.com/tutorials/data/documentation/managedsettings/shieldactiondelegate.json), [StackOverflow 74429234](https://stackoverflow.com/questions/74429234/open-parent-app-from-shieldaction-extension-in-ios)

### PF-11 Some system apps cannot be shielded: partly-true
- Apple documents only *"Your app is exempt from .all"*. Field probe (iOS 26.5.1/26.5.2): Phone, Settings, Messages, Safari (app), Maps, Find My, Clock, Files + the managing app; syslog shows `shield.unshieldableApplications`. Vendor page: Phone, Settings, Find My, FaceTime partial. Exact list per iOS version unverified.
- **Design impact:** never promise blocking Messages, Safari (as an app), Phone or Settings. Web blocking goes through `webContent` / web-domain shields. {{APP}} is always exempt, so `.all()` cannot lock users out of the recovery path. Re-check per major iOS on a device.
- Sources: [applicationCategories](https://developer.apple.com/tutorials/data/documentation/managedsettings/shieldsettings/applicationcategories-swift.property.json), [gertrude #826](https://github.com/gertrude-app/gertrude/issues/826), [koodos](https://koodos.app/support/setup/system-apps-limitations/), [expo-screen-time](https://magrinj.github.io/expo-screen-time/docs/api/blocking/)

### PF-12 Shield UI is fixed: verified
- `ShieldConfiguration` fields: `backgroundBlurStyle`, `backgroundColor`, `icon` (UIImage), `title`, `subtitle` (Label = text + colour), `primaryButtonLabel`, `primaryButtonBackgroundColor`, `secondaryButtonLabel`, `secondaryButtonSubmenuItems` (26.4+, max 3 usable). No SwiftUI, no text input, no web content. Delegates get a token, not the app name.
- **Correction (2026-12-05):** submenu items (`secondaryButtonSubmenuItems`, `first/second/thirdSecondarySubmenuItemPressed`) are **iOS 26.4**, not iOS 27 as a code comment and some plan drafts said (verified, DocC, accessed 2026-12-05). {{APP}} does **not** use the submenu: block screens show "Close" + "Get help" ([[05 User Flows]] G3). Step 5 prep (2026-12-05): block-screen styling uses only the colour, blur and icon fields; rendering facts are in PF-33.
- **Design impact:** a typed reason (Commit level), breathing exercise or partner request **cannot** live in the shield; they happen in the app (via PF-10 or a notification). Shield copy uses `{{APP}}` in the String Catalog. The shield extension never sends the shielded app's identity anywhere.
- Sources: [ShieldConfiguration](https://developer.apple.com/tutorials/data/documentation/managedsettingsui/shieldconfiguration.json), [Label](https://developer.apple.com/tutorials/data/documentation/managedsettingsui/shieldconfiguration/label.json), [ShieldActionDelegate](https://developer.apple.com/tutorials/data/documentation/managedsettings/shieldactiondelegate.json)

### PF-13 WebDomain from strings: partly-true
- `WebDomain(domain:)` exists (iOS 15+). `WebContentSettings.blockedByFilter` (`FilterPolicy`) takes string-built domains: `.auto(_:except:)` adult filter + up to 50 domains + 50 exceptions; `.specific(_:)` up to 50; `.all(except:)` up to 50 exceptions; `.none`.
- But `shield.webDomains` is `Set<WebDomainToken>?`; tokens come **only** from the picker. `WebDomain.domain` returns the string only inside the shield-configuration extension.
- `.auto(_:except:)`: "The system blocks adult content." The exception domains override **both** the adult filter and the app's own blocked domains (verified, Apple documentation JSON, accessed 2026-12-05). {{APP}} passes no exceptions.
- **Design impact:** Porn + Gambling: `webContent.blockedByFilter = .auto(curatedDomains, except: userExceptions)` = Apple adult filter + ≤50 bundled domains, no picker. User-picked sites → `shield.webDomains` tokens (≤50). More than 50 string domains is not possible in v1 (see the danger callout in §1). Curated list ships in the bundle, never sent with per-user state; shield code never logs `WebDomain.domain`.
- **Device-test result (Step 4 on-device checks 1, 2 and 8; pending):**

  | Check | Result |
  |---|---|
  | Adult filter in Safari | pending |
  | Adult filter in a Safari private tab | pending |
  | Adult filter in Chrome (normal and incognito), Firefox, DuckDuckGo | pending |
  | Adult filter for links opened inside Instagram, Telegram, Discord (in-app browsers) | pending (reported **not** covered for some in-app browsers by third parties, **UNVERIFIED**: [Bitdefender](https://www.bitdefender.com/en-us/blog/hotforsecurity/how-to-block-websites-on-iphone-2025-guide) (accessed 2026-12-05)) |
  | `example.com` on the list also blocks `www.` and `m.` | pending (undocumented, plan U12); if not, each brand needs two entries |
  | What the blocked page looks like (screenshot) | pending |
- Sources: [init(domain:)](https://developer.apple.com/tutorials/data/documentation/managedsettings/webdomain/init(domain:).json), [WebDomain](https://developer.apple.com/documentation/managedsettings/webdomain), [token](https://developer.apple.com/tutorials/data/documentation/managedsettings/webdomain/token.json), [domain](https://developer.apple.com/tutorials/data/documentation/managedsettings/webdomain/domain.json), [FilterPolicy](https://developer.apple.com/documentation/managedsettings/webcontentsettings/filterpolicy), [.auto](https://developer.apple.com/tutorials/data/documentation/managedsettings/webcontentsettings/filterpolicy/auto(_:except:).json), [.specific](https://developer.apple.com/tutorials/data/documentation/managedsettings/webcontentsettings/filterpolicy/specific(_:).json), [.all](https://developer.apple.com/tutorials/data/documentation/managedsettings/webcontentsettings/filterpolicy/all(except:).json), [shield webDomains](https://developer.apple.com/tutorials/data/documentation/managedsettings/shieldsettings/webdomains-swift.property.json)

### PF-33 Shield rendering (block-screen look): partly-true, rendering UNVERIFIED (added 2026-12-05, Round 1 Step 5 prep)
- **Fields (verified, Apple documentation JSON, accessed 2026-12-05):** exactly 9 optional properties: `backgroundBlurStyle`, `backgroundColor` ("A color for a shield to use in the background blur effect"), `icon` ("An icon to display in the center of the shield"), `title`, `subtitle`, `primaryButtonLabel` (each a `Label` = text + colour), `primaryButtonBackgroundColor`, `secondaryButtonLabel`, `secondaryButtonSubmenuItems` (26.4+, PF-12). "The system provides a default appearance for any properties you set to nil." No fonts, no layout, no extra buttons.
- **Undocumented (UNVERIFIED):** the icon's rendered size and cropping, whether a template image or SF Symbol is re-tinted (the likely cause of the barely visible icon, owner feedback #1), how opaque `backgroundColor` stays through the blur, and how iOS 27 styles the primary button.
- **Appearance freeze (field report, UNVERIFIED on iOS 27):** a shield icon kept the light / dark appearance it had when monitoring started; only restarting monitoring changed it; Apple's only reply was "file a bug" (forum 720771, 2022).
- **Images in the extension (field report, UNVERIFIED):** an image must be built into the ShieldConfiguration target itself (forum 734995); an image the extension cannot load makes iOS show the default shield (forums 734995, 762306).
- **systemBlue changed in iOS 26 (change verified, hex from mirrors):** #0088FF light / #0091FF dark (was #007AFF); white on #0088FF is 3.52:1 (local WCAG computation), below 4.5:1. That this alone explains the light-blue "Close" (owner feedback #2) is **UNVERIFIED** until a device screenshot is colour-sampled (plan U16).
- **Design impact:** the icon is the {{APP}} ring mark drawn in code (`BrandMarkRenderer`, `.alwaysOriginal`, no asset, no appearance variant); block-screen colours are fixed, not dynamic; one opaque dark surface for every level; "Close" and "Get help" ≥ 4.5:1 against what they sit on; every choice is checked on a device, which is why TestFlight builds get the Settings › Debug switch "Block-screen style A/B/C" ([[03 Tech Architecture]] AR-13, [[06 Wireframes]] §2.2). Lockdown is never red (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**).
- **Design impact since Step 5 (2026-12-06, "Hearth", brief D11 ✅ owner):** the icon is the {{APP}} mark (open ring with a dot, Oat on a Sage disk), the **same for every level**, still code-drawn and `.alwaysOriginal`; the surface is a fixed light **Mist** #E3EEE9 with a light blur style (replaces the dark surface above); "Close" = Sage #2F6B5E with white (6.2:1), "Get help" = Sage on Mist (5.2:1); the debug switch is Hearth (default) · B · C · Plain (**Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn)**). Extra device questions: does Mist stay opaque under the light blur, and does a light block screen glare in a dark room (fallback: dark Cocoa surface, only `shield.*` values change)?
- **Device results (Step 5 checks 1, 2, 11 and the developer check; pending):**

  | Check | Result |
  |---|---|
  | Icon clearly visible on every blocked app, light and dark phone setting | pending |
  | "Close" button colour sampled from a screenshot vs the colour we set | pending |
  | "Get help" looks tappable | pending |
  | Styles Hearth, B, C, Plain on the real block screen (debug switch) | pending |
  | Hearth: Mist stays opaque and readable under the light blur; no glare at night in dark mode | pending |
  | Appearance switched after the block screen was set up: does the shield follow? | pending |
  | Rendered icon size vs the bitmap (90 pt @3x = 270 px since 2026-12-05, was 180 pt): sharp, not cropped, not upscaled? Note the on-screen size in pt | pending |
  | Plain style (debug `"off"`; was the App Store default before 2026-12-06): title and subtitle still follow light / dark like Step 1 (the named system colours `.label` / `.secondaryLabel` are passed unchanged, not wrapped in a dynamic provider) | pending |
- Sources (accessed 2026-12-05): [ShieldConfiguration](https://developer.apple.com/tutorials/data/documentation/managedsettingsui/shieldconfiguration.json), [forum 720771](https://developer.apple.com/forums/thread/720771), [forum 734995](https://developer.apple.com/forums/thread/734995), [HIG Color](https://developer.apple.com/design/human-interface-guidelines/color); [[research/round1/visual]] claims 1–6; [[07 Improvement Round 1]] U16, U17.

### PF-35 Screen Time passcode lock for "Apps with Screen Time access" (iOS 26.4): parked, UNVERIFIED
- **Parked 2026-12-05 (Round 1 Step 2 close-out).** Not researched further and not used by {{APP}} v1.
- Claim: from iOS 26.4 the Screen Time passcode can protect Settings › Screen Time › Apps with Screen Time Access, so switching off a third-party app's access asks for the passcode; one sec tells users to let a friend hold the passcode and says this also stops deleting the app. A bypass through Settings › Apps › [App] was reported on 26.4–26.6 (FB22463959, FB18804632, FB24852929); one report says the iOS 27 beta asks for the passcode, another says it still fails for some apps. **UNVERIFIED**: forum and vendor reports only, no Apple document found. Conflicts with PF-04 (refuted).
- **Design impact:** never promise supporters (ON-8) or anyone else that protection "can't be switched off" or that the app "can't be deleted" (PF-04, R-10). A later "Partner, lock it for me" step could build on it only after a device test on the current iOS.
- Sources: https://developer.apple.com/forums/thread/821959 (accessed 2026-12-05); https://one-sec.app/blog/lock-screen-time-permission/ (vendor claim, accessed 2026-12-05); [[research/round1/home-first]] row 11.

### PF-34 Why-media pipeline (photos and videos in the why): verified, with UNVERIFIED sizes (added 2026-12-05, Round 1 Step 6)
- **Picker, no permission (verified):** `PHPickerViewController` runs in a separate system process and is "private by default"; the user does not authorise the app to pick. A photo-library usage description is needed only for PhotoKit library access (fetching assets, changing the library). SwiftUI `PhotosPicker` without a `photoLibrary:` argument therefore needs **no** `NSPhotoLibraryUsageDescription` and shows no prompt. The initialisers take `matching:` and `preferredItemEncoding:`, with multi-select variants (`maxSelectionCount:`), from iOS 16.
- **Loading (verified):** `PhotosPickerItem` is a placeholder that conforms to `Transferable`; "a failure can occur when the system attempts to retrieve the data", e.g. an iCloud-only original with no network. SwiftUI `Image`'s `Transferable` supports PNG and JPEG only, so stills are loaded as `Data` and decoded with ImageIO.
- **Videos (verified pattern, Apple engineer on the forum):** a custom `Transferable` with `FileRepresentation(contentType: .movie)` must copy `received.file` into the app's own container **inside** the importing closure; the temporary file is only guaranteed there. Slow imports of large 4K clips are field reports only (**UNVERIFIED**).
- **File protection (verified):** `.complete` = readable only while unlocked; `completeUntilFirstUserAuthentication` is the system default. Apple: files created directly by the user "always warrant the strongest level of protection". The delay before `.complete` files become unreadable after locking (about 10 s) is **UNVERIFIED**.
- **Backup (verified):** `isExcludedFromBackup` is meant for caches and support files, "can be reset" by some file operations (set it again after every write, or on the parent folder) and is "not a mechanism to guarantee" exclusion. With standard data protection Apple holds the keys to iCloud Backup; only Advanced Data Protection makes it end-to-end encrypted (Apple support 102651).
- **App Group (verified, resolves the earlier dispute):** on iOS "when all the apps in a given app group are removed from the device, the system … removes the corresponding group directory as well".
- **Privacy label (verified):** "Data that is processed only on device is not 'collected' and does not need to be disclosed", so on-device why media needs no "Photos or Videos" entry.
- **Camera (verified):** capturing in the app would need `NSCameraUsageDescription` (and `NSMicrophoneUsageDescription` for video sound); picking from the library does not. v1 has no in-app camera.
- **DISPUTED, avoided:** the required-reason codes for file timestamps and disk space (the research draft's C617.1 / E174.1 were checked against Apple's page and are wrong; verifiers disagree on the right ones). {{APP}}'s media code uses neither API, so the privacy manifests stay unchanged.
- **UNVERIFIED:** transcode time and output size on iOS 27 (estimate 10–30 MB for a 60-s 1280 px clip); behaviour with Live Photos, HDR and ProRes inputs. Settled by the Step 6 device checks (import times, file sizes, blur check), to be added here.
- **Design impact:** `PhotosPicker` with no `photoLibrary`, no new Info.plist keys; stills downscaled to 2048 px and re-encoded without EXIF / GPS; videos ≤ 60 s re-encoded to ≤ 1280 px; files in `Application Support/WhyMedia/` (app only, `.complete`, excluded from backup per decision 6.1 = a, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**); references only in the snapshot; no required-reason APIs; never in the App Group or an extension ([[03 Tech Architecture]] §6.1, [[04 PRD]] SO-3).
- Sources (accessed 2026-12-05): [PhotoKit privacy](https://developer.apple.com/documentation/photokit/delivering-an-enhanced-privacy-experience-in-your-photos-app), [PhotosPicker](https://developer.apple.com/documentation/photosui/photospicker), [PhotosPicker init](https://developer.apple.com/documentation/photosui/photospicker/init(selection:matching:preferreditemencoding:photolibrary:label:)), [forum 708061](https://developer.apple.com/forums/thread/708061), [Encrypting your app's files](https://developer.apple.com/documentation/uikit/encrypting-your-app-s-files), [FileProtectionType](https://developer.apple.com/documentation/foundation/fileprotectiontype), [Optimizing for iCloud backup](https://developer.apple.com/documentation/foundation/optimizing-your-app-s-data-for-icloud-backup), [isExcludedFromBackup](https://developer.apple.com/documentation/foundation/urlresourcevalues/isexcludedfrombackup), [Apple support 102651](https://support.apple.com/en-us/102651), [containerURL(forSecurityApplicationGroupIdentifier:)](https://developer.apple.com/documentation/foundation/filemanager/containerurl(forsecurityapplicationgroupidentifier:)), [App privacy details](https://developer.apple.com/app-store/app-privacy-details/), [Required-reason APIs](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api); [[research/round1/why-media]] claims 1–17.

---

## 5. iOS: network extensions and DeviceActivity

### PF-14 NEFilterDataProvider needs `.child` or supervision: verified (the claim "usable with `.individual`" is refuted)
- TN3134 (rev. 2025-08-19): content filter iOS 9 supervised only; iOS 15 apps using Screen Time APIs; iOS 16 per-app on managed devices. *"In the Screen Time case, content filters are only supported on child devices"* (under-18 iCloud family child, `.child` authorisation, guardian approval, distribution entitlement).
- TN3134 quote (re-checked 2026-12-05): *"In the Screen Time case, content filters are only supported on child devices."* DTS (forum 827228, 2026): these limits are "by design", and the URL filter is the recommended replacement. Reconfirms **refuted**.
- DTS (Oct 2023): `.individual` production builds fail with `NEConfigurationErrorDomain Code=10` *"Creating a content filter configuration is only allowed through profile in production version"*. **Development builds work**, a testing trap. DTS (Feb 2026): no for unsupervised consumer apps, *"a platform privacy policy"*; filtering via packet tunnel = "managerial abuse" (TN3120).
- **Design impact:** no FilterDataProvider adapter, no fake-VPN filter. Web blocking = ManagedSettings only. Any filter spike must be tested in TestFlight, not dev builds.
- Sources: [TN3134](https://developer.apple.com/documentation/technotes/tn3134-network-extension-provider-deployment), [forum 827228](https://developer.apple.com/forums/thread/827228) (accessed 2026-12-05), [forum 738948](https://developer.apple.com/forums/thread/738948), [forum 736363](https://developer.apple.com/forums/thread/736363?answerId=762990022#762990022), [forum 815372](https://developer.apple.com/forums/thread/815372)

### PF-15 NEDNSProxyProvider: refuted
- TN3134: iOS 11 supervised only; iOS 16 per-app on managed devices. No Screen Time exception. App proxy and per-app packet tunnel are managed-only too. `NEDNSSettingsManager` works unmanaged but only points DNS at a remote DoH/DoT resolver (user enables it in Settings), which would see every domain.
- **Design impact:** no on-device DNS filtering on iOS; a remote resolver violates D7. Ruled out.
- Sources: [TN3134](https://developer.apple.com/documentation/technotes/tn3134-network-extension-provider-deployment), [NEDNSProxyProvider](https://developer.apple.com/documentation/networkextension/nednsproxyprovider), [NEDNSSettingsManager](https://developer.apple.com/documentation/networkextension/nednssettingsmanager)

### PF-16 iOS 26 URL filter: partly-true (rewritten 2026-12-05, Round 1 Step 4)
- TN3134 lists "URL filter provider: iOS app extension 26.0" with **no** deployment restriction (verified). On-device Bloom filter + off-device **PIR** server; *"privacy-preserving solution for both consumer and managed deployments"*. DTS: "That has a privacy preserving design without any deployment limitations" and the entitlement "is available [to] all paid developers"; "There's no approval process required for development" (forum 827228, verified).
- **Correction:** it is **not** gated only by the entitlement. Before TestFlight, a team must complete Apple's OHTTP-relay onboarding and the Identity & Trust registration: an RFC 9458 key configuration, an issuer directory, a DNS TXT record `apple-url-filter=<bundle id>`, the canary `www.apple.com/url-filter-test`, an HTTP/2 gateway and a bearer token ([Filtering traffic by URL](https://developer.apple.com/documentation/networkextension/filtering-traffic-by-url), verified (accessed 2026-12-05)).
- Covers WebKit and URLSession only. The user approves the filter with the device passcode and can switch it off in Settings. The PIR shard a lookup touches is visible to the server. Apple's [`pir-service-example`](https://github.com/apple/pir-service-example) "should not be run in production".
- **UNVERIFIED:** `NSPIRConfiguration` required from iOS 27.3 (one verifier vote); individual-account teams get approved (one forum report, [forum 843546](https://developer.apple.com/forums/thread/843546)); hosting cost.
- **Deferred 2026-12-07** (owner) in favour of the Safari content blocker ([[09 Step 7 Safari blocker]], PF-41); the URL filter plan stays in [[08 Step 7 URL filter]] for a later update.
- **Design impact:** post-v1 research spike (`UrlFilterAdapter` or inside `ScreenTimeAdapter`) for large gambling/porn lists ([[04 PRD]] WB-6); PIR keeps D7. Needs a small separate server, i.e. a D8 hosting decision ([[03 Tech Architecture]] R-14). No commitment; a costed proposal only when the step is planned.
- Sources: [TN3134](https://developer.apple.com/documentation/technotes/tn3134-network-extension-provider-deployment), [URL Filters](https://developer.apple.com/documentation/networkextension/url-filters), [forum 827228](https://developer.apple.com/forums/thread/827228), [[research/round1/web-blocking]] rows 7–8 (accessed 2026-12-05)

### PF-32 Local VPN (packet tunnel) as a site blocker: refuted as a supported use; no local VPN in v1 (added 2026-12-05, decided 2026-12-13)
- **Claim:** a consumer app can block sites with a local VPN (`NEPacketTunnelProvider` filtering DNS or SNI on the device).
- **Technically possible:** TN3134 lists the packet tunnel provider on iOS since 9 with only "per-app mode requires managed device" as a restriction, so a full-device local tunnel deploys on an unsupervised iPhone (verified).
- **Apple says not to:** TN3120: *"Do not use a packet tunnel provider to implement a network content filter"* and *"… to intercept all DNS traffic on the system"* (verified, rev. 2025-07-22).
- **App Review:** Guideline 5.4: VPN apps must use `NEVPNManager` and *"may only be offered by developers enrolled as an organization"*; *"Parental control, content blocking, and security apps, among others, from approved providers may also use the NEVPNManager API"* (verified); "approved provider" has no published definition or form (forum 844103, community reply only). One adult-site blocker reports a 2.5.1 rejection for VPN-profile blocking (forum 769161; developer's paraphrase, not App Review's text).
- **Easy to switch off:** only one enterprise-class VPN configuration can be enabled at a time, so turning on any other VPN switches a local-VPN blocker off (verified, `NETunnelProviderManager`); the user can also toggle it in Settings. With iCloud Private Relay on, DNS goes through Private Relay (DTS, forum 683037).
- **UNVERIFIED:** a 4.3(a) rejection after moving an app from an individual to an organization account (single forum report, 834624). The IPTV-app example from the research draft is dropped (unsourced).
- **Who ships one:** BlockerX ships a VPN component; its seller is an organization (Atmana Tech FZCO, App Store listing id1522854086), so it is not a model for an individual account.
- **Account type:** team `<TEAM_ID>` (owner's, kept out of git) is **Individual** (checked by the owner 2026-12-07, [[research/weekly-log]]; [[08 Step 7 URL filter]] §13).
- **Product decision:** **✅ Decided 2026-12-13 (owner):** no local VPN in v1; Apple's URL filter comes in a later update (owner question 4.1 in [[07 Improvement Round 1#Step 4 — Website blocking]], closed). The Step 4 build adds no Network Extension.
- Sources: [TN3120](https://developer.apple.com/documentation/technotes/tn3120-expected-use-cases-for-network-extension-packet-tunnel-providers), [TN3134](https://developer.apple.com/documentation/technotes/tn3134-network-extension-provider-deployment), [Guideline 5.4](https://developer.apple.com/app-store/review/guidelines/#vpn-apps), [NETunnelProviderManager](https://developer.apple.com/documentation/networkextension/netunnelprovidermanager), [forum 769161](https://developer.apple.com/forums/thread/769161), [forum 844103](https://developer.apple.com/forums/thread/844103), [forum 683037](https://developer.apple.com/forums/thread/683037), [forum 834624](https://developer.apple.com/forums/thread/834624), [BlockerX listing](https://apps.apple.com/us/app/id1522854086) (accessed 2026-12-05); [[research/round1/web-blocking]] rows 1–6, 16, 21, 23

### PF-41 Safari content blocker for a large list: verified, `BGTask` calls UNVERIFIED (added 2026-12-09, Step 7)
- **Claim:** a consumer app on an unsupervised iPhone can block a large site list (~47k) in Safari with a content-blocker extension, without a server and without VPN-style bypasses.
- **Verified (docs and WebKit source, accessed 2026-12-07):** at most **150,000 rules** per extension (WebKit `ContentExtensionParser.cpp`, `maxRuleCount`); the app writes the rules (here: to the App Group) and calls `SFContentBlockerManager.reloadContentBlocker(withIdentifier:)`; `getStateOfContentBlocker(withIdentifier:)` gives `isEnabled`; `SFSafariSettings.openExtensionsSettings(forIdentifiers:)` (iOS 26.2+) opens the extension's Settings page; rules apply in Safari and `SFSafariViewController` only; blocking runs in WebKit before the request (`ContentExtensionsBackend.cpp`), so another VPN app, a DNS-over-HTTPS profile or iCloud Private Relay cannot get around it. `if-domain` entries must be lowercase ASCII (Punycode).
- **Verified on the device (Mac spike 2026-12-07/08, iOS 27.2.1, [[09 Step 7 Safari blocker]] §11):** shape A (grouped `if-domain`, 5,000 per rule) loaded 47k and 100k domains 20/20, shape B 100k 40/40, no error 4097; a reload returns "ok" even while the extension is off, so success proves nothing; delete + reinstall keeps the switch on but loses the rule file; `openExtensionsSettings` is rate-limited (`SFErrorDomain` 6, about 15 s apart worked); not applied in Chrome, Firefox or in-app browsers; blocked with a VPN app, Private Relay and a DNS profile.
- **UNVERIFIED:** state and reload calls inside a **system-launched** `BGTask` (they worked from the background with the phone locked under a background-task assertion); iOS 26.x (only 27.2.1 tested); memory figures.
- **Design impact:** Step 7 (build 5): `SafariBlockerAdapter` seam (ADR-0003), rules built on the device, canary "Test now" in a visible Safari sheet, lists v1 gambling 4,817 + porn 41,346 domains. [[00 Product Brief]] F4 / D9(b), [[04 PRD]] WB-6.
- Sources: [SFContentBlockerManager](https://developer.apple.com/documentation/safariservices/sfcontentblockermanager), [reloadContentBlocker](https://developer.apple.com/documentation/safariservices/sfcontentblockermanager/reloadcontentblocker(withidentifier:completionhandler:)), [getStateOfContentBlocker](https://developer.apple.com/documentation/safariservices/sfcontentblockermanager/getstateofcontentblocker(withidentifier:completionhandler:)), [openExtensionsSettings](https://developer.apple.com/documentation/safariservices/sfsafarisettings/openextensionssettings(foridentifiers:completionhandler:)), [Creating a content blocker](https://developer.apple.com/documentation/safariservices/creating-a-content-blocker), [ContentExtensionParser.cpp](https://github.com/WebKit/WebKit/blob/main/Source/WebCore/contentextensions/ContentExtensionParser.cpp), [ContentExtensionsBackend.cpp](https://github.com/WebKit/WebKit/blob/main/Source/WebCore/contentextensions/ContentExtensionsBackend.cpp) (accessed 2026-12-07); [[research/round1/safari-blocker]]; device results: repo branch `mac/2026-12-07-safari-spike`, `docs/log/2026-12-07-mac-safari-spike.md` (not merged into `main`; summary in [[09 Step 7 Safari blocker]] §11)

### PF-42 Safari's per-site, Private Browsing and profile switches: exist, cannot be locked, not observable (added 2026-12-09, Step 7)
- **Verified (docs, accessed 2026-12-07):** Safari lets the user turn content blockers off for one website, for Private Browsing ("Allow in Private Browsing") and per Safari profile; ManagedSettings' `SafariSettings` covers only cookies and AutoFill, so none of these can be locked.
- **Verified on the device (Mac spike 2026-12-07/08, iOS 27.2.1, device tests 6–8):** each of the three opens a listed site while `isEnabled` stays "on". Only the main "Allow Extension" switch is seen (test 5: off and on read correctly on the first read).
- **Observed on the device 2026-12-12 (build 7 phone test, owner's iPhone, iOS 26 as reported):** while a Screen Time web-content filter is active (any enabled module with a web filter, e.g. Gambling), **iOS greys out the Safari extension switches** in Settings; the extension could not be switched off. This is iOS behaviour, not a ManagedSettings control {{APP}} sets; no Apple documentation found (**UNVERIFIED** as a rule); per-site and per-profile switches not checked. The 2026-12-08 spike (iOS 27.2.1) saw the switches dimmed but could still switch off via the extension's own Settings page. Spec corrected ✅ 2026-12-12 (owner): [[09 Step 7 Safari blocker]] correction callout.
- **Design impact:** the partner is alerted only for the main switch; the app and partner copy say the Safari list is a Safari-only layer with gaps; the most important sites stay in the Screen Time list too (first 10 own sites, the 40 gambling sites, Apple's adult filter), which still blocked after "Turn Off Content Blockers" (test 12).
- Sources: [SafariSettings](https://developer.apple.com/documentation/managedsettings/safarisettings), [Get extensions on iPhone](https://support.apple.com/guide/iphone/get-extensions-iphab0432bf6/ios), [Browse the web privately](https://support.apple.com/guide/iphone/browse-the-web-privately-iphb01fc3c85/ios), [WebKit: Private Browsing 2.0](https://webkit.org/blog/15697/private-browsing-2-0/) (accessed 2026-12-07); [[09 Step 7 Safari blocker]] §3, §11

### PF-17 ~6 MB memory limit in DeviceActivityMonitor: partly-true
- Not documented by Apple. Crash text *"high watermark memory limit exceeded) (limit=6 MB)"* (forum 735454, community). "one sec" developer (Apr 2026, FB22279215) says the 6 MB limit still causes crashes; DTS only acknowledged.
- **Design impact:** monitor extension stays minimal: no networking, no Supabase client, no heavy Codable graphs; reads a small precomputed App Group blob, writes counters/timestamps; the app syncs. Memory budget check in the extension spec; a slim UngoonCore slice for extensions.
- Sources: [forum 735454](https://developer.apple.com/forums/thread/735454), [forum 823431](https://developer.apple.com/forums/thread/823431)

### PF-18 DeviceActivity callbacks are not reliable: refuted
- Apple Frameworks Engineer (Jun 2024, FB13884981): known issue, no workaround; since iOS 17.4 jetsam kills `UsageTrackingAgent` under memory pressure, so thresholds don't fire and shields aren't applied. FB13556935: monitor extension sometimes fails to launch for minutes to hours (PlugInKit Code=4); works under Xcode, fails in release.
- **Design impact:** reconcile on foreground (re-derive expected shield state from the schedule, re-apply); store "last callback seen" timestamps in the App Group; show uncertainty, never a false "clean streak"; never alert the partner on a single missed event. Spec in the `ScreenTimeAdapter` contract; Fake adapter gets a "dropped callback" fault-injection mode.
- Sources: [forum 756959](https://developer.apple.com/forums/thread/756959), [forum 745035](https://developer.apple.com/forums/thread/745035)

---

## 6. Android (later phase, brief D3)

### PF-19 AccessibilityService declaration + video + disclosure: verified
- API 31+ apps need a Play Console declaration. Non-accessibility tools ("monitoring apps", "automation tools") need in-app prominent disclosure + affirmative consent, not bundled, plus a video link showing the disclosure with consent and non-consent flows. Re-submit on usage change; document in the store listing. `IsAccessibilityTool` only for disability-support apps.
- **Design impact:** design a disclosure screen and record a review video; never set `isAccessibilityTool`; budget review time.
- Sources: [answer 10964491](https://support.google.com/googleplay/android-developer/answer/10964491?hl=en), [answer 16585319](https://support.google.com/googleplay/android-developer/answer/16585319?hl=en)

### PF-20 No uninstall blocking via Accessibility: verified
- Policy: must not *"prevent the ability for users to disable or uninstall any app or service unless authorized by a parent or guardian through a parental control app or by authorized administrators through enterprise management software."* (A preview version, answer 16909972, reorganises the bullets; not opened.)
- **Design impact:** Android tamper resistance = detect-and-notify ("protection off / app removed" as state + timestamp). Never market as un-removable.
- Source: [answer 16585319](https://support.google.com/googleplay/android-developer/answer/16585319?hl=en)

### PF-21 VpnService for local DNS filtering: partly-true
- Only apps with VPN as core function, or listed exceptions that "require a remote server" (parental control, app usage tracking, device security/firewall, network tools, browsers, carriers). Declaration + ≤90 s policy video + separate disclosure video; must encrypt to the tunnel endpoint; no monetisation redirects. **Apps approved for VpnService must register as an Organization (D-U-N-S)** (answer 10788890). A local-only DNS sinkhole fits no category cleanly → case-by-case.
- **Design impact:** a solo personal account cannot ship it. Out of Android v1; prefer UsageStats/Accessibility. If ever built, DNS decisions stay on device (D7).
- Sources: [answer 12564964](https://support.google.com/googleplay/android-developer/answer/12564964?hl=en), [answer 16585319](https://support.google.com/googleplay/android-developer/answer/16585319?hl=en), [answer 10788890](https://support.google.com/googleplay/android-developer/answer/10788890?hl=en)

### PF-22 UsageStats + overlay: partly-true
- `PACKAGE_USAGE_STATS` is appop, user-granted in Settings. `SYSTEM_ALERT_WINDOW` needs `ACTION_MANAGE_OVERLAY_PERMISSION` (check `canDrawOverlays()`); docs: *"Very few apps should use this permission"*. No Play page found requiring a declaration for `PACKAGE_USAGE_STATS`. Unverified: review disclosure expectations and Android 15/16 overlay / background-launch rules.
- **Design impact:** lowest-policy-risk Android path, with onboarding screens for both grants. Package names stay on device; only counts/levels sync. Re-verify Android 15/16 rules before the Android phase.
- Sources: [Manifest.permission](https://developer.android.com/reference/android/Manifest.permission), [answer 16585319](https://support.google.com/googleplay/android-developer/answer/16585319?hl=en)

---

## 7. Switzerland: gambling (brief D9)

### PF-23 Who requests and who imposes a Spielsperre: verified
- Art. 80 BGS (SR 935.51): casinos and **online** Grossspiel operators **must** exclude people they know or must assume (own observation or *Meldungen Dritter*) are over-indebted, not meeting obligations, or staking out of proportion (para 1); and anyone reported as addicted by a Fachstelle or Sozialbehörde (para 2). Players can self-request at any casino or Grossspiel operator that imposes exclusions (para 5). Exclusion is notified in writing with reasons (para 6).
- A partner/family member cannot impose; they can only report to an operator, which decides. Requests go to operators (casino, Swisslos / Loterie Romande online), **not to the ESBK**.
- **Design impact:** copy may say "you can request a Spielsperre yourself at any Swiss casino or at Swisslos / Loterie Romande online" and "a partner can report concerns to an operator"; never that the partner or {{APP}} can impose one. Link out only; never send exclusion status to the backend.
- Sources: [BGS](https://www.fedlex.admin.ch/eli/cc/2018/795/de), [BGS 2023-09-01 html](https://www.fedlex.admin.ch/filestore/fedlex.data.admin.ch/eli/cc/2018/795/20230901/de/html/fedlex-data-admin-ch-eli-cc-2018-795-20230901-de-html-1.html)

### PF-24 Scope: partly-true
- Art. 80(4): all casino games (land + online) + all **online** Grossspiele (online lotteries and sports betting = Swisslos / LoRo online). Other Grossspiele (e.g. kiosk tickets) only if Gespa extends it (para 3); not checked.
- **Design impact:** copy reads "casinos (in person and online) and online lotteries / sports betting", not "all gambling". Do not claim retail lottery coverage.
- Source: [BGS](https://www.fedlex.admin.ch/filestore/fedlex.data.admin.ch/eli/cc/2018/795/20230901/de/html/fedlex-data-admin-ch-eli-cc-2018-795-20230901-de-html-1.html)

### PF-25 Liechtenstein recognition: verified
- CH–FL agreement in force since **7 January 2025** (CH SR 0.935.515.14; FL LGBl 2024 Nr. 406). Art. 7 mutual recognition; Art. 5 data exchanged (name, first name, DOB, nationality, date issued); Art. 8 the person is told in writing; Art. 9 lifting follows the imposing operator's law.
- **Design impact:** copy can say a Swiss exclusion also applies in Liechtenstein casinos since 7 Jan 2025 (key border loophole closed).
- Sources: [BJ international Geldspiel](https://www.bj.admin.ch/de/international-geldspiel), [gesetze.li 2024406000](https://www.gesetze.li/konso/pdf/2024406000)

### PF-26 Duration and lifting: verified
- No end date; lifted on request once the reason no longer applies (Art. 81 BGS), at the imposing operator (since 1.1.2024, Art. 85a VGS: if it closed, the nearest casino / lottery operator). A **cantonally recognised specialist / Fachstelle must be involved**. Art. 84(1) VGS: *"Freiwillige Spielsperren können erst nach drei Monaten aufgehoben werden."* Art. 84(2): simplified lifting may be offered for voluntary exclusions. In practice proof of finances is often requested (Lischer, ZfWG 2020, secondary).
- **Design impact:** "hard lock beyond device blocking" framing is accurate: indefinite, ≥3 months, specialist needed to lift.
- Sources: [VGS 2024-01-01](https://fedlex.data.admin.ch/filestore/fedlex.data.admin.ch/eli/cc/2018/796/20240101/de/html/fedlex-data-admin-ch-eli-cc-2018-796-20240101-de-html-2.html), [BGS](https://www.fedlex.admin.ch/filestore/fedlex.data.admin.ch/eli/cc/2018/795/20230901/de/html/fedlex-data-admin-ch-eli-cc-2018-795-20230901-de-html-1.html), [ZfWG 2020](https://zenodo.org/records/5517422/files/ZFWG_2020_Sonderbeilage1_S4-8.pdf)

### PF-27 Register: partly-true
- Art. 82 BGS: each operator keeps a register and shares data; a joint register is allowed (participating operators only). Art. 85 VGS: name, first name, DOB, nationality, type, date, reason; data must be inaccessible to others once lifted. Operator-run, not state-run, not publicly queryable. Whether one joint register actually exists: unconfirmed.
- **Design impact:** {{APP}} cannot and must not check exclusion status (no API, and D7). Link to the request process only.
- Sources: [BGS](https://www.fedlex.admin.ch/filestore/fedlex.data.admin.ch/eli/cc/2018/795/20230901/de/html/fedlex-data-admin-ch-eli-cc-2018-795-20230901-de-html-1.html), [VGS](https://fedlex.data.admin.ch/filestore/fedlex.data.admin.ch/eli/cc/2018/796/20240101/de/html/fedlex-data-admin-ch-eli-cc-2018-796-20240101-de-html-2.html), [gesetze.li](https://www.gesetze.li/konso/pdf/2024406000)

### PF-28 Official blocklists: verified
- Art. 86 BGS: ESBK and Gespa each keep a Sperrliste; telecom providers must block; published by reference in the Federal Gazette (Art. 87).
- **ESBK:** PDF only, "Sperrliste vom 24. November 2026", 91 pages, ~4,100 domains with ruling dates; roughly quarterly; archive back to 3 Sep 2019. <https://www.esbk.admin.ch/dam/en/sd-web/YLAPjnaIcePw/sperrliste-2026-11-24-dfi.pdf>
- **Gespa:** PDF `https://blocklist.gespa.ch/gespa_blocklist_YYYYMMDD.pdf` (current 20261124, 40 pages, ~1,040 domains) + detached signature at `<same URL>.sign`; irregular updates; method = DNS blocking.
- ~4,800 unique domains combined (approximate pdftotext count). No TXT/CSV/JSON. No licence stated. Only **unlicensed foreign** operators.
- **Correction (2026-12-05, Round 1 Step 4):** ESBK list of 24 Nov 2026 = **4,102** domain rows (PDF, counted with pdftotext); Gespa serial 20261124 = **1,041** domains, also published as a machine-readable **signed txt** (`https://blocklist.gespa.ch/gespa_blocklist.txt`, `.sign` + `blocklist.gespa.ch.pub`); together ≈ **5,100** (verified, counted 2026-12-05: https://www.esbk.admin.ch/de/nicht-bewilligte-online-spiele , https://blocklist.gespa.ch/gespa_blocklist.txt). Licensed Swiss operators are legal and **not** blocked by ISPs; the ESBK online-casino page lists mycasino.ch, jackpots.ch, swiss4win.ch, starvegas.ch, pasino.ch, casino777.ch, casineo.ch, admiral.ch, 7melons.ch, online.swisscasinos.ch (verified, https://www.esbk.admin.ch/de/online-spielbanken (accessed 2026-12-05)). These come first in the v1 list of 40 ([[04 PRD]] WB-2).
- **Design impact:** supplement only (Swiss ISPs already block these; value is off-ISP: custom DNS, VPN, roaming). Misses the licensed Swiss sites a Swiss user most needs blocked (licensed online casinos, Swisslos, LoRo, sportsbooks) → combine with a curated list. Ingestion = PDF-to-text on the NUC, verify Gespa `.sign`. Ships to device, on-device only. **On iOS v1 only ≤50 domains fit** (PF-13), so the curated top-50 matters more than the full list.
- Sources: [ESBK unauthorised games](https://esbk.admin.ch/en/unauthorised-online-games), [Gespa access blocking](https://gespa.ch/en/fighting-illegal-gambling/access-blocking), [ESBK PDF](https://www.esbk.admin.ch/dam/en/sd-web/YLAPjnaIcePw/sperrliste-2026-11-24-dfi.pdf), [Gespa PDF](https://blocklist.gespa.ch/gespa_blocklist_20261124.pdf)

### PF-29 Licence to ship the lists: partly-true
- No terms published. URG Art. 5(1)(c): decisions, protocols and reports of authorities are not copyright-protected; Art. 5(2) covers official collections. The lists are Allgemeinverfügungen in the Federal Gazette → very likely free. Researcher's legal inference only; database / unfair-competition law not checked.
- **Design impact:** attribute "Sperrlisten ESBK/Gespa, Art. 86 BGS", keep original list dates; owner sends a short confirmation email to ESBK/Gespa before store launch.
- Sources: [URG Art. 5](https://fedlex.data.admin.ch/filestore/fedlex.data.admin.ch/eli/cc/1993/1798_1798_1798/20250701/de/html/fedlex-data-admin-ch-eli-cc-1993-1798_1798_1798-20250701-de-html-7.html), [ESBK](https://esbk.admin.ch/en/unauthorised-online-games), [Gespa](https://gespa.ch/en/fighting-illegal-gambling/access-blocking)

### PF-30 Helpline: verified
- "Spielen ohne Sucht" / SOS Spielsucht, intercantonal programme for 18 cantons + Liechtenstein: **0800 040 080**, 24 h, free, anonymous; info@sos-spielsucht.ch. French-speaking PILDJ (<https://www.sos-jeu.ch/>) lists the same number. Ticino resources and chat/email counselling not checked.
- **Design impact:** one Swiss gambling help number for DE + FR (+ FL); link sos-spielsucht.ch (DE) and sos-jeu.ch (FR); open as `tel:` / URL from the device only, no backend event.
- Sources: [sos-spielsucht.ch](https://www.sos-spielsucht.ch/de/), [contact](https://www.sos-spielsucht.ch/de/kontakt/), [sos-jeu.ch](https://www.sos-jeu.ch/)
- **Extended 2026-12-05 (Round 1 Step 3 spec pass; all sources accessed 2026-12-05):** Get help now lists helplines for **every** module ([[04 PRD]] SO-5).
  - **Emergency numbers — verified:** 112 = European emergency number, connects to the police emergency control centre, also works with a foreign SIM or prepaid card with no credit; 144 = ambulance ([ch.ch "Emergencies and danger"](https://www.ch.ch/en/safety-and-justice/emergencies-and-danger/)). BAKOM lists 112, 117, 118, 144, 145 and 147 as free of charge and 143 at max. CHF 0.20 per call (CHF 0.70 from a call box) ([BAKOM](https://www.bakom.admin.ch/en/other-numbers-free-of-charge-or-not)). Resolves U22 in [[07 Improvement Round 1]].
  - **Die Dargebotene Hand 143 — verified:** anonymous, day and night; chat and mail; DE/FR/IT/EN, English line 0800 143 000, 18–23 h ([143.ch](https://www.143.ch/), [FAQ](https://www.143.ch/de/hilfe/faq/)). Not labelled "free" in the app (call charge per BAKOM above).
  - **Pro Juventute 147 — verified:** free, confidential, around the clock; WhatsApp 7:30–22:00; mail beratung@147.ch; for young people, no stated upper age ([147.ch](https://www.147.ch/de/)).
  - **SafeZone.ch — verified:** national online addiction counselling (BAG, Infodrog, cantons), free and anonymous, first reply within 3 working days; DE/FR/IT ([safezone.ch](https://www.safezone.ch/)).
  - **Ticino coverage of 0800 040 080 — UNVERIFIED** (press only: tio.ch, rsi.ch); re-check with the operator before release.
  - **Design impact:** `helplines.json` v2 carries a `checked` date; the release fails if it is older than 90 days; calls and links open from the device only, no backend event.

---

## 8. Evidence: intercept design

### PF-31 one sec PNAS 2023: verified
- Grüning, Riedel & Lorenz-Spreen, *PNAS* 120(8) e2213114120, 16 Feb 2023. Field: 280 participants, 6 weeks; 36 % of attempts closed after the intercept; attempts −37 % vs week 1; actual opens **−57 %** after 6 weeks (combined effect, each user vs own week 1, **no control group**). Preregistered online experiment (N = 500): the **dismiss option had the strongest effect**; time-delay friction also helped; *"the deliberation message was not effective"*. App friction = 10 s delay. Co-author Riedel is one sec's developer.
- **Design impact:** supports Nudge level = short delay + prominent one-tap "Don't open / close it". Cite with caveats: "self-reported 6-week field data, no control group, developer co-authored, social-media apps only". Intercept counts may reach the partner as aggregates only.
- Source: [PNAS](https://www.pnas.org/doi/10.1073/pnas.2213114120)

---

## 9. Proposed edits to [[00 Product Brief]] — Applied 2026-12-03

> [!success] Applied 2026-12-03
> The owner approved all 13 edits on 2026-12-03 and they are now in [[00 Product Brief]] (see its changelog). In edit 2 the prefix is now **final**, not provisional (brief D1). The list below is kept as the record of what changed.

1. **Proposed edit to [[00 Product Brief]] D4:** replace "expected to require a paid team (free personal teams probably cannot sign it — verify)" with "**requires a paid team** (verified 2026-12-03, PF-01); development-signed device builds work immediately once paid". Add: "Only the **Account Holder** can request distribution; submit **5 requests** (app + 4 extensions) on day 1. No Apple SLA; budget **1–6 weeks** to the first Screen Time TestFlight" (PF-02, PF-03).
2. **Proposed edit to [[00 Product Brief]] D1:** list the 5 bundle IDs under the provisional prefix `ch.phish.ungoon` (app, ShieldConfiguration, ShieldAction, DeviceActivityMonitor, DeviceActivityReport) and cap extensions at 4 (PF-02).
3. **Proposed edit to [[00 Product Brief]] F2:** drop "(UNVERIFIED)"; state "**50 tokens per type** (apps, categories, web domains; documented). Assume the cap is shared across stores until tested" (PF-07). Add "tokens are perishable: expiry (iOS 26.5+), rotation bug, voided on revocation → re-pick flow" (PF-09).
4. **Proposed edit to [[00 Product Brief]] F3 and D5:** "the pause and cooldown live in the shield UI" → the shield can show only icon, title, subtitle, 2 buttons and ≤3 submenu items. **Typed reason (Commit) and partner/unlock requests must happen in the app**, reached via `.openParentalControlsApp` on iOS 26.5+ or a local notification on older iOS (PF-10, PF-12).
5. **Proposed edit to [[00 Product Brief]] F4:** "verify that `WebDomain` can be built from strings" → "Strings work only in `webContent.blockedByFilter = .auto(≤50 domains, except: ≤50)`; `shield.webDomains` needs picker tokens (≤50)" (PF-13).
6. *(Number corrected 2026-12-05: ESBK 4,102 + Gespa 1,041 ≈ 5,100, see PF-28; brief D9(b) updated the same day.)* **Proposed edit to [[00 Product Brief]] D9(b):** a device-level block of the full ESBK/Gespa list (~4,800 domains) is **not possible on iOS v1** (50-domain limit, no content filter or DNS proxy with `.individual`; PF-13/14/15). v1 = Apple adult filter + a curated **top-50** gambling list (licensed Swiss operators + biggest offshore) + gambling category / picked tokens. Full list → post-v1 spike on the iOS 26 URL filter with a PIR server (PF-16). Note that the official lists cover only unlicensed foreign sites (PF-28).
7. **Proposed edit to [[00 Product Brief]] D9(a):** correct the scope to "casinos in person and online, plus **online** lotteries/sports betting (Swisslos, Loterie Romande); Liechtenstein casinos since 7 Jan 2025". Requests go to an **operator**, not the ESBK. A partner can only report concerns to an operator. Voluntary exclusions last indefinitely, can be lifted after ≥3 months only with a recognised specialist (PF-23 to PF-27).
8. **Proposed edit to [[00 Product Brief]] D9(c):** name the number: SOS Spielsucht **0800 040 080** (24 h, free, anonymous; DE + FR + FL), links sos-spielsucht.ch / sos-jeu.ch (PF-30).
9. **Proposed edit to [[00 Product Brief]] F8:** "Detect authorisation revocation on launch and in the monitor" → "on launch/foreground via `requestAuthorization(for: .individual)` + status read (the change publisher is unreliable, monitor-side detection unverified); the **server heartbeat is the primary tamper signal**" (PF-05, PF-06).
10. **Proposed edit to [[00 Product Brief]] F5 and §3 risk 2:** add "DeviceActivity callbacks can be dropped or late (Apple-acknowledged FB13884981); reconcile on foreground; never alert the partner on one missed event; monitor extension ~6 MB memory limit (field reports)" (PF-17, PF-18).
11. **Proposed edit to [[00 Product Brief]] §3 risk 4 (Android):** add "VpnService apps must register as an **Organization** (D-U-N-S); a local DNS filter is a review grey area → not in Android v1. Lowest-risk path = UsageStats + overlay" (PF-21, PF-22).
12. **Proposed edit to [[00 Product Brief]] §3 (new risk):** "Licence of the ESBK/Gespa lists is inferred from URG Art. 5, not granted; attribute and confirm by email before shipping" (PF-29).
13. **Proposed edit to [[00 Product Brief]] D6:** add "Never describe {{APP}} as tamper-proof or un-removable on either platform" (PF-04, PF-20). Also: certain system apps (Phone, Settings, Messages, Safari app, Find My…) cannot be shielded; do not promise it (PF-11).

> [!note] Suggested follow-up for [[02 Competitor Analysis]] — applied 2026-12-03
> Mark the `NEFilterDataProvider` line as VERIFIED, change "the shield cannot open your own app" to "until iOS 26.5", qualify "System apps cannot be shielded" as "some system apps", qualify the Spielsperre third-party, scope and register bullets as in §2, and replace the `esbk.admin.ch/de/spielsperre` source with Fedlex BGS/VGS links.

---

**See also:** [[00 Product Brief]] · [[02 Competitor Analysis]] · [[03 Tech Architecture]] (⚑ PF boxes, §13) · [[04 PRD]] · [[05 User Flows]] · [[06 Wireframes]]
