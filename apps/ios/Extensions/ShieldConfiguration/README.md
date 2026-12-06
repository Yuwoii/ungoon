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
- Icon (Step 5c prep, 2026-12-05): the ring mark with the level glyph (◔ Nudge, ◑ Commit, ● Lockdown), drawn in code
  by `BrandMarkRenderer` (`../Shared/BrandUIKit.swift`, `UIGraphicsImageRenderer`, 90 pt @3x = 270 px, cached per
  level and style in an `NSCache`, light-trait format, `.alwaysOriginal`; no asset, no SF Symbol). Colours go through
  `UIColor.shield(_:)`, which returns the named system colour itself for the Off style (Step 1's objects). Geometry from UngoonCore `BrandMarkGeometry` + `LevelGlyphSpec`, the
  same numbers the app's `LevelGlyph` and `ShieldPreview` use. Lockdown is never red.
- Colours: every slot comes from one `ShieldStyleSpec` (UngoonCore `ShieldStyle.resolve(level:variant:)`), identical
  for every module and level except the glyph. The variant is read **only in DEBUG / `DEBUG_TESTFLIGHT` builds** from
  the App Group key `debug.shieldStyleVariant` (`ShieldSharedState.debugShieldStyleVariant()`, read only; written by
  T1 Settings › Debug "Block-screen style"); an App Store build is always Off.
  - **Off** = Step 1's styling unchanged (`.systemThickMaterial`, no background colour, `.label` / `.secondaryLabel`,
    white on `.systemBlue` "Close", `.systemBlue` "Get help") with the ring mark in today's icon colours (#143C44 disk,
    #EBF0EF ring).
  - **A / B / C** = `.dark` blur, opaque `shield.surface`, fixed (non-dynamic) `shield.title`, `shield.subtitle`,
    `shield.button`, `shield.buttonLabel`, `shield.secondaryLabel` (06 Wireframes §2.2 "Candidate block screens").
  - `DEBUG_TESTFLIGHT` reaches this target: `project.yml` sets it at project level for the TestFlight configuration,
    and this target's `SWIFT_ACTIVE_COMPILATION_CONDITIONS` is `$(inherited) UNGOON_FAMILY_CONTROLS` (confirm in the
    generated build settings on the Mac).
- Kept fast and allocation-light (PF-17): a few UserDefaults reads and at most one small (270 px) bitmap per level and style, cached in an
  `NSCache` that iOS drops under memory pressure; no I/O.
- Mac / device pending: the first compile of `BrandUIKit.swift` and this file's new mapping; how iOS sizes, crops or
  tints the icon, and whether the opaque surface survives the blur (PF-33, on-device check 11).

Strings: `../Shared/Localizable.xcstrings` (EN + DE). No network. Never writes app or site names anywhere (brief D7).
Bundle ID `ch.phish.ungoon.ShieldConfiguration` (final, brief D1). Skill: `screen-time-adapter`.
