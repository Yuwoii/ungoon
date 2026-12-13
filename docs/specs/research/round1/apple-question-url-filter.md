---
type: research
status: final
created: 2026-12-07
updated: 2026-12-13
project: Ungoon
tags: [ungoon, research, improvement-round-1, web-blocking, url-filter]
---
# Apple question: URL filter on an Individual team (O2)

> Posted on the Developer Forums 2026-12-07; Apple (DTS) answered 2026-12-08 (see Answers). The URL filter is deferred to a later update (owner, 2026-12-07). Nothing here contains the Team ID or personal details.

## 1. Developer Forums post
Where: developer.apple.com/forums → New post → tags **Network Extension** and **App Store Review**.

**Title:** Can an Individual developer account ship an NEURLFilter (URL Filter) app on the App Store?

**Text:**
> I'm building a self-control app that uses the iOS 26 URL Filter (NEURLFilterManager with a PIR server, Privacy Pass and an OHTTP gateway).
>
> My developer account is enrolled as an **Individual**, not an Organization. Before I rent a server and buy a domain, I'd like to confirm:
>
> 1. Can an Individual team register a URL Filter in the CloudKit Console (Identity & Trust) and have it onboarded to Apple's relay?
> 2. Can an app from an Individual team that uses NEURLFilter pass App Review and ship on the App Store? (I'm aware of guideline 5.4 for VPN apps; this app does not use a VPN tunnel.)
> 3. If I later change the OHTTP gateway key configuration, do I need to go through onboarding again, and how long does the relay cache the old configuration?
>
> Thanks for any guidance.

## 2. Code-level support request (DTS) (skipped, owner 2026-12-07)
Where: developer.apple.com/contact/request/code-level-support (uses one of the account's included requests).
Paste questions 1 and 2 above. Topic: Networking / Network Extension.

## 3. App Store Connect (skipped, owner 2026-12-07)
Where: App Store Connect → Contact Us (bottom of the page) → App Review → "Ask a question about App Review Guidelines".
Paste question 2 only.

## Answers
| Where | Posted | Answer |
|---|---|---|
| Forums | 2026-12-07 (App & System Services › Networking) | 2026-12-08, Apple engineer (DTS): no known restriction for Individual teams; Individual teams have been onboarded; Guideline 5.4 does not seem to apply to URL filters; no guarantee (not involved in onboarding or App Review). Key-config question not answered. Details: [[08 Step 7 URL filter#13. Owner decisions (max 3)]] |
| DTS | | |
| App Store Connect | | |
