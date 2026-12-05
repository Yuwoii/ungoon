---
type: user-flows
status: draft
created: 2026-12-03
updated: 2026-12-05
project: Ungoon
app_name_token: "{{APP}}"
working_name: Ungoon
aliases: ["User Flows", "Ungoon User Flows"]
tags: [ungoon, ux, user-flows, ios, v1]
---

# 05 User Flows: {{APP}} v1 (iPhone)

> [!important] Scope and authority
> - Follows [[00 Product Brief]] (the single source of truth) and turns the stories of [[04 PRD]] into end-to-end flows. Where this note and the PRD disagree, the **PRD's value is used**; where the PRD and the brief disagree, **the brief wins**.
> - Every story ID (ON-1 … NFR-13) is the PRD's. Every **screen ID** (O*, M*, S*, P*, X*, T*) is defined **once**, in [[#1. Canonical screen inventory]] below, and [[06 Wireframes]] uses the same IDs and state names.
> - Numbers copied from the PRD keep its status: most are **Proposed — owner to confirm** (pause 8 s, cooldown 30 s doubling to 15 min, open cap 10, allowance 30 min, request limits). The heartbeat threshold **36 h** with allowed values 24 / 36 / 48 / 72 h is **✅ Decided 2026-12-03** (brief D6), and so is per-module partner visibility. Rules this note adds on top of the PRD are marked **⚙ Flow proposal** and listed in [[#13. Open questions]].
> - Technical mechanisms (App Group layout, named `ManagedSettingsStore`s, Edge Function names, monotonic clock) belong to [[03 Tech Architecture]]; this note only names the actor that does each step.

> [!warning] Apple Developer account active since 2026-12-03 (brief D4)
> In the Simulator, every step whose actor is **Shield ext**, **Action ext** or **Monitor ext**, and every step that touches FamilyControls / ManagedSettings / DeviceActivity, runs **only** against `FakeScreenTimeAdapter` (NFR-6). The real adapter compiles only with the build flag `UNGOON_FAMILY_CONTROLS` (device builds). Behaviour marked **UNVERIFIED** must be confirmed on a real device, which is possible now that the paid team exists (brief D4).
> Bundle IDs in this note use the final prefix `ch.phish.ungoon` (NFR-13; brief D1, ✅ 2026-12-03).

> [!important] Improvement Round 1, Step 1 applied (2026-12-05): shield → app flow
> Source: [[07 Improvement Round 1#Step 1 — Shield → app flow works]] and [[research/round1/shield-flow]]. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**:
> - **Minimum iOS 26.5.** The block screen opens {{APP}} directly (G2); the notification hand-off (S5, G5, `O7-ShieldHandoff`) is not used. It returns only as "slice F" if a tester cannot update or if `.openParentalControlsApp` fails under individual authorization.
> - **"Get help" stays the one secondary button** on every block screen (S1–S3), and it is also the way to open a Nudge or Commit target on purpose: Get help → X1 → S10 (Nudge pause) or S6 (Commit wait + reason).
> - **The Commit wait runs in {{APP}}** and counts only while {{APP}} is in front; away for more than 10 min restarts the step (LV-4).
> - **English + German** for the friends beta (NFR-9).
>
> Also changed in this step: S7 is merged into **X1 · Get help** (states `X1-Shield-*`); the Nudge pause is the new screen **S10**; the on-shield two-tap pause (S1-Waiting / S1-Ready, S2-Cooling / S2-Ready) is **parked (Step 1b)**; FL-03's why excerpt on the block screen is **closed** (the why is one tap away in X1).

**Related:** [[00 Product Brief]] · [[02 Competitor Analysis]] · [[03 Tech Architecture]] · [[04 PRD]] · [[06 Wireframes]] · [[07 Improvement Round 1]]

---

## 0. Ground rules every flow obeys

| # | Rule | Source |
|---|---|---|
| G1 | **Privacy.** Nothing that leaves the device names an app, site, domain, category or token. Outbound data is only counts, levels, states, module kind (`social · gaming · gambling · porn · custom` + slot 1–3), enum codes and timestamps. Typed reasons, "why" notes, Custom labels, urge ratings and custom domains never leave the phone. | Brief D7; PR-1, PR-2, PR-5 |
| G2 | **The block screen opens {{APP}} directly** (PF-10). Minimum iOS is **26.5** (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**; [[03 Tech Architecture]] §4.5), so there is one path. `ShieldActionDelegate` answers `.none` (stay), `.close` (close the target), `.defer` (ask the configuration extension for a fresh shield) and `.openParentalControlsApp`. On every block screen the secondary button **"Get help"** first writes a **hand-off record** to the App Group, synchronously (unique `id`, module slot or none, the opaque target token for on-device use only, timestamp), then answers `.openParentalControlsApp`; {{APP}} opens on **X1 · Get help** for that record. **Every hand-off record has a unique id; the app routes by id, never by slot**, so the same module twice presents twice. Records older than 10 min are ignored. A token that matches no module still hands off with no slot (→ `X1-Shield-Generic`, PF-09). The token never enters the snapshot or any outbound payload (G1). Whether `.openParentalControlsApp` works under **individual** authorization is **UNVERIFIED** until the Step 1 device check (one sec ships it, release notes v5.2.6, accessed 2026-12-05); if it fails, the notification path (slice F, S5) becomes mandatory. | Brief §2 F3; PF-10; LV-5, UR-1, SO-1; Step 1 |
| G3 | **The shield is a static template** (icon, title, subtitle, a primary and an optional secondary button; colours; since **iOS 26.4** the secondary button can open a submenu of **up to 3 items**, PF-12 — corrected 2026-12-05: 26.4, not iOS 27). No live countdown, no text field, no third top-level button (**verified**, PF-12; PRD Q8 answered). {{APP}} uses **no submenu**: S1–S3 always show primary **"Close"** and secondary **"Get help"** (one constant, `ShieldCopy.getHelp`; the Action ext answers `.close` to any submenu case). Pauses and waits happen **in the app** (S10, S6). The subtitle may show app-written state read from the App Group (`shield.subtitleState.<slot>`, e.g. "No opens left today"); shield text can stay stale until iOS asks the Shield ext again (**UNVERIFIED**, forum 716340 / 766643), so numbers the user relies on live in X1. A multi-step on-shield pause using `.defer` is **parked (Step 1b)**. | PF-12; Step 1 |
| G4 | **Extensions do no network I/O** until verified (PRD Q7, NFR-1). Anything that must reach the backend is done by the **app** (on launch, foreground, `BGAppRefreshTask`, notification action) from a queue in the App Group. | NFR-1, UR-1, TA-1, TA-2 |
| G5 | ~~Hand-off below iOS 26.5 needs notification permission.~~ **Not used on 26.5+** (minimum iOS 26.5, G2): no block screen depends on notification permission. Kept only for slice F (if 26.0–26.4 support or a notification fallback is ever needed): the notification then carries **only the hand-off id**, and the Action ext waits for `add()` to finish before calling its completion handler. Partner-facing pushes still need the partner's permission (ON-7). | Step 1; ON-7 |
| G6 | **Strengthening is immediate; weakening is gated by the module's current level** (Nudge pause, Commit cooldown + reason, Lockdown partner or 24 h; no weakening during an active lock period). | Brief D5; LV-9, LV-10, LV-11 |
| G7 | **No auto-approve.** Silence from the partner or the backend never lifts a shield. | UR-5 |
| G8 | **Offline first.** Shields, levels, cooldowns, allowances, lock periods, SOS timer and streaks work with no network; outbound events queue with their original timestamps. Only partner features fail, with a clear message. | NFR-2, NFR-4 |
| G9 | **Time is judged by a monotonic reference** (last trusted server time if signed in, else the largest wall-clock time seen) for lock periods, cooldown resets, 24 h delays and daily resets. | LV-8, SC-6 |
| G10 | **Pushes are discreet:** display name, event type, module kind at most ("Gaming", never an app name); "a module" when *Discreet notifications* is on. Push content is never trusted on its own; the app re-reads the backend before acting. | PR-5, UR-3 |
| G11 | **Re-shield timers.** An open (Nudge session, Commit open or 5-min extension, later a partner-approved unlock) lifts the block, and the block comes back by itself. Mechanism: when the app lifts, it starts a **one-off, non-repeating `DeviceActivitySchedule`** named `ungoon.reshield.<slot>` that **starts when the open ends** and is at least **15 min** long (DeviceActivity rejects short intervals with `intervalTooShort`, verified API; the 15-min figure is **UNVERIFIED**, forum 783153, accessed 2026-12-05). The Monitor ext's `intervalDidStart` for `ungoon.reshield.*` re-applies the slot through `ShieldApplier`, clears `shield.session.<slot>` and records a heartbeat. The app's self-check on **every foreground** (FL-10) re-applies any expired session as the safety net. **PF-18 reliability risk:** if the Monitor ext misses, an open stays open until the next {{APP}} foreground (Step 1 device check 4 measures the delay). | UR-3, LV-2; PF-18; Step 1 |

**Actors used in the step tables**

| Actor | Meaning |
|---|---|
| **User** | P1/P3 in [[04 PRD]] §3 (the person being protected) |
| **Partner** | P2: the paired friend, on their own phone running {{APP}} |
| **App** | The {{APP}} app target (SwiftUI) via `ScreenTimeAdapter` |
| **Core** | `UngoonCore` rules (pure Swift, runs inside the app and the extensions) |
| **iOS** | System UI or framework behaviour (system prompts, `FamilyActivityPicker`, notification delivery) |
| **Shield ext** | `ShieldConfigurationDataSource` extension, `ch.phish.ungoon.ShieldConfiguration` |
| **Action ext** | `ShieldActionDelegate` extension, `ch.phish.ungoon.ShieldAction` |
| **Monitor ext** | `DeviceActivityMonitor` extension, `ch.phish.ungoon.DeviceActivityMonitor` |
| **Backend** | Supabase: Auth, Postgres + RLS, Realtime, Edge Functions incl. APNs push and the watchdog cron (brief D8) |

---

## 1. Canonical screen inventory

> [!info] One inventory for flows and wireframes
> These IDs and state names are **canonical**. [[06 Wireframes]] draws exactly these screens and states; new screens are added here first. `[system]` marks Apple UI that {{APP}} cannot style. Prefixes: **O** onboarding · **M** modules · **S** shields and unlocks · **P** partner · **X** SOS · **T** settings.

### O · Onboarding

| ID | Screen | Purpose | States |
|---|---|---|---|
| O1 | Why-first explainer | 3 pages before any Apple prompt: what Screen Time access does, that picks never leave the phone, that access can be switched off and a partner would be told (ON-1) | `O1-Page1` what it does · `O1-Page2` privacy · `O1-Page3` honesty + "Continue" |
| O2 | Screen Time request | Hosts Apple's `.individual` authorisation prompt and its result (ON-2) | `O2-Requesting` (system prompt up) · `O2-Error` (request threw; plain-language reason + "Try again") · `O2-Fake` (Simulator only: approve / deny switch, NFR-6) |
| — | Apple authorisation prompt `[system]` | Face ID / passcode confirmation | — |
| O3 | Screen Time is off | Explains that shields cannot work; "Try again" / "Continue without blocking" (ON-3) | `O3-Denied` · `O3-Resume` (access detected as approved on foreground; "Resume setup") |
| O4 | First module setup | Toggle Social / Gaming / Gambling / Porn / Custom with brief-default levels (ON-6) | `O4-Default` · `O4-NeedsLockPeriod` (Lockdown chosen with no partner) · `O4-NoAccess` (every module "Needs Screen Time access", levels disabled) |
| O5 | Your why (optional) | First "why" note, skippable (SO-3) | `O5-Empty` · `O5-Filled` |
| O6 | Applying protection | Applies shields, runs the first self-check, shows the result (ON-6, TA-5) | `O6-Applying` · `O6-Protected` · `O6-Partial` (some modules "Not protected", fix steps) |
| O7 | Notification pre-prompt | One-line reason shown once before the system notification prompt (ON-7) | `O7-Pairing` · `O7-Partner` (became someone's partner) · `O7-Allowance` · ~~`O7-ShieldHandoff`~~ (dropped 2026-12-05: only needed below iOS 26.5, slice F; Q2) |
| — | Notification permission prompt `[system]` | — | — |

### M · Modules

| ID | Screen | Purpose | States |
|---|---|---|---|
| M1 | Home | Module list with level, streak and protection state; SOS button always visible (SO-1); partner card | `M1-Empty` (no module on) · `M1-Protected` · `M1-Repaired` (banner "Protection repaired") · `M1-NotProtected` (module(s) failed re-apply) · `M1-NeedsRepick` (MO-7) · `M1-NoAccess` (Screen Time off; links to T6) · `M1-UnpairedCard` (one-time card for whoever did not unpair: "{name} unpaired from you on {date, time}. You no longer see their modules or alerts." + "Got it"; PA-5) |
| M2 | Module detail | Targets summary (counts + Apple `Label(token)`), level, schedule, allowance / open cap, lock period, web filter, streak; Custom label edit (MO-4) | `M2-Empty` (no targets) · `M2-Loaded` · `M2-Error` (needs re-picking or not protected) · `M2-Locked` (active lock period; weakening controls disabled with end date) · `M2-PendingChange` (a 24 h weakening is waiting) · `M2-RequestSent` (an "Ask partner" request is open: View · Withdraw request; ✅ Decided 2026-12-04) · `M2-Off` (module disabled, streak frozen) |
| M3 | Target picker | Hosts `FamilyActivityPicker` `[system]` for one module; shows counts and the cap (MO-2, MO-3) | `M3-Picking` · `M3-NearCap` (≥ 40 tokens; suggest categories) · `M3-OverCap` (> 50; save blocked, "remove N") · `M3-Saved` |
| M4 | Level picker | Nudge / Commit / Lockdown, one sentence each (LV-1) | `M4-Default` · `M4-NeedsLockPeriod` (Lockdown, no partner, LV-12) · `M4-Weakening` (a lower level picked; continues to M7) |
| M5 | Schedule and limits | Always / up to 4 windows (SC-1, SC-2); allowance for Commit (SC-3); open cap and pause for Nudge (LV-2, LV-3) | `M5-Always` · `M5-Windows` · `M5-Allowance` · `M5-OpenCap` · `M5-Invalid` (bad window, > 4 windows) |
| M6 | Lock period | Choose 1 d / 7 d / 30 d / 90 d / 1 y / custom date (LV-8) | `M6-Choose` · `M6-Active` (extend only; no shorten / pause / end control) · `M6-Ended` (period over; module stays Lockdown) |
| M7 | Weakening gate | The gate a weakening must pass, by current level (LV-10, LV-11) | `M7-Nudge` (pause + confirm) · `M7-Commit` (cooldown + typed reason) · `M7-LockdownChoice` ("Ask partner" / "Wait 24 h") · `M7-LockActive` (no weakening until the date) · `M7-Sent` (waiting for partner) · `M7-Denied` · `M7-Expired` |
| M8 | Pending change | Countdown for a 24 h weakening, with "Cancel" (LV-11) | `M8-Waiting` · `M8-Applied` · `M8-Cancelled` · `M8-Replaced` (a newer change restarted the 24 h) |
| M9 | Web blocking | Adult filter (Porn), shipped gambling list version + date, custom domains (WB-1…WB-5) | `M9-Default` · `M9-ListCapped` ("Top N gambling sites blocked") · `M9-InvalidDomain` · `M9-NoAccess` |
| M10 | Streak history | 90-day calendar: clean / assisted / broken / off days, unlock counts and own reasons (ST-6, UR-6) | `M10-Empty` · `M10-Loaded` |

### S · Shields and unlocks

| ID | Screen | Purpose | States |
|---|---|---|---|
| S1 | Nudge shield (Shield ext) | Block screen for a Nudge target: "Close" or "Get help". Opening on purpose goes Get help → X1-Shield-Nudge → S10 (LV-2, LV-3) | `S1-Default` (title "{Module}: pause first"; Close · Get help; was `S1-Pause`) · `S1-CapReached` (subtitle "No opens left today"; Close · Get help) · *parked (Step 1b):* `S1-Waiting`, `S1-Ready` |
| S2 | Commit shield (Shield ext) | Block screen for a Commit target; the wait and the reason happen in the app (S6) (LV-4…LV-6) | `S2-Default` (title "{Module}: wait, then say why", never "Pause"; Close · Get help; was `S2-Start`) · `S2-AllowanceUsed` (subtitle "Today's minutes are used") · *parked (Step 1b):* `S2-Cooling`, `S2-Ready` |
| S3 | Lockdown shield (Shield ext) | Hard block screen: no open button (LV-7) | `S3-Locked` (title "{Module} is locked"; Close · Get help) · `S3-LockedUntil` (subtitle "Locked until 3 Mar, 14:00") · `S3-RequestPending` (subtitle "Request sent at 14:02"; once S8 exists, Step 2D) · ~~`S3-NoNotifications`~~ (dropped 2026-12-05: minimum iOS 26.5) |
| S4 | Web block | Blocked site in Safari / web views (WB-1, WB-2, WB-4) | `S4-Filter` (Apple's adult-filter page `[system]`, not stylable) · `S4-Domain` (a site **picked with `FamilyActivityPicker`**, i.e. a `WebDomainToken` in `shield.webDomains`; uses the S1–S3 template of its module's level). Shipped-list and custom domains are strings, which work only in `webContent.blockedByFilter`, so they always show **`S4-Filter`**, Apple's block page, never a template (PF-13) |
| S5 | Hand-off notification | **Not used** (minimum iOS 26.5, G2, G5). ID reserved for slice F: a notification hand-off for iOS 26.0–26.4, or the fallback if `.openParentalControlsApp` fails under individual authorization. It would carry only the hand-off id | — (old `S5-Pause` · `S5-Reason` · `S5-Help` · `S5-Stale` retired; the 10-min stale rule now lives in G2) |
| S6 | Commit wait + reason (in the app) | Reached from `X1-Shield-Commit`: runs the cooldown step in the app, then takes a typed reason of ≥ 15 characters; lifts the block on submit (LV-4, LV-5, LV-6) | `S6-Cooling` (live countdown and "Ready at 14:03"; counts only while {{APP}} is in front; LV-4 leave-and-return rule unchanged) · `S6-Entry` · `S6-TooShort` · `S6-Done` ("Open for 10 min") · `S6-AllowanceUsed` (same chain, grants a 5-min extension, LV-6) · ~~`S6-Expired`~~ (dropped 2026-12-05: the app owns the timer) |
| S7 | ~~Shield help~~ → **merged into X1 · Get help** (2026-12-05) | Redirect only; never re-specified. `S7-Paired` → `X1-Shield-Lockdown-Paired` · `S7-Solo` → `X1-Shield-Lockdown-Solo` · `S7-LockActive` → `X1-Shield-LockActive` | — |
| S8 | Unlock request | Pick 5 / 15 / 30 / 60 min (default 15) and an optional preset reason; send (UR-1, UR-4) | `S8-Compose` · `S8-Sending` · `S8-LimitReached` (6 in a rolling 24 h or 10-min gap; shows the next allowed time) · `S8-Offline` (cannot send; offers SOS) · `S8-Error` |
| S9 | Unlock status | Lifecycle of the latest request (UR-2…UR-5) | `S9-Waiting` · `S9-Approved` (applying) · `S9-Active` ("Gaming open until 14:17") · `S9-Ended` ("Gaming is shielded again") · `S9-Denied` · `S9-NoAnswer` (expired after 30 min) · `S9-ApprovalStale` (approved but not applied within 10 min) |
| S10 | Nudge pause (in the app) | Reached from `X1-Shield-Nudge`: a short breathing pause, then the user may open the target for 10 min (LV-2, LV-3) | `S10-Breathing` (8 s, breathing guide; "Open" disabled) · `S10-Ready` ("Open for 10 min · N opens left today") · `S10-Done` ("Open Social from your Home Screen. It stays open until 14:13.") |

### P · Partner

| ID | Screen | Purpose | States |
|---|---|---|---|
| P1 | Partner hub | "My partner" and "I'm partner for" (PA-3, PA-4, PA-6) | `P1-NoPartner` · `P1-InvitePending` · `P1-Paired` · `P1-Mutual` · `P1-NotificationsOff` (persistent warning, ON-7) |
| P2 | Sign in | Account creation at first pairing step: Apple or email magic link, then display name (ON-5) | `P2-Choose` · `P2-EmailSent` · `P2-LinkExpired` · `P2-DisplayName` (1–30 chars) · `P2-Error` |
| — | Sign in with Apple sheet `[system]` | — | — |
| P3 | Invite | 8-character code + universal link, 24 h, single use; share sheet (PA-1) | `P3-Creating` · `P3-Ready` (code, link, expiry) · `P3-Expired` · `P3-Offline` |
| P4 | Accept invite | Enter a code or open a link; confirm the inviter's display name (PA-2) | `P4-Entry` · `P4-Confirm` · `P4-Error` (one generic message for expired / used / unknown) · `P4-RateLimited` · `P4-Self` · `P4-AlreadyPaired` (inviter already has a partner) · `P4-PartnerCap` (already partner for 5) |
| P5 | Friend overview | What a partner may see: per module kind on/off, level, lock end, streaks, last check-in, open requests, recent alerts; **no** app, site, label, reason or minutes (PA-4, ST-4, UR-6) | `P5-Loaded` · `P5-Stale` (last update older than the threshold) · `P5-OverallOnly` (**not in v1**: reserved for a later "overall state only" privacy option; brief D6) · `P5-Empty` (friend has no module on) |
| P6 | Request decision | Partner answers an unlock request or a Lockdown weakening request in the app (push actions do the same) (UR-2, LV-11) | `P6-Unlock` (Approve · Approve for… · Deny) · `P6-Weakening` ("Gambling: Lockdown → Commit"; Approve · Deny) · `P6-Answered` · `P6-Expired` |
| P7 | Alerts | Tamper / SOS / status feed with "Message them" (TA-6) | `P7-Revoked` · `P7-Silent` · `P7-BackOnline` · `P7-Restored` · `P7-Weakened` · `P7-WeakeningStarted` · `P7-SOS` · `P7-Unpaired` (who and when only; ✅ Decided 2026-12-04: delivered as the Home card `M1-UnpairedCard`, not as a feed row) · `P7-Empty` |
| P8 | Unpair | Confirm ending a pairing, always immediate for either side at every level (PA-5, ✅ Decided 2026-12-04) | `P8-Immediate` (plain confirm) · `P8-Lockdown` (plain confirm plus an info banner naming the Lockdown modules that stay at Lockdown) · `P8-Done` · `P8-Error` (offline / server error, nothing changed) |

### X · SOS

| ID | Screen | Purpose | States |
|---|---|---|---|
| X1 | **Get help** (was "SOS hub") | One help screen. From a block screen (G2 hand-off) it shows a **top card** that matches the block, built from `UnlockEngine.decide`; below it "Get through the urge (10 min)" → X2, "Read my why" → X4 and the helplines (X6 content) for **every** module. From Home it is still the SOS hub until Step 3 (SO-1, SO-5, LV-2…LV-7, UR-1) | Shield entry (Step 1): `X1-Shield-Nudge` ("Open {Module} after a pause · N opens left today" → S10) · `X1-Shield-CapReached` ("No opens left today. It resets at midnight."; no open) · `X1-Shield-Commit` ("Wait {n}, then write one sentence. Then it opens for 10 min." → S6) · `X1-Shield-Lockdown-Paired` ("Ask {partner} to open it", **disabled** with "Partner requests arrive in a later build" until Step 2D builds S8/S9) · `X1-Shield-Lockdown-Solo` (no partner, no lock period: no way to open; "Lower the level: 24 h wait" → FL-06) · `X1-Shield-LockActive` (active lock period: "Locked until 3 Mar, 14:00"; no way to open) · `X1-Shield-Open` ("Social is open until 14:13"; only when **this** target is open: the open lifts one target, so a second app or site of the same module is still blocked during it) · `X1-Shield-OpenToo` (added 2026-12-05, Step 1 review: the module has a live open but this hand-off's target is a different app or site, still blocked; "Open it too (until 14:13)" lifts it until the **same** time, counts no open and asks no pause, wait or reason; the open stays one per module) · `X1-Shield-Generic` (hand-off without a slot, PF-09: "This block needs a refresh. Re-pick its apps in {{APP}}.") · Home entry (Step 3 renames these `X1-Home-*`): `X1-Paired` · `X1-Solo` · `X1-Gambling` (helpline row) |
| X2 | Urge timer | 10:00 countdown, breathing guide, prompt every 2 min; offline (SO-2) | `X2-Running` · `X2-Resumed` (returned after leaving) · `X2-Done` |
| X3 | Urge check-out | "How's the urge now?" 1–5, stored on device only (SO-2) | `X3-Ask` · `X3-Saved` |
| X4 | My why | View / edit the general note and per-module notes (SO-3) | `X4-Empty` · `X4-View` · `X4-Edit` |
| X5 | Ping partner | One-tap ping result (SO-4) | `X5-Sent` · `X5-Queued` (offline; sends later) · `X5-Throttled` (1 per 10 min) |
| X6 | Helplines | SOS-Spielsucht numbers and links, bundled data (SO-5). From Step 1 its content is shown inside X1 for **every** module (Step 3 makes X6 the "Reach someone" block of X1) | `X6-Default` |

### T · Settings

| ID | Screen | Purpose | States |
|---|---|---|---|
| T1 | Settings | Entry to all settings, Squads "coming soon" stub ([[04 PRD]] §8) | `T1-Default` |
| T2 | Account | Sign in, display name, export, delete (PR-4) | `T2-SignedOut` · `T2-SignedIn` · `T2-Exporting` · `T2-DeleteConfirm` · `T2-Deleted` |
| T3 | Check-ins | Heartbeat threshold 24 / 36 / 48 / 72 h (default 36 h, visible to the partner) (TA-3). No "overall state only" toggle in v1: the partner always sees per-module levels (brief D6, PA-4) | `T3-Default` · `T3-NoPartner` (explains it only matters when paired) |
| T4 | Notifications | Permission state, *Discreet notifications* (PR-5) | `T4-Allowed` · `T4-Denied` (link to iOS Settings) |
| T5 | Protection status | Last self-check, per-module result, repaired count (TA-5, NFR-7) | `T5-OK` · `T5-Repaired` · `T5-Failed` (fix steps) · `T5-Checking` |
| T6 | Protection off | Full-screen takeover when authorisation is not `.approved` (TA-7) | `T6-Revoked` · `T6-Restoring` · `T6-Restored` |
| T7 | Privacy and about | Privacy policy, what is shared (live list from the allowlist), blocklist version (PR-6, WB-3) | `T7-Default` |

---

## 2. Flow map

```mermaid
flowchart LR
  FL01["FL-01 Onboarding"] --> FL02["FL-02 Module setup"]
  FL01 -.optional.-> FL09["FL-09 Partner pairing"]
  FL02 --> SH{"Target opened"}
  SH -->|Nudge| FL03["FL-03 Nudge shield"]
  SH -->|Commit| FL04["FL-04 Commit shield"]
  SH -->|Lockdown| FL05["FL-05 Lockdown + unlock request"]
  FL03 & FL04 & FL05 -->|"Get help → X1"| FL08["FL-08 SOS / Get help"]
  FL02 -->|less strict| FL06["FL-06 Weakening"]
  FL06 -->|Lockdown| FL09
  FL10["FL-10 Self-check<br/>every launch"] --> FL07["FL-07 Tamper alert"]
  FL07 --> P7["Partner P7 Alerts"]
  FL05 --> P6["Partner P6 Decision"]
  FL06 --> P6
```

| Flow | Stories covered |
|---|---|
| [[#3. FL-01 Onboarding]] | ON-1…ON-7, LV-12, TA-5, TA-7, NFR-6, NFR-13, PR-3 |
| [[#4. FL-02 Module setup]] | MO-1…MO-7, LV-1, LV-8, LV-9, LV-12, WB-1…WB-5, SC-1…SC-5, ON-7 |
| [[#5. FL-03 Nudge shield]] | LV-2, LV-3, MO-6, SC-4, SC-6, ST-2, SO-1, UR-1 |
| [[#6. FL-04 Commit shield]] | LV-4, LV-5, LV-6, SC-3, SC-4, SC-5, ST-2, PR-2 |
| [[#7. FL-05 Lockdown shield and unlock request]] | LV-7, LV-8, LV-12, UR-1…UR-6, ST-2, PR-1, PR-5, NFR-3 |
| [[#8. FL-06 Weakening a module]] | LV-10, LV-11, MO-5, WB-5, TA-4, SC-6 |
| [[#9. FL-07 Tamper alert]] | TA-1, TA-2, TA-3, TA-4, TA-6, TA-7, ST-5, PR-5, NFR-3 |
| [[#10. FL-08 SOS]] | SO-1…SO-5, PR-2 |
| [[#11. FL-09 Partner pairing and unpairing]] | ON-5, ON-7, PA-1…PA-6, LV-12, PR-4 |
| [[#12. FL-10 Shield self-check]] | TA-5, TA-1, TA-7, MO-7, NFR-7, UR-3, LV-8 |

---

## 3. FL-01 Onboarding

**Goal:** a new user goes from install to "Protected" in under 2 minutes (ON-6), understands why Apple asks for Screen Time access **before** the prompt, never needs an account unless they pair, and is never stuck when they say no.
**Stories:** ON-1, ON-2, ON-3, ON-4, ON-5, ON-6, ON-7, LV-12, TA-5, TA-7, NFR-6.

```mermaid
flowchart TD
  A(["First launch"]) --> O1["O1 Why-first explainer<br/>3 pages, no system prompt yet"]
  O1 -->|Continue| O2["O2 Screen Time request<br/>requestAuthorization(.individual)"]
  O2 --> SYS{"Apple prompt result"}
  SYS -->|approved| O4["O4 First module setup<br/>brief-default levels"]
  SYS -->|denied / cancelled| O3["O3-Denied<br/>Screen Time is off"]
  SYS -->|throws| O2E["O2-Error<br/>plain reason + Try again"]
  O2E -->|Try again| O2
  O3 -->|Try again| O2
  O3 -->|Continue without blocking| O4N["O4-NoAccess<br/>modules need access"]
  O4N --> HOMEN["M1-NoAccess<br/>SOS, why note, pairing work"]
  HOMEN -.->|"access turned on in iOS Settings,<br/>detected ≤ 1 s on foreground"| O3R["O3-Resume"] --> O4
  O4 --> LP{"Lockdown module<br/>and no partner?"}
  LP -->|yes| O4L["O4-NeedsLockPeriod<br/>M6 lock period or lower level"]
  O4L --> O5
  LP -->|no| O5["O5 Your why (optional)"]
  O5 --> NP{"Allowance set?<br/>(Gaming at Commit)"}
  NP -->|yes| O7["O7-Allowance pre-prompt<br/>→ system notification prompt"]
  NP -->|no| O6
  O7 --> O6["O6-Applying<br/>apply shields + self-check"]
  O6 -->|all match| OK["O6-Protected → M1-Protected"]
  O6 -->|some fail| PART["O6-Partial → M1-NotProtected"]
  OK -.optional.-> PAIR[["FL-09 Pairing<br/>account created only here"]]
  OK -.later, any time.-> REV{"Authorisation revoked<br/>in iOS Settings"}
  REV --> T6["T6-Revoked takeover<br/>→ FL-07 tamper path"]
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | User | O1-Page1 | Opens {{APP}} for the first time. No network request to the backend is made at any point of FL-01 (verifiable in a proxy log). | ON-1, ON-4 | — |
| 2 | User | O1-Page1 → O1-Page3 | Reads: what Screen Time access lets {{APP}} do; "the apps and sites you pick never leave your phone"; "you can switch this off in Settings at any time; if you have a partner, they would be told". | ON-1 | Swiping back is allowed; no prompt appears before "Continue" on O1-Page3. |
| 3 | App | O2-Requesting | Calls `requestAuthorization(for: .individual)` through `ScreenTimeAdapter`. | ON-2, NFR-6 | Simulator: `O2-Fake` shows approve / deny switches instead. |
| 4 | iOS | `[system]` | Apple's prompt; Face ID / passcode. | ON-2 | Prompt throws (no network for the passcode step, device restrictions) → `O2-Error` with the reason in plain words and "Try again"; never ignored. |
| 5a | App | O4-Default | **Approved:** state stored locally; module setup opens with Social → Nudge, Gaming → Commit, Gambling → Lockdown, Porn → Lockdown, Custom off. | ON-2, ON-6 | — |
| 5b | App | O3-Denied | **Denied:** explains that shields cannot work; "Try again" or "Continue without blocking". | ON-3 | "Try again" after a denial may not show Apple's prompt again (**UNVERIFIED**); if not, O3 explains the iOS Settings path. |
| 6 | User | O4-NoAccess → M1-NoAccess | Continues without blocking: SOS, why note and pairing work; every module shows "Needs Screen Time access" and no level can be set. | ON-3 | When the app becomes active and finds `.approved`, it shows `O3-Resume` within 1 s and returns to O4. |
| 7 | User | O4-Default → M3 | For each module turned on, picks targets (detail in FL-02 steps 3–6). Modules with no targets can be finished later (`M2-Empty`). Gambling's shipped domain list and Porn's adult filter need no picking (WB-1, WB-2). | ON-6, MO-2 | Token cap warning / block as in FL-02. |
| 8 | Core | O4-NeedsLockPeriod | Gambling or Porn at Lockdown with no partner: requires a lock period (M6) or a lower level before finishing. | LV-12, ON-6 | User lowers the level → no lock period needed (lowering during first setup is not a weakening: nothing is applied yet, ⚙). |
| 9 | User | O5-Empty / O5-Filled | Optionally writes the first "why" note (stored on device only). | SO-3, PR-2 | Skip → X4-Empty later. |
| 10 | App | O7-Allowance | Only if an allowance was set (Gaming at Commit): one-line reason, then the system notification prompt, **once**. | ON-7, SC-5 | Denied → allowance warning (SC-5) silently not delivered; T4-Denied explains; block screens are unaffected (they open {{APP}} directly, G2). |
| 11 | App + Core | O6-Applying | Applies shields, web filters and schedules for every enabled module, then runs the self-check (FL-10). | ON-6, TA-5 | — |
| 12 | App | O6-Protected → M1-Protected | Home shows "Protected". No sign-in has been asked. | ON-4, ON-6 | Self-check mismatch that re-apply cannot fix → `O6-Partial` → `M1-NotProtected` with fix steps (T5-Failed). |
| 13 | User | M1 → P1 | Optional: "Add a partner" starts FL-09, which creates the account (ON-5). | ON-4, ON-5 | — |
| 14 | iOS → App | T6-Revoked | Later revocation in iOS Settings → on next launch / foreground the app shows the full-screen takeover and runs FL-07 (alert if paired). | TA-1, TA-7 | See FL-07. |

**Rules**

1. **Why before prompt (ON-1).** The Apple prompt is triggered only by "Continue" on O1-Page3, never on launch.
2. **No account in onboarding (ON-4, Q12).** Sign-in lives only in FL-09 step 2 and in T2.
3. **Notification prompt is just-in-time (ON-7).** In onboarding it appears only when an allowance is set. Hand-off shields (G2) work without it but with weaker copy (G5); whether to also prompt when the first Commit or Lockdown module is enabled is open (Q2).

---

## 4. FL-02 Module setup

**Goal:** turn on or edit a module: pick targets within Apple's token cap, choose a level, set schedule and limits, and (for Porn / Gambling / Custom) web blocking. Strengthening applies at once; anything weaker goes to FL-06.
**Stories:** MO-1…MO-7, LV-1, LV-8, LV-9, LV-12, WB-1…WB-5, SC-1…SC-5, ON-7.

```mermaid
flowchart TD
  M1["M1 Home"] -->|tap module / Add Custom| M2["M2 Module detail"]
  M2 -->|Choose apps and sites| M3["M3 Target picker<br/>FamilyActivityPicker [system]"]
  M3 --> CAP{"Token count"}
  CAP -->|"< 40"| SAVE["M3-Saved<br/>selection in App Group only"]
  CAP -->|"40–50"| NEAR["M3-NearCap<br/>suggest categories"] --> SAVE
  CAP -->|"> 50"| OVER["M3-OverCap<br/>not saved, remove N"] --> M3
  SAVE --> RM{"Targets removed?"}
  RM -->|"yes = weakening"| FL06[["FL-06 Weakening"]]
  RM -->|"no, only added"| M2
  M2 -->|Level| M4["M4 Level picker"]
  M4 --> DIR{"Stricter or weaker?"}
  DIR -->|stricter| LK{"Lockdown and<br/>no partner?"}
  LK -->|yes| M6["M6 Lock period<br/>1 d – 1 y"]
  LK -->|no| APPLY
  M6 --> APPLY["Apply now (LV-9)"]
  DIR -->|weaker| FL06
  M2 -->|Schedule and limits| M5["M5 Schedule and limits"]
  M5 --> DIR2{"Stricter or weaker?"}
  DIR2 -->|stricter| APPLY
  DIR2 -->|weaker| FL06
  M2 -->|Web blocking| M9["M9 Web blocking"]
  M9 -->|add domain / turn on| APPLY
  M9 -->|remove domain / turn off| FL06
  APPLY --> SC["FL-10 self-check"] --> M2
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | User | M1 → M2 | Opens a preset module (Social, Gaming, Gambling, Porn) or "Add Custom" (up to 3). Custom gets a label (1–24 chars) stored on device; backend and partner see "Custom 1…3". | MO-1, MO-4 | 4th Custom → button disabled with "Up to 3 Custom modules". |
| 2 | App | M2-Empty | Shows "No apps or sites yet" and "Choose apps and sites". | MO-2 | Screen Time off → M2 shows `M9-NoAccess`-style banner, links to T6. |
| 3 | iOS | M3-Picking | `FamilyActivityPicker` opens with the module's current selection. | MO-2 | User cancels → nothing changes. |
| 4 | Core | M3-NearCap / M3-OverCap | Counts tokens **per type** (apps, categories, web domains) against the cap constant (**50 per type, verified**, PF-07): any type ≥ 40 warns; any type > 50 refuses to save and says how many of that type to remove. | MO-3 | Cap constant lives only in Core; tests 39/40/50/51 per type. Whether the cap is shared across stores is still **UNVERIFIED** (PF-07). |
| 5 | App | M3-Saved → M2-Loaded | Selection stored **on device only** (App Group); M2 shows counts ("12 apps, 2 categories, 3 sites") and Apple's `Label(token)`; {{APP}} never reads or logs a name. | MO-2, PR-1 | — |
| 6 | Core | — | Diff old vs new selection: only additions → apply now; any removal → FL-06. | MO-2, LV-9, LV-10 | Same token already in another module → allowed; the stricter level wins at shield time (MO-6). |
| 7 | User | M4-Default | Picks Nudge / Commit / Lockdown. | LV-1 | Picking a lower level → `M4-Weakening` → FL-06. |
| 8 | Core | M4-NeedsLockPeriod → M6-Choose | Lockdown with no partner → lock period required before saving: presets 1 d, 7 d, 30 d, 90 d, 1 y or a custom date (1–365 days); out-of-range rejected. | LV-8, LV-12 | Has a partner → lock period optional. |
| 9 | User | M5-Always / M5-Windows | Schedule: "Always" by default; up to 4 windows with days + start/end, crossing midnight allowed. | SC-1, SC-2 | 5th window / end = start → `M5-Invalid`. Narrowing a window or leaving "Always" for Gambling/Porn → FL-06. |
| 10 | User | M5-Allowance / M5-OpenCap | Commit: allowance 0–480 min in 5-min steps (Gaming default 30). Nudge: open cap 1–50 (default 10) and pause 3–30 s (default 8). Lockdown: no allowance. | SC-3, LV-2, LV-3 | Raising allowance or cap, shortening pause → FL-06. First allowance set → O7-Allowance once (ON-7). |
| 11 | User | M9-Default | Porn: adult filter on (`.auto`). Gambling: shipped list shown with version + date. Custom domains for Porn / Gambling / Custom (registrable domain, ≤ 253 chars). All stored on device only. | WB-1…WB-4 | Invalid → `M9-InvalidDomain`. The string-domain filter holds at most 50 (PF-13), split 40 gambling + 10 custom (WB-2, WB-4, **Proposed**) → `M9-ListCapped` "Top 40 gambling sites blocked"; an 11th custom domain is refused. |
| 12 | App + Monitor ext | — | Applies the stricter settings at once: shields, web filter, `DeviceActivitySchedule` per window, allowance threshold event. | LV-9, SC-1, SC-3 | — |
| 13 | App | M2-Loaded | Runs FL-10; M2 shows "Protected". | TA-5 | Mismatch → `M2-Error`. |
| 14 | Monitor ext | — | During the day: windows start / end within 1 min; allowance threshold → shield within 1 min (FL-04); 5 min left → local notification naming the module, not the app. | SC-1, SC-3, SC-5 | Notifications denied → no warning (T4-Denied). |
| 15 | App | M1-NeedsRepick → M3 | If FL-10 finds an empty or rotated selection, the module shows "Needs re-picking"; re-adding targets is immediate, even at Lockdown. | MO-7 | — |

---

## 5. FL-03 Nudge shield

**Goal:** a short pause and a real choice, with a daily cap (one sec, PNAS 2023: the choice mattered most). The block screen offers "Close" or "Get help"; the pause and the open happen in {{APP}} (S10). **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: "Get help" is also the way to open on purpose; a pause on the block screen itself is **parked (Step 1b)**.
**Stories:** LV-2, LV-3, MO-6, SC-4, SC-6, ST-2, UR-1, UR-3, SO-1.

```mermaid
flowchart TD
  T(["User opens a Nudge target"]) --> CFG["Shield ext reads App Group:<br/>level, subtitle state"]
  CFG --> CAPQ{"Opens left today?<br/>(app-written state)"}
  CAPQ -->|yes| P["S1-Default<br/>'Social: pause first'<br/>Close · Get help"]
  CAPQ -->|no| CAPR["S1-CapReached<br/>'No opens left today'<br/>Close · Get help"]
  P & CAPR -->|Close| CL["Action ext: .close<br/>count 'closed' on device"]
  P & CAPR -->|Get help| HO["Action ext: hand-off record (id),<br/>.openParentalControlsApp"]
  HO --> X1{"App: X1 · Get help<br/>top card from UnlockEngine"}
  X1 -->|opens left| XN["X1-Shield-Nudge<br/>'Open Social after a pause<br/>· N opens left today'"]
  X1 -->|cap reached| XC["X1-Shield-CapReached<br/>no open · urge timer · why · helplines"]
  XN --> S10B["S10-Breathing (8 s)"] --> S10R["S10-Ready<br/>'Open for 10 min · N opens left today'"]
  S10R -->|Open| LIFT["App: openSession<br/>lift this target, open +1,<br/>re-shield schedule (G11)"]
  LIFT --> S10D["S10-Done<br/>'Open Social from your Home Screen.<br/>It stays open until 14:13.'"]
  S10D --> OPEN(["User opens the target<br/>from the Home Screen"])
  OPEN -->|"10-min open ends"| RS["Monitor ext re-applies the block (G11);<br/>FL-10 self-check is the safety net"]
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | Shield ext | S1-Default | Target opened. Core picks the strictest level if the token is in several modules (MO-6). Title "{Module}: pause first" (module kind or Custom label, never the app name); primary "Close", secondary "Get help". **No why excerpt** on the block screen (closed 2026-12-05; the why is one tap away in X1). | LV-2, MO-6 | Token in a Lockdown module too → FL-05 shield instead. |
| 2 | User | S1-Default | "Close" (primary) → Action ext answers `.close`; a "closed" count is kept on device. | LV-2 | — |
| 3 | Action ext | — | "Get help" (secondary) → writes the hand-off record synchronously (G2), then answers `.openParentalControlsApp`. Submenu cases (unused, G3) answer `.close`. | LV-2, SO-1, G2 | `.openParentalControlsApp` under individual authorization is **UNVERIFIED** until the device check. Token in no module → hand-off with no slot → `X1-Shield-Generic` (PF-09). |
| 4 | App | X1-Shield-Nudge | Opens on X1 for that hand-off id, before any network call. Top card "Open Social after a pause · N opens left today" (N from the daily cap in `RuleConstants`). Below: urge timer, my why, helplines. | LV-2, LV-3, UR-1, SO-1 | Hand-off older than 10 min → ignored, Home shows. Same module twice → X1 presents twice. Onboarding not finished → the route waits until it is. |
| 5 | App | S10-Breathing → S10-Ready | 8 s breathing pause; "Open for 10 min" stays disabled until it ends. | LV-2 | ⚙ Leaving S10 before the end counts nothing; the next attempt starts the pause again. |
| 6 | App | S10-Done | "Open" → `openSession`: lifts the block **only for the tapped target**, counts one open, writes `shield.session.<slot>`, starts the re-shield schedule (G11). Done screen: "Open Social from your Home Screen. It stays open until 14:13." iPhone does not let {{APP}} jump back into the target. | LV-2, UR-3 | Block came from a category → the whole category opens (iOS only gives the category token). Token no longer usable (expiry, PF-07 / PF-09) → lift the whole module's store. **Another target of the same module during the open** (e.g. TikTok while Instagram is open) → its "Get help" shows `X1-Shield-OpenToo`, not `X1-Shield-Open`: "Open it too (until 14:13)" lifts that target until the same time, no open counted (same for Commit opens, FL-04). |
| 7 | Monitor ext | — | Open ends → the block comes back by itself (G11); if the extension did not run, FL-10 re-applies it on the next foreground. | LV-2, UR-3 | Delay measured on device (PF-18). |
| 8 | Core | S1-CapReached / X1-Shield-CapReached | Daily cap used → the block screen subtitle reads "No opens left today"; X1 says "No opens left today. It resets at midnight." and has no open button. "Ask partner" joins this card once S8 exists (Step 2D). | LV-3, UR-1, SO-1 | Day is not clean (ST-2). |
| 9 | Core | — | Local midnight (monotonic check, SC-6): opens reset to 0, day closed for streaks. Setting the clock back does not reset counts. | SC-4, SC-6, ST-2 | Time-zone change: the ending day keeps its counts. |

---

## 6. FL-04 Commit shield

**Goal:** each open costs more waiting (30 s, 1, 2, 4, 8, 15, 15 … min) plus a typed reason; after the allowance, only 5-min extensions that break the clean day. The wait and the reason happen **in {{APP}}** (S6). **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: the wait counts only while {{APP}} is in front; away for more than 10 min restarts the step.
**Stories:** LV-4, LV-5, LV-6, SC-3, SC-4, SC-5, ST-2, PR-2, UR-3.

```mermaid
flowchart TD
  T(["User opens a Commit target"]) --> A{"Allowance left?"}
  A -->|"yes, inside allowance"| FREE["No block while allowance runs<br/>(monitor counts minutes)"]
  FREE -->|"5 min left"| WARN["SC-5 local notification"]
  FREE -->|"threshold reached"| SH["Monitor ext applies the block ≤ 1 min"]
  A -->|"no / outside allowance"| SH
  SH --> S2["S2-Default or S2-AllowanceUsed<br/>'Gaming: wait, then say why'<br/>Close · Get help"]
  S2 -->|Close| CL[".close"]
  S2 -->|Get help| HO["Action ext: hand-off record (id),<br/>.openParentalControlsApp"]
  HO --> X1["X1-Shield-Commit<br/>'Wait 2 min, then write one sentence.<br/>Then it opens for 10 min.'"]
  X1 -->|Start the wait| CD["S6-Cooling 'Ready at 14:03'<br/>counts only while the app is in front"]
  CD -->|"away ≤ 10 min"| CD
  CD -->|"away > 10 min"| RST["wait restarts at the same step"] --> CD
  CD -->|"wait over"| EN["S6-Entry ≥ 15 characters<br/>(on device only)"]
  EN -->|too short| TS["S6-TooShort"] --> EN
  EN -->|submit| LIFT["App: openSession<br/>10 min, or 5-min extension (S6-AllowanceUsed);<br/>step +1; re-shield schedule (G11)"]
  LIFT --> DONE["S6-Done<br/>'Open Gaming from your Home Screen.'"]
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | Monitor ext | — | Inside the allowance, the target is not blocked; usage is counted by the DeviceActivity threshold event. 5 min left → local notification naming the module. | SC-3, SC-5 | Notifications off → no warning. |
| 2 | Monitor ext | S2-AllowanceUsed | Threshold reached → block within 1 min; subtitle "Today's minutes are used". Allowance 0 → blocked all window long, `S2-Default`. | SC-3, LV-6 | — |
| 3 | Shield ext | S2-Default | Title "Gaming: wait, then say why" (never "Pause" on Commit). Primary "Close", secondary "Get help". | LV-4 | — |
| 4 | Action ext | — | "Get help" → hand-off record, then `.openParentalControlsApp` (G2). | LV-5, G2, PF-10 | Same edges as FL-03 step 3. |
| 5 | App | X1-Shield-Commit | Top card "Wait {n}, then write one sentence. Then it opens for 10 min."; n is `cooldown(forOpenIndex:)` for today's next open. | LV-4 | — |
| 6 | App | S6-Cooling | "Start the wait" → the cooldown runs in the app, persisted per slot, with a live countdown and "Ready at 14:03". It counts **only while {{APP}} is in front**; going to the background pauses the count. | LV-4 | Back within 10 min → the wait continues; after more than 10 min away → restarts at the same step (LV-4). |
| 7 | App | S6-Entry / S6-TooShort | Text field with a live character count; ≥ 15 trimmed characters; stored with a timestamp **on device only** (private journal, PR-2, PR-4). | LV-5, PR-2 | Fewer than 15 → `S6-TooShort`. |
| 8 | App | S6-Done / S6-AllowanceUsed | Submit → `openSession`: lifts the block for **10 min** (Q5, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**), or a **5-min extension** if the allowance is used; cooldown step +1; re-shield (G11). "Open Gaming from your Home Screen. It stays open until 14:15." | LV-4, LV-6, UR-3 | An extension makes the day not clean (ST-2). |
| 9 | Core | — | Local midnight: step and used allowance reset (monotonic, SC-6). | SC-4, SC-6 | — |

---

## 7. FL-05 Lockdown shield and unlock request

**Goal:** a hard shield whose only exits are the partner's approval (for a set time) or the end of a lock period. The request is made **from the app** (G2, G4); the partner answers from the push.
> [!info] Step 1 (2026-12-05): "Get help" opens X1 directly (G2). Until Step 2D builds S8/S9, the paired top card "Ask {partner} to open it" is shown **disabled** ("Partner requests arrive in a later build"); the request steps below (4–13) describe the target behaviour.
**Stories:** LV-7, LV-8, LV-12, UR-1, UR-2, UR-3, UR-4, UR-5, UR-6, ST-2, PR-1, PR-5, NFR-3.

```mermaid
sequenceDiagram
  autonumber
  actor U as User
  participant SH as Shield / Action ext
  participant APP as App (user)
  participant BE as Backend
  participant PA as Partner app
  actor P as Partner
  U->>SH: opens Lockdown target
  SH-->>U: S3-Locked / S3-LockedUntil (Close · Get help)
  U->>SH: Get help
  SH->>SH: hand-off record (id) in App Group
  SH->>APP: .openParentalControlsApp
  APP-->>U: X1-Shield-Lockdown-Paired
  Note over APP: "Ask partner" disabled until Step 2D (S8/S9)
  U->>APP: Ask partner → S8 (15 min, "Work")
  APP->>APP: Core pre-check (1 pending/module, 6/day, 10 min gap)
  APP->>BE: unlock_request {module kind/slot, minutes, reason code, ts}
  BE->>BE: authoritative limits
  BE->>PA: APNs "Ana asks to unlock Gaming for 15 min" (≤ 10 s p95)
  PA-->>P: Approve · Approve for… · Deny
  alt Approve (optionally other minutes)
    P->>PA: Approve 15 min
    PA->>BE: decision
    BE->>APP: push / Realtime "answered"
    APP->>BE: re-read decision (never trust push alone)
    APP->>APP: lift module shields, schedule re-shield at expiry
    APP-->>U: S9-Active "Gaming open until 14:17"
    Note over APP: Monitor ext re-applies shield at expiry (≤ 1 min)
    APP-->>U: S9-Ended
  else Deny
    BE->>APP: denied
    APP-->>U: S9-Denied, shield stays
  else No answer 30 min
    BE->>APP: expired
    APP-->>U: S9-NoAnswer → SOS / 24 h path
  end
```

```mermaid
flowchart TD
  S3["S3 Lockdown shield"] -->|Close| CL[".close"]
  S3 -->|Get help| XH{"X1 · Get help<br/>partner? lock period?"}
  XH -->|partner| XP["X1-Shield-Lockdown-Paired<br/>(card disabled until Step 2D)"] --> S8["S8-Compose"]
  XH -->|"no partner, no lock period"| XS["X1-Shield-Lockdown-Solo<br/>urge timer · why · helplines<br/>24 h path"]
  XH -->|"active lock period"| XL["X1-Shield-LockActive<br/>'Locked until …'"]
  S8 --> LIM{"Limits ok?"}
  LIM -->|no| S8L["S8-LimitReached<br/>next allowed time"]
  LIM -->|offline| S8O["S8-Offline → SOS"]
  LIM -->|yes| S9W["S9-Waiting"]
  S9W -->|approved| S9A["S9-Approved → S9-Active"]
  S9A -->|"not applied in 10 min"| STALE["S9-ApprovalStale"]
  S9A -->|expiry| S9E["S9-Ended, shield back"]
  S9W -->|denied| S9D["S9-Denied"]
  S9W -->|"30 min"| S9N["S9-NoAnswer → X1 (urge timer / 24 h)"]
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | Shield ext | S3-Locked / S3-LockedUntil | Title "{Module} is locked". No open button. Primary "Close", secondary "Get help". With a lock period the subtitle reads "Locked until 3 Mar, 14:00". With a pending request: `S3-RequestPending` ("Request sent at 14:02", once S8 exists). | LV-7, LV-8 | Brief says Close, Ask partner and SOS; the template has 2 buttons (G3), so "Get help" leads to X1, which offers both (Q3 answered 2026-12-05). |
| 2 | Action ext | — | "Get help" → hand-off record (G2), then `.openParentalControlsApp`. | UR-1, SO-1, G2, PF-10 | Same edges as FL-03 step 3. |
| 3 | App | X1-Shield-Lockdown-Paired / X1-Shield-Lockdown-Solo / X1-Shield-LockActive | Opens on X1 for the hand-off. Paired: top card "Ask {partner} to open it" (**disabled** until Step 2D). Solo with no lock period (LV-12): no way to open; "Lower the level: 24 h wait" (FL-06). Active lock period: "Locked until 3 Mar, 14:00". Below every card: urge timer, my why, helplines (SOS Spielsucht visible). | UR-1, UR-5, LV-12, SO-1 | Active lock period: the partner can still approve a **timed unlock** (brief D5 "partner approval **or** lock period ends"); only *weakening* is impossible during a lock (LV-11). |
| 4 | User | S8-Compose | Duration 5 / 15 / 30 / 60 min (default 15); optional preset reason Work / Talking to someone / Other. No free text. | UR-1, PR-2 | — |
| 5 | Core | S8-LimitReached | Pre-checks: 1 pending per module (a new one replaces it), 6 in a rolling 24 h, 10 min apart (same window as the backend). | UR-4 | Backend is authoritative; if it rejects, same state. |
| 6 | App → Backend | S8-Sending | Sends `{module kind/slot, minutes, reason code, created_at}`. | UR-1, PR-1 | Offline / backend down → `S8-Offline`: "Your partner can't be reached right now", SOS offered; not queued (a stale request is useless, ⚙). |
| 7 | Backend → Partner | push | APNs within 10 s p95: "{name} asks to unlock Gaming for 15 min" with Approve · Approve for… (5/15/30/60) · Deny; discreet mode says "a module". | UR-2, NFR-3, PR-5 | Partner has notifications off → they see it only in P6 / P1-NotificationsOff warns them (ON-7). |
| 8 | Partner | P6-Unlock (or push action) | Approves or denies. Push actions require device unlock (⚙). | UR-2 | Already answered or expired → `P6-Answered` / `P6-Expired`. |
| 9 | Backend → App | S9-Approved | Stores decision, minutes, approver; pushes the user and updates Realtime. | UR-2 | — |
| 10 | App | S9-Active | Re-reads the approval from the backend, lifts the shields for that module's targets, starts a one-off re-shield schedule (G11). Day = **clean but assisted** (ST-2). | UR-3, ST-2 | Approval older than 10 min and never applied → `S9-ApprovalStale`, nothing lifts. User offline when approval arrives → applied on next connection only if still within 10 min. |
| 11 | Monitor ext | S9-Ended | At expiry the shield is back within 1 min, even if the app is not running; local notification "Gaming is shielded again". | UR-3 | Monitor did not fire → FL-10 re-shields on next launch. |
| 12 | Backend | S9-Denied / S9-NoAnswer | Deny → shield stays. No answer in 30 min → expires; user told "No answer". | UR-2, UR-4, UR-5 | No auto-approve (G7). S9-NoAnswer offers SOS and, if no lock period is active, the 24 h weakening path (FL-06). |
| 13 | Core / Backend | M10, P5 | Counts of requests / approvals / denials per module kind, 7 and 30 days; the user also sees their own on-device reasons. | UR-6 | — |
| 14 | Core | S3-LockedUntil → M6-Ended | Lock period ends (monotonic, G9): module **stays at Lockdown** with no lock period. Solo user may then weaken it via FL-06 (24 h). | LV-8, LV-12 | Clock moved forward → no early end. |

---

## 8. FL-06 Weakening a module

**Goal:** making a module less strict is at least as hard as using it. Applies to: lower level; disable or delete; remove targets; raise allowance or open cap; shrink or remove a schedule window; shorter pause or cooldown; turn off a web filter or remove a domain. Unpairing is **not** a weakening (PA-5, ✅ Decided 2026-12-04; see FL-09).
**Stories:** LV-10, LV-11, MO-5, WB-5, TA-4, SC-6, LV-12.

```mermaid
flowchart TD
  C(["User edits M2 / M4 / M5 / M9"]) --> K{"Core: weakening?"}
  K -->|no| NOW["Apply now (LV-9)"]
  K -->|yes| L{"Module's current level"}
  L -->|Nudge| N["M7-Nudge<br/>same pause as LV-2, then Confirm"]
  L -->|Commit| CM["M7-Commit<br/>current cooldown (counts as an open)<br/>+ typed reason"]
  L -->|Lockdown| LP{"Active lock period?"}
  LP -->|yes| BL["M7-LockActive<br/>'No changes until 3 Mar 2027'"]
  LP -->|no| CH["M7-LockdownChoice"]
  CH -->|"Ask partner (paired only)"| REQ["M7-Sent → partner P6-Weakening"]
  REQ -->|approve| APPLY
  REQ -->|deny| DEN["M7-Denied, nothing changes"]
  REQ -->|"no answer 24 h (⚙)"| EXPR["M7-Expired"]
  CH -->|Wait 24 h| PEND["M8-Waiting<br/>apply at now + 24 h<br/>partner told at start"]
  PEND -->|Cancel| CAN["M8-Cancelled"]
  PEND -->|"newer weakening"| REP["M8-Replaced, 24 h restarts"]
  PEND -->|"24 h passed + app opens<br/>or monitor runs"| APPLY
  N --> APPLY["Apply weakening"]
  CM --> APPLY
  APPLY --> ALERT{"Paired?"}
  ALERT -->|yes| TA4["Backend: TA-4 push<br/>'Ana changed Gambling from Lockdown to Commit'"]
  ALERT -->|no| DONE["M2-Loaded"]
  TA4 --> DONE
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | Core | M2 / M4-Weakening / M5 / M9 | Classifies the edit with the LV-10 list. Not a weakening → applied at once, no alert. | LV-9, LV-10 | Mixed edit (e.g. add 3 apps and remove 1) → the whole save is treated as a weakening (⚙). |
| 2a | User | M7-Nudge | Nudge: the same pause as the shield (default 8 s, shown as a live countdown here because this is the app), then "Confirm". | LV-10 | Leaving the screen cancels. |
| 2b | User | M7-Commit | Commit: waits the current cooldown step (counts as an open, step +1), then types a reason ≥ 15 chars (on device only). | LV-10, LV-4, LV-5 | — |
| 2c | Core | M7-LockActive | Lockdown with an active lock period: no weakening by either path until it ends; screen shows the end date. | LV-11, LV-8 | Extending the lock period is allowed at once (strengthening). |
| 3 | User | M7-LockdownChoice | Lockdown, no lock period: "Ask partner" (only if paired) or "Wait 24 h". | LV-11 | Solo → only "Wait 24 h". |
| 4 | App → Backend → Partner | M7-Sent → P6-Weakening | Request carries only module kind/slot, level from/to (or the change kind enum `weaken_change`, e.g. `remove_targets`, `web_filter_off`). Partner approves / denies. Closing M7 keeps the request: M2 shows `M2-RequestSent` (View · Withdraw request), also after a relaunch. "Wait 24 hours instead" withdraws the request and starts step 5 (✅ Decided 2026-12-04). | LV-11, PR-1 | No reply within 24 h → `M7-Expired` (⚙, Q6). Offline → cannot send; "Wait 24 h" still offered. |
| 5 | App | M8-Waiting | "Wait 24 h": pending change stored with apply time (monotonic, G9); partner (if any) told at start (`P7-WeakeningStarted`). User can cancel any time. | LV-11, TA-4, SC-6 | Second weakening on the same module → replaces the first, 24 h restarts (`M8-Replaced`). Moving the clock forward does not shorten it. |
| 6 | App / Monitor ext | M8-Applied | After 24 h, applied when the app next opens or the Monitor ext next runs. | LV-11 | Lock period started meanwhile → pending change is blocked until the lock ends (⚙). |
| 7 | App + Backend | M2-Loaded / P7-Weakened | Change applied, shields updated, FL-10 runs. If paired: TA-4 push with module kind and levels only. Disable / delete: shields removed, streak frozen (MO-5). | TA-4, MO-5, WB-5 | Porn and Gambling both on and one weakened → only that module's filter or domains removed (WB-5). |

---

## 9. FL-07 Tamper alert

**Goal:** the partner learns when protection is switched off, the device goes silent (app possibly deleted), or a module is weakened, with nothing more than name, event type, module kind and time. False alarms are worded as possibilities and cleared automatically.
**Stories:** TA-1, TA-2, TA-3, TA-4, TA-6, TA-7, ST-5, PR-5, NFR-3.

```mermaid
flowchart TD
  subgraph Device
    L(["Launch / foreground / BGAppRefresh"]) --> AS{"Authorisation .approved?"}
    AS -->|"no, but was before"| REV["Queue tamper_event<br/>authorization_revoked + ts<br/>→ T6-Revoked takeover"]
    AS -->|yes| HB
    REV --> HB["Heartbeat (paired only):<br/>ts, auth state, app version,<br/>enabled modules per level"]
    MON["Monitor ext observes status?<br/>(UNVERIFIED) → note for next launch"] -.-> L
  end
  HB -->|online| BE["Backend stores last heartbeat"]
  HB -->|offline| Q["Queued, sent later<br/>with original ts"] --> BE
  BE --> EV{"Event"}
  EV -->|"revoked (event or heartbeat state)"| PR["Push partner:<br/>'Ana's protection was switched off'"]
  CRON["Edge Function cron<br/>every 15 min"] --> SIL{"Last heartbeat older<br/>than threshold (36 h)?"}
  SIL -->|"yes, no alert yet this episode"| PS["Push partner: 'Ana's phone hasn't<br/>checked in for 36 h. The app may have been removed'"]
  SIL -->|no| X(["nothing"])
  BE -->|"new heartbeat after silence alert"| BO["Push partner: 'Ana is back online'"]
  BE -->|"auth .approved again"| RS["Push partner: 'protection is back on'"]
  PR & PS & BO & RS --> P7["Partner P7 Alerts<br/>Message them → share sheet"]
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | iOS | — | User turns Screen Time access off for {{APP}} in iOS Settings; iOS removes {{APP}}'s shields. | TA-1 | Uninstall: the app can't react; only the watchdog (step 6) notices. |
| 2 | App | T6-Revoked | On launch / foreground the adapter reports not `.approved` while the last stored state was `.approved` → full-screen takeover "Protection is off" with "Turn back on"; a `tamper_event authorization_revoked` with timestamp is queued. | TA-1, TA-7 | Never approved before (user denied in onboarding) → no event, just O3 / M1-NoAccess. |
| 3 | Core | — | Every enabled module's current streak resets to 0 for that day. | ST-5 | — |
| 4 | App → Backend | — | Paired users: event sent; heartbeat also carries `auth state`, so a revocation seen only by `BGAppRefreshTask` still reaches the backend. | TA-1, TA-2 | Offline → queued with the original time; the partner's alert then says "at 09:12" (original time). |
| 5 | Backend → Partner | P7-Revoked | Push within 10 s p95: "{name}'s protection was switched off". | TA-1, TA-6, NFR-3 | Discreet mode wording unchanged (no module involved). |
| 6 | Backend (cron) | P7-Silent | Every 15 min: for each paired user, if the last heartbeat is older than their threshold (default **36 h**; 24 / 36 / 48 / 72 h, set in T3, visible to the partner) and no silence alert was sent in this episode → one push: "{name}'s phone hasn't checked in for 36 h. The app may have been removed". | TA-3 | Streaks are **not** reset by silence alone (ST-5). |
| 7 | Backend → Partner | P7-BackOnline | Next heartbeat after a silence alert → "{name} is back online"; the episode closes. | TA-3 | **False-alarm handling:** the alert says *may*; the threshold is visible to both; "back online" clears it automatically; P5 shows the last check-in time; no streak penalty. |
| 8 | User | T6-Restoring → T6-Restored | "Turn back on" → ON-2 prompt; on approval FL-10 re-applies all shields; partner gets "{name}'s protection is back on" (`P7-Restored`). | TA-7 | Denied again → T6 stays; app still usable for SOS. |
| 9 | Backend → Partner | P7-Weakened / P7-WeakeningStarted | Weakening applied or a 24 h weakening started (FL-06). | TA-4 | — |
| 10 | Partner | P7 | Each alert: display name, event type, module kind (if any), level change (if any), time; "Message them" opens the system share sheet with a short prefilled note. | TA-6, PR-5 | No in-app chat in v1. |

**Unpairing** (PA-5, ✅ Decided 2026-12-04) sends the other person a tamper-style alert, "{name} unpaired from you. You no longer see their modules or alerts." (name and time only, same push thread and category as TA-1), and ends the watchdog for that pair (no silence alert to a former partner). **Not a tamper event:** account deletion tells the partner "{name} left {{APP}}" and stops all alerts (PR-4); a user with no partner sends no heartbeats at all (ON-4).

---

## 10. FL-08 SOS

**Goal:** in a strong urge, one tap gives a 10-minute urge-surfing timer, the user's own "why", and a one-tap ping to the partner; Gambling adds helplines.
**Stories:** SO-1, SO-2, SO-3, SO-4, SO-5, PR-2.

```mermaid
flowchart TD
  E1["M1 SOS button"] --> X1
  E2["Any shield → Get help<br/>→ X1-Shield-* (G2)"] --> X1
  X1["X1 · Get help"] -->|Start urge timer| X2["X2-Running 10:00<br/>breathing, prompt every 2 min"]
  X2 -->|"leave app and return"| X2R["X2-Resumed (end time kept)"] --> X2
  X2 -->|"0:00"| X3["X3 How's the urge now? 1–5<br/>(on device only)"]
  X1 -->|My why| X4["X4 My why"]
  X1 -->|"Ping partner (paired)"| PING{"Last ping < 10 min ago?"}
  PING -->|yes| X5T["X5-Throttled"]
  PING -->|no, online| X5S["X5-Sent → partner push<br/>'Ana is having a hard moment'"]
  PING -->|offline| X5Q["X5-Queued"]
  X1 -->|"Gambling module"| X6["X6 Helplines"]
  X3 --> X1
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | User | M1 / X1-Shield-* | Taps SOS on home (always visible, one VoiceOver swipe from the top) or "Get help" on a block screen (opens X1 directly, G2). | SO-1, NFR-8 | From any block screen the helplines are shown for **every** module (Step 1); from Home, Gambling → `X1-Gambling`. |
| 2 | User | X2-Running | 10:00 countdown with breathing guide; prompt every 2 min; works offline. | SO-2 | Leaving the app keeps the end time; return → `X2-Resumed`. |
| 3 | User | X3-Ask → X3-Saved | Urge rating 1–5 stored on device; only the **count** of completed sessions may be shared. | SO-2, PR-2 | Skipped → no rating, session still counted. |
| 4 | User | X4-View | Reads the general "why" note and the module note (≤ 1,000 chars, never uploaded). | SO-3 | Empty → `X4-Empty` with "Write one". |
| 5 | App → Backend → Partner | X5-Sent / P7-SOS | Ping: payload sender + timestamp (+ module kind only if the user turns it on, default off); push within 10 s p95: "{name} is having a hard moment and could use a message". | SO-4, NFR-3, PR-5 | Within 10 min of the last ping → `X5-Throttled`. Offline → `X5-Queued`, sent on reconnect (⚙: dropped if older than 1 h, Q7). No partner → button hidden (`X1-Solo`). |
| 6 | User | X6-Default | Gambling: SOS-Spielsucht numbers and links (bundled, verified before release). Spielsperre flow is v1.1. | SO-5 | — |

---

## 11. FL-09 Partner pairing and unpairing

**Goal:** pair in about a minute with a code or link; create the account only now; one partner per user, up to 5 friends per partner; unpairing is always instant for either side at every level, with a plain confirm (PA-5, ✅ Decided 2026-12-04).
**Stories:** ON-5, ON-7, PA-1, PA-2, PA-3, PA-4, PA-5, PA-6, LV-12, PR-4.

```mermaid
flowchart TD
  P1["P1-NoPartner"] -->|Invite partner| AC{"Signed in?"}
  AC -->|no| P2["P2 Sign in<br/>Apple or email link → display name"]
  AC -->|yes| P3
  P2 --> P3["P3-Ready<br/>8-char code + link, 24 h, single use<br/>older invites revoked"]
  P3 -->|share sheet| FR(["Friend gets code / link"])
  FR --> P4["P4 Accept (friend's phone)<br/>sign in if needed"]
  P4 --> V{"Code valid?"}
  V -->|"expired / used / unknown"| P4E["P4-Error (generic)<br/>10 fails/h → P4-RateLimited"]
  V -->|own code| P4S["P4-Self"]
  V -->|"inviter already has a partner"| P4A["P4-AlreadyPaired"]
  V -->|"friend already partner for 5"| P4C["P4-PartnerCap"]
  V -->|ok| P4C2["P4-Confirm 'Be Ana's partner?'"]
  P4C2 --> PAIR["Pairing row created<br/>push inviter: 'Ben is now your partner'"]
  PAIR --> O7["O7-Pairing / O7-Partner<br/>notification pre-prompt"]
  O7 --> MUT{"Inviter also accepts<br/>friend's invite?"}
  MUT -->|yes| P1M["P1-Mutual"]
  MUT -->|no| P1P["P1-Paired"]
  P1P -->|"Unpair (either side)"| WHO{"Any Lockdown module?"}
  WHO -->|no| IMM["P8-Immediate → confirm"]
  WHO -->|yes| LCK["P8-Lockdown → confirm<br/>info: 'Porn stays at Lockdown.'"]
  IMM --> END["Ends now: other side gets a tamper-style alert<br/>(name + time), requests cancelled, access removed"]
  LCK --> END
  END --> AFTER["Lockdown modules without lock period:<br/>need a lock period or lower level<br/>at next edit (LV-12)"]
  END --> CARD["Other side, next Home visit:<br/>M1-UnpairedCard (name, date, time) → Got it"]
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | User | P1-NoPartner | "Invite partner" (or "I have a code" → step 5 as acceptor). | PA-1 | — |
| 2 | User | P2-Choose → P2-DisplayName | Not signed in: Sign in with Apple or email magic link (1 h, single use); then display name 1–30 chars. Nothing else is collected. | ON-5 | Link expired → `P2-LinkExpired` (resend). SIWA cancelled → back to P1. Offline → `P2-Error`. |
| 3 | Backend | P3-Ready | Creates an 8-char code (no ambiguous characters) + universal link, valid 24 h, single use; revokes older unused invites. | PA-1 | Offline → `P3-Offline`. Expired → `P3-Expired` with "New code". |
| 4 | User | P3-Ready → share sheet `[system]` | Share message contains only code, link and display name. | PA-1, PR-1 | — |
| 5 | Partner | P4-Entry → P4-Confirm | Friend opens the link (installs {{APP}} if needed; no Screen Time access required to be a partner) or types the code, signs in, sees "Be {name}'s partner?". | PA-2 | Expired / used / unknown → one generic `P4-Error`; 10 failures in 1 h → `P4-RateLimited` for 1 h. Own code → `P4-Self`. Inviter already paired → `P4-AlreadyPaired` (PA-6). Already partner for 5 users → `P4-PartnerCap`. |
| 6 | Backend | P1-Paired | Pairing row; both see each other's display name; inviter pushed "{name} is now your partner". | PA-2 | — |
| 7 | App | O7-Pairing / O7-Partner | Both sides get the notification pre-prompt once. | ON-7 | Partner denies → `P1-NotificationsOff` persistent warning: requests and alerts will not reach them in time. |
| 8 | Both | P1-Mutual | If the friend also invites back and the original user accepts, pairing is mutual; each direction has its own rules, alerts and unpairing. | PA-3 | — |
| 9 | Partner | P5-Loaded | From now on the partner sees only states, per module (e.g. "Porn: Lockdown") (PA-4, brief D6). | PA-4, ST-4 | — |
| 10 | Partner | P8-Immediate | **Partner unpairs:** ends at once; user gets the tamper-style alert "{name} unpaired from you. You no longer see their modules or alerts."; pending unlock and weakening requests cancelled; RLS removes the partner's access at once. | PA-5, NFR-10 | The user's Lockdown modules without a lock period keep working; the next edit requires a lock period or a lower level (LV-12); M1 shows a banner (⚙). |
| 11 | User | P8-Immediate / P8-Lockdown → P8-Done | **User unpairs:** always immediate after a plain confirm, at every level and also during an active lock period (the lock period keeps running unchanged). With a Lockdown module, `P8-Lockdown` names it as information ("Porn stays at Lockdown."). The partner gets the tamper-style alert (name and time only); open requests are cleared and pending 24 h changes that are invalid without a partner are dropped (P8 says so). No P8-Gated, no M8-Waiting, no P7-WeakeningStarted for unpairing (✅ Decided 2026-12-04). | PA-5, LV-12 | Offline / server error → `P8-Error`, nothing changed. Afterwards the former partner reads it as `M1-UnpairedCard` (step 11a, ✅ Decided 2026-12-04). |
| 11a | Other side | M1-UnpairedCard | **Whoever did not unpair** (user or partner role) sees a one-time card on Home the next time Home loads: "{name} unpaired from you on {date, time}. You no longer see their modules or alerts." "Got it" dismisses it for good. `P7-Unpaired` is delivered as this card, not as a feed row. The person who unpaired sees no card. The server keeps who, what and when only, readable by the recipient alone, deleted after 30 days. | PA-5, PR-1 | Several unpairings → newest card first, one at a time. Not dismissed within 30 days → the server deletes it and the card no longer shows. Offline → the card stays until "Got it" reaches the server. |
| 12 | User | T2-DeleteConfirm | Account deletion is never blocked, even at Lockdown; the partner is told "{name} left {{APP}}" before data is removed. | PR-4 | — |

---

## 12. FL-10 Shield self-check

**Goal:** on every launch (and foreground), confirm that the shields {{APP}} expects are really applied, repair silent failures, and surface what cannot be repaired. Only counts ever leave the device.
**Stories:** TA-5, TA-1, TA-7, MO-7, NFR-7, UR-3, LV-8.

```mermaid
flowchart TD
  L(["App launch / foreground"]) --> AUTH{"Authorisation .approved?"}
  AUTH -->|no| T6["T6-Revoked → FL-07"]
  AUTH -->|yes| EXP["Core: expected state<br/>modules, levels, schedule windows now,<br/>allowance state, active unlocks,<br/>lock periods, web filters"]
  EXP --> OVD{"Overdue items?<br/>unlock / session past expiry,<br/>24 h change due, lock ended"}
  OVD -->|yes| FIX1["Re-shield overdue lifts;<br/>apply due 24 h changes (FL-06)"] --> READ
  OVD -->|no| READ["Read applied state from<br/>ManagedSettingsStore (per module)"]
  READ --> CMP{"Expected == applied?<br/>(≤ 1 s)"}
  CMP -->|yes| OK["M1-Protected · T5-OK"]
  CMP -->|"selection empty / rotated"| RP["M1-NeedsRepick → M3 (MO-7)"]
  CMP -->|mismatch| RE["Re-apply expected settings"] --> RD{"Re-read matches?"}
  RD -->|yes| REP["M1-Repaired banner<br/>local diagnostic count +1"]
  RD -->|no| NP["M1-NotProtected · T5-Failed<br/>steps to fix"]
  REP & NP --> CNT["If paired: only a count in the<br/>next heartbeat (no detail)"]
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | App | — | Runs on launch and on becoming active (and after FL-02 / FL-06 changes). Simulator: same logic against `FakeScreenTimeAdapter`, which can inject mismatches for tests. | TA-5, NFR-6 | — |
| 2 | App | T6-Revoked | Not `.approved` → FL-07; the rest of the check is skipped. | TA-1, TA-7 | — |
| 3 | Core | — | Builds the expected state for "now" (monotonic time, G9): shielded modules inside their windows, allowance state, unlocks still active, lock periods, web filters. | TA-5, LV-8 | Clock changed backwards / forwards → judged by the monotonic reference. |
| 4 | App | — | On every foreground: any `shield.session.<slot>` past its end (Nudge session, Commit open or extension, later a partner unlock) whose Monitor ext callback did not run → re-applied now through `ShieldApplier`, and the session key is cleared; a due 24 h change is applied. Re-applying never touches the `ungoon.web` store (adult filter, gambling list, own sites). | UR-3, LV-11, G11 | — |
| 5 | App | — | Reads the applied state from each module's `ManagedSettingsStore` and compares, within 1 s. | TA-5 | Whether the store's read-back reflects what iOS enforces is **UNVERIFIED** (Q9). |
| 6 | App | M1-NeedsRepick / M2-Error | A stored selection is empty or no longer applies (rotated tokens) → "Needs re-picking", one tap to M3. | MO-7 | — |
| 7 | App | M1-Repaired / T5-Repaired | Mismatch → re-apply → re-read; match → "Protection repaired", local diagnostic count +1. | TA-5, NFR-7 | Beta gate: > 5 % of launches repaired without a known cause blocks a release (NFR-7). |
| 8 | App | M1-NotProtected / T5-Failed | Re-apply fails → module shows "Not protected" with steps to fix. | TA-5 | — |
| 9 | App → Backend | — | Paired: at most a **count** of repairs / failures rides on the next heartbeat; never which module's targets, never tokens. | TA-5, PR-1 | — |

---

## 13. Open questions

| # | Question | Where | Proposed default (**⚙ Flow proposal**) |
|---|---|---|---|
| Q1 | ~~Can a shield template show a live countdown or take text input?~~ **Answered: no** (PF-12) | G3, FL-03, FL-04 | Two-tap pause, "Ready at" text, reason typed in the app (S6) |
| Q2 | ~~Ask for notification permission when the first Commit/Lockdown module is enabled?~~ **Moot** (minimum iOS 26.5, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**): the block screen opens {{APP}} directly; `O7-ShieldHandoff` dropped | FL-01 step 10 | Returns only with slice F |
| Q3 | ~~Lockdown shield has room for 2 buttons, the PRD lists Close, Ask partner and SOS.~~ **Answered 2026-12-05:** Close + "Get help" → X1 (ask partner, urge timer, why, helplines); no submenu (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**) | FL-05 step 1 | — |
| Q4 | Can the Action ext edit `ManagedSettingsStore` and start a `DeviceActivity` schedule itself (Nudge pause on the block screen without opening the app)? **Parked (Step 1b)** | FL-03 | Step 1b spike after Step 1's device test; v1 pauses in the app (S10) |
| Q5 | ~~How long does a Commit open (after reason) last when the allowance is not used up?~~ **10 min**, same as the Nudge session (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**) | FL-04 step 8 | — |
| Q6 | Expiry for a partner weakening request (PRD gives 30 min for unlock requests only). | FL-06 step 4 | 24 h; the user can start "Wait 24 h" at any time instead |
| Q7 | Queued SOS ping sent hours later can alarm a partner needlessly. | FL-08 step 5 | Drop if older than 1 h; tell the user it was not sent |
| Q8 | ~~User unpairing during an active lock period.~~ **Moot** (✅ Decided 2026-12-04: unpairing is always immediate, PA-5) | FL-09 step 11 | Allowed at once; the lock period itself keeps running unchanged |
| Q9 | Does `ManagedSettingsStore` read-back reflect actual enforcement (brief §3 risk 2)? | FL-10 step 5 | Verify on device; add a test-target probe in the beta if not |
| Q10 | DeviceActivity minimum interval (15 min?) for short re-shield timers. | G11 | Answered by design in G11 (schedule starts when the open ends, ≥ 15 min; foreground self-check as safety net); the 15-min value stays **UNVERIFIED** until Step 1 device check 4 (PF-18) |
| Q11 | Mixed edits (add and remove targets in one save). | FL-06 step 1 | Whole save treated as a weakening |
| Q12 | Partner-initiated unpair leaves a user with Lockdown modules but no partner and no lock period. | FL-09 step 10 | Banner on M1; next edit of those modules requires a lock period or lower level (LV-12); shields keep working |
