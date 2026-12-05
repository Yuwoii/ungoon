# 2026-12-05 — NUC: Improvement Round 1, Step 5-prep "New look — preparation only"

Host: `adguard-srv` (Linux). Branch `round1`. Plan: vault `05_Projects/Ungoon/07 Improvement Round 1` (Step 5). The
Mac was offline overnight: **nothing in this step has been compiled by Xcode yet.** Committed on branch `round1` by the
step gate (not pushed). Direction (decision 5.1) is **not picked**: only the comparison tools are built.

## Final gate (before commit, 2026-12-05)
- `swift test` in `apps/ios/Packages/UngoonCore`: **379 tests, 32 suites, all pass**.
- `scripts/app-typecheck-linux.sh`: **green**, 513 tests in 57 suites.
- `scripts/verify.sh`: **PASS** (pgTAP 330 in 6 files, Deno 50, OpenAPI lint, spec mirror); afterwards
  `docker ps | grep supabase` empty. `backend/` and `api/` unchanged; nothing deployed to hosted Supabase.
- No fixes were needed at this gate. The log was renamed from `…-step5prep.md` to `…-step5-prep.md`; plan and weekly
  log links updated.

## Decisions taken overnight (orchestrator; the owner may overturn any of them)
- **5.1 direction: not picked** (owner's choice). Only the picture board and the TestFlight "Block-screen style"
  switch Off · A · B · C are prepared, so the owner can compare on the phone.
- **5.2 Lockdown not red: yes.** Red is used only for faults (LevelBadge / ProtectionDot / StatusBanner).
- **5.3 mascot: nowhere.**
- Preview mark in the Simulator build drawn with SwiftUI from the same geometry; `project.yml` unchanged (see slice 4).
- Mark size 90 pt @3x with a small cache; Off variant keeps Step 1 system colours (see review fixes).

## What the owner checks on device (TestFlight, after the Mac build)
- Check 11 first: Settings › Debug › "Block-screen style" A / B / C, then reopen a blocked app; also "Preview block
  screen" in the same Debug section.
- Checks 1–5 for each style: icon clearly visible in light and dark, "Close" readable (send a screenshot so the
  button colour can be compared with the set value), "Get help" looks tappable, same look for every module, level
  symbols look like one family and Lockdown is not red.
- Checks 6–7 (already in this build): Home rows show one level symbol and no lock pair; the module page shows one
  level symbol and a calendar line like "until 3 Mar" (M2-Locked shows the date only once).
- Then pick the direction (5.1). Checks 8–10 (app-wide look, Increase Contrast + largest text, new icon) wait for
  that pick.

## Gate result (NUC, after slice 4)
- `swift test` in `apps/ios/Packages/UngoonCore`: **378 tests, 32 suites, all pass** (Swift 6.4.2).
- `scripts/app-typecheck-linux.sh`: **green**, 511 tests in 57 suites, warnings as errors.
- `scripts/verify.sh`: **PASS** (vault / spec mirror changed; pgTAP 330 in 6 files, Deno 50, OpenAPI lint); afterwards
  `docker ps | grep supabase` empty. `backend/` and `api/` unchanged; nothing deployed to hosted Supabase.

## What was built (four slices)
1. **Core tokens** (UngoonCore `Design/`): `BrandTokens.swift` (`BrandRGB`, `BrandAppearance`, `BrandDirection`,
   24 `BrandToken`s from Wireframes §2.2, `BrandPalette` for A / B / C and the interim teal ramp), `ContrastMath`,
   `LevelGlyphSpec`, `ShieldStyle` (`ShieldStyleVariant`, `ShieldPalette`, `ShieldStyleSpec`,
   `ShieldStyle.resolve(level:variant:)`); contrast tests for every declared pair in all four appearances. The interim
   light Nudge value was corrected to #55908A (the first draft failed 3:1 on the grouped background).
2. **App theme + level glyphs:** `Components/BrandResolution.swift` (Linux-tested), `Theme.swift`, `LevelGlyph.swift`,
   `ModuleBadgeContent.swift`; LevelBadge / ProtectionDot / StatusBanner use tokens, red only for faults; lock periods
   are a calendar line ("until 3 Mar"), never a second lock glyph. No direction applied app-wide.
3. **Debug switch:** TestFlight Settings › Debug "Block-screen style" Off · A · B · C writes App Group
   `debug.shieldStyleVariant` (`"A"`/`"B"`/`"C"`, Off removes the key) through `ShieldSubtitleWriter`.
4. **Block-screen mark + preview** (this slice):
   - UngoonCore `Design/BrandMarkGeometry.swift`: disk + glyph inset (0.2), 90 pt @3x (was 180 pt; see review fixes); tests in
     `BrandMarkGeometryTests` (glyph inside the disk with ≥ 1 stroke of margin, readable at ~60 pt, ring ≥ 3:1 on the
     disk for every variant, only the glyph differs between levels, Off = today's icon colours).
   - `Extensions/Shared/BrandUIKit.swift` (UIKit only, `#if UNGOON_FAMILY_CONTROLS` like every Shared file):
     `UIColor(BrandRGB)` (fixed), `UIColor.shield(ShieldPaint)`, `UIBlurEffect.Style(ShieldBlurKind)`,
     `BrandMarkRenderer.image(level:disk:ring:size:)` + `image(for:)` — `UIGraphicsImageRenderer` with a light-trait
     format, scale 3, standard range, not opaque; disk, track (ring colour at `trackOpacity`), level arc with round caps
     or closed ring, sealed centre; returned `.alwaysOriginal`. No assets, no SF Symbols; cached per level and colours (see review fixes).
   - `Extensions/ShieldConfiguration/ShieldConfigurationExtension.swift`: the interim SF-Symbol `icon(for:)` is
     replaced at the same call site by `icon(for: ShieldStyleSpec)` → `BrandMarkRenderer`. All colours come from
     `ShieldStyle.resolve(level:variant:)`. The variant is read only under `#if DEBUG || DEBUG_TESTFLIGHT` via the
     existing `ShieldSharedState.debugShieldStyleVariant()` (added in slice 3, so no new helper was needed); otherwise
     `.off`. Off = Step 1 styling unchanged with the ring mark in #143C44 / #EBF0EF; A / B / C = `.dark` blur, opaque
     `shield.surface`, fixed colours. Titles, subtitles and labels unchanged.
   - `App/Sources/Components/ShieldPreviewContent.swift` (SwiftUI-free, Linux-tested; `AppTests/ShieldPreviewContentTests`)
     and `App/Sources/Components/ShieldPreview.swift` (`ShieldMarkView`, `ShieldPreview`, `ShieldPreviewBoard`;
     DEBUG / `DEBUG_TESTFLIGHT` only; 12 #Previews: S1 / S3 × Off / A / B / C, Off dark, B AX5, the board). Opened from
     Settings › Debug "Preview block screen" (replaces the slice-3 TODO). Sample texts are verbatim English (debug
     screen, like the other debug rows; no String Catalog entries).
   - **Choice for the preview mark:** `project.yml` (Simulator) was **not** changed. The Simulator build draws the mark
     with `LevelGlyphShape` + a disk from the same `BrandMarkGeometry`; the Screen Time build (where
     `Extensions/Shared` is already compiled into the app) shows the real `BrandMarkRenderer` bitmap under
     `#if UNGOON_FAMILY_CONTROLS`. So no duplicate symbol and no xcodegen change; nothing to regenerate beyond the usual.
   - **`DEBUG_TESTFLIGHT` in the extensions:** `project.yml` sets it at **project** level for the `TestFlight`
     configuration (`settings.configs.TestFlight`), and every extension target in `project.screentime.yml` sets
     `SWIFT_ACTIVE_COMPILATION_CONDITIONS: "$(inherited) UNGOON_FAMILY_CONTROLS"`, which inherits the project value.
     The extensions are built with the app's configuration as dependencies of the "Ungoon TestFlight" scheme. Read
     from the specs only: **confirm on the Mac** in the generated build settings of `ShieldConfiguration` (TestFlight).
   - `Extensions/ShieldConfiguration/README.md` updated.

## Needs the Mac / Xcode (all UNVERIFIED until then)
- `xcodegen generate` and `--spec project.screentime.yml`; first compile of every SwiftUI / UIKit file from slices 2–4:
  `Theme.swift`, `LevelGlyph.swift`, `ShieldPreview.swift`, `BrandUIKit.swift`, the new ShieldConfiguration mapping
  (watch: `UIGraphicsImageRendererFormat(for:)`, `UIBezierPath` / `UIGraphicsImageRenderer` used from a `nonisolated`
  enum under Swift 6 strict concurrency in the app target with MainActor default isolation, `Color(ShieldPaint)`
  overload resolution next to `Color(BrandRGB)` / `Color(BrandResolution)`).
- Full AppTests on the Mac; previews in light, dark, AX5 and Increase Contrast (M1, M2, LevelBadge, ShieldPreview
  S1 / S3 × Off / A / B / C).
- `DEBUG_TESTFLIGHT` visible in the ShieldConfiguration target's TestFlight build settings.
- TestFlight build with the debug row; owner on-device check 11 (switch A / B / C, reopen a blocked app) and checks
  1–5 for the block screen.
- PF-33 device notes: rendered icon size / cropping, whether iOS re-tints the bitmap, whether the opaque surface stays
  opaque through the `.dark` blur, sampled "Close" colour vs the set value, behaviour after a system appearance switch.

## Picture board (decision 5.1)
Private claude.ai page "Ungoon — 3 design directions": https://claude.ai/artifact/CaTtxMygRm4bmSoESehnFJ. Its
**bottom row "Block screens · §2.2"** (added 2026-12-05) shows the A / B / C block screens and the level-glyph row with
exactly the `ShieldStyle` / Wireframes §2.2 values the TestFlight switch uses. The rows above it are an earlier draft
with other working names (Hearth / Night Shift / Field Notes) and other colours; some of their artboards (B Shield /
Urge, all of C) are listed but were never drawn.

## Review fixes (2026-12-05, after the slice gate)
- **M2-Locked showed the lock date twice** (header `LockPeriodLine` + the info-symbol "Locked until …" banner). Now
  `ModuleDetailStore.headerLockLineEnd` is nil on M2-Locked and the locked banner is the calendar line
  (`LockPeriodLine(showsTime: true)` + "You can make it stronger, not weaker, until then."), as in Wireframes
  M2-Locked. Other variants with an active lock (M2-PendingChange) keep the header line. `lockLineCount` + AppTest
  "M2-Locked renders exactly one lock-date line".
- **Off block screen colours:** `UIColor.init(_: ShieldPaint)` wrapped `.label` etc. in `UIColor(dynamicProvider:)`;
  replaced by the factory `UIColor.shield(_:)`, which returns the named system colour itself (Step 1's objects). A
  closure-provider colour may not survive the trip to the system shield UI (UNVERIFIED; forums 734995 / 762306).
- **Mark size:** `BrandMarkGeometry.defaultPointSize` 180 → 90 pt (270 px @3x, ~0.3 MB decoded, was ~1.17 MB);
  `BrandMarkRenderer` caches one bitmap per (level, colours, size) in an `NSCache` (countLimit 12). New PF-33 device
  row: compare the rendered size.
- **Accent:** `UIColor(BrandResolution)` mapped `.accent` to `.tintColor` resolved from traits (= system blue, not
  the app's accent). Now `UIColor(named: "AccentColor") ?? .systemBlue`, and `Color.brand(_:)` returns the SwiftUI
  system colour (`Color.accentColor`, …) whenever `BrandResolver.uniformSystemColor` says the token is the same
  system colour in every appearance, so it agrees with `BrandColor`. AppTest added.
- Specs: Wireframes M2-Locked Level row without "(lock)" + VoiceOver hint line; picture board linked in plan, brief,
  PRD Q16; Tech Architecture + plan say 90 pt; weekly-log entry added.
- Gate after the fixes: UngoonCore **379** tests, app typecheck **513** tests, `verify.sh` PASS (pgTAP 330, Deno 50, OpenAPI lint); `docker ps | grep supabase` empty afterwards.

## Not in this step
App-wide direction, AccentColor / `scripts/gen-colorsets`, app icon (Icon Composer), device checks, any hosted deploy.
