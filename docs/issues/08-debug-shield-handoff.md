---
title: "Mac: add a DEBUG row to simulate a shield button hand-off (S5) in the Simulator"
labels: host:mac
---
> **Status: done (2026-12-04, Mac session 2; Linux type-check + tests verified on the NUC 2026-12-04).** GitHub #8 closed.
> Deviation: **four** DEBUG rows instead of three. The extra row "Simulate: shield Help (Gambling)" exists because
> "first enabled module" follows slot order, so X1-Gambling was unreachable with the three rows as specified.

## Context
Shield buttons (Help / Commit reason / Nudge pause) reach the app as `ShieldHandoff`s through `ShieldHandoffInbox`
(`AppModel.takeShieldHandoffs`, flows FL-03/FL-04/FL-05). In Phase 0 the inbox is `FakeShieldHandoffInbox`, but only
tests queue into it: the running app has **no way to exercise S5** (Help → X1 SOS / X1-Gambling; Commit reason /
Nudge pause → that module's M2). Real shields do not work in the Simulator at all.

## Steps
1. In `SettingsStore` (Simulator scripting section) add `simulateShieldHandoff(kind:)` that queues a fresh
   `ShieldHandoff` for the first enabled module into `app.env.fakeHandoffs` and calls `app.refresh()`.
2. In `T1SettingsView`'s `#if DEBUG` section add three rows ("Simulate: shield Help / Commit reason / Nudge pause"),
   `Text(verbatim:)` like the existing ones (not localised, DEBUG only).
3. Add a store test in `AppTests` for each kind (routing to SOS vs M2) and for the 10-min stale cut-off.

## Acceptance criteria
- [x] Rows only exist in DEBUG builds with fakes; Release and `UNGOON_FAMILY_CONTROLS` builds unchanged (a Release
      binary contains no "Simulate:" string).
- [x] Help opens X1 (X1-Gambling from a Gambling module, via the fourth row); Commit reason / Nudge pause open that
      module's M2.
- [x] New tests pass on the Mac (9 in `ShieldHandoffSimulationTests`) and in `scripts/app-typecheck-linux.sh` on the
      NUC (2026-12-04: 138 tests in 22 suites, exit 0).
- [x] The hand-off carries slot + kind + time only (no app/site identity).
