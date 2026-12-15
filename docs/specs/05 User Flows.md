---
type: user-flows
status: draft
created: 2026-12-03
updated: 2026-12-15
project: Ungoon
app_name_token: "{{APP}}"
working_name: Ungoon
aliases: ["User Flows", "Ungoon User Flows"]
tags: [ungoon, ux, user-flows, ios, v1]
---

# 05 User Flows: {{APP}} v1 (iPhone)

> [!important] Scope and authority
> - Follows [[00 Product Brief]] (the single source of truth) and turns the stories of [[04 PRD]] into end-to-end flows. Where this note and the PRD disagree, the **PRD's value is used**; where the PRD and the brief disagree, **the brief wins**.
> - Every story ID (ON-1 … NFR-14) is the PRD's. Every **screen ID** (O*, M*, S*, P*, K*, X*, T*) is defined **once**, in [[#1. Canonical screen inventory]] below, and [[06 Wireframes]] uses the same IDs and state names.
> - Numbers copied from the PRD keep its status: most are **Proposed — owner to confirm** (pause 8 s, cooldown 30 s doubling to 15 min, open cap 10, allowance 30 min, request limits). The heartbeat threshold is **fixed at 36 h** with no setting (**✅ Decided 2026-12-05** by the owner, Round 1 Step 2; it replaces the 24 / 36 / 48 / 72 h choice of 2026-12-03, brief D6); per-module partner visibility is **✅ Decided 2026-12-03**. Rules this note adds on top of the PRD are marked **⚙ Flow proposal** and listed in [[#13. Open questions]].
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

> [!important] Improvement Round 1, Step 2 applied (2026-12-05): Home first, partner-only path, fixed 36 h
> Source: [[07 Improvement Round 1#Step 2 — Home first, partner-only path, fixed 36 h check-in]] and [[research/round1/home-first]]. Slices 2A–2C only.
> - **✅ Decided 2026-12-05 (owner):** Home first (no forced module, Screen Time prompt or lock-period timer at first launch; a short partner-only path) · check-in **fixed at 36 h**, no setting, the server rejects changes.
> - **Decided 2026-12-05 (overnight, orchestrator — owner may overturn):** after the intro pages the app goes **straight to Home** (option B; no O0 question) · the real partner connection comes **later, as Step 2D** (until then pairing in TestFlight is the fake service) · both 36 h safety additions: **(a)** no silence alert before any blocking is on, **(b)** an on-phone reminder about 6 h before the alert.
> - Changed here: O1 has 2 pages; new `O2-PreAlert`, `M1-Start`, `M1-Supporter`, `M1-NeedsAccess`, supporter story **ON-8** (the plan called it "ON-7", which is taken by the notification story; IDs are never reused); `O7-Partner` follows the one-button rule; `M1-Empty` and **T3** retired; `M1-NoAccess` only after a revoke; O4–O6 leave the first-run path. FL-01 rewritten, new **FL-01b**, FL-09 supporter variant, FL-07 fixed 36 h + reminder + background check-in + zero-module skip.

> [!important] Improvement Round 1, Step 3 applied (2026-12-05): one Get help everywhere
> Source: [[07 Improvement Round 1#Step 3 — One Get help everywhere]] and [[research/round1/get-help]].
> - **✅ Decided 2026-12-05 (owner, already in the round plan):** one consistent "Get help" entry everywhere; the word "SOS" leaves the UI (on iPhone "SOS" already means calling emergency services, Apple support 104992, verified, accessed 2026-12-05).
> - **Decided 2026-12-05 (overnight, orchestrator — owner may overturn):** decision 1 — after the urge guide, X3 asks **"Did you get through it?" (Yes, I did / Not this time)** plus an optional **"The urge now: weaker / about the same / stronger"**, instead of the 1–5 score · decision 2 — **all listed helplines** for everyone: SOS Spielsucht 0800 040 080, Die Dargebotene Hand 143, Pro Juventute 147, SafeZone.ch, and the emergency footer "144 or 112".
> - Changed here: X1 gains `X1-Home-Paired` / `X1-Home-Solo` (replacing `X1-Paired`, `X1-Solo`, `X1-Gambling`); **X6 is retired as a screen** (its content is X1's "Reach someone" block); X3-Ask / X3-Saved re-specified; X2 prompts reworded (no promises); X5 is "Message {partner}"; FL-08 renamed "Get help" and rewritten. With minimum iOS 26.5 **no S5 text change** is needed (S5 is unused).
> - Partner-dependent parts stay as Step 2 left them: "Ask {partner} to open it" stays **disabled** until Step 2D builds S8/S9; "Message {partner}" uses the fake partner service in TestFlight until 2D.

> [!important] Improvement Round 1, Step 4 applied (2026-12-05): website blocking, the parts that do not depend on the VPN question
> Source: [[07 Improvement Round 1#Step 4 — Website blocking]] and [[research/round1/web-blocking]].
> - **Decided 2026-12-05 (overnight, orchestrator — owner may overturn):** decision 2 = **(A)**: the gambling list's 40 slots go first to the licensed Swiss online casinos, then Swisslos / Loterie Romande, then the largest foreign brands on the ESBK / Gespa lists · the 50 filter entries are split **40 list + 10 own sites** · the picker explanation on M3 and the honest adult-filter line on M9.
> - **Decided 2026-12-13 (owner):** question 4.1, v1 adds **no local VPN**; Apple's URL filter comes later. The owner asked for one; the plan recommends against it (facts in [[research/platform-facts]] PF-32). Nothing in this note depends on the answer: every flow here uses only ManagedSettings. Also open: the developer account's entity type (Individual or Organization, plan U14).
> - Changed here: M3 (picker header for Porn and Gambling), M9 (Porn, Gambling and Custom variants; `M9-ListCapped` "Top 40"; new `M9-OwnSitesFull`; `M9-NoAccess` routing), S4 (Apple's page has no "Get help"), FL-02 steps 3 and 11. Backlog **B1** (token expiry refresh, iOS 26.5+) is specified in FL-10 step 6a.

> [!important] Improvement Round 1, Step 6 applied (2026-12-05): photos and videos in your why
> Source: [[07 Improvement Round 1#Step 6 — Photos and videos in your why]] and [[research/round1/why-media]].
> - **✅ Decided 2026-12-05 (owner, already in the round plan):** why photos and videos stay on the device.
> - **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: decision 1 = **(a)** the photos and videos stay **only on this phone**: they are left out of the iPhone / iCloud backup, so on a new phone the user adds them again · decision 2 = **yes to both**: "Delete account" also erases the private on-device journal (why text, why photos and videos, Commit reasons, urge answers), and Settings gets a separate "Erase notes and photos on this phone" · the defaults of the step: up to **6** items for the general why and **3** per module, videos up to **60 s** (longer ones are refused, no trimming screen), videos start muted, photos only from the library (no in-app camera).
> - Changed here: X4 gains `X4-Media`, `X4-Importing`, `X4-ImportFailed`, `X4-Viewer`; the photo picker is a `[system]` row; X1 "Remember why" shows one thumbnail; T2 "Delete account" also erases the journal; T7 gains `T7-EraseNotes` / `T7-Erased` (the plan wrote "T4-EraseNotes", but T4 is Notifications; the erase sits with privacy in T7); O5 stays text only; FL-08 step 5. The block screen still shows no note and no photo (FL-03's why excerpt stays closed).

> [!important] Improvement Round 1, Step 5 prep applied (2026-12-05): new look, preparation only
> Source: [[07 Improvement Round 1#Step 5 — New look]] and [[research/round1/visual]]. Only the parts that do **not** depend on the owner's style pick.
> - ~~**Open (owner question 5.1, not decided):** the direction~~ → **closed 2026-12-06: the owner picked "Hearth"** (see the Step 5 callout below). The ring-mark level glyphs of this prep are replaced by the three level dots.
> - **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: decision 2 = **yes**: Lockdown is not red, and red means only "not protected / error" (plus Apple's own destructive buttons); the three levels share one **ring-mark family** (Nudge ⅓ arc ◔, Commit ⅔ arc ◑, Lockdown closed ring with a filled centre ●) · decision 3 = **no mascot anywhere**.
> - Changed here: M1 and M2 show the level as one ring glyph plus its word; a lock period is a calendar line ("until 3 Mar"), never a second lock symbol (M2, M6, M7); the S1–S3 icon is the ring mark, never red; T1 gains the TestFlight-only Debug row **"Block-screen style A/B/C"**, so the owner can compare the three block screens on the phone before answering 5.1. No flow step changes.

> [!important] Improvement Round 1, Step 5 applied (2026-12-06): new look "Hearth"
> Source: [[07 Improvement Round 1#Step 5 — New look]], [[research/round1/visual]] and the [picture board](https://claude.ai/artifact/CaTtxMygRm4bmSoESehnFJ) (pages "Direction A · Hearth": palette, Home, module page, block screen, urge mode).
> - **✅ Decided 2026-12-06 (owner):** direction **A "Hearth"** from the picture board (warm and soft: Oat ground, Cocoa text, Sage accent, Ember only for "Get help"; levels = three dots filling up; SF Pro Rounded). The plan note called direction A "Harbour" (deep teal and cream); the owner's pick is the board's **Hearth**, which replaces it.
> - **Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn):** the block screen is the board's light **Mist** surface with a **Sage** "Close" button and a Sage "Get help" label, the same for every level and module (this replaces the prep default "solid dark block screen"); the block-screen icon is the {{APP}} mark (an open ring with a dot, Oat on a Sage disk), the **same for every level**: the level is said in the title words, not in the icon; the app has a matching dark appearance ([[06 Wireframes]] §2.2); the urge guide (X2) always uses the dark Hearth colours, as on the board.
> - **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**, applied here: picks, own sites and Custom names are part of the normal iPhone / iCloud backup (Mac build-2 question 1, option c). Copy no longer says they "stay on this phone"; it says they are **never sent to {{APP}}** (O1-Page2, M9, M2 Custom name). Why photos and videos are unchanged: they really are left out of the backup (Step 6).
> - Changed here: M1, M2 and M4 show the level as **one level-dot glyph** (●○○ Nudge, ●●○ Commit, ●●● Lockdown) plus its word; the S1–S3 styling note; T1's Debug row is "Block-screen style" **Hearth (default) · B · C · Plain**. Still no mascot anywhere. No flow step changes.

> [!important] Build 7 two-phone test applied (2026-12-12): owner decisions and build 8 fixes
> Source: repo `docs/log/2026-12-11-build7-phone-test.md`; [[04 PRD]] callout of the same date.
> - **✅ Decided 2026-12-12 (owner):** the 10-min gap applies only between **unlock** requests, across all modules; weakening requests have none; 6 per rolling 24 h unchanged (UR-4; S8, FL-05 step 5) · iOS greys out the Safari extension switch while a Screen Time web filter is on (WB-6; FL-10 step 10) · new `M9-SafariSetup` shown right after a module that wants the Safari list is turned on, plus an "Open Safari extension settings" button in M9 (WB-7; FL-02 step 11a) · new screen **P9 · Requests** with a Partner-tab badge (UR-7) · partner-back request "Ask {name} to be my partner too" with new state `P1-AskedBack` (PA-7; FL-09 steps 8a–8c).
> - **Build 8 fixes** (flows were right, code was not): module states upload on change and right after pairing (PA-4; FL-09 step 9) · adding apps never alerts as "weakened" (FL-02 step 6) · S9 refreshes on the result push (FL-05 step 9) · T2 "Sign in to pair" continues to P3 (FL-09 step 2) · new `P3-Error` next to `P3-Offline` · block-screen second button contrast in light mode · the P8-Lockdown text as drawn.

> [!important] Round 2 (2026-12-13): Squads in v1.0, schedules after release
> Source: [[10 Round 2 to release]] (R2-0 answers) and [[11 Squads]] (design, slice K0). **✅ Decided 2026-12-13 (owner):**
> - **Squads move into v1.0**, before the first App Store release, and are **free** (no Pro gate).
> - **No separate Squad age gate.** Squads follow the app's own minimum age; there is no age-confirm screen (the design's K2-AgeConfirm is dropped).
> - **F5 schedules and allowances come after release.** M5 is not in v1.0.
> - Changed here: new block **K · Squads** (K1–K6) in §1, new flow **FL-11** ([[#12a. FL-11 Squads]]), P1 gets a Squad section, P4 gets `P4-Squad` and `P4-InSquad`, the T1 stub becomes a live "Squad" row, M5 is marked "after release" (FL-02 steps 9–10 too).
> - Squad screens show only display names, roles, check-in states, the mood if shared, kind-free overall streak numbers and week counts. Never a module kind, level, app, site or time of day (brief D7).

> [!important] Legal pack answers (2026-12-15, later): consent before module kinds reach a partner
> Source: [[12 Legal and review pack]] §1 L2, [[04 PRD]] PA-8, [[10 Round 2 to release]] R2-13. **✅ Decided 2026-12-15 (owner adopted our recommendation):** an explicit, separate consent step before any module kind is shared with a partner, withdrawable in Settings. **✅ Confirmed 2026-12-15 (owner, batch 5):** asked before pairing and once more for a new kind of module; without consent alerts still arrive but only the overall state is visible; withdrawable with a switch in T7. Copy and details are Proposed. The same day (✅ owner): new state **`O7-Squad`** (FL-11 step 6a) and the weekly squad answer named in `T7-EraseNotes`. Changed here: new screen **P10 · Show module kinds** (`P10-Ask`, `P10-NewKind`), new flow **FL-09c**, FL-09 step 2a, P5 (`P5-OverallOnly` is used from R2-13), T7 (new row). Also: FL-11 step 15, no squad stats upload while "Share my streak" is off ([[11 Squads]] D16).

**Related:** [[00 Product Brief]] · [[02 Competitor Analysis]] · [[03 Tech Architecture]] · [[04 PRD]] · [[06 Wireframes]] · [[07 Improvement Round 1]] · [[10 Round 2 to release]] · [[11 Squads]]

---

## 0. Ground rules every flow obeys

| # | Rule | Source |
|---|---|---|
| G1 | **Privacy.** Nothing that leaves the device names an app, site, domain, category or token. Outbound data is only counts, levels, states, module kind (`social · gaming · gambling · porn · custom` + slot 1–3), enum codes and timestamps. Typed reasons, "why" notes, Custom labels, urge outcomes and feelings (SO-2), where Get help was opened from, helpline taps and custom domains never leave the phone. | Brief D7; PR-1, PR-2, PR-5 |
| G2 | **The block screen opens {{APP}} directly** (PF-10). Minimum iOS is **26.5** (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**; [[03 Tech Architecture]] §4.5), so there is one path. `ShieldActionDelegate` answers `.none` (stay), `.close` (close the target), `.defer` (ask the configuration extension for a fresh shield) and `.openParentalControlsApp`. On every block screen the secondary button **"Get help"** first writes a **hand-off record** to the App Group, synchronously (unique `id`, module slot or none, the opaque target token for on-device use only, timestamp), then answers `.openParentalControlsApp`; {{APP}} opens on **X1 · Get help** for that record. **Every hand-off record has a unique id; the app routes by id, never by slot**, so the same module twice presents twice. Records older than 10 min are ignored. A token that matches no module still hands off with no slot (→ `X1-Shield-Generic`, PF-09). The token never enters the snapshot or any outbound payload (G1). Whether `.openParentalControlsApp` works under **individual** authorization is **UNVERIFIED** until the Step 1 device check (one sec ships it, release notes v5.2.6, accessed 2026-12-05); if it fails, the notification path (slice F, S5) becomes mandatory. | Brief §2 F3; PF-10; LV-5, UR-1, SO-1; Step 1 |
| G3 | **The shield is a static template** (icon, title, subtitle, a primary and an optional secondary button; colours; since **iOS 26.4** the secondary button can open a submenu of **up to 3 items**, PF-12 — corrected 2026-12-05: 26.4, not iOS 27). No live countdown, no text field, no third top-level button (**verified**, PF-12; PRD Q8 answered). {{APP}} uses **no submenu**: S1–S3 always show primary **"Close"** and secondary **"Get help"** (one constant, `ShieldCopy.getHelp`; the Action ext answers `.close` to any submenu case). Pauses and waits happen **in the app** (S10, S6). The subtitle may show app-written state read from the App Group (`shield.subtitleState.<slot>`, e.g. "No opens left today"); shield text can stay stale until iOS asks the Shield ext again (**UNVERIFIED**, forum 716340 / 766643), so numbers the user relies on live in X1. A multi-step on-shield pause using `.defer` is **parked (Step 1b)**. | PF-12; Step 1 |
| G4 | **Extensions do no network I/O** until verified (PRD Q7, NFR-1). Anything that must reach the backend is done by the **app** (on launch, foreground, `BGAppRefreshTask`, notification action) from a queue in the App Group. | NFR-1, UR-1, TA-1, TA-2 |
| G5 | ~~Hand-off below iOS 26.5 needs notification permission.~~ **Not used on 26.5+** (minimum iOS 26.5, G2): no block screen depends on notification permission. Kept only for slice F (if 26.0–26.4 support or a notification fallback is ever needed): the notification then carries **only the hand-off id**, and the Action ext waits for `add()` to finish before calling its completion handler. Partner-facing pushes still need the partner's permission (ON-7). | Step 1; ON-7 |
| G6 | **Strengthening is immediate; weakening is gated by the module's current level** (Nudge pause, Commit cooldown + reason, Lockdown partner or 24 h; no weakening during an active lock period). | Brief D5; LV-9, LV-10, LV-11 |
| G7 | **No auto-approve.** Silence from the partner or the backend never lifts a shield. | UR-5 |
| G8 | **Offline first.** Shields, levels, cooldowns, allowances, lock periods, the urge guide, Get help with its helplines, and streaks work with no network; outbound events queue with their original timestamps. Only partner features fail, with a clear message. | NFR-2, NFR-4 |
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
> These IDs and state names are **canonical**. [[06 Wireframes]] draws exactly these screens and states; new screens are added here first. `[system]` marks Apple UI that {{APP}} cannot style. Prefixes: **O** onboarding · **M** modules · **S** shields and unlocks · **P** partner · **K** squads (added 2026-12-13) · **X** Get help (was "SOS") · **T** settings.

### O · Onboarding

| ID | Screen | Purpose | States |
|---|---|---|---|
| O1 | Why-first explainer | **2 pages** at first launch, then Home (FL-01): what {{APP}} does and that picks are never sent to {{APP}} (wording changed 2026-12-06: picks are in the normal iPhone backup). No Apple prompt follows them (ON-1). The old page 3 honesty text moved to `O2-PreAlert` (Step 2, 2026-12-05) | `O1-Page1` what it does · `O1-Page2` privacy + "Continue" (→ M1) · ~~`O1-Page3`~~ (retired 2026-12-05 → `O2-PreAlert`) |
| O2 | Screen Time request | Asked **just in time** (FL-01b), the first time the user protects something, never at launch. Hosts the pre-alert, Apple's `.individual` authorisation prompt and its result (ON-2) | `O2-PreAlert` (sheet before Apple's prompt: the honesty text "you can switch this off in Settings; if you have a partner, they would be told" + exactly **one** button "Continue" (HIG Privacy, verified); swipe-dismiss is allowed and returns to Home with nothing saved; added 2026-12-05) · `O2-Requesting` (system prompt up) · `O2-Error` (request threw; plain-language reason + "Try again") · `O2-Fake` (Simulator only: approve / deny switch, NFR-6) |
| — | Apple authorisation prompt `[system]` | Face ID / passcode confirmation | — |
| O3 | Screen Time is off | Explains that shields cannot work and how to allow it in iOS Settings; shown **as a sheet** over Home after "Don't Allow" in FL-01b (ON-3) | `O3-Denied` (sheet; the module is saved as "needs access" → `M1-NeedsAccess`) · `O3-Resume` (access detected as approved on foreground; "Continue with {Module}" continues the module that was waiting, "Not now" leaves it waiting; if O3 was already closed, Home shows the same offer as a banner until the module is set up) |
| O4 | ~~First module setup~~ | **Retired 2026-12-05 (Step 2):** no multi-module setup at first launch. Modules are added one at a time from Home ("Protect your first app" or "+") through FL-01b / FL-02: kind → level → (Lockdown, no partner: `M4-NeedsLockPeriod`) → access gate → M3 → apply. ID not reused | ~~`O4-Default`~~ · ~~`O4-NeedsLockPeriod`~~ (→ `M4-NeedsLockPeriod`) · ~~`O4-NoAccess`~~ (→ `M1-NeedsAccess`) |
| O5 | Your why (optional) | First "why" note, skippable (SO-3). **Not on the first-run path** since 2026-12-05 (Step 2); the why is written from X4 at any time. ID kept, currently unused. Stays **text only** (Step 6, 2026-12-05): if it is ever used again it says "Add photos later in Your why" | `O5-Empty` · `O5-Filled` |
| O6 | Applying protection | Applies shields for **the module just set up**, runs its self-check, shows the result; the last step of FL-01b and of every add-module flow (ON-6, TA-5) | `O6-Applying` · `O6-Protected` · `O6-Partial` (some modules "Not protected", fix steps) |
| O7 | Notification pre-prompt | One-line reason shown once before the system notification prompt, with exactly **one** button "Continue" (same rule as `O2-PreAlert`; swipe-dismiss returns without the prompt; 2026-12-05) (ON-7) | `O7-Pairing` · `O7-Partner` (became someone's partner, incl. the supporter path FL-09b: "{name} counts on you") · `O7-Squad` (after a squad is created or joined, only if permission was never asked, once; ✅ owner 2026-12-15) · `O7-Allowance` · ~~`O7-ShieldHandoff`~~ (dropped 2026-12-05: only needed below iOS 26.5, slice F; Q2) |
| — | Notification permission prompt `[system]` | — | — |

### M · Modules

| ID | Screen | Purpose | States |
|---|---|---|---|
| M1 | Home | The first screen after the intro (FL-01). Module list with level (one level-dot glyph ●○○ / ●●○ / ●●● + its word, never red; Step 5 prep 2026-12-05, dots since Step 5 2026-12-06), streak and protection state; "Get help" always visible on **every** variant (SO-1; on `M1-Supporter` it may be drawn smaller, never hidden); the **"+" button is always visible**; partner card. Variant order (first match wins): was approved and now not → `M1-NoAccess`; modules but never approved → `M1-NeedsAccess`; then the protected / failing states; else `M1-Supporter` or `M1-Start` | `M1-Start` (added 2026-12-05: no modules, supporting nobody; three cards: "Protect your first app" (top, → FL-01b), "Add a partner" with "With a partner, Gambling and Porn need no lock period" (→ P1), "Supporting a friend? Enter a code" (→ FL-09b)) · `M1-Supporter` (added 2026-12-05: no modules, partner for ≥ 1 friend; friend rows from P5 data, open requests, quiet link "Want help for yourself too? Set up ›" → FL-01b; no Screen Time banner, no module list) · `M1-NeedsAccess` (added 2026-12-05: **amber**; a module is saved but Screen Time was never approved; "Blocking needs Screen Time access" + "Allow…" → FL-01b gate) · ~~`M1-Empty`~~ (retired 2026-12-05 → `M1-Start`) · `M1-Protected` · `M1-Repaired` (banner "Protection repaired") · `M1-NotProtected` (module(s) failed re-apply) · `M1-NeedsRepick` (MO-7) · `M1-NoAccess` (red; **only** when access was approved before and is now off, i.e. revoked; links to T6; 2026-12-05) · `M1-UnpairedCard` (one-time card for whoever did not unpair: "{name} unpaired from you on {date, time}. You no longer see their modules or alerts." + "Got it"; PA-5) |
| M2 | Module detail | Targets summary (counts + Apple `Label(token)`), level, schedule, allowance / open cap, lock period, web filter, streak; Custom label edit (MO-4); a "Get help" link (same label and destination as everywhere, SO-1; added 2026-12-05); the level shows as **one** level-dot glyph with its word (Step 5, 2026-12-06), and an active lock period as a calendar line "until 3 Mar", never as a second lock symbol (Step 5 prep, 2026-12-05; feedback #9) | `M2-Empty` (no targets) · `M2-Loaded` · `M2-Error` (needs re-picking or not protected) · `M2-Locked` (active lock period; weakening controls disabled with end date) · `M2-PendingChange` (a 24 h weakening is waiting) · `M2-RequestSent` (an "Ask partner" request is open: View · Withdraw request; ✅ Decided 2026-12-04) · `M2-Off` (module disabled, streak frozen) |
| M3 | Target picker | Hosts `FamilyActivityPicker` `[system]` for one module; shows counts and the cap (MO-2, MO-3). For **Porn** and **Gambling** the picker gets a header line (`FamilyActivityPicker(headerText:footerText:selection:)`; 2026-12-05, Step 4): Porn "Pick apps here. Apple's filter already blocks most adult sites. The Websites list comes from this phone, not from {{APP}}. You can ignore it." · Gambling "Pick apps here. {{APP}}'s list already blocks the main Swiss and foreign gambling sites; add others in Web blocking. The Websites list comes from this phone, not from {{APP}}. You can ignore it." Neither claims every site is blocked (40-site list, WB-2; Apple's filter catches most, not all, WB-1; review fix 2026-12-05). The first sentence is shown only while that module's filter is on (adult filter for Porn, gambling list for Gambling); with it switched off in M9, only "The Websites list comes from this phone, not from {{APP}}. You can ignore it." (review fix 2026-12-05). {{APP}} cannot hide that list (**UNVERIFIED** where its entries come from: [[research/round1/web-blocking]] claim 22) | `M3-Picking` · `M3-NearCap` (≥ 40 tokens; suggest categories) · `M3-OverCap` (> 50; save blocked, "remove N") · `M3-Saved` |
| M4 | Level picker | Nudge / Commit / Lockdown, one sentence each, each with its level-dot glyph (LV-1; dots since Step 5, 2026-12-06) | `M4-Default` · `M4-NeedsLockPeriod` (Lockdown, no partner, LV-12: three choices "Add a partner first" (→ P1, module not saved yet) / "Set a lock period" (→ M6) / "Lower to Commit"; skipped when a partner exists; 2026-12-05) · `M4-Weakening` (a lower level picked; continues to M7) |
| M5 | Schedule and limits | **After release** (✅ owner 2026-12-13: F5 moves to after the first App Store release; not in v1.0). In v1.0 every module is "Always" (SC-2), Nudge keeps the fixed pause and open cap (LV-2, LV-3), and M2's schedule and allowance rows promise nothing ([[10 Round 2 to release]] R2-4). Planned content: Always / up to 4 windows (SC-1, SC-2); allowance for Commit (SC-3); open cap and pause for Nudge (LV-2, LV-3) | `M5-Always` · `M5-Windows` · `M5-Allowance` · `M5-OpenCap` · `M5-Invalid` (bad window, > 4 windows) |
| M6 | Lock period | Choose 1 d / 7 d / 30 d / 90 d / 1 y / custom date (LV-8) | `M6-Choose` · `M6-Active` (extend only; no shorten / pause / end control) · `M6-Ended` (period over; module stays Lockdown) |
| M7 | Weakening gate | The gate a weakening must pass, by current level (LV-10, LV-11); a "Get help" link opens X1 with a "Lower the level" card (SO-1; added 2026-12-05) | `M7-Nudge` (pause + confirm) · `M7-Commit` (cooldown + typed reason) · `M7-LockdownChoice` ("Ask partner" / "Wait 24 h") · `M7-LockActive` (no weakening until the date) · `M7-Sent` (waiting for partner) · `M7-Denied` · `M7-Expired` |
| M8 | Pending change | Countdown for a 24 h weakening, with "Cancel" (LV-11) | `M8-Waiting` · `M8-Applied` · `M8-Cancelled` · `M8-Replaced` (a newer change restarted the 24 h) |
| M9 | Web blocking | Reached from M2's "Web blocking" row (Porn, Gambling, Custom). Apple's adult filter (Porn), the shipped gambling list with its name, count, version and checked date (Gambling), and **your own sites**, at most 10 across all modules (WB-1…WB-5). Adding a site is a strengthening (applied at once); removing one or turning a filter off goes to M7 (FL-06). Re-specified 2026-12-05 (Step 4) | `M9-Default` (footer "Sites are never sent to {{APP}}." (was "Sites stay on this phone.", changed 2026-12-06: own sites are in the normal iPhone backup); Porn variant: "Adult websites: blocked by Apple's filter" + "Catches most adult sites, not all. Add one it misses below."; Gambling variant: "Swiss gambling sites + top foreign casinos · 40 sites · List v1 · checked {date}"; Custom variant: own sites only) · `M9-ListCapped` (the bundled list holds more than 40 domains: "Top 40" + "iOS lets an app block 50 sites by name. 10 are kept for your own.") · `M9-InvalidDomain` (inline error; a pasted address like "https://example.com/poker" offers "Use example.com?") · `M9-OwnSitesFull` (added 2026-12-05: "You can add 10 sites. Remove one first."; the add field is disabled) · `M9-NoAccess` (Screen Time never approved → the FL-01b gate (`O2-PreAlert`); approved before and now revoked → "Turn back on" → T6) · `M9-SafariSetup` (added 2026-12-12, WB-7: the Safari extension setup sheet, shown right after a module that wants the Safari list is turned on while the list is "Not set up" or "Switched off", and from the Safari list section; "Not now" closes it). The Safari list section always has an **"Open Safari extension settings"** button (WB-7, ✅ 2026-12-12) |
| M10 | Streak history | 90-day calendar: clean / assisted / broken / off days, unlock counts and own reasons (ST-6, UR-6) | `M10-Empty` · `M10-Loaded` |

### S · Shields and unlocks

| ID | Screen | Purpose | States |
|---|---|---|---|
| S1 | Nudge shield (Shield ext) | Block screen for a Nudge target: "Close" or "Get help". Opening on purpose goes Get help → X1-Shield-Nudge → S10 (LV-2, LV-3) | `S1-Default` (title "{Module}: pause first"; Close · Get help; was `S1-Pause`) · `S1-CapReached` (subtitle "No opens left today"; Close · Get help) · *parked (Step 1b):* `S1-Waiting`, `S1-Ready` |
| S2 | Commit shield (Shield ext) | Block screen for a Commit target; the wait and the reason happen in the app (S6) (LV-4…LV-6) | `S2-Default` (title "{Module}: wait, then say why", never "Pause"; Close · Get help; was `S2-Start`) · `S2-AllowanceUsed` (subtitle "Today's minutes are used") · *parked (Step 1b):* `S2-Cooling`, `S2-Ready` |
| S3 | Lockdown shield (Shield ext) | Hard block screen: no open button (LV-7) | `S3-Locked` (title "{Module} is locked"; Close · Get help) · `S3-LockedUntil` (subtitle "Locked until 3 Mar, 14:00") · `S3-RequestPending` (subtitle "Request sent at 14:02"; since build 6, Step 2D) · ~~`S3-NoNotifications`~~ (dropped 2026-12-05: minimum iOS 26.5) |
| S4 | Web block | Blocked site in Safari / web views (WB-1, WB-2, WB-4). `S4-Filter` is Safari's own "restricted" page, so it has **no "Get help"**; {{APP}} copy never promises otherwise (2026-12-05, Step 4) | `S4-Filter` (Apple's adult-filter page `[system]`, not stylable) · `S4-Domain` (a site **picked with `FamilyActivityPicker`**, i.e. a `WebDomainToken` in `shield.webDomains`; uses the S1–S3 template of its module's level). Shipped-list and custom domains are strings, which work only in `webContent.blockedByFilter`, so they always show **`S4-Filter`**, Apple's block page, never a template (PF-13) |
| S5 | Hand-off notification | **Not used** (minimum iOS 26.5, G2, G5). ID reserved for slice F: a notification hand-off for iOS 26.0–26.4, or the fallback if `.openParentalControlsApp` fails under individual authorization. It would carry only the hand-off id | — (old `S5-Pause` · `S5-Reason` · `S5-Help` · `S5-Stale` retired; the 10-min stale rule now lives in G2) |
| S6 | Commit wait + reason (in the app) | Reached from `X1-Shield-Commit`: runs the cooldown step in the app, then takes a typed reason of ≥ 15 characters; lifts the block on submit (LV-4, LV-5, LV-6) | `S6-Cooling` (live countdown and "Ready at 14:03"; counts only while {{APP}} is in front; LV-4 leave-and-return rule unchanged) · `S6-Entry` · `S6-TooShort` · `S6-Done` ("Open for 10 min") · `S6-AllowanceUsed` (same chain, grants a 5-min extension, LV-6) · ~~`S6-Expired`~~ (dropped 2026-12-05: the app owns the timer) |
| S7 | ~~Shield help~~ → **merged into X1 · Get help** (2026-12-05) | Redirect only; never re-specified. `S7-Paired` → `X1-Shield-Lockdown-Paired` · `S7-Solo` → `X1-Shield-Lockdown-Solo` · `S7-LockActive` → `X1-Shield-LockActive` | — |
| S8 | Unlock request | Pick 5 / 15 / 30 / 60 min (default 15) and an optional preset reason; send (UR-1, UR-4) | `S8-Compose` · `S8-Sending` · `S8-LimitReached` (6 in a rolling 24 h, or less than 10 min since my last **unlock** request (✅ 2026-12-12: the gap is for unlock requests only); shows the next allowed time) · `S8-Offline` (cannot send; offers Get help) · `S8-Error` |
| S9 | Unlock status | Lifecycle of the latest request (UR-2…UR-5) | `S9-Waiting` · `S9-Approved` (applying) · `S9-Active` ("Gaming open until 14:17") · `S9-Ended` ("Gaming is shielded again") · `S9-Denied` · `S9-NoAnswer` (expired after 30 min) · `S9-ApprovalStale` (approved but not applied within 10 min) |
| S10 | Nudge pause (in the app) | Reached from `X1-Shield-Nudge`: a short breathing pause, then the user may open the target for 10 min (LV-2, LV-3) | `S10-Breathing` (8 s, breathing guide; "Open" disabled) · `S10-Ready` ("Open for 10 min · N opens left today") · `S10-Done` ("Open Social from your Home Screen. It stays open until 14:13.") |

> [!info] Block-screen styling (Step 5, 2026-12-06; prep 2026-12-05)
> S1–S3 (and `S4-Domain`) are styled from one `ShieldStyleSpec`, which the in-app `ShieldPreview` also uses. Hearth ([[00 Product Brief]] D11, ✅ owner 2026-12-06): a light **Mist** surface, the {{APP}} mark (open ring with a dot, Oat on a Sage disk) drawn in code and **the same for every level**, a **Sage** "Close" button with white text and a Sage "Get help" label, fixed colours that do not follow light / dark ([[06 Wireframes]] §2.2 and §6; **Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn)**). **Lockdown is never red.** The TestFlight Debug row "Block-screen style" (T1) defaults to Hearth and can switch to B, C or Plain (Step 1's system styling) for comparison. Texts are unchanged (owned by Steps 1 and 3).

### P · Partner

| ID | Screen | Purpose | States |
|---|---|---|---|
| P1 | Partner hub | "My partner" and "I'm partner for" (PA-3, PA-4, PA-6) | `P1-NoPartner` (supporter variant, 2026-12-05: "You're supporting {name}. Want a partner for yourself? Invite ›") · `P1-InvitePending` · `P1-Paired` · `P1-Mutual` · `P1-NotificationsOff` (persistent warning, ON-7) · `P1-AskedBack` (added 2026-12-12, PA-7: I'm partner for {name} and asked "{name}, be my partner too"; shows "Waiting for {name}" with Cancel). P1-Paired shows **"Ask {name} to be my partner too"** to the partner while that partner has no partner of their own. The Partner tab shows a badge with the number of open items to answer (UR-7). **Squad section** (added 2026-12-13, SQ-1, SQ-3): in a squad, one row "{owner}'s squad · {n} members" → K1; in no squad, "Start a squad" (→ K2) and "Join with a code" (→ P4). The partner rows above never mix with squad members (SQ-14) |
| P2 | Sign in | Account creation at first pairing step: Apple or email magic link, then display name (ON-5) | `P2-Choose` · `P2-EmailSent` · `P2-LinkExpired` · `P2-DisplayName` (1–30 chars) · `P2-Error` |
| — | Sign in with Apple sheet `[system]` | — | — |
| P3 | Invite | 8-character code + universal link, 24 h, single use; share sheet (PA-1) | `P3-Creating` · `P3-Ready` (code, link, expiry) · `P3-Expired` · `P3-Offline` (only when there is no connection) · `P3-Error` (added 2026-12-12: any other failure, "Couldn't make an invite. Try again."; build 7 always showed "offline") |
| P4 | Accept invite | Enter a code or open a link; confirm the inviter's display name (PA-2). Also the start of the supporter path (FL-09b) | `P4-Entry` (code field + system **Paste** button (never reads the pasteboard on appear) + "I don't have a code yet" (→ M1, with a hint how to get one); the code is trimmed and upper-cased; 2026-12-05) · `P4-Confirm` · `P4-Error` (one generic message for expired / used / unknown) · `P4-RateLimited` · `P4-Self` · `P4-AlreadyPaired` (inviter already has a partner) · `P4-PartnerCap` (already partner for 5) · `P4-Squad` (added 2026-12-13, SQ-3: the code is a squad code; "{inviter} invites you to their squad", the K2 shared-data list and the line "Everyone in the squad will know you use {{APP}}."; Join / Cancel. No member count, no squad name) · `P4-InSquad` (added 2026-12-13, SQ-3: I am already in a squad; "You're already in a squad. Leave it first to join another."; checked on the phone first). A full, expired or used squad code, a 30-day removal bar or a block (either way) shows the same `P4-Error` (SQ-3, D13 in [[11 Squads]]) |
| P5 | Friend overview | What a partner may see (with the friend's consent to show module kinds, PA-8): per module kind on/off, level, lock end, streaks, last check-in with the fixed line "You're alerted if there's no check-in for 36 h" (information, nothing to change, no timing promised; replaced by "{name} hasn't turned on any modules yet." while no module is on; 2026-12-05), open requests, recent alerts; **no** app, site, label, reason or minutes (PA-4, ST-4, UR-6) | `P5-Loaded` · `P5-Stale` (last update older than 36 h) · `P5-OverallOnly` (until R2-13 not used; **from R2-13** shown when the friend has not agreed, or no longer agrees, to show module kinds (PA-8, ✅ owner 2026-12-15): overall state, module count, best streak, last check-in, open requests and alerts worded "a module"; no kinds or levels) · `P5-Empty` (friend has no module on) |
| P6 | Request decision | Partner answers an unlock request or a Lockdown weakening request in the app (push actions do the same) (UR-2, LV-11) | `P6-Unlock` (Approve · Approve for… · Deny) · `P6-Weakening` ("Gambling: Lockdown → Commit"; Approve · Deny) · `P6-Answered` · `P6-Expired` |
| P7 | Alerts | Tamper / "hard moment" / status feed with "Message them" (TA-6) | `P7-Revoked` · `P7-Silent` · `P7-BackOnline` · `P7-Restored` · `P7-Weakened` · `P7-WeakeningStarted` · `P7-SOS` (shown as "{name} is having a hard moment."; the ID keeps its old name, the word "SOS" is never shown) · `P7-Unpaired` (who and when only; ✅ Decided 2026-12-04: delivered as the Home card `M1-UnpairedCard`, not as a feed row) · `P7-Empty` |
| P8 | Unpair | Confirm ending a pairing, always immediate for either side at every level (PA-5, ✅ Decided 2026-12-04) | `P8-Immediate` (plain confirm) · `P8-Lockdown` (plain confirm plus an info banner naming the Lockdown modules that stay at Lockdown) · `P8-Done` · `P8-Error` (offline / server error, nothing changed) |
| P9 | Requests | Added 2026-12-12 (UR-7, PA-7, ✅ owner). "Requests" entry in the Partner tab; the tab badge counts open items I must answer. **To answer** (as partner): incoming unlock and weakening requests (tap → P6-Unlock / P6-Weakening) and incoming partner-back requests (Accept · Decline). **Mine** (as protected user): my own open requests with status (tap → S9, M7-Sent; a partner-back request I sent → Cancel). Shows only display name, module kind, minutes, level change, times (PR-1) | `P9-List` (sections To answer · Mine) · `P9-PartnerBack` (an incoming partner-back request: "{name} asks you to be their partner too" · Accept · Decline) · `P9-Empty` ("Nothing waiting. Requests from {partner} and your own show up here.") · `P9-Offline` (cached list + offline banner) |
| P10 | Show module kinds | Added 2026-12-15 (PA-8, ✅ owner: asked before pairing and once more per new kind; layout and copy Proposed, exact EN and DE text in [[06 Wireframes]] P10). Separate consent screen, never pre-ticked; pairing goes on with either answer (FL-09c) | `P10-Ask` (before P3 makes an invite or before a PA-7 partner-back request; once after the update for people already paired; from the T7 switch: lists the kinds {partner} would see, e.g. "Gambling: Lockdown"; "A module's kind can show what you're working on. You can stop this any time in Settings › Privacy."; two equal buttons "Show module kinds" · "Don't show kinds") · `P10-NewKind` (consent on and a module of a new kind is added: "Show '{kind}' to {partner} too?" · "Show" · "Stop showing kinds") |

### K · Squads (added 2026-12-13, ✅ owner: v1.0)

> [!info] What a squad shows (SQ-5, brief D7)
> One squad per user, 3–8 members, no squad name ("{owner}'s squad"). Squad screens show per member only: display name, role, "Weekly check-in ✓ / not yet", the mood (only if that member shares it, and only after I answered this week), the overall streak number (kind-free; "—" when older than 7 days or not shared) and "could use some encouragement this week". **Never:** a module kind, level, lock end, modules-on count, protection state, heartbeat, unlocks, alerts, SOS, a time of day, or anything from before my join week. Design and reasons: [[11 Squads]].

| ID | Screen | Purpose | States |
|---|---|---|---|
| K1 | Squad home | Reached from P1's Squad section, T1's "Squad" row and every squad push (one squad per user, so no id). **Live** (✅ owner 2026-12-15: current state on every open or refresh, no daily snapshot; only pushes wait for the 18:00 digest). Members list, this week's Weekly check-in, the squad streak in weeks, Invite (SQ-4, SQ-5, SQ-7) | `K1-None` (no squad: "Start a squad" → K2 · "Join with a code" → P4) · `K1-Forming` (fewer than 3 members: names only and a prominent "Invite {n} more"; no stats) · `K1-Active` (members, check-in states, moods if revealed, streak numbers, "Squad streak: {n} weeks", "Do your Weekly check-in" → K4) · `K1-WeekComplete` (once after a completed week: "Everyone checked in. {n} weeks in a row."; respects Reduce Motion) · `K1-Removed` (once after removal: "You're no longer in this squad." + "Got it" → K1-None) · `K1-Offline` (cached view + offline banner) · `K1-Error` (load failed, "Try again") |
| K2 | Start a squad | Explain, then create (SQ-1) | `K2-Explain` (what the squad sees, from the same allowlist as T7; the lines "Everyone in your squad will know you use {{APP}}." and "Your streak can show that a relapse happened, never which vice."; "Start a squad") · `K2-NeedsAccount` (not signed in or anonymous → P2, then back here) · `K2-Creating` (progress; on success → K1-Forming) |
| K3 | Squad invite | A clone of P3 for a squad: 8-character code + link, 24 h, single use; any member may invite (SQ-2) | `K3-Ready` (code, link, expiry, share sheet) · `K3-Expired` ("New code") · `K3-Full` ("Your squad is full: 8 people, counting open invites.") · `K3-Offline` · `K3-Error` |
| K4 | Weekly check-in sheet | One answer per ISO week, changeable within the week: Good / Mixed / Rough / Just checking in (SQ-6, SQ-8). Always called "**Weekly** check-in", never just "check-in" (the 36 h check-in is another thing, TA-3) | `K4-Ask` (the four answers) · `K4-Confirm` ("Your squad will see: {what}." built from my sharing settings) · `K4-Done` (saved; once, if I do not share my answer yet: "Let your squad see how your week went?" Yes / Not now; D5 in [[11 Squads]]) |
| K5 | Member sheet | Opened from a member row on K1 (SQ-9, SQ-11, SQ-12) | `K5-Default` (Cheer · Block · Report; the owner also sees Remove; my own row has no sheet) · `K5-CheerSent` ("Cheer sent. {name} gets it this evening.") · `K5-CheerLimit` ("You already cheered {name} today.") · `K5-ConfirmRemove` (owner only: "Remove {name}? They can't rejoin for 30 days.") · `K5-ConfirmBlock` ("Block {name}? You can't be in a squad together. They aren't told."; then offers "Leave the squad") |
| K6 | Squad settings | My sharing switches, what is shared, Leave, Report (SQ-8, SQ-10, SQ-13) | `K6-Default` ("Share my streak" (on by default); "Let my squad see my weekly answer. A Rough answer shows on the squad screen and sends them one notification that evening." (off by default; copy changed 2026-12-15 for the live screen); "What your squad sees" list; Leave; Report) · `K6-ConfirmLeave` ("Leave {owner}'s squad?") · `K6-ConfirmLeaveOwner` (I am the owner: "{name} becomes owner." or, as the last member, "The squad ends.") |

- No age-confirm screen: Squads follow the app's own minimum age (✅ owner 2026-12-13; K2-AgeConfirm from the design pass is dropped).
- Push taps (`push.squad_member_joined`, `push.squad_rough_week`, `push.squad_cheer`, `push.squad_week_complete`) open K1; `push.squad_removed` opens `K1-Removed`. X (Get help) is unchanged: the squad is never a crisis channel.

### X · Get help (was "SOS"; renamed 2026-12-05, Step 3)

| ID | Screen | Purpose | States |
|---|---|---|---|
| X1 | **Get help** (was "SOS hub") | The **one** help screen, reached from every entry: M1 (every variant), M2, M7, Settings (T1) and every block screen (G2 hand-off), each with the same label "Get help" (SO-1). Title "Get help" and one purpose line ("A strong urge feels urgent, but it rises and falls. Pick one thing below. You can close this any time."). Blocks, top to bottom: **block 0** the context card (only from a block screen or the weakening gate; built from `UnlockEngine.decide`) · **block 1** "Get through the urge · 10 min" → X2 · **block 2** "Remember why": the first line of the why text plus **one thumbnail** (from a block screen, that module's own media first, else the general why's; added 2026-12-05, Step 6) → X4 (the thumbnail → `X4-Viewer`); never autoplays · **block 3** "Reach someone": "Message {partner}" (→ X5) or "Add a partner", then the helplines (was X6) for **every** module and every entry, ordered by context, then the emergency footer "{{APP}} isn't a crisis service. In danger right now? Call 144 or 112." (SO-1…SO-5, LV-2…LV-7, LV-11, UR-1) | Shield entry (Step 1): `X1-Shield-Nudge` ("Open {Module} after a pause · N opens left today" → S10) · `X1-Shield-CapReached` ("No opens left today. It resets at midnight."; no open) · `X1-Shield-Commit` ("Wait {n}, then write one sentence. Then it opens for 10 min." → S6) · `X1-Shield-Lockdown-Paired` ("Ask {partner} to open it" → S8, or S9 while a request is open; live since build 6, Step 2D) · `X1-Shield-Lockdown-Solo` (no partner, no lock period: no way to open; "Lower the level: 24 h wait" → FL-06) · `X1-Shield-LockActive` (active lock period: "Locked until 3 Mar, 14:00"; no way to open) · `X1-Shield-Open` ("Social is open until 14:13"; only when **this** target is open: the open lifts one target, so a second app or site of the same module is still blocked during it) · `X1-Shield-OpenToo` (added 2026-12-05, Step 1 review: the module has a live open but this hand-off's target is a different app or site, still blocked; "Open it too (until 14:13)" lifts it until the **same** time, counts no open and asks no pause, wait or reason; the open stays one per module) · `X1-Shield-Generic` (hand-off without a slot, PF-09: "This block needs a refresh. Re-pick its apps in {{APP}}.") · Other entries (Step 3, 2026-12-05): `X1-Home-Paired` (from M1, M2 or T1 with a partner: no block 0, "Message {partner}"; from M7 block 0 is a "Lower {Module}'s level" card that repeats the gate's path for that module: "Wait 24 h, then it changes", "Ask {partner}" (live since build 6, Step 2D: closes Get help and M7 sends the request) or "Locked until …", LV-11) · `X1-Home-Solo` (same, no partner: "Add a partner" instead). From M2 / M7 of a Gambling module the helpline order puts SOS Spielsucht first. Retired 2026-12-05: `X1-Paired` → `X1-Home-Paired`, `X1-Solo` → `X1-Home-Solo`, `X1-Gambling` → helplines are always shown (no separate state) |
| X2 | Urge guide "Get through the urge · 10 min" | 10:00 countdown, breathing guide, a prompt every 2 min, a visible "Stop" at any time; offline (SO-2). Prompts promise nothing ("Urges usually rise and fall. Notice where you feel it."; no "will pass", no "already weaker"). The 10-minute length is an **assumption** (no study supports an exact length) | `X2-Running` · `X2-Resumed` (returned after leaving) · `X2-Done` |
| X3 | Urge check-out | "Did you get through it?" **Yes, I did / Not this time**, then optional "The urge now: weaker / about the same / stronger"; stored on device only, part of the private on-device journal (SO-2, PR-2, PR-4). Re-specified 2026-12-05 (Step 3; **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**); the 1–5 score is removed | `X3-Ask` (outcome question; the optional feeling row is drawn **above** the two outcome buttons, because an outcome saves at once (2026-12-05, Step 3 review); "Only you see this."; "Skip") · `X3-Saved` ("You got through N of M urges this month"; after "Not this time": "That's okay. Noticing it is a start."; buttons "Done" and "Urge still strong? Get help" → X1) |
| X4 | My why | View / edit the general note and per-module notes, each with optional **photos and videos** (SO-3; media added 2026-12-05, Step 6, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**). Media is picked with Apple's photo picker (no permission prompt), stored **only on this phone** and never shown on a block screen. Footer: "{{APP}} never uploads your notes, photos or videos." | `X4-Empty` (no text **and** no media) · `X4-View` · `X4-Edit` · `X4-Media` (media strip under each note: thumbnails plus an "Add photo or video" tile while under the limit, 6 for the general why and 3 per module; each item's menu: Caption (≤ 120 characters, read by VoiceOver) · Delete) · `X4-Importing` (progress while an item, mostly a video, is prepared) · `X4-ImportFailed` (nothing added; one message per reason: not downloaded from iCloud "This photo is still in iCloud. Try again with internet." (video: "This video is …") · video too long "Videos can be up to 60 seconds" · unsupported format · limit reached · write failed) · `X4-Viewer` (full screen, paged; photos without zoom; videos start muted, loop, one tap for sound; caption; Close) |
| — | Photo picker `[system]` | Apple's `PhotosPicker`, runs outside {{APP}}: no "Allow access to Photos" question, {{APP}} sees only the picked items (PF-34) | — |
| X5 | Message partner | Result of the one-tap "Message {partner}" (SO-4). The X1 button carries the disclosure "{partner} gets: '{name} is having a hard moment.' Nothing else." | `X5-Sent` · `X5-Queued` (offline; sends later) · `X5-Throttled` (1 per 10 min) |
| X6 | ~~Helplines~~ → **retired as a screen** (2026-12-05, Step 3) | Redirect only. Its content is the "Reach someone" block of X1 (helpline rows for every module, SO-5). `X6-Default` → X1 block 3 | — |

### T · Settings

| ID | Screen | Purpose | States |
|---|---|---|---|
| T1 | Settings | Entry to all settings; a live **"Squad"** row → K1 (replaces the "Squads, coming soon" stub, ✅ owner 2026-12-13: Squads in v1.0; [[04 PRD]] F6b); a "Get help" row (SO-1; added 2026-12-05). TestFlight builds only (`DEBUG_TESTFLIGHT`, never an App Store build): a hidden **Debug** section with "Opens left today = 0" (Step 1), "Check-in reminder after 2 min" (Step 2) and **"Block-screen style" Hearth · B · C · Plain** (Step 5 prep 2026-12-05; since Step 5, 2026-12-06, **Hearth is the default** and "A" means Hearth; changes only the block screens and `ShieldPreview`, never the app's own screens; removed with the other rows before the first App Store build; [[06 Wireframes]] §2.2) | `T1-Default` |
| T2 | Account | Sign in, display name, export, delete (PR-4). "Delete account" also **erases the private on-device journal** on this phone: why text, why photos and videos, Commit reasons, urge answers (Step 6, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**). For a Sign in with Apple account, "Delete everything" first shows the Apple sheet once more, so {{APP}} can also remove the Apple sign-in (guideline 5.1.1(v); `revoke-apple` deployed 2026-12-13, works fully from TestFlight build 10 (build 9 was skipped), see [[03 Tech Architecture]] §8.1). Cancelling the Apple sheet deletes nothing and returns to `T2-DeleteConfirm`, which then also offers **"Delete without Apple confirmation"** (iOS may report a missing Apple Account as a cancel, so deletion must never get stuck there). If removing the Apple sign-in fails, the account is still deleted and `T2-Deleted` adds one line on how to remove it in iPhone Settings | `T2-SignedOut` · `T2-SignedIn` · `T2-Exporting` · `T2-DeleteConfirm` · `T2-Deleted` |
| T3 | ~~Check-ins~~ | **Retired 2026-12-05 (Step 2, ✅ owner):** the check-in is fixed at 36 h with no setting (TA-3); the partner sees it as information on P5. ID not reused | ~~`T3-Default`~~ · ~~`T3-NoPartner`~~ |
| T4 | Notifications | Permission state, *Discreet notifications* (PR-5) | `T4-Allowed` · `T4-Denied` (link to iOS Settings) |
| T5 | Protection status | Last self-check, per-module result, repaired count (TA-5, NFR-7) | `T5-OK` · `T5-Repaired` · `T5-Failed` (fix steps) · `T5-Checking` |
| T6 | Protection off | Full-screen takeover when authorisation is not `.approved` (TA-7) | `T6-Revoked` · `T6-Restoring` · `T6-Restored` |
| T7 | Privacy and about | Privacy policy, what is shared (live list from the allowlist), blocklist version (PR-6, WB-3); while paired as the protected user, a switch **"Show module kinds to {partner}"** (PA-8, from R2-13, ✅ owner 2026-12-15: off → the partner sees the overall state only, at once; on → `P10-Ask`); the destructive row **"Erase notes and photos on this phone"** (PR-4; added 2026-12-05, Step 6, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**) | `T7-Default` · `T7-EraseNotes` (confirmation: names what goes (why text, why photos and videos, Commit reasons, urge answers, weekly squad answer (added ✅ owner 2026-12-15)) and what stays (modules, levels, streaks, account); "Erase" (destructive) / "Cancel") · `T7-Erased` ("Erased from this phone."; X4 shows `X4-Empty`) |

---

## 2. Flow map

```mermaid
flowchart LR
  FL01["FL-01 Onboarding<br/>2 pages → Home"] --> FL01B["FL-01b First protection<br/>(just in time)"]
  FL01B --> FL02["FL-02 Module setup"]
  FL01 -.optional.-> FL09["FL-09 Partner pairing"]
  FL01 -.supporter.-> FL09B["FL-09b Supporter path"]
  FL02 --> SH{"Target opened"}
  SH -->|Nudge| FL03["FL-03 Nudge shield"]
  SH -->|Commit| FL04["FL-04 Commit shield"]
  SH -->|Lockdown| FL05["FL-05 Lockdown + unlock request"]
  FL03 & FL04 & FL05 -->|"Get help → X1"| FL08["FL-08 Get help"]
  FL02 -->|less strict| FL06["FL-06 Weakening"]
  FL06 -->|Lockdown| FL09
  FL10["FL-10 Self-check<br/>every launch"] --> FL07["FL-07 Tamper alert"]
  FL07 --> P7["Partner P7 Alerts"]
  FL05 --> P6["Partner P6 Decision"]
  FL06 --> P6
  FL09 -.->|"P1 Squad section / code"| FL11["FL-11 Squads<br/>(v1.0, 2026-12-13)"]
```

| Flow | Stories covered |
|---|---|
| [[#3. FL-01 Onboarding]] | ON-1, ON-3, ON-4, ON-6, ON-7, TA-7, NFR-6, NFR-13, PR-3 |
| [[#FL-01b First protection (just in time)]] | ON-2, ON-3, ON-6, LV-1, LV-12, MO-2, TA-5, NFR-6 |
| [[#4. FL-02 Module setup]] | MO-1…MO-7, LV-1, LV-8, LV-9, LV-12, WB-1…WB-5, SC-1…SC-5, ON-7 |
| [[#5. FL-03 Nudge shield]] | LV-2, LV-3, MO-6, SC-4, SC-6, ST-2, SO-1, UR-1 |
| [[#6. FL-04 Commit shield]] | LV-4, LV-5, LV-6, SC-3, SC-4, SC-5, ST-2, PR-2 |
| [[#7. FL-05 Lockdown shield and unlock request]] | LV-7, LV-8, LV-12, UR-1…UR-6, ST-2, PR-1, PR-5, NFR-3 |
| [[#8. FL-06 Weakening a module]] | LV-10, LV-11, MO-5, WB-5, TA-4, SC-6 |
| [[#9. FL-07 Tamper alert]] | TA-1, TA-2, TA-3, TA-4, TA-6, TA-7, ST-5, PR-5, NFR-3 |
| [[#10. FL-08 Get help]] | SO-1…SO-5, PR-2, PR-4 |
| [[#11. FL-09 Partner pairing and unpairing]] (incl. FL-09b supporter path, FL-09c consent to show module kinds) | ON-5, ON-7, ON-8, PA-1…PA-8, LV-12, PR-4 |
| [[#12. FL-10 Shield self-check]] | TA-5, TA-1, TA-7, MO-7, NFR-7, UR-3, LV-8 |
| [[#12a. FL-11 Squads]] (added 2026-12-13) | SQ-1…SQ-16, ON-5, PA-2, PR-1, PR-4, PR-5 |

---

## 3. FL-01 Onboarding

**Goal:** a new user reaches **Home in a few taps**. No Screen Time prompt, no module setup, no lock-period timer and no account is forced at first launch (✅ Decided 2026-12-05, owner: Home first). Screen Time access is asked just in time, the first time the user protects something (FL-01b); someone who only supports a friend takes the short path FL-09b and never sees Screen Time.
**Stories:** ON-1, ON-2, ON-3, ON-4, ON-6, ON-7, TA-7, NFR-6.

> [!info] Rewritten 2026-12-05 (Round 1, Step 2)
> After the two intro pages the app goes **straight to Home** (option B; **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**). There is no "What brings you here?" question (O0 is not added). The old linear funnel (O1 3 pages → O2 → O4 → O5 → O7 → O6 → M1) is replaced by this flow plus FL-01b.

```mermaid
flowchart TD
  A(["First launch"]) --> O1["O1 Why-first explainer<br/>2 pages, no system prompt"]
  O1 -->|"Continue (or skip)"| DONE["onboardingComplete = true<br/>firstRunIntent stored on device"]
  DONE --> M1S["M1-Start<br/>Get help · + · three cards"]
  M1S -->|"Protect your first app / +"| FL01B[["FL-01b First protection<br/>(just in time)"]]
  M1S -->|"Add a partner"| FL09[["FL-09 Partner pairing"]]
  M1S -->|"Supporting a friend? Enter a code"| FL09B[["FL-09b Supporter path"]]
  M1S -.later, any time.-> REV{"Authorisation revoked<br/>after it was approved"}
  REV --> T6["T6-Revoked takeover<br/>→ FL-07 tamper path"]
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | User | O1-Page1 | Opens {{APP}} for the first time. No network request to the backend is made at any point of FL-01 (verifiable in a proxy log). | ON-1, ON-4 | — |
| 2 | User | O1-Page1 → O1-Page2 | Reads what {{APP}} does and that "the apps and sites you pick never leave your phone". "Continue" on O1-Page2 goes to Home. No Apple prompt, no module and no timer follow. | ON-1 | Swiping back is allowed. |
| 3 | App | — | **Every first-run exit** (finish the intro, skip it, start the supporter path) sets `onboardingComplete = true` and stores `firstRunIntent` on the device only, so a relaunch never shows the intro again. | ON-1, ON-4 | An old snapshot without these fields still decodes (treated as complete if modules exist). |
| 4 | App | M1-Start | Home with "Get help", the "+" button and three cards: **"Protect your first app"** (top, → FL-01b), **"Add a partner"** with "With a partner, Gambling and Porn need no lock period" (→ FL-09), **"Supporting a friend? Enter a code"** (→ FL-09b). No red banner: Screen Time has not been asked yet. | ON-1, ON-6, SO-1 | The user may do nothing; Home stays `M1-Start` (activation is measured on the device only, D7). |
| 5 | iOS → App | T6-Revoked | Only after access **was approved** and is later revoked in iOS Settings → on next launch / foreground the full-screen takeover and FL-07 (alert if paired). | TA-1, TA-7 | Never approved → no takeover, no tamper event (`M1-NeedsAccess` or `M1-Start`). |

**Rules**

1. **Why before prompt (ON-1).** Apple's Screen Time prompt is triggered only by "Continue" on `O2-PreAlert` (FL-01b), never on launch and never right after the intro.
2. **No account in onboarding (ON-4, Q12).** Sign-in lives only in FL-09 / FL-09b step 2 and in T2.
3. **Notification prompt is just-in-time (ON-7).** It appears at pairing (`O7-Pairing`, `O7-Partner`) or when an allowance is first set (`O7-Allowance`), each with one "Continue". Block screens never need it (minimum iOS 26.5, G2, G5).
4. **Never stuck.** Every exit from the intro ends on Home, and every Home variant shows "Get help" and "+".

### FL-01b First protection (just in time)

**Goal:** ask for Screen Time access at the moment it is needed, explain it once, and never lose the user's choice when they say no. Added 2026-12-05 (Round 1, Step 2).
**Stories:** ON-2, ON-3, ON-6, LV-1, LV-12, MO-2, TA-5, NFR-6.

```mermaid
flowchart TD
  T(["Tap 'Protect your first app', '+',<br/>'Choose apps and sites' or 'Turn on'"]) --> K["Kind → level (brief default)"]
  K --> LP{"Lockdown and<br/>no partner?"}
  LP -->|yes| M4L["M4-NeedsLockPeriod<br/>Add a partner first · Set a lock period · Lower to Commit"]
  LP -->|no| G
  M4L -->|"lock period or Commit"| G{"Screen Time .approved?"}
  M4L -->|"Add a partner first"| FL09[["FL-09 (module not saved)"]]
  G -->|yes| M3
  G -->|no| PRE["O2-PreAlert<br/>one button: Continue"]
  PRE -->|swipe away| HOME(["Home, nothing saved (.cancelled)"])
  PRE -->|Continue| SYS{"Apple prompt result<br/>(re-read status)"}
  SYS -->|approved| M3["M3 Target picker"]
  SYS -->|"not approved<br/>(.denied or still .notDetermined)"| O3["O3-Denied sheet<br/>module saved disabled:<br/>'needs access'"] --> NA["M1-NeedsAccess (amber)"]
  SYS -->|throws| ERR["O2-Error<br/>plain reason + Try again"]
  M3 -->|targets picked| O6["O6-Applying → apply + self-check<br/>for this module"]
  O6 --> OK["M1-Protected"]
  O6 -->|mismatch| PART["O6-Partial → M1-NotProtected"]
  NA -.->|"Allow… / access found on foreground"| G
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | User | M1 | Taps "Protect your first app", "+", a module's "Choose apps and sites" or "Turn on". | ON-6, MO-1 | — |
| 2 | User | M4-Default | Picks the module kind, then its level (brief default: Social → Nudge, Gaming → Commit, Gambling → Lockdown, Porn → Lockdown; Custom has no preset, brief D5). | LV-1, ON-6 | — |
| 3 | Core | M4-NeedsLockPeriod | Lockdown with no partner offers three choices: **"Add a partner first"** (→ FL-09; nothing saved), **"Set a lock period"** (→ M6), **"Lower to Commit"**. With a partner this step is skipped. | LV-12 | Lowering during setup is not a weakening (nothing is applied yet, ⚙). |
| 4 | App | O2-PreAlert | Only if Screen Time is **not** approved: a sheet with the honesty text ("you can switch this off in Settings at any time; if you have a partner, they would be told") and exactly one button, "Continue". | ON-1, ON-2 | Swipe-dismiss → `.cancelled`, back to Home, nothing saved (see Q13). Already approved → this step and steps 5–6 are skipped. |
| 5 | App → iOS | O2-Requesting / `[system]` | Calls `requestAuthorization(for: .individual)` through `ScreenTimeAdapter`; Face ID / passcode. | ON-2, NFR-6 | Simulator: `O2-Fake`. Throws → `O2-Error` with "Try again". |
| 6a | App | M3-Picking | **Approved:** state stored locally (`everApprovedScreenTime = true`); the picker opens for this module. | ON-2, MO-2 | Gambling's shipped list and Porn's adult filter need no picking (WB-1, WB-2); the picker is still offered for apps. |
| 6b | App | O3-Denied → M1-NeedsAccess | **Not approved:** O3-Denied as a sheet; the module is saved **disabled** as "needs access" **the moment O3-Denied appears** (not when it closes), so the choice survives iOS ending the app while the user is in Settings; Home shows the amber `M1-NeedsAccess`. The app never branches on `.denied` alone: "Don't Allow" may leave the status at `.notDetermined` (forum 747915, iOS 17 era, **UNVERIFIED**). | ON-3 | Whether a repeat request after "Don't Allow" shows Apple's prompt again is **UNVERIFIED**; if not, O3 explains the iOS Settings path (Step 2 device check 4). |
| 7 | App | M3-Saved | The module is saved **only after targets are picked** (or, for Gambling / Porn, after the web filter is chosen). | MO-2 | Cancel in the picker → nothing saved. |
| 8 | App + Core | O6-Applying | Applies this module's shields, web filter and schedules through the adapter (Step 1's `ShieldApplier`; the store never writes ManagedSettings itself), then runs the self-check (FL-10). | ON-6, TA-5 | Mismatch that re-apply cannot fix → `O6-Partial` → `M1-NotProtected`. |
| 9 | App | M1-Protected | Home shows the module as protected. | ON-6 | — |

**Rules**

1. **One gate for every entry.** Every action that needs Screen Time (first card, "+", "Choose apps and sites", "Turn on", "Allow…" on `M1-NeedsAccess`) goes through the same gate. When access is approved the gate is invisible.
2. **No notification ask here.** `O7-ShieldHandoff` is deleted (minimum iOS 26.5): protecting a module never asks for notifications, except `O7-Allowance` when an allowance is set (FL-02 step 10).
3. **Supporters never reach this flow** unless they tap "Want help for yourself too? Set up ›" (ON-8).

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
  LK -->|yes| M4L["M4-NeedsLockPeriod<br/>Add a partner first · Set a lock period · Lower to Commit"]
  M4L -->|Set a lock period| M6["M6 Lock period<br/>1 d – 1 y"]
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
| 2 | App | M2-Empty | Shows "No apps or sites yet" and "Choose apps and sites". | MO-2 | Screen Time never approved → "Choose apps and sites" goes through the FL-01b gate (`O2-PreAlert`); approved before and now revoked → banner linking to T6. |
| 3 | iOS | M3-Picking | `FamilyActivityPicker` opens with the module's current selection. For Porn and Gambling it shows the header line from the M3 row (the Websites list is Apple's; ignore it). | MO-2 | User cancels → nothing changes. |
| 4 | Core | M3-NearCap / M3-OverCap | Counts tokens **per type** (apps, categories, web domains) against the cap constant (**50 per type, verified**, PF-07): any type ≥ 40 warns; any type > 50 refuses to save and says how many of that type to remove. | MO-3 | Cap constant lives only in Core; tests 39/40/50/51 per type. Whether the cap is shared across stores is still **UNVERIFIED** (PF-07). |
| 5 | App | M3-Saved → M2-Loaded | Selection stored **on device only** (App Group); M2 shows counts ("12 apps, 2 categories, 3 sites") and Apple's `Label(token)`; {{APP}} never reads or logs a name. | MO-2, PR-1 | — |
| 6 | Core | — | Diff old vs new selection: only additions → apply now, **no partner alert** (build 8 fix 2026-12-12: build 7 sent "weakened" for additions); any removal → FL-06. | MO-2, LV-9, LV-10 | Same token already in another module → allowed; the stricter level wins at shield time (MO-6). |
| 7 | User | M4-Default | Picks Nudge / Commit / Lockdown. | LV-1 | Picking a lower level → `M4-Weakening` → FL-06. |
| 8 | Core | M4-NeedsLockPeriod → M6-Choose | Lockdown with no partner → three choices (2026-12-05): "Add a partner first" (→ FL-09, nothing saved), "Set a lock period" or "Lower to Commit". A lock period has presets 1 d, 7 d, 30 d, 90 d, 1 y or a custom date (1–365 days); out-of-range rejected. | LV-8, LV-12 | Has a partner → lock period optional. |
| 9 | User | M5-Always / M5-Windows | **After release** (✅ owner 2026-12-13; not in v1.0, where every module is "Always"). Schedule: "Always" by default; up to 4 windows with days + start/end, crossing midnight allowed. | SC-1, SC-2 | 5th window / end = start → `M5-Invalid`. Narrowing a window or leaving "Always" for Gambling/Porn → FL-06. |
| 10 | User | M5-Allowance / M5-OpenCap | **After release** (✅ owner 2026-12-13; v1.0 keeps the fixed defaults). Commit: allowance 0–480 min in 5-min steps (Gaming default 30). Nudge: open cap 1–50 (default 10) and pause 3–30 s (default 8). Lockdown: no allowance. | SC-3, LV-2, LV-3 | Raising allowance or cap, shortening pause → FL-06. First allowance set → O7-Allowance once (ON-7). |
| 11 | User | M9-Default | Porn: adult filter on (`.auto`), a switch named "Apple adult filter" with the line "Adult websites: blocked by Apple's filter. Catches most adult sites, not all." under it (off: "Off. Adult websites are not filtered."; review fix 2026-12-05). Gambling: the shipped list "Swiss gambling sites + top foreign casinos · 40 sites", with list version and checked date. Own sites for Porn / Gambling / Custom (registrable domain, ≤ 253 chars); adding one applies at once (strengthening). All stored on device only. | WB-1…WB-4 | Invalid → `M9-InvalidDomain` (a full address is turned into a suggestion: "https://example.com/poker" → "Use example.com?"). The string-domain filter holds at most 50 (PF-13), split **40 list + 10 own sites** (WB-2, WB-4; **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**) → `M9-ListCapped` "Top 40" when the list holds more; an 11th own site → `M9-OwnSitesFull` "You can add 10 sites. Remove one first." Removing a site or turning a filter off → FL-06. Never approved → FL-01b gate; revoked → T6 (`M9-NoAccess`). |
| 11a | App | M9-SafariSetup | **Setup right away (WB-7, ✅ 2026-12-12):** when a module that wants the Safari list (Porn, Gambling, a module with own sites) is turned on and the Safari list is "Not set up" or "Switched off in Settings", the setup sheet opens right after saving, without opening M9. "Open Safari extension settings" → Settings; back → state re-read (FL-10 step 10). M9's Safari list section always offers the same button. | WB-6, WB-7 | "Not now" → module stays saved; offered again next time. iOS refuses to open Settings (rate limit) → "Try again in a few seconds". |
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
| 8 | Core | S1-CapReached / X1-Shield-CapReached | Daily cap used → the block screen subtitle reads "No opens left today"; X1 says "No opens left today. It resets at midnight." and has no open button. With a partner, "Ask partner" is on this card too (S8; since build 6, Step 2D). | LV-3, UR-1, SO-1 | Day is not clean (ST-2). |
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
> [!info] Step 1 (2026-12-05): "Get help" opens X1 directly (G2). Until Step 2D builds S8/S9, the paired top card "Ask {partner} to open it" is shown **disabled** ("Partner requests arrive in a later build"); the request steps below (4–13) describe the target behaviour. **Since build 6 (Step 2D, done 2026-12-13) the card is live and steps 4–13 are built.**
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
  U->>APP: Ask partner → S8 (15 min, "Work")
  APP->>APP: Core pre-check (1 pending/module, 6/day, 10 min since last unlock request)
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
    APP-->>U: S9-NoAnswer → Get help / 24 h path
  end
```

```mermaid
flowchart TD
  S3["S3 Lockdown shield"] -->|Close| CL[".close"]
  S3 -->|Get help| XH{"X1 · Get help<br/>partner? lock period?"}
  XH -->|partner| XP["X1-Shield-Lockdown-Paired<br/>'Ask {partner} to open it'"] --> S8["S8-Compose"]
  XH -->|"no partner, no lock period"| XS["X1-Shield-Lockdown-Solo<br/>urge timer · why · helplines<br/>24 h path"]
  XH -->|"active lock period"| XL["X1-Shield-LockActive<br/>'Locked until …'"]
  S8 --> LIM{"Limits ok?"}
  LIM -->|no| S8L["S8-LimitReached<br/>next allowed time"]
  LIM -->|offline| S8O["S8-Offline → Get help"]
  LIM -->|yes| S9W["S9-Waiting"]
  S9W -->|approved| S9A["S9-Approved → S9-Active"]
  S9A -->|"not applied in 10 min"| STALE["S9-ApprovalStale"]
  S9A -->|expiry| S9E["S9-Ended, shield back"]
  S9W -->|denied| S9D["S9-Denied"]
  S9W -->|"30 min"| S9N["S9-NoAnswer → X1 (urge timer / 24 h)"]
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | Shield ext | S3-Locked / S3-LockedUntil | Title "{Module} is locked". No open button. Primary "Close", secondary "Get help". With a lock period the subtitle reads "Locked until 3 Mar, 14:00". With a pending request: `S3-RequestPending` ("Request sent at 14:02"). | LV-7, LV-8 | Brief says Close, Ask partner and SOS; the template has 2 buttons (G3), so "Get help" leads to X1, which offers both (Q3 answered 2026-12-05). |
| 2 | Action ext | — | "Get help" → hand-off record (G2), then `.openParentalControlsApp`. | UR-1, SO-1, G2, PF-10 | Same edges as FL-03 step 3. |
| 3 | App | X1-Shield-Lockdown-Paired / X1-Shield-Lockdown-Solo / X1-Shield-LockActive | Opens on X1 for the hand-off. Paired: top card "Ask {partner} to open it" → S8 (or S9 while a request is open). Solo with no lock period (LV-12): no way to open; "Lower the level: 24 h wait" (FL-06). Active lock period: "Locked until 3 Mar, 14:00". Below every card: urge timer, my why, helplines (SOS Spielsucht visible). | UR-1, UR-5, LV-12, SO-1 | Active lock period: the partner can still approve a **timed unlock** (brief D5 "partner approval **or** lock period ends"); only *weakening* is impossible during a lock (LV-11). |
| 4 | User | S8-Compose | Duration 5 / 15 / 30 / 60 min (default 15); optional preset reason Work / Talking to someone / Other. No free text. | UR-1, PR-2 | — |
| 5 | Core | S8-LimitReached | Pre-checks: 1 pending per module (a new one replaces it), 6 in a rolling 24 h (unlock and weakening together), and at least 10 min since my last **unlock** request across all modules (✅ Decided 2026-12-12, owner: weakening requests have no gap) (same window as the backend). | UR-4 | Backend is authoritative; if it rejects, same state. |
| 6 | App → Backend | S8-Sending | Sends `{module kind/slot, minutes, reason code, created_at}`. | UR-1, PR-1 | Offline / backend down → `S8-Offline`: "Your partner can't be reached right now", Get help offered; not queued (a stale request is useless, ⚙). |
| 7 | Backend → Partner | push | APNs within 10 s p95: "{name} asks to unlock Gaming for 15 min" with Approve · Approve for… (5/15/30/60) · Deny; discreet mode says "a module". | UR-2, NFR-3, PR-5 | Partner has notifications off → they see it only in P6 / P1-NotificationsOff warns them (ON-7). |
| 8 | Partner | P6-Unlock (or push action) | Approves or denies. Push actions require device unlock (⚙). | UR-2 | Already answered or expired → `P6-Answered` / `P6-Expired`. |
| 9 | Backend → App | S9-Approved | Stores decision, minutes, approver; pushes the user and updates Realtime. A result push that arrives while {{APP}} is in front makes S9 re-read the request at once (build 8 fix 2026-12-12: build 7 waited for its 20 s poll). The same push refreshes P9 and the Partner-tab badge (UR-7). | UR-2, UR-3, UR-7 | — |
| 10 | App | S9-Active | Re-reads the approval from the backend, lifts the shields for that module's targets, starts a one-off re-shield schedule (G11). Day = **clean but assisted** (ST-2). | UR-3, ST-2 | Approval older than 10 min and never applied → `S9-ApprovalStale`, nothing lifts. User offline when approval arrives → applied on next connection only if still within 10 min. |
| 11 | Monitor ext | S9-Ended | At expiry the shield is back within 1 min, even if the app is not running; local notification "Gaming is shielded again". | UR-3 | Monitor did not fire → FL-10 re-shields on next launch. |
| 12 | Backend | S9-Denied / S9-NoAnswer | Deny → shield stays. No answer in 30 min → expires; user told "No answer". | UR-2, UR-4, UR-5 | No auto-approve (G7). S9-NoAnswer offers Get help and, if no lock period is active, the 24 h weakening path (FL-06). |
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
**Stories:** TA-1, TA-2, TA-3, TA-3a, TA-3b, TA-4, TA-6, TA-7, ST-5, PR-5, NFR-3.

```mermaid
flowchart TD
  subgraph Device
    L(["Launch / foreground / BGAppRefresh"]) --> AS{"Authorisation .approved?"}
    AS -->|"no, but was before"| REV["Queue tamper_event<br/>authorization_revoked + ts<br/>→ T6-Revoked takeover"]
    AS -->|yes| HB
    REV --> HB["Heartbeat (paired only):<br/>ts, auth state, app version,<br/>enabled modules per level"]
    MON["Monitor ext observes status?<br/>(UNVERIFIED) → note for next launch"] -.-> L
    HB --> REM["Replace local reminder<br/>ungoon.checkin-reminder<br/>at last heartbeat + 30 h"]
    BG["BGAppRefresh ch.phish.ungoon.heartbeat<br/>(best effort, ≈ +8 h)"] -.-> L
  end
  HB -->|online| BE["Backend stores last heartbeat"]
  HB -->|offline| Q["Queued, sent later<br/>with original ts"] --> BE
  BE --> EV{"Event"}
  EV -->|"revoked (event or heartbeat state)"| PR["Push partner:<br/>'Ana's protection was switched off'"]
  CRON["Edge Function cron<br/>every 15 min"] --> SIL{"Last heartbeat older<br/>than 36 h (fixed)?"}
  SIL -->|"yes, but that heartbeat had<br/>0 enabled modules"| X
  SIL -->|"yes, ≥ 1 module (or none sent<br/>since pairing), no alert yet"| PS["Push partner: 'Ana's phone hasn't<br/>checked in for 36 h. The app may have been removed'"]
  SIL -->|no| X(["nothing"])
  BE -->|"new heartbeat after silence alert"| BO["Push partner: 'Ana is back online'"]
  BE -->|"auth .approved again"| RS["Push partner: 'protection is back on'"]
  PR & PS & BO & RS --> P7["Partner P7 Alerts<br/>Message them → share sheet"]
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | iOS | — | User turns Screen Time access off for {{APP}} in iOS Settings; iOS removes {{APP}}'s shields. | TA-1 | Uninstall: the app can't react; only the watchdog (step 6) notices. |
| 2 | App | T6-Revoked | On launch / foreground the adapter reports not `.approved` while the last stored state was `.approved` → full-screen takeover "Protection is off" with "Turn back on"; a `tamper_event authorization_revoked` with timestamp is queued. | TA-1, TA-7 | Never approved before (user denied at the FL-01b gate) → no event, just O3 / `M1-NeedsAccess`. |
| 3 | Core | — | Every enabled module's current streak resets to 0 for that day. | ST-5 | — |
| 4 | App → Backend | — | Paired users: event sent; heartbeat also carries `auth state`, so a revocation seen only by `BGAppRefreshTask` still reaches the backend. | TA-1, TA-2 | Offline → queued with the original time; the partner's alert then says "at 09:12" (original time). |
| 5 | Backend → Partner | P7-Revoked | Push within 10 s p95: "{name}'s protection was switched off". | TA-1, TA-6, NFR-3 | Discreet mode wording unchanged (no module involved). |
| 5a | App | — | **Check-in reminder (TA-3a, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**):** after each successful heartbeat the app replaces one pending local notification `ungoon.checkin-reminder` at **last heartbeat + 30 h**: "Open {{APP}} so {partner} knows you're okay." (no app or module name, G1). Only when paired and notifications are allowed; cancelled on unpair; opening the app moves it forward. | TA-3a, PR-5 | Notifications denied → no reminder (T4-Denied explains). TestFlight: debug row "Check-in reminder after 2 min". |
| 5b | App (background) | — | **Best-effort background check-in (TA-3b):** after each foreground the app requests a `BGAppRefreshTask` `ch.phish.ungoon.heartbeat` with `earliestBeginDate` ≈ now + 8 h; when it runs, it sends a heartbeat. Apple guarantees only that it "won't begin sooner" (verified, BGTaskRequest docs, accessed 2026-12-05), so copy never promises timing. | TA-3b, TA-2 | Low Power Mode, force-quit or Background App Refresh off may suppress it (**UNVERIFIED**). |
| 6 | Backend (cron) | P7-Silent | Every 15 min: for each paired user, if the last heartbeat is older than **36 h** (fixed, no setting; shown to the partner as information on P5; ✅ Decided 2026-12-05) and no silence alert was sent in this episode → one push: "{name}'s phone hasn't checked in for 36 h. The app may have been removed". **Skipped** when that newest heartbeat reported **0 enabled modules** (TA-3, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**, decision 3a); a user who never sent a heartbeat after pairing is still alerted at 36 h. | TA-3 | Streaks are **not** reset by silence alone (ST-5). A user who turns every module off and then deletes the app is not alerted; acceptable because turning modules off already alerts the partner (TA-4, step 9). |
| 7 | Backend → Partner | P7-BackOnline | Next heartbeat after a silence alert → "{name} is back online"; the episode closes. | TA-3 | **False-alarm handling:** the alert says *may*; the fixed 36 h is visible to both; the user gets the +30 h reminder (step 5a); "back online" clears it automatically; P5 shows the last check-in time; no streak penalty. |
| 8 | User | T6-Restoring → T6-Restored | "Turn back on" → ON-2 prompt; on approval FL-10 re-applies all shields; partner gets "{name}'s protection is back on" (`P7-Restored`). | TA-7 | Denied again → T6 stays; app still usable for Get help. |
| 9 | Backend → Partner | P7-Weakened / P7-WeakeningStarted | Weakening applied or a 24 h weakening started (FL-06). | TA-4 | — |
| 10 | Partner | P7 | Each alert: display name, event type, module kind (if any), level change (if any), time; "Message them" opens the system share sheet with a short prefilled note. | TA-6, PR-5 | No in-app chat in v1. |

**Unpairing** (PA-5, ✅ Decided 2026-12-04) sends the other person a tamper-style alert, "{name} unpaired from you. You no longer see their modules or alerts." (name and time only, same push thread and category as TA-1), and ends the watchdog for that pair (no silence alert to a former partner). **Not a tamper event:** account deletion tells the partner "{name} left {{APP}}" and stops all alerts (PR-4); a user with no partner sends no heartbeats at all (ON-4).

---

## 10. FL-08 Get help

**Goal:** in a strong urge, one "Get help" from anywhere opens the same screen (X1) with a 10-minute urge guide, the user's own "why", a one-tap message to the partner and Swiss helplines for **every** module. Renamed from "FL-08 SOS" and rewritten 2026-12-05 (Round 1 Step 3).
**Stories:** SO-1, SO-2, SO-3, SO-4, SO-5, PR-2, PR-4.

```mermaid
flowchart TD
  E1["M1 (every variant) · M2 · T1<br/>'Get help'"] --> XH["X1-Home-Paired / X1-Home-Solo"]
  E3["M7 weakening gate<br/>'Get help'"] --> XH
  E2["Any block screen → Get help<br/>→ X1-Shield-* (G2)"] --> XS["X1-Shield-* (block 0 card)"]
  XH & XS --> X1["X1 · Get help<br/>why · urge guide · reach someone"]
  X1 -->|"Get through the urge · 10 min"| X2["X2-Running 10:00<br/>breathing, prompt every 2 min, Stop"]
  X2 -->|"leave app and return"| X2R["X2-Resumed (end time kept)"] --> X2
  X2 -->|"0:00 or Stop"| X3["X3-Ask 'Did you get through it?'<br/>Yes / Not this time (+ optional feeling)<br/>on device only"]
  X3 --> X3S["X3-Saved 'You got through N of M<br/>urges this month'"]
  X3S -->|"Urge still strong? Get help"| X1
  X1 -->|"Remember why"| X4["X4 My why"]
  X1 -->|"Message {partner} (paired)"| PING{"Last message < 10 min ago?"}
  PING -->|yes| X5T["X5-Throttled"]
  PING -->|no, online| X5S["X5-Sent → partner push<br/>'Ana is having a hard moment.'"]
  PING -->|offline| X5Q["X5-Queued"]
  X1 -->|"helpline row: Call / Chat / WhatsApp / Write"| TEL["[system] Phone / Safari / WhatsApp / Mail<br/>(no backend event)"]
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | User | M1 / M2 / M7 / T1 / X1-Shield-* | Taps "Get help" (same label, same lifebuoy icon, same destination everywhere; on M1 always visible and one VoiceOver swipe from the top; on `M1-Supporter` drawn smaller, never hidden) or "Get help" on a block screen (opens X1 directly, G2). | SO-1, NFR-8 | The help origin (Home, module, weakening gate, Settings, shield) only chooses block 0 and the helpline order; it is **never** sent or logged (G1). |
| 2 | App | X1-Home-* / X1-Shield-* | Shows the title, the purpose line, block 0 (only from a block screen or M7), "Get through the urge · 10 min", "Remember why", and "Reach someone": "Message {partner}" or "Add a partner", the helplines and the emergency footer. | SO-1, SO-4, SO-5 | Helpline file fails to load or validate → **fails closed**: the emergency line "144 or 112" plus "Helplines couldn't load". |
| 3 | User | X2-Running | 10:00 countdown with breathing guide; prompt every 2 min (no promises: "Urges usually rise and fall. Notice where you feel it."); "Stop" always visible, no shaming; works offline. 10 min is an **assumption** (no study supports an exact length). | SO-2 | Leaving the app keeps the end time; return → `X2-Resumed`. "Stop" (was "End early") still goes to X3. |
| 4 | User | X3-Ask → X3-Saved | "Did you get through it?" Yes, I did / Not this time; optional "The urge now: weaker / about the same / stronger", drawn above the outcome buttons (an outcome saves at once). Stored on the device only (private journal, PR-4). X3-Saved: "You got through N of M urges this month" (M = answered sessions this local month). | SO-2, PR-2, PR-4 | Skipped → no outcome, the session still counts as a session (not in N of M). Old records with a 1–5 rating count as sessions only. "Not this time" → "That's okay. Noticing it is a start.", no shame copy. "Urge still strong? Get help" → X1. |
| 5 | User | X4-View / X4-Viewer | Reads the general "why" note and the module note (≤ 1,000 chars, never uploaded) and looks at their photos and videos (videos start muted; from a block screen the module's own media first). | SO-3, PR-2 | Empty (no text and no media) → `X4-Empty` with "Write one". A media file that cannot be read (e.g. the phone locked meanwhile) → the item shows a placeholder, nothing is deleted (⚙ Flow proposal). |
| 6 | App → Backend → Partner | X5-Sent / P7-SOS | "Message {partner}" with the visible disclosure "{partner} gets: '{name} is having a hard moment.' Nothing else." Payload unchanged: sender + timestamp (+ module kind only if the user turns it on, default off); push within 10 s p95; the push title reads "Hard moment" (never "SOS"). | SO-4, NFR-3, PR-5 | Within 10 min of the last message → `X5-Throttled`. Offline → `X5-Queued`, sent on reconnect (⚙: dropped if older than 1 h, Q7). No partner → "Add a partner" (`X1-Home-Solo`). Until Step 2D the TestFlight build uses the fake partner service. |
| 7 | User | X1 block 3 | Helplines for **every** module and every entry, ordered by context: from a Gambling block or a Gambling module's M2 / M7 → SOS Spielsucht first; otherwise Die Dargebotene Hand 143 first; then Pro Juventute 147 ("for young people") and SafeZone.ch ("write instead of call"). Each row: name, one "what it's for" sentence, Call / Chat / WhatsApp / Write. Bundled data with a `checked` date (PF-30). | SO-5, PR-1 | Calls and links open from the device only (`tel:` / https); **no backend event** and nothing logged on a tap. No Spielsperre line until that flow exists (v1.1). |

---

## 11. FL-09 Partner pairing and unpairing

**Goal:** pair in about a minute with a code or link; create the account only now; one partner per user, up to 5 friends per partner; unpairing is always instant for either side at every level, with a plain confirm (PA-5, ✅ Decided 2026-12-04).
**Stories:** ON-5, ON-7, PA-1, PA-2, PA-3, PA-4, PA-5, PA-6, PA-7, PA-8, UR-7, LV-12, PR-4.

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
  P1P -->|"partner: Ask Ana to be my partner too (PA-7)"| ASK["P1-AskedBack<br/>push Ana + P9 item"]
  ASK -->|"Ana: Accept"| P1M
  ASK -->|"Ana: Decline / 7 days / partner cancels"| P1P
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
| 2 | User | P2-Choose → P2-DisplayName | Not signed in: Sign in with Apple or email magic link (1 h, single use); then display name 1–30 chars. Nothing else is collected. Started from T2 "Sign in to pair" → continues to P3 after the name, never just closes (build 8 fix 2026-12-12). | ON-5 | Link expired → `P2-LinkExpired` (resend). SIWA cancelled → back to P1. Offline → `P2-Error`. |
| 2a | User | P10-Ask | **From R2-13 (PA-8, ✅ owner):** before the code is made, the consent screen asks whether the partner may see module kinds (FL-09c). Either answer continues to P3. | PA-8 | "New code" for an expired invite → not asked again. Swiped away → back to P1, no invite, nothing stored. |
| 3 | Backend | P3-Ready | Creates an 8-char code (no ambiguous characters) + universal link, valid 24 h, single use; revokes older unused invites. | PA-1 | No connection → `P3-Offline`; any other failure → `P3-Error` with "Try again" (added 2026-12-12). Expired → `P3-Expired` with "New code". |
| 4 | User | P3-Ready → share sheet `[system]` | Share message contains only code, link and display name. | PA-1, PR-1 | — |
| 5 | Partner | P4-Entry → P4-Confirm | Friend opens the link (installs {{APP}} if needed; no Screen Time access required to be a partner) or types the code, signs in, sees "Be {name}'s partner?". | PA-2 | Expired / used / unknown → one generic `P4-Error`; 10 failures in 1 h → `P4-RateLimited` for 1 h. Own code → `P4-Self`. Inviter already paired → `P4-AlreadyPaired` (PA-6). Already partner for 5 users → `P4-PartnerCap`. |
| 6 | Backend | P1-Paired | Pairing row; both see each other's display name; inviter pushed "{name} is now your partner". | PA-2 | — |
| 7 | App | O7-Pairing / O7-Partner | Both sides get the notification pre-prompt once (one button "Continue", 2026-12-05). | ON-7 | Partner denies → `P1-NotificationsOff` persistent warning: requests and alerts will not reach them in time. |
| 8 | Both | P1-Mutual | If the friend also invites back and the original user accepts, pairing is mutual; each direction has its own rules, alerts and unpairing. | PA-3 | — |
| 8a | Partner | P1-Paired → P1-AskedBack | **Partner-back request (✅ Decided 2026-12-12, owner):** the partner (B) taps "Ask {A} to be my partner too" on P1 or P5. No code. A gets a push "{B} asks you to be their partner too" and a `P9-PartnerBack` item; A's Partner tab badge counts it. | PA-7, UR-7, PR-5 | B already has a partner → the button is hidden. One open request per pair: tapping again shows the open one. Offline → nothing sent, "Try again". |
| 8b | User (A) | P9-PartnerBack | Accept → the pairing becomes mutual (`P1-Mutual` on both phones); B gets "{A} is now your partner"; each direction keeps its own rules, alerts and unpairing (PA-3). Decline → B sees "Declined" (no reason). | PA-7, PA-3, PA-6 | At Accept, B already has a partner or A is already partner for 5 → refused with the `P4-AlreadyPaired` / `P4-PartnerCap` message, nothing changes. |
| 8c | Backend | — | No answer in **7 days** → expires (B sees "Expired"). B cancels → ends with no push to A. Unpairing A↔B cancels it. B can ask again after it ends. | PA-7 | — |
| 9 | Partner | P5-Loaded | From now on the partner sees only states, per module (e.g. "Porn: Lockdown") with consent, otherwise the overall state (PA-4, PA-8, brief D6). The protected user's app uploads its module states **right after pairing** and **on every change** (build 8 fix 2026-12-12: build 7 never uploaded them, so P5 was empty and the 36 h line hidden). | PA-4, ST-4 | Upload fails (offline) → retried on the next foreground; P5 shows the last state it has. |
| 10 | Partner | P8-Immediate | **Partner unpairs:** ends at once; user gets the tamper-style alert "{name} unpaired from you. You no longer see their modules or alerts."; pending unlock and weakening requests cancelled; RLS removes the partner's access at once. | PA-5, NFR-10 | The user's Lockdown modules without a lock period keep working; the next edit requires a lock period or a lower level (LV-12); M1 shows a banner (⚙). |
| 11 | User | P8-Immediate / P8-Lockdown → P8-Done | **User unpairs:** always immediate after a plain confirm, at every level and also during an active lock period (the lock period keeps running unchanged). With a Lockdown module, `P8-Lockdown` names it as information ("Porn stays at Lockdown."). The partner gets the tamper-style alert (name and time only); open requests are cleared and pending 24 h changes that are invalid without a partner are dropped (P8 says so). No P8-Gated, no M8-Waiting, no P7-WeakeningStarted for unpairing (✅ Decided 2026-12-04). | PA-5, LV-12 | Offline / server error → `P8-Error`, nothing changed. Afterwards the former partner reads it as `M1-UnpairedCard` (step 11a, ✅ Decided 2026-12-04). |
| 11a | Other side | M1-UnpairedCard | **Whoever did not unpair** (user or partner role) sees a one-time card on Home the next time Home loads: "{name} unpaired from you on {date, time}. You no longer see their modules or alerts." "Got it" dismisses it for good. `P7-Unpaired` is delivered as this card, not as a feed row. The person who unpaired sees no card. The server keeps who, what and when only, readable by the recipient alone, deleted after 30 days. | PA-5, PR-1 | Several unpairings → newest card first, one at a time. Not dismissed within 30 days → the server deletes it and the card no longer shows. Offline → the card stays until "Got it" reaches the server. |
| 12 | User | T2-DeleteConfirm | Account deletion is never blocked, even at Lockdown; the partner is told "{name} left {{APP}}" before data is removed. Steps after "Delete everything" (Sign in with Apple accounts): the Apple sheet appears once more → {{APP}} removes the Apple sign-in (`revoke-apple`) → open pairings end → the account is deleted → signed out. | PR-4 | Apple sheet cancelled → **nothing is deleted**, back to `T2-DeleteConfirm`, now with the extra button "Delete without Apple confirmation" (deletes without removing the Apple sign-in; `T2-Deleted` then shows the iPhone Settings line). Removing the Apple sign-in fails (offline, Apple error, or not set up on the server yet) → the account is deleted anyway; `T2-Deleted` adds a line telling the user how to remove {{APP}} from Sign in with Apple in iPhone Settings. Local email test accounts skip the Apple sheet. |

### FL-09b Supporter path (partner-only start)

**Goal:** someone who only wants to support a friend goes from install to a Supporter Home in about a minute and **never** sees Screen Time, blocking screens or T6 (ON-8, ✅ Decided 2026-12-05, owner). Added 2026-12-05 (Round 1, Step 2). Since Step 2D (build 6; merged 2026-12-13) TestFlight builds use the live partner service, so this path pairs with a real friend (two-phone test of build 7, 2026-12-11/12). Before that it used the fake service (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: real partner connection later).

```mermaid
flowchart TD
  H["M1-Start: 'Supporting a friend? Enter a code'"] --> P4["P4-Entry<br/>code field + Paste · 'I don't have a code yet'"]
  P4 -->|"no code yet"| H
  P4 -->|code| P2["P2 Sign in<br/>Apple or email → display name"]
  P2 --> P4C["P4-Confirm 'Be Ana's partner?'"]
  P4C --> PAIR["Pairing row created<br/>push Ana: 'Ben is now your partner'"]
  PAIR --> O7["O7-Partner 'Ana counts on you'<br/>one button: Continue → system prompt"]
  O7 --> SUP["M1-Supporter<br/>friend rows · open requests · Get help"]
  SUP -.->|"Want help for yourself too? Set up ›"| FL01B[["FL-01b"]]
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | User | M1-Start → P4-Entry | Taps "Supporting a friend? Enter a code". Types the code or taps the system **Paste** button (the pasteboard is never read on appear); the code is trimmed and upper-cased. "I don't have a code yet" returns to Home with a hint to ask the friend for one. | ON-8, PA-2 | Whether SwiftUI `PasteButton` avoids the paste alert is **UNVERIFIED** (verified only for UIKit `UIPasteControl`); Mac device check. |
| 2 | User | P2-Choose → P2-DisplayName | Signs in (Apple or email link) and sets a display name. | ON-5 | As FL-09 step 2. |
| 3 | User | P4-Confirm | "Be {name}'s partner?" → confirm. | PA-2 | All FL-09 step 5 errors apply (`P4-Error`, `P4-RateLimited`, `P4-Self`, `P4-AlreadyPaired`, `P4-PartnerCap`). |
| 4 | Backend | — | Pairing row; the inviter is pushed "{name} is now your partner". | PA-2 | — |
| 5 | App | O7-Partner | One-line reason ("{name} counts on you: requests and alerts reach you as notifications") + one button "Continue" → the system notification prompt. | ON-7 | Denied → `P1-NotificationsOff` warning stays. |
| 6 | App | M1-Supporter | Home shows the friend (P5 summary: name, state, last check-in, "You're alerted if there's no check-in for 36 h" or, with no module on, "{name} hasn't turned on any modules yet."), open requests, "Get help" (may be drawn smaller, never hidden) and the quiet link "Want help for yourself too? Set up ›" (→ FL-01b). | ON-8, PA-4, SO-1 | — |

**Rules**

1. **No Screen Time for supporters.** FL-09b never calls `requestAuthorization`, never shows `O2-PreAlert`, module UI or T6; supporters send **no heartbeats** (only users with a partner of their own do, ON-4) (ON-8).
2. **Codes, not links, for now.** Invites use the 8-character code (PA-1); links that open the app need a domain and associated-domains setup, so they come later (deferred deep links have no first-party path, research claim 8, **DISPUTED** in detail).
3. **Becoming protected later** is FL-01b; mutual pairing (PA-3) keeps working.
4. **Copy promise:** never tell supporters that protection "can't be switched off" (PF-04; the iOS 26.4 Screen Time passcode lock is parked as PF-35).

### FL-09c Consent to show module kinds (from R2-13)

**Goal:** module kinds reach a partner only after an explicit, separate yes, and the user can take it back at any time (PA-8; legal point L2 in [[12 Legal and review pack]]). Added 2026-12-15. **✅ Decided 2026-12-15 (owner):** steps 1–5: ask before pairing, ask once more per new kind, alerts but only the overall state without consent (`profiles.partner_view = 'overall'`, [[03 Tech Architecture]] §7), withdraw in T7. **Proposed — owner to confirm:** the copy, step 0, and the order and error handling below. The full rule list is [[04 PRD]] PA-8, rules 1–11.

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 0 | App | M1 → P10-Ask | **People already paired before the update** never consented: the server and the app set `overall` first, then P10-Ask shows once at the next app open (Proposed). | PA-8 | Swiped away → stays `overall`, not shown again by itself; T7 can turn it on. Offline → the server migration already hides the kinds. |
| 1 | User | P1 → P10-Ask | Taps "Invite partner" (FL-09 step 2a) or "Ask {name} to be my partner too" (PA-7). P10-Ask lists the kinds that would be shown and says it can be stopped in Settings › Privacy. | PA-8, PA-1, PA-7 | No module yet → "No modules yet. We'll ask again before the first one is shown." |
| 2 | App → Backend | — | "Show module kinds" → `partner_view = 'per_module'`; "Don't show kinds" → `partner_view = 'overall'`. Written before any module state is uploaded (PA-4). Then P3 (or the PA-7 request) as before. | PA-8, PA-4 | Offline or error → P10-Ask stays open, "Couldn't save it. Try again."; no invite or request is made until the choice is stored. |
| 3 | Partner | P5-Loaded / P5-OverallOnly | With consent: per-module view. Without: `P5-OverallOnly` (no kinds, no levels). Alerts and requests reach the partner either way; without consent they say "a module" in the push, P6, P7 and P9, with no level and no kind of change. | PA-4, PR-5 | The server leaves the kind out, so the partner's phone never receives it. |
| 4 | User | M4 / O6 → P10-NewKind | Consent on, and a module of a new kind is added: it protects at once; the app writes `overall`, uploads, and asks once. "Show" → `per_module` again; "Stop showing kinds" → `overall` for all kinds. | PA-8 | No close control and no swipe. App closed without an answer → stays `overall`; the sheet returns at the next app open. `overall` cannot be written → the new kind is not uploaded yet. "Show" offline → stays `overall` until the answer is stored. |
| 5 | User | T7 | "Show module kinds to {partner}" off → `overall` at once; the partner's next read has no kinds. On → P10-Ask again. | PA-8 | Off while offline → the choice is kept and retried, the row says it is not saved yet, and no module states are uploaded meanwhile. On while offline → stays off until stored. |
| 6 | Either | P8 | The pairing ends → the consent ends with it (`overall`). The next partner is asked about from scratch. | PA-8, PA-5 | — |

**Order of screens (Proposed):** Get help (X1), the "protection off" takeover (T6) and a tapped partner request (P6) always go before P10: an open P10 closes first and is offered again when they close. P10 after the update and P10-NewKind wait until no other sheet is open.

---

## 12. FL-10 Shield self-check

**Goal:** on every launch (and foreground), confirm that the shields {{APP}} expects are really applied, repair silent failures, and surface what cannot be repaired. Only counts ever leave the device.
**Stories:** TA-5, TA-1, TA-7, MO-7, NFR-7, UR-3, LV-8, WB-6 (Safari list, steps 10–11, build 5).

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
| 6a | App | — / M1-NeedsRepick | **Token expiry (Backlog B1, iOS 26.5+; specified 2026-12-05):** while the app runs it observes `ManagedSettingsStore.TokenExpiryMessage` (NotificationCenter); on each message it calls `ManagedSettingsStore.refresh(_:)` (one overload per token type) for the affected module's stored tokens, writes the refreshed selection back to the App Group (the app is the only writer, R-8) and re-applies the slot through `ShieldApplier`. `refresh` throws or returns no usable tokens → `M1-NeedsRepick` "Re-pick needed" (MO-7). An open weakening of that module (24 h pending change or "Ask partner" request) is re-based onto the refreshed tokens and keeps its time; a proposal that picked its own selection keeps it and marks the module `M1-NeedsRepick` once it applies. **Fallback (review fix 2026-12-05):** once a day on a foreground the app runs the same refresh for every enabled module, without waiting for the message. When every token comes back unchanged (compared as tokens, not as encoded bytes), nothing is written, re-applied or re-based (review fix 2026-12-05). TestFlight: the Debug row "Token expiries" lists counts and dates only, never token data (fallback entries only when they changed something, marked "daily check"). | MO-7, TA-5 | The Monitor ext does not refresh (single writer, R-8); an expiry missed while the app was not running is caught by the self-check (step 6). What the message carries and whether it arrives while the app is suspended are **UNVERIFIED**. |
| 7 | App | M1-Repaired / T5-Repaired | Mismatch → re-apply → re-read; match → "Protection repaired", local diagnostic count +1. | TA-5, NFR-7 | Beta gate: > 5 % of launches repaired without a known cause blocks a release (NFR-7). |
| 8 | App | M1-NotProtected / T5-Failed | Re-apply fails → module shows "Not protected" with steps to fix. | TA-5 | — |
| 9 | App → Backend | — | Paired: at most a **count** of repairs / failures rides on the next heartbeat; never which module's targets, never tokens. | TA-5, PR-1 | — |
| 10 | App | M9 Safari list row / setup sheet | **Safari list (Step 7, build 5; [[09 Step 7 Safari blocker]] §6–§7).** Same run, separate from the Screen Time check (a broken Safari layer never touches the Screen Time one): rebuild the rules from the enabled Porn / Gambling modules and own sites (**all day**, schedules and open sessions ignored, ✅ owner 2026-12-09); reload only if the bytes changed since the last reload that worked, on first launch, or when the rule file is missing; read Safari's main switch (bounded to 5 s). Row: Not set up · On · Switched off in Settings · Not working (+ Off when nothing wants the list). "Not set up" or "Switched off" → the **setup sheet** ("Open Safari settings", 15 s between opens); back from Settings within 10 min → "Test now" once in a visible Safari sheet. While a Screen Time web filter is active (any enabled module with a web filter, e.g. Gambling at any level), iOS greys out the Safari extension switches, so the user cannot switch the list off there (seen on the phone 2026-12-12, ✅ spec corrected by the owner; [[09 Step 7 Safari blocker]] §3). The "Open Safari extension settings" button (WB-7) is always in the section. | WB-6, TA-5 | Reload failed / rules rejected / no answer → "Not working" + "Try again" (user only). Only the backup rules active ("Test now") → one reload. The private-tab, per-profile and per-site switches cannot be seen (PF-42). |
| 11 | App → Backend | — | Tamper rule (§7.2 of note 09): switch off while the list is wanted and setup was done, **or** a module that wants the list turned on while the switch is off (✅ owner 2026-12-09) → one `web_blocker_off` report per episode + `web_blocker_state = off` on the heartbeat → partner told once; on again → quiet "restored". List no longer wanted → heartbeat `not_set_up`, the server closes the episode quietly; with several devices it closes only when no other device is still `off`. Only the state enum leaves the phone. | WB-6, TA-1, PR-1 | `fault` never reaches the partner. |

---

## 12a. FL-11 Squads

**Goal:** 3–8 friends keep each other going with a weekly ritual: everyone's own overall streak, a Weekly check-in, a squad streak in weeks, an opt-in "rough week" signal and cheers. Counts and states only (brief D6, D7). **✅ Decided 2026-12-13 (owner):** in v1.0, free, no separate age gate. Added 2026-12-13 (Round 2, slice K0 of [[11 Squads]]).
**Stories:** SQ-1 … SQ-16, ON-5, PA-2 (shared code brakes), PR-1, PR-4, PR-5.

```mermaid
flowchart TD
  K1N["K1-None"] -->|Start a squad| ACC{"Signed in,<br/>not anonymous?"}
  ACC -->|no| P2["P2 Sign in"] --> K2
  ACC -->|yes| K2["K2-Explain<br/>'Everyone will know you use {{APP}}'"]
  K2 --> K2C["K2-Creating"] --> KF["K1-Forming<br/>Invite N more"]
  KF -->|any member: Invite| K3["K3-Ready<br/>code + link, 24 h, single use"]
  K3 -->|share sheet| FR(["Friend gets code / link"])
  FR --> P4["P4-Entry (friend's phone)"]
  P4 --> V{"Code kind?"}
  V -->|partner code| FL09[["FL-09"]]
  V -->|"squad code, valid"| P4S["P4-Squad<br/>'{inviter} invites you to their squad'"]
  V -->|"expired / used / full / barred / blocked"| P4E["P4-Error (generic)"]
  V -->|"I'm already in a squad"| P4I["P4-InSquad"]
  P4S -->|Join| JOIN["Member added<br/>push.squad_member_joined to the others"]
  JOIN --> CNT{"3 or more members?"}
  CNT -->|no| KF
  CNT -->|yes| KA["K1-Active"]
  KA -->|Do your Weekly check-in| K4["K4-Ask → K4-Confirm → K4-Done"]
  K4 --> LAST{"Last required member<br/>answered this week?"}
  LAST -->|yes| WC["streak_weeks + 1<br/>push.squad_week_complete (18:00 digest)"]
  K4 -->|"Rough + signal on"| RW["push.squad_rough_week<br/>(18:00 digest, once a week)"]
  KA -->|member row| K5["K5 Cheer · Block · Report · Remove (owner)"]
  K5 -->|Cheer| CH["push.squad_cheer (18:00 digest)"]
  K5 -->|Remove| RM["push.squad_removed now<br/>30-day rejoin bar"]
  KA -->|settings| K6["K6 sharing · Leave · Report"]
  K6 -->|Leave| LV["Gone at once, silent<br/>owner role passes on"]
```

| # | Actor | Screen | Step | Stories | Errors and edge branches |
|---|---|---|---|---|---|
| 1 | User | K1-None → K2-Explain | "Start a squad" (from P1's Squad section or T1). K2 says what the squad sees (same allowlist as T7), that everyone in the squad will know the user uses {{APP}}, and that a streak can show that a relapse happened, never which vice. | SQ-1, SQ-5 | Not signed in or anonymous → `K2-NeedsAccount` → P2, then back to K2 (ON-5). Already in a squad → "Start" is hidden. |
| 2 | Backend | K2-Creating → K1-Forming | Creates a squad with the user as owner. No name: the app shows "{owner}'s squad". | SQ-1 | Offline / server error → `K1-Error`, nothing created. |
| 3 | Any member | K3-Ready → share sheet `[system]` | 8-character code (PA-1 alphabet) + link, 24 h, single use. At most 3 open codes per squad; members plus open codes ≤ 8. The share text holds only the code, link and display name. | SQ-2 | Squad full (counting open codes) → `K3-Full`. Expired → `K3-Expired` ("New code"). No connection → `K3-Offline`; other failure → `K3-Error`. |
| 4 | Friend | P4-Entry → P4-Squad | Friend types the code or opens the link and signs in if needed. The lookup says the code is a squad code and names only the inviter: "{inviter} invites you to their squad", with the K2 shared-data list and the "will know you use {{APP}}" line. No member count. | SQ-3, PA-2 | Already in a squad → `P4-InSquad` (checked on the phone first). Expired, used, full, removed from this squad in the last 30 days, or a block either way → the one generic `P4-Error`. Failures count against the PA-2 brakes (10 per hour per account, 300 per hour overall) → `P4-RateLimited`. |
| 5 | Backend | — | Join: the member is added; every existing member gets `push.squad_member_joined` at once (name only). | SQ-3 | Two people join the last free place at the same time → only one gets in; the other sees `P4-Error`. |
| 6 | App | K1-Forming / K1-Active | Below 3 members the squad is Forming: names and "Invite {n} more", no stats. At 3 it is Active from the current week. Dropping below 3 makes it Forming again and freezes the squad streak. | SQ-4 | — |
| 6a | App | O7-Squad | After a successful create (step 2) or join (step 5), once the sheet has closed and K1 shows: the one-button notification pre-prompt, **once**, and only if the system was never asked (✅ owner 2026-12-15; copy Proposed). | ON-7 | Already allowed or denied, or create / join failed → not shown. Swiped away → not offered again for squads; T4 stays. Shown earlier for a partner but swiped away → squads may still offer it once. |
| 7 | Members | K1-Active | Each member sees the rest as listed in the K block callout. Anything from before my join week is never shown. | SQ-5, SQ-13 | A member's streak is "—" if it is older than 7 days or not shared (7 days on purpose: squads are a weekly ritual, not a tamper channel; ST-4's 36 h rule is for partners only). |
| 8 | User | K4-Ask → K4-Confirm → K4-Done | Weekly check-in: Good / Mixed / Rough / Just checking in. Stored for the ISO week (a Monday), never a time. With "Let my squad see my weekly answer" off, the server stores only that I checked in, without the mood; my own answer stays on the phone. Others see a mood only after they answered themselves. K4-Done offers sharing once. | SQ-6 | Answer changed later in the same week → replaced. Clock far off → the server refuses outside the current ISO week ±1 day; "Try again later". Offline → kept and sent on the next foreground. |
| 8a | Phone | — | Sunday 18:00 local: a local reminder if I have not answered this week (no server). | SQ-6 | Notifications off → no reminder; K1 still shows "Do your Weekly check-in". |
| 9 | Backend | K1-WeekComplete | When the last required member answers (members who joined this week are exempt), the squad streak goes up once for that week. Every member gets `push.squad_week_complete` with the week count in the 18:00 Europe/Zurich digest. A leave or remove can also complete the week. | SQ-7 | A missed week → the reader shows 0 from the next week. Forming weeks freeze, never break, the streak. |
| 10 | Backend | — | **Rough-week signal:** with the signal on, a Rough answer sends `push.squad_rough_week` ("{name} could use some encouragement this week") to the other members once that week, in the 18:00 digest. If the person has discreet notifications on (PR-5), the push is unnamed (`push.squad_rough_week.discreet`). Never derived from resets, unlocks, silence or "hard moment" messages; Get help (X) is unchanged. | SQ-8, PR-5 | Signal turned off → my stored mood for this and last week is cleared at once and the flag disappears. Turned on → applies from the next answer (K4-Done may offer to resend this week once). |
| 11 | User | K5-Default → K5-CheerSent | Cheer: one preset push `push.squad_cheer` to that member, in the 18:00 digest. | SQ-9 | Second cheer to the same person the same day, or 20 cheers in the squad that day → `K5-CheerLimit`. |
| 12 | Owner | K5-ConfirmRemove | Remove a member: they lose access at once, get the neutral `push.squad_removed` at once and see `K1-Removed`; they cannot rejoin this squad for 30 days. | SQ-11 | Offline → nothing changes, error shown. |
| 13 | User | K5-ConfirmBlock / Report | Block: neither person can join a squad the other is in (the generic error); the blocked person is not told; the blocker is offered "Leave the squad". Report: opens Mail to the published support address with opaque ids only (App Review 1.2). | SQ-12 | — |
| 14 | User | K6-ConfirmLeave / K6-ConfirmLeaveOwner | Leave: silent and immediate. My check-ins, cheers, squad stats and squad push rows are deleted. If I was the owner, the member who joined earliest becomes owner; the last member leaving ends the squad. No push for leaving or a new owner. | SQ-10 | Offline → nothing changes, error shown. |
| 15 | App → Backend | — | Squad members **with "Share my streak" on** upload one kind-free row: their overall current and best streak (the highest current streak across all their modules) and its date, after joining, at every day close, once per launch and right after "Share my streak" is switched on. With it off, nothing is uploaded ([[11 Squads]] D16, ✅ owner 2026-12-15). Squad-only users never upload module kinds. | SQ-16, ST-3 | Upload fails → retried on the next foreground; others see "—" after 7 days. |
| 16 | User | T2-DeleteConfirm | Account deletion also runs step 14 (leave) first. Export (T2) includes my membership, my check-ins, my sharing switches, my squad stats, invites I created (without hashes), blocks I made and counts of cheers; never blocks made against me. | SQ-15, PR-4 | — |

**Rules**

1. **No partner powers in a squad.** A squad never approves unlocks or weakening and never gets tamper, silence or "hard moment" alerts. Squads never change a pairing. A partner who is also in my squad sees only the squad view there (SQ-14).
2. **Stored time is coarse; the screen is live.** Check-ins are stored by week, cheers and removals by day; cheer, rough-week and week-complete pushes go out in one daily 18:00 Europe/Zurich digest, so no push fires at the moment someone answers. **K1 itself is live** (✅ owner 2026-12-15): it shows the current check-ins, shared moods, encouragement lines and streaks whenever it is opened, so a member who looks often can tell roughly when a friend answered; nothing claims otherwise. Only "joined" and "removed" pushes are sent at once; they carry no wellbeing information ([[11 Squads]] §6 item 4).
3. **Nothing claims anonymity.** At 3 members everything is named. K2 and P4-Squad say plainly that the squad learns the user uses {{APP}}, and that a streak drop shows that a relapse happened, not which vice.
4. **Group challenges are not in v1.0** (default; the one Squads owner question, asked when R2-11 is next, [[11 Squads]] §14). No chat, free text, squad name, leaderboard or Realtime.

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
| Q7 | Queued partner message ("hard moment", was "SOS ping") sent hours later can alarm a partner needlessly. | FL-08 step 5 | Drop if older than 1 h; tell the user it was not sent |
| Q8 | ~~User unpairing during an active lock period.~~ **Moot** (✅ Decided 2026-12-04: unpairing is always immediate, PA-5) | FL-09 step 11 | Allowed at once; the lock period itself keeps running unchanged |
| Q9 | Does `ManagedSettingsStore` read-back reflect actual enforcement (brief §3 risk 2)? | FL-10 step 5 | Verify on device; add a test-target probe in the beta if not |
| Q10 | DeviceActivity minimum interval (15 min?) for short re-shield timers. | G11 | Answered by design in G11 (schedule starts when the open ends, ≥ 15 min; foreground self-check as safety net); the 15-min value stays **UNVERIFIED** until Step 1 device check 4 (PF-18) |
| Q11 | Mixed edits (add and remove targets in one save). | FL-06 step 1 | Whole save treated as a weakening |
| Q12 | Partner-initiated unpair leaves a user with Lockdown modules but no partner and no lock period. | FL-09 step 10 | Banner on M1; next edit of those modules requires a lock period or lower level (LV-12); shields keep working |
| Q13 | May `O2-PreAlert` (and O7) be swiped away? The Step 2 plan allows it so a mis-tap never forces Apple's prompt. The HIG Privacy page, as quoted by the research verifier, says "don't provide a way for people to leave the screen or window without viewing the system alert — like offering an option to close or cancel" ([[research/round1/home-first]] claim 5, **DISPUTED**; https://developer.apple.com/design/human-interface-guidelines/privacy, accessed 2026-12-05). | FL-01b step 4, O7 | Keep swipe-dismiss as planned (one visible button, no close or cancel control) unless the owner prefers strict HIG; style risk, not a known review rule (**UNVERIFIED**) |
| Q14 | ~~Add a **local VPN** (packet tunnel DNS filter) to v1, as the owner asked?~~ **Decided 2026-12-13 (owner): no local VPN; Apple URL filter later** (owner question 4.1 in [[07 Improvement Round 1]]). Facts: [[research/platform-facts]] PF-32 | M9, S4, FL-02 | Plan recommendation was: no local VPN in v1; Apple's adult filter + 40 list sites + 10 own sites now, Apple's URL filter later (PF-16). |
