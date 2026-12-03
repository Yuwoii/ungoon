# DeviceActivityMonitor extension (Phase 0 skeleton — runs only with project.screentime.yml)

Built only by `../../project.screentime.yml` (flag `UNGOON_FAMILY_CONTROLS`, PHASE 1, paid team).
Extension point `com.apple.deviceactivity.monitor-extension`; principal class `DeviceActivityMonitorExtension`
(subclass of `DeviceActivityMonitor`).

Job: schedules and allowances (brief F5) — apply/lift shields at interval start/end and threshold events, track
allowance minutes per module, end lock periods, and write a **heartbeat** timestamp to the App Group that the app
relays to the backend watchdog (brief F8). Also part of the self-check that expected shields are applied (risk 2).
Only module IDs, counts and timestamps leave the device (brief D7). Bundle ID
`ch.phish.ungoon.DeviceActivityMonitor` (final, brief D1). Skill: `screen-time-adapter`.
