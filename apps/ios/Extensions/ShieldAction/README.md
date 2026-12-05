# ShieldAction extension (runs only with project.screentime.yml)

Built only by `../../project.screentime.yml` (flag `UNGOON_FAMILY_CONTROLS`, PHASE 1, paid team).
Extension point `com.apple.ManagedSettings.shield-action-service`; principal class `ShieldActionExtension`
(subclass of `ShieldActionDelegate`).

Job (05 User Flows G2 / G3, Improvement Round 1 Step 1): answer the two shield buttons. The outcome comes from
UngoonCore's `ShieldButtonPolicy`.
- **Close** (primary) → `.close`.
- **Get help** (secondary, `ShieldCopy.getHelp`) → first, synchronously, append a v2 hand-off record to the App Group
  (`shield.handoffs`: id, optional slot, the tapped token as opaque bytes, time), then `.openParentalControlsApp`
  (iOS 26.5+, PF-10). A token that matches no module still hands off (slot nil → X1-Shield-Generic, PF-09).
- Secondary-submenu items (iOS 26.4; we never configure a submenu) and unknown future cases → `.close`.

No notification (slice F dropped with the 26.5 minimum), no network, no lifting here: the app opens the target
after the pause or the wait. The token never leaves the App Group (brief D7). **UNVERIFIED until the device check:**
`.openParentalControlsApp` under individual authorization. Bundle ID `ch.phish.ungoon.ShieldAction` (final, brief
D1). Skill: `screen-time-adapter`.
