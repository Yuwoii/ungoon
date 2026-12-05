# ShieldConfiguration extension (runs only with project.screentime.yml)

Built only by `../../project.screentime.yml` (flag `UNGOON_FAMILY_CONTROLS`, PHASE 1, paid team).
Extension point `com.apple.ManagedSettingsUI.shield-configuration-service`; principal class
`ShieldConfigurationExtension` (subclass of `ShieldConfigurationDataSource`).

Job (05 User Flows S1–S3, G3; Improvement Round 1 Step 1): draw one block screen per module **level** with primary
"Close" and secondary `ShieldCopy.getHelp` ("Get help") on every level, no submenu.
- Titles: "{Module}: pause first" (Nudge), "{Module}: wait, then say why" (Commit, never "Pause"), "{Module} is locked"
  (Lockdown). {Module} = the kind or "Custom 1…3", never the app or site name.
- Subtitle: app-written state, **read only** from `shield.subtitleState.<slot>` ("No opens left today.", "Locked until
  …", "Request sent at …"), otherwise a default line per level. This extension never writes the App Group.
- Interim icon: a fixed-colour SF Symbol drawn in code and returned `.alwaysOriginal` (no asset); Step 5c swaps it.

Strings: `../Shared/Localizable.xcstrings` (EN + DE). No network. Never writes app or site names anywhere (brief D7).
Bundle ID `ch.phish.ungoon.ShieldConfiguration` (final, brief D1). Skill: `screen-time-adapter`.
