---
type: product-brief
status: proposed
created: 2026-12-03
updated: 2026-12-03
project: Ungoon
working_name: Ungoon
tags: [ungoon, product, brief, source-of-truth]
---

# 00 Product Brief: Ungoon (working name)

> [!important] Single source of truth
> Every other Ungoon document follows this brief. If they disagree, **this brief wins** until it is changed here first.
> Decisions are marked **✅ Decided (date)** or **Proposed — owner to confirm**.

> [!info] Inputs
> Brainstorm session with Claude on 2026-12-03, plus a market and platform research pass on the same day (summarised in [[02 Competitor Analysis]]). Facts marked UNVERIFIED there must be checked before they drive a build decision.

> [!abstract] Planning pack (navigation only, no decision changes)
> All follow this brief: [[03 Tech Architecture]] · [[04 PRD]] · [[05 User Flows]] · [[06 Wireframes]] · [[research/platform-facts]] (fact check PF-01 … PF-31, with proposed edits to this brief in its §9). Repo: `~/ungoon`.

---

## 1. Decisions

### D1. Name — ✅ Decided 2026-12-03 (working name)
**Ungoon** for development. It may be renamed before store launch or kept. Use the token `{{APP}}` in user-facing copy, so a rename is a search-and-replace. Bundle ID prefix: `ch.<owner>.ungoon` (to be confirmed when the Apple account exists).

### D2. Audience and stage — ✅ Decided 2026-12-03
- **Now:** the owner and friends (closed beta, no money).
- **Soon:** a store product.
- **Design rule:** build friends-scale but store-ready. That means no shortcuts that block App Review: real privacy policy, no private APIs, a data-minimal backend.

### D3. Platforms and stack — ✅ Decided 2026-12-03
- **iOS first**, native **Swift 6 + SwiftUI**, set up the same way as Rootframe (XcodeGen, Swift Testing, Observation).
- **Android later**, native **Kotlin + Jetpack Compose**, built from the same spec.
- **Why not Flutter or React Native:** the blocking core (Screen Time shield and monitor extensions on iOS; UsageStats, overlay and VPN on Android) is native-only either way. A cross-platform layer would only share the settings UI and would add a bridge to maintain. AI keeps the two native apps in step.
- **Shared parts:** this brief, the PRD, an OpenAPI contract for the backend, and shared blocklist data (JSON).

### D4. Apple Developer account — Proposed (blocking)
The owner has **no Apple Developer Program membership yet** (2026-12-03) and will get one (99 USD a year).
- **Until it exists:** the app shell, onboarding, social UI, backend and pure-logic package can be built and run in the Simulator. A Screen Time "fake" adapter stands in for the real one.
- **Screen Time on a real device:** this needs the Family Controls capability, which is **expected** to require a paid team (free personal teams probably cannot sign it — verify).
- **TestFlight and the App Store:** these also need Apple to approve the **Family Controls distribution entitlement** for the app *and for every extension's* bundle ID. **Request it the same day the account is active.** The wait is the long pole of the whole project.

### D5. Strictness: per vice, chosen by the user — ✅ Decided 2026-12-03
Each **module** has its own targets, schedule and **level**:

| Level | Behaviour | Suggested default |
|---|---|---|
| **Nudge** | A pause screen, then "Open anyway" or "Close", plus a limit on opens per day. Evidence: one sec (PNAS 2023) found that having the dismiss *choice* mattered most; a reflective message alone did nothing. | Social |
| **Commit** | A cooldown that grows each time, a typed reason, and a daily allowance in minutes. | Gaming |
| **Lockdown** | Hard shield. It unlocks **only** through partner approval (D6) or when a lock period the user set ends (1 day to 1 year, cannot be shortened). | Gambling, Porn |

Modules for v1: **Social, Gaming, Gambling, Porn**, plus **Custom** (anything the user picks).
Changing a module to a *weaker* level is itself subject to that module's current level: in Lockdown, weakening needs the partner's approval or a 24 h delay.

### D6. Partner and social layer — ✅ Decided 2026-12-03 (core feature)
- **The partner is the key.** Neither OS lets a self-control app prevent its own uninstall (on iOS, the `.individual` Screen Time authorisation can be revoked with one toggle; on Android, Play policy forbids using accessibility to block uninstalling outside parental controls). So the deterrent is **social, not technical**.
- **Partner (1:1, can be mutual):**
  - Receives **unlock requests** (push notification → approve or deny, with an optional timer such as "15 min").
  - Receives **tamper alerts**: Screen Time authorisation revoked, app deleted (the device stops checking in for more than N hours), or a module weakened.
  - Receives **SOS** pings.
  - Sees only streaks, levels and states. **Never** sees which app or site, never browsing history, never screenshots.
- **Squad (3–8 friends):** shared streaks, a weekly check-in, group challenges and a light "who's struggling" signal (only if the person opts in).
- **Without a partner:** the app is still fully usable. Lockdown then uses lock periods only.

### D7. Privacy position — Proposed
- All blocking and usage data stays **on the device**. The backend stores only accounts, pairings, squads, unlock requests, check-in heartbeats and streak counts.
- No ad SDKs and no third-party analytics in v1.
- This is the main difference from Covenant Eyes and Ever Accountable, which take screenshots, and should be a headline of the marketing.

### D8. Backend — Proposed
**Supabase** (managed): Auth (Sign in with Apple + email magic link), Postgres with row-level security, Realtime, and Edge Functions for push (APNs) and the tamper watchdog cron.
- **Why not the homelab:** if NUC 1 goes down, partners cannot unlock anyone, which is unacceptable for a lockout app.
- The Postgres schema is portable, so a move to self-hosted Supabase is possible later.

### D9. Swiss gambling flow — Proposed (differentiator)
Inside the Gambling module:
- **(a) Guided Spielsperre:** explain the national casino self-exclusion (ESBK; it covers Swiss land-based and online casinos, Swisslos, Loterie Romande and Liechtenstein), link the official request path, and include a reminder flow. Ungoon never submits on the user's behalf.
- **(b) Device-level block** of *foreign* gambling domains and apps, which the national ban does not reach, set to Lockdown by default.
- **(c)** Links to the SOS-Spielsucht helplines.

### D10. Pricing — Proposed (decide before store launch)
Friends beta: free. Store: honest pricing as the counter-position to QUITTR's hard paywall, which users call "predatory".
- A **generous free tier**: all modules at Nudge, plus 1 partner.
- **Pro** around CHF 3–4 a month or CHF 25–30 a year: Lockdown periods, squads, AI coach.
- A free option for under-18s (as Fortify offers).

---

## 2. v1 scope (iOS)

| ID | Feature | Notes |
|---|---|---|
| F1 | Onboarding + Screen Time authorisation (`.individual`) | Explain *why* before Apple's system prompt; handle denial |
| F2 | Modules + FamilyActivityPicker per module | Tokens are opaque and **capped at about 50 per shield set** (UNVERIFIED) — warn the user near the limit |
| F3 | Levels Nudge / Commit / Lockdown | Shield extension + ShieldAction; the pause and cooldown live in the shield UI |
| F4 | Web blocking for Porn + Gambling | `webContent` adult filter + a shipped list of gambling domains (verify that `WebDomain` can be built from strings) |
| F5 | Schedules and allowances | DeviceActivity monitor extension |
| F6 | Partner pairing (invite link/code) | Supabase |
| F7 | Unlock requests | Push → approve → app removes the shield for a set time |
| F8 | Tamper alerts | Detect authorisation revocation on launch and in the monitor; heartbeat watchdog in an Edge Function cron |
| F9 | SOS / urge mode | 10-minute urge-surfing timer, the user's own "why" note, one-tap ping to the partner |
| F10 | Streaks | Kept per module; only counts are shared |

**Later:** Squads (v1.1), Spielsperre flow (v1.1), Android (v2), an AI coach on Claude Haiku that can never see browsing data (v2), and pricing/StoreKit (pre-launch).

## 3. Known platform risks
1. **Distribution-entitlement approval time.** This blocks TestFlight.
2. **Reliability of iOS Screen Time APIs.** Competitors report shields failing silently and tokens rotating; Opal's 2026 redesign broke rules. Build a self-check: on every launch, verify that the shields expected are actually applied.
3. **Revoking authorisation is trivial on iOS.** This is mitigated by tamper alerts (D6).
4. **Android (later):** Play's declarations for AccessibilityService and VpnService. For friends, sideload the APK first.

## 4. Open questions
- Final name, and a collision check before buying any domain.
- The precise heartbeat threshold for an "app deleted" alert, which trades false alarms against latency.
- Whether the partner may *see* the level of each module, or only the overall state.
