# DeviceActivityMonitor extension (runs only with project.screentime.yml)

Built only by `../../project.screentime.yml` (flag `UNGOON_FAMILY_CONTROLS`, PHASE 1, paid team).
Extension point `com.apple.deviceactivity.monitor-extension`; principal class `DeviceActivityMonitorExtension`
(subclass of `DeviceActivityMonitor`).

Job today:
- **Re-shield after an open** (05 User Flows G11, Improvement Round 1 Step 1): the app's `openSession` starts a
  one-off monitor `ungoon.reshield.<slot>` that begins when the open ends (≥ 15 min long). In `intervalDidStart`
  this extension re-applies the slot through `ShieldApplier` (per-slot store only, never the shared web store),
  clears `shield.session.<slot>` and records a heartbeat. A newer open of the same slot is left alone
  (`ReshieldDecision`). The app's self-check on every foreground is the safety net (PF-18). Timing is
  **UNVERIFIED** until the device check.
- A **heartbeat** timestamp in the App Group on every callback, which the app relays to the backend watchdog (F8).

Still TODO (brief F5): apply/lift shields at schedule interval start/end and threshold events, track allowance
minutes per module, end lock periods. Only module IDs, counts and timestamps leave the device (brief D7). Bundle ID
`ch.phish.ungoon.DeviceActivityMonitor` (final, brief D1). Skill: `screen-time-adapter`.
