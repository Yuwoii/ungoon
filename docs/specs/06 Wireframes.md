---
type: design-spec
status: draft
created: 2026-12-03
updated: 2026-12-15
project: Ungoon
app_name_token: "{{APP}}"
working_name: Ungoon
aliases: ["Wireframes", "Ungoon Wireframes"]
tags: [ungoon, design, wireframes, ios, v1]
---

# 06 Wireframes: {{APP}} v1 (iPhone)

> [!important] Scope and authority
> - Low-fidelity **ASCII wireframes**, iPhone portrait, one box (40 columns) per screen **state**. They follow [[00 Product Brief]] (which wins over everything), [[04 PRD]] (story IDs ON-1 … NFR-14) and [[05 User Flows]].
> - **Screen and state IDs are not defined here.** They come from [[05 User Flows#1. Canonical screen inventory]], and this note draws exactly those IDs. A new screen goes into that inventory first.
> - Numbers come from the PRD and keep its status: most are **Proposed — owner to confirm**. That covers the 8 s pause, the cooldown of 30 s doubling to a 15 min cap, the open cap of 10, the 30 min allowance, the 5 min extension, and the unlock limits (5/15/30/60 min, 6 a day, 30 min expiry). The 10 min gap applies only between **unlock** requests (✅ Decided 2026-12-12, owner; UR-4).
> - Layout and copy choices this note adds are marked **⚙ Wireframe proposal** and gathered in [[#12. Open questions]].
> - All copy uses the product token `{{APP}}` (brief D1). Copy here is English; every string also ships in German from the friends beta on (NFR-9, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**).

> [!warning] Drawn before any device test (Apple Developer account active since 2026-12-03, brief D4)
> In the Simulator, every Screen Time touchpoint runs through `ScreenTimeAdapter` → `FakeScreenTimeAdapter` (NFR-6). The real FamilyControls / ManagedSettings / DeviceActivity adapter compiles only with the `UNGOON_FAMILY_CONTROLS` build flag. That means the **shield screens (S1–S4) and every `[system]` box below are drawn from documentation, not from screenshots**. Each one must be checked on a real device; that is possible now that the paid team exists (brief D4).
> The bundle ID prefix `ch.phish.ungoon` is **final** (NFR-13, brief D1 ✅ 2026-12-03).
> The check-in is **fixed at 36 h** with no setting (**✅ Decided 2026-12-05**, owner; replaces the 24 / 36 / 48 / 72 h choice of 2026-12-03); per-module partner visibility is **✅ Decided 2026-12-03** (brief D6).

> [!danger] Privacy rule for every screen (brief D7, PR-1)
> Some text may only appear **on the user's own phone**. That covers the app and site names Apple renders from tokens (`Label(token)`), Custom labels, typed reasons, the "why" note and its photos and videos (Step 6), custom domains and urge ratings.
> Anything **partner-facing** (P5, P6, P7, pushes) shows only these: display name, module **kind** (Social, Gaming, Gambling, Porn, Custom 1–3), level, state, counts and times.
> A wireframe that put an app name, a site or a Custom label on a partner screen would be a defect.

> [!important] Improvement Round 1, Step 1 (2026-12-05): shield → app flow
> Redrawn from [[07 Improvement Round 1#Step 1 — Shield → app flow works]]. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: minimum iOS 26.5, "Get help" on every block screen (also the way to open on purpose), Commit wait in the app, English + German. S1–S3 now have one state per level plus subtitle variants; S5 is not used; S6 is "Commit wait + reason"; S7 is merged into **X1 · Get help** (`X1-Shield-*`, drawn in §8); new **S10 · Nudge pause**. Interim block-screen icon: a code-drawn fixed-colour symbol (`.alwaysOriginal`), replaced in Step 5. Styling waits for Step 5.

> [!important] Improvement Round 1, Step 2 (2026-12-05): Home first, partner-only path, fixed 36 h
> Redrawn from [[07 Improvement Round 1#Step 2 — Home first, partner-only path, fixed 36 h check-in]] (slices 2A–2C). **✅ Decided 2026-12-05 (owner):** Home first; fixed 36 h with no setting. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: straight to Home after 2 intro pages (option B, no O0) · real partner connection later (Step 2D) · no silence alert before any blocking, and an on-phone reminder at last check-in + 30 h. New: `O2-PreAlert`, `M1-Start`, `M1-Supporter`, `M1-NeedsAccess`, the supporter variant of `P1-NoPartner`, `P4-Entry` with Paste; O7 has one "Continue"; `M4-NeedsLockPeriod` has three choices. Removed: `O1-Page3`, O4, `M1-Empty`, **T3** and the T1 "Check-ins" row.

> [!important] Improvement Round 1, Step 3 (2026-12-05): one Get help everywhere
> Redrawn from [[07 Improvement Round 1#Step 3 — One Get help everywhere]]. **✅ Decided 2026-12-05 (owner):** one consistent "Get help" entry everywhere. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: X3 asks "Did you get through it?" (Yes, I did / Not this time) plus an optional weaker / about the same / stronger, replacing the 1–5 score · all listed helplines for everyone (SOS Spielsucht, 143, 147, SafeZone.ch, emergency "144 or 112"). SOSButton → **GetHelpButton** everywhere; W-Q1 resolved; X1 redrawn in four blocks (block 0 context card, block 1 "Get through the urge", block 2 "Remember why", block 3 "Reach someone"); `X1-Home-Paired` / `X1-Home-Solo` replace `X1-Paired` / `X1-Solo` / `X1-Gambling`; X2 prompts promise nothing; X3 redrawn; **X6 removed** (its content is X1 block 3). "Ask {partner} to open it" stays disabled until Step 2D.

> [!important] Improvement Round 1, Step 4 (2026-12-05): website blocking, the parts that do not depend on the VPN question
> Redrawn from [[07 Improvement Round 1#Step 4 — Website blocking]]. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: Swiss legal gambling sites first in the list (decision 2 = A) · 40 list + 10 own sites · the picker header for Porn and Gambling · "Catches most adult sites, not all." ~~**Open (owner question 4.1):** a local VPN in v1~~ → closed 2026-12-13 (owner): **no local VPN in v1**, Apple's URL filter later; nothing drawn here depends on it. Redrawn: SYS-Picker header, M3-Picking (Porn variant), M9 (all states; new `M9-OwnSitesFull`), the M2 "Web blocking" row labels, T7 list line; S4-Filter states that Apple's page has no "Get help".

> [!important] Improvement Round 1, Step 6 (2026-12-05): photos and videos in your why
> Redrawn from [[07 Improvement Round 1#Step 6 — Photos and videos in your why]] and [[research/round1/why-media]]. **✅ Decided 2026-12-05 (owner):** why media stays on the device. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: media stays **only on this phone** (left out of the backup, decision 1 = a) · "Delete account" also erases the private on-device journal, plus a separate "Erase notes and photos on this phone" (decision 2) · 6 items for the general why, 3 per module, videos ≤ 60 s, videos start muted, library only. New or changed: X4 (`X4-Empty`, new `X4-Media`, `X4-Importing`, `X4-ImportFailed`, `X4-Viewer`), X1 "Remember why" thumbnail, X2 "Look at my why", T2-DeleteConfirm, T7 (new `T7-EraseNotes`, `T7-Erased`), §10 (privacy blur in the app switcher). Block screens are unchanged: no note, no photo.

> [!important] Improvement Round 1, Step 5 (2026-12-06): new look "Hearth"
> Redrawn from [[07 Improvement Round 1#Step 5 — New look]], [[research/round1/visual]] and the [picture board](https://claude.ai/artifact/CaTtxMygRm4bmSoESehnFJ) (pages "Direction A · Hearth", Home, module page, block screen, urge mode). **✅ Decided 2026-12-06 (owner):** direction **A "Hearth"** (warm and soft: Oat ground, Cocoa text, Stone quiet text, Sage accent, Mist tint, Ember only for "Get help"; SF Pro Rounded; levels = three dots filling up, no locks, no red; rounded 2 pt icons; mark = an open ring with a dot). The plan's name "Harbour" for A is replaced by the board's **Hearth**. **Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn)**: a light Mist block screen with a Sage "Close" (replaces "solid dark block screen"), one mark for every level, a dark app appearance derived from the board's urge screen, the urge guide (X2) always dark, the app icon (Oat ground, Sage mark). **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**, applied here: picks, own sites, Custom names, the why text and Commit reasons are in the normal iPhone backup, so copy says "never sent to {{APP}}" (O1-Page2, M9, M2; X4, M7, S6 and T2 added 2026-12-06). Changed: §2 level badges (dots), §2.1 GetHelpButton / LevelBadge, **§2.2 rewritten for Hearth**, §6 shield rules and every S box icon, M1 / M2 / M4 / P5 / M7 boxes (dots), O1-Page2, M9 footers, T1 Debug row, §10, §11, W-Q9.

> [!important] Improvement Round 1, Step 5 prep (2026-12-05): new look, preparation only
> Redrawn from [[07 Improvement Round 1#Step 5 — New look]] and [[research/round1/visual]]. ~~**Open (owner question 5.1):** the direction~~ → closed 2026-12-06: **Hearth** (callout above); the ring-arc glyphs below were replaced by the level dots. **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**: decision 2 = **yes**: level badges become the **ring-mark family** in one brand ramp and Lockdown is never red; red is kept for faults · decision 3 = **no mascot anywhere**. Changed: §2 level badges, lock-period notation `▦`, the red rule; §2.1 LevelBadge, GetHelpButton, EmptyState; new **§2.2 Visual system** (token names for the three candidate sets, contrast pairs, candidate block screens, interim ramp, the debug switch); §6 shared shield rules and the icon in every S box; M2-Locked, M6-Active, M7-LockActive (calendar line, not a second lock); M2 "Level" rows show the word only (one glyph per module page); T1 Debug row; §10; §11; W-Q9.

> [!important] Build 7 two-phone test (2026-12-12): owner decisions and build 8 fixes
> Drawn from [[04 PRD]] / [[05 User Flows]] callouts of the same date (evidence: repo `docs/log/2026-12-11-build7-phone-test.md`). **✅ Decided 2026-12-12 (owner):** new screen **P9 · Requests** (`P9-List`, `P9-PartnerBack`, `P9-Empty`, `P9-Offline`) with a Partner-tab badge (UR-7) · partner-back request: `P1-AskedBack` and the "Ask {name} to be my partner too" button (PA-7) · `M9-SafariSetup` plus the "Open Safari extension settings" button (WB-7) · S8-LimitReached: 10 min only between unlock requests (UR-4). **Build 8 fixes:** new `P3-Error` · the block screen's second button label must be readable in light **and** dark appearance (§6 shared rules) · the app shows the P8-Lockdown text as drawn.

> [!important] Round 2 (2026-12-13): Squads in v1.0, schedules after release
> Drawn from [[05 User Flows]] (block K, FL-11), [[04 PRD]] F6b and [[11 Squads]]. **✅ Decided 2026-12-13 (owner):** Squads in v1.0, free, no separate age gate (no age-confirm screen); F5 schedules and allowances after release. Changed: new **§7a K · Squads** (K1–K6), P1 Squad section, `P4-Squad` and `P4-InSquad`, T1 "Squad" row (was "coming soon"), M5 marked "after release", navigation map and entry points, W-Q7, §13 index.

> [!important] Legal pack answers (2026-12-15, later): consent to show module kinds
> Drawn from [[05 User Flows]] P10 and FL-09c, [[04 PRD]] PA-8 and [[12 Legal and review pack]] §1 L2. **✅ Decided 2026-12-15 (owner adopted our recommendation):** module kinds reach a partner only after an explicit, separate consent, withdrawable in Settings. **✅ Confirmed 2026-12-15 (owner, batch 5):** asked before pairing and once more per new kind, overall state without consent, T7 switch. Layout and copy are ⚙ Wireframe proposal. Also ✅ owner the same day: `O7-Squad` and the weekly squad answer in `T7-EraseNotes`. New: **P10 · Show module kinds** (`P10-Ask`, `P10-NewKind`); `P5-OverallOnly` is used from R2-13; T7 gets the "Show module kinds to {partner}" switch; §13 index. Built in step R2-13 of [[10 Round 2 to release]].

**Related:** [[00 Product Brief]] · [[02 Competitor Analysis]] · [[03 Tech Architecture]] · [[04 PRD]] · [[05 User Flows]] · [[07 Improvement Round 1]] · [[11 Squads]]

---

## 1. Navigation map

```mermaid
flowchart TD
  START(["First launch"]) --> O1["O1 Why-first explainer<br/>2 pages"]
  O1 --> TABS
  ADD(["Protect your first app / + /<br/>Choose apps and sites"]) --> M4
  M4 -->|"not approved yet"| O2P["O2-PreAlert<br/>one button: Continue"]
  O2P --> SYSA["Apple authorisation prompt - system"]
  SYSA -->|approved| M3
  SYSA -->|"not approved"| O3["O3-Denied sheet<br/>→ M1-NeedsAccess"]
  M3 -->|targets picked| O6["O6 Applying protection<br/>(this module)"]

  subgraph TABS["Tab bar"]
    M1["Home - M1"]
    P1["Partner - P1"]
    T1["Settings - T1"]
  end
  O6 --> M1
  M1 -->|"Supporting a friend?"| P4

  M1 --> M2["M2 Module detail"]
  M1 -->|"Get help, always visible"| X1["X1 Get help"]
  M2 -->|Get help| X1
  M7 -->|Get help| X1
  T1 -->|Get help| X1
  M1 --> M10["M10 Streak history"]
  M2 --> M3["M3 Target picker"] --> SYSP["FamilyActivityPicker - system"]
  M2 --> M4["M4 Level picker"]
  M2 --> M5["M5 Schedule and limits"]
  M2 --> M6["M6 Lock period"]
  M2 --> M9["M9 Web blocking"]
  M4 -->|weaker| M7["M7 Weakening gate"]
  M5 -->|weaker| M7
  M7 -->|Wait 24 h| M8["M8 Pending change"]
  M7 -->|Ask partner| PARTNER["Partner P6"]

  SHIELD{"Target opened"} --> S1["S1 Nudge shield"]
  SHIELD --> S2["S2 Commit shield"]
  SHIELD --> S3["S3 Lockdown shield"]
  SHIELD --> S4["S4 Web block"]
  S1 & S2 & S3 -->|"Get help (opens the app)"| X1
  X1 -->|Nudge| S10["S10 Nudge pause"]
  X1 -->|Commit| S6["S6 Commit wait + reason"]
  X1 -->|"Lockdown, paired"| S8["S8 Unlock request"] --> S9["S9 Unlock status"]

  X1 --> X2["X2 Urge guide"] --> X3["X3 Check-out"]
  X1 --> X4["X4 My why"]
  X1 --> X5["X5 Message partner"]

  P1 --> P2["P2 Sign in"] --> SYSS["Sign in with Apple - system"]
  P1 --> P3["P3 Invite"] --> SYSH["Share sheet - system"]
  P1 --> P4["P4 Accept invite"]
  P1 --> P5["P5 Friend overview"]
  P5 --> P6["P6 Request decision"]
  P5 --> P7["P7 Alerts"]
  P1 --> P8["P8 Unpair"]
  P1 -->|"Requests (badge)"| P9["P9 Requests"]
  P1 -->|"Squad section"| K1["K1 Squad home"]
  T1 -->|"Squad row"| K1
  K1 --> K2["K2 Start a squad"]
  K1 --> K3["K3 Squad invite"] --> SYSH
  K1 --> K4["K4 Weekly check-in"]
  K1 --> K5["K5 Member sheet"]
  K1 --> K6["K6 Squad settings"]
  P9 -->|"unlock / weakening item"| P6
  P9 -->|"my unlock request"| S9

  T1 --> T2["T2 Account"]
  T1 --> T4["T4 Notifications"]
  T1 --> T5["T5 Protection status"]
  T1 --> T7["T7 Privacy and about"]
  LAUNCH(["Any launch: self-check"]) -->|not approved| T6["T6 Protection off takeover"]
```

**App structure** (⚙ Wireframe proposal): a three-tab bar: **Home** (M1), **Partner** (P1) and **Settings** (T1).
- Get help is **not** a tab. It is a pill button at the top of Home, one VoiceOver swipe from the top (NFR-8, SO-1), and a link on M2, M7 and T1 (Step 3, 2026-12-05). Every entry opens the same X1.
- X1 is presented as a full-screen cover, so it is reachable from anywhere, including the shield hand-off. There is **one** root cover (`helpPresentation`), keyed by hand-off id; S10 and S6 are pushed inside it.
- Module screens (M2–M10) are pushed on the Home stack. Squad screens K1, K3 and K6 are pushed on the Partner stack; K2, K4 and K5 are sheets (added 2026-12-13).
- Sheets (half or full height): M3, M4, M6, M7, S8, P8, X5, the O7 pre-prompt, `O2-PreAlert`, `O3-Denied`, O6 and T2-DeleteConfirm.
- Full-screen covers: O1 (intro, first launch only), T6 (takeover), X1–X3 (Get help; S6 and S10 inside X1).

**Entry points from outside the app**

| Entry | Lands on | Source |
|---|---|---|
| Block screen "Get help" (`.openParentalControlsApp`, iOS 26.5+) | X1-Shield-* for that hand-off id (Nudge → S10, Commit → S6) | G2, LV-2, LV-5, UR-1, SO-1 |
| Opening the app with an unclaimed hand-off ≤ 10 min old | the same X1-Shield-* state | G2 |
| Push "asks to unlock …" (partner) | P6-Unlock | UR-2 |
| Push "wants to change Gambling …" (partner) | P6-Weakening | LV-11 |
| Push tamper / "Hard moment" (partner) | P7 item | TA-6, SO-4 |
| Push "approved / denied" (user) | S9 | UR-2, UR-3 |
| Push "asks you to be their partner too" | P9-PartnerBack | PA-7 (added 2026-12-12) |
| Squad pushes (joined, rough week, cheer, week complete) | K1 | SQ-3, SQ-7, SQ-8, SQ-9 (added 2026-12-13) |
| Squad push "removed" | K1-Removed | SQ-11 (added 2026-12-13) |
| Squad invite universal link | P4-Squad (P2 first if signed out) | SQ-3 (added 2026-12-13) |
| Invite universal link | P4-Confirm (P2 first if signed out) | PA-2 |
| Magic-link universal link | P2-DisplayName (new) or back to the pairing step | ON-5 |
| Launch with authorisation not `.approved` after being approved | T6-Revoked | TA-7 |

---

## 2. Wireframe conventions

| Notation | Meaning |
|---|---|
| `‹ Back` | Navigation back (system chevron) |
| `[[ Label ]]` | Primary button (filled, full width) |
| `[ Label ]` | Secondary button (bordered) |
| `Label ›` | Row that pushes a screen |
| `(●─)` / `(─○)` | Toggle on / off |
| `◉` / `○` | Selected / unselected option (radio or segmented) |
| `[____]` | Text field |
| `(i)` `(x)` `(…)` | Icon buttons; each has a VoiceOver label in its screen section |
| `▲ ... ▲` | Warning banner |
| `✕ ... ✕` | Error banner |
| `✓ ... ✓` | Success or info banner |
| `⟳` | Loading (ProgressView) |
| `[SYSTEM]` | Apple UI. {{APP}} cannot style or change it, and its wording is approximate |
| `[SHIELD]` | Drawn by iOS from a `ShieldConfiguration` |
| `Home Partner Set.` | Tab bar. The selected tab has `▣` |
| `▦ Locked until 3 Mar` | Lock period: calendar glyph plus the end date, secondary style (Step 5 prep, 2026-12-05). Never a lock or a level glyph |
| `{{APP}}`, `{name}` | Product token, partner display name |

**Level badges** never rely on colour alone (NFR-8). Each badge has a word and a **level-dot glyph**: three dots in one colour (`level.*`, Sage) that fill up with the level (✅ Decided 2026-12-06, owner: Hearth "levels = three dots filling up, no locks, no red"; replaces the ring-arc family of the Step 5 prep):
- `NUDGE ●○○` — one dot filled (`level.nudge`)
- `COMMIT ●●○` — two dots filled (`level.commit`)
- `LOCKDOWN ●●●` — three dots filled (`level.lockdown`). **Never red.**

Filled dots are solid; unfilled dots are a ring (1.5 pt at the default size) in the same colour. The three glyphs share dot size, spacing and baseline, scale with the text (`@ScaledMetric`), and are told apart by the **number of filled dots** in greyscale and for colour-blind users. In the boxes, `●○○ ●●○ ●●●` stand for these glyphs. The glyph is hidden from VoiceOver; the badge reads the level word.

**Lock period** is never drawn as a lock or as a second level glyph: `▦ Locked until 3 Mar` (calendar glyph, secondary style). VoiceOver: "Locked until 3 March". This removes the "red lock next to a grey lock" (feedback #9; the owner's screenshot is still requested to confirm the screen).

**Red** means a fault only: "Not protected", Screen Time off, errors, and Apple's own destructive buttons ("Delete account", "Unpair", "Erase"); it is the system red (`status.fault`). Levels and brand surfaces are never red (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**). "Get help" uses **Ember** (#A2442E, a warm brick, `brand.accent`), which is used for nothing else and never for faults (✅ Decided 2026-12-06, owner: Hearth "Ember for Get help only").

**Protection dot** on module rows (symbol + word, colour from the `status.*` tokens of §2.2; only `! Not protected` uses `status.fault`):
- `✓ Protected`
- `! Not protected`
- `↻ Needs re-picking`
- `– Off`
- `◷ Change pending`

### 2.1 Shared components

| Component | Used on | Notes |
|---|---|---|
| **GetHelpButton** | M1 (top, every variant; smaller on M1-Supporter, never hidden), M2, M7 (incl. M7-Denied), T1, S8-Offline, S9-NoAnswer, T6 | Label "Get help" with a lifebuoy icon; the only help entry, same destination (X1) everywhere. Styles: `.prominent` (pill, `brand.onAccent` on `brand.accent`: white on Ember #A2442E, 6.2:1, in dark #1E1916 on #E8907A, 7.2:1; M1, M7-Denied, S8-Offline, S9-NoAnswer, T6) and `.link` (a row or text link in `brand.accent`; M2, M7, T1). Deep pink #C2185B is gone (Step 5, 2026-12-06, §2.2). VoiceOver: "Get help. Tools for a strong urge, your partner and helplines." Hit area 44 pt or more. Updated 2026-12-05 (Step 3) |
| ~~**SOSButton**~~ | — | Removed 2026-12-05 (Step 3): replaced by GetHelpButton everywhere; the word "SOS" is not shown in the UI (SO-1) |
| **HelplineRow** | X1 block 3 | Name, one "what it's for" sentence, then buttons per channel: Call / Chat / WhatsApp / Write. Opens `tel:` or an https link from the device only; no backend event. VoiceOver: "Call SOS Spielsucht, 0800 040 080" etc. Added 2026-12-05 (Step 3; replaces X6) |
| **ModuleRow** | M1, O4, P5 | Kind icon, name, LevelBadge, streak "12 d", protection dot, chevron. VoiceOver reads it as one element: "Gaming, Commit, streak 12 days, protected" |
| **LevelBadge** | everywhere a level shows | Word + `LevelGlyph` (the level dots of §2: a `Shape` sized with `@ScaledMetric`, hidden from VoiceOver) in a `level.*` colour. Exactly **one** glyph per module on M1 rows and on M2 (Step 5 prep, 2026-12-05; dots since 2026-12-06) |
| **StatusBanner** | M1, M2, P1, T5 | Info, warning or error. Has an optional action button. VoiceOver announces it when it appears |
| **PartnerCard** | M1, X1-Shield-Lockdown-Paired | Display name, pairing state, "last answered" time; no avatar photos in v1 |
| **CountdownText** | M8, S9, X2, M6, S6-Cooling, S10-Breathing | Text like "Ready at 14:03" or "23 h 12 min left". Updated at most once a minute, except X2, S6-Cooling and S10, which tick every second. Respects Reduce Motion |
| **EmptyState** | M1, M2, M10, P5, P7, X4 | SF Symbol in Sage on a Mist tile (sized with the text, not a fixed 48 / 64 pt; Step 5), title, one sentence, one button |
| **KindIcon** | M1 rows, M2 header, M4 | The module kind's SF Symbol in `brand.primary` on a `surface.tint` rounded tile (40 pt on M1 rows, 56 pt on the M2 header; Radius.m), as on the Hearth board. Added 2026-12-06 (Step 5) |
| **InlineError** | forms (S6, P2, P4, M5, M9) | A red ✕ symbol with primary-colour text under the field (plain red small text is about 3.5:1 on the grouped background, below the 4.5:1 rule; review fix 2026-12-05), also announced to VoiceOver |
| **LoadingRow** | any network step | `⟳` plus a verb ("Sending…"). Times out to an error state after 15 s (⚙) |
| ~~**HandoffBanner**~~ | — | Dropped 2026-12-05: hand-offs open X1 directly (G2) |

**States every network-backed screen has** (G8, NFR-4):
- **loading**: LoadingRow, with buttons disabled.
- **offline**: ✕ "You're offline. Partner features need a connection." Everything on the device keeps working.
- **error**: ✕ plain reason plus "Try again". Raw error codes are never shown to the user.

Screens that are only on the device (M2–M10 settings, X2–X4, S6) have **no** loading state.

### 2.2 Visual system: Hearth (Step 5, 2026-12-06; structure from the Step 5 prep, 2026-12-05)

> [!success] Direction picked: A "Hearth" — ✅ Decided 2026-12-06 (owner)
> The owner picked Direction A **"Hearth"** from the [picture board](https://claude.ai/artifact/CaTtxMygRm4bmSoESehnFJ) ([[00 Product Brief]] D11, W-Q9). Tone: **warm, soft, unhurried** ("a kind friend's kitchen at night, so a slip never feels like a scolding"). The plan's earlier name for A, "Harbour" (deep teal and cream, dark block screen), is **not** built; its token set and the interim teal ramp are removed. Values below marked **Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn)** were derived from the board where it shows only light mode or leaves a slot open.

**Fixed rules:**
- Red only for faults (system red, `status.fault`); Lockdown not red; levels are the three dots of §2; no mascot anywhere (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**; dots ✅ owner 2026-12-06).
- The app follows the phone's light / dark setting with the Hearth light and dark sets below. The **block screen** has one fixed look, the light Mist surface, whatever the setting (PF-33).
- **Ember** is for "Get help" only. **Sage** is the one brand colour for primary actions, the level dots, selection and the tab bar's selected item (HIG Branding, verified, accessed 2026-12-05: https://developer.apple.com/design/human-interface-guidelines/branding). System controls, pickers and sheets are not restyled; semantic system colours are not redefined (HIG Color).
- No third-party UI library; no custom font. Type is the **system font with the `.rounded` design** (SF Pro Rounded) on the system text styles. Icons are **SF Symbols**, regular or medium weight (round caps, close to the board's 2 pt strokes); no custom icon set.
- The {{APP}} **mark** is an **open ring with a dot** (a loop, let go): a ring of about 300° open at the top, with a dot in the gap. It is the block-screen icon, the app icon and the privacy-blur mark. It is not a level symbol.

**Token names** (UngoonCore `Design/BrandTokens.swift`; every app colour has four values: light · dark · light + Increase Contrast · dark + Increase Contrast; NFR-14). New since 2026-12-06: `surface.tint`, `surface.fill`, `surface.separator`.

| Group | Tokens | Used for |
|---|---|---|
| brand | `brand.primary`, `brand.onPrimary`, `brand.accent`, `brand.onAccent` | `brand.primary` = Sage: primary buttons, links, the selected tab, toggles' tint, the AccentColor asset; `brand.accent` = Ember: GetHelpButton only |
| surface | `surface.base`, `surface.card`, `surface.tint`, `surface.fill`, `surface.separator`, `surface.onSurface`, `surface.onSurfaceSecondary` | screen ground under the system bars, grouped cards, KindIcon tiles, why-media add tiles and thumbnail placeholders, row separators, text and quiet text |
| level | `level.nudge`, `level.commit`, `level.lockdown`, `level.track` | the level dots; in Hearth all four are the same Sage (shape carries the level) |
| status | `status.ok`, `status.warn`, `status.fault`, `status.neutral` | protection dot, banners, InlineError; mapped to system green / orange / red / secondary label (not redefined); `status.fault` is the **only** red token |
| shield | `shield.surface`, `shield.title`, `shield.subtitle`, `shield.button`, `shield.buttonLabel`, `shield.secondaryLabel`, `shield.markDisk`, `shield.markRing` | block screens; **fixed** values (no light / dark switch, PF-33) |

**Hearth app colours.** Light = the board's palette. Dark and both Increase Contrast columns are **Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn)**: dark uses the board's urge-screen colours (dark ground #1E1916 (`surface.base` dark), Cocoa #2B2521 cards, Oat text, #C9BDB2 quiet text, #8CC2B3 light sage). Ratios are local WCAG 2.x computations (verified 2026-12-06); the UngoonCore test recomputes them.

| Token | Light | Dark | Light + IC | Dark + IC |
|---|---|---|---|---|
| `surface.base` | Oat #FBF6F0 | #1E1916 | #FBF6F0 | #1E1916 |
| `surface.card` | #FFFFFF | Cocoa #2B2521 | #FFFFFF | #2B2521 |
| `surface.tint` | Mist #E3EEE9 | #2E3B36 | #E3EEE9 | #2E3B36 |
| `surface.fill` | Sand #EFE6DC | #3A322D | #EFE6DC | #3A322D |
| `surface.separator` | #EDE4DA | #3A322D | #CFC3B6 | #5A4F48 |
| `surface.onSurface` | Cocoa #2B2521 | Oat #FBF6F0 | #2B2521 | #FFFFFF |
| `surface.onSurfaceSecondary` | Stone #6E625A | #C9BDB2 | #5A4F48 | #DDD3CA |
| `brand.primary` = `level.*` | Sage #2F6B5E | #8CC2B3 | #24564B | #A6D4C7 |
| `brand.onPrimary` | #FFFFFF | #1E1916 | #FFFFFF | #1E1916 |
| `brand.accent` | Ember #A2442E | #E8907A | #8E3B27 | #F0A893 |
| `brand.onAccent` | #FFFFFF | #1E1916 | #FFFFFF | #1E1916 |

> **✅ Decided 2026-12-07 (owner, Mac build-3 question 2): body text is the system label.** Body text uses `Color.bodyText` (= `.primary`, black / white), not `surface.onSurface` Cocoa / Oat, and secondary buttons keep the **system** bordered pill. Hearth keeps grounds, cards, Sage, fields and banners. Why: Hearth text would have to be set by hand on every text, alerts / menus / titles / glass toolbars stay system anyway, and Cocoa against black is a tiny visible gain. Contrast checks keep the Sage label on the secondary pill (4.81:1 light on Oat, the lowest margin in the app). T7's list header is now "Leaves this phone (if signed in)" (DE "Verlässt dieses iPhone (wenn angemeldet)"), because name and account leave at sign-in.

**Declared contrast pairs** (UngoonCore test; every appearance; NFR-8). Text ≥ 4.5:1 (or ≥ 3:1 where marked large / bold); graphics ≥ 3:1:

| Pair | Light | Dark | Light + IC | Dark + IC |
|---|---|---|---|---|
| `surface.onSurface` on `surface.base` | 14.1 | 16.2 | 14.1 | 17.4 |
| `surface.onSurface` on `surface.card` | 15.1 | 14.1 | 15.1 | 15.1 |
| `surface.onSurfaceSecondary` on `surface.base` | 5.5 | 9.5 | 7.4 | 11.8 |
| `surface.onSurfaceSecondary` on `surface.card` | 5.9 | 8.2 | 7.9 | 10.3 |
| `surface.onSurfaceSecondary` on `surface.tint` | 5.0 | 6.4 | 6.7 | 7.9 |
| `brand.onPrimary` on `brand.primary` | 6.2 | 8.7 | 8.4 | 10.7 |
| `brand.primary` (text / link) on `surface.base` | 5.8 | 8.7 | 7.8 | 10.7 |
| `brand.primary` on `surface.card` | 6.2 | 7.6 | 8.4 | 9.3 |
| `brand.primary` on `surface.tint` (KindIcon) | 5.2 | 5.8 | 7.1 | 7.2 |
| `brand.onAccent` on `brand.accent` | 6.2 | 7.2 | 7.5 | 8.9 |
| `brand.accent` (link) on `surface.base` | 5.7 | 7.2 | 7.0 | 8.9 |
| `level.*` on `surface.card` / system grouped background (#F2F2F7 / #1C1C1E) (graphic) | 6.2 / 5.6 | 7.6 / 8.5 | 8.4 / 7.5 | 9.3 / 10.4 |

Also tested: no `level.*` and no `brand.accent` value equals `status.fault`; `status.fault` lies in the red hue band and no `level.*` does; the three glyph specs have 1, 2 and 3 filled dots. Ember is a brick hue near red: it is kept apart from faults by being used **only** for "Get help" with its lifebuoy symbol and word, never for an error.

**Hearth block screen** (`ShieldStyleSpec`, identical for every level and module; fixed colours; **Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn)**, following the board's block-screen page with a Sage button as the owner's direction states):

| Slot | Value | Contrast |
|---|---|---|
| `shield.surface` | Mist #E3EEE9 at full opacity, with a **light** blur style (`backgroundBlurStyle` light material) | — |
| `shield.title` | deep sage #1E4A41 | 8.4:1 on Mist |
| `shield.subtitle` | #4A5A55 | 6.1:1 on Mist |
| `shield.button` / `shield.buttonLabel` ("Close") | Sage #2F6B5E / white #FFFFFF | 6.2:1 |
| `shield.secondaryLabel` ("Get help") | Sage #2F6B5E (same hue as the button, so the two read as one pair; feedback #2) | 5.2:1 on Mist |
| Icon: `shield.markDisk` / `shield.markRing` | Sage disk #2F6B5E with the mark (open ring + dot) in Oat #FBF6F0 | mark on disk 5.8:1; disk on Mist 5.2:1 (readable icon, feedback #1) |

The icon is the {{APP}} mark only, the **same for every level**; the level is in the title words (Step 1 texts). It is drawn in code (`BrandMarkRenderer`, `.alwaysOriginal`, no asset, no dark variant), 90 pt at @3x. Whether iOS keeps Mist opaque under the blur, crops or re-tints the icon, or styles the button differently on iOS 27 is **UNVERIFIED** (PF-33); the owner's screenshot is colour-sampled (Step 5 on-device check 2). A light block screen in a dark room is brighter than the dark prep default: checked on the device (Step 5 check 1); if it glares, the fallback is the dark Cocoa surface #2B2521 with Oat text and the same Sage button (only `shield.*` values change).

**Comparison block screens B and C** (kept only for the TestFlight debug switch; not used in any App Store build): B "Night Watch" and C "Buddy" as drawn on the picture board's bottom row (values in `BrandTokens.swift`, unchanged from the Step 5 prep: B surface #14102B, Close #FFB547 / #14102B; C surface #1B1B1B, Close #FFD43B / #1B1B1B). The old A "Harbour" block screen (#12302F) is removed.

**Type** (SF Pro Rounded = system font, `.fontDesign(.rounded)` app-wide on the root view; sizes are the default Dynamic Type sizes and scale with the text): Large title 34 Bold (`.largeTitle.bold()`, Home and module titles) · Title 22 Semibold (`.title2.weight(.semibold)`) · Headline / row titles 17 Semibold · Body 17 Regular · Footnote 13 (section labels in `surface.onSurfaceSecondary`, sentence case, not upper case) · Timer 72 Light with tabular digits (X2, S6-Cooling, S10; relative to `.largeTitle`, capped so it fits at AX5).

**Spacing, radii, motion** (**Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn)**): spacing 4 / 8 / 12 / 16 / 24 / 32; radii `Radius.s` 10 (chips, small tiles), `Radius.m` 14 (KindIcon tiles, inputs, the block-screen button is iOS's own), `Radius.l` 22 (cards, level cards on M4); pills = capsule (GetHelpButton, primary buttons); toolbar buttons ("+", "…") stay iOS's own, at least 44 pt, not restyled (HIG: system controls are not restyled; the only toolbar change is the decorative Home mark without the glass capsule). One spring for appearing and disappearing; with Reduce Motion a crossfade instead (no movement, no scaling). Hero and empty-state symbols scale with the text.

**Screens as on the board** (layouts are unchanged; only look): Home = large title, Ember "Get help" pill, "Your modules" card with KindIcon · name · "Level · detail" in quiet text · dots + streak in Sage; module page = KindIcon header, the three level cards (selected card has a 2 pt Sage border and a Sage check), a grouped card of settings rows; the urge guide **X2 always uses the dark set** (the dark ground #1E1916 (`surface.base` dark), Cocoa #2B2521 cards, Oat text, a light-sage breathing circle, "Message {partner}" as a light-sage capsule with Cocoa text) in both appearances, because it is used in hard moments, often at night (**Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn)**). The board's "SOS · I have an urge" label is **not** used: the label stays "Get help" (Step 3).

**App icon** (**Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn)**): the mark (open ring with a dot) in **Sage #2F6B5E on Oat #FBF6F0**, geometry from the same `BrandMarkGeometry` as `BrandMarkRenderer`, ring stroke about 9 % of the icon width, no text. Asset catalog `AppIcon` with three 1024 px appearances: **Any** (Sage on Oat), **Dark** (light sage #8CC2B3 on a transparent or Cocoa #1E1916 ground) and **Tinted** (a greyscale mark on transparent, which iOS tints). Generated on the NUC from the geometry; an Icon Composer `.icon` may replace it later on the Mac with the same geometry. Today's dark-teal ring icon is retired.

**AccentColor** asset = `brand.primary` (light #2F6B5E, dark #8CC2B3, with the Increase Contrast values), generated from the tokens; the Mac's interim blue accent and interim darker grey from build 2 are removed.

**Debug switch** (TestFlight only, T1 Debug section): "Block-screen style" **Hearth · B · C · Plain**. The app writes the App Group key `debug.shieldStyleVariant` (`"B"`, `"C"`, `"off"`; removed = Hearth); the ShieldConfiguration extension only reads it. A missing key, `"A"` (the old prep value) or any unknown value means **Hearth**; `"off"` = Plain, Step 1's system styling with the mark as its icon. It changes the block screens and `ShieldPreview`, never the app's own screens. iOS may keep showing a block screen it has already built until it asks the extension again (**UNVERIFIED**, plan U4); the owner checks by opening a blocked app after switching. Removed with the other debug rows before the first App Store build (changed 2026-12-06: it is no longer removed when D11 closes, so the owner can still compare on the phone).

---

## 3. Apple system screens (no ID, `[system]`)

These screens are drawn so the flows are complete. {{APP}} controls only **when** they appear, and the text the app shows around them.

### SYS-Auth · Screen Time authorisation prompt
- **Shown by:** `AuthorizationCenter.requestAuthorization(for: .individual)` from O2 (ON-2), and from T6 "Turn back on" (TA-7).
- **{{APP}} controls:** nothing inside the box. The app explains beforehand on `O2-PreAlert` and handles the result in M3 (approved), O3-Denied or O2-Error (2026-12-05).
- **Simulator:** replaced by `O2-Fake` (NFR-6).

```text
┌── SYSTEM ────────────────────────────┐
│     (dimmed {{APP}} screen behind)   │
│                                      │
│  ┌──────────────────────────────┐    │
│  │ "{{APP}}" Would Like to      │    │
│  │ Access Screen Time           │    │
│  │                              │    │
│  │ Providing "{{APP}}" access   │    │
│  │ to Screen Time may allow it  │    │
│  │ to see your activity data,   │    │
│  │ restrict content, and limit  │    │
│  │ the usage of apps and        │    │
│  │ websites.                    │    │
│  │ ──────────────────────────── │    │
│  │  Continue    │  Don't Allow  │    │
│  └──────────────────────────────┘    │
│   then Face ID / passcode sheet      │
└──────────────────────────────────────┘
```
Apple's wording above is approximate (**UNVERIFIED**).

### SYS-Picker · FamilyActivityPicker
- **Shown by:** M3. It is embedded in a sheet that {{APP}} wraps with its own header and footer (MO-2).
- **{{APP}} controls:** the header text, the count and cap line below it, and the Done and Cancel handling. It does not control the list, and it cannot hide the **Websites** section. For Porn and Gambling it passes a header line to `FamilyActivityPicker(headerText:footerText:selection:)` that tells the user to ignore that section (M3-Picking, Porn variant; 2026-12-05). "…already blocks…" is left out while that module's filter is off.
- **Privacy:** the selection comes back only as opaque tokens. App names render only through `Label(token)` on the device.

```text
┌── SYSTEM ────────────────────────────┐
│ Cancel        Choose Apps       Done │
├──────────────────────────────────────┤
│ [ Search                        ]    │
│ ○ All Apps & Categories              │
│ ◉ Social                     ›       │
│ ○ Games                      ›       │
│ ○ Entertainment              ›       │
│ ○ Creativity                 ›       │
│ ...                                  │
│ ○ Websites                   ›       │
├──────────────────────────────────────┤
│ (the app list is Apple's; {{APP}}    │
│  cannot read names, only tokens)     │
└──────────────────────────────────────┘
```

### SYS-Notif · Notification permission prompt
- **Shown by:** O7 (any variant), after the user taps "Turn on" (ON-7).

```text
┌── SYSTEM ────────────────────────────┐
│  ┌──────────────────────────────┐    │
│  │ "{{APP}}" Would Like to Send │    │
│  │ You Notifications            │    │
│  │ Notifications may include    │    │
│  │ alerts, sounds and icon      │    │
│  │ badges.                      │    │
│  │ ──────────────────────────── │    │
│  │  Don't Allow  │    Allow     │    │
│  └──────────────────────────────┘    │
└──────────────────────────────────────┘
```

### SYS-SIWA · Sign in with Apple sheet
- **Shown by:** P2-Choose → "Continue with Apple" (ON-5).
- {{APP}} asks for the **name scope only if** a display name is pre-filled (⚙). It never asks for the email scope beyond what Supabase Auth needs.

```text
┌── SYSTEM ────────────────────────────┐
│           Sign in with Apple         │
├──────────────────────────────────────┤
│   (Apple ID avatar)                  │
│   Name     Alex R.            (edit) │
│   Email    ◉ Share  ○ Hide           │
├──────────────────────────────────────┤
│ [[  Continue with Face ID      ]]    │
│                Cancel                │
└──────────────────────────────────────┘
```

### SYS-Share · Share sheet
- **Shown by:** P3-Ready "Share invite", P7 "Message them", T2-Exporting (the JSON file).
- **Prefilled text** is the only part {{APP}} controls. It never contains a module, app, site or reason (PA-1, TA-6).

```text
┌── SYSTEM ────────────────────────────┐
│ "Be my {{APP}} partner? Code         │
│  K7P2-XQ9M or tap the link           │
│  (valid 24 h). — Alex"               │
├──────────────────────────────────────┤
│ (Messages) (WhatsApp) (Mail) (…)     │
├──────────────────────────────────────┤
│  Copy                                │
│  Save to Files            (export)   │
└──────────────────────────────────────┘
```

---

## 4. O · Onboarding

O1 is a full-screen cover shown once at first launch; it ends on Home (FL-01). O2, O3 and O6 are sheets over Home, reached only from the add-module flow (FL-01b). No O screen needs an account or makes a **network call** (ON-4).

### O1 · Why-first explainer
- **Purpose:** say what {{APP}} does and the privacy promise, in **2 pages**, then go to Home. No Apple prompt follows (ON-1, 2026-12-05). The honesty text moved to `O2-PreAlert`.
- **Stories:** ON-1, ON-4, PR-3.
- **Components:** page view with 2 pages and a page indicator, a symbol illustration, body text, a primary button, and a "Skip" text button.
- **VoiceOver:** the page indicator reads "Page 1 of 2". Skip reads "Skip to Home". The illustrations are decorative and hidden from VoiceOver.
- **Empty, loading and error:** none (static content).
- **Skip** and "Continue" both end the intro: `onboardingComplete = true` and Home (`M1-Start`).

#### O1-Page1 · what it does
```text
┌── O1-Page1 ──────────────────────────┐
│                                Skip  │
│         ┌────────────┐               │
│         │   shield   │               │
│         └────────────┘               │
│   A pause before the apps that       │
│   pull you in.                       │
│                                      │
│   {{APP}} puts a pause, a wait or    │
│   a lock in front of the apps and    │
│   sites you pick. You choose how     │
│   strict, separately for social,     │
│   gaming, gambling and porn.         │
│                                      │
│                ● ○                   │
│ [[            Next              ]]   │
└──────────────────────────────────────┘
```

#### O1-Page2 · privacy
```text
┌── O1-Page2 ──────────────────────────┐
│ ‹                              Skip  │
│         ┌────────────┐               │
│         │    lock    │               │
│         └────────────┘               │
│   What you pick stays private.       │
│                                      │
│   Apple hands {{APP}} sealed         │
│   tokens, not app names. The apps    │
│   and sites you block are never      │
│   sent to {{APP}}'s servers.         │
│                                      │
│   A partner, if you add one, sees    │
│   levels, streaks and states. No     │
│   apps, no sites, no screenshots.    │
│                                      │
│                ○ ●                   │
│ [[          Continue            ]]   │
└──────────────────────────────────────┘
```

The second sentence says "{{APP}}'s servers" because the app on the phone does receive the sealed tokens; only the servers never get the picks (changed 2026-12-06, review fix; DE: "Die Apps und Websites, die du sperrst, werden nie an die Server von {{APP}} gesendet."). The short "Never sent to {{APP}}." hints elsewhere stand alone and stay as they are.

#### ~~O1-Page3 · honesty~~
Retired 2026-12-05 (Step 2): its text is now `O2-PreAlert`.

### O2 · Screen Time request
- **Purpose:** ask just in time (FL-01b): a pre-alert, then Apple's `.individual` prompt and its result. Never shown at first launch.
- **Stories:** ON-1, ON-2, NFR-6.
- **Components:** the pre-alert sheet (one button), a waiting view behind the system prompt, an error card, and a debug sheet (Simulator only).
- **VoiceOver:** the waiting view says "Waiting for Apple's Screen Time prompt".
- **States:**
  - Loading = O2-Requesting.
  - Error = O2-Error.
  - Denial goes to O3.

#### O2-PreAlert
```text
┌── O2-PreAlert ───────────────────────┐
│ ────────── (sheet) ───────────────   │
│         ┌────────────┐               │
│         │ handshake  │               │
│         └────────────┘               │
│   To block Gambling, Apple asks      │
│   you to allow Screen Time access.   │
│                                      │
│   You can switch it off in Settings  │
│   at any time. {{APP}} can't stop    │
│   that. If you have a partner,       │
│   they'll be told.                   │
│                                      │
│   Next, Apple asks for Face ID or    │
│   your passcode.                     │
│                                      │
│ [[          Continue            ]]   │
└──────────────────────────────────────┘
```
Exactly **one** button (HIG Privacy: "Include only one button", titled like "Continue", verified, accessed 2026-12-05). No close or cancel control; swiping the sheet down returns to Home with nothing saved (`.cancelled`). Whether swipe-dismiss fits the HIG is open ([[05 User Flows]] Q13). The module name in the first line is the one being set up.

#### O2-Requesting
```text
┌── O2-Requesting ─────────────────────┐
│            ⟳                         │
│   Waiting for Apple's prompt…        │
│                                      │
│   ┌────────────────────────────┐     │
│   │      [SYSTEM] SYS-Auth     │     │
│   │      is on top of this     │     │
│   └────────────────────────────┘     │
│                                      │
│   Approve with Face ID or your       │
│   passcode to turn on blocking.      │
└──────────────────────────────────────┘
```

#### O2-Error
```text
┌── O2-Error ──────────────────────────┐
│ ‹                                    │
│   ✕ Couldn't turn on Screen Time     │
│     access ✕                         │
│                                      │
│   Screen Time is restricted on       │
│   this iPhone, so Apple wouldn't     │
│   ask. Check Settings › Screen       │
│   Time, then try again.              │
│                                      │
│   (other reasons, one line each:     │
│    "Apple couldn't be reached.       │
│     Check your connection.")         │
│                                      │
│ [[          Try again           ]]   │
│ [        Back to Home           ]    │
└──────────────────────────────────────┘
```
The reason text is mapped from the adapter's error enum. Unknown errors show "Something went wrong on Apple's side."

#### O2-Fake · Simulator only (NFR-6)
```text
┌── O2-Fake ───────────────────────────┐
│  DEBUG · FakeScreenTimeAdapter       │
├──────────────────────────────────────┤
│   This build has no Family           │
│   Controls. Pick what Apple          │
│   "answers":                         │
│                                      │
│ [[          Approve             ]]   │
│ [           Deny                ]    │
│ [      Throw: restricted        ]    │
│ [      Throw: network           ]    │
├──────────────────────────────────────┤
│   Shown only when the build flag     │
│   UNGOON_FAMILY_CONTROLS is off.     │
└──────────────────────────────────────┘
```
It is never in a TestFlight or App Store build. A unit test asserts that the view is compiled out under the flag (⚙).

### O3 · Screen Time is off
- **Purpose:** after a denial in FL-01b, say what still works and how to allow access later. Shown as a sheet; the module is already saved as "needs access".
- **Stories:** ON-3, ON-4.
- **Components:** an illustration, a list of what still works, a primary and a secondary button, and a help disclosure.
- **VoiceOver:** the disclosure reads "How to turn it on in Settings, collapsed".
- **States:** O3-Denied and O3-Resume. There is no loading state.

#### O3-Denied
```text
┌── O3-Denied ─────────────────────────┐
│   Screen Time is off.                │
│                                      │
│   Without it, {{APP}} can't put      │
│   anything in front of your apps.    │
│                                      │
│   Still works without it:            │
│    • Get help and the urge timer     │
│    • Your why note                   │
│    • A partner and pings             │
│                                      │
│   ▸ How to turn it on in Settings    │
│                                      │
│ [[          Try again           ]]   │
│ [        Back to Home           ]    │
└──────────────────────────────────────┘
```
"Back to Home" lands on `M1-NeedsAccess` (amber) with the module saved disabled. "Try again" may not bring Apple's prompt back after "Don't Allow" (**UNVERIFIED**, Step 2 device check 4); then the disclosure's Settings path is the way.
The disclosure gives the iOS Settings path (**UNVERIFIED**: check the exact path on a device).

#### O3-Resume
```text
┌── O3-Resume ─────────────────────────┐
│   ✓ Screen Time access is on ✓       │
│                                      │
│   You turned it on in Settings.      │
│   Let's pick what Gambling blocks.   │
│                                      │
│ [[    Continue with Gambling    ]]   │
│            Not now                   │
└──────────────────────────────────────┘
```
Detected within 1 s of returning to the foreground (ON-3). "Continue with {Module}" opens M3 for the waiting module; "Not now" (or a swipe) goes back to Home with the module still saved disabled. The module was saved disabled when O3-Denied first appeared, so it is never lost (review fix 2026-12-05). If O3 was already closed when access was turned on in Settings, Home shows the same offer as a success banner ("Screen Time access is on." · "You turned it on in Settings. Let's pick what {Module} blocks." · action "Continue with {Module}") while access is on and the module still waits; without a module name the copy falls back to "Let's pick what to block." / "Continue".

### ~~O4 · First module setup~~
Retired 2026-12-05 (Step 2). Modules are added one at a time from Home through the add-module flow (FL-01b): M4 (level) → `M4-NeedsLockPeriod` if Lockdown has no partner → `O2-PreAlert` if not approved → M3 → O6. `O4-NeedsLockPeriod` became `M4-NeedsLockPeriod`; `O4-NoAccess` became `M1-NeedsAccess`.

### O5 · Your why (optional)
- **Purpose:** write a first "why" note, shown later in Get help. **Not on the first-run path** since 2026-12-05; the same editor is X4. Kept for reference.
- **Stories:** SO-3, PR-2.
- **Components:** a multi-line text field (1,000 characters maximum, with a counter), "Skip", and a primary button.
- **VoiceOver:** the field reads "Your why. Never sent to {{APP}}." (changed 2026-12-06 from "Stays on this phone.": the why text is in the normal iPhone backup, PRD PR-2). The "Add a note" section footer reads "Never sent to {{APP}}."
- **Empty state:** O5-Empty.
- **Error:** over 1,000 characters shows an InlineError and the counter turns red.

#### O5-Empty
```text
┌── O5-Empty ──────────────────────────┐
│ ‹                              Skip  │
│   Why are you doing this?            │
│   Future you will read this in a     │
│   weak moment. Never sent to         │
│   {{APP}}.                           │
│  ┌────────────────────────────┐      │
│  │ e.g. "I want my evenings   │      │
│  │ back for Lea and climbing."│      │
│  │                            │      │
│  └────────────────────────────┘      │
│                          0/1000      │
│ [[        Save (disabled)       ]]   │
└──────────────────────────────────────┘
```

#### O5-Filled
```text
┌── O5-Filled ─────────────────────────┐
│ ‹                              Skip  │
│   Why are you doing this?            │
│  ┌────────────────────────────┐      │
│  │ I lost 600 francs in March.│      │
│  │ I want to save for the     │      │
│  │ flat instead.              │      │
│  └────────────────────────────┘      │
│                         64/1000      │
│   ✓ Never uploaded, never shown      │
│     to your partner.                 │
│ [[            Save              ]]   │
└──────────────────────────────────────┘
```

### O6 · Applying protection
- **Purpose:** apply the shields **of the module just set up**, run its self-check and report the result (the last step of every add-module flow, FL-01b).
- **Stories:** ON-6, TA-5, NFR-7.
- **Components:** progress rows (one per module), a result banner and a primary button.
- **VoiceOver:** progress is announced per module ("Gaming protected").
- **States:**
  - Loading = O6-Applying.
  - Success = O6-Protected.
  - Error = O6-Partial.

#### O6-Applying
```text
┌── O6-Applying ───────────────────────┐
│   Applying protection…               │
│                                      │
│   ✓ Social                 applied   │
│   ⟳ Gaming                checking   │
│   ○ Porn                   waiting   │
│                                      │
│   Checking that iOS really put       │
│   the shields in place.              │
└──────────────────────────────────────┘
```

#### O6-Protected
```text
┌── O6-Protected ──────────────────────┐
│          ┌────────────┐              │
│          │  ✓ shield  │              │
│          └────────────┘              │
│   Gambling is protected.             │
│   Try opening one of its apps to     │
│   see the block screen.              │
│                                      │
│ [[          Go to Home          ]]   │
│   With a partner, Lockdown needs     │
│   no lock period. Add one ›          │
└──────────────────────────────────────┘
```

#### O6-Partial
```text
┌── O6-Partial ────────────────────────┐
│   ▲ 1 module isn't protected ▲       │
│                                      │
│   ✓ Social                protected  │
│   ! Gaming          not protected    │
│   ✓ Porn                  protected  │
│                                      │
│   iOS didn't apply Gaming's          │
│   shield. Re-pick its apps, or       │
│   try again.                         │
│                                      │
│ [[          Try again           ]]   │
│ [      Re-pick Gaming apps      ]    │
│ [   Continue anyway (Home)      ]    │
└──────────────────────────────────────┘
```
"Continue anyway" lands on M1-NotProtected (TA-5).

### O7 · Notification pre-prompt
- **Purpose:** a one-line reason shown before SYS-Notif. It is shown once per trigger, and only if permission is still `.notDetermined`.
- **Stories:** ON-7, ON-8. O7-ShieldHandoff is dropped (minimum iOS 26.5).
- **Components:** a half sheet with a symbol, a title, a reason and exactly **one** button, "Continue", which opens SYS-Notif (HIG pre-alert rule, 2026-12-05). Swiping the sheet down skips the prompt for now; there is no "Not now" button.
- **VoiceOver:** the symbol is hidden from VoiceOver.
- **After the prompt:** if notifications are denied, nothing more is shown here. T4-Denied and P1-NotificationsOff carry the warning.

#### O7-Pairing
```text
┌── O7-Pairing ────────────────────────┐
│ ────────── (half sheet) ──────────   │
│   Know when {name} answers           │
│                                      │
│   Turn on notifications to hear      │
│   back on unlock requests right      │
│   away.                              │
│                                      │
│ [[          Continue            ]]   │
└──────────────────────────────────────┘
```

#### O7-Partner
```text
┌── O7-Partner ────────────────────────┐
│ ────────── (half sheet) ──────────   │
│   {name} counts on you               │
│                                      │
│   Unlock requests and alerts         │
│   only reach you in time with        │
│   notifications on.                  │
│                                      │
│ [[          Continue            ]]   │
└──────────────────────────────────────┘
```
Also the notification ask at the end of the supporter path (FL-09b), before `M1-Supporter`.

#### O7-Squad
```text
┌── O7-Squad ──────────────────────────┐
│ ────────── (half sheet) ──────────   │
│   Stay in touch with your squad      │
│                                      │
│   Turn on notifications to hear      │
│   when someone joins or cheers       │
│   you on, and to be reminded of      │
│   your Weekly check-in.              │
│                                      │
│ [[          Continue            ]]   │
└──────────────────────────────────────┘
```
✅ Owner 2026-12-15: offered once after a successful squad create or join, only if permission was never asked. Shown over K1 after the K2 or P4 sheet has closed. Copy (⚙ Wireframe proposal; names no person and no vice):

| | EN | DE |
|---|---|---|
| Title | Stay in touch with your squad | Bleib mit deinem Squad in Kontakt |
| Reason | Turn on notifications to hear when someone joins or cheers you on, and to be reminded of your Weekly check-in. | Schalte Mitteilungen ein, damit du erfährst, wenn jemand beitritt oder dich anfeuert, und an deinen Wochen-Check-in erinnert wirst. |
| Button | Continue | Weiter |

#### O7-Allowance
```text
┌── O7-Allowance ──────────────────────┐
│ ────────── (half sheet) ──────────   │
│   Get a heads-up                     │
│                                      │
│   We'll tell you when 5 minutes      │
│   of your Gaming allowance are       │
│   left.                              │
│                                      │
│ [[          Continue            ]]   │
└──────────────────────────────────────┘
```

#### O7-ShieldHandoff (dropped 2026-12-05: minimum iOS 26.5; kept only for slice F)
```text
┌── O7-ShieldHandoff ──────────────────┐
│ ────────── (half sheet) ──────────   │
│   Shields need a way back here       │
│                                      │
│   A shield can't open {{APP}}.       │
│   It sends you a notification        │
│   instead, to type a reason or       │
│   ask for help.                      │
│                                      │
│ [[          Turn on             ]]   │
│             Not now                  │
└──────────────────────────────────────┘
```

---

## 5. M · Modules

### M1 · Home
- **Purpose:**
  - the module list, with level, streak and protection state;
  - the Get help button, always visible;
  - the partner card;
  - the hand-off banner.
- **Stories:** SO-1, MO-1, MO-7, TA-5, TA-7, ST-1, PA-4, ON-3, ON-6, ON-8, NFR-8.
- **Components:**
  - a large title "{{APP}}";
  - GetHelpButton `.prominent` (the first element after the title; was SOSButton until 2026-12-05);
  - StatusBanner;
  - ModuleRows;
  - PartnerCard;
  - an "Add module" row;
  - the tab bar.
- **VoiceOver:**
  - Get help reads "Get help. Tools for a strong urge, your partner and helplines."
  - "(+)" reads "Add module".
  - Each row is one element (see ModuleRow).
  - A banner action reads its own label.
- **Empty state:** `M1-Start` (no modules, supporting nobody) or `M1-Supporter` (no modules, partner for ≥ 1 friend). `M1-Empty` is retired (2026-12-05).
- **Variant order (first match wins, 2026-12-05):** approved before and now not → `M1-NoAccess` (red) · modules but never approved → `M1-NeedsAccess` (amber) · the protected / failing states · `M1-Supporter` · `M1-Start`. The "(+)" button and the help button show on **every** variant.
- **Loading:** none. The data is on the device. Only the PartnerCard can show `⟳` while it refreshes.
- **Error:** the banners in M1-NotProtected, M1-NeedsRepick, M1-NeedsAccess and M1-NoAccess.
- **Unpaired card:** M1-UnpairedCard (PA-5), shown once to whoever did not unpair.
- **Order rule (⚙):** a failing module sorts to the top. Then Lockdown, Commit, Nudge, Off.

#### M1-Start
```text
┌── M1-Start ──────────────────────────┐
│ {{APP}}                         (+)  │
│ [ Get help ]                         │
├──────────────────────────────────────┤
│ ┌──────────────────────────────────┐ │
│ │ Protect your first app           │ │
│ │ Pick a vice and what to block.   │ │
│ │ [[         Start              ]] │ │
│ └──────────────────────────────────┘ │
│ ┌──────────────────────────────────┐ │
│ │ Add a partner                    │ │
│ │ With a partner, Gambling and     │ │
│ │ Porn need no lock period.     ›  │ │
│ └──────────────────────────────────┘ │
│   Supporting a friend?               │
│   Enter a code ›                     │
├──────────────────────────────────────┤
│ ▣ Home    ○ Partner    ○ Settings    │
└──────────────────────────────────────┘
```
Added 2026-12-05 (ON-1, ON-6; ✅ owner: Home first; option B **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**). No banner: Screen Time has not been asked yet. "Start" and "(+)" open the add-module flow (FL-01b); "Add a partner" opens P1; "Enter a code" opens `P4-Entry` (FL-09b). VoiceOver order: title, Get help, the three cards, "(+)". The help pill keeps its Step 1 destination (X1); Step 3 unifies its look.

#### M1-Supporter
```text
┌── M1-Supporter ──────────────────────┐
│ {{APP}}                         (+)  │
│ [ Get help ]  (small)                │
├──────────────────────────────────────┤
│ YOU'RE SUPPORTING                    │
│ Alex   ✓ ok   check-in 2 h ago   ›   │
│   You're alerted if there's no       │
│   check-in for 36 h                  │
├──────────────────────────────────────┤
│ ⟳ Request: Gaming 15 min ›           │
├──────────────────────────────────────┤
│   Want help for yourself too?        │
│   Set up ›                           │
├──────────────────────────────────────┤
│ ▣ Home    ○ Partner    ○ Settings    │
└──────────────────────────────────────┘
```
Added 2026-12-05 (ON-8). Friend rows use P5 data (name, ✓ ok / ! alert, last check-in, the fixed 36 h alert line as information) and open P5. The 36 h line describes the alert, never the phone's timing (TA-3b); while the friend has no module on, no alert is ever sent (TA-3, decision 3a), so the line reads "{name} hasn't turned on any modules yet." instead. Open requests open P6. No Screen Time banner and no module list. "Get help" has the same label and destination as everywhere and may be drawn smaller (`GetHelpButton` style), never hidden. "Set up ›" and "(+)" start FL-01b. Since build 6 (Step 2D) the friend data comes from the live partner service; the fake partner service is used only in the Simulator and previews.

#### M1-NeedsAccess
```text
┌── M1-NeedsAccess ────────────────────┐
│ {{APP}}                         (+)  │
│ [ Get help ]                         │
│ ▲ Blocking needs Screen Time    ▲    │
│ ▲ access.                       ▲    │
│ [ Allow… ]                           │
├──────────────────────────────────────┤
│ Gambling LOCKDOWN ●●● – needs access │
├──────────────────────────────────────┤
│ Partner: none yet      Add ›         │
├──────────────────────────────────────┤
│ ▣ Home    ○ Partner    ○ Settings    │
└──────────────────────────────────────┘
```
Added 2026-12-05 (ON-3). **Amber** (▲), not red: a module is saved but access was never approved. "Allow…" runs the FL-01b gate again (`O2-PreAlert`); if Apple does not show its prompt again, `O3-Denied` explains the Settings path. The final copy depends on Step 2 device check 4 (**UNVERIFIED**: whether a never-approved app appears in Settings › Screen Time). No tamper event.

#### M1-Protected
```text
┌── M1-Protected ──────────────────────┐
│ {{APP}}                         (+)  │
│ [ Get help ]                         │
├──────────────────────────────────────┤
│ Gambling  LOCKDOWN ●●●  41 d    ✓  › │
│           locked until 3 Mar         │
│ Porn      LOCKDOWN ●●●  12 d    ✓  › │
│ Gaming    COMMIT ●●○    3 d     ✓  › │
│           18 of 30 min left          │
│ Social    NUDGE ●○○     5 d     ✓  › │
│           4 of 10 opens              │
├──────────────────────────────────────┤
│ Partner: Sam · paired          ›     │
│   last check-in 2 min ago            │
├──────────────────────────────────────┤
│ ▣ Home    ○ Partner    ○ Settings    │
└──────────────────────────────────────┘
```
The streak column shows days. Tapping a streak opens M10.

#### M1-InvitePending
```text
┌── M1-InvitePending ──────────────────┐
│ {{APP}}                         (+)  │
│ [ Get help ]                         │
├──────────────────────────────────────┤
│ Porn      LOCKDOWN ●●●  12 d    ✓  › │
│           locked until 3 Mar         │
├──────────────────────────────────────┤
│ Partner: invite sent           ›     │
├──────────────────────────────────────┤
│ ▣ Home    ○ Partner    ○ Settings    │
└──────────────────────────────────────┘
```
While an invite is out (P1-InvitePending), the PartnerCard says "Partner: invite sent" and drops the "Add in the Partner tab" hint. Tapping it opens P1.

#### M1-UnpairedCard
```text
┌── M1-UnpairedCard ───────────────────┐
│ {{APP}}                         (+)  │
│ [ Get help ]                         │
├──────────────────────────────────────┤
│ ! Sam unpaired from you on 6 Dec,    │
│   10:15. You no longer see their     │
│   modules or alerts.                 │
│ [[           Got it             ]]   │
├──────────────────────────────────────┤
│ Porn      LOCKDOWN ●●●  12 d    ✓  › │
│           locked until 3 Mar         │
├──────────────────────────────────────┤
│ Partner: none yet      Add ›         │
├──────────────────────────────────────┤
│ ▣ Home    ○ Partner    ○ Settings    │
└──────────────────────────────────────┘
```
PA-5 (✅ Decided 2026-12-04, owner): a one-time card for the person who did **not** unpair, user or partner role (the partner sees it on their Home too). It sits after Get help and before the module rows; the person who unpaired never sees it. Copy: "{name} unpaired from you on {date, time}. You no longer see their modules or alerts." with "Got it", which dismisses it for good (`dismiss_partner_notice`). Data comes from `list_partner_notices` (name snapshot, kind, time only; no module, level, app or site). Several notices → the newest first, one card at a time. The server deletes a notice 30 days after it was created, so an old one simply stops showing. Offline "Got it" → the card stays until the dismissal reaches the server. VoiceOver reads the sentence as one element, then "Got it, button". This card delivers the former P7-Unpaired content.

#### M1-Repaired
```text
┌── M1-Repaired ───────────────────────┐
│ {{APP}}                         (+)  │
│ [ Get help ]                         │
│ ✓ Protection repaired: Gaming's ✓    │
│ ✓ shield was missing and is     ✓    │
│ ✓ back on.          Details ›   ✓    │
├──────────────────────────────────────┤
│ Gambling  LOCKDOWN ●●●  41 d    ✓  › │
│ Gaming    COMMIT ●●○    3 d     ✓  › │
│ ...                                  │
└──────────────────────────────────────┘
```
The banner disappears after 24 h, or when the user taps it ("Details ›" opens T5-Repaired) (TA-5).

#### M1-NotProtected
```text
┌── M1-NotProtected ───────────────────┐
│ {{APP}}                         (+)  │
│ [ Get help ]                         │
│ ✕ Gaming isn't protected.       ✕    │
│ ✕ iOS didn't apply its shield.  ✕    │
│ [ Fix ]                              │
├──────────────────────────────────────┤
│ Gaming    COMMIT ●●○    3 d     !  › │
│           not protected              │
│ Gambling  LOCKDOWN ●●●  41 d    ✓  › │
│ ...                                  │
└──────────────────────────────────────┘
```
"Fix" opens T5-Failed.

#### M1-NeedsRepick
```text
┌── M1-NeedsRepick ────────────────────┐
│ {{APP}}                         (+)  │
│ [ Get help ]                         │
│ ▲ Social's picks stopped working▲    │
│ ▲ (iOS changed them). Re-pick   ▲    │
│ ▲ to keep it protected.         ▲    │
│ [ Re-pick Social ]                   │
├──────────────────────────────────────┤
│ Social    NUDGE ●○○     5 d     ↻  › │
│           needs re-picking           │
│ ...                                  │
└──────────────────────────────────────┘
```
"Re-pick" opens M3-Picking. Adding targets back is strengthening, so no gate applies (MO-7).

#### M1-NoAccess
```text
┌── M1-NoAccess ───────────────────────┐
│ {{APP}}                              │
│ [ Get help ]                         │
│ ✕ Screen Time access is off.    ✕    │
│ ✕ Nothing is blocked.           ✕    │
│ [ Turn back on ]                     │
├──────────────────────────────────────┤
│ Social    – needs access             │
│ Gaming    – needs access             │
├──────────────────────────────────────┤
│ Your why ›      Partner ›            │
├──────────────────────────────────────┤
│ ▣ Home    ○ Partner    ○ Settings    │
└──────────────────────────────────────┘
```
Only for access that **was approved and is now off** (2026-12-05). Never approved → `M1-NeedsAccess` instead. "Turn back on" opens the ON-2 prompt; on launch the app shows the T6 takeover first (TA-7).

### M2 · Module detail
- **Purpose:** everything about one module, on one screen.
- **Stories:** MO-2, MO-4, MO-5, LV-1, LV-8, SC-1, SC-3, WB-1, ST-1, ST-6.
- **Components:**
  - nav title = module name (for Custom: the user's label, which is never sent to {{APP}}; the label field's footer reads "The name is never sent to {{APP}}. Your partner sees “Custom 1”.", changed 2026-12-06 from "The name stays on this phone.");
  - a header with LevelBadge, streak and protection dot;
  - sections: Targets, Level, Schedule and limits, Lock period (Lockdown only), Web blocking (Porn, Gambling, Custom), Streak, Turn off;
  - a GetHelpButton `.link` below the header (opens `X1-Home-*`; for a Gambling module the helpline order puts SOS Spielsucht first). Added 2026-12-05 (Step 3); not redrawn in each state box.
- **Targets** shows counts ("8 apps, 2 categories, 1 site") plus up to 3 `Label(token)` chips. These render on the device only, and are never sent or logged.
- **Web blocking** row (Porn, Gambling, Custom; → M9; 2026-12-05, Step 4): value text "Apple adult filter" (Porn), "Swiss + top foreign gambling sites (40)" (Gambling), then "· N of your own sites" when N > 0; Custom shows only "N of your own sites" or "Add sites".
- **VoiceOver:**
  - "(…)" reads "More: rename, delete".
  - The chips read Apple's label.
  - Disabled controls read "Locked until 3 March 2027".
- **Empty state:** M2-Empty.
- **Error:** M2-Error.
- **Loading:** none. The data is on the device.

#### M2-Empty
```text
┌── M2-Empty ──────────────────────────┐
│ ‹ Home        Gaming            (…)  │
│   COMMIT ●●○   – no targets yet      │
├──────────────────────────────────────┤
│          ┌────────────┐              │
│          │ controller │              │
│          └────────────┘              │
│   No games picked yet.               │
│   Pick apps or a whole category.     │
│ [[         Pick apps            ]]   │
├──────────────────────────────────────┤
│ Level            Commit       ›      │
│ Schedule         Always       ›      │
└──────────────────────────────────────┘
```

#### M2-Loaded
```text
┌── M2-Loaded ─────────────────────────┐
│ ‹ Home        Gaming            (…)  │
│   COMMIT ●●○   streak 3 d   ✓ on     │
├──────────────────────────────────────┤
│ TARGETS                  Edit ›      │
│ 6 apps · 1 category                  │
│ [Clash] [Brawl] [Games] +4           │
├──────────────────────────────────────┤
│ Level            Commit       ›      │
│ Schedule         Always       ›      │
│ Allowance        30 min/day   ›      │
│ Wait grows       30 s → 15 min       │
├──────────────────────────────────────┤
│ STREAK  3 d (best 21)  History ›     │
├──────────────────────────────────────┤
│   Turn off Gaming                    │
└──────────────────────────────────────┘
```
The chips are Apple `Label(token)` views, shown as examples. The partner never sees them (PA-4).

#### M2-Error
```text
┌── M2-Error ──────────────────────────┐
│ ‹ Home        Gaming            (…)  │
│   COMMIT ●●○   ! not protected       │
├──────────────────────────────────────┤
│ ✕ This module isn't protected.  ✕    │
│ ✕ Its picks may have changed.   ✕    │
│ [ Re-pick apps ]  [ Try again ]      │
├──────────────────────────────────────┤
│ TARGETS                  Edit ›      │
│ 0 of 6 picks still work              │
│ ...                                  │
└──────────────────────────────────────┘
```
This covers both causes: "needs re-picking" (MO-7) and "re-apply failed" (TA-5).

One level glyph per module page (Step 5 prep, 2026-12-05): the badge under the title carries the glyph; the "Level" row shows the word only.

#### M2-Locked
```text
┌── M2-Locked ─────────────────────────┐
│ ‹ Home        Gambling          (…)  │
│   LOCKDOWN ●●●   streak 41 d   ✓ on  │
├──────────────────────────────────────┤
│ ▦ Locked until 3 Mar 2027, 14:00     │
│   You can make it stronger, not      │
│   weaker, until then.                │
├──────────────────────────────────────┤
│ TARGETS                   Add ›      │
│ Gambling list (40) · 2 apps          │
│ Level            Lockdown            │
│ Schedule         Always      (lock)  │
│ Lock period      Extend ›            │
│ Web blocking                  ›      │
├──────────────────────────────────────┤
│   Turn off (locked until 3 Mar)      │
└──────────────────────────────────────┘
```
The Level row is disabled while locked and shows the word only (no lock glyph, §2); VoiceOver hint: "Locked until 3 March 2027" (month written out, as everywhere VoiceOver reads a lock date). The `▦` block is the page's only lock-date line: the header shows no second calendar line on M2-Locked (fix 2026-12-05).
Strengthening controls stay enabled (LV-9). Weakening controls are disabled and show the date (LV-8). There is no hidden "end" button.

#### M2-PendingChange
```text
┌── M2-PendingChange ──────────────────┐
│ ‹ Home        Porn              (…)  │
│   LOCKDOWN ●●●   ◷ change pending    │
├──────────────────────────────────────┤
│ ◷ Lockdown → Commit in 18 h 40 m     │
│   Your partner was told.             │
│   [ View ›  ]   [ Cancel change ]    │
├──────────────────────────────────────┤
│ Level   Lockdown   (pending)    ›    │
│ ...                                  │
└──────────────────────────────────────┘
```
"View" opens M8-Waiting.

#### M2-RequestSent
```text
┌── M2-RequestSent ────────────────────┐
│ ‹ Home        Porn              (…)  │
│   LOCKDOWN ●●●                       │
├──────────────────────────────────────┤
│ ⓘ Asked Sam at 14:02.                │
│   Porn stays at Lockdown until       │
│   they answer.                       │
│   [ View ›  ]   [ Withdraw request ] │
├──────────────────────────────────────┤
│ Level   Lockdown                ›    │
│ ...                                  │
└──────────────────────────────────────┘
```
✅ Decided 2026-12-04 (LV-11). An open "Ask partner" request survives closing M7 and relaunching the app. "View" re-opens M7-Sent, or M7-Denied / M7-Expired once answered ("Sam said no. Porn stays at Lockdown." / "No answer from Sam within 24 h. Nothing changed.", without Withdraw). The banner goes away once the answer was seen or the request was withdrawn.

#### M2-Off
```text
┌── M2-Off ────────────────────────────┐
│ ‹ Home        Social            (…)  │
│   – OFF   streak paused at 5 d       │
├──────────────────────────────────────┤
│   Social is off. Nothing is          │
│   shielded and the streak is         │
│   frozen.                            │
│ [[        Turn on again         ]]   │
├──────────────────────────────────────┤
│ TARGETS  12 apps (kept)       ›      │
│ Level    Nudge   (when on)    ›      │
├──────────────────────────────────────┤
│   Delete module                      │
└──────────────────────────────────────┘
```
Turning a module on is strengthening (immediate). Deleting is a weakening if the module is still on, but from Off it is not (MO-5, LV-10).

### M3 · Target picker
- **Purpose:** wrap SYS-Picker for one module and enforce the token cap.
- **Stories:** MO-2, MO-3, MO-6, MO-7.
- **Components:** a sheet header ("Pick for Gaming"), the system picker, and a footer with the count, the cap and Done.
- **VoiceOver:** the footer count reads "38 of 50 apps".
- **Error:** M3-OverCap.
- **Loading:** none.
- **The cap** is exactly **50 per type** (apps, categories, web domains; brief F2, MO-3, PF-07 verified), one constant in UngoonCore. The footer counts **per type**: it shows the type with the most picks against 50, never the sum of all types. The copy never says "about" or "~".
- **⚙ Removing targets** on save is a weakening (Q11): Done becomes "Continue" and routes to M7.

#### M3-Picking
```text
┌── M3-Picking ────────────────────────┐
│ Cancel   Pick for Gaming      Done   │
├──────────────────────────────────────┤
│ ┌──────────────────────────────┐     │
│ │  [SYSTEM] FamilyActivity-    │     │
│ │  Picker (SYS-Picker)         │     │
│ │                              │     │
│ └──────────────────────────────┘     │
├──────────────────────────────────────┤
│ 6 apps · 1 category                  │
│ Most of one kind: 6 of 50 apps       │
│ Tip: a category counts as one.       │
└──────────────────────────────────────┘
```

#### M3-Picking · Porn variant (2026-12-05, Step 4)
```text
┌── M3-Picking (Porn) ─────────────────┐
│ Cancel    Pick for Porn       Done   │
├──────────────────────────────────────┤
│ Pick apps here. Apple's filter       │
│ already blocks most adult sites.     │
│ The Websites list comes from this    │
│ phone, not from {{APP}}. You can     │
│ ignore it.                           │
│ ┌──────────────────────────────┐     │
│ │  [SYSTEM] FamilyActivity-    │     │
│ │  Picker (SYS-Picker)         │     │
│ └──────────────────────────────┘     │
├──────────────────────────────────────┤
│ 2 apps                               │
│ Most of one kind: 2 of 50 apps       │
└──────────────────────────────────────┘
```
The header line is the picker's own `headerText`, so iOS draws it inside the system sheet. Gambling uses "{{APP}}'s list already blocks the main Swiss and foreign gambling sites; add others in Web blocking." as the second sentence (review fix 2026-12-05: the list holds 40 sites, so it never says "gambling sites are blocked" without a qualifier). Where the Websites entries come from is **UNVERIFIED**, so the copy says only "comes from this phone".

#### M3-NearCap
```text
┌── M3-NearCap ────────────────────────┐
│ Cancel   Pick for Social      Done   │
├──────────────────────────────────────┤
│ │  [SYSTEM] picker …           │     │
├──────────────────────────────────────┤
│ ▲ 43 of 50 apps. iOS stops     ▲     │
│ ▲ shielding past the limit.    ▲     │
│ ▲ Pick "Social" as a category  ▲     │
│ ▲ instead of single apps.      ▲     │
└──────────────────────────────────────┘
```

#### M3-OverCap
```text
┌── M3-OverCap ────────────────────────┐
│ Cancel   Pick for Social  Done(off)  │
├──────────────────────────────────────┤
│ │  [SYSTEM] picker …           │     │
├──────────────────────────────────────┤
│ ✕ 54 apps. Remove 4 to save.   ✕     │
│ ✕ iOS can shield at most 50    ✕     │
│ ✕ of each kind per module.     ✕     │
└──────────────────────────────────────┘
```
Done is disabled, and the selection is not saved (MO-3).

#### M3-Saved
```text
┌── M3-Saved ──────────────────────────┐
│ ‹ Home        Gaming            (…)  │
│ ✓ Saved · Gaming now covers     ✓    │
│ ✓ 9 apps, 1 category.           ✓    │
├──────────────────────────────────────┤
│ TARGETS                  Edit ›      │
│ 9 apps · 1 category                  │
│ ...                                  │
└──────────────────────────────────────┘
```
Adding targets is immediate (LV-9). The self-check runs and updates the dot.

### M4 · Level picker
- **Purpose:** choose Nudge, Commit or Lockdown, with one plain sentence each.
- **Stories:** LV-1, LV-9, LV-10, LV-12.
- **Components:** a sheet with three selectable cards and a primary button. The button label changes: "Make stricter now" when strengthening, and "Continue" when weakening.
- **VoiceOver:** each card reads "Commit. A wait that grows, a typed reason, daily minutes. Selected."
- **Error:** M4-NeedsLockPeriod.

#### M4-Default
```text
┌── M4-Default ────────────────────────┐
│ Cancel      Gaming level             │
├──────────────────────────────────────┤
│ ○ NUDGE ●○○                          │
│   A pause, then you choose. Up       │
│   to 10 opens a day.                 │
│ ◉ COMMIT ●●○            (current)    │
│   A wait that grows, a typed         │
│   reason, 30 min a day.              │
│ ○ LOCKDOWN ●●●                       │
│   No way in except your partner      │
│   or the end of a lock period.       │
├──────────────────────────────────────┤
│ [[        Keep Commit           ]]   │
└──────────────────────────────────────┘
```

#### M4-NeedsLockPeriod
```text
┌── M4-NeedsLockPeriod ────────────────┐
│ ◉ LOCKDOWN ●●●                       │
│ ▲ You have no partner, so       ▲    │
│ ▲ Lockdown needs a partner or a ▲    │
│ ▲ lock period (1 day to 1 year).▲    │
├──────────────────────────────────────┤
│ [[     Add a partner first      ]]   │
│ [      Set a lock period        ]    │
│ [       Lower to Commit         ]    │
└──────────────────────────────────────┘
```
Three choices (2026-12-05, Step 2): "Add a partner first" opens P1 and saves nothing; "Set a lock period" opens M6-Choose; "Lower to Commit" continues at Commit. Saving Lockdown is blocked until one is done (LV-12). With a partner this state never shows.

#### M4-Weakening
```text
┌── M4-Weakening ──────────────────────┐
│ ◉ NUDGE ●○○          (less strict)   │
├──────────────────────────────────────┤
│ ▲ This makes Gaming less strict.▲    │
│ ▲ At Commit that means a wait   ▲    │
│ ▲ and a typed reason first.     ▲    │
├──────────────────────────────────────┤
│ [[          Continue            ]]   │
│ [         Keep Commit           ]    │
└──────────────────────────────────────┘
```
"Continue" opens M7 at the **current** level's gate (LV-10).

### M5 · Schedule and limits

> [!warning] After release (✅ owner 2026-12-13)
> M5 is **not in v1.0**: F5 moves to after the first App Store release ([[04 PRD]] F5, [[10 Round 2 to release]] R2-4). The boxes below are kept for that later build. In v1.0, M2's schedule and allowance rows promise nothing (every module is "Always"; Nudge and Commit keep their fixed defaults).

- **Purpose:**
  - when the module is active (Always, or up to 4 windows);
  - the Commit allowance;
  - the Nudge pause and open cap.
- **Stories:** SC-1, SC-2, SC-3, SC-5, LV-2, LV-3, LV-4, ON-7.
- **Components:**
  - a segmented control (Always / Scheduled);
  - window rows (days chips, start and end time pickers);
  - an "Add window" row;
  - a minutes stepper;
  - an opens stepper;
  - a pause seconds stepper.
- **VoiceOver:**
  - Day chips read "Monday, selected".
  - "(−)" reads "Remove window 2".
  - Steppers read the value and unit.
- **Error:** M5-Invalid.
- **Weakening edits** route to M7 on Save: shrinking a window, raising the allowance or cap, or shortening the pause (LV-10).
- **⚙ Mixed** Nudge and Commit fields: only the fields of the module's level are shown.

#### M5-Always
```text
┌── M5-Always ─────────────────────────┐
│ Cancel   Gaming schedule      Save   │
├──────────────────────────────────────┤
│  ◉ Always    ○ Scheduled             │
├──────────────────────────────────────┤
│   Gaming is shielded all day,        │
│   every day (outside your daily      │
│   allowance).                        │
├──────────────────────────────────────┤
│ Daily allowance   [−] 30 min [+]     │
└──────────────────────────────────────┘
```

#### M5-Windows
```text
┌── M5-Windows ────────────────────────┐
│ Cancel   Gaming schedule      Save   │
├──────────────────────────────────────┤
│  ○ Always    ◉ Scheduled             │
├──────────────────────────────────────┤
│ Window 1                     (−)     │
│  M T W T F · ·   22:00 – 07:00       │
│  crosses midnight ✓                  │
│ Window 2                     (−)     │
│  · · · · · S S   13:00 – 18:00       │
│ + Add window (2 of 4)                │
└──────────────────────────────────────┘
```

#### M5-Allowance (Commit)
```text
┌── M5-Allowance ──────────────────────┐
│ Daily allowance   [−] 30 min [+]     │
│   Resets at midnight. After it's     │
│   used: the wait and a reason        │
│   give 5 extra minutes.              │
├──────────────────────────────────────┤
│ ▸ Heads-up at 5 min left             │
│   (needs notifications)              │
└──────────────────────────────────────┘
```
The first time an allowance is set, the app shows O7-Allowance (ON-7).

#### M5-OpenCap (Nudge)
```text
┌── M5-OpenCap ────────────────────────┐
│ Pause before opening                 │
│                  [−]  8 s  [+]       │
│   3 to 30 seconds.                   │
│ Opens per day                        │
│                  [−]  10   [+]       │
│   1 to 50. After that only           │
│   "Close" and "Get help".            │
└──────────────────────────────────────┘
```

#### M5-Invalid
```text
┌── M5-Invalid ────────────────────────┐
│ Cancel   Gaming schedule  Save(off)  │
├──────────────────────────────────────┤
│ Window 3                     (−)     │
│  · · · · · · ·   09:00 – 09:00       │
│ ✕ Pick at least one day, and an ✕    │
│ ✕ end that isn't the start.     ✕    │
├──────────────────────────────────────┤
│ + Add window (4 of 4, max)           │
└──────────────────────────────────────┘
```
A fifth window cannot be added. The row is disabled with "Max 4 windows" (SC-1).

### M6 · Lock period
- **Purpose:** set or extend a Lockdown lock period. It **cannot be shortened, paused or ended** (LV-8).
- **Stories:** LV-8, LV-12, SC-6.
- **Components:** preset chips (1 d, 7 d, 30 d, 90 d, 1 y), a "Pick a date" date picker (limited to 1 to 365 days), a summary line, and a primary button.
- **VoiceOver:** each chip reads "7 days, ends 10 December, 14:00".
- **Error:** none. Out-of-range dates cannot be picked.

#### M6-Choose
```text
┌── M6-Choose ─────────────────────────┐
│ Cancel   Lock Gambling               │
├──────────────────────────────────────┤
│   For how long? You can't            │
│   shorten or end it early.           │
│                                      │
│   ○ 1 d   ○ 7 d   ◉ 30 d             │
│   ○ 90 d  ○ 1 y   ○ Pick a date      │
├──────────────────────────────────────┤
│   Ends Sat 2 Jan 2027, 14:00         │
├──────────────────────────────────────┤
│ [[      Lock for 30 days        ]]   │
└──────────────────────────────────────┘
```
The button asks for confirmation once ("Lock until 2 Jan? You can't undo this.") (⚙).

#### M6-Active
```text
┌── M6-Active ─────────────────────────┐
│ ‹ Gambling   Lock period             │
├──────────────────────────────────────┤
│   ▦ Locked until                     │
│     Sat 2 Jan 2027, 14:00            │
│     29 d 23 h left                   │
├──────────────────────────────────────┤
│   Extend                             │
│   ○ +7 d   ○ +30 d   ○ Pick a date   │
│ [[          Extend              ]]   │
├──────────────────────────────────────┤
│   There's no way to shorten or       │
│   end a lock period. That's the      │
│   point.                             │
└──────────────────────────────────────┘
```

#### M6-Ended
```text
┌── M6-Ended ──────────────────────────┐
│ ‹ Gambling   Lock period             │
├──────────────────────────────────────┤
│ ✓ Your 30-day lock ended on     ✓    │
│ ✓ 2 Jan. 30 days held. ✓             │
├──────────────────────────────────────┤
│   Gambling stays at Lockdown.        │
│ [[      Start a new lock        ]]   │
│   Change level ›  (solo: 24 h wait)  │
└──────────────────────────────────────┘
```
The module does not weaken by itself (LV-8).

### M7 · Weakening gate
- **Purpose:** the price of making a module less strict. The price depends on the **current** level.
- **Stories:** LV-10, LV-11, WB-5, TA-4.
- **Components:**
  - a sheet with a summary line ("Gaming: Commit → Nudge");
  - per level: a pause or wait text, a reason field, or a choice between Ask partner and Wait 24 h;
  - a GetHelpButton `.link` at the bottom of every state (`.prominent` on M7-Denied); it opens X1 with block 0 "Lower the level" (the gate's path for this module: "Wait 24 h", "Ask {partner}" (live since build 6, Step 2D) or "Locked until …"). Added 2026-12-05 (Step 3); drawn only on M7-Denied.
- **VoiceOver:** wait texts are static ("Ready at 14:05"), with no ticking announcements.
- **Loading:** M7-Sent.
- **Error:** M7-Denied, M7-Expired, and the offline error shared with S8-Offline.

#### M7-Nudge
```text
┌── M7-Nudge ──────────────────────────┐
│ Cancel   Make Social less strict     │
├──────────────────────────────────────┤
│   Social: 10 → 20 opens a day        │
│                                      │
│   Take a breath first.               │
│   Ready in about 8 s.                │
├──────────────────────────────────────┤
│ [[   Confirm (in 8 s, disabled) ]]   │
│ [       Keep it as it is        ]    │
└──────────────────────────────────────┘
```
The in-app gate **can** count down, unlike a shield. The button activates after the pause, and the wait line then reads "Ready now." (same for M7-Commit).

#### M7-Commit
```text
┌── M7-Commit ─────────────────────────┐
│ Cancel   Make Gaming less strict     │
├──────────────────────────────────────┤
│   Gaming: Commit → Nudge             │
│   Wait: ready at 14:05 (2 min)       │
├──────────────────────────────────────┤
│   Why? (at least 15 characters)      │
│  ┌────────────────────────────┐      │
│  │                            │      │
│  └────────────────────────────┘      │
│                        ✕ 0/15+       │
├──────────────────────────────────────┤
│ [[  Confirm (disabled until then)]]  │
└──────────────────────────────────────┘
```
The reason is stored on the device only and is never sent to {{APP}} (it is in the normal iPhone backup, PR-2); the field's VoiceOver hint is "Never sent to {{APP}}." (changed 2026-12-06 from "Stays on this phone."). The counter is quiet grey text with a ✕ symbol until 15 characters and a ✓ after, never a status colour (small orange text is under 4.5:1 on Hearth surfaces, NFR-8); VoiceOver reads it as "8 of 15 characters". Once the cooldown is over, the wait line reads "Ready now." instead of a time that has passed:
```text
│   Gaming: Commit → Nudge             │
│   Ready now.                         │
```

#### M7-LockdownChoice
```text
┌── M7-LockdownChoice ─────────────────┐
│ Cancel   Make Porn less strict       │
├──────────────────────────────────────┤
│   Porn: Lockdown → Commit            │
├──────────────────────────────────────┤
│ [[        Ask Sam               ]]   │
│   Sam approves or denies.            │
├──────────────────────────────────────┤
│ [         Wait 24 hours         ]    │
│   Applies at 14:02 tomorrow. You     │
│   can cancel. Sam is told.           │
└──────────────────────────────────────┘
```
With no partner, the "Ask" button is hidden and only "Wait 24 hours" remains (LV-11).

#### M7-LockActive
```text
┌── M7-LockActive ─────────────────────┐
│ Close    Make Porn less strict       │
├──────────────────────────────────────┤
│   ▦ Locked until 2 Jan 2027          │
│   No level changes until then.       │
│   Making it stricter still works.    │
├──────────────────────────────────────┤
│   Struggling right now?              │
│ [[          Get help            ]]   │
└──────────────────────────────────────┘
```

#### M7-Sent
```text
┌── M7-Sent ───────────────────────────┐
│ Close    Make Porn less strict       │
├──────────────────────────────────────┤
│            ⟳                         │
│   Asked Sam at 14:02.                │
│   Porn stays at Lockdown until       │
│   they answer.                       │
│   Checked 14:20.                     │
├──────────────────────────────────────┤
│ [[    Check for an answer       ]]   │
│ [        Withdraw request       ]    │
│ [ Wait 24 hours instead         ]    │
└──────────────────────────────────────┘
```
The request carries only `{kind: porn, from: lockdown, to: commit}` (PR-1). ✅ Decided 2026-12-04: "Wait 24 hours instead" **withdraws the request** first (one weakening per module is in flight) and then starts M8-Waiting; closing this sheet keeps the request open (M2-RequestSent). "Checked 14:20." appears after "Check for an answer".

#### M7-Denied
```text
┌── M7-Denied ─────────────────────────┐
│ Close    Make Porn less strict       │
├──────────────────────────────────────┤
│   Sam said no. Porn stays at         │
│   Lockdown.                          │
├──────────────────────────────────────┤
│ [ Wait 24 hours instead         ]    │
│ [          Get help             ]    │
└──────────────────────────────────────┘
```

#### M7-Expired
```text
┌── M7-Expired ────────────────────────┐
│ Close    Make Porn less strict       │
├──────────────────────────────────────┤
│   No answer from Sam within          │
│   24 h. Nothing changed.             │
├──────────────────────────────────────┤
│ [[         Ask again            ]]   │
│ [         Wait 24 hours         ]    │
└──────────────────────────────────────┘
```
The 24 h weakening-request expiry is ⚙ Flow proposal Q6.

### M8 · Pending change
- **Purpose:** the countdown for a 24 h weakening, with a cancel option (LV-11).
- **Stories:** LV-11, TA-4, SC-6.
- **Components:** the change summary, CountdownText, and a cancel button (cancelling is strengthening, so it is immediate).
- **VoiceOver:** "Applies in 18 hours 40 minutes".

#### M8-Waiting
```text
┌── M8-Waiting ────────────────────────┐
│ ‹ Porn       Pending change          │
├──────────────────────────────────────┤
│   Lockdown → Commit                  │
│   Applies Thu 4 Dec, 14:02           │
│   18 h 40 m left                     │
│   Sam was told when you started.     │
├──────────────────────────────────────┤
│ [[        Cancel change         ]]   │
│   Starting a new change restarts     │
│   the 24 hours.                      │
└──────────────────────────────────────┘
```

#### M8-Applied
```text
┌── M8-Applied ────────────────────────┐
│ ‹ Porn                               │
│ ✓ Porn is now at Commit.        ✓    │
├──────────────────────────────────────┤
│   Sam was told. Your streak          │
│   carries on.                        │
│ [[             OK               ]]   │
└──────────────────────────────────────┘
```

#### M8-Cancelled
```text
┌── M8-Cancelled ──────────────────────┐
│ ‹ Porn                               │
│ ✓ Change cancelled. Porn stays  ✓    │
│ ✓ at Lockdown.                  ✓    │
└──────────────────────────────────────┘
```

#### M8-Replaced
```text
┌── M8-Replaced ───────────────────────┐
│ ‹ Porn       Pending change          │
│ ▲ A new change replaced the old ▲    │
│ ▲ one. The 24 h started again.  ▲    │
├──────────────────────────────────────┤
│   Lockdown → Nudge                   │
│   Applies Fri 5 Dec, 09:15           │
└──────────────────────────────────────┘
```

### M9 · Web blocking
- **Purpose:** the Porn adult filter, the shipped gambling list (with version and checked date), and your own sites (at most 10 across all modules). Redrawn 2026-12-05 (Step 4).
- **Stories:** WB-1, WB-2, WB-3, WB-4, WB-5.
- **Components:**
  - a filter toggle (turning it off is a weakening and goes to M7);
  - a list info row;
  - a custom domains list with an "Add" field;
  - a swipe or (−) to remove a domain (a weakening, goes to M7);
  - adding a site applies at once (strengthening, LV-9); the add field shows the count "3 of 10".
- **VoiceOver:**
  - "(−)" reads "Remove example.com".
  - The add field reads "Add a site, like example.com".
- **Error:** M9-InvalidDomain, M9-OwnSitesFull and M9-NoAccess.
- Copy never says Ungoon shows its own block screen for websites: a blocked site shows Safari's page (S4-Filter).
- Custom domains stay on the device and are never sent to {{APP}} (WB-4). The footer says "Sites are never sent to {{APP}}.", not "stay on this phone": they are in the normal iPhone backup (PRD PR-2; changed 2026-12-06).

#### M9-Default
```text
┌── M9-Default ────────────────────────┐
│ ‹ Gambling   Web blocking            │
├──────────────────────────────────────┤
│ Swiss gambling sites +       (●─)    │
│ top foreign casinos                  │
│   40 sites · List v1 · checked       │
│   5 Dec 2026. Updates come with      │
│   app updates.                       │
├──────────────────────────────────────┤
│ YOUR OWN SITES            1 of 10    │
│   bet-example.com            (−)     │
│ [ Add a site, like example.com ]     │
├──────────────────────────────────────┤
│   Sites are never sent to {{APP}}.   │
└──────────────────────────────────────┘
```

#### M9-Default · Porn variant
```text
┌── M9-Default (Porn) ─────────────────┐
│ ‹ Porn       Web blocking            │
├──────────────────────────────────────┤
│ Apple adult filter          (●─)     │
│   Adult websites: blocked by         │
│   Apple's filter. Catches most adult │
│   sites, not all. Add one it misses  │
│   below.                             │
├──────────────────────────────────────┤
│ YOUR OWN SITES            0 of 10    │
│ [ Add a site, like example.com ]     │
├──────────────────────────────────────┤
│   Sites are never sent to {{APP}}.   │
└──────────────────────────────────────┘
```
The switch is named "Apple adult filter" (VoiceOver: "Apple adult filter, switch, on"); the claim sits in the line under it and only while the filter is on. Off: "Off. Adult websites are not filtered." (review fix 2026-12-05, WB-1). Custom modules show only YOUR OWN SITES. The "N of 10" count is across all modules (WB-4).

#### M9-ListCapped
```text
┌── M9-ListCapped ─────────────────────┐
│ Swiss gambling sites +       (●─)    │
│ top foreign casinos · Top 40         │
│ ▲ iOS lets an app block 50     ▲     │
│ ▲ sites by name. 10 are kept   ▲     │
│ ▲ for your own.                ▲     │
└──────────────────────────────────────┘
```
Shown when the bundled list holds more than 40 domains; the 40 are taken in priority order (WB-2). 50 is the documented limit of the web filter (PF-13, verified).

#### M9-InvalidDomain
```text
┌── M9-InvalidDomain ──────────────────┐
│ YOUR OWN SITES                       │
│ [ https://example.com/poker   ]      │
│ ✕ Use just the site, like      ✕     │
│ ✕ example.com (no https, no /…)✕     │
│ [ Use example.com ]                  │
└──────────────────────────────────────┘
```
When a valid site can be read from the text, the suggestion button fills it in ("Use example.com"); IP addresses and `localhost` get only the error.

#### M9-OwnSitesFull
```text
┌── M9-OwnSitesFull ───────────────────┐
│ YOUR OWN SITES           10 of 10    │
│   …10 sites…                 (−)     │
│ [ Add a site (off)             ]     │
│ ▲ You can add 10 sites. Remove ▲     │
│ ▲ one first.                   ▲     │
└──────────────────────────────────────┘
```
Added 2026-12-05 (Step 4). Removing a site is a weakening, so it goes through M7 first.

#### M9-NoAccess
```text
┌── M9-NoAccess ───────────────────────┐
│ ‹ Porn       Web blocking            │
├──────────────────────────────────────┤
│ ✕ Screen Time access is off, so ✕    │
│ ✕ no sites are blocked.         ✕    │
│ [ Turn back on ]                     │
└──────────────────────────────────────┘
```
"Turn back on" opens T6 only when access was approved before and is now revoked. If access was **never** approved, the same box says "Blocking sites needs Screen Time access" and the button "Allow…" opens the FL-01b gate (`O2-PreAlert`) (2026-12-05, Step 4).

#### M9-SafariSetup
Added 2026-12-12 (WB-7, ✅ owner). A sheet. It opens **right after** a module that wants the Safari list is turned on while the list is "Not set up" or "Switched off in Settings", and from the Safari list section of M9. Build 5's setup sheet ([[09 Step 7 Safari blocker]] §6.4) with the new button name.
```text
┌── M9-SafariSetup ────────────────────┐
│ Not now   Safari website list        │
├──────────────────────────────────────┤
│   Block ~47,000 sites in Safari.     │
│   Turn on "Allow Extension" and      │
│   "Allow in Private Browsing" for    │
│   {{APP}}.                           │
│ [[ Open Safari extension        ]]   │
│ [[ settings                     ]]   │
│   Works in Safari only.              │
└──────────────────────────────────────┘
```
- The Safari list section of M9 always shows the same **"Open Safari extension settings"** button (every state, also "On"). The API behind it is still being researched; the box shows behaviour only.
- Rate-limited by iOS → the button reads "Try again in a few seconds" (⚙). Back from Settings → the state is re-read and "Test now" runs once (FL-10 step 10).
- "Not now" saves nothing extra; the module stays on and the row says "Not set up".

### M10 · Streak history
- **Purpose:** a 90-day calendar per module, and on-device unlock counts and reasons.
- **Stories:** ST-1, ST-2, ST-5, ST-6, UR-6.
- **Components:**
  - a module picker (segmented);
  - a 13 × 7 grid;
  - a legend;
  - a counts card (requests, approvals, denials, extensions over 7 and 30 days);
  - the "Your reasons" list (on the device only).
- **VoiceOver:**
  - The grid is a list by week, each day read as "1 December, clean".
  - The symbols are never the only cue: ■ clean, ◩ assisted, ✕ broken, · off.
- **Empty state:** M10-Empty.

#### M10-Empty
```text
┌── M10-Empty ─────────────────────────┐
│ ‹ Home       Streaks                 │
│  ◉ Gaming  ○ Social  ○ Porn          │
├──────────────────────────────────────┤
│   No days yet. Your first day        │
│   counts from midnight tonight.      │
└──────────────────────────────────────┘
```

#### M10-Loaded
```text
┌── M10-Loaded ────────────────────────┐
│ ‹ Home       Streaks                 │
│  ◉ Gaming  ○ Social  ○ Porn          │
├──────────────────────────────────────┤
│  Now 3 d · best 21 d                 │
│  ■■■■■■■ ■■■■✕■■ ■■◩■■■■             │
│  ■■■■■■■ ■✕■■■■■ ■■■ · · ·           │
│  ■ clean ◩ assisted ✕ broken · off   │
├──────────────────────────────────────┤
│ LAST 30 DAYS                         │
│  Extensions 2 · Requests 1 (✓1)      │
├──────────────────────────────────────┤
│ YOUR REASONS (never sent to {{APP}}) │
│  2 Dec 21:14 "finishing a ranked     │
│  match with Tim"                     │
└──────────────────────────────────────┘
```
A tamper break shows as ✕ with "Protection was off" (ST-5).

---

## 6. S · Shields and unlocks

> [!warning] What a shield can show (`ShieldConfiguration`, **UNVERIFIED** on device, PRD Q8 / flows Q1)
> - **Fields:** background (blur style plus colour), icon (image), **title** (text plus colour), **subtitle** (text plus colour), **primary button** (label plus colour), and an optional **secondary button** (label only).
> - **Not available:** no third button, no text field, no live countdown, no scrolling, no links, no custom layout, no fonts.
> - The text is fixed when iOS asks the Shield ext for a configuration. It changes only when the Action ext answers `.defer` and iOS asks again (G3).
> - Dynamic Type applies only as far as iOS scales the template (NFR-8).
>
> Every `[SHIELD]` box below therefore lists only those slots. Long copy is a risk, because the subtitle may be truncated. Keep the title **≤ 32 characters** and the subtitle **≤ 90 characters** (⚙ until measured on a device).

**Shield template slots, used in every S1–S4 box**

```text
┌── SHIELD (template) ─────────────────┐
│ [SHIELD] drawn by iOS                │
├──────────────────────────────────────┤
│         [ icon: {{APP}} mark ]       │
│                                      │
│   TITLE (one line, bold)             │
│   Subtitle, two or three lines       │
│   at most, plain text.               │
│                                      │
│ [[      PRIMARY BUTTON          ]]   │
│          Secondary button            │
└──────────────────────────────────────┘
```
- **Shared rules for all shields:**
  - The icon is the {{APP}} **mark** (open ring with a dot, Oat on a Sage disk), the **same for every level**: full colour, drawn in code (`BrandMarkRenderer`, `.alwaysOriginal`, no asset, no dark variant), so it stays visible whatever the system appearance. In the boxes it is `[ Hearth mark ]`. **Lockdown is never red** (Step 5, **Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn)**; was the ring mark with the level glyph in the prep).
  - **Styling (Hearth, Step 5, 2026-12-06):** `shield.surface` Mist, the same for every level and module, with a light blur style; title and subtitle in fixed deep-sage colours; "Close" = `shield.button` Sage with white `shield.buttonLabel` (6.2:1); "Get help" = `shield.secondaryLabel` Sage (5.2:1 on Mist) (§2.2). **Second button label (build 8 fix, 2026-12-12):** the fixed white label (owner decision 2026-12-09, issue 11) was blank on an iPhone SE in light mode, where iOS drew the pill light; the label colour now follows the appearance so it reads ≥ 4.5:1 on the pill iOS draws in light and dark (NFR-8). The TestFlight Debug row "Block-screen style" (T1) defaults to Hearth and can switch to B, C or Plain for comparison.
  - Texts stay owned by Steps 1 and 3; Step 5 changes only icon and colours.
  - The **title always starts with the module kind or Custom label**, not the app name. The app name is still visible behind the blur, and the Shield ext receives the token, but {{APP}} does not repeat it (⚙).
  - VoiceOver: the buttons are system buttons with our labels, so the labels must make sense on their own ("Close", "Get help").
  - **Every** block screen shows primary "Close" and secondary **"Get help"** (one constant, `ShieldCopy.getHelp`; no submenu). "Get help" opens {{APP}} on X1, which holds the open path (Nudge, Commit), the urge tools and the helplines (SO-1; W-Q1 answered).
  - No note or photo on the block screen (FL-03 why excerpt closed 2026-12-05).
  - Interim icon (Step 1): replaced by the Hearth mark at the same call site (Step 5c, 2026-12-06).

### S1 · Nudge shield
- **Purpose:** the block screen for a Nudge target. "Get help" opens {{APP}}, where the pause (S10) and the open happen.
- **Stories:** LV-2, LV-3, MO-6, SO-1, ST-2.
- **Rendered by** the Shield ext. Taps are handled by the Action ext (primary → `.close`; secondary → hand-off + `.openParentalControlsApp`).
- **Parked (Step 1b):** `S1-Waiting`, `S1-Ready` (on-shield two-tap pause). The old drawings are removed; Step 1b redraws them if the spike works.

#### S1-Default
```text
┌── S1-Default ────────────────────────┐
│ [SHIELD]                             │
├──────────────────────────────────────┤
│           [ Hearth mark ]            │
│                                      │
│   Social: pause first                │
│   Take a moment. Get help opens      │
│   a pause in {{APP}}.                │
│                                      │
│ [[           Close              ]]   │
│            Get help                  │
└──────────────────────────────────────┘
```
Was `S1-Pause`. No why excerpt.

#### S1-CapReached
```text
┌── S1-CapReached ─────────────────────┐
│ [SHIELD]                             │
├──────────────────────────────────────┤
│           [ Hearth mark ]            │
│                                      │
│   Social: pause first                │
│   No opens left today.               │
│                                      │
│ [[           Close              ]]   │
│            Get help                  │
└──────────────────────────────────────┘
```
The subtitle comes from `shield.subtitleState.<slot>` (written by the app). It may be stale until iOS asks again; X1 shows the live number. Day-bound lines ("No opens left today", "Today's minutes are used") and "Locked until …" carry their end and fall back to the plain line once it has passed (2026-12-05).

### S2 · Commit shield
- **Purpose:** the block screen for a Commit target. The wait and the reason happen in {{APP}} (S6).
- **Stories:** LV-4, LV-5, LV-6, SC-3, ST-2.
- **Parked (Step 1b):** `S2-Cooling`, `S2-Ready`.

#### S2-Default
```text
┌── S2-Default ────────────────────────┐
│ [SHIELD]                             │
├──────────────────────────────────────┤
│           [ Hearth mark ]            │
│                                      │
│   Gaming: wait, then say why         │
│   Get help starts the wait in        │
│   {{APP}}.                           │
│                                      │
│ [[           Close              ]]   │
│            Get help                  │
└──────────────────────────────────────┘
```
Was `S2-Start`. Never "Pause" on Commit.

#### S2-AllowanceUsed
```text
┌── S2-AllowanceUsed ──────────────────┐
│ [SHIELD]                             │
├──────────────────────────────────────┤
│           [ Hearth mark ]            │
│                                      │
│   Gaming: wait, then say why         │
│   Today's minutes are used.          │
│                                      │
│ [[           Close              ]]   │
│            Get help                  │
└──────────────────────────────────────┘
```
In {{APP}} the same chain (S6) grants a 5-min extension, and the day is not clean (LV-6).

### S3 · Lockdown shield
- **Purpose:** a hard block screen with no open button.
- **Stories:** LV-7, LV-8, LV-12, UR-1, UR-5, SO-1.
- **"Get help"** always opens X1 (flows Q3 answered).

#### S3-Locked
```text
┌── S3-Locked ─────────────────────────┐
│ [SHIELD]                             │
├──────────────────────────────────────┤
│           [ Hearth mark ]            │
│                                      │
│   Porn is locked                     │
│   Get help has tools for the urge.   │
│                                      │
│ [[           Close              ]]   │
│            Get help                  │
└──────────────────────────────────────┘
```

#### S3-LockedUntil
```text
┌── S3-LockedUntil ────────────────────┐
│ [SHIELD]                             │
├──────────────────────────────────────┤
│           [ Hearth mark ]            │
│                                      │
│   Gambling is locked                 │
│   Locked until 3 Mar, 14:00.         │
│                                      │
│ [[           Close              ]]   │
│            Get help                  │
└──────────────────────────────────────┘
```

#### S3-RequestPending
```text
┌── S3-RequestPending ─────────────────┐
│ [SHIELD]                             │
├──────────────────────────────────────┤
│           [ Hearth mark ]            │
│                                      │
│   Gaming is locked                   │
│   Request sent at 14:02.             │
│                                      │
│ [[           Close              ]]   │
│            Get help                  │
└──────────────────────────────────────┘
```
Used while an unlock request is out (since build 6, Step 2D). `S3-NoNotifications` is dropped (minimum iOS 26.5).

### S4 · Web block
- **Purpose:** what a blocked site looks like in Safari and in web views.
- **Stories:** WB-1, WB-2, WB-4.

#### S4-Filter `[system]`
```text
┌── S4-Filter ─────────────────────────┐
│ [SYSTEM] Safari, Apple's page        │
├──────────────────────────────────────┤
│ ‹ ›      example-adult.com     ⟳     │
├──────────────────────────────────────┤
│                                      │
│   You cannot browse this page at     │
│   "example-adult.com" because it     │
│   is restricted.                     │
│                                      │
│   (Apple's text; {{APP}} cannot      │
│    change or brand it)               │
└──────────────────────────────────────┘
```
The wording is approximate (**UNVERIFIED**; Step 4 on-device check 8 takes a screenshot). There is **no "Get help"** on this page, and {{APP}} never promises one for websites. This page covers everything string-based in `webContent.blockedByFilter`: the adult filter (`.auto`), the shipped gambling list and custom domains (PF-13: strings work only there, max 50 shared; WB-2, WB-4).

#### S4-Domain
```text
┌── S4-Domain ─────────────────────────┐
│ [SHIELD] web domain token            │
├──────────────────────────────────────┤
│           [ Hearth mark ]            │
│                                      │
│   Gambling · Site blocked            │
│   Locked until 3 Mar 2027.           │
│                                      │
│ [[           Close              ]]   │
│            Get help                  │
└──────────────────────────────────────┘
```
This applies only to sites **picked with `FamilyActivityPicker`** (`WebDomainToken` in `shield.webDomains`) and uses the S1–S3 template of the module's level. Shipped-list and custom domains are strings and always show S4-Filter (PF-13).

### S5 · Hand-off notification
**Not used** (minimum iOS 26.5, G2; 2026-12-05). The ID is reserved for "slice F" (a notification that carries only the hand-off id), built only if a tester cannot update or `.openParentalControlsApp` fails under individual authorization. The old drawings (S5-Reason, S5-Help, S5-Stale) are removed.

### S6 · Commit wait + reason
- **Purpose:** the Commit wait and the typed reason (15 characters or more) that open a Commit target for 10 min.
- **Stories:** LV-4, LV-5, LV-6, PR-2, ST-2.
- **Reached from** X1-Shield-Commit ("Start the wait"); pushed inside the X1 cover.
- **Components:** the module name; a live countdown plus "Ready at"; then a text field with a live counter; a primary button.
- **VoiceOver:** the field reads "Your reason, at least 15 characters. Never sent to {{APP}}." (changed 2026-12-06 from "Stays on this phone.": reasons are in the normal iPhone backup, PRD PR-2) The counter is read as "8 of 15 characters". The countdown is announced at most once a minute.
- **VoiceOver announcements:** while waiting, the whole minutes left when they change (at most once a minute); once when the wait ends: "The wait is over. Write your reason."
- **Error:** S6-TooShort, shown only after the field loses focus with 1–14 characters (or after a refused submit), **never while typing**; the live counter is the only in-progress signal. (S6-Expired is dropped: the app owns the timer.)
- **Loading:** none, because lifting happens on the device. If the lift fails: ✕ "Couldn't open Gaming. Try again."

#### S6-Cooling
```text
┌── S6-Cooling ────────────────────────┐
│ ‹ Back     Open Gaming               │
├──────────────────────────────────────┤
│   Wait first.                        │
│            1:42                      │
│   Ready at 14:03.                    │
│   The wait only counts while         │
│   {{APP}} is open. Away for more     │
│   than 10 min, it starts again.      │
├──────────────────────────────────────┤
│ [[  Write your reason (off)     ]]   │
└──────────────────────────────────────┘
```
Leaving and coming back within 10 min keeps the wait; after that it restarts at the same step (LV-4).

#### S6-Entry
```text
┌── S6-Entry ──────────────────────────┐
│ ‹ Back     Open Gaming               │
├──────────────────────────────────────┤
│   Why open it now?                   │
│  ┌────────────────────────────┐      │
│  │ ranked match with Tim, then│      │
│  │ bed                        │      │
│  └────────────────────────────┘      │
│                           29/15+     │
│   Only you see this.                 │
├──────────────────────────────────────┤
│ [[      Open for 10 min         ]]   │
└──────────────────────────────────────┘
```

#### S6-TooShort
```text
┌── S6-TooShort ───────────────────────┐
│  ┌────────────────────────────┐      │
│  │ bored                      │      │
│  └────────────────────────────┘      │
│ ✕ A few more words: at least   ✕     │
│ ✕ 15 characters (5 so far).    ✕     │
│ [[    Open for 10 min (off)     ]]   │
└──────────────────────────────────────┘
```

#### S6-Done
```text
┌── S6-Done ───────────────────────────┐
│ Close      Open Gaming               │
├──────────────────────────────────────┤
│ ✓ Gaming is open until 14:15.   ✓    │
│   Open Gaming from your Home         │
│   Screen. {{APP}} can't switch       │
│   to it for you.                     │
└──────────────────────────────────────┘
```

#### S6-AllowanceUsed
```text
┌── S6-AllowanceUsed ──────────────────┐
│ Close      Open Gaming               │
├──────────────────────────────────────┤
│ ✓ 5 more minutes, until 21:40.  ✓    │
│   Today's minutes were used, so      │
│   today is not a clean day.          │
│   Open Gaming from your Home         │
│   Screen.                            │
└──────────────────────────────────────┘
```
Same wait and reason as S6-Cooling / S6-Entry, but grants a 5-min extension (LV-6).

### S7 · Shield help sheet → merged into X1 · Get help
Redirect only (2026-12-05). `S7-Paired` → `X1-Shield-Lockdown-Paired`, `S7-Solo` → `X1-Shield-Lockdown-Solo`, `S7-LockActive` → `X1-Shield-LockActive`; drawn in [[#X1 · Get help]].

### S8 · Unlock request composer
- **Purpose:** send a timed unlock request to the partner.
- **Stories:** UR-1, UR-4, UR-5, PR-1, PR-2.
- **Components:**
  - a duration segmented control (5, 15, 30, 60; default 15);
  - optional reason chips (Work, Talking to someone, Other);
  - a "What Sam sees" preview;
  - a Send button.
- **VoiceOver:** chips read "Work, reason, not selected". The preview is read in full.
- **Loading:** S8-Sending.
- **Error:** S8-Offline, S8-Error and S8-LimitReached.
- There is **no free-text field** (PR-2).

#### S8-Compose
```text
┌── S8-Compose ────────────────────────┐
│ Cancel   Ask Sam to unlock           │
├──────────────────────────────────────┤
│   Gaming, for how long?              │
│   ○ 5   ◉ 15   ○ 30   ○ 60 min       │
├──────────────────────────────────────┤
│   Reason (optional)                  │
│   [ Work ] [ Talking to someone ]    │
│   [ Other ]                          │
├──────────────────────────────────────┤
│   Sam sees: "Alex asks to unlock     │
│   Gaming for 15 min · Work".         │
│   Never which app.                   │
├──────────────────────────────────────┤
│ [[           Send               ]]   │
└──────────────────────────────────────┘
```
Without consent to show module kinds (PA-8, from R2-13) the preview says what Sam really gets: "Alex asks to unlock a module for 15 min · Work" (DE "Alex bittet, ein Modul für 15 Min. zu entsperren · Arbeit").

#### S8-Sending
```text
┌── S8-Sending ────────────────────────┐
│ Cancel   Ask Sam to unlock           │
├──────────────────────────────────────┤
│            ⟳                         │
│          Sending…                    │
└──────────────────────────────────────┘
```

#### S8-LimitReached
```text
┌── S8-LimitReached ───────────────────┐
│ Close    Ask Sam to unlock           │
├──────────────────────────────────────┤
│ ▲ You can ask again at 14:12.  ▲     │
│ ▲ (10 min between unlock       ▲     │
│ ▲  requests)                   ▲     │
│   or: "That's 6 in 24 hours. You     │
│   can ask again at 08:40 tomorrow."  │
├──────────────────────────────────────┤
│ [[          Get help            ]]   │
└──────────────────────────────────────┘
```

#### S8-Offline
```text
┌── S8-Offline ────────────────────────┐
│ Close    Ask Sam to unlock           │
├──────────────────────────────────────┤
│ ✕ Sam can't be reached right    ✕    │
│ ✕ now. You're offline.          ✕    │
│   Requests aren't saved for          │
│   later; an old one is no use.       │
├──────────────────────────────────────┤
│ [[          Get help            ]]   │
│ [          Try again            ]    │
└──────────────────────────────────────┘
```

#### S8-Error
```text
┌── S8-Error ──────────────────────────┐
│ Close    Ask Sam to unlock           │
├──────────────────────────────────────┤
│ ✕ That didn't send. Try again   ✕    │
│ ✕ in a moment.                  ✕    │
├──────────────────────────────────────┤
│ [[          Try again           ]]   │
│ [          Get help             ]    │
└──────────────────────────────────────┘
```

### S9 · Unlock status
- **Purpose:** the lifecycle of the latest request.
- **Stories:** UR-2, UR-3, UR-4, UR-5, ST-2.
- **Components:**
  - a status header;
  - CountdownText;
  - a timeline line (sent, answered, open until);
  - actions per state.
- **Reached from:** a push, from S7, and as an M1 banner while a request is active.
- **VoiceOver:** state changes are announced.

#### S9-Waiting
```text
┌── S9-Waiting ────────────────────────┐
│ ‹ Home     Unlock request            │
├──────────────────────────────────────┤
│            ⟳                         │
│   Waiting for Sam                    │
│   Gaming · 15 min · sent 14:02       │
│   Expires at 14:32 if no answer.     │
├──────────────────────────────────────┤
│ [         Withdraw              ]    │
│ [          Get help             ]    │
└──────────────────────────────────────┘
```

#### S9-Approved
```text
┌── S9-Approved ───────────────────────┐
│ ‹ Home     Unlock request            │
├──────────────────────────────────────┤
│            ⟳                         │
│   Sam said yes. Opening Gaming…      │
│   (checking with the server)         │
└──────────────────────────────────────┘
```
The app re-reads the backend and does not trust the push (UR-3).

#### S9-Active
```text
┌── S9-Active ─────────────────────────┐
│ ‹ Home     Unlock request            │
├──────────────────────────────────────┤
│ ✓ Gaming is open until 14:17.   ✓    │
│   Sam approved 15 min.               │
│   Today counts as clean, with        │
│   help (◩).                          │
└──────────────────────────────────────┘
```

#### S9-Ended
```text
┌── S9-Ended ──────────────────────────┐
│ ‹ Home     Unlock request            │
├──────────────────────────────────────┤
│   Gaming is shielded again.          │
│   Ended at 14:17.                    │
│ [[             OK               ]]   │
└──────────────────────────────────────┘
```
A local notification with the same text is posted by the Monitor ext.

#### S9-Denied
```text
┌── S9-Denied ─────────────────────────┐
│ ‹ Home     Unlock request            │
├──────────────────────────────────────┤
│   Sam said no this time.             │
│   Gaming stays locked.               │
├──────────────────────────────────────┤
│ [[          Get help            ]]   │
│ [   Read your why               ]    │
└──────────────────────────────────────┘
```

#### S9-NoAnswer
```text
┌── S9-NoAnswer ───────────────────────┐
│ ‹ Home     Unlock request            │
├──────────────────────────────────────┤
│   No answer from Sam in 30 min.      │
│   Nothing was unlocked.              │
├──────────────────────────────────────┤
│ [[          Get help            ]]   │
│ [ Lower the level: 24 h wait    ]    │
└──────────────────────────────────────┘
```
The 24 h row is hidden during a lock period (UR-5). There is no auto-approve (G7).

#### S9-ApprovalStale
```text
┌── S9-ApprovalStale ──────────────────┐
│ ‹ Home     Unlock request            │
├──────────────────────────────────────┤
│ ▲ Sam approved at 14:05, but it ▲    │
│ ▲ wasn't used within 10 min, so ▲    │
│ ▲ it expired.                   ▲    │
│ [[         Ask again            ]]   │
└──────────────────────────────────────┘
```

### S10 · Nudge pause
- **Purpose:** the short pause before a Nudge open, in the app (LV-2, LV-3).
- **Reached from** X1-Shield-Nudge; pushed inside the X1 cover. Reuses the breathing guide from X2.
- **VoiceOver:** "Breathe in, breathe out" once; the button reads "Open for 10 minutes, dimmed" until the pause ends. When the pause ends it announces once: "Still want it? That's fine. It's your call." **Reduce Motion:** the circle becomes text.

#### S10-Breathing
```text
┌── S10-Breathing ─────────────────────┐
│ ‹ Back     Open Social               │
├──────────────────────────────────────┤
│            (  ◯  )                   │
│        Breathe in … out              │
│              6 s                     │
├──────────────────────────────────────┤
│ [[    Open for 10 min (off)     ]]   │
│              Not now                 │
└──────────────────────────────────────┘
```

#### S10-Ready
```text
┌── S10-Ready ─────────────────────────┐
│ ‹ Back     Open Social               │
├──────────────────────────────────────┤
│   Still want it?                     │
│   That's fine. It's your call.       │
├──────────────────────────────────────┤
│ [[       Open for 10 min        ]]   │
│        6 opens left today            │
│              Not now                 │
└──────────────────────────────────────┘
```

#### S10-Done
```text
┌── S10-Done ──────────────────────────┐
│ Close      Open Social               │
├──────────────────────────────────────┤
│ ✓ Social is open until 14:13.   ✓    │
│   Open Social from your Home         │
│   Screen. It stays open until        │
│   14:13.                             │
└──────────────────────────────────────┘
```
The done screen names the module, never the app. The block comes back by itself (G11).

---

## 7. P · Partner

All P screens show only **display names, module kinds, levels, states, counts and times** (PA-4, PR-1).
Every network-backed screen uses the loading, offline and error patterns from §2.1.

### P1 · Partner hub
- **Purpose:** two sections, "My partner" and "I'm partner for" (up to 5), plus a **Squad** section (added 2026-12-13, ✅ owner: Squads in v1.0).
- **Stories:** PA-1, PA-2, PA-3, PA-4, PA-6, ON-7, SQ-1, SQ-3.
- **Squad section** (below the two partner sections, in every P1 state): in a squad, one row "Alex's squad · 4 people ›" (→ K1); in no squad, "Start a squad" (→ K2) and "Join with a code" (→ P4). Squad members never appear in the partner sections (SQ-14). The boxes below omit this section for space.
- **Components:**
  - section cards;
  - rows that open P5;
  - invite and enter-code buttons;
  - a notifications warning banner.
- **VoiceOver:** each row reads "Sam, your partner, paired since 1 December".
- **Loading:** rows show ⟳ while they refresh.
- **Offline:** the cached state plus ✕ offline.
- **Signed out:** buttons go to P2 first (ON-5).

#### P1-NoPartner
```text
┌── P1-NoPartner ──────────────────────┐
│ Partner                              │
├──────────────────────────────────────┤
│   Someone in your corner.            │
│   A partner approves unlocks and     │
│   hears if protection goes off.      │
│   They never see apps or sites.      │
│ [[       Invite a partner       ]]   │
│ [   I have a code               ]    │
├──────────────────────────────────────┤
│ I'M PARTNER FOR                      │
│   Nobody yet.                        │
├──────────────────────────────────────┤
│ ○ Home    ▣ Partner    ○ Settings    │
└──────────────────────────────────────┘
```

**Supporter variant** (2026-12-05, ON-8): when the user has no partner but supports someone, the top card reads "You're supporting Alex. Want a partner for yourself? Invite ›" and "I'M PARTNER FOR" lists Alex.

#### P1-InvitePending
```text
┌── P1-InvitePending ──────────────────┐
│ Partner                              │
├──────────────────────────────────────┤
│ MY PARTNER                           │
│   Invite sent · K7P2-XQ9M            │
│   Expires tomorrow 14:02             │
│   [ Share again ]  [ Cancel ]        │
├──────────────────────────────────────┤
│ I'M PARTNER FOR                      │
│   Nobody yet.                        │
└──────────────────────────────────────┘
```

#### P1-Paired
```text
┌── P1-Paired ─────────────────────────┐
│ Partner                              │
├──────────────────────────────────────┤
│ MY PARTNER                           │
│   Sam · since 1 Dec            ›     │
│   Sees: levels, streaks, states      │
├──────────────────────────────────────┤
│ I'M PARTNER FOR                      │
│   Jo · 2 modules · ✓ ok        ›     │
│   Kim · ! 1 alert              ›     │
├──────────────────────────────────────┤
│   Unpair ›                           │
└──────────────────────────────────────┘
```

#### P1-Mutual
```text
┌── P1-Mutual ─────────────────────────┐
│ Partner                              │
├──────────────────────────────────────┤
│ MY PARTNER                           │
│   Sam · mutual ⇄               ›     │
├──────────────────────────────────────┤
│ I'M PARTNER FOR                      │
│   Sam · ⇄ · ✓ ok               ›     │
│   You look out for each other.       │
└──────────────────────────────────────┘
```

#### P1-NotificationsOff
```text
┌── P1-NotificationsOff ───────────────┐
│ Partner                              │
│ ✕ Notifications are off. Jo's   ✕    │
│ ✕ unlock requests and alerts    ✕    │
│ ✕ won't reach you in time.      ✕    │
│ [ Open Settings ]                    │
├──────────────────────────────────────┤
│ I'M PARTNER FOR                      │
│   Jo · 2 modules · ✓ ok        ›     │
└──────────────────────────────────────┘
```
This banner is persistent and cannot be dismissed while the user is someone's partner (ON-7).

#### P1-AskedBack
Added 2026-12-12 (PA-7, ✅ owner). Seen by the **partner** (here Sam, partner for Alex, with no partner of his own) after tapping "Ask Alex to be my partner too". Before that, the same place shows the button **[ Ask Alex to be my partner too ]** under the "MY PARTNER" heading (also on P5). The button is hidden while Sam has a partner. Every P1 state shows the **Requests** row with its count when something is open (UR-7); the Partner tab badge counts only items to answer.
```text
┌── P1-AskedBack ──────────────────────┐
│ Partner                              │
├──────────────────────────────────────┤
│ Requests (1)                   ›     │
├──────────────────────────────────────┤
│ MY PARTNER                           │
│   You asked Alex to be your          │
│   partner too · 14:02                │
│   Waiting for Alex. Ends in 7 days.  │
│   [ Cancel request ]                 │
├──────────────────────────────────────┤
│ I'M PARTNER FOR                      │
│   Alex · 2 modules · ✓ ok      ›     │
└──────────────────────────────────────┘
```
Declined → "Alex said no for now. You can ask again later." Expired → "No answer from Alex. You can ask again." Accepted → P1-Mutual.

### P2 · Sign in at pairing
- **Purpose:** create an account only when pairing starts.
- **Stories:** ON-5, PR-2, PR-4.
- **Live build (since build 6, ✅ Decided 2026-12-10, owner):** Sign in with Apple only. The email field, "Send link", `P2-EmailSent` and `P2-LinkExpired` are hidden ([[03 Tech Architecture]]).
- **Components:**
  - the Apple-styled "Continue with Apple" button (HIG);
  - an email field;
  - a "Send link" button;
  - a display-name field (1–30 characters).
- **VoiceOver:** the system Sign in with Apple button provides its own label.
- **Loading:** buttons show ⟳.
- **Error:** P2-Error and P2-LinkExpired.

#### P2-Choose
```text
┌── P2-Choose ─────────────────────────┐
│ Cancel   Sign in to pair             │
├──────────────────────────────────────┤
│   Pairing needs an account so        │
│   your partner can reach you.        │
│   We store a name and a login.       │
│   Nothing else.                      │
├──────────────────────────────────────┤
│ [[   Continue with Apple      ]]     │
├──────────────────────────────────────┤
│   or                                 │
│ [ you@example.com             ]      │
│ [         Email me a link       ]    │
└──────────────────────────────────────┘
```

#### P2-EmailSent
```text
┌── P2-EmailSent ──────────────────────┐
│ ‹ Back   Check your email            │
├──────────────────────────────────────┤
│   We sent a link to                  │
│   you@example.com.                   │
│   Open it on this iPhone. It         │
│   works once, for 1 hour.            │
├──────────────────────────────────────┤
│ [        Send again (in 60 s)   ]    │
│   Wrong address? Change it ›         │
└──────────────────────────────────────┘
```

#### P2-LinkExpired
```text
┌── P2-LinkExpired ────────────────────┐
│ ‹ Back   Sign in                     │
├──────────────────────────────────────┤
│ ✕ That link has expired or was  ✕    │
│ ✕ already used.                 ✕    │
│ [[        Send a new link       ]]   │
└──────────────────────────────────────┘
```

#### P2-DisplayName
```text
┌── P2-DisplayName ────────────────────┐
│          Your name                   │
├──────────────────────────────────────┤
│   What should your partner see?      │
│ [ Alex                        ]      │
│                            4/30      │
│   Only this name is shared. Use      │
│   a nickname if you like.            │
├──────────────────────────────────────┤
│ [[          Continue            ]]   │
└──────────────────────────────────────┘
```

#### P2-Error
```text
┌── P2-Error ──────────────────────────┐
│ Cancel   Sign in to pair             │
├──────────────────────────────────────┤
│ ✕ Couldn't sign in. Check your  ✕    │
│ ✕ connection and try again.     ✕    │
├──────────────────────────────────────┤
│ [[          Try again           ]]   │
└──────────────────────────────────────┘
```

### P3 · Invite
- **Purpose:** an 8-character code plus a universal link, valid 24 h and single use.
- **Stories:** PA-1.
- **Components:**
  - a large monospaced code with a copy button;
  - a link row;
  - the expiry;
  - a Share button (opens SYS-Share).
- **VoiceOver:**
  - "(copy)" reads "Copy code".
  - The code is read character by character ("K, 7, P, 2…").
- **Loading:** P3-Creating.
- **Error:** P3-Offline, P3-Error (added 2026-12-12) and P3-Expired.

#### P3-Creating
```text
┌── P3-Creating ───────────────────────┐
│ Cancel   Invite a partner            │
├──────────────────────────────────────┤
│            ⟳                         │
│     Making your invite…              │
└──────────────────────────────────────┘
```

#### P3-Ready
```text
┌── P3-Ready ──────────────────────────┐
│ Done     Invite a partner            │
├──────────────────────────────────────┤
│   Send this to someone you           │
│   trust:                             │
│                                      │
│        K7P2-XQ9M       (copy)        │
│                                      │
│   or the link: ungoon.app/i/…        │
│   Works once · until tomorrow        │
│   14:02                              │
├──────────────────────────────────────┤
│ [[         Share invite         ]]   │
│   A new invite cancels this one.     │
└──────────────────────────────────────┘
```
The link domain is a placeholder. The owner bought `loggout.de/.com/.store/.info` on 2026-12-10, but the app name and the link domain are not decided (brief §4).

#### P3-Expired
```text
┌── P3-Expired ────────────────────────┐
│ Done     Invite a partner            │
├──────────────────────────────────────┤
│   This invite expired.               │
│ [[      Make a new invite       ]]   │
└──────────────────────────────────────┘
```

#### P3-Offline
```text
┌── P3-Offline ────────────────────────┐
│ Cancel   Invite a partner            │
├──────────────────────────────────────┤
│ ✕ You're offline. Invites need  ✕    │
│ ✕ a connection.                 ✕    │
│ [[          Try again           ]]   │
└──────────────────────────────────────┘
```
Only when there is no connection (build 8 fix 2026-12-12: build 7 showed it for every failure).

#### P3-Error
```text
┌── P3-Error ──────────────────────────┐
│ Cancel   Invite a partner            │
├──────────────────────────────────────┤
│ ✕ Couldn't make an invite.      ✕    │
│ ✕ Try again in a moment.        ✕    │
│ [[          Try again           ]]   │
└──────────────────────────────────────┘
```
Added 2026-12-12: any failure other than "no connection" (server error, not signed in). Reached also from T2 "Sign in to pair", which now continues to P3 after the name (ON-5, build 8 fix).

### P4 · Accept invite
- **Purpose:** enter a code or open a link, then confirm.
- **Stories:** PA-2, PA-6, PA-3.
- **Components:** an 8-character code field (trimmed, auto-uppercase, no ambiguous characters), a system **Paste** button (SwiftUI `PasteButton`; the pasteboard is never read on appear), "I don't have a code yet", a Confirm card and a primary button. Also the first screen of the supporter path (FL-09b, ON-8).
- **VoiceOver:** the code field reads "Invite code, 8 characters".
- **Loading:** the button shows ⟳.
- **Error:**
  - P4-Error (one generic message for every bad-code case, partner or squad);
  - P4-RateLimited;
  - P4-Self;
  - P4-AlreadyPaired;
  - P4-PartnerCap;
  - P4-InSquad (squad code while I am already in a squad; added 2026-12-13).
- **Squad codes** (added 2026-12-13, SQ-3): the same field takes squad codes; the lookup says which kind it is and a squad code shows P4-Squad instead of P4-Confirm.

#### P4-Entry
```text
┌── P4-Entry ──────────────────────────┐
│ Cancel   Enter a code                │
├──────────────────────────────────────┤
│   Got a code from a friend?          │
│ [ K7P2-XQ__              ] [Paste]   │
│   I don't have a code yet ›          │
├──────────────────────────────────────┤
│ [[     Continue (disabled)      ]]   │
└──────────────────────────────────────┘
```
"I don't have a code yet" goes back to Home with the hint "Ask your friend to send you their code from {{APP}} › Partner". Whether SwiftUI `PasteButton` shows no paste alert is **UNVERIFIED** (device check on a TestFlight build).

#### P4-Confirm
```text
┌── P4-Confirm ────────────────────────┐
│ Cancel   Be Alex's partner?          │
├──────────────────────────────────────┤
│   You'll get Alex's unlock           │
│   requests, hard-moment messages     │
│   alerts if protection goes off.     │
│                                      │
│   You'll see levels, streaks and     │
│   states. Never apps, sites or       │
│   screenshots.                       │
├──────────────────────────────────────┤
│ [[     Yes, I'm in              ]]   │
│ [            No                 ]    │
└──────────────────────────────────────┘
```
After confirming, the app shows O7-Partner if notifications are undetermined (ON-7).

#### P4-Error
```text
┌── P4-Error ──────────────────────────┐
│ ✕ That code doesn't work. Ask   ✕    │
│ ✕ for a new one.                ✕    │
└──────────────────────────────────────┘
```
The same text covers an expired, used or unknown code, so codes cannot be enumerated (PA-2).

#### P4-RateLimited
```text
┌── P4-RateLimited ────────────────────┐
│ ✕ Too many tries. Try again at  ✕    │
│ ✕ 15:20.                        ✕    │
└──────────────────────────────────────┘
```

#### P4-Self
```text
┌── P4-Self ───────────────────────────┐
│ ✕ That's your own invite. Send  ✕    │
│ ✕ it to a friend instead.       ✕    │
└──────────────────────────────────────┘
```

#### P4-AlreadyPaired
```text
┌── P4-AlreadyPaired ──────────────────┐
│ ✕ Alex already has a partner.   ✕    │
│ ✕ They can unpair first.        ✕    │
└──────────────────────────────────────┘
```

#### P4-PartnerCap
```text
┌── P4-PartnerCap ─────────────────────┐
│ ✕ You're already partner for 5  ✕    │
│ ✕ people, the most for now.     ✕    │
└──────────────────────────────────────┘
```

#### P4-Squad
```text
┌── P4-Squad ──────────────────────────┐
│ Cancel   Join a squad?               │
├──────────────────────────────────────┤
│   Alex invites you to their squad.   │
│   YOUR SQUAD WILL SEE                │
│   · your name                        │
│   · your Weekly check-in             │
│   · one streak number, if shared     │
│   NEVER apps, sites or which vice    │
│   Everyone in the squad will know    │
│   you use {{APP}}.                   │
│ [[         Join               ]]     │
│ [          No                 ]      │
└──────────────────────────────────────┘
```
Added 2026-12-13 (SQ-3). Names only the inviter: no member count, no squad name. Expired, used, full, barred or blocked → P4-Error.

#### P4-InSquad
```text
┌── P4-InSquad ────────────────────────┐
│ ✕ You're already in a squad.    ✕    │
│ ✕ Leave it first to join        ✕    │
│ ✕ another.                      ✕    │
└──────────────────────────────────────┘
```
Added 2026-12-13 (SQ-3): one squad per user.

### P5 · Friend overview
- **Purpose:** what a partner may see about their friend, and nothing more.
- **Stories:** PA-4, ST-4, UR-6, TA-3, SO-4.
- **Components:**
  - a header (display name, last check-in, and the fixed line "You're alerted if there's no check-in for 36 h" as information, nothing to change; hidden while the friend has no module on, because no alert is sent then; P5-Empty already says "{name} hasn't turned on any modules yet.");
  - rows per module kind (on/off, LevelBadge, lock end, streak and best);
  - an open request card (opens P6);
  - recent alerts (open P7);
  - a counts card;
  - "Message them".
- **VoiceOver:** each kind row is one element ("Gambling, Lockdown until 3 March, streak 41 days, best 41").
- **Loading:** skeleton rows.
- **Offline:** cached data plus ✕.
- **Never on this screen:** app or site names, Custom labels ("Custom 1" instead), reasons, minutes.

#### P5-Loaded
```text
┌── P5-Loaded ─────────────────────────┐
│ ‹ Partner    Alex                    │
├──────────────────────────────────────┤
│   Last check-in 2 h ago              │
│   You're alerted if there's no       │
│   check-in for 36 h                  │
├──────────────────────────────────────┤
│ Gambling  LOCKDOWN ●●●  41 d (41)    │
│           until 3 Mar 2027           │
│ Gaming    COMMIT ●●○     3 d (21)    │
│ Custom 1  NUDGE ●○○      9 d (9)     │
│ Social    – off                      │
├──────────────────────────────────────┤
│ ⟳ Request: Gaming 15 min ›           │
├──────────────────────────────────────┤
│ 30 DAYS  requests 2 · ✓1 ✕0          │
│          hard moments 3              │
│ [      Message Alex             ]    │
└──────────────────────────────────────┘
```

#### P5-Stale
```text
┌── P5-Stale ──────────────────────────┐
│ ‹ Partner    Alex                    │
│ ▲ No check-in for 38 h. The app ▲    │
│ ▲ may have been removed, or the ▲    │
│ ▲ phone is off.                 ▲    │
│ [ Message Alex ]                     │
├──────────────────────────────────────┤
│   (last known state, greyed)         │
│ Gambling  LOCKDOWN ●●●  41 d         │
└──────────────────────────────────────┘
```

#### P5-OverallOnly
> [!note] Used from R2-13 (PA-8)
> Until R2-13 the partner always sees per-module levels (brief D6, ✅ 2026-12-03). From R2-13 this is the view when Alex has not agreed, or no longer agrees, to show module kinds (P10, ✅ owner 2026-12-15; layout ⚙ Wireframe proposal). Alerts and requests still arrive, worded "a module"; no kind, level, lock end or kind of change. The server leaves them out, and this phone drops any saved copy that still has them.

```text
┌── P5-OverallOnly ────────────────────┐
│ ‹ Partner    Alex                    │
├──────────────────────────────────────┤
│   Last check-in 2 h ago              │
│   You're alerted if there's no       │
│   check-in for 36 h                  │
├──────────────────────────────────────┤
│   ✓ Protected                        │
│   3 modules on · best streak 41 d    │
│   Alex shares only an overall        │
│   state.                             │
├──────────────────────────────────────┤
│ ⟳ Request: a module, 15 min ›        │
├──────────────────────────────────────┤
│ 30 DAYS  requests 2 · ✓1 ✕0          │
│          hard moments 3              │
│ [      Message Alex             ]    │
└──────────────────────────────────────┘
```

#### P5-Empty
```text
┌── P5-Empty ──────────────────────────┐
│ ‹ Partner    Alex                    │
├──────────────────────────────────────┤
│   Alex hasn't turned on any          │
│   modules yet.                       │
│ [      Message Alex             ]    │
└──────────────────────────────────────┘
```

### P6 · Request decision
- **Purpose:** the partner answers an unlock request or a Lockdown weakening request.
- **Stories:** UR-2, UR-4, LV-11, PR-5.
- **Components:**
  - a request card;
  - Approve;
  - "Approve for…" (a duration menu);
  - Deny.
- **Push actions** do the same, and require the device to be unlocked (⚙).
- **VoiceOver:** "Approve for, menu, 5, 15, 30 or 60 minutes".
- **Loading:** buttons show ⟳.
- **Error:** ✕ "Couldn't send your answer. Try again."

#### P6-Unlock
```text
┌── P6-Unlock ─────────────────────────┐
│ Close    Unlock request              │
├──────────────────────────────────────┤
│   Alex asks to unlock                │
│   Gaming for 15 min · Work           │
│   Sent 14:02 · expires 14:32         │
├──────────────────────────────────────┤
│ [[       Approve 15 min         ]]   │
│ [     Approve for… ▾            ]    │
│ [          Deny                 ]    │
├──────────────────────────────────────┤
│   You'll never see which app.        │
└──────────────────────────────────────┘
```

#### P6-Weakening
```text
┌── P6-Weakening ──────────────────────┐
│ Close    Change request              │
├──────────────────────────────────────┤
│   Alex wants to make                 │
│   Gambling less strict:              │
│   LOCKDOWN ●●● → COMMIT ●●○          │
├──────────────────────────────────────┤
│ [[          Approve             ]]   │
│ [           Deny                ]    │
│   If you don't answer, nothing       │
│   changes.                           │
└──────────────────────────────────────┘
```

**Without the friend's consent (PA-8, from R2-13; ⚙ Wireframe proposal)** P6 and the P9 row name no module, level or kind of change. Minutes, the preset reason and the times stay.

| | EN | DE |
|---|---|---|
| P6-Unlock | {name} asks to unlock a module for 15 min · Work | {name} bittet, ein Modul für 15 Min. zu entsperren · Arbeit |
| P6-Weakening | {name} asks to make a module less strict. | {name} bittet, ein Modul zu lockern. |
| Extra line on both | {name} doesn't share which module. Message them if you're unsure. | {name} teilt nicht, um welches Modul es geht. Frag nach, wenn du unsicher bist. |

#### P6-Answered
```text
┌── P6-Answered ───────────────────────┐
│ Close    Unlock request              │
├──────────────────────────────────────┤
│ ✓ You approved 15 min at 14:04. ✓    │
│   (or "Already answered on your      │
│    other device.")                   │
└──────────────────────────────────────┘
```

#### P6-Expired
```text
┌── P6-Expired ────────────────────────┐
│ Close    Unlock request              │
├──────────────────────────────────────┤
│   This request expired at 14:32      │
│   or was withdrawn. Nothing to       │
│   do.                                │
└──────────────────────────────────────┘
```

### P7 · Alerts feed
- **Purpose:** the tamper, "hard moment" and status feed, each item with "Message them". The word "SOS" is not shown (Step 3, 2026-12-05); `P7-SOS` keeps its ID.
- **Stories:** TA-1, TA-3, TA-4, TA-6, TA-7, SO-4, PA-5, PR-5.
- **Components:** feed items (an icon, the event sentence and the time) and a "Message them" button on alert-type items. The button opens SYS-Share with "Hey, saw the alert. All ok?" (⚙).
- **VoiceOver:**
  - Each item is one element.
  - "(msg)" reads "Message Alex".
- **Empty state:** P7-Empty.
- **Item content** is only the display name, event, module kind, level change and time (TA-6).
- **Without the friend's consent (PA-8, from R2-13; ⚙ Wireframe proposal)** the item has no module kind, level or kind of change, and is never left out because of that:
  - P7-Weakened, and "Safari website list was switched off" (which hints at the kind): "{name} made a module less strict." · DE "{name} hat ein Modul gelockert."
  - P7-WeakeningStarted: "{name} started a 24 h change to a module." · DE "{name} hat eine 24-h-Änderung an einem Modul gestartet." plus the "Applies …" time as today.
  - P7-SOS: always the line without a kind. The other items never carry one.

#### P7-Revoked
```text
┌── P7-Revoked ────────────────────────┐
│ ‹ Alex       Alerts                  │
├──────────────────────────────────────┤
│ ! Alex's protection was switched     │
│   off.                 09:12         │
│   [ Message Alex ]                   │
└──────────────────────────────────────┘
```

#### P7-Silent
```text
┌── P7-Silent ─────────────────────────┐
│ ! Alex's phone hasn't checked in     │
│   for 36 h. The app may have been    │
│   removed.       Wed 18:40           │
│   [ Message Alex ]                   │
└──────────────────────────────────────┘
```
Not sent when Alex's newest check-in reported no blocking turned on (TA-3, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**). Before it, Alex's own phone shows the reminder "Open {{APP}} so Sam knows you're okay." at last check-in + 30 h (TA-3a; a local notification, no app or module name).

#### P7-BackOnline
```text
┌── P7-BackOnline ─────────────────────┐
│ ✓ Alex is back online.               │
│                  Thu 07:55           │
└──────────────────────────────────────┘
```

#### P7-Restored
```text
┌── P7-Restored ───────────────────────┐
│ ✓ Alex's protection is back on.      │
│                    09:30             │
└──────────────────────────────────────┘
```

#### P7-Weakened
```text
┌── P7-Weakened ───────────────────────┐
│ ▲ Alex made Gambling less            │
│   strict: Lockdown → Commit.         │
│                Fri 14:02             │
│   [ Message Alex ]                   │
└──────────────────────────────────────┘
```

#### P7-WeakeningStarted
```text
┌── P7-WeakeningStarted ───────────────┐
│ ◷ Alex started a 24 h change:        │
│   Porn Lockdown → Commit.            │
│   Applies Fri 14:02.  Thu 14:02      │
│   [ Message Alex ]                   │
└──────────────────────────────────────┘
```

#### P7-SOS
```text
┌── P7-SOS ────────────────────────────┐
│ ♥ Alex is having a hard moment.      │
│                    22:41             │
│ [[        Message Alex          ]]   │
└──────────────────────────────────────┘
```

#### P7-Unpaired
```text
┌── P7-Unpaired ───────────────────────┐
│ ! Sam unpaired from you. You no      │
│   longer see their modules or        │
│   alerts.          Sat 10:15         │
└──────────────────────────────────────┘
```
PA-5 (✅ Decided 2026-12-04): a tamper-style item with the name and the time only; the same sentence is the push. **✅ Decided 2026-12-04 (owner):** the in-app content of P7-Unpaired moves to the Home card **M1-UnpairedCard** (shown once to whoever did not unpair, "Got it" dismisses it); there is no P7 feed row for unpairing, and no "Message {name}" (the pairing has ended).

#### P7-Empty
```text
┌── P7-Empty ──────────────────────────┐
│ ‹ Alex       Alerts                  │
├──────────────────────────────────────┤
│   No alerts. Quiet is good.          │
└──────────────────────────────────────┘
```

### P8 · Unpair
- **Purpose:** end a pairing. ✅ Decided 2026-12-04: always allowed and immediate for either side at every level, with a plain confirm; no LV-11 gate. The other person gets a tamper-style alert (name and time only) and a one-time Home card (M1-UnpairedCard).
- **Stories:** PA-5, LV-12.
- **Components:** a confirm sheet, a destructive button, an explanation, and info banners (never a gate).
- **VoiceOver:** the destructive button reads "Unpair from Sam, button".
- **Loading:** ⟳.
- **Error:** ✕ "Couldn't unpair. Try again."

#### P8-Immediate
```text
┌── P8-Immediate ──────────────────────┐
│ Cancel   Unpair from Sam?            │
├──────────────────────────────────────┤
│   Sam will be told that you          │
│   unpaired. They won't get your      │
│   requests or alerts any more. You   │
│   can pair again later.              │
├──────────────────────────────────────┤
│ [[       Unpair (red)           ]]   │
└──────────────────────────────────────┘
```
Either side, no module at Lockdown without a lock period.

#### P8-Lockdown
```text
┌── P8-Lockdown ───────────────────────┐
│ Cancel   Unpair from Sam?            │
├──────────────────────────────────────┤
│   Sam will be told that you          │
│   unpaired. They won't get your      │
│   requests or alerts any more. You   │
│   can pair again later.              │
│ ⓘ Porn stays at Lockdown.            │
│   Without a partner nobody can       │
│   approve an unlock, and the next    │
│   change needs a lock period or a    │
│   lower level.                       │
├──────────────────────────────────────┤
│ [[       Unpair (red)           ]]   │
└──────────────────────────────────────┘
```
Information only, never a gate (LV-12). Build 7 (phone test 2026-12-12) left out part of this text; build 8 shows it as drawn. When a pending 24 h change can no longer apply without a partner, a second info line says so: "Unpairing cancels the pending change to Porn." Open requests to Sam are cleared.

#### P8-Error
```text
┌── P8-Error ──────────────────────────┐
│ Cancel   Unpair from Sam?            │
├──────────────────────────────────────┤
│   Sam will be told that you …        │
│ ✕ Couldn't unpair. Try again.   ✕    │
├──────────────────────────────────────┤
│ [[       Unpair (red)           ]]   │
└──────────────────────────────────────┘
```
Offline or server error: nothing changed, the pairing is still active.

#### P8-Done
```text
┌── P8-Done ───────────────────────────┐
│ Partner                              │
│ ✓ You're no longer paired with  ✓    │
│ ✓ Sam. They were told.          ✓    │
├──────────────────────────────────────┤
│ [[       Invite a partner       ]]   │
└──────────────────────────────────────┘
```

### P9 · Requests
- **Purpose:** one list of everything waiting: requests I must answer and my own open requests. Added 2026-12-12 (UR-7, PA-7, ✅ owner).
- **Stories:** UR-7, PA-7, UR-2, UR-4, LV-11, PR-1.
- **Reached from:** the "Requests" row on P1 (every state, when something is open) and pushes about requests; the Partner tab shows a **badge** with the number of items to answer (my own waiting requests do not count).
- **Components:** two sections, "TO ANSWER" and "MINE"; rows with name, module kind, minutes or level change and expiry; tap → P6-Unlock / P6-Weakening (partner) or S9 / M7-Sent (mine); partner-back rows have Accept / Decline inline.
- **VoiceOver:** each row reads in full, e.g. "Alex asks to unlock Gaming for 15 minutes, expires 14:32, button".
- **Loading:** ⟳ while it refreshes; a push refreshes it at once.
- **Offline:** P9-Offline.

#### P9-List
```text
┌── P9-List ───────────────────────────┐
│ ‹ Partner   Requests                 │
├──────────────────────────────────────┤
│ TO ANSWER                            │
│   Alex · Gaming · 15 min       ›     │
│   expires 14:32                      │
│   Kim · Gambling ●●● → ●●○     ›     │
│   change request                     │
├──────────────────────────────────────┤
│ MINE                                 │
│   Social · 15 min · waiting    ›     │
│   for Sam · expires 14:40            │
└──────────────────────────────────────┘
```
Never an app, site, Custom label or typed reason; only what P6 already shows (PR-1).

#### P9-PartnerBack
```text
┌── P9-PartnerBack ────────────────────┐
│ ‹ Partner   Requests                 │
├──────────────────────────────────────┤
│ TO ANSWER                            │
│   Sam asks you to be his             │
│   partner too.                       │
│   You'd get his unlock requests      │
│   and alerts. Nothing changes for    │
│   your own modules.                  │
│ [[           Accept             ]]   │
│ [           Decline             ]    │
└──────────────────────────────────────┘
```
Accept → P1-Mutual on both phones. Refused at Accept if Sam already has a partner or the user is already partner for 5 (`P4-AlreadyPaired` / `P4-PartnerCap` wording). Gone when it expires (7 days), Sam cancels, or the two unpair.

#### P9-Empty
```text
┌── P9-Empty ──────────────────────────┐
│ ‹ Partner   Requests                 │
├──────────────────────────────────────┤
│   Nothing waiting.                   │
│   Requests from Sam and your own     │
│   show up here.                      │
└──────────────────────────────────────┘
```

#### P9-Offline
```text
┌── P9-Offline ────────────────────────┐
│ ‹ Partner   Requests                 │
│ ✕ You're offline. This list may ✕    │
│ ✕ be out of date.               ✕    │
├──────────────────────────────────────┤
│ TO ANSWER                            │
│   Alex · Gaming · 15 min       ›     │
└──────────────────────────────────────┘
```
Answering needs a connection (P6 error pattern).

### P10 · Show module kinds
- **Purpose:** an explicit, separate consent before any module kind reaches the partner. Added 2026-12-15 (PA-8; **✅ owner 2026-12-15:** asked before pairing, asked once more per new kind, overall state without it, switch in T7; **⚙ Wireframe proposal** for layout and copy).
- **Stories:** PA-8, PA-4, PA-7, PR-5.
- **Reached from:** P1 "Invite partner" after sign-in and before P3, and P1 "Ask {name} to be my partner too" (`P10-Ask`); once after the update for people already paired (`P10-Ask`); the T7 switch turned on (`P10-Ask`); a module of a new kind added while consent is on (`P10-NewKind`).
- **Components:** a sheet with the kind list (kind + LevelBadge, every module that would be shared, on or off), the explanation, two **equal** buttons (same style and size; neither pre-selected). P10-Ask has no close button; swiping it away counts as no answer (= not shown). P10-NewKind cannot be swiped away.
- **VoiceOver:** the list reads "Sam would see: Gambling, Lockdown. Porn, Commit."
- **Error / offline:** inviting or asking back: the banner "Couldn't save it. Try again." on the sheet; no invite or request is made until the choice is stored. Elsewhere the sheet closes, the answer is kept on the phone and retried; until it is stored the partner sees only the overall state.

#### P10-Ask
```text
┌── P10-Ask ───────────────────────────┐
│   Show your module kinds to          │
│   your partner?                      │
├──────────────────────────────────────┤
│   Your partner would see:            │
│     Gambling   LOCKDOWN ●●●          │
│     Porn       COMMIT ●●○            │
│   A module's kind can show what      │
│   you're working on. You can stop    │
│   this any time in Settings ›        │
│   Privacy.                           │
│   Without it, your partner sees      │
│   only an overall state. Alerts      │
│   and requests still get through.    │
├──────────────────────────────────────┤
│ [     Show module kinds         ]    │
│ [     Don't show kinds          ]    │
└──────────────────────────────────────┘
```
Before any partner is known the text says "your partner"; in every other case it names them. When inviting, either answer goes on to P3 (or sends the PA-7 request).

| Text | EN | DE |
|---|---|---|
| Title, no name yet | Show your module kinds to your partner? | Deinem Partner deine Modularten zeigen? |
| Title, with name | Show your module kinds to {partner}? | {partner} deine Modularten zeigen? |
| List lead | Your partner would see: / {partner} would see: | Dein Partner würde sehen: / {partner} würde sehen: |
| List, no module yet | No modules yet. We'll ask again before the first one is shown. | Noch keine Module. Wir fragen nochmals, bevor das erste gezeigt wird. |
| Meaning | A module's kind can show what you're working on. You can stop this any time in Settings › Privacy. | Die Art eines Moduls kann zeigen, woran du arbeitest. Du kannst das jederzeit unter Einstellungen › Datenschutz und Info ausschalten. |
| Without it | Without it, your partner sees only an overall state. Alerts and requests still get through. / Without it, {partner} sees only an overall state. Alerts and requests still get through. | Ohne Zustimmung sieht dein Partner nur einen Gesamtstatus. Warnungen und Anfragen kommen trotzdem an. / Ohne Zustimmung sieht {partner} nur einen Gesamtstatus. Warnungen und Anfragen kommen trotzdem an. |
| List row for a kind without a module here, when already paired | {kind} (earlier requests and alerts) | {kind} (frühere Anfragen und Warnungen) |
| While saving | Saving… | Wird gespeichert … |
| Extra line when already paired (after the update, or from T7) | This also covers requests and alerts since you paired. | Das gilt auch für Anfragen und Warnungen seit eurer Verbindung. |
| First line after the update only | New: {partner} sees your module kinds only if you agree. Right now {partner} sees only an overall state. | Neu: {partner} sieht deine Modularten nur, wenn du zustimmst. Im Moment sieht {partner} nur einen Gesamtstatus. |
| Button yes | Show module kinds | Modularten zeigen |
| Button no | Don't show kinds | Arten nicht zeigen |
| Error | Couldn't save it. Try again. | Speichern hat nicht geklappt. Versuch es nochmals. |

#### P10-NewKind
```text
┌── P10-NewKind ───────────────────────┐
│   Show "Gaming" to Sam too?          │
├──────────────────────────────────────┤
│   You added a new kind of module.    │
│   If you agree, Sam sees its kind    │
│   and level, never apps or sites.    │
│   "Stop showing kinds" hides the     │
│   kinds of all your modules.         │
├──────────────────────────────────────┤
│ [            Show               ]    │
│ [     Stop showing kinds        ]    │
└──────────────────────────────────────┘
```
Once per kind; several new kinds at once share one sheet ("Gaming" and "Porn"). The module already protects; only showing it waits. Until the answer, Sam sees the overall state (P5-OverallOnly). "Custom" counts as one kind and its name is never shown.

| Text | EN | DE |
|---|---|---|
| Title | Show "{kind}" to {partner} too? | {partner} auch «{kind}» zeigen? |
| Body | You added a new kind of module. If you agree, {partner} sees its kind and level, never apps or sites. | Du hast eine neue Modulart hinzugefügt. Wenn du zustimmst, sieht {partner} Art und Stufe, nie Apps oder Websites. |
| Body, kind without a module here | Earlier requests and alerts name this kind. If you agree, {partner} sees it there, never apps or sites. | Frühere Anfragen und Warnungen nennen diese Art. Wenn du zustimmst, sieht {partner} sie dort, nie Apps oder Websites. |
| What no means | "Stop showing kinds" hides the kinds of all your modules. | «Keine Arten mehr zeigen» blendet die Arten aller deiner Module aus. |
| Button yes | Show | Zeigen |
| Button no | Stop showing kinds | Keine Arten mehr zeigen |

---

## 7a. K · Squads (added 2026-12-13)

> [!success] ✅ Decided 2026-12-13 (owner): Squads in v1.0, free, no separate age gate
> Drawn from [[05 User Flows]] block K and FL-11, [[04 PRD]] F6b (SQ-1 … SQ-16) and [[11 Squads]]. There is **no** age-confirm screen (the design pass's K2-AgeConfirm is dropped). Group challenges are not drawn (not in v1.0).

All K screens show only **display names, roles, Weekly check-in states, a mood if shared, kind-free streak numbers and week counts** (SQ-5, PR-1). Never a module kind, level, app, site or time of day. Every network-backed screen uses the loading, offline and error patterns from §2.1.

### K1 · Squad home
- **Purpose:** the squad at a glance and this week's Weekly check-in.
- **Stories:** SQ-1, SQ-4, SQ-5, SQ-6, SQ-7, SQ-8, SQ-13.
- **Reached from:** P1's Squad section, T1's "Squad" row, every squad push (one squad per user, so no id).
- **Components:**
  - a header ("{owner}'s squad", member count, "Squad streak: {n} weeks");
  - a "Do your Weekly check-in" card (→ K4) until I answered this week;
  - member rows (name, role, ✓ / not yet, mood if revealed, streak number or "—", the encouragement line);
  - Invite (→ K3) and a gear (→ K6).
- **VoiceOver:** a member row reads in full, e.g. "Jo, member, checked in this week, good week, streak 12 days"; a hidden mood reads "answer hidden until you check in".
- **Loading:** rows show ⟳. **Offline:** K1-Offline.
- **Never shown:** module kinds, levels, protection state, unlocks, alerts, times of day (SQ-5).
- **Live (✅ owner 2026-12-15):** K1 loads the current state from `squad_overview()` on open, pull to refresh and push tap; a friend's ✓, shared mood or encouragement line appears as soon as it is stored. There is no "as of 18:00" label: only squad pushes wait for the daily digest.

#### K1-None
```text
┌── K1-None ───────────────────────────┐
│ Squad                                │
├──────────────────────────────────────┤
│   A few friends, one small weekly    │
│   ritual. They see your check-in and │
│   one streak number. Never apps,     │
│   sites or which vice.               │
│ [[      Start a squad          ]]    │
│ [    Join with a code         ]      │
└──────────────────────────────────────┘
```
"Start a squad" → K2-Explain; "Join with a code" → P4-Entry.

#### K1-Forming
```text
┌── K1-Forming ────────────────────────┐
│ ‹ Partner   Alex's squad             │
├──────────────────────────────────────┤
│   2 of at least 3 people             │
│   Alex (owner)                       │
│   Sam                                │
├──────────────────────────────────────┤
│   Your squad starts at 3.            │
│ [[     Invite 1 more           ]]    │
└──────────────────────────────────────┘
```
No stats while Forming (SQ-4). Any member may invite (SQ-2).

#### K1-Active
```text
┌── K1-Active ─────────────────────────┐
│ ‹ Partner   Alex's squad      ⚙      │
│   4 people · Squad streak: 3 weeks   │
├──────────────────────────────────────┤
│   Do your Weekly check-in    ›       │
├──────────────────────────────────────┤
│   Alex (owner) · you    ✓ · 12 d     │
│   Jo         ✓ Good       · 30 d     │
│   Kim        not yet      · —        │
│   Sam        ✓ hidden     · 5 d      │
│     could use some encouragement     │
│     this week                        │
├──────────────────────────────────────┤
│ [     Invite                  ]      │
└──────────────────────────────────────┘
```
Moods show only after I answered this week ("hidden" until then). "—" = no streak shared, or older than 7 days. "d" = days (overall streak, no module kind). The encouragement line shows only for an opted-in Rough answer (SQ-8).

#### K1-WeekComplete
```text
┌── K1-WeekComplete ───────────────────┐
│ ‹ Partner   Alex's squad      ⚙      │
├──────────────────────────────────────┤
│   Everyone checked in.               │
│   4 weeks in a row.                  │
│ [[          Nice            ]]       │
└──────────────────────────────────────┘
```
Shown once after a completed week (SQ-7). With Reduce Motion on, no animation.

#### K1-Removed
```text
┌── K1-Removed ────────────────────────┐
│ Squad                                │
├──────────────────────────────────────┤
│   You're no longer in this squad.    │
│ [[         Got it             ]]     │
└──────────────────────────────────────┘
```
Neutral wording; no reason, no name (SQ-11). "Got it" → K1-None.

#### K1-Offline
```text
┌── K1-Offline ────────────────────────┐
│ ‹ Partner   Alex's squad      ⚙      │
│ ✕ You're offline. This may be   ✕    │
│ ✕ out of date.                  ✕    │
├──────────────────────────────────────┤
│   Jo         ✓ Good       · 30 d     │
└──────────────────────────────────────┘
```
Cached view; check-in and cheers are queued or wait for a connection.

#### K1-Error
```text
┌── K1-Error ──────────────────────────┐
│ ‹ Partner   Squad                    │
├──────────────────────────────────────┤
│ ✕ Couldn't load your squad.     ✕    │
│ [[        Try again           ]]     │
└──────────────────────────────────────┘
```

### K2 · Start a squad
- **Purpose:** say plainly what a squad shares, then create it.
- **Stories:** SQ-1, SQ-5, ON-5.
- **Components:** the shared-data list (same source as T7), two honest lines, a primary button.
- **VoiceOver:** the list reads as a list ("What your squad sees, 4 items").

#### K2-Explain
```text
┌── K2-Explain ────────────────────────┐
│ Cancel   Start a squad               │
├──────────────────────────────────────┤
│   YOUR SQUAD SEES                    │
│   · your name                        │
│   · your Weekly check-in             │
│   · your answer, if you share it     │
│   · one streak number, if shared     │
│   NEVER apps, sites or which vice    │
├──────────────────────────────────────┤
│   Everyone in your squad will know   │
│   you use {{APP}}.                   │
│   Your streak can show that a        │
│   relapse happened, never which      │
│   vice.                              │
│ [[      Start a squad          ]]    │
└──────────────────────────────────────┘
```
No age question (✅ owner 2026-12-13). No squad name field.

#### K2-NeedsAccount
```text
┌── K2-NeedsAccount ───────────────────┐
│ Cancel   Start a squad               │
├──────────────────────────────────────┤
│   A squad needs an account, so       │
│   your friends can find you.         │
│ [[     Sign in to continue     ]]    │
└──────────────────────────────────────┘
```
→ P2, then back to K2-Explain (ON-5).

#### K2-Creating
```text
┌── K2-Creating ───────────────────────┐
│ Cancel   Start a squad               │
├──────────────────────────────────────┤
│   ⟳ Starting your squad…             │
└──────────────────────────────────────┘
```
Success → K1-Forming; failure → K1-Error.

### K3 · Squad invite
- **Purpose:** a clone of P3 for a squad.
- **Stories:** SQ-2.
- **Components:** the code, the link, the expiry, "Share", "New code".

#### K3-Ready
```text
┌── K3-Ready ──────────────────────────┐
│ ‹ Squad   Invite to the squad        │
├──────────────────────────────────────┤
│   K7P2-XQ9M                          │
│   Works once · expires tomorrow      │
│   14:02                              │
│ [[          Share             ]]     │
└──────────────────────────────────────┘
```
The share text holds only the code, the link and my display name. The invite link host is the P3 placeholder until the name and domain are decided (W-Q7, [[10 Round 2 to release]] R2-6).

#### K3-Expired
```text
┌── K3-Expired ────────────────────────┐
│ ‹ Squad   Invite to the squad        │
├──────────────────────────────────────┤
│   This code has expired.             │
│ [[        New code            ]]     │
└──────────────────────────────────────┘
```

#### K3-Full
```text
┌── K3-Full ───────────────────────────┐
│ ‹ Squad   Invite to the squad        │
├──────────────────────────────────────┤
│   Your squad is full: 8 people,      │
│   counting open invites.             │
└──────────────────────────────────────┘
```
Open codes count toward 8 until they expire or are used (SQ-2).

#### K3-Offline
```text
┌── K3-Offline ────────────────────────┐
│ ‹ Squad   Invite to the squad        │
│ ✕ You're offline.               ✕    │
└──────────────────────────────────────┘
```

#### K3-Error
```text
┌── K3-Error ──────────────────────────┐
│ ‹ Squad   Invite to the squad        │
│ ✕ Couldn't make an invite.      ✕    │
│ ✕ Try again.                    ✕    │
└──────────────────────────────────────┘
```

### K4 · Weekly check-in sheet
- **Purpose:** one small answer per week.
- **Stories:** SQ-6, SQ-8.
- **Components:** four large answer buttons, a confirm line built from my sharing switches, a one-time share offer.
- **VoiceOver:** "Good week, button"; the confirm line is read before the Save button.
- **Name:** always "**Weekly** check-in", never "check-in" alone (TA-3's 36 h check-in is different).

#### K4-Ask
```text
┌── K4-Ask ────────────────────────────┐
│ Cancel   Weekly check-in             │
├──────────────────────────────────────┤
│   How was your week?                 │
│ [        Good                 ]      │
│ [        Mixed                ]      │
│ [        Rough                ]      │
│ [    Just checking in         ]      │
└──────────────────────────────────────┘
```

#### K4-Confirm
```text
┌── K4-Confirm ────────────────────────┐
│ Cancel   Weekly check-in             │
├──────────────────────────────────────┤
│   Your squad will see:               │
│   you checked in this week.          │
│ [[          Save            ]]       │
└──────────────────────────────────────┘
```
With "Let my squad see my weekly answer" on: "Your squad will see: you checked in, Rough." plus, for Rough, "They'll see it on the squad screen and get one notification this evening." (changed 2026-12-15: the squad screen is live, ✅ owner; was "They'll be told once this evening.")

#### K4-Done
```text
┌── K4-Done ───────────────────────────┐
│ Weekly check-in                      │
├──────────────────────────────────────┤
│   Done for this week.                │
│   Let your squad see how your        │
│   week went?                         │
│ [[           Yes             ]]      │
│ [         Not now             ]      │
└──────────────────────────────────────┘
```
The share offer appears once (D5 in [[11 Squads]]); later it is only in K6. My own answer stays on this phone either way.

### K5 · Member sheet
- **Purpose:** what I can do for or about one member.
- **Stories:** SQ-9, SQ-11, SQ-12.
- **Components:** Cheer, Block, Report; Remove for the owner. My own row opens no sheet.

#### K5-Default
```text
┌── K5-Default ────────────────────────┐
│ Jo                                   │
├──────────────────────────────────────┤
│ [[          Cheer             ]]     │
│ [          Report             ]      │
│ [          Block              ]      │
│ [       Remove (owner)        ]      │
└──────────────────────────────────────┘
```
"Remove" is shown only to the owner. Report opens Mail with opaque ids only.

#### K5-CheerSent
```text
┌── K5-CheerSent ──────────────────────┐
│ Jo                                   │
├──────────────────────────────────────┤
│   Cheer sent. Jo gets it this        │
│   evening.                           │
└──────────────────────────────────────┘
```
Delivered in the 18:00 digest (SQ-9).

#### K5-CheerLimit
```text
┌── K5-CheerLimit ─────────────────────┐
│ Jo                                   │
├──────────────────────────────────────┤
│   You already cheered Jo today.      │
└──────────────────────────────────────┘
```

#### K5-ConfirmRemove
```text
┌── K5-ConfirmRemove ──────────────────┐
│ Remove Jo?                           │
├──────────────────────────────────────┤
│   Jo can't rejoin this squad for     │
│   30 days.                           │
│ [[    Remove (destructive)    ]]     │
│ [          Cancel             ]      │
└──────────────────────────────────────┘
```

#### K5-ConfirmBlock
```text
┌── K5-ConfirmBlock ───────────────────┐
│ Block Jo?                            │
├──────────────────────────────────────┤
│   You can't be in a squad            │
│   together. Jo isn't told.           │
│ [[    Block (destructive)     ]]     │
│ [          Cancel             ]      │
└──────────────────────────────────────┘
```
After blocking, the sheet offers "Leave the squad" (SQ-12).

### K6 · Squad settings
- **Purpose:** my sharing switches, what is shared, Leave, Report.
- **Stories:** SQ-8, SQ-10, SQ-13.
- **VoiceOver:** each switch reads its full sentence and state.

#### K6-Default
```text
┌── K6-Default ────────────────────────┐
│ ‹ Squad   Squad settings             │
├──────────────────────────────────────┤
│   Share my streak            [ON ]   │
│   Let my squad see my weekly         │
│   answer. A Rough answer shows on    │
│   the squad screen and sends them    │
│   one notification that      [OFF]   │
│   evening.                           │
├──────────────────────────────────────┤
│   What your squad sees       ›       │
├──────────────────────────────────────┤
│   Report a problem           ›       │
│   Leave the squad            ›       │
└──────────────────────────────────────┘
```
Turning the answer switch off clears my stored mood for this and last week at once (SQ-8). Copy changed 2026-12-15 for the live squad screen (✅ owner; was "A Rough answer tells them once that evening.").

#### K6-ConfirmLeave
```text
┌── K6-ConfirmLeave ───────────────────┐
│ Leave Alex's squad?                  │
├──────────────────────────────────────┤
│   You can rejoin only with a new     │
│   code.                              │
│ [[    Leave (destructive)     ]]     │
│ [          Cancel             ]      │
└──────────────────────────────────────┘
```
Silent: nobody gets a push (SQ-10).

#### K6-ConfirmLeaveOwner
```text
┌── K6-ConfirmLeaveOwner ──────────────┐
│ Leave your squad?                    │
├──────────────────────────────────────┤
│   Jo becomes owner.                  │
│ [[    Leave (destructive)     ]]     │
│ [          Cancel             ]      │
└──────────────────────────────────────┘
```
As the last member: "The squad ends." instead of the owner line.

---

## 8. X · Get help (was "SOS")

X1–X3 are full-screen covers. They work offline, and only X5 needs the network (SO-2). Redrawn 2026-12-05 (Step 3).

### X1 · Get help
- **Purpose:** the **one** help screen, from every entry (M1, M2, M7, T1, every block screen). It says in one line what it is for and offers four blocks. Block 0 appears only from a block screen (`X1-Shield-*`) or M7; the other entries give `X1-Home-Paired` / `X1-Home-Solo`.
- **Stories:** SO-1, SO-2, SO-3, SO-4, SO-5, LV-2…LV-7, LV-11, UR-1, PR-2.
- **Components:**
  - title "Get help" and the purpose line "A strong urge feels urgent, but it rises and falls. Pick one thing below. You can close this any time.";
  - **block 0** — the context card (shield or "Lower the level"); only from a block screen or M7;
  - **block 1** — "Get through the urge · 10 min" → X2, with the sub-line "Breathe along while the urge rises and falls. You don't have to fight it, just don't act on it yet.";
  - **block 2** — "Remember why": the first line of the why note plus **one thumbnail** (from a block screen, that module's own media first, else the general why's; none if there is no media), tappable → X4; the thumbnail → `X4-Viewer` (Step 6, 2026-12-05). Nothing autoplays;
  - **block 3** — "Reach someone": "Message {partner}" with the disclosure "{partner} gets: '{name} is having a hard moment.' Nothing else." (or "Add a partner"), then HelplineRows ordered by context (Gambling block or Gambling M2 / M7 → SOS Spielsucht first; otherwise 143 first), then the footer "{{APP}} isn't a crisis service. In danger right now? Call 144 or 112.";
  - a close button.
- **Helpline rows** (from bundled `helplines.json` v2 with a `checked` date; **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**, all listed lines): SOS Spielsucht 0800 040 080 "Gambling. 24 h, free, anonymous." · Die Dargebotene Hand 143 "Talk to someone about anything, day and night. Anonymous." (Call · Chat · Write; English line 0800 143 000, 18–23 h) · Pro Juventute 147 "For young people. Free and confidential, around the clock." (Call · WhatsApp · Write) · SafeZone.ch "Prefer to write? Free, anonymous addiction counselling online. Reply within 3 working days." (Write). No Spielsperre line until that flow exists.
- **VoiceOver:**
  - "(x)" reads "Close Get help".
  - Order: block 0, the urge guide, why, partner, helplines, footer.
- **Reduce Motion:** no pulsing animation.
- **Loading:** none. **Error:** helplines fail to load → only the footer plus "Helplines couldn't load" (fails closed).
- **Privacy:** where X1 was opened from, helpline taps and the urge answers never leave the phone (PR-2).

#### Shield entry states (Step 1, 2026-12-05)
Every `X1-Shield-*` box has the same title, purpose line and blocks 1–3 as `X1-Home-Paired` / `X1-Home-Solo` (drawn below; shortened in these boxes): "Get through the urge · 10 min" → X2, "Remember why" → X4, and "Reach someone" with the partner, the helplines for **every** module (SOS Spielsucht first from a Gambling block) and the emergency footer. Only block 0 differs. Title of the top card says plainly what it does ("Open {Module} after a pause"; App Review note, [[07 Improvement Round 1]] shared conventions). One `#Preview` per state.

#### X1-Shield-Nudge
```text
┌── X1-Shield-Nudge ───────────────────┐
│ (x)                                  │
├──────────────────────────────────────┤
│   Open Social after a pause          │
│ [[   Pause, then open          ]]    │
│   6 opens left today.                │
├──────────────────────────────────────┤
│ [ Get through the urge · 10 min ]    │
│ [        Remember why           ]    │
│   … Reach someone (as X1-Home-*)     │
└──────────────────────────────────────┘
```
→ S10-Breathing. The number comes from the daily cap in `RuleConstants`.

#### X1-Shield-CapReached
```text
┌── X1-Shield-CapReached ──────────────┐
│ (x)                                  │
├──────────────────────────────────────┤
│   No opens left today.               │
│   It resets at midnight.             │
├──────────────────────────────────────┤
│ [ Get through the urge · 10 min ]    │
│ [        Remember why           ]    │
│   … Reach someone (as X1-Home-*)     │
└──────────────────────────────────────┘
```
No open button.

#### X1-Shield-Commit
```text
┌── X1-Shield-Commit ──────────────────┐
│ (x)                                  │
├──────────────────────────────────────┤
│   Open Gaming after a wait           │
│   Wait 2 min, then write one         │
│   sentence. Then it opens for        │
│   10 min.                            │
│ [[      Start the wait         ]]    │
├──────────────────────────────────────┤
│ [ Get through the urge · 10 min ]    │
│ [        Remember why           ]    │
│   … Reach someone (as X1-Home-*)     │
└──────────────────────────────────────┘
```
→ S6-Cooling.

#### X1-Shield-Lockdown-Paired
```text
┌── X1-Shield-Lockdown-Paired ─────────┐
│ (x)                                  │
├──────────────────────────────────────┤
│   Porn is locked                     │
│ [  Ask Sam to open it          ]     │
├──────────────────────────────────────┤
│ [ Get through the urge · 10 min ]    │
│ [        Remember why           ]    │
│   … Reach someone (as X1-Home-*)     │
└──────────────────────────────────────┘
```
The card opens S8-Compose. It was disabled until Step 2D; live since build 6 (Step 2D done 2026-12-13).

#### X1-Shield-Lockdown-Solo
```text
┌── X1-Shield-Lockdown-Solo ───────────┐
│ (x)                                  │
├──────────────────────────────────────┤
│   Porn is locked                     │
│   No partner and no lock period.     │
│   Lower the level: 24 h wait ›       │
├──────────────────────────────────────┤
│ [ Get through the urge · 10 min ]    │
│ [        Remember why           ]    │
│   … Reach someone (as X1-Home-*)     │
└──────────────────────────────────────┘
```

#### X1-Shield-LockActive
```text
┌── X1-Shield-LockActive ──────────────┐
│ (x)                                  │
├──────────────────────────────────────┤
│   Gambling is locked                 │
│   Locked until 3 Mar, 14:00.         │
│   There is no way to open it.        │
├──────────────────────────────────────┤
│ [ Get through the urge · 10 min ]    │
│ [        Remember why           ]    │
│   … Reach someone (as X1-Home-*)     │
└──────────────────────────────────────┘
```
With a partner, the disabled "Ask Sam to open it" card from X1-Shield-Lockdown-Paired is shown too (a timed unlock is allowed during a lock period, FL-05).

#### X1-Shield-Open
```text
┌── X1-Shield-Open ────────────────────┐
│ (x)                                  │
├──────────────────────────────────────┤
│   Social is open until 14:13.        │
│   Open it from your Home Screen.     │
├──────────────────────────────────────┤
│ [ Get through the urge · 10 min ]    │
│ [        Remember why           ]    │
│   … Reach someone (as X1-Home-*)     │
└──────────────────────────────────────┘
```
Shown only when **this** target is open (the open lifted it, or the whole module). A second app or site of the same module is still blocked during the open and gets X1-Shield-OpenToo.

#### X1-Shield-OpenToo
```text
┌── X1-Shield-OpenToo ─────────────────┐
│ (x)                                  │
├──────────────────────────────────────┤
│   Social is open until 14:13         │
│   This one is still blocked. You can │
│   open it too, until the same time.  │
│ [[   Open it too (until 14:13)   ]]  │
├──────────────────────────────────────┤
│ [ Get through the urge · 10 min ]    │
│ [        Remember why           ]    │
│   … Reach someone (as X1-Home-*)     │
└──────────────────────────────────────┘
```
Added 2026-12-05 (Step 1 review). The button lifts this target until the open's end: no open counted, no pause, wait or reason, the end time does not move. Then the card becomes X1-Shield-Open. If the lift fails: ✕ "Couldn't open Social. Try again."

#### X1-Shield-Generic
```text
┌── X1-Shield-Generic ─────────────────┐
│ (x)                                  │
├──────────────────────────────────────┤
│   This block needs a refresh.        │
│ [  Re-pick its apps in {{APP}} ]     │
├──────────────────────────────────────┤
│ [ Get through the urge · 10 min ]    │
│ [        Remember why           ]    │
│   … Reach someone (as X1-Home-*)     │
└──────────────────────────────────────┘
```
Hand-off without a slot (token in no module, PF-09) → re-pick (M3).

#### Home entry states (Step 3, 2026-12-05)
Reached from M1 (every variant), M2 and T1; from M7 the same states carry a block 0 "Lower the level" card. Replace `X1-Paired`, `X1-Solo` and `X1-Gambling` (retired 2026-12-05: helplines are always shown, so there is no Gambling-only state).

#### X1-Home-Paired
```text
┌── X1-Home-Paired ────────────────────┐
│ (x)  Get help                        │
├──────────────────────────────────────┤
│ A strong urge feels urgent, but it   │
│ rises and falls. Pick one thing      │
│ below. You can close this any time.  │
├──────────────────────────────────────┤
│ [[ Get through the urge · 10 min ]]  │
│   Breathe along. Just don't act on   │
│   it yet.                            │
│ REMEMBER WHY                         │
│ "Every bet is a week of rent." ›     │
│ [▣ photo] ›                          │
├──────────────────────────────────────┤
│ REACH SOMEONE                        │
│ [   Message Sam                 ]    │
│ Sam gets: "Alex is having a hard     │
│ moment." Nothing else.               │
│                                      │
│ Die Dargebotene Hand · 143           │
│   Talk about anything, day and night │
│ [ Call ] [ Chat ] [ Write ]          │
│ SOS Spielsucht · 0800 040 080        │
│   Gambling. 24 h, free, anonymous.   │
│ [ Call ] [ Website ]                 │
│ Pro Juventute · 147                  │
│   For young people. Around the clock │
│ [ Call ] [ WhatsApp ] [ Write ]      │
│ SafeZone.ch                          │
│   Prefer to write? Reply in 3 days.  │
│ [ Write ]                            │
├──────────────────────────────────────┤
│ {{APP}} isn't a crisis service.      │
│ In danger right now? Call 144 or 112 │
└──────────────────────────────────────┘
```
Order shown is the default (143 first). From a Gambling module's M2 / M7 (or a Gambling block) SOS Spielsucht moves to the top. "Message Sam" → X5. Helpline buttons open Phone, Safari, WhatsApp or Mail from the device; no backend event.

#### X1-Home-Solo
```text
┌── X1-Home-Solo ──────────────────────┐
│ (x)  Get help                        │
├──────────────────────────────────────┤
│ A strong urge feels urgent, but it   │
│ rises and falls. Pick one thing      │
│ below. You can close this any time.  │
├──────────────────────────────────────┤
│ [[ Get through the urge · 10 min ]]  │
│ REMEMBER WHY                         │
│ "I want to save for the flat." ›     │
├──────────────────────────────────────┤
│ REACH SOMEONE                        │
│ Add a partner ›                      │
│                                      │
│ helplines as in X1-Home-Paired       │
├──────────────────────────────────────┤
│ {{APP}} isn't a crisis service.      │
│ In danger right now? Call 144 or 112 │
└──────────────────────────────────────┘
```

Block 0 from M7 (no own state ID; a `#Preview` "X1-Home-Paired · from M7"):
```text
┌── X1 from M7 (block 0) ──────────────┐
│ (x)  Get help                        │
├──────────────────────────────────────┤
│ Lower Porn's level                   │
│ [  Wait 24 h, then it changes   ]    │
│ [  Ask Sam                      ]    │
├──────────────────────────────────────┤
│ blocks 1–3 as in X1-Home-Paired      │
└──────────────────────────────────────┘
```
Shows the gate's path for that module (LV-11): "Wait 24 h", "Ask {partner}" (live since build 6, Step 2D; it closes Get help and M7 sends the request), or "Locked until …" during a lock period.

### X2 · 10-minute urge timer
- **Purpose:** "Get through the urge · 10 min": urge surfing with breathing. The 10-minute length is an assumption (SO-2).
- **Stories:** SO-2.
- **Components:**
  - a big countdown;
  - a breathing guide (a circle that grows and shrinks; with Reduce Motion it becomes "In… Out…" text);
  - a prompt line that changes every 2 min;
  - a visible "Stop" button at any time (was "End early"; no shaming);
  - a quiet "Look at my why" link → X4 (Step 6, 2026-12-05; shown only when a why text or media exists; nothing plays by itself).
- **VoiceOver:**
  - The countdown is announced once a minute, not every second.
  - "Stop" reads "Stop the guide".

#### X2-Running
```text
┌── X2-Running ────────────────────────┐
│ (x)                                  │
├──────────────────────────────────────┤
│              07:42                   │
│           ( breathe in )             │
├──────────────────────────────────────┤
│   Urges usually rise and fall.       │
│   Notice where you feel it.          │
├──────────────────────────────────────┤
│   prompt changes every 2 min         │
├──────────────────────────────────────┤
│               Stop                   │
└──────────────────────────────────────┘
```

#### X2-Resumed
```text
┌── X2-Resumed ────────────────────────┐
│ (x)                                  │
├──────────────────────────────────────┤
│              04:10                   │
│   Welcome back. The timer kept       │
│   going while you were away.         │
└──────────────────────────────────────┘
```

#### X2-Done
```text
┌── X2-Done ───────────────────────────┐
│              00:00                   │
├──────────────────────────────────────┤
│   Ten minutes are up.                │
│ [[          Continue            ]]   │
└──────────────────────────────────────┘
```
"Continue" (or "Stop" at any time) opens X3. Prompts never promise an outcome (no "will pass", no "already weaker"; App Review 1.4.1).

### X3 · Urge check-out
- **Purpose:** ask whether the user got through the urge, and optionally how strong it is now. Stored on the device only (private journal, PR-4). Redrawn 2026-12-05 (**Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**, decision 1; replaces the 1–5 score).
- **Stories:** SO-2, PR-2, PR-4, ST-3.
- **Components:** an optional three-way feeling row, then two outcome buttons, "Skip", and a privacy line. The feeling row sits **above** the outcome buttons because tapping an outcome saves at once (changed 2026-12-05, Step 3 review). The picked feeling shows a checkmark as well as the accent fill (not colour alone).
- **VoiceOver:** "Yes, I did. I got through the urge." · "Not this time." · "The urge now: weaker / about the same / stronger, optional".
- **Counting:** "N of M" counts answered sessions in the current local month; skipped answers and old 1–5 records count as sessions only.

#### X3-Ask
```text
┌── X3-Ask ────────────────────────────┐
│   Did you get through it?            │
├──────────────────────────────────────┤
│   The urge now (optional):           │
│ ( weaker ) ( about the same )        │
│ ( stronger )                         │
├──────────────────────────────────────┤
│ [[        Yes, I did           ]]    │
│ [        Not this time          ]    │
├──────────────────────────────────────┤
│   Only you see this.                 │
│             Skip                     │
└──────────────────────────────────────┘
```

#### X3-Saved
```text
┌── X3-Saved ──────────────────────────┐
│ ✓ You got through 7 of 9 urges       │
│ ✓ this month.                        │
├──────────────────────────────────────┤
│ [[            Done             ]]    │
│ [ Urge still strong? Get help   ]    │
└──────────────────────────────────────┘
```

```text
┌── X3-Saved · Not this time ──────────┐
│   That's okay. Noticing it is a      │
│   start.                             │
│   You got through 6 of 9 urges       │
│   this month.                        │
├──────────────────────────────────────┤
│ [[            Done             ]]    │
│ [ Urge still strong? Get help   ]    │
└──────────────────────────────────────┘
```
No shame copy after "Not this time" (owner reviews the wording). "Urge still strong? Get help" → X1 (DE "Drang noch stark? Hilfe holen"). No urge-guide data is shared: no sessions, outcomes or feelings (the partner's P5 shows only "hard moments", the SO-4 message count).

### X4 · My why
- **Purpose:** view and edit the general note and the per-module notes, and the photos and videos that belong to each (media added 2026-12-05, Step 6, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**).
- **Stories:** SO-3, PR-2, PR-4, MO-5.
- **Components:**
  - the general note, a per-module notes list, and an editor (1,000 characters maximum);
  - a **media strip** under each note: square thumbnails (videos show ▶ and the length) plus an "Add photo or video" tile while under the limit (6 for the general why, 3 per module) and a count "3 of 6"; the tile opens Apple's photo picker `[system]` with no permission question;
  - each item's menu (long press, or the visible "…" in the thumbnail's corner, at least 44 pt): **Caption** (≤ 120 characters) · **Delete** (destructive, no confirmation; ⚙ Wireframe proposal);
  - the **viewer** (`X4-Viewer`): full screen, paged, photos without zoom, videos start muted and loop, a sound toggle, the caption, Close;
  - the footer "{{APP}} never uploads your notes, photos or videos." (never "never leaves the phone").
- **VoiceOver:** "Edit" reads "Edit your why"; a thumbnail reads "Photo 2 of 4, {caption}" or "Video 3 of 4, 24 seconds, {caption}" (no caption → just the position; "1 second" singular; an unknown length is left out); its "…" reads "More for photo 2 of 4"; the tile reads "Add photo or video"; in the viewer the sound toggle is named "Sound" with the value "Off" / "On" (no gesture hint in the name, so Voice Control can say "Sound"; Step 6 review 2026-12-05).
- **Dynamic Type:** at AX sizes the strip wraps into rows of 2 thumbnails; the "Add photo or video" and "Preparing" tiles leave the square grid and span the row (icon, then the text wrapping); the count and the footer wrap.
- **Get help:** an X4 opened inside Get help (block 2's link, X2's "Look at my why") opens videos waiting for ▶, like X1's thumbnail: nothing autoplays in Get help.
- **Audio:** a muted video mixes with the user's music (nothing stops when the viewer opens); "Sound on" plays even with the Ring/Silent switch on silent; closing hands the audio back.
- **Reduce Motion:** the viewer pages without a slide animation and a video does not start by itself (tap ▶).
- **Loading:** X4-Importing. **Error:** X4-ImportFailed.
- **Empty state:** X4-Empty (no text **and** no media).
- **Privacy:** X4 and the viewer are covered by the privacy blur in the app switcher (§10). Media never appears on a block screen.

#### X4-Empty
```text
┌── X4-Empty ──────────────────────────┐
│ ‹ Get help Your why                  │
├──────────────────────────────────────┤
│   No why note yet. A few words       │
│   now help a lot later.              │
│ [[          Write one           ]]   │
│ [    + Add photo or video       ]    │
└──────────────────────────────────────┘
```

#### X4-View
```text
┌── X4-View ───────────────────────────┐
│ ‹ Get help Your why        Edit      │
├──────────────────────────────────────┤
│   "I lost 600 francs in March.       │
│    I want to save for the flat       │
│    instead."                         │
├──────────────────────────────────────┤
│ GAMBLING                             │
│   "Every bet is a week of rent."     │
└──────────────────────────────────────┘
```

#### X4-Media
```text
┌── X4-Media ──────────────────────────┐
│ ‹ Get help Your why        Edit      │
├──────────────────────────────────────┤
│   "I lost 600 francs in March.       │
│    I want to save for the flat       │
│    instead."                         │
│ [▣] [▣] [▶ 0:24] [ + Add photo       │
│                    or video ]        │
│ 3 of 6                               │
├──────────────────────────────────────┤
│ GAMBLING                             │
│   "Every bet is a week of rent."     │
│ [▣] [ + Add photo or video ]         │
│ 1 of 3                               │
├──────────────────────────────────────┤
│ {{APP}} never uploads your notes,    │
│ photos or videos.                    │
└──────────────────────────────────────┘
```
Item menu: Caption · Delete. Caption sheet: one line field, "42/120", Save. Deleting the last item of a note leaves the text; deleting a module (MO-5) removes its media too.

#### X4-Importing
```text
┌── X4-Importing ──────────────────────┐
│ ‹ Get help Your why                  │
├──────────────────────────────────────┤
│   "I lost 600 francs in March. …"    │
│ [▣] [▣] [ ⟳ Preparing video ]        │
│ ▓▓▓▓▓▓▓▓▓░░░░░░  60 %                │
│   You can keep using {{APP}}.        │
└──────────────────────────────────────┘
```
Shown while a picked item is copied and prepared (videos take a few seconds; sizes and times **UNVERIFIED**, PF-34). The picked count is reserved, so the tile hides at the limit (⚙ Wireframe proposal).

#### X4-ImportFailed
```text
┌── X4-ImportFailed ───────────────────┐
│ ‹ Get help Your why                  │
├──────────────────────────────────────┤
│   "I lost 600 francs in March. …"    │
│ [▣] [▣] [ + Add photo or video ]     │
├──────────────────────────────────────┤
│ ✕ This photo is still in iCloud.     │
│   Try again with internet.           │
│ [             OK               ]     │
└──────────────────────────────────────┘
```
One message per reason, nothing added: "This photo is still in iCloud. Try again with internet." (for a video: "This video is still in iCloud. Try again with internet.") · "Videos can be up to 60 seconds." · "This file type can't be used." · "You can add 6 here. Remove one first." (3 for a module) · "Couldn't save it. Try again."

#### X4-Viewer
```text
┌── X4-Viewer ─────────────────────────┐
│ (x)                2 of 4   (sound)  │
├──────────────────────────────────────┤
│                                      │
│                                      │
│        [ video, plays muted,  ]      │
│        [ loops                ]      │
│                                      │
│                                      │
│ "Our first flat, March"              │
│             ○ ● ○ ○                  │
└──────────────────────────────────────┘
```
Swipe to page. "(sound)" toggles sound (starts off). Photos have no zoom. From X1 "Remember why" the viewer opens on the thumbnail that was shown.

#### X4-Edit
```text
┌── X4-Edit ───────────────────────────┐
│ Cancel   Your why          Save      │
├──────────────────────────────────────┤
│  ┌────────────────────────────┐      │
│  │ I lost 600 francs in March.│      │
│  │ I want to save for the flat│      │
│  └────────────────────────────┘      │
│                         58/1000      │
│   Never uploaded.                    │
└──────────────────────────────────────┘
```

### X5 · Message partner result
- **Purpose:** the result of the one-tap "Message {partner}" (was "SOS ping").
- **Stories:** SO-4, PR-5.
- **Components:** a result card, "Back to help" and "Close".
- **Payload:** sender and time only. The module kind is added only if the user opted in (default off).

#### X5-Sent
```text
┌── X5-Sent ───────────────────────────┐
│ ✓ Sam got: "Alex is having a    ✓    │
│ ✓ hard moment."                 ✓    │
├──────────────────────────────────────┤
│ [[        Back to help          ]]   │
│ [            Close              ]    │
└──────────────────────────────────────┘
```

#### X5-Queued
```text
┌── X5-Queued ─────────────────────────┐
│ ▲ You're offline. The message  ▲     │
│ ▲ goes out when you're back    ▲     │
│ ▲ online, if within 1 h.       ▲     │
├──────────────────────────────────────┤
│ [[        Back to help          ]]   │
│ [            Close              ]    │
└──────────────────────────────────────┘
```

#### X5-Throttled
```text
┌── X5-Throttled ──────────────────────┐
│ ▲ You messaged Sam at 22:41.   ▲     │
│ ▲ You can again at 22:51.      ▲     │
├──────────────────────────────────────┤
│ [[        Back to help          ]]   │
│ [            Close              ]    │
└──────────────────────────────────────┘
```

### X6 · Gambling helplines → removed (2026-12-05, Step 3)
Redirect only. X6 is retired as a screen: its content is the "Reach someone" block of X1 (block 3, HelplineRow, drawn in `X1-Home-Paired`), shown for **every** module and entry (SO-5). `X6-Default` is not drawn any more; the "Spielsperre guide: coming in a later version" line is dropped until that flow exists.

---

## 9. T · Settings

### T1 · Settings home
- **Purpose:** the entry to all settings.
- **Stories:** PR-4, PR-6, TA-5, PR-5, SQ-1. The **Squad** row is live since Squads moved into v1.0 (✅ owner 2026-12-13; it replaces the "Squads, coming soon" stub). The "Check-ins" row is removed (2026-12-05: fixed 36 h, no setting). TestFlight builds also have a hidden **Debug** section (`DEBUG_TESTFLIGHT` only, never an App Store build): "Opens left today = 0" (Step 1), "Check-in reminder after 2 min" (Step 2) and **"Block-screen style" Hearth · B · C · Plain** (Step 5 prep 2026-12-05, Hearth default since 2026-12-06; a segmented row; changes only block screens and `ShieldPreview`; see §2.2). Not translated (owner testing only).
- **Components:** a grouped list, a "Get help" row (GetHelpButton `.link`, added 2026-12-05, Step 3), a "Squad" row (→ K1; shows the squad or "Start or join"), and the version footer.
- **VoiceOver:** the Squad row reads "Squad, Alex's squad, 4 people, button" (or "Squad, start or join, button").

#### T1-Default
```text
┌── T1-Default ────────────────────────┐
│ Settings                             │
├──────────────────────────────────────┤
│ Account              Alex      ›     │
│ Notifications        On        ›     │
│ Protection status    ✓ OK      ›     │
│ Your why                       ›     │
│ Get help                       ›     │
├──────────────────────────────────────┤
│ Squad          Alex's squad    ›     │
├──────────────────────────────────────┤
│ Privacy and about              ›     │
├──────────────────────────────────────┤
│ {{APP}} 0.1 (1) · ch.phish.ungoon    │
│ (debug builds only)                  │
├──────────────────────────────────────┤
│ ○ Home    ○ Partner    ▣ Settings    │
└──────────────────────────────────────┘
```
The bundle ID line is shown only in debug builds (⚙).

### T2 · Account
- **Purpose:** sign in, edit the display name, export, delete.
- **Stories:** ON-4, ON-5, PR-4.
- **Components:** account rows, an Export button (opens SYS-Share with the JSON), and a destructive Delete flow.
- **VoiceOver:** the Delete button reads "Delete account and data".
- **Loading:** T2-Exporting.
- **Error:** ✕ "Couldn't export. Try again."

#### T2-SignedOut
```text
┌── T2-SignedOut ──────────────────────┐
│ ‹ Settings   Account                 │
├──────────────────────────────────────┤
│   No account. Nothing is sent to     │
│   {{APP}}. You only need one to      │
│   pair with a partner.               │
│ [[      Sign in to pair         ]]   │
└──────────────────────────────────────┘
```

#### T2-SignedIn
```text
┌── T2-SignedIn ───────────────────────┐
│ ‹ Settings   Account                 │
├──────────────────────────────────────┤
│ Name           Alex           ›      │
│ Signed in with Apple                 │
├──────────────────────────────────────┤
│ Export my data                ›      │
│ Sign out                             │
├──────────────────────────────────────┤
│ Delete account (red)                 │
└──────────────────────────────────────┘
```

#### T2-Exporting
```text
┌── T2-Exporting ──────────────────────┐
│ ‹ Settings   Account                 │
├──────────────────────────────────────┤
│            ⟳                         │
│   Collecting what our server         │
│   holds about you…                   │
└──────────────────────────────────────┘
```

#### T2-DeleteConfirm
```text
┌── T2-DeleteConfirm ──────────────────┐
│ Cancel   Delete account?             │
├──────────────────────────────────────┤
│   Your account, pairing,             │
│   requests and streak counts are     │
│   deleted from our server within     │
│   24 h. Sam is told you left.        │
│   Your why, its photos and videos,   │
│   reasons and urge answers are       │
│   erased from this phone now.        │
│   Shields on this phone stay         │
│   until you remove {{APP}}.          │
├──────────────────────────────────────┤
│ [[   Delete everything (red)    ]]   │
└──────────────────────────────────────┘
```
⚙ This is an open point: whether the local shields stay. PR-4 says deletion is never blocked. The private on-device journal **is** erased from this phone (decision 2, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**); the wording names it so nobody is surprised.

#### T2-Deleted
```text
┌── T2-Deleted ────────────────────────┐
│ ✓ Your account is being deleted.✓    │
│   You're signed out. {{APP}}         │
│   keeps working on this phone.       │
│ [[             OK               ]]   │
└──────────────────────────────────────┘
```

#### T2-EraseFailed
Step 6 review 2026-12-05: the account was deleted, but the private on-device journal could not be erased (stored state not writable, see `T7-EraseFailed`). "Try again" repeats only the erase on this phone.
```text
┌── T2-EraseFailed ────────────────────┐
│ ✕ Your account is being deleted.     │
│   Your notes and photos on this      │
│   phone couldn't be erased. Try      │
│   again.                             │
│ [[          Try again           ]]   │
└──────────────────────────────────────┘
```

### ~~T3 · Check-ins~~
Retired 2026-12-05 (Step 2, ✅ owner): the check-in is fixed at 36 h with no setting (TA-3). The partner sees it as information on P5 and `M1-Supporter`.

### T4 · Notifications and discreet mode
- **Purpose:** show the permission state and the Discreet notifications toggle.
- **Stories:** ON-7, PR-5.
- **Components:** a status row, the toggle, a preview, and an "Open iOS Settings" button.

#### T4-Allowed
```text
┌── T4-Allowed ────────────────────────┐
│ ‹ Settings   Notifications           │
├──────────────────────────────────────┤
│ Notifications     ✓ allowed          │
│ Discreet          (●─)               │
│   Preview: "Sam asks to unlock       │
│   a module for 15 min"               │
└──────────────────────────────────────┘
```

#### T4-Denied
```text
┌── T4-Denied ─────────────────────────┐
│ ‹ Settings   Notifications           │
├──────────────────────────────────────┤
│ ✕ Notifications are off.        ✕    │
│   Shield help, partner answers       │
│   and alerts won't reach you.        │
│ [[       Open iOS Settings      ]]   │
└──────────────────────────────────────┘
```

### T5 · Protection status
- **Purpose:** the last self-check, the result per module, and the repaired count.
- **Stories:** TA-5, NFR-7, MO-7.
- **Components:**
  - a summary header;
  - per-module result rows;
  - a "Check now" button;
  - fix steps.
- **VoiceOver:** each row reads "Gaming, protected, checked 14:02".
- **Loading:** T5-Checking.

#### T5-OK
```text
┌── T5-OK ─────────────────────────────┐
│ ‹ Settings   Protection              │
├──────────────────────────────────────┤
│ ✓ All 3 modules protected.      ✓    │
│   Checked today 14:02.               │
├──────────────────────────────────────┤
│ Social       ✓ shield on             │
│ Gaming       ✓ shield on             │
│ Porn         ✓ filter + shield       │
│   Repairs this month: 1              │
├──────────────────────────────────────┤
│ [      Check now                ]    │
└──────────────────────────────────────┘
```
"Repairs this month: N" (TA-5 diagnostic count) stays after a later clean check and is hidden while N is 0.

#### T5-Repaired
```text
┌── T5-Repaired ───────────────────────┐
│ ‹ Settings   Protection              │
├──────────────────────────────────────┤
│ ✓ Repaired 1 module today.      ✓    │
│   Gaming's shield was missing at     │
│   14:02 and was put back.            │
│   Repairs this month: 2              │
└──────────────────────────────────────┘
```

#### T5-Failed
```text
┌── T5-Failed ─────────────────────────┐
│ ‹ Settings   Protection              │
├──────────────────────────────────────┤
│ ✕ Gaming isn't protected.       ✕    │
│   Try these:                         │
│   1. Check again                     │
│   2. Re-pick Gaming's apps           │
│   3. Restart the iPhone              │
│ [[        Check again           ]]   │
│ [    Re-pick Gaming apps        ]    │
└──────────────────────────────────────┘
```

#### T5-Checking
```text
┌── T5-Checking ───────────────────────┐
│ ‹ Settings   Protection              │
├──────────────────────────────────────┤
│            ⟳                         │
│   Checking shields…                  │
└──────────────────────────────────────┘
```

### T6 · Protection off takeover
- **Purpose:** a full-screen takeover when authorisation is no longer `.approved` after it was approved.
- **Stories:** TA-1, TA-7, ST-5.
- **Components:**
  - a full-screen cover with no close button;
  - a "Turn back on" button (opens SYS-Auth);
  - a GetHelpButton `.prominent` (was "SOS");
  - a "Not now" link that leads to M1-NoAccess, where the banner stays.
- **VoiceOver:** focus starts on the title.

#### T6-Revoked
```text
┌── T6-Revoked ────────────────────────┐
│   Protection is off.                 │
├──────────────────────────────────────┤
│   Screen Time access for {{APP}}     │
│   was switched off, so nothing is    │
│   blocked. Sam has been told.        │
│   Your streaks restarted today.      │
├──────────────────────────────────────┤
│ [[        Turn back on          ]]   │
│ [          Get help             ]    │
│            Not now                   │
└──────────────────────────────────────┘
```

#### T6-Restoring
```text
┌── T6-Restoring ──────────────────────┐
│            ⟳                         │
│   Putting your shields back…         │
└──────────────────────────────────────┘
```

#### T6-Restored
```text
┌── T6-Restored ───────────────────────┐
│ ✓ Protection is back on.        ✓    │
│   3 modules protected. Sam was       │
│   told.                              │
│ [[          Go to Home          ]]   │
└──────────────────────────────────────┘
```

### T7 · Privacy and about
- **Purpose:** the privacy policy, the shared-data list, the blocklist version, and erasing the private on-device journal.
- **Stories:** PR-1, PR-3, PR-4, PR-6, WB-3.
- **Components:**
  - a "What leaves this phone" list, generated from the PR-1 allowlist so it cannot drift;
  - a "Never sent to {{APP}}" list (DE "Nie an {{APP}} gesendet"; not "Never leaves": the why **text** is still in the normal iPhone backup, PRD Step 6 callout; Step 6 review 2026-12-05);
  - a policy link;
  - blocklist and app versions;
  - open-source licences;
  - the destructive row **"Erase notes and photos on this phone"** → `T7-EraseNotes` (Step 6, **Decided 2026-12-05 (overnight, orchestrator — owner may overturn)**); works signed in or not and changes nothing on the server;
  - from R2-13, while I have a partner: a switch **"Show module kinds to {partner}"** (PA-8, ✅ owner 2026-12-15; off → overall view at once, no confirmation; on → `P10-Ask`, and the switch turns on only after "Show module kinds" is stored; drawn in T7-Default, hidden without a partner of my own). Copy (⚙ Wireframe proposal):

    | Text | EN | DE |
    |---|---|---|
    | Switch | Show module kinds to {partner} | {partner} die Modularten zeigen |
    | Footer | Off: {partner} sees only an overall state. Alerts and requests still get through. | Aus: {partner} sieht nur einen Gesamtstatus. Warnungen und Anfragen kommen trotzdem an. |
    | Switched off, not stored yet | Not saved yet. Until you're online, {partner} may still see your module kinds. | Noch nicht gespeichert. Bis du online bist, sieht {partner} deine Modularten vielleicht noch. |
- **VoiceOver:** the erase row reads "Erase notes and photos on this phone. Can't be undone."

#### T7-Default
```text
┌── T7-Default ────────────────────────┐
│ ‹ Settings   Privacy                 │
├──────────────────────────────────────┤
│ LEAVES THIS PHONE (if signed in)     │
│   Name · module kinds · levels ·     │
│   states · streak counts · times     │
├──────────────────────────────────────┤
│ NEVER SENT TO {{APP}}                │
│   Apps, sites, your why and its      │
│   photos and videos, reasons,        │
│   Custom names, urge ratings.        │
│   No ads, no analytics SDKs.         │
├──────────────────────────────────────┤
│ Show module kinds to Sam    (●) on   │
│   Off: Sam sees only an overall      │
│   state. Alerts and requests still   │
│   get through.                       │
├──────────────────────────────────────┤
│ Privacy policy                ›      │
│ Gambling list v1 · checked 5 Dec 2026│
│ Licences                      ›      │
├──────────────────────────────────────┤
│ Erase notes and photos on this       │
│ phone (red)                          │
└──────────────────────────────────────┘
```

#### T7-EraseNotes
```text
┌── T7-EraseNotes ─────────────────────┐
│ Cancel   Erase from this phone?      │
├──────────────────────────────────────┤
│   This erases from this phone:       │
│   your why notes, why photos and     │
│   videos, Commit reasons, urge       │
│   answers and your weekly squad      │
│   answer.                            │
│   Stays: modules, levels, streaks,   │
│   your account.                      │
│   This can't be undone.              │
├──────────────────────────────────────┤
│ [[        Erase (red)           ]]   │
└──────────────────────────────────────┘
```
The weekly squad answer is named since 2026-12-15 (✅ owner; always, also without a squad). Copy:
- EN: "This erases from this phone: your why notes, why photos and videos, Commit reasons, urge answers and your weekly squad answer."
- DE: "Das wird von diesem iPhone gelöscht: deine Notizen zu deinem Warum, die Fotos und Videos dazu, deine Commit-Gründe, deine Antworten zum Drang und deine Wochenantwort für den Squad."

A confirmation sheet; "Erase" runs the one erase function for the private on-device journal (PR-4). The first line is future tense ("This erases …"; DE "Das wird von diesem iPhone gelöscht: …"): nothing is gone yet; "Erased from this phone." is only the T7-Erased banner (Step 6 review 2026-12-05).

#### T7-Erased
Shown in the erase row's own section (where the user is when the sheet closes), not at the top of the list; it announces itself to VoiceOver.
```text
┌── T7-Erased ─────────────────────────┐
│ ✓ Erased from this phone.            │
│   Your why is empty now.             │
│ [[             OK               ]]   │
└──────────────────────────────────────┘
```

#### T7-EraseFailed
Step 6 review 2026-12-05: the stored state could not be written (read while the phone was locked, or damaged with no copy kept), so **nothing** was erased; reporting "Your why is empty now." then would be false (the file would bring the text back). An error banner sits above the erase row, which stays to try again.
```text
┌── T7-EraseFailed ────────────────────┐
│ ✕ Couldn't erase it. Try again.      │
│ Erase notes and photos on this       │
│ phone (red)                          │
└──────────────────────────────────────┘
```

---

## 10. Accessibility checklist (NFR-8)

| Check | Where | Note |
|---|---|---|
| Get help reachable in one VoiceOver swipe from the top | M1 | GetHelpButton is the first element after the title |
| Level never shown by colour alone | LevelBadge everywhere | Word plus the level dots (●○○ ●●○ ●●●) told apart by the number of filled dots in greyscale; Lockdown never red; exactly one glyph per module, a lock period is `▦` + date (Step 5 prep) |
| Dynamic Type up to AX5 | all app screens | Rows wrap. M10 grid becomes a list at AX sizes (⚙) |
| Shields | S1–S4 | Only as far as iOS scales the template. Keep titles short |
| In-app waits | S6-Cooling, S10-Breathing | Countdown announced at most once a minute; preview at AX5 |
| Contrast | all | Text ≥ 4.5:1 up to 17 pt, ≥ 3:1 at 18 pt or bold; level glyphs ≥ 3:1; light, dark **and** Increase Contrast for every Hearth token (§2.2 table), checked by the UngoonCore contrast test (NFR-8, NFR-14); previews of M1, M2, X1, X2 and ShieldPreview in light, dark, AX5 and Increase Contrast (Step 5) |
| Bold Text | all app screens | Nothing truncates; previews with Bold Text on (Step 5 prep) |
| Block screens on a device | S1–S4 | Checked on a phone in both system appearances, also after switching the appearance while a block screen is already set up (forum 720771, **UNVERIFIED** on iOS 27); the icon is visible on every blocked app |
| Countdowns don't spam VoiceOver | X2, M8, S9, M6 | At most one announcement a minute |
| Reduce Motion | X2, O6, X4-Viewer, K1-WeekComplete | Breathing circle becomes text; the viewer pages without sliding and videos wait for ▶ |
| Why media read out | X4-Media, X4-Viewer, X1 block 2 | "Photo 2 of 4, {caption}" / "Video 3 of 4, 24 seconds, {caption}"; sound toggle named "Sound", value "Off" / "On"; "…" reads "More for photo 2 of 4"; X4 previews at AX5 and dark (Step 6) |
| Private content is hidden in the app switcher | X1, X4, X4-Viewer, plus the root view | Blur + brand mark whenever the app is not active; applied inside every full-screen cover and sheet that can show private content, not only on the root view (Step 6, 2026-12-05) |
| Get help labelled the same everywhere | M1, M2, M7, T1, S8, S9, T6, X1 | VoiceOver "Get help. Tools for a strong urge, your partner and helplines."; helpline rows read name, purpose and channel |
| X1 at AX5, dark and Increase Contrast | X1 | Previews for every X1-Home-* state (Step 3) |
| Squad moods read out | K1, K4 | Mood words are always shown as text next to any symbol; a hidden mood reads "answer hidden until you check in"; 44 pt answer buttons (added 2026-12-13) |
| Icon buttons labelled | every `(…)`, `(x)`, `(+)`, `(−)`, `(copy)`, `(i)` | Labels listed per screen |

---

## 11. Hand-off to build (SwiftUI)

- **Screen code:** each screen ID becomes one SwiftUI view, plus a `#Preview` per state ID. For example, `M2ModuleDetailView` with previews `M2-Empty` … `M2-Off`. The state enum comes from UngoonCore, so the previews and the Swift Testing tests use the same names.
- **Previews:**
  - All S1–S3 shield states are previewed as a `ShieldPreview` view that mimics the template slots. This is the only way to see them in the Simulator, where no real block screen runs.
  - The real `ShieldConfiguration` builder sits behind `UNGOON_FAMILY_CONTROLS`.
  - `ShieldPreview` and the real extension render from the **same** `ShieldStyleSpec` (UngoonCore `ShieldStyle.resolve(level:variant:)`), including the debug variants Hearth / B / C / Plain (Step 5 prep 2026-12-05; Hearth default since 2026-12-06).
- **[system] screens** are never re-implemented. In the Simulator, `FakeScreenTimeAdapter` shows O2-Fake and a stub picker (a list of fake tokens "App A…F") in place of SYS-Picker.
- **Copy** lives in the String Catalog with keys named after the state IDs (`S3-Locked.title`). `{{APP}}` resolves from one constant.

---

## 12. Open questions

These are wireframe-level questions. They come on top of flows Q1–Q14 in [[05 User Flows]].

| # | Question | Where | Proposed default (**⚙ Wireframe proposal**) |
|---|---|---|---|
| W-Q1 | ~~SO-1 says "any shield shows SOS".~~ **Resolved 2026-12-05 (Steps 1 and 3):** every block screen shows "Close" + "Get help"; X1 holds the urge tools; SO-1 now names the same "Get help" on M1, M2, M7, T1 and every block screen, and "SOS" is not shown anywhere | S1–S3, X1 | — |
| W-Q2 | Should the shield title name the module (Custom label) or stay generic? | S1–S4 | Module kind or Custom label (on-device only) |
| W-Q3 | Should Discreet mode also cover the allowance warning (and S5 if slice F is ever built)? | T4 | Yes |
| W-Q4 | Is the tab bar Home / Partner / Settings, with Get help as a pill on Home rather than a tab? | §1 | Yes; Get help also on every block screen, M2, M7, T1, S8-Offline and S9-NoAnswer |
| W-Q5 | After deleting the account, do the local shields stay? | T2-DeleteConfirm | Yes, they are local; the user removes them by turning modules off under the usual gates, or by deleting the app. The private on-device journal does **not** stay: it is erased (Step 6, decision 2) |
| W-Q6 | Title and subtitle length limits on shields | §6 | 32 and 90 characters until measured on a device |
| W-Q7 | The invite link domain (`ungoon.app` is a placeholder; squad invites reuse it, K3-Ready, 2026-12-13) | P3-Ready, K3-Ready | Decide with the final name (brief §4); `loggout.de/.com/.store/.info` bought 2026-12-10, name not decided |
| W-Q8 | Should the Bundle ID line show in T1? | T1 | Debug builds only |
| W-Q9 | ~~Which visual direction: A "Harbour", B "Night Watch", C "Buddy" or a mix?~~ | §2.2, S1–S3, all app screens | **✅ Decided 2026-12-06 (owner): A "Hearth"** from the picture board (brief D11); block screen = light Mist with a Sage "Close" (orchestrator, owner may overturn) |

---

## 13. Index of drawn screen and state IDs

O1-Page1 · O1-Page2 · ~~O1-Page3~~ (retired) · O2-PreAlert · O2-Requesting · O2-Error · O2-Fake · O3-Denied · O3-Resume · ~~O4-*~~ (retired) · O5-Empty · O5-Filled · O6-Applying · O6-Protected · O6-Partial · O7-Pairing · O7-Partner · O7-Squad (added 2026-12-15) · O7-Allowance · ~~O7-ShieldHandoff~~ (dropped)

M1-Start · M1-Supporter · M1-NeedsAccess · ~~M1-Empty~~ (retired) · M1-Protected · M1-InvitePending · M1-Repaired · M1-NotProtected · M1-NeedsRepick · M1-NoAccess · M1-UnpairedCard · M2-Empty · M2-Loaded · M2-Error · M2-Locked · M2-PendingChange · M2-RequestSent · M2-Off · M3-Picking · M3-NearCap · M3-OverCap · M3-Saved · M4-Default · M4-NeedsLockPeriod · M4-Weakening · M5-Always · M5-Windows · M5-Allowance · M5-OpenCap · M5-Invalid (M5 after release) · M6-Choose · M6-Active · M6-Ended · M7-Nudge · M7-Commit · M7-LockdownChoice · M7-LockActive · M7-Sent · M7-Denied · M7-Expired · M8-Waiting · M8-Applied · M8-Cancelled · M8-Replaced · M9-Default · M9-ListCapped · M9-InvalidDomain · M9-OwnSitesFull · M9-NoAccess · M9-SafariSetup · M10-Empty · M10-Loaded

S1-Default · S1-CapReached · S2-Default · S2-AllowanceUsed · S3-Locked · S3-LockedUntil · S3-RequestPending · S4-Filter · S4-Domain · S6-Cooling · S6-Entry · S6-TooShort · S6-Done · S6-AllowanceUsed · S8-Compose · S8-Sending · S8-LimitReached · S8-Offline · S8-Error · S9-Waiting · S9-Approved · S9-Active · S9-Ended · S9-Denied · S9-NoAnswer · S9-ApprovalStale · S10-Breathing · S10-Ready · S10-Done

Not drawn (2026-12-05): S1-Waiting, S1-Ready, S2-Cooling, S2-Ready (parked, Step 1b) · S3-NoNotifications, S5-*, S6-Expired (dropped) · S7-* (→ X1-Shield-*)

K1-None · K1-Forming · K1-Active · K1-WeekComplete · K1-Removed · K1-Offline · K1-Error · K2-Explain · K2-NeedsAccount · K2-Creating · K3-Ready · K3-Expired · K3-Full · K3-Offline · K3-Error · K4-Ask · K4-Confirm · K4-Done · K5-Default · K5-CheerSent · K5-CheerLimit · K5-ConfirmRemove · K5-ConfirmBlock · K6-Default · K6-ConfirmLeave · K6-ConfirmLeaveOwner (added 2026-12-13; no K2-AgeConfirm)

P1-NoPartner · P1-InvitePending · P1-Paired · P1-Mutual · P1-NotificationsOff · P1-AskedBack · P2-Choose · P2-EmailSent · P2-LinkExpired · P2-DisplayName · P2-Error · P3-Creating · P3-Ready · P3-Expired · P3-Offline · P3-Error · P4-Entry · P4-Confirm · P4-Error · P4-RateLimited · P4-Self · P4-AlreadyPaired · P4-PartnerCap · P4-Squad · P4-InSquad · P5-Loaded · P5-Stale · P5-OverallOnly · P5-Empty · P6-Unlock · P6-Weakening · P6-Answered · P6-Expired · P7-Revoked · P7-Silent · P7-BackOnline · P7-Restored · P7-Weakened · P7-WeakeningStarted · P7-SOS · P7-Unpaired (→ M1-UnpairedCard) · P7-Empty · P8-Immediate · P8-Lockdown · P8-Error · P8-Done · P9-List · P9-PartnerBack · P9-Empty · P9-Offline · P10-Ask · P10-NewKind (added 2026-12-15, PA-8)

X1-Shield-Nudge · X1-Shield-CapReached · X1-Shield-Commit · X1-Shield-Lockdown-Paired · X1-Shield-Lockdown-Solo · X1-Shield-LockActive · X1-Shield-Open · X1-Shield-OpenToo · X1-Shield-Generic · X1-Home-Paired · X1-Home-Solo · ~~X1-Paired · X1-Solo · X1-Gambling~~ (retired 2026-12-05) · X2-Running · X2-Resumed · X2-Done · X3-Ask · X3-Saved · X4-Empty · X4-View · X4-Edit · X4-Media · X4-Importing · X4-ImportFailed · X4-Viewer · X5-Sent · X5-Queued · X5-Throttled · ~~X6-Default~~ (retired 2026-12-05, → X1 block 3)

T1-Default · T2-SignedOut · T2-SignedIn · T2-Exporting · T2-DeleteConfirm · T2-Deleted · T2-EraseFailed · ~~T3-*~~ (retired) · T4-Allowed · T4-Denied · T5-OK · T5-Repaired · T5-Failed · T5-Checking · T6-Revoked · T6-Restoring · T6-Restored · T7-Default · T7-EraseNotes · T7-Erased · T7-EraseFailed

System (no ID): SYS-Auth · SYS-Picker · SYS-Notif · SYS-SIWA · SYS-Share

> [!note] Example names
> "Alex" (user) and "Sam" (partner), plus Jo, Kim and Tim, are fictional placeholders. Dates and times are illustrative.
