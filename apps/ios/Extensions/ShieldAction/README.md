# ShieldAction extension (Phase 0 skeleton — runs only with project.screentime.yml)

Built only by `../../project.screentime.yml` (flag `UNGOON_FAMILY_CONTROLS`, PHASE 1, paid team).
Extension point `com.apple.ManagedSettings.shield-action-service`; principal class `ShieldActionExtension`
(subclass of `ShieldActionDelegate`).

Job: handle the shield buttons — count Nudge "Open anyway" taps against the daily open limit, start Commit
cooldowns, and for Lockdown queue an **unlock request** (module ID + requested minutes only) in the App Group for
the app to send to the partner (brief F7). Rules come from `UngoonCore`. No app/site identity ever leaves the device
(brief D7). Bundle ID `ch.phish.ungoon.ShieldAction` (final, brief D1). Skill: `screen-time-adapter`.
