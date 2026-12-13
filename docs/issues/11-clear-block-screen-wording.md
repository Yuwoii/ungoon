---
title: "Mac (build 5): clear block-screen buttons, readable second button, reason typed during the wait, level descriptions"
labels: host:mac
---

> **Status: built in build 5** (`5774b9b`, log `docs/log/2026-12-09-mac-build5-archive.md`). Build 7 phone test: second button blank on the iPhone SE in light mode (`docs/log/2026-12-11-build7-phone-test.md`); build 8 makes the label follow light/dark (`4caf1f1`), not yet re-checked on the SE. GitHub #11 open until then.

# 11 · Clear block-screen wording (owner decisions 2026-12-09)

Owner feedback on build 3/4: the second block-screen button ("Get help") is hard to read, and its wording and the level
words are too vague. The owner wants each button to say exactly what happens. Decisions below are final unless noted.
Shipped in **build 5** together with the Safari blocker.

## 1. Second button text colour → white (bug)
- **Seen on the device** (screenshot `docs/log/assets/2026-12-08-safari-spike-ungoon-block-screen.png`, branch
  `mac/2026-12-07-safari-spike`): on iOS 27.2.1, iOS draws the secondary shield button as a **dark grey pill**.
  `ShieldConfiguration` has no secondary background colour, so the Sage label (`#2F6B5E`) on that grey is nearly invisible.
  The §2.2 mockups assumed a plain text link.
- **Fix:** Hearth `shieldSecondaryLabel` = `#FFFFFF`. Check its contrast against the grey pill as drawn on the device
  (sample the screenshot; ≥ 4.5:1) and record the measured grey in the test, not as an assumption. Leave the debug
  styles B / C alone unless they are unreadable too (check on the device, note it).
- Update `ShieldPreview` / any in-app preview so it shows a grey pill like iOS, not a text link.

## 2. Button and subtitle per level (replaces the single "Get help" constant)
"Close" (primary) stays on every level. The secondary button and the `.plain` subtitle become:

| Level / state | Secondary button (EN · DE) | Subtitle when `.plain` (EN · DE) |
|---|---|---|
| Pause first (was Nudge) | **Open after 8 seconds** · Nach 8 Sekunden öffnen | Opens for 10 min after an 8-second pause. · Öffnet nach 8 Sekunden Pause für 10 Min. |
| Commit | **Give a reason to open** · Grund angeben und öffnen | Write a reason while you wait. Then it opens for 10 min. · Schreib einen Grund, während du wartest. Dann öffnet es für 10 Min. |
| Lockdown, paired | **Ask partner to open** · Partner um Öffnen bitten | Only your partner can open it. · Nur dein Partner kann es öffnen. |
| Lockdown, solo / lock period / anything else | **Open {app}** · {app} öffnen | unchanged state texts ("Locked until …", "Request sent at …") |

- **No "opens left" count on the block screen** (owner: omit it; shield text can be stale). The count stays in X1.
- The `8` and `10 min` come from `RuleConstants`, not literals. Unknown slot (PF-09) → "Open {app}".
- "Lockdown, paired" needs the shield extension to know whether a partner exists: write a **boolean only**
  (`shield.paired`, no name, no id) to the App Group. Not sure → "Open {app}". Ask-partner stays disabled in the app
  until Step 2D exists; until then the paired Lockdown button opens X1 like today (the text is still true: X1 is
  where the request lives).
- The Action extension is unchanged: every secondary press still writes the hand-off record and answers
  `.openParentalControlsApp`. Only the label changes.
- Replace `ShieldCopy.getHelp` (one constant) with a per-level function; keep X1's own title "Get help" in the app
  for now (helplines, why, urge timer still live there).

## 3. Commit: type the reason during the wait
- Today S6 runs the cooldown first (S6-Cooling) and shows the text field only after it (S6-Entry).
- **New:** the text field is shown and editable **while the wait runs**. "Open for 10 min" is enabled only when
  **both** the wait has ended **and** the reason has ≥ 15 trimmed characters. The wait still counts only while
  {{APP}} is in front (unchanged). Text typed survives leaving and coming back within the 10-min window (as the
  cooldown does); it stays on device only (PR-2).
- In-app button that starts it: "Start the wait" → **"Start {n} wait"** with the real duration (e.g.
  "Start 2-min wait" · "{n} Wartezeit starten"); X1 top card for Commit: "Wait {n} and write a reason. Then it
  opens for 10 min."
- Tests: open blocked until both conditions; reason kept across background/foreground; TooShort still shown.

## 4. Level names and one-line descriptions
- Rename **Nudge → "Pause first"** (DE "Erst Pause") everywhere user-facing (catalog, M-screens, onboarding, partner
  copy, App Group / payload **raw values unchanged**: `nudge` stays the code name, the backend sees no change).
- **Commit** and **Lockdown** keep their names.
- Every place the user picks or sees a level shows a one-line description under the name:
  - Pause first: "Opens after a short pause." · "Öffnet nach einer kurzen Pause."
  - Commit: "Wait and write a reason to open." · "Warten und einen Grund schreiben, um zu öffnen."
  - Lockdown: "Only your partner or a set date can open it." · "Nur dein Partner oder ein festes Datum kann es öffnen."
- Partner-facing texts that name the level use the new name too.

## Acceptance
- [ ] AppTests / UngoonCore tests for the per-level labels, the `shield.paired` fallback, the Commit gating.
- [ ] Contrast test for the white label against the measured grey pill.
- [ ] Catalog: all new strings in EN + DE, no stale "Nudge" / "Get help" on the block screen.
- [ ] Device (owner, build 5): each level's block screen readable; each button text matches what happens after
  the tap; Commit lets you type while the timer runs.
- [ ] Log in `docs/log/` with screenshots; the NUC folds the spec changes (05 G3/FL-03/04/05, 06 S1–S3/S6/X1,
  brief F3/levels) into the vault.
