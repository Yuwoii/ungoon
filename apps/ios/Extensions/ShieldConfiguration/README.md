# ShieldConfiguration extension (Phase 0 skeleton — runs only with project.screentime.yml)

Built only by `../../project.screentime.yml` (flag `UNGOON_FAMILY_CONTROLS`, PHASE 1, paid team).
Extension point `com.apple.ManagedSettingsUI.shield-configuration-service`; principal class
`ShieldConfigurationExtension` (subclass of `ShieldConfigurationDataSource`).

Job: draw the shield per module **level** (brief D5): Nudge = pause screen with "Open anyway" / "Close" and the
opens-left count; Commit = growing cooldown, typed reason, allowance left; Lockdown = hard shield with "Ask partner"
or the lock-period end date. Reads module config from the App Group (`group.ch.phish.ungoon`, PROVISIONAL).
No network. Never writes app or site names anywhere that leaves the device (brief D7). Bundle ID
`ch.phish.ungoon.ShieldConfiguration` (PROVISIONAL). Skill: `screen-time-adapter`.
