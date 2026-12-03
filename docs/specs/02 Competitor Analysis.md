---
type: research
created: 2026-12-03
project: Ungoon
tags: [ungoon, research, competitors]
---

# 02 Competitor Analysis (research pass 2026-12-03)

Most prices come from third-party comparison pages, many written by rival app makers, so treat them as indicative. **UNVERIFIED** means the item was not confirmed from a source.

## Social media and doomscrolling
- **one sec (DE)**
  - What it does: a breathing pause before an app opens.
  - Price: 1 app free; $19.99/yr.
  - Evidence: PNAS 2023 (N=280) found 57% fewer opens. The *dismiss option* was the strongest effect, and a message alone did nothing. Caveats: no control group, and the developer co-authored the study.
- **ScreenZen**
  - What it does: a wait before opening that grows each time, plus caps on number of opens.
  - Price: entirely free, optional tips.
- **Opal**
  - What it does: Deep Focus mode that can't be cancelled, plus a score and leaderboards.
  - Price: $99.99/yr.
  - Complaints: the v4.2 redesign in 2026 broke rules and brought crashes and battery drain; users call the price "absurd".
- **Brick, Unpluq, LOKD (CH):** a physical NFC key that locks and unlocks the phone.
- **Jomo (FR):** "unlock tasks", Strict Mode, Squads.
- **Clearspace:** limits based on how often you open apps, plus accountability partners.
- **Freedom:** blocks synced across devices.

## Porn
- **QUITTR**
  - What it does: streaks, AI chat, blocking by keyword.
  - Complaints: a hard paywall after a long quiz, widely called "predatory"; buggy; blocks too much.
- **Fortify**
  - What it does: a 12-week programme, SOS, allies (accountability partners); no blocker.
  - Price: $89.99/yr; free for teens.
- **Remojo**
  - What it does: a blocker plus partner plus courses.
  - Limitation: uninstall protection on Android only.
- **Covenant Eyes / Victory**
  - What it does: VPN plus screenshots sent to an ally.
  - Price: $198/yr.
- **Ever Accountable**
  - What it does: on-device AI watches the screen recording; tamper alerts.
  - Price: $129/yr.
- **Canopy:** an MDM profile plus AI filtering; aimed at parents.
- **BlockerX:** VPN-based.
- **Evidence:** a 2022 JMIR review found none of 170 porn-recovery apps had evidence that they work.

## Gambling
- **BetBlocker (Scottish charity)**
  - What it does: locks you choose from 1 day to 5 years that cannot be shortened; works everywhere.
  - Price: free.
- **Gamban**
  - Price: about $6.99/mo; the UK free scheme ended in March 2026.

## Gaming
No strong dedicated player found. **This is a gap.**

## Swiss apps
- **Zario (Ticino):** micro-challenges to replace screen time with real activities.
- **Detox / Filos (EPFL origin):**
  - Auto Block on *continuous* scrolling.
  - A peer-reviewed study (JMIR 2026) with more than 8,000 users.
- **De-Viced (Kaiju Sàrl):** a programme designed by a scientist.
- **LOKD (Aargau):** a physical key, CHF 40–55.
- **Detoxly (Zurich, Android):** names the manipulative design pattern you're about to hit.

## Platform facts
### iOS
- **Entitlement:** the Family Controls *distribution* entitlement must be approved for each bundle ID, extensions included.
- **Tokens:** the picker returns opaque tokens and an app's identity is never readable. Tokens are capped at about 50 per shield set and rotate.
- **Shield limits:** the shield cannot open your own app. System apps cannot be shielded.
- **Uninstall:** `.individual` authorisation gives no uninstall protection.
- **Network filtering:** `NEFilterDataProvider` probably needs `.child` authorisation or a supervised device (UNVERIFIED).
- **Wrappers:** for React Native, `react-native-device-activity` is the most mature; the Flutter plugins are immature.

### Android
- **No system blocking API.** Apps combine UsageStats with an overlay, or use AccessibilityService.
- **Play policy:**
  - Accessibility needs a declaration and a video.
  - It forbids blocking uninstall outside parental-control apps.
  - VpnService is allowed with a declaration, but a VPN that only filters DNS on the device is a grey area.

## Swiss gambling self-exclusion (Spielsperre)
- Sources: ESBK, esbk.admin.ch/de/spielsperre.
- **Who and how:** request it at any casino, in person or in writing.
- **Register:** a central register run by the casinos; the regulator (ESBK) has no access to it.
- **Scope:**
  - Covers land-based and online casinos, plus Swisslos and Loterie Romande.
  - Covers Liechtenstein since 7 Jan 2025.
- **Duration:** no end date; can be lifted after 3 months at the earliest.
- **Third parties:** family or counselling services can trigger it.
- **The gap:** foreign sites reached through a VPN or mirror domains → Ungoon's device-level block (Brief D9).

---

**See also:** [[00 Product Brief]] (source of truth) · [[research/platform-facts]] (fact check of the platform claims above, PF-01 … PF-31) · [[03 Tech Architecture]] · [[04 PRD]] · [[05 User Flows]] · [[06 Wireframes]]
