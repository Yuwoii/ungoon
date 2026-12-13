---
title: "Mac: Simulator walk-through on the Fake adapter (onboarding → module → level → shield simulation → partner → SOS)"
labels: host:mac
---
> **Status: done (2026-12-04, Mac).** Walk and re-walk on the fakes; gaps in the log. Log `docs/log/2026-12-04-mac.md`. GitHub #4 still open (the owner closes it).

## Context
Phase 0 runs on `FakeScreenTimeAdapter` + `FakePartnerService` (no network). DEBUG builds expose an O2-Fake sheet
(approve / deny), a fake activity picker (`FakeActivityPicker`) and a T1 Settings DEBUG section ("Simulate: Screen
Time revoked", "Simulate: a shield silently dropped", "Simulate: invite accepted", fake offline toggle).

## Steps (fresh install, DEBUG build; screenshot each step to `artifacts/walk/NN-<screen>.png`)
1. Onboarding: O1 pages → O2 (deny once → O3-Denied → resume → approve) → O4 level → O5 targets in the fake picker
   → O6 apply → O6-Protected.
2. Module: M1 Home → M2 detail → M3 targets (near-cap / over-cap states).
3. Level: M4 → Commit → Lockdown with lock period (M6); weaken → M7 gate → M8 pending change.
4. Shield simulation: T1 DEBUG "a shield silently dropped" → M1-Repaired / T5 repaired; "Screen Time revoked" → T6
   takeover → restore.
5. Partner: P1 → P2 invite → P3 link (also P3-Offline via the offline toggle) → "invite accepted" → P1-Paired → P5 /
   P6 / P7.
6. SOS: Home SOS pill → X1 → X2 → X3 → X4 (also X1-Gambling if a Gambling module exists).

## Acceptance criteria
- [ ] Every step reachable without a crash or dead end; screenshots + `snapshot_ui` trees saved.
- [ ] O6 shows Protected (not Partial) when every module ends up shielded (regression check for the
      `OnboardingStore.applyAll` fix).
- [ ] State survives an app relaunch (local persistence) at least once mid-walk.
- [ ] Nothing on a partner screen names an app or site (D6/D7).
- [ ] Results per step in `docs/log/YYYY-MM-DD-mac.md`.
