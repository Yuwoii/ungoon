---
type: prd
status: draft
created: 2026-12-03
updated: 2026-12-15
project: Ungoon
app_name_token: "{{APP}}"
working_name: Ungoon
aliases: ["PRD", "Product Requirements Document", "Ungoon PRD"]
tags: [ungoon, prd, requirements, ios, v1]
---

# 04 PRD: {{APP}} v1 (iPhone)

> [!important] Follows the brief
> This PRD turns [[00 Product Brief]] into buildable, testable requirements. Where the two disagree, **the brief wins** until it is changed there first. Decisions copied from the brief keep their brief ID (D1–D11, F1–F10). Anything this PRD adds beyond the brief is marked **Proposed — owner to confirm**; most concrete numbers below (pause lengths, cooldown steps, caps, timers) fall in that group.
> `{{APP}}` is the product-name token (working value **Ungoon**, brief D1). User-facing copy always uses the token.

> [!warning] Apple Developer account active since 2026-12-03 (brief D4)
> Phase 1 since 2026-12-03. The Simulator and tests still use `FakeScreenTimeAdapter` (NFR-6). Every acceptance criterion that names a Screen Time API (FamilyControls, ManagedSettings, DeviceActivity, shield extensions) can only be **verified on a real device** with a signed build of `project.screentime.yml`: the TestFlight builds, up to build 8 so far. Since build 6 they are built on GitHub Actions macOS runners. The Family Controls (Distribution) entitlement was granted account-wide on 2026-12-03 and the capability is enabled on the 5 App IDs (brief D4). Platform facts marked **UNVERIFIED** come from [[02 Competitor Analysis]] / [[research/platform-facts]] and must be confirmed before they drive a build decision.

> [!info] Identifiers (final, brief D1 ✅ 2026-12-03)
> Bundle ID prefix **`ch.phish.ungoon`** is final. App `ch.phish.ungoon`; extensions `ch.phish.ungoon.ShieldConfiguration`, `ch.phish.ungoon.ShieldAction`, `ch.phish.ungoon.DeviceActivityMonitor`, `ch.phish.ungoon.DeviceActivityReport`; App Group `group.ch.phish.ungoon`. Each of the 5 IDs needs the Family Controls distribution entitlement (brief D4).

**Related:** [[00 Product Brief]] · [[02 Competitor Analysis]] · [[03 Tech Architecture]] · [[05 User Flows]] · [[06 Wireframes]] · [[research/platform-facts]]

> [!info] Platform-fact pass (2026-12-03, after the first draft)
> [[research/platform-facts]] (PF-01 … PF-31 at the time; the note now runs to PF-42) answered several items this PRD first marked UNVERIFIED. Stories that changed cite the PF ID: MO-3 (PF-07), LV-5 / UR-1 / SO-1 (PF-10, PF-12), WB-2 / WB-4 (PF-13), §8 (PF-14), Q5 / Q6 / Q8. The owner approved the brief edits proposed in [[research/platform-facts]] §9 and they were applied to the brief on 2026-12-03.

> [!important] Improvement Round 1, Step 1 (2026-12-05): shield → app flow
> Applied from [[07 Improvement Round 1#Step 1 — Shield → app flow works]]. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: minimum iOS **26.5** (no notification hand-off) · "Get help" is the one secondary button on every block screen and also the way to open a Nudge or Commit target on purpose · the Commit wait runs in {{APP}} and counts only while it is in front · English + German (NFR-9). Changed stories: LV-2, LV-3, LV-4, LV-5, LV-6, LV-7, UR-1, SO-1, SO-3, PR-4, NFR-5, NFR-9. Rule constants (pause 8 s, cooldown curve, 15 characters, 10-min open, 5-min extension, open cap) are **unchanged**.

> [!important] Improvement Round 1, Step 2 (2026-12-05): Home first, partner-only path, fixed 36 h
> Applied from [[07 Improvement Round 1#Step 2 — Home first, partner-only path, fixed 36 h check-in]] (slices 2A–2C). **✅ Decided 2026-12-05 (owner):** Home first, no forced module or timer, a partner-only path; the check-in is **fixed at 36 h** with no setting. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: straight to Home after the intro (option B) · real partner connection **later (Step 2D)** · (a) no silence alert before any blocking is on, (b) an on-phone reminder at last check-in + 30 h. Changed stories: ON-1, ON-2, ON-3, ON-4, ON-6, ON-7, TA-2, TA-3, PA-4, ST-4, PR-1, Q2. New: **ON-8** Supporter-only start (the plan named it "ON-7", which is taken), **TA-3a** check-in reminder, **TA-3b** best-effort background check-in.

> [!important] Improvement Round 1, Step 3 (2026-12-05): one Get help everywhere
> Applied from [[07 Improvement Round 1#Step 3 — One Get help everywhere]] and [[research/round1/get-help]]. **✅ Decided 2026-12-05 (owner):** one consistent "Get help" entry everywhere; "SOS" leaves the UI. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: decision 1 — X3 asks "Did you get through it? Yes, I did / Not this time" plus an optional "weaker / about the same / stronger", replacing the 1–5 score · decision 2 — **all listed helplines** for everyone (SOS Spielsucht, 143, 147, SafeZone.ch, emergency "144 or 112"). Changed stories: SO-1 (now "Get help entry points"), SO-2, SO-3, SO-4, SO-5 (now "Helplines for everyone"), PR-2, PR-4, NFR-3, NFR-4, NFR-8, ON-4. "Ask {partner} to open it" stays **disabled** until Step 2D. Internal names (`sos` Edge Function, `send_sos`, `P7-SOS`) keep "sos"; only user-facing text changes.

> [!important] Improvement Round 1, Step 4 (2026-12-05): website blocking, the parts that do not depend on the VPN question
> Applied from [[07 Improvement Round 1#Step 4 — Website blocking]] and [[research/round1/web-blocking]]. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: decision 2 = **(A)** Swiss legal gambling sites first in the list · 40 list + 10 own sites · the picker header (MO-2) and the honest adult-filter line (WB-1). **Closed 2026-12-13 (owner, question 4.1):** no local VPN; Apple's URL filter later ([[research/platform-facts]] PF-32). Changed stories: MO-2, MO-3, MO-7 (Backlog B1 token refresh), WB-1, WB-2, WB-3, WB-4, LV-10. New: **WB-6** (later, Proposed). Today's TestFlight build blocks **no** gambling sites: the bundled list is empty (verified in code, `FamilyControlsScreenTimeAdapter.swift`); WB-2 fixes that.

> [!important] Improvement Round 1, Step 6 (2026-12-05): photos and videos in your why
> Applied from [[07 Improvement Round 1#Step 6 — Photos and videos in your why]] and [[research/round1/why-media]]. **✅ Decided 2026-12-05 (owner):** why media stays on the device. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: decision 1 = **(a)** why photos and videos stay **only on this phone** (left out of the iPhone / iCloud backup; on a new phone the user adds them again) · decision 2 = **yes to both**: "Delete account" also erases the private on-device journal, and Settings gets "Erase notes and photos on this phone" · the step's defaults: 6 items for the general why, 3 per module, videos ≤ 60 s (longer ones refused), videos start muted, library only (no in-app camera). Changed stories: SO-3, MO-5, PR-2, PR-4. App copy promises only "{{APP}} never uploads your notes, photos or videos" (never "never leaves the phone": the why **text** is still in the normal iPhone backup).

> [!important] Improvement Round 1, Step 5 (2026-12-06): new look "Hearth"
> Applied from [[07 Improvement Round 1#Step 5 — New look]], [[research/round1/visual]] and the [picture board](https://claude.ai/artifact/CaTtxMygRm4bmSoESehnFJ). **✅ Decided 2026-12-06 (owner):** direction **A "Hearth"** (the board's Hearth, not the plan's "Harbour"). **Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn):** a light Mist block screen with a Sage "Close" button (replaces the prep default "solid dark block screen"), the same mark on every block screen, a matching dark app appearance, levels as three dots. Changed: NFR-8 (level = dots + word), NFR-14 (one set, Hearth; candidates B / C kept only for the debug switch), PR-2 (backup wording), MO-4 and WB-4 (copy "never sent to {{APP}}"), Q16 closed. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**, applied here: picks, own sites and Custom labels stay in the normal iPhone / iCloud backup (Mac build-2 question 1, option c).

> [!important] Improvement Round 1, Step 5 prep (2026-12-05): new look, preparation only
> Applied from [[07 Improvement Round 1#Step 5 — New look]] and [[research/round1/visual]]. **Open (owner question 5.1, not decided):** the visual direction (A "Harbour", B "Night Watch", C "Buddy" or a mix; brief D11); no direction is applied to the app (closed 2026-12-06: Hearth, see above). **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: decision 2 = **yes** (Lockdown not red, red only for faults, one ring-mark family for the level symbols) · decision 3 = **no mascot anywhere**. Changed: NFR-8 (contrast by text size, all appearances incl. Increase Contrast, colour never alone, red only for faults). New: **NFR-14** design tokens (one token set shared by the app and the block-screen extension, three candidate sets A/B/C, the TestFlight debug switch). New open question **Q16** (direction).

> [!important] Build 7 two-phone test (2026-12-12): owner decisions and build 8 fixes
> Evidence: repo `docs/log/2026-12-11-build7-phone-test.md`; brief callout "Owner decisions 2026-12-12". **✅ Decided 2026-12-12 (owner):** UR-4 (10-min gap only between **unlock** requests, across all modules; 6 per rolling 24 h unchanged) · WB-6 (iOS greys out the Safari extension switch while a Screen Time web filter is on) · new **WB-7** Safari extension setup prompt · new **UR-7** Requests list (screen P9) · new **PA-7** partner-back request (extends PA-3).
> **Build 8 fixes** (the stories were right, the code was not, unless noted): PA-4 module states are uploaded on every change and right after pairing (build 7 never uploaded them, so the partner page was empty) · MO-2 / LV-9 / TA-4 adding apps is a strengthening and never alerts as "weakened" · UR-3 the requester's waiting screen (S9) refreshes on the result push · the block screen's second button label has enough contrast in light mode (NFR-8) · ON-5 sign-in from Settings › Account continues to "Invite a partner" · PA-1 P3 shows a real error instead of always "You're offline" · PA-5 the P8-Lockdown text as drawn in [[06 Wireframes]].

> [!important] Round 2 (2026-12-13): owner decisions for v1.0
> Source: [[10 Round 2 to release]] (R2-0) and [[11 Squads]] (slice K0). **✅ Decided 2026-12-13 (owner):**
> - **v1.0 is free, Squads included.** No StoreKit and no Pro gate in v1.0 (brief D10). §8 "Pricing" row updated.
> - **Squads are in v1.0:** new **F6b · Epic SQ** (SQ-1 … SQ-16); the §8 Squads row is removed. No separate Squad age gate (Q13).
> - **F5 schedules and allowances (screen M5) come after release:** SC-1, SC-3 and SC-5 are marked "after release"; SC-2, SC-4 and SC-6 stay v1 for what v1.0 already does (every module "Always", daily resets, clock rules for open counts and cooldowns).
> - Changed stories: SC-1 … SC-6 (status), PR-1, PR-4, PR-5, PR-6, Q13; §7 and §8.

> [!important] Squads follow-up (2026-12-15): owner decisions
> **✅ Decided 2026-12-15 (owner):** the squad screen (K1, reader `squad_overview()`) is **live**: check-ins, shared moods, the encouragement line and streaks show as soon as they are stored. **Only pushes** (rough week, cheer, week complete) wait for the 18:00 Europe/Zurich digest ([[11 Squads]] §6 item 4). Also recorded: "Share my streak" default **on** is intended (brief D6's opt-in clause is about the struggling signal; [[11 Squads]] D14), and ending a pairing deletes the requester's per-kind server streak counts ([[11 Squads]] D15). Changed stories: SQ-5, SQ-8, SQ-13, ST-3, PR-6.

> [!important] Legal pack answers (2026-12-15, later): owner decisions
> Source: [[12 Legal and review pack]] (top callout), [[10 Round 2 to release]] R2-9 and R2-13. **✅ Decided 2026-12-15 (owner):** module kinds are shown to a partner **only with an explicit, separate consent**, withdrawable in Settings (legal point L2; our recommendation, adopted); no `squad_stats` upload while "Share my streak" is off ([[11 Squads]] D16); privacy label: Sensitive Info Yes, Other Diagnostic Data Yes, Crash Data No; minimum age = the App Store age rating. **✅ Confirmed 2026-12-15 (owner, batch 5):** the app asks before pairing and once more when a new kind of module is added; without consent the partner still gets alerts but sees only the overall state; a switch in Settings (T7) withdraws it. Details the owner did not see stay marked Proposed in PA-8. Changed stories: PA-4, SQ-13, SQ-16, PR-6. New: **PA-8** (consent to show module kinds). Built in step R2-13.
> **Also ✅ 2026-12-15 (owner, batch 5):** the notification pre-prompt is offered once after a squad is created or joined (ON-7, `O7-Squad`); the erase confirmation in Settings also names the weekly squad answer (PR-4).

---

## 1. Summary

{{APP}} is an iPhone app that helps people cut back on four vices (**social media, gaming, gambling, porn**) plus anything they pick themselves. Each vice is a **module** with its own targets, schedule and **level** (Nudge, Commit, Lockdown; brief D5). Blocking runs on the device through Apple's Screen Time APIs. The deterrent against simply switching it off is **social**: an optional **accountability partner** who approves unlock requests, gets tamper alerts and "hard moment" messages (sent from Get help), and sees only counts, levels, states and timestamps (brief D6, D7).

```mermaid
flowchart LR
  A[Why-first explainer] --> B[Screen Time authorisation<br/>.individual]
  B --> C[Pick modules + targets<br/>FamilyActivityPicker]
  C --> D[Choose level per module<br/>Nudge · Commit · Lockdown]
  D --> E[Schedules + allowances]
  E -.optional.-> F[Pair partner<br/>invite code / link]
  F --> G[Unlock requests · tamper alerts · hard-moment messages]
  D --> H[Streaks per module<br/>counts only leave the device]
```

## 2. Goals and non-goals

| # | Goal | Measured by (**Proposed — owner to confirm**) |
|---|---|---|
| G1 | Fewer unwanted opens of target apps for friends-beta users | Self-reported plus on-device counts (never uploaded per app) after 4 weeks |
| G2 | Lockdown actually holds: no way round it except partner approval, the lock period ending, or a visible tamper event | Zero silent bypasses found in beta; every revocation produces a partner alert (TA-1, TA-3) |
| G3 | Privacy is provable: the backend cannot learn which app or site was involved | Schema review passes PR-1; a backend dump contains no app, site, domain or token data |
| G4 | Store-ready from day one (brief D2) | No private APIs, real privacy policy, account deletion in app |

**Non-goals for v1:** see §8 *Out of scope v1*.

## 3. Personas

| ID | Persona | Notes |
|---|---|---|
| P1 | **User**: wants to cut back on one or more vices | Owner and friends in the closed beta (brief D2) |
| P2 | **Partner**: a trusted friend paired 1:1 with a user; may also be a user (mutual pairing) | Sees only streaks, levels and states (brief D6) |
| P3 | **Solo user**: uses {{APP}} with no partner | Fully supported; Lockdown uses lock periods only (brief D6) |

## 4. Glossary (used word for word)

| Term | Meaning |
|---|---|
| **Module** | One vice: Social, Gaming, Gambling, Porn or Custom. Holds targets, schedule, allowance and level |
| **Targets** | The apps, categories and web domains a module covers, as opaque `ApplicationToken` / `ActivityCategoryToken` / `WebDomainToken` from `FamilyActivityPicker`. Never readable as names by {{APP}} and never uploaded |
| **Level** | Nudge, Commit or Lockdown (brief D5) |
| **Shield** | The Screen Time block screen shown over a target (ManagedSettings + shield extensions) |
| **Lock period** | A user-set Lockdown duration from 1 day to 1 year that cannot be shortened |
| **Weakening** | Any change that makes a module less strict (definition in LV-10) |
| **Unlock request** | A request to the partner to lift a Lockdown shield for a set time |
| **Tamper event** | Screen Time authorisation revoked, device silent past the fixed 36 h heartbeat threshold, or a module weakened |
| **Heartbeat** | A periodic check-in from the device to the backend: timestamp + authorisation state only |
| **Clean day** | A local calendar day on which a module kept its rules (ST-2) |
| **Get help** | The one help screen (X1), reached with the same label from Home, module detail, the weakening gate, Settings and every block screen (SO-1). Replaces the word "SOS" in the UI (2026-12-05) |
| **Urge outcome** | The on-device answer to "Did you get through it?" (Yes, I did / Not this time) plus an optional feeling (weaker / about the same / stronger) after the urge guide (SO-2); never sent |
| **ScreenTimeAdapter** | The protocol that hides every Screen Time call (NFR-6) |

## 5. Component ownership

Every story names the component that **owns the rule** (where the logic lives and is tested):

| Component | What it is | Where tested |
|---|---|---|
| **UngoonCore** | Pure-Swift package (`apps/ios/Packages/UngoonCore`): level rules, cooldown maths, allowance accounting, weakening policy, lock periods, streaks, privacy allowlist of outbound payloads | Swift Testing on Linux (NUC) and macOS |
| **iOS** | The SwiftUI app target: onboarding, settings, partner UI, `ScreenTimeAdapter` implementations | Simulator with `FakeScreenTimeAdapter`; device after D4 |
| **extension** | Shield configuration, shield action and DeviceActivity monitor extensions | Device only (after D4); logic delegated to UngoonCore |
| **backend** | Supabase: Auth, Postgres + RLS, Realtime, Edge Functions (APNs push, watchdog cron) (brief D8) | Supabase CLI local stack + SQL/RLS tests |

---

## 6. User stories by feature

**Priority:** `v1` = in the v1 iOS scope of brief §2; `later` = after v1 (version noted). **IDs are stable**; [[05 User Flows]], [[06 Wireframes]] and [[03 Tech Architecture]] reference them.

### F1 · Epic ON: Onboarding and Screen Time authorisation

#### ON-1 Why-first explainer — v1 · iOS
*As a new user, I want to understand why {{APP}} needs Screen Time access before Apple asks, so that I can grant it with confidence.*
- **Given** a fresh install, **when** I open the app, **then** I see an explainer of **2 pages** that says what {{APP}} does (shield apps and sites) and that **which apps or sites I pick are never sent to {{APP}}** (brief D7; wording changed 2026-12-06 from "never leave my phone", since picks are in the normal iPhone backup, PR-2). Copy: "Apple hands {{APP}} sealed tokens, not app names. The apps and sites you block are never sent to {{APP}}'s servers." (servers, because the app itself does receive the tokens; changed 2026-12-06, review fix), and "Continue" takes me **straight to Home** (✅ Decided 2026-12-05, owner: Home first; option B **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**).
- **Given** first launch, **then** **no authorisation request** is made: no Apple prompt, no module setup and no lock-period timer are forced (`requestAuthorization` call count = 0 until I protect something).
- **Given** I tap "Protect your first app", "+", "Choose apps and sites" or "Turn on" while Screen Time is not approved, **then** a pre-alert (`O2-PreAlert`) with exactly **one** button "Continue" appears, and only that button calls `AuthorizationCenter.requestAuthorization(for: .individual)` (via `ScreenTimeAdapter`); swiping the sheet away returns to Home with nothing saved.
- **Given** the pre-alert, **then** it states honestly that Screen Time access can be switched off in Settings at any time and that a partner would be told (brief D6; avoids an implied guarantee).
- **Given** I finish or skip the intro, or start the supporter path, **then** `onboardingComplete = true` and my first-run choice are stored on the device, so the intro never shows again.

#### ON-2 Request `.individual` authorisation — v1 · iOS
*As a new user, I want to grant Screen Time access in one step, so that blocking can work.*
- **Given** I tap "Continue" on the pre-alert (ON-1), **when** I approve the system prompt, **then** the adapter reports `.approved`, the state is stored locally (including that access was approved once), and I continue with the module I was setting up: target picker, then apply and self-check (ON-6).
- **Given** the prompt returns, **then** the app re-reads the status and treats anything other than `.approved` as "not approved"; it never branches on `.denied` alone ("Don't Allow" may leave `.notDetermined`, forum 747915, **UNVERIFIED**).
- **Given** the request throws (e.g. no network for Apple's Face ID/passcode step, or restrictions on the device), **when** it fails, **then** the error is shown in plain language with "Try again" and is never silently ignored.
- **Given** `FakeScreenTimeAdapter` is active (Simulator/tests), **then** the same flow runs with a fake approve/deny switch (NFR-6).

#### ON-3 Handle denial — v1 · iOS
*As a user who declined, I want to know what still works and how to try again, so that I am not stuck.*
- **Given** I deny the prompt, **when** the app returns, **then** a "Screen Time is off" sheet explains that shields cannot work and how to allow access in iOS Settings, and I land on Home.
- **Given** I denied, **then** the module I was setting up is saved **disabled** as "needs access", Home shows an **amber** "Blocking needs Screen Time access" banner with "Allow…" (not the red revoked banner), and Get help (F9), the "why" note and pairing still work.
- **Given** I later re-enable access, **when** the app becomes active, **then** it detects `.approved` within 1 s of foregrounding and offers to continue the waiting module: O3-Resume while the sheet is still up, otherwise a Home banner "Continue with {Module}" (shown while access is on and a module saved as "needs access" still waits; review fix 2026-12-05).
- **Given** the O3 sheet, **then** the module is saved disabled as soon as O3-Denied appears, and "Not now" on O3-Resume or swiping the sheet away keeps it saved (never lose the user's choice).

#### ON-4 Local-first start, no account needed — v1 · iOS · UngoonCore
*As a solo user, I want to use {{APP}} without an account, so that nothing about me is stored on a server unless I want a partner.*
- **Given** a fresh install, **when** I finish the intro and protect my first module (ON-1 to ON-6), **then** I have not been asked to sign in and **no network request to the backend** has been made (verifiable in a proxy log).
- **Given** I never pair, **then** all features except F6, F7, partner tamper alerts (F8) and "hard moment" messages to the partner (F9) work fully on device (brief D6 "without a partner").
- *Proposed — owner to confirm:* account optional until pairing (the brief does not say when sign-in happens).

#### ON-5 Create an account when pairing — v1 · iOS · backend
*As a user who wants a partner, I want to sign in quickly, so that I can pair.*
- **Given** I start pairing (PA-1/PA-2) without an account, **when** I choose "Continue with Apple" or "Email me a link", **then** a Supabase Auth account is created (brief D8) and I return to the pairing step.
- **Given** I sign in from **Settings › Account** ("Sign in to pair", T2-SignedOut), **when** sign-in and the display name are done, **then** the app continues to "Invite a partner" (P3), as from the Partner tab; it never just closes. (Build 8 fix, 2026-12-12: build 7 closed after the name and never created an invite.)
- **Given** sign-in, **then** the only profile fields collected are a **display name** (1–30 characters, shown to my partner) and the auth identifier; no phone number, contacts or location.
- **Given** a magic link, **then** it expires after 1 h and is single-use (**Proposed — owner to confirm**; Supabase default to verify).

#### ON-6 First module setup from defaults — v1 · iOS · UngoonCore
*As a new user, I want sensible defaults per vice, so that setting up my **first** module takes under 2 minutes.*
- **Given** Home without modules, **then** "Protect your first app" is the top card, with "Add a partner" right under it ("With a partner, Gambling and Porn need no lock period").
- **Given** I add a module (first card or "+"), **then** I pick its kind (Social, Gaming, Gambling, Porn or Custom), then its level, pre-set to the brief's suggested level: Social → Nudge, Gaming → Commit, Gambling → Lockdown, Porn → Lockdown (brief D5); then the Screen Time gate (ON-1, only if not approved), then the target picker.
- **Given** I choose Lockdown without a partner, **then** I get three choices: "Add a partner first", "Set a lock period" (LV-12) or "Lower to Commit". With a partner, this step is skipped.
- **Given** the add-module flow, **then** the module is saved **only after targets are picked** (on denial it is saved disabled as "needs access", ON-3); nothing is saved if I cancel.
- **Given** I finish setting up a module, **then** its shields are applied through the adapter and a self-check (TA-5) confirms them before Home shows it as "Protected".

#### ON-7 Just-in-time notification permission — v1 · iOS
*As a user, I want to be asked for notifications only when they matter, so that the prompt makes sense.*
- **Given** I have not paired and have no allowance, **then** no notification prompt is shown during onboarding or while protecting a module (no notification is needed for block screens on iOS 26.5+, so the old shield hand-off ask is deleted).
- **Given** I pair (PA-2), set an allowance (SC-3) or become someone's partner, **when** that step completes, **then** the system notification prompt appears once, after a one-line explanation with exactly **one** button "Continue" (2026-12-05).
- **Given** I create or join a squad (SQ-1, SQ-3) and the system was never asked for notification permission on this iPhone (`.notDetermined`), **when** the create or join has succeeded, **then** the same one-button pre-prompt is offered **once** (`O7-Squad`, **✅ Decided 2026-12-15**, owner; wording Proposed, [[06 Wireframes]] O7). Already allowed or denied, or a failed create or join → nothing is shown. Swiped away → it is not offered again for squads.
- **Given** I deny notifications as a partner, **then** the partner screen shows a persistent warning that unlock requests and tamper alerts will not reach me in time.

#### ON-8 Supporter-only start — v1 · iOS · backend
*As someone who only wants to support a friend, I want to get to my friend quickly, so that I am not walked through blocking I do not need.* (✅ Decided 2026-12-05, owner: partner-only path; added 2026-12-05.)
- **Given** Home after the intro, **when** I tap "Supporting a friend? Enter a code", **then** I see a code field with a system **Paste** button and "I don't have a code yet"; the pasteboard is never read on appear; the code is trimmed and upper-cased.
- **Given** a valid code, **then** the path is: sign in (ON-5) → "Be {name}'s partner?" (PA-2) → notification pre-prompt (ON-7, one "Continue") → Supporter Home showing my friend.
- **Given** I am only a supporter, **then** I am **never** asked for Screen Time access, see no module UI and no Screen Time banner, send **no heartbeats** and never see the T6 takeover.
- **Given** the Supporter Home, **then** "Get help" is shown (same label and destination as everywhere; it may be drawn smaller, never hidden) and a quiet link "Want help for yourself too? Set up ›" starts ON-6.
- **Given** a user with no modules, **then** they can pair and read their friend's overview (backend test).
- **Given** TestFlight before Step 2D, **then** pairing uses the fake partner service (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: real partner connection later); the build notes say so. *(History: Step 2D shipped in build 6; builds 6–8 use the live partner service.)*

---

### F2 · Epic MO: Modules and targets

#### MO-1 Preset modules plus Custom — v1 · UngoonCore · iOS
*As a user, I want separate modules per vice, so that I can be strict on one and gentle on another.*
- **Given** the module list, **then** it contains exactly Social, Gaming, Gambling, Porn and up to **3** Custom modules (**Proposed — owner to confirm** the Custom count), each with its own targets, schedule, allowance and level (brief D5).
- **Given** a module, **then** its kind is one of the enum values `social | gaming | gambling | porn | custom` and that enum value is the only module descriptor ever sent to the backend (PR-1).

#### MO-2 Pick targets with FamilyActivityPicker — v1 · iOS
*As a user, I want to choose the apps, categories and sites for each module, so that the right things are blocked.*
- **Given** a module, **when** I tap "Choose apps and sites", **then** `FamilyActivityPicker` opens with that module's current selection, and on "Done" the `FamilyActivitySelection` is stored **on device only** (App Group container shared with the extensions).
- **Given** a selection, **then** the app shows only counts ("12 apps, 2 categories, 3 sites") plus Apple's `Label(token)` rendering; {{APP}} code never reads or logs a name or bundle ID.
- **Given** the Porn or Gambling module, **when** the picker opens, **then** its header line explains the Websites list: Porn "Pick apps here. Apple's filter already blocks most adult sites. The Websites list comes from this phone, not from {{APP}}. You can ignore it."; Gambling the same with "{{APP}}'s list already blocks the main Swiss and foreign gambling sites; add others in Web blocking." as its second sentence. Neither sentence claims every site is blocked: the list holds 40 sites (WB-2) and Apple's filter "catches most adult sites, not all" (WB-1) (review fix 2026-12-05). The "already blocks" sentence appears only while that module's adult filter or gambling list is on; with it switched off, only the Websites-list sentence is shown (review fix 2026-12-05). (`FamilyActivityPicker(headerText:footerText:selection:)`; **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**). The plan's draft said the list "only shows sites this phone has visited"; that origin is **UNVERIFIED** ([[research/round1/web-blocking]] claim 22), so the copy says only "comes from this phone".
- **Given** changing targets removes any target, **then** it counts as a weakening (LV-10); adding targets applies immediately, with **no** "weakened" alert (LV-9, TA-4). (Build 8 fix, 2026-12-12: build 7 re-classified an addition as `remove_targets` and the partner got "weakened" three times; the rule was right, the code was wrong.)

#### MO-3 Token cap warning — v1 · UngoonCore · iOS
*As a user, I want a warning before I hit Apple's limit, so that my shields do not fail silently.*
- **Given** Apple's cap of **50 tokens per token type** (applications, categories, web domains; **verified**, PF-07; brief F2) kept as one constant in UngoonCore, **when** any one type in a module's selection reaches **40** tokens, **then** a warning suggests using categories instead of single apps. The count is shown **per type** against exactly 50 (the type with the most picks, e.g. "38 of 50 apps"), never as the sum of all types and never as "about 50".
- **Given** any one type would exceed 50, **when** I tap "Done", **then** the selection is not saved and I see how many items of that type to remove. Whether the cap is shared across named stores is still **UNVERIFIED** (PF-07, field reports only); until a device test, assume it is.
- **Given** the cap constant changes, **then** only UngoonCore changes and its tests cover 39/40/50/51 per type.
- **Given** sites picked in the picker, **then** they are **web-domain tokens** (≤ 50, counted here) and are **separate** from the 50 string entries of the web filter (WB-2, WB-4); the two budgets are never added together (2026-12-05, Step 4).

#### MO-4 Custom module label stays on device — v1 · UngoonCore
*As a user, I want to name a Custom module freely, so that it makes sense to me, without that name leaking.*
- **Given** I name a Custom module (1–24 characters, e.g. "Reddit"), **then** the label is stored on device only and is never sent to {{APP}} (it is in the normal iPhone backup, PR-2); the backend and partner see it as "Custom 1", "Custom 2", "Custom 3". Copy: "The name is never sent to {{APP}}. Your partner sees “Custom 1”." (changed 2026-12-06; was "The name stays on this phone.").
- **Given** any outbound payload, **then** UngoonCore's payload allowlist (PR-1) rejects a free-text module label, and a unit test proves it.

#### MO-5 Disable or delete a module — v1 · UngoonCore · iOS
*As a user, I want to switch a module off, so that I can change my plan, but not on impulse.*
- **Given** a module, **when** I switch it off or delete it, **then** this is a weakening and follows the module's current level (LV-10, LV-11).
- **Given** the change completes, **then** its shields are removed, its streak is frozen (not deleted) and, if paired, the partner gets a "module weakened" alert (TA-4).
- **Given** a module is **deleted** (not just switched off), **then** its why note and its why photos and videos are deleted from the phone too (SO-3; added 2026-12-05, Step 6).

#### MO-6 Overlapping targets — v1 · UngoonCore · extension
*As a user who picked the same app in two modules, I want the stricter rule to win, so that overlap is never a loophole.*
- **Given** a token is in two modules with different levels, **when** the shield appears, **then** the strictest level applies (Lockdown > Commit > Nudge) and the shield names that module.
- **Given** an allowance applies in both, **then** usage counts against both and the shield appears when either runs out. *Proposed — owner to confirm.*

#### MO-7 Recover from rotated or empty tokens — v1 · iOS · extension
*As a user, I want to be told when a selection stops working, so that I can re-pick (brief §3 risk 2: tokens rotate).*
- **Given** the self-check (TA-5) finds a module whose stored selection is empty or no longer applies, **when** I open the app, **then** the module shows "Needs re-picking" and a one-tap path back to MO-2.
- **Given** re-picking a Lockdown module, **then** adding targets back is immediate (strengthening) and does not need partner approval.
- **Given** iOS 26.5+ posts `ManagedSettingsStore.TokenExpiryMessage` while the app runs, **then** the app calls `ManagedSettingsStore.refresh(_:)` for that module's stored tokens, saves them, and re-applies the module through `ShieldApplier`; **when** refreshing fails, **then** the module shows "Re-pick needed" (`M1-NeedsRepick`). A blocked app or site must never silently stop being blocked (Backlog B1, specified 2026-12-05; API verified in Apple's documentation JSON: `static func refresh(_ tokens: inout [ApplicationToken]) throws`, iOS 26.5, accessed 2026-12-05). TestFlight builds log each expiry as a count and date in the Debug list, never token data. *Proposed.*
- **Given** a pending 24 h change or an open "Ask partner" request for that module, **when** its tokens are refreshed, **then** the change is kept (same time, same request) and uses the refreshed tokens; **when** the change picked its own selection, **then** it keeps it and the module shows "Re-pick needed" once it applies. *Proposed (review fix 2026-12-05).*
- **Given** the expiry message may not reach the app (its delivery is **UNVERIFIED**), **then** once a day on a foreground the app refreshes every enabled module's tokens anyway; the Debug list shows such a run only when it changed something ("daily check"). "Changed" is decided on the tokens themselves, not on the stored bytes: when every token comes back as it was, nothing is written, re-applied, re-based or logged (re-encoding the same selection gives different bytes on every launch, which would otherwise look like a change each day and mark modules with an open weakening "Re-pick needed" for nothing; review fix 2026-12-05). *Proposed (review fix 2026-12-05).*

---

### F3 · Epic LV: Levels

#### LV-1 Choose a level per module — v1 · UngoonCore · iOS
*As a user, I want to set Nudge, Commit or Lockdown per module, so that strictness matches the vice.*
- **Given** a module, **then** I can pick one of the three levels, each described in one sentence with the brief's behaviour (brief D5).
- **Given** I pick a stricter level, **then** it applies immediately (LV-9); a weaker level follows LV-10 / LV-11.

#### LV-2 Nudge: pause, then a choice (in the app) — v1 · iOS · extension · UngoonCore
*As a user at Nudge, I want a short pause and a real choice, so that I open the app only when I mean to (one sec PNAS 2023: the dismiss choice mattered most).*
- **Given** a Nudge target is opened, **then** the block screen shows "{Module}: pause first" with **"Close"** (primary) and **"Get help"** (secondary) ([[05 User Flows]] G3).
- **Given** I tap "Get help", **then** {{APP}} opens on Get help (X1-Shield-Nudge) with the top card "Open {Module} after a pause · N opens left today". "Get help" is also the way to open on purpose (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**).
- **Given** I start the pause, **then** {{APP}} shows a breathing pause of **8 s** (S10; **Proposed — owner to confirm**; range 3–30 s, setting per module); "Open for 10 min" stays disabled until it ends. The pause happens in {{APP}}; a pause on the block screen itself is parked (Step 1b).
- **Given** I tap "Open for 10 min", **then** the block is lifted **only for the tapped target** (the whole category if the block came from a category) for a **session of 10 min** (**Proposed**), one open is counted on device, and the block returns by itself when the session ends ([[05 User Flows]] G11). I then open the target from my Home Screen; {{APP}} cannot switch to it for me.
- **Given** I tap "Close", **then** the target closes and a "closed" count is kept on device (for ST and the home screen).

#### LV-3 Nudge: daily open cap — v1 · UngoonCore · extension
*As a user at Nudge, I want a limit on opens per day, so that "Open anyway" is not unlimited.*
- **Given** a Nudge module, **then** it has an open cap of **10 per local day** by default (**Proposed**; range 1–50).
- **Given** I have used all opens, **when** I open a target, **then** the block screen subtitle reads "No opens left today" (still "Close" · "Get help"), and Get help says "No opens left today. It resets at midnight." with **no open button**; with a partner, the card also offers "Ask partner" (UR-1; since Step 2D, build 6).
- **Given** local midnight passes, **then** the count resets to 0 (SC-4).

#### LV-4 Commit: growing cooldown — v1 · UngoonCore · extension
*As a user at Commit, I want each open to cost more waiting, so that repeated opens get harder.*
- **Given** a Commit target, **when** I ask to open it (block screen "Get help" → "Start the wait" in {{APP}}, S6), **then** a cooldown runs in {{APP}} before the reason field appears: **30 s for the first open of the local day, doubled for each further open, capped at 15 min** (30 s, 1 min, 2 min, 4 min, 8 min, 15 min, 15 min …) (**Proposed — owner to confirm**; brief D5 says only "grows each time").
- **Given** a cooldown is running, **then** it counts **only while {{APP}} is in front** (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**); **when** I leave {{APP}} and come back within 10 min, **then** the remaining cooldown continues; after more than 10 min away it restarts at the same step.
- **Given** local midnight, **then** the step resets to the first one.
- **Given** UngoonCore, **then** `cooldown(forOpenIndex:)` is a pure function with tests for indices 0–8.

#### LV-5 Commit: typed reason — v1 · UngoonCore · extension · iOS
*As a user at Commit, I want to type why I am opening, so that I notice what I am doing.*
- **Given** the cooldown ended, **when** I tap "Open", **then** I must type a reason of at least **15 characters** (**Proposed**) before the target opens.
- **Given** the shield UI cannot take text input (fixed template: icon, title, subtitle, 2 buttons, ≤ 3 submenu items since iOS 26.4; **verified**, PF-12), **then** the reason is typed in {{APP}} on **S6**, after the wait: "Get help" opens {{APP}} directly (`.openParentalControlsApp`, PF-10; minimum iOS 26.5, so there is no notification path). The text field shows a live character count; fewer than 15 trimmed characters is refused. On submit {{APP}} lifts the block for 10 min.
- **Given** a reason, **then** it is stored **on device only** with a timestamp, shown back to me in history, and never uploaded (PR-2); it is part of the **private on-device journal** (PR-4).

#### LV-6 Commit: after the allowance is used — v1 · UngoonCore · extension
*As a user at Commit, I want my daily minutes to be a real limit, so that "just one more" costs something.*
- **Given** the module's daily allowance (SC-3) is used up, **when** I open a target, **then** the block screen subtitle says "Today's minutes are used" and the only way in is "Get help" → cooldown (LV-4) + reason (LV-5) in {{APP}} (S6-AllowanceUsed), which grants a **5-min extension** (**Proposed**).
- **Given** I use an extension, **then** the day is not a clean day for that module (ST-2).

#### LV-7 Lockdown: hard shield — v1 · extension · UngoonCore
*As a user at Lockdown, I want a shield with no "open anyway", so that the vice is truly off.*
- **Given** a Lockdown target, **when** it is opened, **then** the block screen "{Module} is locked" shows no open button; it offers "Close" and "Get help". Get help holds "Ask partner" (UR-1, if paired) and the urge tools and helplines (SO-1).
- **Given** an active lock period, **then** the block screen subtitle and Get help show the end date and time ("Locked until 3 Mar, 14:00").
- **Given** neither partner approval nor lock-period end has happened, **then** there is **no** in-app path that removes the shield (brief D5).

#### LV-8 Lockdown: lock period 1 day to 1 year, non-shortenable — v1 · UngoonCore · iOS · extension
*As a user, I want to lock a module for a period I choose, so that my decision holds even when I am tempted.*
- **Given** Lockdown, **when** I set a lock period, **then** I can choose any duration from **1 day to 365 days** (presets 1 d, 7 d, 30 d, 90 d, 1 y plus a custom date); durations outside this range are rejected by UngoonCore.
- **Given** an active lock period, **then** I can **extend** it at any time (immediate), and **cannot shorten, pause or end it**; the UI shows no such control and UngoonCore rejects it (test).
- **Given** the device clock is moved forward (with or without an account, before or after a reboot), **when** the app checks the lock, **then** the end is judged against the **trusted clock**: a device-only monotonic reference that keeps running at real speed and ignores the wall clock; after a reboot a forward jump is only accepted once a trusted time source (server time, or an HTTPS `Date` header from {{APP}}'s own endpoint, no account needed) confirms it. Moving the clock forward therefore never ends a lock early, and moving it back never freezes time. *Proposed — owner to confirm; exact mechanism in [[03 Tech Architecture#5.4 Trusted clock (LV-8, SC-6)]].*
- **Given** a **new** lock period, **then** it starts now (by trusted time) and ends between start + 1 day and now + 365 days; backdated or future-dated periods are rejected. **Given** an extension, **then** the start stays the same and the new end is at most now + 365 days. Stored periods are bounds-checked again when loaded. *Proposed.*
- **Given** the period ends, **then** the module stays at Lockdown with no lock period (it does **not** auto-weaken); if no partner exists the user may then weaken it under LV-11.

#### LV-9 Strengthening is immediate — v1 · UngoonCore
*As a user, I want stricter settings to apply at once, so that I can act in a strong moment.*
- **Given** any change that is not a weakening (higher level, more targets, longer schedule, smaller allowance or cap, longer pause or cooldown, longer lock period), **then** it applies immediately with no delay, approval or alert. A save that only adds targets is a strengthening and sends no partner alert (build 8 fix 2026-12-12, see MO-2).

#### LV-10 Weakening follows the current level — v1 · UngoonCore · iOS
*As a user, I want weakening a module to be at least as hard as using it, so that I cannot undo my plan on impulse (brief D5).*
- **Given** these changes, **then** UngoonCore classifies them as **weakening** (**Proposed — owner to confirm** the list): lower level; disable or delete module; remove targets; raise allowance or open cap; shrink or remove a schedule window; shorten the Nudge pause or the Commit cooldown; turn off a web filter (WB-5); remove one of your own sites (WB-4). Adding an own site or turning a web filter on is a strengthening. Unpairing is **not** a weakening (PA-5, ✅ Decided 2026-12-04).
- **Given** the module is at **Nudge**, **when** I weaken it, **then** I pass the same pause as LV-2 and confirm.
- **Given** the module is at **Commit**, **when** I weaken it, **then** I pass the current cooldown (LV-4, counting as an open: the next cooldown step grows, but nothing is opened and no allowance is used) and type a reason (LV-5).
- **Given** settings that belong to a level the module is **not** currently at (e.g. the Commit allowance while at Lockdown), **then** loosening them is still a weakening and follows the current level, so it cannot be hidden inside a later level change. *Proposed.*
- **Given** the module is at **Lockdown**, **then** LV-11 applies.
- **Given** a paired user, **then** every applied weakening sends a "module weakened" alert to the partner (TA-4).

#### LV-11 Weakening at Lockdown: partner approval or 24 h delay — v1 · UngoonCore · backend · iOS
*As a user at Lockdown, I want weakening to need my partner or a full day, so that a bad hour cannot undo it.*
- **Given** a Lockdown module with **no active lock period**, **when** I request a weakening, **then** I choose "Ask partner" or "Wait 24 h" (brief D5).
- **Given** "Ask partner", **when** the partner approves, **then** the change applies at once; if denied, nothing changes.
- **Given** "Wait 24 h", **then** a pending change is stored with its apply time (now + **24 h**), the partner (if any) is told when it starts, I can cancel it at any time, and it applies automatically when the time has passed and I next open the app or the monitor extension runs.
- **Given** an **active lock period**, **then** no weakening is possible until it ends, by either path; the request screen says so.
- **Given** I asked my partner and closed the request screen, **then** the open request survives closing and relaunching the app: M2 shows a banner "Asked {partner} at {time}." with **View** (re-opens M7-Sent, M7-Denied or M7-Expired) and, while it is pending, **Withdraw request** (M2-RequestSent). ✅ Decided 2026-12-04.
- **Given** a request to my partner is pending or was denied, **when** I choose "Wait 24 hours instead", **then** the request is withdrawn first (only one weakening per module is in flight) and the 24 h wait starts. ✅ Decided 2026-12-04.
- **Given** two pending weakenings for one module, **then** the newer one replaces the older and its 24 h restarts.
- **Given** the module is edited or deleted while a weakening is pending, **then** the pending weakening is **dropped**, never applied over the newer settings (it stores the module it was computed against). When it matures it is re-validated, including LV-12, and dropped if it no longer passes (e.g. after unpairing). *Proposed — owner to confirm.*

#### LV-12 Lockdown without a partner needs a lock period — v1 · UngoonCore · iOS
*As a solo user, I want Lockdown to still mean something, so that I can use it without a partner (brief D6).*
- **Given** no partner, **when** I set a module to Lockdown, **then** I must set a lock period (LV-8) before saving.
- **Given** I unpair while a module is at Lockdown without a lock period, **then** the module stays at Lockdown and requires a lock period or a lower level the next time I edit it (unpairing itself is not gated, PA-5).

---

### F4 · Epic WB: Web blocking (Porn and Gambling)

#### WB-1 Adult web filter for the Porn module — v1 · iOS · extension
*As a user with the Porn module on, I want adult sites blocked in Safari and in-app browsers, so that the vice is covered on the web too.*
- **Given** the Porn module is enabled, **then** `ManagedSettingsStore.webContent.blockedByFilter` is set to Apple's automatic adult filter (`.auto`) via `ScreenTimeAdapter`.
- **Given** a test device, **when** a known adult test domain is opened in Safari, **then** it is blocked; which other browsers and in-app web views the filter covers is recorded in [[research/platform-facts]] PF-13 "Device-test result" (Step 4 on-device check 2: Safari, a private tab, Chrome, Firefox, DuckDuckGo, and links inside Instagram, Telegram and Discord; **UNVERIFIED** until then).
- **Given** the Porn module's web blocking (M2 row and M9), **then** the switch is named **"Apple adult filter"** (the same words as the M2 value; a neutral name, because VoiceOver reads it together with "on" or "off") and the line under it says, only while the filter is on, **"Adult websites: blocked by Apple's filter. Catches most adult sites, not all. Add one it misses below."**; while it is off the line says **"Off. Adult websites are not filtered."** (review fix 2026-12-05: the old switch label "Adult websites: blocked by Apple's filter" was untrue when read with "off"). The copy never claims full coverage (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**). Coverage: *pending the PF-13 device test.*
- **Given** a site blocked by the web filter, **then** the user sees Safari's own "restricted" page (S4-Filter), which has no "Get help"; {{APP}} never promises an {{APP}} block screen for websites.
- **Given** the filter cannot show a Nudge pause (it is a plain block), **then** the web filter is always a hard block whatever the module's level (WB-5).

#### WB-2 Shipped gambling domain list — v1 · iOS · UngoonCore
*As a user with the Gambling module on, I want foreign gambling sites blocked without picking each one, so that the national ban's gap is closed (brief D9b).*
- **Given** the app bundle, **then** it contains `App/Resources/gambling-domains.json` (shared blocklist data, brief D3): a header with `version` (starts at 1), `checked` (date the domains were last checked) and `sources`, and `entries` with `domain` (registrable domain), `priority`, `source` (`licensedCH` · `lotteryCH` · `esbk` · `gespa` · `manual`) and an optional `note`. UngoonCore's `GamblingListLoader` decodes it and normalises every domain through `DomainValidator`. A list that fails to decode or holds fewer than 40 valid domains is a build defect (Debug: assertion; Release: logged, blocking continues with what is valid).
- **Given** the order of the 40 (decision 2 = **(A)**, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**), **then** priority runs: (1) the **licensed Swiss online casinos** on the ESBK page (verified 2026-12-05: 7melons.ch, online.swisscasinos.ch, admiral.ch, casineo.ch, casino777.ch, jackpots.ch, mycasino.ch, pasino.ch, starvegas.ch, swiss4win.ch; https://www.esbk.admin.ch/de/online-spielbanken), (2) **Swisslos and Loterie Romande** online betting and lottery domains, each checked on the operator's own site before it ships (**UNVERIFIED** until checked, plan U24), (3) the largest foreign brands on the ESBK and Gespa lists. Reason: Swiss internet providers block the unlicensed foreign sites on those lists (Art. 86 BGS), unless the phone uses iCloud Private Relay, a VPN or roaming, but never the legal Swiss ones, so those are the gap that matters (PF-28). Every entry records its source; no domain ships unchecked.
- **Given** the Gambling module is enabled, **then** the list is converted to `WebDomain(domain:)` values and added to the web filter (`webContent.blockedByFilter`: the extra-domains set of `.auto` when Porn is also on, otherwise `.specific`). Answered by PF-13 (**partly true**): strings work **only** in `blockedByFilter`, which holds **at most 50** domains; `shield.webDomains` needs picker tokens.
- **Given** the 50-domain filter budget is **shared** by everything string-based (one web store, [[03 Tech Architecture]] §4.4), **then** it is split **40 curated gambling domains + 10 own sites** (WB-4) (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**; was Proposed). UngoonCore picks the 40 by the priority field; the label is **"Swiss gambling sites + top foreign casinos (40)"**, not "Top 40 list". The full ESBK + Gespa lists (4,102 + 1,041 ≈ 5,100 domains, counted 2026-12-05, PF-28) do not fit on iOS v1 (PF-13, PF-14, PF-15); larger lists are WB-6.
- **Given** the list is applied, **then** it is never uploaded and no lookup of a visited domain is ever made to any server (PR-1).

#### WB-3 Blocklist updates through app releases — v1 · iOS
*As a user, I want the list kept current, so that new gambling sites are covered.*
- **Given** v1, **then** the gambling list updates only with app updates; M9 (Gambling) and T7 show the list version and checked date ("List v1 · checked {date}").
- **Given** an app update with a new list version (or an install that applied TestFlight 1's empty list), **when** the app comes to the foreground, **then** the new list replaces the old one in the device filter without any module edit (the applied version is stored next to the web-filter ledger; review fix 2026-12-05).
- **Given** a release build, **then** every list domain is re-checked before the release (still resolves; licensed operators still on the ESBK page) and `checked` is updated; the plan for this check is a NUC script with a source column per domain (Step 4).
- *Later (Proposed — owner to confirm):* a signed list downloaded from a static URL (download only; the device never reports what it checked).

#### WB-4 Custom blocked domains ("your own sites") — v1 · UngoonCore · iOS (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**; was Proposed)
*As a user, I want to add a site the list misses, so that I can close my own loopholes.*
- **Given** the Porn, Gambling or a Custom module, **when** I add a domain such as `example.com`, **then** UngoonCore validates it (registrable domain, no path, max 253 chars) and it joins the shared web filter (WB-2), stored on device only and never sent to {{APP}} (it is in the normal iPhone backup, PR-2). M9's footer says "Sites are never sent to {{APP}}." (changed 2026-12-06; was "Sites stay on this phone.").
- **Given** I type or paste a full address such as `https://example.com/poker`, **then** UngoonCore suggests the registrable domain ("Use example.com?") instead of only rejecting it; IP addresses and `localhost` are rejected.
- **Given** custom domains, **then** at most **10** fit across all modules (the share of the 50-domain filter budget left after the 40 gambling domains; PF-13); adding an 11th is refused with "You can add 10 sites. Remove one first." (`M9-OwnSitesFull`). An own site that is already on the gambling list counts once. Sites picked with `FamilyActivityPicker` are tokens, not custom domains, and count against MO-3 instead.
- **Given** adding an own site, **then** it is a strengthening and applies at once (LV-9); **given** removing one, **then** it is a weakening (LV-10, change kind `remove_custom_domain`).
- **Given** Step 7 (build 5, built 2026-12-09; WB-6), **then** own sites also go into the Safari list, up to **500** across modules: the **first 10 added** stay in the Screen Time filter too (every browser and app) and say "Every browser and app"; the others say "Safari only". A new site never pushes one of the first 10 out. Removing a Safari-only site is a weakening like any other (LV-10 / LV-11; on a paired Lockdown module: wait 24 hours or ask the partner). *This replaces the "adding an 11th is refused" rule above for builds with the Safari list.* Own sites stay on the phone and in the Safari rule file in the App Group, never sent to {{APP}} (PR-1).

#### WB-5 Web filter is hard; turning it off follows the level — v1 · UngoonCore
*As a user, I want switching off web blocking to be as hard as weakening the module, so that it is not a loophole.*
- **Given** a module's web filter, **then** turning it off counts as a weakening of that module and follows LV-10 / LV-11.
- **Given** both Porn and Gambling are on and one is weakened, **then** only that module's domains or adult filter are removed; the other stays applied (test on the combined filter in UngoonCore).

#### WB-6 Big website list in Safari (Step 7) — v1 (build 5) · iOS · extension (✅ owner chose the Safari content blocker 2026-12-07; built 2026-12-09, on TestFlight since build 5 and seen on the owner's iPhone in the build 7 test 2026-12-12; was "Later: large-list URL filter", added 2026-12-05)
*As a user, I want the full Swiss gambling lists and a large adult list blocked, so that the 50-site limit stops mattering, at least in Safari.*
- **Given** an enabled Porn or Gambling module, **then** an on-device Safari content blocker blocks its bundled list (lists v1: gambling 4,817, porn 41,346 domains) plus the user's own sites (WB-4) in **Safari** and the in-app Safari sheet; not in other browsers or inside other apps' web views (PF-41). The Screen Time layer (WB-1, WB-2, the first 10 own sites) is unchanged and stays the hard layer. Detail: [[09 Step 7 Safari blocker]].
- **Given** the Safari list, **then** it blocks **all day** for every enabled module that wants it; module schedules, open sessions and partner grants do not change it (the apps still follow them) (**✅ Decided 2026-12-09**, owner).
- **Given** the porn list, **then** it ships with the build's automatic sort: about 386 big sites confirmed and kept, about 930 unclear names held back; no review by hand (**✅ Decided 2026-12-09**, owner).
- **Given** M9, **then** a "Safari list" row shows Not set up · On · Switched off in Settings · Not working (and Off when no module wants it), a setup sheet opens Safari's extension settings, and "Test now" checks the rules in a visible Safari sheet (after setup and on tap only, never silently).
- **Given** the user turns Safari's main "Allow Extension" switch off while the list is wanted (setup was done), **or** turns on a module that wants the list while that switch is off, **then** the partner is told once ("{name}'s Safari website list was switched off."; no list, site or category) and hears "restored" when it is on again (**✅ Decided 2026-12-09**, owner, for the second case). A fault (rules not loading, state call failed) is shown to the user only. The per-site, Private Browsing and per-profile switches cannot be seen (PF-42) and the copy says so.
- **Given** a Screen Time web filter is active (any enabled module with a web filter, e.g. Gambling at any level, or the Porn adult filter), **then** iOS greys out the Safari extension switches and the user cannot turn the Safari list off (observed on the owner's iPhone in the build 7 test, 2026-12-12; [[09 Step 7 Safari blocker]] §1, §3; that this holds in every iOS version and state is **UNVERIFIED**). The switch-off alert above stays for the case when no web filter is active. **✅ Decided 2026-12-12 (owner):** spec corrected; copy never claims the switch is locked, because it is iOS behaviour {{APP}} does not control.
- **Given** the backend, **then** only the state (`not_set_up` / `on` / `off` / `fault`) rides on the heartbeat (`heartbeats.web_blocker_state`); never a list, site, count or category (PR-1, D7).
- *Later (deferred 2026-12-07):* Apple's URL filter (`NEURLFilterManager`, PF-16) for other browsers and apps, with a private server ([[08 Step 7 URL filter]]); a costed proposal only when it is planned.

#### WB-7 Safari extension setup prompt — v1 (build 8) · iOS (**✅ Decided 2026-12-12**, owner; added 2026-12-12)
*As a user who turns on Porn or Gambling, I want to be taken to the Safari setup right away, so that I do not have to find it inside the module.*
- **Given** I turn on (enable or save for the first time) a module that wants the Safari list (WB-6), **when** the Safari list is "Not set up" or "Switched off in Settings", **then** the app shows the Safari extension setup sheet (`M9-SafariSetup`) **right after** the module is saved, without me opening the module first. (Build 7: the setup sheet was only reachable inside M9.)
- **Given** the setup sheet, **then** "Not now" closes it; the M9 row keeps showing "Not set up" and the sheet is offered again the next time a module that wants the list is turned on. It never appears during onboarding and never blocks saving the module.
- **Given** the Safari list section of M9, **then** it always has a button **"Open Safari extension settings"**, in every state (also "On"), that takes the user as close as iOS allows to {{APP}}'s Safari extension switches. The API is being researched; until then this is behaviour, not an API choice (build 7 uses `openExtensionsSettings`, rate-limited, [[09 Step 7 Safari blocker]] §9.1). When iOS refuses (rate limit), the button says "Try again in a few seconds" instead of doing nothing.
- **Given** the user comes back from Settings, **then** the app re-reads the state, as FL-10 step 10.

---

### F5 · Epic SC: Schedules and allowances

> [!warning] After release (✅ owner 2026-12-13)
> F5's editor (screen M5) and real usage tracking come **after the first App Store release** ([[10 Round 2 to release]] R2-0, R2-4). In v1.0 every module is "Always" (SC-2), Nudge keeps the fixed pause and open cap (LV-2, LV-3), Commit keeps the fixed default allowance, charged at the start of an open until real usage tracking exists ([[07 Improvement Round 1]] callout "Owner decisions 2026-12-06"), and the M2 schedule and allowance rows promise nothing. SC-4 and SC-6 stay v1 for open counts, cooldown steps and streak days.

#### SC-1 Schedule windows per module — after release (was v1; ✅ owner 2026-12-13) · UngoonCore · extension
*As a user, I want a module active only at certain times, so that, for example, gaming is blocked on school nights.*
- **Given** a module, **then** I can set up to **4** windows (**Proposed**), each with days of week and a start and end time, using a `DeviceActivitySchedule` per window in the monitor extension.
- **Given** a window that crosses midnight (22:00–07:00), **then** it is valid and tested in UngoonCore.
- **Given** a window starts or ends, **then** the monitor extension applies or removes that module's shields within **1 min** (device test).

#### SC-2 Always-on by default — v1 · UngoonCore (in v1.0 "Always" is the only schedule; the "narrower is a weakening" part waits for SC-1)
*As a user, I want a new module to protect me all day, so that I do not have to set a schedule first.*
- **Given** a new module, **then** its schedule is "Always" (00:00–24:00, every day) until I change it.
- **Given** Gambling and Porn, **then** "Always" is the suggested setting and changing to anything narrower is a weakening.

#### SC-3 Daily allowance in minutes — after release (was v1; ✅ owner 2026-12-13; v1.0 keeps the fixed default, see the callout above) · UngoonCore · extension
*As a user at Commit, I want a daily time budget, so that I can play a bit without losing the evening.*
- **Given** a Commit module, **then** it has an allowance from **0 to 480 min in 5-min steps**, default **30 min** for Gaming (**Proposed — owner to confirm**).
- **Given** usage reaches the allowance, **when** the monitor's `eventDidReachThreshold` fires, **then** the module's shield is applied within **1 min** and LV-6 takes over.
- **Given** Nudge or Lockdown, **then** no allowance is offered (Nudge uses the open cap, Lockdown has none). *Proposed.*

#### SC-4 Reset at local midnight — v1 · UngoonCore · extension (the "used allowance" part follows SC-3)
*As a user, I want counts and allowances to reset each day, so that each day is a fresh start.*
- **Given** local midnight in the device's current time zone, **then** open counts, cooldown steps and used allowance reset, and the previous day is closed for streaks (ST-2).
- **Given** a time-zone change, **then** the day that is ending keeps its own counts; no day is counted twice or skipped (UngoonCore test across UTC−10…UTC+14).
- **Given** a day has begun, **then** its end is fixed as a trusted instant (local midnight in the time zone of that moment); changing the time zone afterwards never ends it early, and a day that starts at a rollover lasts at least **20 h** of trusted time. *Proposed — owner to confirm.*

#### SC-5 Allowance warning — after release (was v1; ✅ owner 2026-12-13) · extension · iOS
*As a user, I want a heads-up before the allowance ends, so that I can finish my game.*
- **Given** **5 min** of allowance remain, **then** a local notification says so (if notifications are allowed); it names the module, not the app.

#### SC-6 Clock and time-zone tampering — v1 · UngoonCore (the "used allowance" part follows SC-3)
*As a user who wants the rules to hold, I want time tricks not to reset my limits.*
- **Given** the device clock is set back, **when** the app or monitor runs, **then** used allowance, open counts and cooldown steps are not reset until a real midnight has passed by the trusted clock in LV-8. *Proposed — owner to confirm.*
- **Given** the device clock is set forward and then back, **then** trusted time keeps moving at real speed (it never freezes), so sessions, partner grants, cooldowns, pending weakenings and request expiries still end after the real elapsed time.
- **Given** the time zone is changed by hand (e.g. Honolulu → Kiritimati, +24 h), **then** the counters are not reset and the day closes only at its original trusted end (SC-4).

---

### F6 · Epic PA: Partner pairing

#### PA-1 Create an invite — v1 · backend · iOS
*As a user, I want to invite a friend as my partner, so that someone has my back.*
- **Given** I am signed in (ON-5), **when** I tap "Invite partner", **then** the backend creates an invite with an **8-character** code (no ambiguous characters) and a universal link, valid **24 h**, single-use (**Proposed**).
- **Given** the share sheet, **then** the message contains only the code, link and my display name; no module or app information.
- **Given** I create a new invite, **then** older unused invites from me are revoked.
- **Given** creating the invite fails, **then** P3 says why: "You're offline" (`P3-Offline`) only when there is no connection, otherwise a real error with "Try again" (`P3-Error`). (Build 8 fix, 2026-12-12: build 7 always said "You're offline".)

#### PA-2 Accept an invite — v1 · backend · iOS
*As a partner, I want to accept with the code or link, so that pairing takes one minute.*
- **Given** a valid code, **when** I enter it or open the link and sign in, **then** a pairing row is created, both sides see each other's display name, and the inviter gets a push "{name} is now your partner".
- **Given** an expired, used or unknown code, **then** the same generic error is shown for all three (no enumeration), and after **10** failed attempts in 1 h the account is rate-limited for 1 h (attempts are serialised per account so parallel calls cannot overshoot). A global brake (**300** failed attempts per hour across all accounts, **Proposed**) rate-limits everyone, and only verified accounts (Sign in with Apple or confirmed email, not anonymous) may enter codes.
- **Given** I try to pair with myself, **then** it is refused.

#### PA-3 Mutual pairing — v1 · backend · iOS
*As two friends, we want to be each other's partner, so that accountability goes both ways (brief D6).*
- **Given** A is B's partner, **when** B accepts an invite from A, **then** the pairing is mutual and each sees the other in both roles ("My partner" and "I'm partner for").
- **Given** mutual pairing, **then** each direction has its own rules, alerts and unpairing.
- **Given** A and B are paired with A protected and B as partner, **then** B can make it mutual **without a second code** through a partner-back request (PA-7, ✅ Decided 2026-12-12, owner). The code path above keeps working.

#### PA-4 Partner view: states only — v1 · iOS · backend
*As a partner, I want to see how my friend is doing without spying, so that trust is kept (brief D6).*
- **Given** I am someone's partner, **then** I see per module kind: enabled or not, level, lock-period end time if any, current streak and best streak, and the last check-in time with the fixed line "You're alerted if there's no check-in for 36 h" (information only, nothing to change, no timing promised, TA-3b; when the friend has no module on, the line is replaced by "{name} hasn't turned on any modules yet.", because no alert is sent then, TA-3; 2026-12-05); plus open unlock requests and recent tamper events.
- **Given** any partner screen, **then** there is **no** app name, site, domain, category, Custom label, reason text, usage minutes per app or screenshot (PR-1).
- **Given** v1 **and** my consent to show module kinds (PA-8), **then** the partner sees the level **per module** (e.g. "Porn: Lockdown"); there is no other display setting (brief D6, ✅ Decided 2026-12-03; closes Q3). *Since 2026-12-15 (✅ owner, legal point L2) the per-module view needs that consent; without it the partner gets the "overall state only" view below (PA-8).* The partner reads module data only through backend functions. *"Overall state only" view:* the backend already supports it (`profiles.partner_view = overall`: aggregates without module kinds or levels, neutral push wording). Until R2-13 the app always writes `per_module` and shows no toggle; from R2-13 it is the view used without consent (PA-8, **✅ owner 2026-12-15**).
- **Given** a paired user, **then** the app uploads the module states (module kind, enabled, level, lock end; the same fields as above) **on every change** and **right after pairing**, so the partner page is never empty while modules are on; streak counts follow the same rule (ST-4). (Build 8 fix, 2026-12-12: build 7 never uploaded module states, so the partner saw nothing and the 36 h line was hidden.)
- **Given** a new partner, **then** they see only events, requests and counts from the start of the **current** pairing, never an earlier partner's history, and are not pushed about events that happened before they paired.

#### PA-5 Unpair — v1 · backend · UngoonCore · iOS
*As either side, I want to end a pairing, so that I can change partners.*
> [!important] ✅ Decided 2026-12-04 (owner)
> Unpairing is always allowed and immediate for either side at every level, with a plain confirm. There is no LV-11 gate and unpairing is not a weakening. The other person gets a tamper-style alert (name and time only).

- **Given** I am either side (user or partner) and my modules are at any level, **when** I unpair and confirm (P8), **then** the pairing ends at once. If a module is at Lockdown, P8 names it as information only ("Porn stays at Lockdown."); nothing waits for approval or 24 h.
- **Given** unpairing completes, **then** the other person gets a tamper-style push (same thread and category as "protection turned off", TA-1): "{name} unpaired from you. You no longer see their modules or alerts." It carries the name and the time only, never a module, level or change.
- **Given** unpairing completes, **then** pending unlock and weakening requests of that pairing are cancelled, pending 24 h changes that are no longer valid without a partner are dropped (LV-11, LV-12; P8 says so), and the former partner loses access to all my data at once (RLS test).
- **Given** a module at Lockdown without a lock period, **then** it stays at Lockdown after unpairing (LV-12).
- **Given** unpairing completes, **then** the person who did **not** unpair (user or partner role) also gets a one-time in-app card on Home (`M1-UnpairedCard`): "{name} unpaired from you on {date, time}. You no longer see their modules or alerts." with a "Got it" button. "Got it" dismisses it for good. The person who unpaired gets no card.
- **Given** the card exists, **then** the server keeps only who (the display name at that moment), what (`partner_unpaired`) and when; no module, level, app or site data. Only the recipient can read it (also after the pairing ended), and it is deleted 30 days after it was created, dismissed or not (RLS + retention tests).

> [!important] ✅ Decided 2026-12-04 (owner): in-app unpaired card
> The former alert-feed question (persistent `P7-Unpaired`) is closed: the alert is delivered as the one-time Home card `M1-UnpairedCard` for whoever did not unpair, in addition to the tamper-style push. Backend: table `partner_notices` (recipient-only, 30-day retention), RPCs `list_partner_notices` / `dismiss_partner_notice`, written by `end_partnership` in the same transaction ([[03 Tech Architecture]]).

#### PA-6 One partner per user in v1 — v1 · backend · UngoonCore
*As a user, I want one clear partner, so that it is obvious who approves.*
- **Given** I already have a partner, **when** another invite of mine is accepted, **then** it is refused with "You already have a partner"; I must unpair first (PA-5).
- **Given** I am a partner, **then** I can be partner for up to **5** users (**Proposed**).
- *Later:* more partners per user is a candidate Pro feature (brief D10: free tier includes 1 partner).

#### PA-7 Partner-back request ("be my partner too") — v1 (build 8) · backend · iOS (**✅ Decided 2026-12-12**, owner; added 2026-12-12; extends PA-3)
*As a partner, I want to ask my friend to look out for me too, so that we can be mutual without a second code.*
- **Given** A and B are paired with A protected and B as A's partner, and B has no partner yet, **when** B taps **"Ask {A} to be my partner too"** (on P1 or P5), **then** a partner-back request is created, A gets a push "{B} asks you to be their partner too" and the request appears in A's Requests list (UR-7, P9). No code is needed.
- **Given** A taps **Accept**, **then** the pairing becomes mutual (P1-Mutual): B is now protected by A, and each direction keeps its own rules, alerts and unpairing (PA-3). B gets a push "{A} is now your partner". Unpairing one direction never ends the other (PA-5).
- **Given** A taps **Decline**, or **7 days** pass with no answer, or B cancels, **then** the request ends; B sees "Declined" or "Expired" (no reason) and can ask again later. A gets no push when B cancels.
- **Given** a pair, **then** at most **one** open partner-back request exists (either direction); asking again while one is open shows the open one.
- **Given** the usual partner rules, **then** they still apply at Accept: B may have only one partner (PA-6) and A may be partner for at most 5 users; if either fails, Accept is refused with the same messages as `P4-AlreadyPaired` / `P4-PartnerCap`, and nothing changes. The request is also cancelled when A and B unpair.
- **Given** the request, **then** it carries only the two user ids, status and timestamps; no module, level or app data (PR-1, PR-5). The push carries the display name only.

---

#### PA-8 Consent to show module kinds — v1.0 (step R2-13) · iOS · backend (**✅ Decided 2026-12-15**, owner; behaviour confirmed in batch 5. Wording and the points marked Proposed are ours)
*As a user, I want to decide myself whether my partner sees what I am working on, so that sensitive data is shared only with my explicit consent ([[12 Legal and review pack]] §1 L2).*
**Confirmed by the owner (✅ 2026-12-15)**
- **Given** I ask someone to be my partner (P1 "Invite partner" before P3 makes the code, or a PA-7 partner-back request), **then** before pairing a separate consent screen (P10-Ask) asks whether my partner may see which areas I am working on (the module kinds, for example "Gambling: Lockdown"). Pairing goes on either way.
- **Given** I say no, do not answer, or withdraw, **then** my partner still gets alerts and requests but sees only the overall state (`profiles.partner_view = 'overall'`).
- **Given** I said yes and add a module of a **new kind**, **then** the app asks once more (P10-NewKind) before that kind is shown.
- **Given** Settings → Privacy (T7), **then** a switch "Show module kinds to {partner}" withdraws the consent at once.

**Rules to build it (Proposed — owner to confirm; exact EN and DE copy in [[06 Wireframes]] P10, T7, P6, P7)**
1. **Invariant:** `partner_view` is `per_module` only while I said yes **and** every kind on the server is one I said yes to. Everything else is `overall`: no answer, no local record of an answer (new phone, reinstall), a failed write. The phone keeps the answer and the list of agreed kinds; nothing new is stored on the server.
2. **People already paired before the update never consented.** The R2-13 migration sets **every** profile to `overall` and makes `overall` the default; the app also writes `overall` at its first launch after the update if it has no recorded answer, before any upload. They then see P10-Ask once (variant "after the update"). No yes = overall, with no end date. The partner is not told; their page simply changes to `P5-OverallOnly`.
3. **What a yes covers:** **only** the kinds listed on the sheet. P10-Ask lists every module that would be uploaded (on or off) and, when already paired, also kinds without a module here that earlier requests or alerts of this pairing name ("Porn (earlier requests and alerts)"; read from the server with `my_partner_sharing()`). A kind no sheet named keeps the view at `overall` until P10-NewKind has asked. For the listed kinds it covers their levels, lock ends and streaks, and also requests and alerts since the pairing began (P10-Ask says so when already paired). The three Custom modules are one kind; their names are never sent (PR-1).
4. **New kind:** the module is protected on the phone at once; consent never delays blocking. Before the new kind is uploaded the app writes `overall`, then uploads, then asks. "Show" → `per_module` again. "Stop showing kinds" → stays `overall` for all kinds. Closed without an answer → stays `overall`, and the sheet returns the next time the app opens. If `overall` cannot be written, nothing of the new kind is uploaded (retried as in PA-4).
5. **Whose consent, how long:** one answer per partner. It ends when the pairing ends, whoever ended it (`end_partnership` sets `overall`; the app forgets the answer). Each tap on "Invite partner" asks again; "New code" for an expired invite does not. In a mutual pairing each person decides only about their own modules.
6. **Without consent the partner sees** (P5-OverallOnly): protected or not, how many modules are on, the best streak, last check-in with the 36 h line, 7/30-day request counts without kinds, open requests and alerts. **Never** a kind, slot, level, lock end, per-module streak or what exactly was changed.
7. **Pushes, requests and alerts without consent** say "a module": unlock request "{name} asks to unlock a module for 15 min" (minutes and the preset reason stay), change request "{name} asks to make a module less strict.", weakening "{name} made a module less strict.", hard moment "{name} is having a hard moment.". "Safari website list was switched off" hints at the kind, so it becomes "{name} made a module less strict." Protection off, silent phone, back online, restored and unpaired never carry a kind and stay as they are, with one exception: after a Safari list switch-off without consent there is no "restored" push and no end time, because either would reveal what it was. A weakening alert that cannot go out yet (the view is not stored) is kept on the phone (at most 50) and sent after the next stored view; it is dropped when the pairing ends. Protection off is never held back.
8. **The server decides, at the moment of reading or sending:** the partner's phone never receives a hidden kind. This includes open requests (today they leak the kind, see [[03 Tech Architecture]] §7) and the reply to Approve / Deny. Module states and per-kind streaks are still uploaded to my own rows while paired (PA-4, ST-3); the partner's reads drop the kind.
9. **Withdrawing** works for the future: the partner's next refresh has no kinds and their app drops its saved copy. Notifications already delivered cannot be taken back.
10. **Offline or server error:** inviting → the choice must be stored first, otherwise P10-Ask stays open with "Couldn't save it. Try again." and no invite is made. A yes elsewhere counts only once it is stored; until then `overall`. A no or a withdrawal is kept on the phone and retried until stored; meanwhile no module states or streaks are uploaded and T7 says it is not saved yet. Retries: after 2, 6 and 20 s, then at every refresh. **Two phones, one account:** a withdrawal on one phone counts on the other at its next refresh. A yes on one phone can show kinds the other phone uploads until that phone's next refresh, which closes the view again (known limit, **✅ accepted for v1.0 by the owner 2026-12-16**; closing it fully needs a server check on every upload).
11. **My own screens tell the truth:** S8 "{partner} sees: …" and the T4 preview use the "a module" wording while consent is missing, and the Custom name hint drops "Your partner sees …".
- *Open for legal review (L2):* the server still stores my module kinds in my own rows while I am paired (to route requests per module); only the partner's read drops them. Whether a consent record (time, text version) must be stored is open; a new column would need PR-1's allowlist.

### F6b · Epic SQ: Squads

> [!success] ✅ Decided 2026-12-13 (owner): Squads in v1.0, free, no separate age gate
> Squads move before the first App Store release (overrides the old §8 row "v1.1 … stub only"). They are free in v1.0 (no Pro gate) and follow the app's own minimum age (no Squad age confirm). Full design, data model and reasons: [[11 Squads]]. Screens K1–K6 and flow FL-11: [[05 User Flows]]. Group challenges are **not** in v1.0 (default; the one Squads owner question, asked when step R2-11 is next).

All stories below: **v1 (v1.0) · backend · iOS** unless noted. A squad has 3–8 members; each user is in at most one squad.

#### SQ-1 Create a squad — v1 · backend · iOS
*As a user, I want to start a small group of friends, so that we can keep each other going.*
- **Given** I am signed in and not anonymous (ON-5) and in no squad, **when** I tap "Start a squad" on K2, **then** a Forming squad exists with me as owner.
- **Given** I am in a squad, **then** "Start a squad" is hidden. **Given** I have no account, **then** P2 runs first.
- **Given** a squad, **then** it has no name or other free text; the app shows "{owner}'s squad".

#### SQ-2 Invite to a squad — v1 · backend · iOS
*As a squad member, I want to invite a friend, so that the squad can grow.*
- **Given** any member of a squad where members + open codes < 8, **when** they tap Invite (K3), **then** the backend returns an 8-character code (PA-1 alphabet) and a link, valid 24 h, single use, stored as a sha256 hash only.
- **Given** a squad, **then** at most 3 codes are open at once, and codes are unique across partner and squad invites.
- **Given** members + open codes = 8, **then** K3 shows `K3-Full` and no code is made.

#### SQ-3 Join with a code — v1 · backend · iOS
*As a friend, I want to join with the code, so that joining takes a minute.*
- **Given** a code, **when** I enter it on P4, **then** the lookup says whether it is a partner or a squad code; for a squad code I see only "{inviter} invites you to their squad" and the K2 shared-data list (`P4-Squad`), never the member count.
- **Given** an expired, used or full code, a removal from that squad in the last 30 days, or a block in either direction, **then** I see the one generic `P4-Error` (no enumeration). Failed tries count against the PA-2 brakes (10 per hour per account, 300 per hour overall).
- **Given** I am already in a squad, **then** `P4-InSquad` (checked on the phone first, enforced on the server).
- **Given** I join, **then** every existing member gets `push.squad_member_joined` (name only).

#### SQ-4 Forming and Active — v1 · backend · UngoonCore · iOS
*As a member, I want the squad to start properly once enough people are in.*
- **Given** fewer than 3 members, **then** the squad is Forming: names and "Invite {n} more" only, no stats.
- **Given** the third member joins, **then** the squad is Active from the current week.
- **Given** it drops below 3 again, **then** it is Forming and its squad streak is frozen, not broken.

#### SQ-5 What members see — v1 · backend · iOS
*As a member, I want to see how my friends are doing without seeing their vices.*
- **Given** K1 is opened, refreshed or reached from a push, **then** it shows the **current** state from the server, not a daily snapshot (✅ Decided 2026-12-15, owner). Only squad **pushes** wait for the 18:00 digest (SQ-7, SQ-8, SQ-9).
- **Given** K1, **then** per member I see only: display name, role, "Weekly check-in ✓ / not yet", the mood (SQ-6), the overall streak, and "could use some encouragement this week" (SQ-8). Sorted by name. This is enforced in the server reader, not only in the view.
- **Given** a member's overall streak is older than 7 days or not shared (SQ-13), **then** it shows "—". *The 7 days are deliberate and differ from ST-4's 36 h partner rule: squads are a weekly ritual, not a tamper channel.*
- **Given** any squad screen or squad push, **then** it **never** shows a module kind, slot, level, lock end, modules-on count, protection or authorisation state, heartbeat or "active", unlocks, tamper events, "hard moment" messages, any time of day, or anything from before my join week (PR-1).

#### SQ-6 Weekly check-in — v1 · backend · UngoonCore · iOS
*As a member, I want a small weekly ritual, so that the squad stays in touch without effort.*
- **Given** K4, **then** I answer Good / Mixed / Rough / Just checking in, once per ISO week, changeable within the week. It is always called "**Weekly** check-in" (never confused with the 36 h check-in, TA-3).
- **Given** an answer, **then** it is stored as `week_start` (a Monday), never a time, and the server accepts only the current ISO week ±1 day against its own clock.
- **Given** my "Let my squad see my weekly answer" switch is off, **then** the server stores only that I checked in, **without** the mood; my own answer stays on the phone.
- **Given** a member shared their mood, **then** I see it only after I answered this week myself.
- **Given** Sunday 18:00 local time and no answer this week, **then** a local notification reminds me (no server involved).

#### SQ-7 Squad streak — v1 · backend · UngoonCore
*As a squad, we want a shared streak, so that showing up together counts.*
- **Given** an Active squad, **then** its streak counts consecutive ISO weeks in which every member who was in the squad since that Monday did the Weekly check-in. A relapse never breaks it.
- **Given** the last required member answers, or a leave or remove completes the week, **then** the streak goes up exactly once for that week and each member gets one `push.squad_week_complete` with the week count in the next 18:00 digest.
- **Given** a week was missed, **then** the streak shows 0 from the following week. Members who joined during week W are exempt for W.

#### SQ-8 Rough-week signal — v1 · backend · iOS (opt-in, default off)
*As a member having a hard week, I want my squad to know, only if I choose.*
- **Given** the signal is on and I answer Rough, **then** the other members get one `push.squad_rough_week` that week, in the 18:00 digest, and K1 shows "could use some encouragement this week" next to my name **as soon as my answer is stored** (live screen, ✅ 2026-12-15; only the push waits).
- **Given** I turn it off, **then** my stored mood for the current and the previous week is cleared at once and the flag disappears. Turning it on applies from my next answer.
- **Given** resets, unlocks, silence or "hard moment" messages, **then** the signal is **never** derived from them. `send_sos` and Get help are unchanged (SO-4).

#### SQ-9 Cheer — v1 · backend · iOS
- **Given** a member sheet (K5), **when** I tap Cheer, **then** that member gets one preset `push.squad_cheer` (my name only) in the 18:00 digest.
- **Given** limits, **then** 1 cheer per sender→recipient per day and 20 per squad per day; above that `K5-CheerLimit`.

#### SQ-10 Leave — v1 · backend · iOS
- **Given** I leave (K6), **then** it is silent and immediate; my check-ins, cheers, squad stats and squad push rows (as subject or recipient) are deleted.
- **Given** the owner leaves, **then** the member with the earliest join becomes owner; **given** the last member leaves, **then** the squad is deleted.
- **Given** account deletion (PR-4), **then** this runs first.

#### SQ-11 Remove (owner) — v1 · backend · iOS
- **Given** I am the owner, **when** I remove a member (K5), **then** they lose access at once (as PA-5), get the neutral `push.squad_removed` at once, and cannot rejoin that squad for 30 days.

#### SQ-12 Block and report — v1 · backend · iOS
- **Given** I block someone, **then** neither of us can join a squad the other is in (generic error), the blocked person is not told, and I am offered "Leave the squad".
- **Given** I report, **then** Mail opens to the published support address with opaque ids only; T7 and the store listing show that contact (App Review 1.2).

#### SQ-13 Share my streak — v1 · iOS · backend
- **Given** a new member, **then** "Share my streak" is on (brief D6 "shared streaks"). Turning it off hides my number from the squad at once.
- **Given** "Share my streak" is off, **then** the app does not upload my squad stats (SQ-16); **when** I switch it back on, **then** it publishes them at once (✅ Decided 2026-12-15, owner adopted our recommendation; [[11 Squads]] D16).
- *Default on is intended (✅ Decided 2026-12-15, owner): brief D6's "only if the person opts in" applies to the "who's struggling" signal (SQ-8, default off), not to the streak number ([[11 Squads]] D14).*

#### SQ-14 No partner powers — v1 · backend · UngoonCore
- **Given** a squad, **then** it never approves unlocks or weakening and never gets tamper, silence or "hard moment" alerts (D5, D6). Squads never change a partnership (PA-6 stays 1:1).
- **Given** my partner is also in my squad, **then** in the squad they see only what SQ-5 allows (a strict subset of P5).

#### SQ-15 Account delete and export — v1 · backend
- **Given** "Delete account", **then** SQ-10 runs, and no squad row or squad push row refers to me afterwards. `squads.created_by` is set to null instead of deleting the squad for everyone.
- **Given** "Export my data", **then** it includes my membership, my check-ins (incl. whether the rough push went out), my sharing switches, my squad stats, invites I created (without hashes), blocks **I** made, and counts of cheers sent and received. Blocks made **against** me are never exported, because that would reveal them.

#### SQ-16 Squad stats upload — v1 · UngoonCore · iOS · backend
- **Given** I am in a squad, **then** the app calls `publish_squad_stats(current, best, as_of)` with my overall current and best streak (the highest current streak across all my modules, as in the partner "overall" view) and its date: after joining, at every day close (the same hook as ST-3's upload), once per launch and right after "Share my streak" is switched on. No module kind. **Only while "Share my streak" is on** (SQ-13, [[11 Squads]] D16).
- **Given** I am in no squad, **then** the server refuses it. Squad-only users never upload per-kind streaks (ST-3 stays paired users only).

---

### F7 · Epic UR: Unlock requests

#### UR-1 Send an unlock request — v1 · iOS · extension · backend
*As a user at Lockdown, I want to ask my partner to open a target for a short time, so that I have a legitimate way in.*
- **Given** a Lockdown shield (or a Nudge cap / Commit "allowance used" shield) and a partner, **when** I tap "Get help" and then "Ask {partner} to open it" on Get help (X1-Shield-Lockdown-Paired; live since build 6, Step 2D; before that it was shown disabled with "Partner requests arrive in a later build"), **then** I pick a duration (**5, 15, 30 or 60 min**; default 15) and an optional **preset** reason ("Work", "Talking to someone", "Other") (**Proposed**), and the request is sent.
- **Given** the request, **then** its payload is only: module kind or slot, requested minutes, preset reason code and timestamps. **No target, app, site or free text** (PR-1, PR-2).
- **Given** the shield action extension cannot make network calls (**UNVERIFIED**, Q7), **then** the request is always sent by {{APP}}, which the block screen opens directly through "Get help" (PF-10, minimum iOS 26.5; [[05 User Flows]] G2).

#### UR-2 Partner approves or denies — v1 · backend · iOS
*As a partner, I want to answer from the notification, so that it takes seconds.*
- **Given** a request, **when** the backend receives it, **then** the partner gets an APNs push "{name} asks to unlock Gaming for 15 min" within **10 s p95** (NFR-3), with actions **Approve**, **Deny** and **Approve for…** (5/15/30/60 min).
- **Given** I approve, **then** the backend stores the decision, the approved minutes and the approver, and pushes the result to the user.
- **Given** I deny, **then** the user sees "Denied" and the shield stays.

#### UR-3 Apply an approval and re-shield on expiry — v1 · iOS · extension · UngoonCore
*As a user, I want the target opened only for the approved time, so that an approval is not a permanent hole.*
- **Given** an approval, **when** the app receives it (push tap, foreground or Realtime), **then** it verifies the approval **from the backend** (not from push content alone), lifts the shield for that module's targets and schedules a one-off `DeviceActivitySchedule` that re-applies the shield at expiry.
- **Given** the result push (approved or denied) arrives while {{APP}} is in front, **then** the requester's waiting screen (S9) re-reads the request and changes at once, not at the next poll. (Build 8 fix, 2026-12-12: build 7 waited for a 20 s poll, 10–15 s after the push.)
- **Given** the approved time ends, **then** the shield is back within **1 min** even if the app is not running (monitor extension; device test).
- **Given** an approval older than **10 min** that was never applied, **then** it expires unused. *Proposed.*
- **Given** an approval is applied, **then** the approved minutes run from the **trusted apply time** and the target is never open longer than approved; an approval whose timestamp is more than **2 min** ahead of trusted time is refused, and an approval for another module is ignored. *Proposed.*

#### UR-4 Request limits and expiry — v1 · backend · UngoonCore
*As a partner, I want not to be spammed, so that I keep answering.*
- **Given** a module, **then** at most **1** pending request exists; a new one replaces it.
- **Given** a request unanswered for **30 min**, **then** it expires and the user is told "No answer". (**Proposed**)
- **Given** a user, **then** at most **6** requests in any **rolling 24 h** across all modules (unlock and weakening requests together; kept by the owner 2026-12-12; a rolling window means the server never needs the user's time zone).
- **Given** an **unlock (access) request** (UR-1), **then** at least **10 min** must pass since my previous **unlock** request, across all modules (✅ Decided 2026-12-12, owner; was "between requests", Proposed). **Weakening requests** (LV-11 "Ask partner", changes within a module) have **no** 10-min gap and do not start one; they still count toward the 6 and the 1-pending-per-module rule. (Build 7 refused an unlock request for Gambling ~10 min after one for Social, as specced then.)
- **Given** the limits, **then** they are enforced by the backend (authoritative) and mirrored with the same window in UngoonCore for the UI, so both agree on when the limit is reached. The "limit reached" screen shows when the next request is possible (oldest request in the window + 24 h, or for the unlock gap: my last unlock request + 10 min).

#### UR-5 Partner unreachable — v1 · iOS
*As a user, I want to know what to do when my partner does not answer, so that I am not left guessing.*
- **Given** a request expired or the device is offline, **then** Get help (X1) offers the urge tools (SO-1) and, if no lock period is active, the 24 h weakening path (LV-11). There is **no** auto-approve.

#### UR-6 Unlock history as counts — v1 · UngoonCore · backend · iOS
*As a user and partner, we want to see how often unlocks happen, so that we can talk about patterns.*
- **Given** the partner view, **then** it shows per module kind the number of requests, approvals and denials for the last 7 and 30 days.
- **Given** the user, **then** the app shows the same counts plus the on-device reasons (LV-5) that never leave the phone.

#### UR-7 Requests list — v1 (build 8) · iOS · backend (**✅ Decided 2026-12-12**, owner; added 2026-12-12)
*As a partner or a protected user, I want one place with everything that is waiting, so that no request is missed.*
- **Given** the Partner tab, **then** it has a **"Requests"** entry (screen P9) and the tab shows a **badge** with the number of open items I must answer (incoming unlock, weakening and partner-back requests); my own waiting requests do not count toward the badge.
- **Given** I am someone's partner, **then** P9 lists under **"To answer"** every pending incoming unlock request (UR-1) and weakening request (LV-11), newest first, as "{name} · {module kind} · {minutes or change} · expires {time}"; tapping one opens the existing decision screen (P6-Unlock / P6-Weakening). Incoming partner-back requests (PA-7) are listed there too, with Accept and Decline.
- **Given** I am the protected user, **then** P9 lists under **"Mine"** my own open requests with their status (waiting, approved and not yet applied, expiring at …); tapping an unlock request opens S9, a weakening request opens M7-Sent, and a partner-back request I sent shows "Waiting for {A}" with Cancel.
- **Given** nothing is open, **then** P9 shows the empty state "Nothing waiting. Requests from {partner} and your own show up here." (`P9-Empty`).
- **Given** a push about a request, an answer or an expiry, **then** the list and the badge refresh at once; items that were answered on another device or expired disappear (P6-Answered / P6-Expired rules).
- **Given** the list, **then** it shows only what the request already carries (display name, module kind, minutes, level change, times); never an app, site, Custom label or reason text beyond the preset reason (PR-1, PR-2).

---

### F8 · Epic TA: Tamper alerts

#### TA-1 Detect revoked authorisation — v1 · iOS · extension · backend
*As a partner, I want to know if Screen Time access was switched off, so that the deterrent is real (brief §3 risk 3).*
- **Given** the app launches or becomes active, **when** `ScreenTimeAdapter.authorizationStatus` is not `.approved` but was before, **then** a `tamper_event` of type `authorization_revoked` is sent with a timestamp, and the partner is pushed "{name}'s protection was switched off".
- **Given** the device is offline, **then** the event is queued and sent on the next connection, with the original timestamp.
- **Given** the monitor extension can observe the status (**UNVERIFIED**), **then** it records the change for the next app launch.

#### TA-2 Heartbeat — v1 · iOS · extension · backend
*As a partner, I want the device to check in regularly, so that silence can mean the app was deleted.*
- **Given** a paired user, **then** a heartbeat is sent on app launch, on foreground (at most once per 15 min), from `BGAppRefreshTask` (best effort, TA-3b) and, if the monitor extension can reach the network (**UNVERIFIED**), at each daily interval start.
- **Given** a heartbeat, **then** its payload is exactly: user id (from auth), an opaque per-install device id (a random UUID made by {{APP}}, not a hardware id; one row per device is kept and overwritten), timestamp, authorisation state (`approved | denied | notDetermined`), app version, a count of enabled modules per level, and the TA-5 self-check counts (shield entries expected and applied, numbers only). Nothing else (PR-1; columns in [[03 Tech Architecture]] §6.3).

#### TA-3 Silence watchdog — v1 · backend
*As a partner, I want an alert when the device goes quiet, so that deleting the app is not invisible (brief F8).*
- **Given** an Edge Function cron runs every **15 min**, **when** a paired user's last heartbeat is older than **36 h**, **then** the partner gets one push "{name}'s phone hasn't checked in for 36 h. The app may have been removed", worded as possible, not certain.
- **Given** the threshold, **then** it is **fixed at 36 h** and **not user-changeable** (✅ Decided 2026-12-05, owner; replaces the 24 / 36 / 48 / 72 h choice of 2026-12-03, brief D6): a daily check-in plus 12 h grace, chosen because iOS background refresh is not guaranteed. There is no setting in the app, and **the server rejects any change** (the column only accepts 36 and signed-in users have no write grant on it). The partner sees it as information that describes the alert, not the phone's behaviour (TA-3b): "You're alerted if there's no check-in for 36 h" (review fix 2026-12-05; was "{name}'s phone checks in at least every 36 h", which promised timing). While the friend has 0 enabled modules (decision 3a below) the line is hidden or replaced by "{name} hasn't turned on any modules yet.". The old "raise is a weakening" rule and the `threshold_raised` alert are dormant.
- **Given** a paired user whose **newest heartbeat reports 0 enabled modules**, **then** no silence alert is sent (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**, decision 3a: no "hasn't checked in" alert before any blocking is on). A user who has never sent a heartbeat since pairing is still alerted at 36 h. Turning modules off already alerts the partner (TA-4), and a test confirms those events still fire.
- **Given** an alert was sent, **then** no further silence alert is sent until a new heartbeat arrives (one alert per silence episode); when it arrives, the partner gets "{name} is back online".

#### TA-3a Check-in reminder on the phone — v1 · iOS
*As a paired user, I want a nudge before my partner is alarmed, so that not opening the app for a day and a half does not send a false alarm.* (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**, decision 3b; added 2026-12-05.)
- **Given** I am paired and notifications are allowed, **when** a heartbeat succeeds, **then** the app replaces one pending local notification (`ungoon.checkin-reminder`) at **last heartbeat + 30 h**: "Open {{APP}} so {partner} knows you're okay." It names no app or module (D7, PR-5).
- **Given** the reminder, **then** it is replaced, never duplicated; none is scheduled when I am unpaired or notifications are denied; it is cancelled when I unpair.
- **Given** my latest heartbeat reports **0 enabled modules**, **then** no reminder is scheduled and a pending one is cancelled: the watchdog never alerts my partner then (TA-3, decision 3a), so the reminder would be a false nag (review fix 2026-12-05).
- **Given** a TestFlight build, **then** the hidden Debug row "Check-in reminder after 2 min" shortens it for the device check.

#### TA-3b Best-effort background check-in — v1 · iOS
*As a paired user, I want the phone to check in even when I do not open the app, so that false alarms are rarer.* (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**, decision 3b; added 2026-12-05.)
- **Given** the app goes to the foreground, **then** it requests a `BGAppRefreshTask` (`ch.phish.ungoon.heartbeat`) with `earliestBeginDate` about now + 8 h; when it runs, it sends a heartbeat (TA-2) and requests the next run.
- **Given** the task runs while the phone is locked and the stored state cannot be read (complete file protection), **then** nothing is sent, but the next run is still requested, so one locked run does not end the background check-ins (review fix 2026-12-05). The heartbeat from a cold background launch reports the last self-check counts kept on the device, not 0 / 0.
- **Given** any copy about check-ins, **then** it never promises timing: Apple guarantees only that the task "won't begin sooner" (verified, https://developer.apple.com/documentation/backgroundtasks/bgtaskrequest/earliestbegindate, accessed 2026-12-05); Low Power Mode, force-quit or Background App Refresh off may stop it (**UNVERIFIED**).
- **Given** I am only a supporter (ON-8), **then** no heartbeat and no background check-in are scheduled.

#### TA-4 Module weakened alert — v1 · backend · iOS
*As a partner, I want to know when my friend weakens a module, so that we can talk about it (brief D6).*
- **Given** a weakening is applied (LV-10, LV-11, MO-5, WB-5), **then** the partner is pushed "{name} changed Gambling from Lockdown to Commit" (module kind and levels only). Every LV-10 weakening kind is reported (lower level, disable or delete module, remove targets, raise allowance or open cap, narrow schedule, shorten pause or cooldown, web filter off, remove custom domain), as the change **kind** only, never its target. A started 24 h delay and its cancellation are reported too. Pushes are queued durably with the change, so they also go out if the client never calls the push endpoint.
- **Given** a 24 h weakening starts (LV-11), **then** the partner is told at start and again when it applies.
- **Given** a change that is not a weakening (e.g. adding apps, categories or sites to a module), **then** no alert is sent (LV-9). (Build 8 fix, 2026-12-12: build 7 sent `module_weakened` for additions.)

#### TA-5 Shield self-check on every launch — v1 · iOS · UngoonCore
*As a user, I want the app to confirm my shields are really on, so that silent failures are caught (brief §3 risk 2).*
- **Given** the app launches, **then** it compares the expected state (from UngoonCore: modules, levels, schedules, active unlocks) with what `ManagedSettingsStore` reports, within **1 s**.
- **Given** a mismatch, **then** it re-applies the expected settings, shows "Protection repaired" and records a local diagnostic count; if re-applying fails, the module shows "Not protected" with steps to fix.
- **Given** the self-check, **then** a mismatch is never sent to the backend as anything but a count (PR-1).

#### TA-6 Alert content and partner actions — v1 · backend · iOS
*As a partner, I want alerts that tell me enough to act and nothing more, so that I can reach out without seeing private data.*
- **Given** any tamper alert, **then** the push and the in-app item contain only: display name, event type, module kind (if any), level change (if any) and time.
- **Given** an alert in the app, **then** it offers "Message them" (opens the system share sheet / Messages with a prefilled kind note; {{APP}} has no chat in v1).

#### TA-7 Re-authorise after revocation — v1 · iOS
*As a user who switched access off, I want a fast way back, so that I can fix it.*
- **Given** status is not `.approved`, **when** I open the app, **then** a full-screen banner explains that protection is off and offers "Turn back on" (ON-2 flow).
- **Given** access is restored, **then** TA-5 re-applies all shields and the partner gets "{name}'s protection is back on".

---

### F9 · Epic SO: Get help and urge mode

> [!info] Renamed 2026-12-05 (Round 1 Step 3; was "SOS and urge mode")
> On iPhone, "SOS" already means calling emergency services (Apple support https://support.apple.com/en-us/104992, verified, accessed 2026-12-05), and the owner did not understand it in TestFlight build 1. User-facing text says **"Get help"**; internal identifiers (`POST /functions/v1/sos`, `send_sos`, `push.sos.*` loc keys) keep "sos".

#### SO-1 Get help entry points — v1 · iOS · extension
*As a user in a strong urge, I want help one tap away wherever I am, so that I reach for it instead of the app.*
- **Given** M1 (every variant), M2, M7, Settings (T1) and every block-screen state at every level, **then** each shows the **same** label "Get help" (lifebuoy icon) and opens the **same** screen, X1 · Get help; on `M1-Supporter` it may be drawn smaller (Step 2), never hidden; on M1 it is always visible.
- **Given** any block screen at **any level**, **then** its secondary button is the same **"Get help"** (one label, no submenu; PF-12); tapping it opens {{APP}} directly on Get help (X1, PF-10; minimum iOS 26.5), which offers the urge guide, my why and helplines for every module below a top card that matches the block (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: keep the label "Get help").
- **Given** X1, **then** it says in one line what it is for ("A strong urge feels urgent, but it rises and falls. Pick one thing below. You can close this any time.") and ends with the footer "{{APP}} isn't a crisis service. In danger right now? Call 144 or 112."
- **Given** any screen, notification or VoiceOver label, **then** the word **"SOS" appears nowhere in the UI** except inside the helpline's proper name "SOS Spielsucht" (a static check fails if a user-facing string is or labels "SOS"; ✅ Decided 2026-12-05, owner: one consistent "Get help").
- **Given** where Get help was opened from (Home, module, weakening gate, Settings, block screen), **then** it only selects X1's context card and the helpline order; it is **never** sent or logged (PR-2).
- *Later:* Home Screen / Lock Screen widget and Control Center control.

#### SO-2 10-minute urge guide — v1 · iOS · UngoonCore
*As a user, I want a guided 10-minute timer, so that I can get through the urge without acting on it (brief F9).*
- **Given** Get help, **when** I tap "Get through the urge · 10 min", **then** a **10:00** countdown runs with a breathing guide and short prompts every 2 min, with a visible "Stop" at any time and no shaming; it works offline. The 10-minute length is an **assumption**: no study supports an exact length, and the evidence for urge surfing comes from smoking and alcohol studies (no gambling, gaming or porn trial found, **UNVERIFIED** gap; [[research/round1/get-help]], accessed 2026-12-05).
- **Given** the prompts and buttons, **then** they promise no outcome ("Urges usually rise and fall. Notice where you feel it."; never "will pass", "already weaker" or "science-backed"; App Review 1.4.1, verified, accessed 2026-12-05).
- **Given** the timer ends or I tap "Stop", **then** I am asked **"Did you get through it?" — "Yes, I did" / "Not this time"**, then optionally **"The urge now: weaker / about the same / stronger"** (on screen this row sits above the two outcome buttons, because tapping an outcome saves at once; 2026-12-05, Step 3 review); "Skip" is allowed. The answer is stored **on the device only** and is part of the private on-device journal (PR-4) (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**, decision 1; replaces the 1–5 "How's the urge now?" score). Reason: urge surfing changes what people **do**, not how strong the urge feels (Bowen & Marlatt 2009, PMID 20025372; Kamboj et al. 2017, PMID 29016995; verified, accessed 2026-12-05).
- **Given** saved answers, **then** X3 shows "You got through N of M urges this month" (N = "Yes, I did", M = answered sessions in the current local month); "Not this time" shows "That's okay. Noticing it is a start." with no shame copy; "Urge still strong? Get help" returns to X1 (DE "Drang noch stark? Hilfe holen"; the urge is the subject, 2026-12-05 Step 3 review).
- **Given** records saved before 2026-12-05 with a 1–5 rating, or a skipped answer, **then** they count as **sessions only** (never in N of M); old records keep decoding, and new records do not write a rating.
- **Given** sessions, **then** no urge-guide data is shared (no sessions, outcomes or feelings); the partner sees only the count of "hard moment" messages (SO-4, `sos_pings`) on P5 ("Hard moments {n}", 30 days), which they already received as pushes (corrected 2026-12-05, Step 3 review: P5 showed "Urge guides", a count the backend does not have and the user was never told about).
- **Given** I leave the app, **then** the timer keeps its end time and resumes correctly when I return.
- **Given** the app is closed or killed while X3 asks "Did you get through it?", **then** the next Get help from Home within 1 h asks again (the record keeps the time the guide ended); later, or when a new guide starts first, that session counts as skipped (a session, not in N of M). Only this time is kept on the device (PR-4) (2026-12-05, Step 3 review).

#### SO-3 My "why" note — v1 · iOS · UngoonCore
*As a user, I want to read my own reasons in the moment, so that I remember why I started.*
- **Given** Home, Get help or settings (no longer part of first launch since 2026-12-05), **then** I can write a "why" note (up to 1,000 characters) and optionally one per module.
- **Given** Get help, **then** the note is one tap away ("Remember why"); the block screen itself shows **no** note (FL-03's why excerpt was closed 2026-12-05). It is stored on device only and is **never** uploaded (PR-2).
- **Given** the general why or a module's why (X4), **then** I can add **photos and short videos** to it: at most **6** items for the general why and **3** per module; a video may be at most **60 seconds** (a longer one is refused with "Videos can be up to 60 seconds", no trimming screen). Added 2026-12-05 (Step 6); limits and defaults **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**.
- **Given** "Add photo or video", **then** Apple's system photo picker opens with **no** photo-library permission prompt and {{APP}} declares no photo-library, camera or microphone usage key; there is **no in-app camera** in v1 (take a photo with the Camera app first) (PF-34).
- **Given** a picked item, **then** {{APP}} keeps its own copy (stills downscaled and re-encoded **without location or other metadata**; videos re-encoded to a bounded size), shows progress while it is prepared, and on failure shows one plain reason and adds nothing (not downloaded from iCloud: "This photo is still in iCloud. Try again with internet." / "This video is still in iCloud. Try again with internet."; too long; unsupported; limit reached; could not be saved) (`X4-Importing`, `X4-ImportFailed`).
- **Given** media, **then** it is stored **on this phone only**, in the app's own protected storage: never in the App Group, never readable by any extension, never in the backend, push, logs or any outbound payload (PR-2), and **left out of the iPhone / iCloud backup** (decision 1 = (a), **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**; Apple treats this as a hint only, so the copy promises only "{{APP}} never uploads your notes, photos or videos").
- **Given** an item, **then** I can delete it, and I can give it an optional caption of at most **120 characters**, which VoiceOver reads ("Photo 2 of 4, {caption}"); deleting a module deletes its media (MO-5).
- **Given** Get help, **then** "Remember why" shows the first line of the text and **one** thumbnail (opened from a block screen: that module's own media first, else the general why's); tapping it opens the full-screen viewer; videos start **muted** (one tap for sound) and never autoplay in the urge guide (which only offers "Look at my why").
- **Given** any block screen, **then** it shows **no** photo, video or note (Step 1). O5 stays text only.
- **Given** a screen that can show private content (X1, X4, the media viewer), **then** {{APP}} hides it behind a blur with the brand mark whenever the app is not active (app switcher), inside every full-screen cover and sheet, not only on the root view.

#### SO-4 One-tap partner message — v1 · iOS · backend
*As a user, I want to tell my partner I'm struggling with one tap, so that I don't have to explain.*
- **Given** a partner, **then** Get help shows **"Message {partner}"** with the visible disclosure **"{partner} gets: '{name} is having a hard moment.' Nothing else."**; with no partner it shows "Add a partner".
- **Given** I tap it, **then** the partner gets a push "{name} is having a hard moment." (title "Hard moment", never "SOS") within **10 s p95**.
- **Given** the message, **then** its payload is unchanged: only sender, timestamp and optionally the module kind if I choose to add it (default off).
- **Given** messages, **then** at most **1 per 10 min** to avoid accidental repeats (**Proposed**).
- **Given** TestFlight before Step 2D, **then** the message uses the fake partner service (real partner connection later, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**). *(History: Step 2D shipped in build 6; builds 6–8 use the live partner service.)*

#### SO-5 Helplines for everyone — v1 · iOS (✅ Decided 2026-12-04: helplines in v1; widened 2026-12-05; brief places the Spielsperre flow in v1.1)
*As a user of any module, I want help numbers at hand, so that I can talk to someone (brief D9c).*
- **Given** Get help opened from **any** entry and **any** module, **then** its "Reach someone" block shows these helplines (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**, decision 2: all listed lines), each with one "what it's for" sentence and its channels:
  - **SOS Spielsucht** 0800 040 080: gambling; 24 h, free, anonymous; links sos-spielsucht.ch (German) and sos-jeu.ch (French) (PF-30, verified 2026-12-03; https://www.sos-spielsucht.ch/de/kontakt/, accessed 2026-12-05). Ticino coverage is **UNVERIFIED** (press only).
  - **Die Dargebotene Hand 143**: talk to someone about anything, day and night, anonymous; chat and mail at 143.ch; English line 0800 143 000, 18:00–23:00 (https://www.143.ch/, accessed 2026-12-05). The call itself may cost up to CHF 0.20 per call (CHF 0.70 from a call box) (BAKOM, PF-30, https://www.bakom.admin.ch/en/other-numbers-free-of-charge-or-not, accessed 2026-12-05), so it is **not** labelled "free".
  - **Pro Juventute 147**: "for young people" (no age is stated); free, confidential, around the clock; WhatsApp and mail (https://www.147.ch/de/, accessed 2026-12-05).
  - **SafeZone.ch**: write instead of call; free, anonymous online addiction counselling, first reply within 3 working days (https://www.safezone.ch/, accessed 2026-12-05).
- **Given** the context, **then** the order is: from a Gambling block screen or a Gambling module's M2 / M7 → **SOS Spielsucht first**; otherwise **143 first**. No Swiss helpline just for porn or gaming was found (research, accessed 2026-12-05).
- **Given** any helpline list, **then** the emergency footer is always visible: "In danger right now? In Switzerland, call 144 or 112. Elsewhere, call your local emergency number." (wording 2026-12-16, App Review 1.4) (144 = ambulance, 112 = European emergency number, connects to the police emergency centre; verified on https://www.ch.ch/en/safety-and-justice/emergencies-and-danger/ and the BAKOM page above, accessed 2026-12-05).
- **Given** a helpline row, **then** "Call" / "Chat" / "WhatsApp" / "Write" open from the device only (`tel:` or https), with **no backend event** and nothing logged (PR-2, PF-30).
- **Given** the helpline file cannot load or fails validation, **then** X1 fails closed: it still shows the emergency line and "Helplines couldn't load".
- **Given** the bundled helpline data, **then** it carries a `checked` date and is re-checked against each operator's site before every release; the release fails if `checked` is older than 90 days (PF-30).
- **Given** v1, **then** the guided Spielsperre flow (D9a) is **not** included (see §8), and no "coming later" line is shown until it exists.

---

### F10 · Epic ST: Streaks

#### ST-1 Per-module streaks — v1 · UngoonCore
*As a user, I want a streak per module, so that progress on one vice is not wiped by another (brief F10).*
- **Given** an enabled module, **then** it has a current streak (consecutive clean days) and a best streak, computed on device by UngoonCore.
- **Given** a module was off for a day, **then** that day neither counts nor breaks the streak (frozen).
- **Given** the app did not run for several days, **then** each skipped day is closed with no recorded events (clean if the module was on, frozen if off), so streaks do not stall while protection kept running. *Proposed.*

#### ST-2 Clean-day rules per level — v1 · UngoonCore (**Proposed — owner to confirm**)
*As a user, I want clear rules for what keeps a streak, so that it feels fair.*
- **Given** **Nudge**, **then** a day is clean if the open cap (LV-3) was not reached.
- **Given** **Commit**, **then** a day is clean if no allowance extension (LV-6) was used.
- **Given** **Lockdown**, **then** a day is clean if no target was opened; a partner-approved unlock (UR-3) counts as **clean but assisted** and is shown with a marker.
- **Given** a level change mid-day, **then** the stricter level's rule applies to that day.
- **Given** UngoonCore, **then** these rules are pure functions over the day's on-device event log with tests for each level.

#### ST-3 Only counts are shared — v1 · UngoonCore · backend
*As a user, I want my partner to see my streak without seeing what I did, so that privacy holds (brief D6, D7).*
- **Given** a day closes, **when** I am paired, **then** the device sends per module kind: current streak, best streak and the date; nothing about opens, reasons, targets or minutes per app.
- **Given** my active pairing ends (either side, PA-5), **then** my per-kind `streak_counts` rows as the **requester** are deleted on the server in the same transaction, so nothing stays after unpairing and a later partner never sees stale counts (✅ recorded 2026-12-15, owner; built in R2-2, `end_partnership` in migration `20261213000100_streak_upload.sql`). Squads read only the kind-free `squad_stats` and are not affected ([[11 Squads]] D15).

#### ST-4 Partner sees streaks — v1 · iOS · backend
*As a partner, I want to see streaks, so that I can cheer my friend on.*
- **Given** the partner view, **then** each module kind shows its current and best streak and the last update time; if the last update is older than the fixed 36 h check-in it is shown as "stale".

#### ST-5 Tamper breaks streaks — v1 · UngoonCore (**Proposed — owner to confirm**)
*As a user, I want streaks to stay honest, so that they mean something.*
- **Given** an `authorization_revoked` event, **then** every enabled module's current streak resets to 0 for that day.
- **Given** a silence alert (TA-3) only, **then** streaks are not reset (the device may simply have been off).

#### ST-6 Streak history on device — v1 · iOS · UngoonCore
*As a user, I want to see my past days, so that I notice patterns.*
- **Given** the module detail, **then** a calendar shows clean, assisted and broken days for the last 90 days, from on-device data only.

---

### Epic PR: Privacy (brief D7)

#### PR-1 Backend field allowlist — v1 · backend · UngoonCore
*As a user, I want the server to be unable to know which apps or sites are involved, so that a breach cannot expose my habits.*
- **Given** the backend schema, **then** every table and column is on a documented allowlist: field-by-field in [[03 Tech Architecture]] §6.4 and machine-checked in `backend/privacy-allowlist.json` (every column with its type). In summary: accounts (auth id, display name, heartbeat threshold (a constant 36, read-only since 2026-12-05), notification style, partner view), pairings with hashed invite codes and invite attempts, unlock and weakening requests (module kind/slot, level, minutes, kind of change, preset reason code, status, timestamps), module states (enabled, level, lock end), tamper events (type enum, module kind/slot, kind of change, level from/to, counts, timestamps), heartbeats (device id, timestamp, authorisation state, app version, counts per level, self-check counts), streak counts (module kind/slot, current, best, date), hard-moment messages (internally `sos` pings; timestamp, optional module kind), the notification outbox (enums, numbers, ids), APNs device tokens. **Squads (v1.0, added 2026-12-13, F6b):** squad memberships (role, sharing switches, join date), squad invites (hashed codes, expiry), Weekly check-ins (ISO week start; the mood `good / mixed / rough` **only** if the member opted in), kind-free overall streak counts of squad members (current, best, date), cheers and removals (day only), blocks between users, and squad push rows (enums, a bounded week count). No squad table has a module kind or free text ([[11 Squads]] §5–§6).
- **Given** any column that could hold app, site, domain, category or token identity (e.g. free `text`, `jsonb`, `bytea` holding a selection), **then** it is a **defect**; a database test fails if the live schema has any column (of any type) that is not in `backend/privacy-allowlist.json`, and `scripts/verify.sh` fails if that file and the test disagree.
- **Given** UngoonCore, **then** every outbound payload is built only from typed, allowlisted fields (no free-form dictionaries), and unit tests assert that encoded payloads contain no token data.

#### PR-2 No free text leaves the device except the display name — v1 · UngoonCore · iOS
*As a user, I want my reasons and notes to stay private, so that I can be honest with myself.*
- **Given** typed reasons (LV-5), "why" notes **and their photos, videos, thumbnails, captions and metadata** (SO-3; media added 2026-12-05, Step 6), Custom labels (MO-4), urge outcomes and feelings (SO-2), where Get help was opened from and helpline taps (SO-1, SO-5; added 2026-12-05) and custom domains (WB-4), **then** none of them is ever sent to the backend, push or logs.
- **Given** why media, **then** no **derived** data leaves the device either: no count, size, duration or "has media" flag in any payload, heartbeat or log (added 2026-12-05, Step 6). Because nothing is transmitted, the App Store privacy label needs **no** "Photos or Videos" entry: "Data that is processed only on device is not 'collected' and does not need to be disclosed" ([App privacy details](https://developer.apple.com/app-store/app-privacy-details/), verified (accessed 2026-12-05)).
- **Given** the display name, **then** it is the only user-typed text the backend stores.
- **Given** Screen Time picks (opaque tokens), own sites (WB-4), Custom labels (MO-4), why text and reasons, **then** they are part of the **normal iPhone / iCloud backup**, which Apple runs and {{APP}} never sees; only why photos and videos are left out of it (SO-3). App copy therefore says these items are **"never sent to {{APP}}"**, never that they "stay on this phone" or "never leave this phone" (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: Mac build-2 question 1, option (c) accept and change the copy; applied 2026-12-06).

#### PR-3 No third-party analytics or ad SDKs — v1 · iOS · backend
*As a user, I want no tracking, so that my data is not sold or profiled.*
- **Given** the app's dependencies, **then** there are no ad, attribution or third-party analytics SDKs (brief D7); the only network peers are the Supabase project and Apple services (APNs, Sign in with Apple).
- **Given** crashes, **then** v1 uses Apple's own crash reports / MetricKit only (**Proposed — owner to confirm**).

#### PR-4 Account deletion and export — v1 · iOS · backend
*As a user, I want to delete my account in the app, so that my data is gone (App Store requirement for apps with accounts).*
- **Given** Settings, **when** I tap "Delete account" and confirm, **then** all my rows (account, pairings, requests, events, heartbeats, streak snapshots, device tokens) are deleted within **24 h**, my partner(s) are told "{name} left {{APP}}", and Sign in with Apple tokens are revoked.
- **Given** "Export my data", **then** I get a JSON file of everything the backend holds about me. Since Squads (SQ-15, 2026-12-13) that includes my squad membership, check-ins, sharing switches, squad stats, invites I created (without hashes), blocks **I** made and cheer counts; blocks made **against** me are never exported, because that would reveal them.
- **Given** "Delete account" and I am in a squad, **then** I leave it first (SQ-10): my squad rows and squad push rows are deleted, and the squad passes to another member instead of being deleted for everyone (SQ-15).
- **Given** squad data in normal use, **then** check-ins older than the previous week (current Monday − 14 days) are deleted; cheers after 14 days; invites 1 day after expiry; removals after 30 days; squad stats when I leave; squad push rows right after delivery ([[11 Squads]] §5).
- **Given** normal use, **then** unlock and weakening requests, tamper events and "hard moment" messages (internally `sos`) are deleted after **90 days** and failed invite attempts after 1 h (**Proposed**); UR-6 (7/30-day counts) and TA-6 fit inside that.
- **Given** the **private on-device journal**, **then** it is one defined set that stays on the device and never reaches the backend (brief D7, PR-2): the "why" text (general and per module, SO-3), why photos and videos with their thumbnails and captions (SO-3; Step 6, 2026-12-05), Commit reasons (LV-5; from Step 1), urge outcomes and feelings (SO-2; Step 3, 2026-12-05), my own weekly squad answer kept on the phone (SQ-6; 2026-12-15). Help origin and helpline taps are not stored at all; if any later feature keeps them, they belong to this set. **One erase function** covers all of it. *Defined 2026-12-05 ([[07 Improvement Round 1]] shared conventions).*
- **Given** "Delete account" is confirmed, **then** besides the server deletion above, the private on-device journal is **erased from this phone** (text, media files, Commit reasons, urge answers), together with the set-aside recovery copies; modules, levels, shields and streaks stay (W-Q5). Decision 2, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**. T2-DeleteConfirm says so.
- **Given** Settings → Privacy (T7), **then** a separate destructive row **"Erase notes and photos on this phone"** with a confirmation (`T7-EraseNotes`) erases the same set at any time, signed in or not, and touches nothing on the server (decision 2, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**). Afterwards "Your why" is empty and has no photos. The confirmation also names the **weekly squad answer** (**✅ Decided 2026-12-15**, owner; copy in [[06 Wireframes]] T7-EraseNotes). Only the copy on this phone goes: that the week is answered stays, and an answer already shared with the squad stays there until its switch is turned off (SQ-8).
- **Given** deletion of a Lockdown user, **then** it is **not** blocked (a user can always leave), but the partner is told before the data is removed. *Proposed — owner to confirm.*

> [!info] Status (2026-12-13; first written for build 6, 2026-12-10)
> **Export and delete are live on the hosted backend** (caller-only RPCs `export_my_data` and `delete_my_account`, deployed 2026-12-10; T2 rows wired in the live app, in TestFlight builds 6–8). Delete ends open pairings through the PA-5 path (the partner gets the M1-UnpairedCard notice; the "{name} left" **push** is delivered only when the app unpairs through `pairing` first, see `api/openapi.yaml`) and then deletes the `auth.users` row by cascade, at once rather than within 24 h. The export excludes the APNs token, the invite-code hash and auth secrets. Not yet proven on the hosted project: the `auth.users` delete (two-phone test step 11). **Apple token revocation: `revoke-apple` deployed 2026-12-13; the app side ships in TestFlight build 9** — **App Store blocker** (guideline 5.1.1(v)); TestFlight does not need it. For a Sign in with Apple account, "Delete everything" shows the Apple sheet once more; the new Edge Function `revoke-apple` then removes the Apple sign-in before the account is deleted ([[03 Tech Architecture]] §8.1). Cancelling the Apple sheet deletes nothing; T2-DeleteConfirm then also offers "Delete without Apple confirmation", so deletion is never blocked by the sheet. If revoking fails, the account is still deleted and T2-Deleted tells the user how to remove {{APP}} in iPhone Settings. **It needs no new key or secret**: it reuses the APNs key and secrets (`docs/APPLE-ACCOUNT-DAY.md` step 8.2). Until build 9, the app does not call it yet, and deletion still works.

#### PR-5 Push payloads carry no identity — v1 · backend
*As a user, I want lock-screen notifications to be discreet, so that people near my partner's phone learn nothing.*
- **Given** any push, **then** it contains only the display name, event type and module kind at most, and uses generic wording on the lock screen (e.g. "Gaming" never "Steam").
- **Given** a setting "Discreet notifications" (**Proposed**), **then** the module kind is replaced by "a module".
- **Given** a squad push (`squad_member_joined`, `squad_rough_week`, `squad_cheer`, `squad_removed`, `squad_week_complete`; SQ-3 … SQ-11), **then** it carries a display name or a week count at most, never a module kind; the rough-week push is unnamed when the subject has discreet notifications on (2026-12-13).
- **Given** the setting lives on the phone (T4) **and** pushes are built on the server, **then** the app writes it to the server (`profiles.discreet_notifications`) when the account is created (ON-5, before the first pairing), on every change and once per launch while signed in; the server treats an unknown value as discreet.

#### PR-6 Privacy policy and App Privacy answers match reality — v1 · docs
*As the operator, I want the policy to list exactly what is collected, so that App Review and users can trust it (brief D2).*
- **Given** PR-1's allowlist, **then** the privacy policy and the App Privacy label list the same data types, none marked "used for tracking".
- **Given** a schema change, **then** the policy and label are updated in the same change.
- **Given** Squads (added 2026-12-13), **then** the label and policy add: Weekly check-ins, cheers and squad streak counts (Usage Data → Other); the weekly mood, declared conservatively under Sensitive Info or Health (which category Apple expects is **UNVERIFIED**); the display name shown to up to 7 other users; and squad members as recipients of display name, check-in state, shared mood and shared streak. Because the squad screen is live (✅ 2026-12-15), the policy must **not** say that squad members cannot learn when someone answered; it may say that pushes are delivered once a day and that no time of day is stored ([[12 Legal and review pack]] §1). The draft rows are written in Squads slice K1 (repo `docs/APPLE-ACCOUNT-DAY.md` §12 step 5), not only at release ([[11 Squads]] §8).
- **Given** the label answers (✅ Decided 2026-12-15, owner), **then** it declares **Sensitive Info** (module kind and Weekly mood; Health No), **Diagnostics → Other Diagnostic Data** (heartbeat app version, shield counts, web blocker state, auth status; matches `PrivacyInfo.xcprivacy`) and **no** Crash or Performance Data; the policy states the minimum age as the App Store age rating and that module kinds reach a partner only with consent (PA-8) ([[12 Legal and review pack]] §1, §2).

---

### Epic NFR: Non-functional requirements

#### NFR-1 Extension constraints — v1 · extension
- **Given** the shield and monitor extensions, **then** they stay within the extension memory limit (exact figure **UNVERIFIED**; record in [[research/platform-facts]]) and do no network I/O unless verified allowed; all logic they need comes from UngoonCore and shared App Group data.

#### NFR-2 Backend availability independent of the homelab — v1 · backend
- **Given** the backend, **then** it runs on managed Supabase (brief D8), not on NUC 1, so a homelab outage never blocks an unlock. (Hosted Supabase project `ungoon` since 2026-12-04, managed, not on the homelab; the local Supabase CLI stack is used only for tests.)
- **Given** the backend is down, **then** on-device blocking keeps working; only partner features fail, with a clear message.

#### NFR-3 Notification latency — v1 · backend
- **Given** unlock requests, approvals, tamper alerts and "hard moment" messages, **then** p95 from event to push accepted by APNs ≤ **10 s** (**Proposed**).

#### NFR-4 Offline behaviour — v1 · iOS · UngoonCore
- **Given** no network, **then** shields, levels, cooldowns, allowances, lock periods, the urge guide, Get help with its helplines, and streaks all work; outbound events queue and send later with original timestamps.

#### NFR-5 Code quality and toolchain — v1 · all
- **Given** the project, **then** it uses Swift 6 language mode with strict concurrency, SwiftUI + Observation, XcodeGen, Swift Testing and a String Catalog, like Rootframe (brief D3).
- **Given** UngoonCore, **then** it imports no Apple-only UI frameworks and its tests pass on Linux (Swift 6.4.2 on the NUC).
- **Given** the app and all its extensions, **then** the deployment target is **iOS 26.5** (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**; [[03 Tech Architecture]] §4.5). Below 26.5 is not supported; a notification hand-off ("slice F") is added only if a tester cannot update.
- **Given** every rule marked "UngoonCore" in this PRD, **then** it has at least one Swift Testing test.

#### NFR-6 ScreenTimeAdapter seam — v1 · iOS · UngoonCore
- **Given** any Screen Time call, **then** it goes through the `ScreenTimeAdapter` protocol; `FakeScreenTimeAdapter` serves the Simulator and tests, and the real FamilyControls / ManagedSettings / DeviceActivity adapter compiles only with the build flag `UNGOON_FAMILY_CONTROLS`.
- **Given** a build without the flag, **then** the app builds and runs in the Simulator with no Family Controls entitlement.

#### NFR-7 Reliability self-check — v1 · iOS
- **Given** every launch, **then** TA-5 runs; a release is not shipped if beta devices report "Protection repaired" on more than **5 %** of launches without a known cause (**Proposed**).

#### NFR-8 Accessibility — v1 · iOS
- **Given** all screens including shields, **then** they support Dynamic Type up to AX5 (shields within the template's limits), Bold Text, VoiceOver labels, and text contrast of **≥ 4.5:1 for text up to 17 pt and ≥ 3:1 for text of 18 pt or larger or bold**, in light, dark **and** Increase Contrast (HIG Accessibility and HIG Color, verified, accessed 2026-12-05: https://developer.apple.com/design/human-interface-guidelines/accessibility , https://developer.apple.com/design/human-interface-guidelines/color); level glyphs and other meaningful graphics ≥ 3:1 (**Proposed — owner to confirm**; changed 2026-12-05, Step 5 prep). The "Get help" button is reachable in one VoiceOver swipe from the top of home (VoiceOver label "Get help. Tools for a strong urge, your partner and helplines.").
- **Given** a level, a protection status or an error, **then** colour never carries the meaning alone: a word and a shape go with it (level = level-dot glyph + word; status = symbol + word; dots since 2026-12-06).
- **Given** the app or a block screen, **then** red is used **only** for faults ("Not protected", Screen Time off, errors) and Apple's own destructive buttons; a level is never red, Lockdown included (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**, Step 5 decision 2).
- **Given** the three level glyphs, **then** they are three dots in one colour that fill up: Nudge ●○○ (one filled), Commit ●●○ (two), Lockdown ●●● (three); unfilled dots are drawn as a ring in the same colour. They are told apart by the **number of filled dots** in greyscale and for colour-blind users, so all three levels may share one colour (✅ Decided 2026-12-06, owner: Hearth "levels = three dots filling up, no locks, no red"; replaces the ring-arc glyphs and the "neighbouring colours differ in lightness" rule of 2026-12-05).

#### NFR-9 Localisation — v1 · iOS
- **Given** v1 (from the friends beta on), **then** English and German strings ship in the String Catalog; every new screen needs German text that the owner reads once; the product name is always `{{APP}}` in source copy (brief D1). **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: **English + German**.

#### NFR-10 Security — v1 · backend
- **Given** Postgres, **then** RLS is on for every table; a partner can read only rows of users currently paired to them, a user only their own; RLS tests cover pair, unpair and deletion.
- **Given** Edge Functions, **then** secrets (APNs key) live only in Supabase secrets, never in the repo or app.

#### NFR-11 Battery and performance — v1 · iOS · extension
- **Given** a normal day, **then** {{APP}} (app + extensions) uses ≤ **2 %** of battery as reported by iOS (**Proposed**); no continuous background work.
- **Given** a shield, **then** it renders in ≤ **300 ms**.

#### NFR-12 App Review readiness — v1 · iOS
- **Given** the app, **then** it uses only public APIs, requests `.individual` authorisation (not `.child`), has a real privacy policy and in-app account deletion (brief D2), and the Family Controls (Distribution) capability (entitlement granted account-wide 2026-12-03) is enabled on the App ID of the app and of **each** extension (brief D4).

#### NFR-13 Bundle IDs — v1 · iOS
- **Given** any place a bundle ID or App Group appears (`project.yml`, `project.screentime.yml`, entitlements, docs), **then** it uses the final prefix `ch.phish.ungoon` (brief D1, ✅ 2026-12-03) and exactly the 5 IDs plus the App Group listed there, so that every ID matches a registered App ID with the Family Controls (Distribution) capability enabled.

#### NFR-14 Design tokens — v1 · iOS · UngoonCore · extension (added 2026-12-05, Step 5 prep; values = Hearth since 2026-12-06, brief D11 ✅)
- **Given** any brand colour, spacing, radius or motion value, **then** it comes from **one** token set in UngoonCore (`Design/BrandTokens.swift`, plain sRGB values, Foundation only) that the app **and** the ShieldConfiguration extension both use; views contain no hard-coded `.pink`, `.blue`, `.orange`, `.red`, `.accentColor` from the asset catalog's interim blue, or inline corner radii (Hearth is applied app-wide since Step 5, 2026-12-06; the Mac's interim blue accent and darker grey of build 2 are removed). The asset catalog's `AccentColor` is Sage with its dark value, generated from the same tokens so code and assets never drift.
- **Given** a colour token, **then** it has four values: light, dark, light with Increase Contrast and dark with Increase Contrast (HIG Color: "supply light and dark variants, and an increased contrast option for each variant", verified, accessed 2026-12-05). Block-screen tokens are fixed (one Mist surface, no light/dark switch; PF-33).
- **Given** the app, **then** it uses the **Hearth** token set ([[06 Wireframes]] §2.2) everywhere, in light and dark. The candidate block-screen sets B and C stay in UngoonCore only for the TestFlight debug switch; the old A "Harbour" set and the interim teal ramp are removed (2026-12-06).
- **Given** every declared text/background pair in every direction and appearance, **then** a UngoonCore test recomputes WCAG 2 contrast and fails below the NFR-8 limits; it also fails if a level token lies in the red hue band, if `status.fault` does not, if `brand.accent` (Ember) equals `status.fault`, or if the three glyph specs do not have 1, 2 and 3 filled dots.
- **Given** a TestFlight build (`DEBUG_TESTFLIGHT`), **then** the hidden Settings › Debug row "Block-screen style" (Hearth · B · C · Plain) switches the block screens and `ShieldPreview` (App Group key `debug.shieldStyleVariant`). A missing key, `"A"` or any unknown value means **Hearth** (the D11 choice); `"off"` means Plain (Step 1's system styling, for comparison). An App Store build has no such row and always uses Hearth (changed 2026-12-06).
- **Given** semantic system colours (label, secondary label, system backgrounds) and system controls, pickers and sheets, **then** they are not redefined or restyled (HIG Color, HIG Branding, verified, accessed 2026-12-05). No third-party UI library and no custom font: Hearth uses the system font with the `.rounded` design (SF Pro Rounded) on the system text styles, so Dynamic Type still works.
- **Given** the backend, **then** nothing about the look is sent or stored there (no backend or API change).

---

## 7. Traceability

| Brief feature | Stories |
|---|---|
| F1 Onboarding + Screen Time authorisation | ON-1, ON-2, ON-3, ON-4, ON-5, ON-6, ON-7, ON-8 |
| F2 Modules + FamilyActivityPicker | MO-1, MO-2, MO-3, MO-4, MO-5, MO-6, MO-7 |
| F3 Levels Nudge / Commit / Lockdown | LV-1, LV-2, LV-3, LV-4, LV-5, LV-6, LV-7, LV-8, LV-9, LV-10, LV-11, LV-12 |
| F4 Web blocking for Porn + Gambling | WB-1, WB-2, WB-3, WB-4, WB-5, WB-6 (Safari list, build 5), WB-7 (setup prompt, build 8) |
| F5 Schedules and allowances | SC-1, SC-2, SC-3, SC-4, SC-5, SC-6 (SC-1, SC-3, SC-5 after release, ✅ owner 2026-12-13) |
| F6 Partner pairing | PA-1, PA-2, PA-3, PA-4, PA-5, PA-6, PA-7 (partner-back, build 8), PA-8 (consent to show module kinds, R2-13) |
| F6b Squads (v1.0, ✅ owner 2026-12-13) | SQ-1, SQ-2, SQ-3, SQ-4, SQ-5, SQ-6, SQ-7, SQ-8, SQ-9, SQ-10, SQ-11, SQ-12, SQ-13, SQ-14, SQ-15, SQ-16 |
| F7 Unlock requests | UR-1, UR-2, UR-3, UR-4, UR-5, UR-6, UR-7 (Requests list, build 8) |
| F8 Tamper alerts | TA-1, TA-2, TA-3, TA-3a, TA-3b, TA-4, TA-5, TA-6, TA-7 |
| F9 Get help / urge mode (was "SOS") | SO-1, SO-2, SO-3, SO-4, SO-5 |
| F10 Streaks | ST-1, ST-2, ST-3, ST-4, ST-5, ST-6 |
| D7 Privacy (cross-cutting) | PR-1, PR-2, PR-3, PR-4, PR-5, PR-6, PA-8, plus UR-1, TA-2, ST-3, MO-4, SQ-5, SQ-6, SQ-8, SQ-15, SQ-16 |
| Non-functional | NFR-1 … NFR-14 |

| Brief decision | Where it lands |
|---|---|
| D1 Name / bundle ID | NFR-9, NFR-13 |
| D4 Apple account (active 2026-12-03) | NFR-6, NFR-12, warning callout at the top |
| D5 Levels and weakening | LV-1 … LV-12 |
| D6 Partner layer | PA-*, UR-*, TA-*, SO-4, ST-4; squad: SQ-* (v1.0, ✅ 2026-12-13) |
| D7 Privacy | PR-*, NFR-10 |
| D8 Backend | ON-5, NFR-2, NFR-10 |
| D9 Swiss gambling | WB-2 (D9b), SO-5 (D9c); D9a is v1.1 (§8) |
| D10 Pricing | §8: v1.0 free, Squads included (✅ owner 2026-12-13) |
| D11 Visual identity (Hearth, ✅ 2026-12-06) | NFR-8, NFR-14 |

## 8. Out of scope v1

| Item | Target | Note |
|---|---|---|
| **Schedules and allowances editor** (F5: SC-1, SC-3, SC-5; screen M5) | After release (✅ owner 2026-12-13) | v1.0: every module "Always", fixed Nudge and Commit defaults; copy promises nothing ([[10 Round 2 to release]] R2-4) |
| **Squad group challenges** | First update (default; owner question in [[11 Squads]] §14) | Brief D6 lists challenges; the rest of Squads is v1.0 (F6b) |
| **Guided Spielsperre flow** (ESBK explanation, official request link, reminder) | v1.1 | Brief D9a; {{APP}} never submits on the user's behalf |
| **Android** (Kotlin + Jetpack Compose) | v2 | Brief D3; built from this PRD and the OpenAPI contract |
| **AI coach** (Claude Haiku, never sees browsing data) | v2 | Brief §2 Later |
| **Pricing / StoreKit / Pro tier** | Later update | ✅ Owner 2026-12-13: v1.0 is free, Squads included (brief D10). A later Pro may gate creating extras, never joining a squad |
| Remote blocklist downloads | Later | WB-3 |
| Large-list URL filter (`NEURLFilterManager` + private server) for other browsers and apps | Later (deferred 2026-12-07; the Safari list WB-6 ships in build 5) | PF-16, [[08 Step 7 URL filter]]; needs a hosting decision (D8) |
| Local VPN filter (`NEPacketTunnelProvider` DNS / SNI filter) | **No** — decided by the owner 2026-12-13 (question 4.1); Apple URL filter later | The owner asked for it; the plan recommends against it (Apple's TN3120 says not to filter with a packet tunnel; Guideline 5.4 limits VPN apps to organization accounts; any other VPN switches it off; PF-32). Not built in Step 4 |
| Widgets, Control Center control | Later | SO-1 |
| Why photos or videos on the block screen; in-app camera; media in onboarding (O5) | Not in v1 | SO-3 (Step 6, 2026-12-05): the block screen shows no note or photo; library picker only; O5 stays text only |
| Why media coming along to a new phone | Not in v1 | SO-3 decision 1 = (a): left out of the backup; re-add on the new phone |
| In-app chat between partner and user | Later | TA-6 uses the system share sheet |
| More than 1 partner per user | Later | PA-6 |
| Network-level filtering (`NEFilterDataProvider`) | Not planned | Needs `.child` authorisation or a supervised device; production builds with `.individual` fail (**verified**, PF-14). No DNS proxy either (PF-15) |
| Screenshots, screen recording, browsing history of any kind | Never | Brief D7 |

## 9. Open questions

| # | Question | Source | Proposed default |
|---|---|---|---|
| Q1 | ~~Final name~~ ✅ **Loggout** (owner, 2026-12-16); trademark registers not checked (similar app "LogOut – Screen Time Blocker" found 2026-12-16, Brief §4) | Brief §4 | "Loggout" in all visible text; "Ungoon" stays the code name; `{{APP}}` token everywhere |
| Q2 | ~~Heartbeat threshold for the "app deleted" alert~~ **Decided 2026-12-03** (brief D6); **changed 2026-12-05 (✅ owner)** | Brief D6 | **Fixed 36 h**, not user-changeable, the server rejects changes; partner sees it as information (TA-3). The 24/36/48/72 h choice of 2026-12-03 is retired |
| Q3 | ~~Does the partner see each module's level or only the overall state?~~ **Decided 2026-12-03** (brief D6) | Brief D6 | Per-module level in v1, not a setting; "overall state only" is a possible later privacy option (PA-4) |
| Q4 | ~~Family Controls distribution entitlement timing~~ **Resolved 2026-12-03** | Brief D4 | ✅ Entitlement approved within minutes, account-wide (PF-02, PF-03); capability enabled on the 5 App IDs and used by the signed TestFlight builds |
| Q5 | ~~Exact token cap per shield set~~ **Answered:** 50 per token type (PF-07). Still open: is the cap shared across stores, and how often do tokens rotate (PF-09)? | Brief F2, §3 | 50 per type in UngoonCore, warn at 40 (MO-3); assume shared until a device test |
| Q6 | ~~Can `WebDomain` be built from strings?~~ **Answered:** only inside `webContent.blockedByFilter`, max 50 (PF-13) | Brief F4 | 40 gambling + 10 custom domains in one shared filter (WB-2, WB-4) |
| Q7 | Can the shield action / monitor extensions make network calls and observe authorisation changes? | This PRD (UR-1, TA-1, TA-2) | Assume **no**; route through the app until verified |
| Q8 | ~~Can the shield UI accept text input?~~ **Answered:** no; 2 buttons plus ≤ 3 submenu items since 26.4 (PF-12). The shield can open {{APP}} on 26.5+ (PF-10) | This PRD (LV-5) | Reason typed in the app (S6), opened directly through "Get help"; minimum iOS 26.5 (2026-12-05) |
| Q9 | Cooldown curve, Nudge pause, open cap and allowance defaults | This PRD (LV-2…LV-6, SC-3) | 30 s doubling to 15 min; 8 s pause; 10 opens; 30 min |
| Q10 | Does a partner-approved unlock break a Lockdown streak? | This PRD (ST-2) | No, shown as "assisted" |
| Q11 | Unlock request limits | This PRD (UR-4) | 1 pending per module, 6 per rolling 24 h, 30 min expiry; **10 min apart only between unlock requests** (✅ Decided 2026-12-12, owner) |
| Q12 | Is an account required before pairing, or at first launch? | This PRD (ON-4) | Only when pairing |
| Q13 | ~~Age policy: free option for under-18s (brief D10) vs minimum age~~ **✅ Decided 2026-12-13 (owner): Squads have no separate age gate**; they follow the app's own minimum age. The app's minimum age is set with Apple's age-rating questionnaire in step R2-9 ([[10 Round 2 to release]]); that is an R2-9 task, not an owner question | Brief D10; [[11 Squads]] D12 | v1.0 is free, so the under-18 price option is moot for now; no age confirm screen |
| Q14 | ~~Show SOS-Spielsucht helplines in v1 although D9 is v1.1?~~ **Decided 2026-12-04** | This PRD (SO-5) | Yes, helplines only: 0800 040 080, sos-spielsucht.ch, sos-jeu.ch (PF-30) |
| Q15 | ~~Local VPN in v1?~~ **✅ Decided 2026-12-13 (owner): no local VPN; Apple URL filter later** (owner question 4.1, [[07 Improvement Round 1#Step 4 — Website blocking]]) | Owner feedback #5; PF-32 | No local VPN in v1; adult filter + 40 list sites + 10 own sites, the Safari list (WB-6, build 5), Apple's URL filter later ([[08 Step 7 URL filter]], §8) |
| Q16 | ~~Visual direction: A "Harbour", B "Night Watch", C "Buddy" or a mix?~~ **✅ Decided 2026-12-06 (owner): A "Hearth"** from the picture board — owner question 5.1 ([[07 Improvement Round 1#Step 5 — New look]]); the owner looks at the [picture board](https://claude.ai/artifact/CaTtxMygRm4bmSoESehnFJ) (bottom row "Block screens · §2.2") and switches the real block screen in Settings › Debug | Owner feedback #11; brief D11 | Hearth app-wide (light + dark), light Mist block screen with a Sage "Close" (Step 5, 2026-12-06) |

---

*Wikilinks:* [[00 Product Brief]] · [[02 Competitor Analysis]] · [[03 Tech Architecture]] · [[05 User Flows]] · [[06 Wireframes]] · [[research/platform-facts]]
