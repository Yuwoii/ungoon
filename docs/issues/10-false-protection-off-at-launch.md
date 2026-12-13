---
title: "Mac (build 4): false \"Protection is off\" after a cold start + Get help did not open the app once"
labels: host:mac
---
> **Status: open (reported by the owner 2026-12-08 on TestFlight build 3.2, no partner paired).** Diagnosis written on the NUC from the code. **Bug A fixed on the Mac 2026-12-08 and shipped in build 4** (commits `0d559aa`, `acbaa12`, merged into `main`; log `docs/log/2026-12-08-mac-build4.md`). The device criteria below are not logged as done yet.

## What the owner saw (once, could not reproduce)
1. On a block screen, **Get help** stopped opening Ungoon.
2. After force-quitting and reopening Ungoon, **T6 "Protection is off"** appeared. Neither "Turn back on" nor
   "Not now" changed anything visible, and every other screen said protection was on. Get help on the block screen
   still did not open the app at that time.

## Bug A — false revocation at launch (likely cause found)
- `AppModel.checkAuthorization()` (`App/Sources/Model/AppModel.swift`, MARK "Screen Time authorisation") reads
  `env.screenTime.authorizationStatus()` **once**. The real adapter returns
  `AuthorizationCenter.shared.authorizationStatus` (`FamilyControlsScreenTimeAdapter.currentStatus()`).
- Apple's docs: *"The initial value is always notDetermined."* (PF-06). On a cold start the first read can be
  `.notDetermined` before the system loads the real value. Because `everApprovedScreenTime` is true, the app treats
  that as **revoked**: it sets `revokedAt`, calls `noteAuthorizationRevoked()` on every module (**streaks restart**),
  sends `.authRevoked` (**partner alert if paired**) and shows T6.
- The next foreground reads `.approved` and clears `revokedAt`, which matches "everything else says on".
- PF-06's design note already said "re-check, never trust a single read"; the code skipped it.

### Fix
- Never conclude "revoked" from one read. If the first read isn't `.approved`, re-read a few times over about
  **3 s** (for example every 300 ms, on the main actor). Also observe `AuthorizationCenter.shared.$authorizationStatus`
  if that's simpler. Conclude only on a settled non-approved value.
- **Do not** call `requestAuthorization` silently at launch to "settle" it: if access really was switched off, that
  would turn it back on without a T6 / tamper report and hide the gap from the partner (TA-1).
- Put the timing logic behind the adapter (for example `settledAuthorizationStatus()` on `ScreenTimeAdapter`,
  with a scriptable fake that returns `.notDetermined` first and then `.approved`). Keep the rule testable in
  UngoonCore or AppTests.
- T6 buttons: after the fix, check "Turn back on" and "Not now" again on a phone where access really was switched
  off in Settings (Settings › Screen Time › Apps With Screen Time Access). Note what each does.

## Bug B — Get help did not open the app (not confirmed)
- `ShieldActionExtension` writes the hand-off and returns `.openParentalControlsApp` (iOS 26.5+, PF-10). Whether
  that works with **individual** authorization is still UNVERIFIED (Step 1 on-device check 2).
- Most likely the same short Screen Time glitch as bug A, but unknown. **No code change without evidence.**
- Check whether the queued hand-off was routed the next time the app opened (X1 should appear). If it fails again,
  take a sysdiagnose right away and note the time.

## Acceptance criteria
- [x] Cold start with a `.notDetermined` first read that becomes `.approved`: no T6, no streak restart, no
      `.authRevoked` report (AppTests with the scripted fake).
- [x] Status still not approved after the settle window: T6 and the report behave as before (TA-1 unchanged).
- [ ] Device: force-quit and reopen 20 times with protection on, and T6 never appears.
- [ ] Device: really switch access off in Settings, reopen, and T6 appears. Then check that "Turn back on" restores
      protection and "Not now" leads to M1-NoAccess.
- [ ] Device: Get help on a block screen opens Ungoon 10 out of 10 times, including right after a cold start.
- [ ] Results in the Mac log. PF-06 / PF-10 device notes go to the NUC.
