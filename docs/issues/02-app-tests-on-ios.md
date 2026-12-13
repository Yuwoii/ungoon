---
title: "Mac: run AppTests (54 store tests) and UngoonCore tests with the real Darwin APIs"
labels: host:mac
---
> **Status: done (2026-12-04, Mac).** 100 app tests / 18 suites, UngoonCore 190 / 15 on Darwin. Log `docs/log/2026-12-04-mac.md`. GitHub #2 still open (the owner closes it).

## Context
On the NUC the 54 store tests (8 suites) passed against the Foundation-only app files, but with **Linux stand-ins**
(generated only in the throwaway test package) for `String(localized:)`, `RelativeDateTimeFormatter`,
`URL.applicationSupportDirectory` and the system notification permission client. On iOS the real APIs run, so
formatting, localisation lookup and file persistence (`FileLocalStateStorage`) can behave differently.

## Steps
1. After issue "first Simulator build" is done: `test_sim` for scheme `Ungoon` (or `xcodebuild … test`).
2. `cd apps/ios/Packages/UngoonCore && swift test` on macOS.
3. `scripts/verify.sh` from the repo root (on macOS it adds xcodegen + xcodebuild test).

## Acceptance criteria
- [ ] UngoonTests: 54 tests in 8 suites pass in the Simulator (counts recorded in the log; a different count is explained).
- [ ] UngoonCore `swift test` green on macOS.
- [ ] `scripts/verify.sh` PASS on the Mac.
- [ ] Any failure that involves the stand-in APIs is fixed in app code (not by weakening the test) or written up.
- [ ] Includes the `OnboardingStore.applyAll` tests (a module repaired by the follow-up self-check counts as protected).
