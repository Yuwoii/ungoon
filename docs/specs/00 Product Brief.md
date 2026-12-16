---
type: product-brief
status: decided
created: 2026-12-03
updated: 2026-12-15
project: Ungoon
working_name: Ungoon
tags: [ungoon, product, brief, source-of-truth]
---

# 00 Product Brief: Ungoon (working name)

> [!important] Single source of truth
> Every other Ungoon document follows this brief. If they disagree, **this brief wins** until it is changed here first.
> Decisions are marked **✅ Decided (date)** or **Proposed — owner to confirm**.

> [!info] Inputs
> Brainstorm session with Claude on 2026-12-03, plus a market and platform research pass on the same day (summarised in [[02 Competitor Analysis]]). The platform claims were fact-checked the same day in [[research/platform-facts]] (PF-01 … PF-31); the owner approved all 13 proposed edits from its §9 on 2026-12-03 and they are applied below (see the changelog at the bottom).

> [!abstract] Planning pack (navigation only, no decision changes)
> All follow this brief: [[03 Tech Architecture]] · [[04 PRD]] · [[05 User Flows]] · [[06 Wireframes]] · [[07 Improvement Round 1]] · [[09 Step 7 Safari blocker]] · [[10 Round 2 to release]] (roadmap to the first App Store release) · [[11 Squads]] (Squads v1.0 design) · [[research/platform-facts]] (fact check PF-01 … PF-42). Repo: `~/ungoon`.

---

## 1. Decisions

### D1. Name and identifiers — ✅ Decided 2026-12-03
**Loggout** is the product name (✅ owner, 2026-12-16). **Ungoon** stays the code name (repo, targets, bundle IDs). Use the token `{{APP}}` in user-facing copy, so a rename is a search-and-replace.

The bundle ID prefix **`ch.phish.ungoon` is final** (✅ 2026-12-03). Users never see it, so it stays even if the product is renamed. The Family Controls (Distribution) capability must be enabled on every App ID that uses Screen Time (PF-02; the entitlement itself was granted account-wide on 2026-12-03), so the identifiers are fixed and the app has **at most 4 extensions**:

| Target | Bundle ID |
|---|---|
| App | `ch.phish.ungoon` |
| ShieldConfiguration extension | `ch.phish.ungoon.ShieldConfiguration` |
| ShieldAction extension | `ch.phish.ungoon.ShieldAction` |
| DeviceActivityMonitor extension | `ch.phish.ungoon.DeviceActivityMonitor` |
| DeviceActivityReport extension | `ch.phish.ungoon.DeviceActivityReport` |
| App Group (shared by all five) | `group.ch.phish.ungoon` |

> [!note] App IDs since this table (status note 2026-12-13, no decision change)
> The table is out of date: since Step 7 (build 5) there is a fifth extension, the Safari content blocker `ch.phish.ungoon.SafariBlocker` (App Group only, no Family Controls; repo `apps/ios/project.screentime.yml`), so "at most 4 extensions" now means "at most 4 **Screen Time** extensions". A later App ID `ch.phish.ungoon.URLFilter` is planned for Apple's URL filter (lane U5 in [[10 Round 2 to release]], ships 1.1).

### D2. Audience and stage — ✅ Decided 2026-12-03
- **Now:** the owner and friends (closed beta, no money).
- **Soon:** a store product.
- **Design rule:** build friends-scale but store-ready. That means no shortcuts that block App Review: real privacy policy, no private APIs, a data-minimal backend.

### D3. Platforms and stack — ✅ Decided 2026-12-03
- **iOS first**, native **Swift 6 + SwiftUI**, set up the same way as Rootframe (XcodeGen, Swift Testing, Observation).
- **Android later**, native **Kotlin + Jetpack Compose**, built from the same spec.
- **Why not Flutter or React Native:** the blocking core (Screen Time shield and monitor extensions on iOS; UsageStats, overlay and VPN on Android) is native-only either way. A cross-platform layer would only share the settings UI and would add a bridge to maintain. AI keeps the two native apps in step.
- **Shared parts:** this brief, the PRD, an OpenAPI contract for the backend, and shared blocklist data (JSON).

### D4. Apple Developer account — ✅ Decided 2026-12-03 (account active)
The paid Apple Developer Program membership (99 USD a year) **exists since 2026-12-03**. The owner is the **Account Holder**.
- **Screen Time on a real device:** the Family Controls capability **requires a paid team** (verified 2026-12-03, PF-01; a free Personal Team cannot sign it). Development-signed device builds work immediately now that the account is paid.
- **TestFlight and the App Store:** need the **Family Controls (Distribution)** entitlement. ✅ **Approved 2026-12-03, account-wide:** the request was one "Request entitlement" button with no bundle-ID input, and Apple assigned it to the whole account within minutes (PF-02, PF-03). No per-ID requests and no 1–6 week wait.
- **Done:** the App Group and the **5 IDs** from D1 are registered, and the managed capability **"Family Controls (Distribution)"** is enabled on each of the 5 App IDs (app + ShieldConfiguration, ShieldAction, DeviceActivityMonitor, DeviceActivityReport). Checklist (now reference only): `~/ungoon/docs/APPLE-ACCOUNT-DAY.md`.
- The Simulator keeps using the Screen Time "fake" adapter, because Screen Time authorisation does not work in the Simulator (PF-01).

### D5. Strictness: per vice, chosen by the user — ✅ Decided 2026-12-03
Each **module** has its own targets, schedule and **level**:

| Level | Behaviour | Suggested default |
|---|---|---|
| **Nudge** | A pause screen, then "Open anyway" or "Close", plus a limit on opens per day. Evidence: one sec (PNAS 2023) found that having the dismiss *choice* mattered most; a reflective message alone did nothing. | Social |
| **Commit** | A cooldown that grows each time, a typed reason, and a daily allowance in minutes. The wait and the typed reason happen **in the app**, not on the shield (see F3). | Gaming |
| **Lockdown** | Hard shield. It unlocks **only** through partner approval (D6) or when a lock period the user set ends (1 day to 1 year, cannot be shortened). | Gambling, Porn |

Modules for v1: **Social, Gaming, Gambling, Porn**, plus **Custom** (anything the user picks).
Changing a module to a *weaker* level is itself subject to that module's current level: in Lockdown, weakening needs the partner's approval or a 24 h delay.

### D6. Partner and social layer — ✅ Decided 2026-12-03 (core feature)
- **The partner is the key.** Neither OS lets a self-control app prevent its own uninstall (on iOS, the `.individual` Screen Time authorisation can be revoked with one toggle; on Android, Play policy forbids using accessibility to block uninstalling outside parental controls). So the deterrent is **social, not technical**.
- **Never describe {{APP}} as tamper-proof or un-removable** on either platform (PF-04, PF-20). Certain system apps (Phone, Settings, Messages, the Safari app, Find My …) cannot be shielded; never promise to block them (PF-11).
- **Partner (1:1, can be mutual):**
  - Receives **unlock requests** (push notification → approve or deny, with an optional timer such as "15 min").
  - Receives **tamper alerts**: Screen Time authorisation revoked, app deleted (the device stops checking in for longer than the **heartbeat threshold**), or a module weakened.
  - **Heartbeat threshold — ✅ Decided 2026-12-05 (owner; replaces the 2026-12-03 choice of 24 / 36 / 48 / 72 h):** **fixed at 36 h** (a daily check-in plus 12 h grace), **not user-changeable**; the server rejects changes. The partner sees it as information ("You're alerted if there's no check-in for 36 h"), not as a setting. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: no silence alert before the user has turned on any blocking, and the phone reminds the user about 6 h before the alert.
  - **Partner-back request — ✅ Decided 2026-12-12 (owner):** once A is protected by B, B can ask "Ask {A} to be my partner too" with no second code; A accepts or declines, and on Accept the pairing is mutual (each direction keeps its own rules, alerts and unpairing). Detail: [[04 PRD]] PA-7.
  - **Partner-only path — ✅ Decided 2026-12-05 (owner):** someone who only supports a friend enters a code, signs in and confirms, and is never asked for Screen Time access.
  - Receives **"hard moment"** messages ("{name} is having a hard moment."; was "SOS" pings, renamed 2026-12-05).
  - **Sees each module's level — ✅ Decided 2026-12-03:** the partner sees the state **per module** (module kind, on/off, level, lock end, streaks), for example "Porn: Lockdown". This is the v1 behaviour, not a setting. An "overall state only" privacy option may come later; it is not part of v1. **Amended 2026-12-15 (owner left it to our recommendation, legal L2):** module kinds are shown to the partner only after the user gives a separate, explicit consent that can be withdrawn; without it the partner still gets alerts but sees only the overall state. **✅ Confirmed 2026-12-15 (owner):** asked before pairing and once more for each new kind of module, withdrawable with a switch in Settings (PRD PA-8, built in R2-13).
  - **Never** sees which app or site, never browsing history, never screenshots, never Custom module names.
- **Squad (3–8 friends):** shared streaks, a weekly check-in, group challenges and a light "who's struggling" signal (only if the person opts in).
  - **v1.0 scope — ✅ Decided 2026-12-13 (owner):** Squads ship in v1.0, before the first App Store release, free, with no separate age gate. Design: [[11 Squads]] (one squad per user, everyone's own kind-free overall streak, a weekly squad streak, a "**Weekly** check-in", an opt-in "rough week" signal, cheers, leave / remove / block / report). A squad has **no partner powers**: it never approves unlocks or weakening and never gets tamper alerts; the partner stays 1:1.
  - **Group challenges:** in the first update, not v1.0 (**Proposed — owner to confirm**; the one Squads question, asked when step R2-11 is next, [[11 Squads]] §14).
- **Without a partner:** the app is still fully usable. Lockdown then uses lock periods only.

### D7. Privacy position — ✅ Decided 2026-12-03
- All blocking and usage data stays **on the device**. The backend stores only accounts, pairings, squads, unlock requests, check-in heartbeats, module levels and states, and streak counts. For squads (v1.0, 2026-12-13) that means: squad memberships, Weekly check-ins (the mood only if the person opted in to share it), and kind-free overall streak counts for squad members; never a module kind in any squad data ([[11 Squads]] §5–§6).
- No ad SDKs and no third-party analytics in v1.
- The **private on-device journal** (why notes and their photos and videos, Commit reasons, urge answers) never reaches {{APP}}'s backend. Why photos and videos stay **only on this phone** and are left out of the iPhone / iCloud backup; "Delete account" also erases the journal on the phone, and Settings has a separate erase. App copy promises only "{{APP}} never uploads your notes, photos or videos". Screen Time picks, own sites, Custom names and why **text** are in the normal iPhone / iCloud backup (Apple's, not {{APP}}'s), so copy says they are **"never sent to {{APP}}"**, never that they "stay on this phone" (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**, Mac build-2 question 1, option c; applied 2026-12-06). (✅ Decided 2026-12-05 by the owner: why media stays on the device; backup and erase details **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**, [[07 Improvement Round 1#Step 6 — Photos and videos in your why]].)
- This is the main difference from Covenant Eyes and Ever Accountable, which take screenshots, and should be a headline of the marketing.

### D8. Backend — ✅ Decided 2026-12-03
**Supabase** (managed): Auth (Sign in with Apple + email magic link), Postgres with row-level security, Realtime, and Edge Functions for push (APNs) and the tamper watchdog cron.
- **Live builds (since build 6):** sign in with Apple only; email sign-in is hidden in the live build (owner, 2026-12-10, see the §2 callout).
- **Why not the homelab:** if NUC 1 goes down, partners cannot unlock anyone, which is unacceptable for a lockout app.
- The Postgres schema is portable, so a move to self-hosted Supabase is possible later.
- **Hosted project:** `ungoon` (ref `hwgtpnseprzbciujfzaw`, eu-west-1) created 2026-12-04; schema, Edge Functions and the watchdog cron are deployed (latest: build 8 backend, 2026-12-12). The local CLI stack is used only for tests.

### D9. Swiss gambling flow — ✅ Decided 2026-12-03 (differentiator)
Inside the Gambling module:
- **(a) Guided Spielsperre:** explain the Swiss casino self-exclusion and link the official request path, with a reminder flow. {{APP}} never submits on the user's behalf.
  - **Scope:** casinos in person and online, plus **online** lotteries and sports betting (Swisslos, Loterie Romande); Liechtenstein casinos since 7 Jan 2025 (PF-24, PF-25).
  - **Who:** the request goes to an **operator** (any casino or licensed online operator), not to the ESBK. A partner can only report concerns to an operator; the operator decides (PF-23).
  - **Duration:** a voluntary exclusion lasts indefinitely; it can be lifted after at least 3 months, and only with a recognised specialist involved (PF-26). The register is kept by the operators, is not public, and {{APP}} never checks a user's status (PF-27).
- **(b) Device-level block of gambling sites.** The full official ESBK/Gespa lists (4,102 + 1,041 ≈ 5,100 domains, counted 2026-12-05, PF-28) **cannot be applied on iOS v1**: plain-string domains only work in Apple's web content filter, which takes at most 50, and a content filter or DNS proxy is not available with `.individual` authorisation (PF-13, PF-14, PF-15).
  - **v1:** Apple's adult filter, plus a curated **list of 40 gambling domains**, plus up to **10 of the user's own sites**, plus the gambling category and the sites and apps the user picks (tokens). Default level: Lockdown. The 50-domain filter budget is split **40 + 10** ([[04 PRD]] WB-2 / WB-4). The 40 are ordered: **licensed Swiss online casinos** first, then **Swisslos / Loterie Romande** betting and lottery domains (each checked on the operator's own site before it ships), then the **largest foreign brands** on the ESBK / Gespa lists, because Swiss internet providers already block the foreign ones but never the legal Swiss ones. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)** (decision 2 = A; [[07 Improvement Round 1]] Step 4).
  - **Local VPN:** none. **Decided 2026-12-13 (owner):** no local VPN; Apple's URL filter comes in a later update (question 4.1 closed; facts in [[research/platform-facts]] PF-32).
  - **Post-v1:** a research spike on the iOS 26 URL filter with its own PIR server, which could take the full lists ([[04 PRD]] WB-6, PF-16). It needs a small separate server (a D8 hosting decision) and Apple's onboarding; a costed proposal comes only when that step is planned.
  - **Step 7 (build 5, built 2026-12-09; on TestFlight since build 5, seen on the phone in the build 7 test 2026-12-11/12):** the full ESBK + Gespa lists plus the licensed Swiss operators (gambling list v1: 4,817 domains) block in **Safari** through an on-device content blocker, with no server ([[09 Step 7 Safari blocker]]). Safari only; Screen Time keeps the 40 + 10 for every browser and app.
  - Note: the official lists cover only **unlicensed foreign** sites, so they miss licensed Swiss ones (PF-28).
- **(c) Help:** SOS Spielsucht **0800 040 080** (24 h, free, anonymous; German, French, and Liechtenstein), with links to sos-spielsucht.ch and sos-jeu.ch (PF-30). Since 2026-12-05 it is shown in Get help for **every** module (first in the Gambling context), next to Die Dargebotene Hand 143, Pro Juventute 147, SafeZone.ch and the emergency line "144 or 112" (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**; [[04 PRD]] SO-5).

### D10. Pricing — ✅ Decided 2026-12-13 for v1.0: free (later Pro: Proposed)
Friends beta: free. Store: honest pricing as the counter-position to QUITTR's hard paywall, which users call "predatory".
- **v1.0 — ✅ Decided 2026-12-13 (owner):** the whole app is **free**, Squads included. No StoreKit and no Pro gate in v1.0 ([[10 Round 2 to release]] R2-0; step R2-10 is not built).
- **Later Pro (Proposed — owner to confirm, after v1.0):** around CHF 3–4 a month or CHF 25–30 a year, with a generous free tier (all modules at Nudge, plus 1 partner). Candidates as first proposed: Lockdown periods, AI coach. A Pro may gate only **creating** squad extras (for example a second squad), never **joining** a squad.
- A free option for under-18s (as Fortify offers): moot while v1.0 is free. **Age:** Squads have no separate age gate (✅ owner 2026-12-13); the app's minimum age comes from Apple's age-rating questionnaire in step R2-9.

### D11. Visual identity — ✅ Decided 2026-12-06: "Hearth"
The look fixes the owner's TestFlight feedback #1 (block-screen icon barely visible), #2 (hard-to-read "Close"), #9 (red lock next to a grey lock) and #11 ("bland, like iOS Clock"). Detail: [[07 Improvement Round 1#Step 5 — New look]], [[06 Wireframes]] §2.2.
- **Direction — ✅ Decided 2026-12-06 (owner):** **A "Hearth"** from the [picture board](https://claude.ai/artifact/CaTtxMygRm4bmSoESehnFJ). Tone words: **warm, soft, unhurried** ("a kind friend's kitchen at night, so a slip never feels like a scolding"). Palette: Oat #FBF6F0 ground, Cocoa #2B2521 text, Stone #6E625A quiet text, **Sage #2F6B5E** accent (white on it), Mist #E3EEE9 tint, **Ember #A2442E for "Get help" only**. Type: SF Pro Rounded (the system font's rounded design). Icons: rounded strokes (SF Symbols). The plan note called direction A "Harbour" (deep teal and cream); the owner's pick is the board's Hearth, which replaces it. B "Night Watch" and C "Buddy" are not built (their block screens stay only as TestFlight comparison styles).
- **Levels = three dots filling up** (Nudge ●○○, Commit ●●○, Lockdown ●●●), one colour, no locks, no red (✅ owner 2026-12-06, from the board). This replaces the ring-arc "ring-mark family" of 2026-12-05. A lock period is shown as a date, never as a second lock.
- **Mark = an open ring with a dot** (a loop, let go). It is the block-screen icon (the same for every level), the app icon (Sage on Oat, with dark and tinted versions) and the privacy-blur mark; it is no longer a level symbol (✅ owner 2026-12-06 for the mark; its uses **Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn)**).
- **Red = fault only:** red means "not protected / error" (and Apple's own destructive buttons), never a level; **Lockdown is not red**. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)** (question 5.2). Ember is not used for faults.
- **No mascot** anywhere in v1: not on block screens, not in the modules, not on the Partner tab. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)** (question 5.3).
- **Block screen** **Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn)**: the board's light **Mist** surface with a **Sage** "Close" button (white text) and a Sage "Get help" label, the same for every level and module, in fixed colours. This replaces the prep default "solid dark brand surface"; if the light screen glares on the phone at night, the fallback is a dark Cocoa surface with the same Sage button.
- **App appearance** **Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn)**: the app follows the phone's light / dark setting; the dark set is derived from the board's urge screen (dark ground #1E1916, Cocoa #2B2521 cards, Oat text, light sage #8CC2B3); every text pair meets NFR-8 in light, dark and Increase Contrast. The urge guide is always dark.
- **Unchanged defaults (Proposed — owner to confirm):** no third-party UI libraries and no custom fonts (system SF, `.rounded` design); brand colour sparingly, for primary actions and status, with system controls and pickers left unstyled (HIG Branding, verified, accessed 2026-12-05).

---

## 2. v1 scope (iOS)

| ID | Feature | Notes |
|---|---|---|
| F1 | Onboarding + Screen Time authorisation (`.individual`) | **Home first** (✅ Decided 2026-12-05, owner): two intro pages, then Home; no module, Screen Time prompt or lock-period timer is forced. Screen Time is asked **just in time**, the first time the user protects something, with the *why* explained before Apple's system prompt; denial is handled. A short partner-only path for supporters (D6) |
| F2 | Modules + FamilyActivityPicker per module | Tokens are opaque and capped at **50 per type** (apps, categories, web domains; documented). Assume the cap is shared across stores until tested; warn the user near the limit (PF-07). Tokens are **perishable**: they can expire (iOS 26.5+), are hit by a known rotation bug, and are voided when authorisation is revoked → the app needs a "re-pick apps" flow (PF-09) |
| F3 | Levels Nudge / Commit / Lockdown | Shield extension + ShieldAction. The shield can show only an icon, a title, a subtitle, 2 buttons and ≤ 3 submenu items (since iOS 26.4; PF-12). Every block screen shows **"Close"** and **"Get help"**; "Get help" opens {{APP}} directly via `.openParentalControlsApp` (PF-10; minimum iOS **26.5**, no notification path). The **Nudge pause, the Commit wait and typed reason, and partner/unlock requests happen in the app**; "Get help" is also the way to open a Nudge or Commit target on purpose. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)** ([[07 Improvement Round 1]] Step 1) |
| F4 | Web blocking for Porn + Gambling | Strings work only in `webContent.blockedByFilter = .auto(≤ 50 domains, except: ≤ 50)`; `shield.webDomains` needs picker tokens (≤ 50) (PF-13). Adult filter ("catches most adult sites, not all") + the curated list of 40 gambling domains, Swiss legal sites first (D9b) + up to 10 own sites, on the "Web blocking" screen (M9). A blocked site shows Safari's own page, without "Get help". **Large list (Step 7, build 5):** about 46,000 porn and gambling sites (lists v1: gambling 4,817, porn 41,346) in **Safari only**, through an on-device Safari content blocker ([[09 Step 7 Safari blocker]], PF-41, PF-42); not in other browsers or inside other apps, so the 40 + 10 stay in Screen Time. Apple's URL filter is deferred to a later update (PF-16); no local VPN (owner decided 2026-12-13, PF-32). 40 + 10 and the order: **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)** |
| F5 | Schedules and allowances | **After the first App Store release (✅ owner 2026-12-13):** not in v1.0. v1.0 runs every module "Always" with the fixed Nudge and Commit defaults, and its copy promises no schedules ([[10 Round 2 to release]] R2-4). When built: DeviceActivity monitor extension. Callbacks can be dropped or arrive late (Apple-acknowledged FB13884981): reconcile on every foreground and never alert the partner on one missed event. The monitor extension has a memory limit of about 6 MB (field reports), so it stays minimal (PF-17, PF-18) |
| F6 | Partner pairing (invite link/code) | Supabase |
| F6b | Squads (3–8 friends; D6) | **v1.0 — ✅ Decided 2026-12-13 (owner)**, free, no separate age gate. Counts and states only (D7); invite codes like F6; group challenges in the first update. Design [[11 Squads]], stories [[04 PRD]] SQ-1 … SQ-16 |
| F7 | Unlock requests | Push → approve → app removes the shield for a set time |
| F8 | Tamper alerts | Detect authorisation revocation on launch and foreground via `requestAuthorization(for: .individual)` + a status read (the change publisher is unreliable; detection inside the monitor is unverified). The **server heartbeat is the primary tamper signal**: an Edge Function cron alerts the partner when a device is silent past the threshold (D6, **fixed 36 h**, not user-changeable) (PF-05, PF-06) |
| F9 | Get help / urge mode (was "SOS"; renamed 2026-12-05) | One "Get help" screen from every entry: 10-minute urge guide with a yes/no outcome (on device only), the user's own "why" note with optional photos and short videos (on this phone only; Step 6, 2026-12-05), one-tap message to the partner, Swiss helplines for every module |
| F10 | Streaks | Kept per module; only counts are shared |

> [!success] Owner decision 2026-12-09: clear block-screen wording (build 5, issue 11)
> - The second block-screen button says what happens, per level: Pause first "Open after 8 seconds", Commit "Give a reason to open", Lockdown "Ask partner to open" (paired) or "Open {{APP}}". "Close" stays. Its text is **white** (iOS draws it on a grey pill; Sage was unreadable on the device).
> - No "opens left" count on the block screen.
> - Commit: the reason is typed **during** the wait; it opens when the wait is over and the reason is written.
> - **Nudge is renamed "Pause first"** in all user-facing text (code name `nudge` unchanged). Commit and Lockdown keep their names. Every level shows a one-line description where it is picked or shown.
> - Full texts (EN + DE) in repo `docs/issues/11-clear-block-screen-wording.md`. F3, D5 and screens in 05/06 still say "Nudge" / "Get help" until the build 5 spec sweep.

> [!success] Owner decisions 2026-12-09: Safari website list (F4, Step 7, build 5)
> - **Porn list as sorted, no review by hand:** the list ships with the build's automatic sort: about 386 big sites confirmed and kept in the list (`confirmed-block.tsv`), about 930 unclear names held back (`allowlist.tsv`, 247 rows). Lists v1: gambling 4,817, porn 41,346 domains.
> - **Blocks all day:** the Safari list blocks all day for every enabled Porn or Gambling module (its list and own sites). Module schedules, open sessions and partner grants do not change it; the apps (Screen Time) still follow them.
> - **Partner told when a module comes back with Safari off:** if a module that wants the Safari list is turned on (again) while Safari's switch is off, the partner is told, as for a switch-off. A fault stays the user's only (unchanged).
> - Detail: [[09 Step 7 Safari blocker]] §13; repo `docs/decisions/ADR-0003-safari-blocker-adapter-seam.md`.

> [!success] Owner decisions 2026-12-10 (build 6, real partner connection)
> - **Safari rule file keeps the shared App Group** `group.ch.phish.ungoon` (Q7); revisit only if App Review asks. **No own "back on" push wording** for the Safari list: the generic `protection_restored` sentence stays (Q6). Detail: [[09 Step 7 Safari blocker]] §13.
> - **Build-4 screenshots dropped** (not taken).
> - **Backend deploys approved:** migrations `20261205000100` … `20261210000200` and all 7 Edge Functions went to the hosted project on 2026-12-10.
> - **Build 6 signs in with Apple only** (native, no secret key; email sign-in hidden in the live build). Apple token revocation on "Delete account" is an App Store blocker, not a TestFlight one ([[04 PRD]] PR-4).
> - **The owner bought `loggout.de`, `.com`, `.store` and `.info`.** The app name was decided on 2026-12-16: **Loggout** (§4).

> [!success] Owner decisions 2026-12-12 (build 7 two-phone test)
> Evidence: repo `docs/log/2026-12-11-build7-phone-test.md`. Detail in [[04 PRD]], [[05 User Flows]], [[06 Wireframes]], [[09 Step 7 Safari blocker]].
> - **Request limits (UR-4):** at most **6 requests in any rolling 24 h** across all modules (unchanged). The **10 min gap applies only to unlock (access) requests**, across all modules; weakening requests (changes within a module) have no 10-min gap.
> - **Safari switch is greyed out by iOS while a Screen Time web filter is on** (any enabled module with a web filter, e.g. Gambling at any level), seen on the phone 2026-12-12. The Safari list is therefore harder to switch off than [[09 Step 7 Safari blocker]] assumed; the partner alert stays for the case when no filter is on.
> - **Safari extension setup right away (WB-7):** turning on a module that needs the Safari list opens the extension setup at once; the Safari list section gets an "Open Safari extension settings" button.
> - **Requests list (UR-7, screen P9):** "Requests" in the Partner tab with a tab badge: incoming unlock, weakening and partner-back requests to answer, and my own open requests with their status.
> - **Partner-back request (PA-7):** the partner can ask "Ask {A} to be my partner too"; Accept makes the pairing mutual (D6).
> - **Build 8 fixes** (code was wrong, specs mostly right): module states upload on change and right after pairing (the partner page was empty); adding apps no longer alerts as "weakened"; the waiting screen refreshes on the result push; the block screen's second button label is readable in light mode; Settings › Account sign-in continues to "Invite a partner"; P3 shows a real error instead of always "offline"; the P8-Lockdown text as drawn.

> [!success] Owner decisions 2026-12-13 (Round 2)
> Plan: [[10 Round 2 to release]] (R2-0). Design: [[11 Squads]].
> - **Squads move into v1.0**, before the first App Store release (F6b, D6). This replaces "Squads (v1.1)".
> - **v1.0 is free**, Squads included; no Pro gate (D10).
> - **F5 schedules and allowances come after release** (F5).
> - **No separate Squad age gate.** Squads follow the app's own minimum age, which is set with Apple's age-rating questionnaire in step R2-9 (that is an R2-9 task, not an owner question).
> - **Apple's URL filter ships as 1.1** (lane U in [[10 Round 2 to release]]), never on the v1.0 path.

**Later:** Spielsperre flow (v1.1), Apple URL filter (1.1, [[08 Step 7 URL filter]], Apple lane started in parallel, see [[10 Round 2 to release]] lane U), F5 schedules and allowances (after release), Android (v2), an AI coach on Claude Haiku that can never see browsing data (v2), a later Pro / StoreKit (after v1.0, D10), and a possible "overall state only" partner privacy option (D6).

## 3. Known platform risks
1. ~~**Distribution-entitlement approval time.**~~ **Resolved 2026-12-03:** approved within minutes, account-wide (PF-02, PF-03). The capability is now enabled on all 5 App IDs and the App Group is registered.
2. **Reliability of iOS Screen Time APIs.** Competitors report shields failing silently and tokens rotating; Opal's 2026 redesign broke rules. DeviceActivity callbacks can be dropped or late (Apple-acknowledged FB13884981), and the monitor extension has a memory limit of about 6 MB (field reports). Build a self-check: on every launch and foreground, verify that the shields expected are actually applied, and never alert the partner on one missed event (PF-17, PF-18).
3. **Revoking authorisation is trivial on iOS.** This is mitigated by tamper alerts (D6).
4. **Android (later):** Play's declarations for AccessibilityService and VpnService. VpnService apps must register as an **Organization** (D-U-N-S), and a local DNS filter is a review grey area, so it is **not in Android v1**. The lowest-risk path is UsageStats + overlay (PF-21, PF-22). For friends, sideload the APK first.
5. **Licence of the ESBK/Gespa lists** is inferred from URG Art. 5, not granted. Attribute the source and list dates, and confirm by email before shipping them (PF-29).

## 4. Open questions
- ~~Final name~~ ✅ **Loggout** (owner, 2026-12-16). The owner knows about the similar app below and keeps the name ("LogOut is different"). Trademark register check still open. **Similar app found 2026-12-16:** "LogOut – Screen Time Blocker" (App Store id 6766398365, seller Jack Grant, released 2026-07-19, live in CH and DE) does the same job under almost the same name. No exact "Loggout" app found in the US, DE and CH App Store search; trademark registers (IGE, DPMA, EUIPO) not checked.
- ~~Pricing (D10), before store launch.~~ **Resolved for v1.0 2026-12-13:** free, Squads included (D10). A later Pro stays Proposed.
- App Store privacy label: declare **Health / Sensitive info** for the module kinds? (asked 2026-12-10; decide before the App Store submission.)
- ~~Visual direction (D11; owner question 5.1).~~ **Resolved 2026-12-06:** "Hearth" (D11).

Resolved on 2026-12-03: the heartbeat threshold (36 h default, D6) and whether the partner sees each module's level (yes, per module, D6). Changed on 2026-12-05: the threshold is **fixed at 36 h** with no setting; the partner sees it as information (D6).

---

## Changelog

- **2026-12-13 (night, Round 2 spec pass K0):** owner decisions of 2026-12-13 recorded: Squads in v1.0 (new F6b row, D6 sub-bullets, D7 shared-data list), v1.0 free (D10 decided for v1.0), F5 after release, no separate Squad age gate (D10 age line), URL filter as 1.1 (lane U). "Later" line rewritten (Spielsperre stays v1.1). D1 note on the SafariBlocker and future URLFilter App IDs (status only). New owner-decision callout under §2. **✅ Decided 2026-12-13 (owner)**; group challenges in the first update stay **Proposed — owner to confirm**.

- **2026-12-13 (docs cleanup):** status lines brought up to date (D4 IDs registered, D8 hosted project live, Step 7 on TestFlight, risk 1, PF range, open questions); no decision changed.
- **2026-12-12 (build 7 two-phone test):** owner decisions callout under §2: UR-4 10-min gap for unlock requests only (6 per rolling 24 h unchanged), Safari switch greyed out while a web filter is on (spec 09 corrected), Safari setup prompt when a module is turned on (WB-7), Requests list (UR-7, P9), partner-back request (PA-7, D6), build 8 fixes. **✅ Decided 2026-12-12 (owner)**.
- **2026-12-10 (Improvement Round 1, Step 2D, build 6):** real partner connection built on the NUC and its backend deployed (Mac build, TestFlight and two-phone test pending; [[07 Improvement Round 1#Step 2D — Conditional: real partner connection]]). Owner decisions callout under F4/§2: shared App Group kept (Q7), no own restore push wording (Q6), build-4 screenshots dropped, backend deploys approved, Sign in with Apple only for build 6, `loggout.*` domains bought with the name still open (§4).
- **2026-12-09 (Step 7, build 5):** F4 and D9(b) name the Safari content blocker (about 46,000 sites, Safari only; URL filter deferred). Owner decisions callout under F4 (porn list as sorted, Safari list all day, partner told when a module comes back with Safari off). Block-screen wording callout (issue 11) added the same day.
- **2026-12-06 (Improvement Round 1, Step 5):** **D11 closed: ✅ the owner picked "Hearth"** (direction A on the picture board; replaces the plan's name "Harbour"). Levels become three dots filling up; the mark is an open ring with a dot; Ember only for "Get help". **Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn)**: light Mist block screen with a Sage "Close", one mark for every level, a dark app set, the urge guide always dark, the app icon Sage on Oat. D7: copy for picks, own sites and Custom names says "never sent to {{APP}}" (backup accepted, option c). Source: [[07 Improvement Round 1#Step 5 — New look]].

- **2026-12-05 (Improvement Round 1, Step 5 prep):** new **D11 Visual identity**. The direction (A / B / C / mix) and the tone words stay **open** (question 5.1). **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: red only for faults, Lockdown not red, one ring-mark family for the level symbols (question 5.2 = yes) and no mascot anywhere (question 5.3 = nowhere). The step's defaults (app follows light / dark, solid dark block screen, teal ring icon kept, no third-party UI libraries or custom fonts) are recorded as Proposed. Source: [[07 Improvement Round 1#Step 5 — New look]].

- **2026-12-05 (Improvement Round 1, Step 6):** F9 and D7: the why note can hold photos and short videos (6 for the general why, 3 per module, videos ≤ 60 s), picked with Apple's photo picker, stored only on this phone, never on a block screen; they are left out of the backup (decision 1 = a); "Delete account" also erases the private on-device journal and Settings gets "Erase notes and photos on this phone" (decision 2 = yes to both). **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**.

- **2026-12-05 (Improvement Round 1, Step 4, VPN-independent parts):** D9(b) and F4: the curated list is **40 domains** (not "top-50"), ordered licensed Swiss online casinos → Swisslos / Loterie Romande (each checked on the operator's site) → largest ESBK / Gespa foreign brands, plus **10 own sites**; the official lists are ≈ 5,100 domains (was "~4,800"; counted 2026-12-05); large lists → post-v1 URL filter (PF-16, PRD WB-6). **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: decision 2 = (A) and the 40 + 10 split. **Not decided:** the local VPN (owner question 4.1, PF-32) and the developer account's entity type. Source: [[07 Improvement Round 1#Step 4 — Website blocking]].

- **2026-12-05 (Improvement Round 1, Step 3):** F9 renamed "Get help / urge mode"; the word "SOS" leaves the UI (✅ Decided 2026-12-05, owner: one consistent Get help); D6 partner pings renamed "hard moment" messages (payload unchanged); D9(c) helplines shown for every module with 143, 147, SafeZone.ch and "144 or 112"; urge check-out is a yes/no outcome instead of a 1–5 score. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)** for the yes/no outcome and the helpline list. Source: [[07 Improvement Round 1#Step 3 — One Get help everywhere]].
- **2026-12-05 (Improvement Round 1, Step 2):** Home first + partner-only path (F1, D6) and the check-in **fixed at 36 h**, not user-changeable, shown to the partner as information (D6, F8, §4): ✅ Decided 2026-12-05 by the owner. Straight to Home after the intro (no extra question), real partner connection later (Step 2D), no silence alert before any blocking is on, and an on-phone reminder about 6 h before the alert: **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**.
- **2026-12-05 (Improvement Round 1, Step 1):** F3 and the Commit row updated: block screens show "Close" + "Get help", which opens the app directly; pause, wait, reason and requests happen in the app; minimum iOS 26.5; English + German for the friends beta. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**.
- **2026-12-03 (third pass):** D4 + §3 risk 1 + D1 wording: the Family Controls (Distribution) entitlement was approved within minutes at **account level** (one button, no bundle-ID input), so the 5 per-ID requests and the 1–6 week wait are superseded; remaining step = enable the capability on the 5 App IDs and refresh profiles (PF-02, PF-03 observed 2026-12-03).
- **2026-12-03 (second pass):** applied all 13 edits from [[research/platform-facts]] §9, approved by the owner: D4 (paid team required, Account Holder, 5 requests, 1–6 weeks), D1 (5 bundle IDs, ≤ 4 extensions), F2 (50 tokens per type, perishable tokens), F3 + D5 (shield limits, typed reason and requests in the app), F4 (string domains only in the web filter), D9(a) scope and process, D9(b) top-50 list instead of the full list on iOS v1, D9(c) helpline number, F8 (heartbeat is the primary tamper signal), F5 + risk 2 (unreliable callbacks, ~6 MB monitor), risk 4 (Android VpnService needs an Organization account), new risk 5 (list licence), D6 (never "tamper-proof", unshieldable system apps). Owner decisions: D1 prefix `ch.phish.ungoon` final; D4 account active; D6 partner sees per-module levels (no setting in v1) and heartbeat default 36 h (24/36/48/72 h); D7, D8 (Supabase; hosted project still needs a separate OK) and D9 decided; D10 stays Proposed. Open questions on the threshold and partner visibility closed.
- **2026-12-03 (first pass):** brief written from the brainstorm and research pass.
