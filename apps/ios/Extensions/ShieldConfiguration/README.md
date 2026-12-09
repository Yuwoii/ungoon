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
- Look (Step 5, ✅ Hearth 2026-12-06, brief D11; 06 Wireframes §2.2 "Hearth block screen", §6 shared shield rules):
  one fixed look for every module and level; only the words change. Every slot comes from one `ShieldStyleSpec`
  (UngoonCore `ShieldStyle.resolve(level:variant:)`), the same spec the in-app `ShieldPreview` draws.
  - **Hearth** (default): light blur (`.systemMaterialLight`) under an opaque Mist #E3EEE9 background; title deep
    sage #1E4A41; subtitle #4A5A55; "Close" white on Sage #2F6B5E; "Get help" in Sage #2F6B5E (the same hue as the
    button, so the two read as a pair, feedback #2). All colours are fixed (non-dynamic) `UIColor`s, so the shield
    looks the same whatever the phone's light / dark setting (PF-33).
  - **Icon**: the {{APP}} mark (an open ring with a dot) in Oat #FBF6F0 on a Sage disk, the **same for every level**
    (no level glyph on the block screen). Drawn in code by `BrandMarkRenderer` (`../Shared/BrandUIKit.swift`) from
    UngoonCore `BrandMarkGeometry` with `UIGraphicsImageRenderer`, 90 pt @3x = 270 px, light-trait format, cached per
    style (its colours) in an `NSCache`, `.alwaysOriginal`; no asset, no SF Symbol (forums 734995 / 762306). Colours
    go through `UIColor.shield(_:)`, which returns the named system colour itself for Plain (Step 1's objects).
  - **Debug switch** (DEBUG / `DEBUG_TESTFLIGHT` builds only): the variant is read from the App Group key
    `debug.shieldStyleVariant` (`ShieldSharedState.debugShieldStyleVariant()`, read only here; written by T1
    Settings › Debug "Block-screen style" Hearth · B · C · Plain). `"B"` / `"C"` = the comparison block screens of
    the picture board (dark blur, opaque dark surface, fixed colours); `"off"` = **Plain**, Step 1's styling
    (`.systemThickMaterial`, no background colour, `.label` / `.secondaryLabel`, white on `.systemBlue` "Close",
    white second button label) with the Hearth mark as the icon. A missing key, `"A"` (the old prep value) or any
    unknown value is Hearth. An App Store build is always Hearth.
  - `DEBUG_TESTFLIGHT` reaches this target: `project.yml` sets it at project level for the TestFlight configuration,
    and this target's `SWIFT_ACTIVE_COMPILATION_CONDITIONS` is `$(inherited) UNGOON_FAMILY_CONTROLS` (confirm in the
    generated build settings on the Mac).
- Kept fast and allocation-light (PF-17): a few UserDefaults reads and at most one small (270 px) bitmap per style,
  cached in an `NSCache` that iOS drops under memory pressure; no I/O.
- Mac / device pending (written on the NUC 2026-12-06, not compiled yet): the first compile of the Hearth mark in
  `BrandUIKit.swift` and the light blur mapping; how iOS sizes, crops or tints the icon, whether Mist stays opaque
  under the light blur, whether iOS 27 styles the button differently, and whether a light block screen glares in a
  dark room (fallback in §2.2: the dark Cocoa surface, only `shield.*` values change). PF-33, Step 5 on-device
  checks 1–4 and 11.

Strings: `../Shared/Localizable.xcstrings` (EN + DE). No network. Never writes app or site names anywhere (brief D7).
Bundle ID `ch.phish.ungoon.ShieldConfiguration` (final, brief D1). Skill: `screen-time-adapter`.
