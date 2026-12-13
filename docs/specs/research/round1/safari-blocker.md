---
type: research
status: final
created: 2026-12-07
updated: 2026-12-13
project: Ungoon
tags: [ungoon, research, improvement-round-1, web-blocking, safari-content-blocker]
---
# Research: Safari content blocker for Step 7

> [!summary]
> Sources behind [[09 Step 7 Safari blocker]]. The owner chose a Safari content blocker on 2026-12-07; the URL filter ([[08 Step 7 URL filter]], research [[url-filter]]) is deferred. Research pass 2026-12-07. **verified** = read in the primary source during the pass; **UNVERIFIED** = not settled; **developer report** = forum post or vendor doc, not Apple. Apple doc pages were read through their JSON (`developer.apple.com/tutorials/data/documentation/<path>.json`).

## 1. Apple documentation (verified)

| Topic | Finding | Source |
|---|---|---|
| `SFContentBlockerManager` | iOS 9+; "determine the state of your content blocker and reload the content-blocking rules used by Safari" | https://developer.apple.com/documentation/safariservices/sfcontentblockermanager |
| `reloadContentBlocker(withIdentifier:)` | iOS 9+; async form `reloadContentBlocker(withIdentifier:) async throws`; "Call this method when your extension's content-blocking rules change." No background restriction documented | https://developer.apple.com/documentation/safariservices/sfcontentblockermanager/reloadcontentblocker(withidentifier:completionhandler:) |
| `getStateOfContentBlocker(withIdentifier:)` | iOS 10+; async form `stateOfContentBlocker(withIdentifier:) async throws -> SFContentBlockerState`; `state.isEnabled`. Nothing about profiles, Private Browsing or background calls | https://developer.apple.com/documentation/safariservices/sfcontentblockermanager/getstateofcontentblocker(withidentifier:completionhandler:) |
| `SFSafariSettings.openExtensionsSettings(forIdentifiers:)` | iOS 26.2+; one identifier → Settings opens that extension's detail view; "returns an error unless you call it while your app is in the foreground" | https://developer.apple.com/documentation/safariservices/sfsafarisettings/openextensionssettings(foridentifiers:completionhandler:) |
| `SFSafariExtensionManager` on iOS | iOS 26.2+, but on iOS only for Safari **web** extensions (not content blockers) | https://developer.apple.com/documentation/safariservices/sfsafariextensionmanager |
| Creating a content blocker | JSON array of trigger/action rules; Xcode compiles to bytecode; "content blockers have no knowledge of users' history or the websites they visit"; `if-domain` / `unless-domain` lowercase ASCII or Punycode, `*` prefix = domain + subdomains; actions `block`, `block-cookies`, `css-display-none`, `ignore-previous-rules`, `make-https`; "Group the rules with similar actions together to improve performance". **No rule limit stated.** | https://developer.apple.com/documentation/safariservices/creating-a-content-blocker |
| Archive guide | Extension point `com.apple.Safari.content-blocker`, principal class `ActionRequestHandler`; rules can be reloaded via `SFContentBlockerManager` | https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/ContentBlocker.html |
| `SFSafariViewController` | "The web interface supports Safari features such as Reader, AutoFill, Fraudulent Website Warning, and content blocking." | https://developer.apple.com/documentation/safariservices/sfsafariviewcontroller |
| ManagedSettings | Store groups: account, cellular, dateAndTime, passcode, shield, siri, appStore, application, gameCenter, media, **safari**, webContent. `SafariSettings` = cookie policy + deny AutoFill only → **no control over Safari extensions** | https://developer.apple.com/documentation/managedsettings/managedsettingsstore ; https://developer.apple.com/documentation/managedsettings/safarisettings |
| Safari 26 release notes | Content blockers gained the `request-method` trigger field; no limit change found in 26.x / 27 notes | https://developer.apple.com/documentation/safari-release-notes/safari-26-release-notes |
| App Review 4.4.2 | Safari extensions must run on current Safari, must not interfere with Safari UI, "should not claim access to more websites than strictly necessary". No account-type rule | https://developer.apple.com/app-store/review/guidelines/#extensions |
| App Review 5.4 | Organisation-only rule applies to apps offering **VPN services** (NEVPNManager); content blockers that use no VPN are not named | https://developer.apple.com/app-store/review/guidelines/#vpn-apps |

## 2. WebKit source (verified, `WebKit/WebKit` `main`, read 2026-12-07)

| Finding | Source |
|---|---|
| `constexpr size_t maxRuleCount = 150000;` → `JSONTooManyRules` | https://github.com/WebKit/WebKit/blob/main/Source/WebCore/contentextensions/ContentExtensionParser.cpp |
| `if-domain` / `unless-domain` become `IfTopURL` / `UnlessTopURL` conditions; each domain must be lowercase ASCII (`JSONDomainNotLowerCaseASCII`), `*` prefix → `([^/]*\.)*` subdomain regex | same file |
| For a main-frame top-document load, `mainDocumentURL = url` (the URL being opened), so `if-domain` matches navigations to a listed site | https://github.com/WebKit/WebKit/blob/main/Source/WebCore/contentextensions/ContentExtensionsBackend.cpp (`processContentRuleListsForLoad`) |
| Rule matching happens in WebCore when the load is issued, before networking → VPN, DNS-over-HTTPS and iCloud Private Relay cannot bypass it | same file |

## 3. Apple engineers on the forums (verified posts)

| Finding | Source |
|---|---|
| "The maximum is 150,000." (Frameworks Engineer, Jul 2023, `WKContentRuleListStore`) | https://developer.apple.com/forums/thread/734111 |
| "The rule limit for a Safari content blocker is 150,000 rules"; declarativeNetRequest rules are translated to content-blocker rules with the same limit (Apple Engineer, Jun 2024) | https://developer.apple.com/forums/thread/756931 |
| Reload fails most of the time with >45k `url-filter` + `block` rules on iOS 18 (iPhone 12): `NSCocoaErrorDomain 4097 … com.apple.SafariServices.ContentBlockerLoader`; multiple JSON attachments per extension "apparently not supported"; DTS: needs engineering investigation, FB16477099. **No fix stated** | https://developer.apple.com/forums/thread/774008 |
| WWDC23-10119: content blockers (no page access) are automatically allowed in Private Browsing; users can control extensions per Private Browsing and per profile | https://developer.apple.com/videos/play/wwdc2023/10119/ |
| WebKit blog "Private Browsing 2.0": "Extensions that don't access webpage contents or browsing history, like Content Blockers, are turned on by default in Private Browsing when turned on in Safari." | https://webkit.org/blog/15697/private-browsing-2-0/ |

## 4. Apple user docs (verified)

| Finding | Source |
|---|---|
| iPhone: Settings › Apps › Safari › Extensions › extension › Allow Extension; "If you have Safari profiles set up, turn on the extension for each profile"; per-website: page menu › Manage Extensions | https://support.apple.com/guide/iphone/get-extensions-iphab0432bf6/ios |
| Mac: "By default, extensions are turned off for each new profile"; private windows: extensions that need website access off by default | https://support.apple.com/en-us/HT202447 |
| Mac Websites settings list "Content Blockers" as a per-site On/Off setting (iPhone equivalent: see §5) | https://support.apple.com/guide/safari/ibrwe2159f50/mac |
| iPhone Private Browsing: "Any Safari extensions you have installed that have access to browsing data are automatically turned off in Private Browsing" | https://support.apple.com/guide/iphone/browse-the-web-privately-iphb01fc3c85/ios |

## 5. Developer / vendor reports (not Apple)

| Finding | Status | Source |
|---|---|---|
| iPhone per-site switch: page menu › Website Settings › "Use Content Blockers"; long-press reload › "Reload Without Content Blockers" | developer report; device test 8 | https://www.macrumors.com/how-to/disable-content-blockers-safari-ios/ ; https://1blocker.freshdesk.com/support/solutions/articles/70000468466 |
| Content blockers need separate "Allow in Private Browsing" (Safari 17) | developer report (conflicts with WebKit blog default-on; both say the user can switch it) | https://www.underpassapp.com/news/2023-9-18.html ; https://ios.gadgethacks.com/how-to/safaris-private-browsing-mode-just-made-your-private-tabs-way-more-private-ios-17-0385430/ |
| AdGuard ships 6 content blockers, 1Blocker 7, to exceed the old 50k-per-extension cap → several extensions per app work and each is a separate Settings switch | vendor docs | https://adguard.com/kb/adguard-for-ios/features/safari-protection/ ; https://adguard.com/kb/archive/adguard-for-safari/solving-problems/rule-limit/ ; https://backstage.1blocker.com/say-hello-to-1blocker-x-8b55efe1ae36 |
| Limit raised 50k → 150k (WebKit bug comment, 2021) | developer report, consistent with source | https://bugs.webkit.org/show_bug.cgi?id=205719 |
| Extension crash returning a 20 MB rule file on iOS 17 (not on 16.6.1); FB13282146; no Apple reply | developer report | https://developer.apple.com/forums/thread/741331 |
| Intermittent 4097 "Couldn't communicate with a helper application" on reload, correlated with large rule lists; no Apple reply | developer report | https://developer.apple.com/forums/thread/691016 |
| A second reload ~2 s after a big one can be ignored (known issue since macOS 15.4, FB17959360) | developer report | https://developer.apple.com/forums/thread/784140 |
| Canary detection with a hidden `SFSafariViewController` + `getStateOfContentBlocker` | developer code (Firefox Focus) | https://github.com/mozilla-mobile/focus-ios/blob/464b65ff9e3568ae3dc2f2d95184e33625db202b/Blockzilla/BlockerEnabledDetector.swift |
| WebKit: more rule-list compile failures reported from Chrome on iOS 26 (Chrome uses its own `WKContentRuleList`, i.e. not Safari's blockers) | bug report | https://bugs.webkit.org/show_bug.cgi?id=296191 |

## 6. Not found / open (→ device checklist in [[09 Step 7 Safari blocker]] §11)
- Whether `isEnabled` reflects the Private Browsing switch, profiles or per-site switches — **settled on the device 2026-12-08:** it does not (PF-42).
- Whether state/reload calls work in a `BGAppRefreshTask` run.
- Reliable load of ~47k domains in rule shape A (grouped `if-domain`) vs B (per-domain `url-filter`) — **settled on the device 2026-12-08:** shape A 47k and 100k 20/20, shape B 100k 40/40 (PF-41).
- Exact wording of Safari's blocked-page error.
- Explicit Apple statement that Safari content blockers do not apply in third-party browsers (inferred from the API: Safari + `SFSafariViewController` only) — device-checked 2026-12-08: not applied in Chrome, Firefox or in-app browsers (PF-41); no Apple statement found.
