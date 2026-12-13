---
type: research
status: final
created: 2026-12-06
updated: 2026-12-13
project: Ungoon
tags: [ungoon, research, improvement-round-1, web-blocking, url-filter]
---
# Research: Apple URL filter (NEURLFilter) for Step 7

> [!summary]
> Sources behind [[08 Step 7 URL filter]]. The owner said yes to Apple's URL filter on 2026-12-06 (local VPN ruled out); on 2026-12-07 the owner **deferred** it to a later update in favour of the Safari content blocker ([[09 Step 7 Safari blocker]], research [[safari-blocker]]); question 4.1 closed 2026-12-13 (no local VPN in v1, URL filter later). Research pass + critic pass on 2026-12-06. **verified** = read in the primary source during the pass; **UNVERIFIED** = not settled; **developer report** = forum post by a developer, not Apple. Earlier context: [[web-blocking]], [[research/platform-facts]] PF-07, PF-14..16, PF-32.

## 1. Apple documentation (verified)

| Topic | Finding | Source |
|---|---|---|
| `NEURLFilterManager` | One configuration per app (`.shared`); `setConfiguration(pirServerURL:pirPrivacyPassIssuerURL:pirAuthenticationToken:controlProviderBundleIdentifier:)`; `isEnabled`, `status`, `lastDisconnectError`, `loadFromPreferences` / `saveToPreferences` / `removeFromPreferences`, `refreshPIRParameters()`, `resetPIRCache()`; iOS 27: `reportEndpoint`, `reportFormat`, `reportInterval`, `urlParsingConfiguration` | https://developer.apple.com/documentation/networkextension/neurlfiltermanager |
| `shouldFailClosed` | Blocks when a verdict cannot be obtained; exact scope at start-up/extension failure **disputed** | https://developer.apple.com/documentation/networkextension/neurlfiltermanager/shouldfailclosed |
| `prefilterFetchInterval` | API page says default 86400 s; sample article says 45 min (**disputed**, set explicitly) | https://developer.apple.com/documentation/networkextension/neurlfiltermanager ; https://developer.apple.com/documentation/networkextension/filtering-traffic-by-url |
| Sample article | ExtensionKit control provider in `Extensions/`, point `com.apple.networkextension.url-filter-control`; Bloom scheme FNV-1a 32 + seeded MurmurHash3 32, `(h1 + i*h2) % bitCount`; BloomFilterTool + PIR `input.txtpb`; canary `www.apple.com/url-filter-test` | https://developer.apple.com/documentation/networkextension/filtering-traffic-by-url |
| `fetchPrefilter` | Returns `NEURLFilterPrefilter` with `.smallFilter` / `.temporaryFilepath` (not `.data`), tag, bitCount, hashCount, murmurSeed; nil when tag unchanged | https://developer.apple.com/documentation/networkextension/neurlfiltercontrolprovider/fetchprefilter(existingprefiltertag:) |
| URL filters overview | Works without MDM; needs own PIR server and onboarding | https://developer.apple.com/documentation/networkextension/url-filters |
| TN3134 | NE provider deployment matrix; content filter (`NEFilterDataProvider`) needs supervision; URL filter allowed on unsupervised devices | https://developer.apple.com/documentation/technotes/tn3134-network-extension-provider-deployment |
| TN3120 | Packet tunnel is not a supported way to filter content | https://developer.apple.com/documentation/technotes/tn3120-expected-use-cases-for-network-extension-packet-tunnel-providers |
| WWDC25-234 | URL filter architecture: Bloom prefilter on device, PIR via Oblivious HTTP relay, Privacy Pass; server registration | https://developer.apple.com/videos/play/wwdc2025/234/ |
| App Review 5.4 | VPN apps organisation-only; mentions `NEVPNManager` and "content blocking"; URL filters not named (Individual eligibility **UNVERIFIED**) | https://developer.apple.com/app-store/review/guidelines/ |

## 2. Apple server code (verified in source)

| Topic | Finding | Source |
|---|---|---|
| pir-service-example | Swift (Hummingbird), Apache-2.0, "should not be run in production"; endpoints `GET/POST /config`, `POST /key`, `POST /queries`, `/report`; issuer `/.well-known/private-token-issuer-directory` (≤ 16,384 bytes, no redirect), `POST /issue`, legacy `/token-key-for-user-token`; new RSA issuer key per start; `User-Identifier` header on PIR requests; latest tag 1.1.0-beta.1 (Apr 2025), `main` tracks OS changes | https://github.com/apple/pir-service-example |
| Onboarding.md | CloudKit Console → Identity & Trust form; gateway must be HTTP/2, key config RFC 9458 binary; DNS TXT `apple-url-filter=<app bundle ID>`; status Approved vs Successfully Onboarded | https://github.com/apple/pir-service-example/blob/main/Sources/PIRService/PIRService.docc/Onboarding.md |
| OSChanges.md | 26.4: no paths in server URL. 27.0: week-long tokens, adaptive refill batch. 27.3: power-of-two shards ≤ 65,536, per-request evaluation keys, no user tiers, `NSPIRConfiguration` host-only and must match runtime | https://github.com/apple/pir-service-example/blob/main/Sources/PIRService/PIRService.docc/OSChanges.md |
| Authentication.md | Bearer user token on `/issue`; one-time Privacy Pass tokens on PIR requests; adaptive batch size follows the device's 7-day average | https://github.com/apple/pir-service-example/blob/main/Sources/PIRService/PIRService.docc/Authentication.md |
| HTTPEndpoints.md | `User-Identifier` header on `/config`, `/key`, `/queries`; `/report` stores User-Agent + timestamp when `reportDirectory` is set | https://github.com/apple/pir-service-example/blob/main/Sources/PIRService/PIRService.docc/HTTPEndpoints.md |
| NEURLFilterDataFormat.md | Keys, value `"1"`, parent-domain walk | https://github.com/apple/pir-service-example (docc) |
| PrivacyExplanation.md | Server computes on ciphertext; relay hides IP | https://github.com/apple/pir-service-example (docc) |
| Issues | #175, #185, #195, #204 (key-config format, token directory, shard limits, TestFlight) | https://github.com/apple/pir-service-example/issues |
| ParameterTuning.md | 100k rows: query ~28 KB, response 11–23 KB, ~50–65 ms CPU; "server sees the client's desired shard" | https://github.com/apple/swift-homomorphic-encryption |
| OHTTP gateway | `privacy-gateway-server-go`, BSD-3, "use in production at your own risk"; `SEED_SECRET_KEY`, `ALLOWED_TARGET_ORIGINS`, `TARGET_REWRITES`; no key rotation; output format vs Apple's expectation **UNVERIFIED** | https://github.com/cloudflare/privacy-gateway-server-go |

## 3. Standards

- RFC 9458 Oblivious HTTP (key config §3, `application/ohttp-keys`): https://www.rfc-editor.org/rfc/rfc9458
- RFC 9576 Privacy Pass architecture: https://www.rfc-editor.org/rfc/rfc9576
- RFC 9577 Privacy Pass HTTP auth scheme: https://www.rfc-editor.org/rfc/rfc9577
- RFC 9578 Privacy Pass issuance (RSA blind signatures): https://www.rfc-editor.org/rfc/rfc9578

## 4. Apple Developer Forums (developer reports unless a DTS answer is noted)

| Thread | Point |
|---|---|
| https://developer.apple.com/forums/thread/802425 | Onboarding timing (weeks to months) |
| https://developer.apple.com/forums/thread/827166 | Key config rejected as JSON; 56-bit/7-byte header confusion |
| https://developer.apple.com/forums/thread/827228 | DTS: TXT record uses the **app** bundle ID |
| https://developer.apple.com/forums/thread/833190 | Approved ≠ Successfully Onboarded; `serverSetupIncomplete` loops |
| https://developer.apple.com/forums/thread/837618 | Trailing slash needed for one developer |
| https://developer.apple.com/forums/thread/840630 | Fault vs tamper ambiguity |
| https://developer.apple.com/forums/thread/841433 | neagent memory, prefilter not freed (~90 MiB kill) |
| https://developer.apple.com/forums/thread/843033 | Status ambiguity after switch-off |
| https://developer.apple.com/forums/thread/843546 | Individual-team approval (could not be re-fetched: **UNVERIFIED**) |
| https://developer.apple.com/forums/thread/843796 | Start-up needs the server; failure = no filtering |
| https://developer.apple.com/forums/thread/850649 | Same; loop starting → stopping |
| https://developer.apple.com/forums/thread/858898 | TestFlight never fetched tokens (FB25196629 open) |

## 5. Lists, legal, market

- ESBK blacklist (PDF, quarterly): https://www.esbk.admin.ch
- Gespa blacklist (signed txt): https://www.gespa.ch
- StevenBlack hosts, porn extension (MIT): https://github.com/StevenBlack/hosts
- Block List Project (~937k porn; gambling list misses 44% of the Swiss list): https://github.com/blocklistproject/Lists
- Tranco top-sites list (never-block guard): https://tranco-list.eu
- URG Art. 5 (official decisions not protected): https://www.fedlex.admin.ch/eli/cc/1993/1798_1798_1798/de (legal reading, not counsel)
- Blindfold, "another VPN app in the way" breaks the check (verified): https://getblindfold.app/block-gambling/
- SuperBlocker ships under a personal name (account type unconfirmed, **weak evidence**)

## 6. Owner/homelab facts used

- `ungoon.app`: RDAP 2026-12-06 "not found" (likely available; price UNVERIFIED).
- Hetzner CX23 ~€6/month incl. IPv4 (checked 2026-12-02, UNVERIFIED today); backups +20%.
- IONOS VPS: honeypot, 3.8 GB RAM, no swap (homelab docs) → staging fallback only.
- Agent-run DNS/tunnel changes are blocked on the NUC; homelab CF token is zone-read-only → DNS is owner work.
- The Swift build of pir-service-example on the NUC was blocked by the permission classifier during this pass.

## 7. Open questions carried into the plan
Q1–Q16 in [[08 Step 7 URL filter#11. On-device checks (real iPhone only; the Simulator is not supported)]]; disputed facts in §14 of the plan.
