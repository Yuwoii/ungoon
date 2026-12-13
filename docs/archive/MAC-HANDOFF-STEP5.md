# Mac hand-off — Round 1 Step 5 "Hearth" (2026-12-06)

> **Finished — kept for history (archived 2026-12-13).** Do not run this hand-off again. All its work is merged into `main`. The MacBook is broken since about 2026-12-10; iOS builds run on GitHub Actions (`.github/workflows/ci.yml`). Current state: `README.md`, `CLAUDE.md` and vault `07 Improvement Round 1`.

Step 5 (the new look, direction A "Hearth") is on branch `round1`: `git switch round1`.

It was written on the NUC with the Mac offline, so **no SwiftUI or UIKit code of this step has been compiled**.
The Linux gate is green:
- UngoonCore `swift test`: 394 tests.
- `scripts/app-typecheck-linux.sh`: 529 tests.
- `check-no-sos.sh`, `check-privacy-allowlist.sh` and `check-why-media-guards.sh` pass.
- The String Catalog has 707 keys, all with German.
- Review fixes after the first hand-off (2026-12-06): explicit colour scheme on the Get help cover, dark-mode `errorText`, O1 page 2 "servers" copy (see task 3). The test counts above are from before them; the final counts are in `docs/log/2026-12-06-round1-step5.md`.

`backend/` and `api/` are unchanged, and nothing was deployed.

## What's in it
Step 5 was built in four slices:

| Slice | What |
|---|---|
| 5.1 | Hearth tokens in UngoonCore. The interim teal and blue are gone, and the levels are three dots. |
| 5.2 | App-wide theme (`HearthStyle`, `Theme`, cards, level dots, Get help in Ember) and AccentColor from `gen-colorsets.sh`. |
| 5.3 | Light Mist block screen, the code-drawn mark, and the debug switch Hearth / B / C / Plain. |
| 5.4 | New app icon, privacy copy, build number 3. |

Slice 5.4 has three parts:
- **App icon.** The mark is an open ring with a dot, Sage on Oat. `scripts/gen-appicon.sh` generates it from `BrandMarkGeometry` into `AppIcon.appiconset`, with three variants:
  - Any: opaque, Sage on Oat.
  - Dark: light sage on a transparent background.
  - Tinted: a white mark on a transparent background.
- **Copy.** Picks, your own sites and Custom names are in the normal iPhone/iCloud backup, so the copy now says "never sent to Ungoon" instead of "stays on this phone". The changes are in M9's footer, the M1 Custom name footer and hint, and O1 page 2 ("The apps and sites you block are never sent to Ungoon's servers.", DE "… werden nie an die Server von Ungoon gesendet."; "servers" added in a review fix, because the app itself does receive the sealed tokens). The why text and Commit reasons are also in the backup, so these changed too (review fix, 2026-12-06): the X4 footer and its VoiceOver label ("Your why. Never sent to Ungoon."), the S6 reason field ("Your reason, at least 15 characters. Never sent to Ungoon."), the M7 reason hint ("Never sent to Ungoon.") and T2 signed out ("No account. Nothing is sent to Ungoon. You only need one to pair with a partner."). Why photos and videos are excluded from the backup and keep "only on this phone".
- **Build number.** `CURRENT_PROJECT_VERSION` = 3 in `project.yml` **and** `project.screentime.yml`. `ProjectBuildNumberTests` checks that the two match.

## Read first
- Vault `05_Projects/Ungoon/07 Improvement Round 1.md`, Step 5, and `06 Wireframes.md` §2.2, §6, §10, §11.
- `research/platform-facts.md` PF-33.

## Tasks
1. Generate both projects: `xcodegen generate` and `xcodegen generate --spec project.screentime.yml`.
2. Build and test:
   - Run `UNGOON_SIM="iPhone 18 Pro" scripts/verify.sh` (the default iPhone 17 is an iOS 26.3 simulator and is refused).
   - Run the full AppTests and the UngoonCore tests.
   - Aim for 0 compiler warnings. Expect first-compile fixes in `HearthStyle`, `Theme`, `LevelGlyph`, `ShieldPreview`, `BrandUIKit.swift` and `ShieldConfigurationExtension.swift`.
3. Walk every screen with ios-build-verify in four modes: light, dark, AX5 and Increase Contrast. Take a screenshot of each.
   - M1 Home, including the Custom name field. Its footer must read "The name is never sent to Ungoon…".
   - M2 module page: one row of level dots and, for a lock period, a calendar line "until …". No lock pair.
   - M9 web blocking. Its footer must read "Sites are never sent to Ungoon."
   - O1 both pages. Page 2's title must read "What you pick stays private."
   - X2 urge guide: always dark, and Increase Contrast still applies. With the **phone in light mode**, the status bar (time, battery) and nav bar must be light on the dark ground (`.preferredColorScheme` on the cover). After closing the cover, Home must still be light.
   - X2 → X3 → hub walk (review fix 2026-12-06): the cover now always gets an **explicit** scheme. RootView and T6 read `@Environment(\.colorScheme)` outside the cover and pass it as `GetHelpView(store:phoneColorScheme:)`; the cover uses `.dark` during X2 and that value otherwise, for both `.environment(\.colorScheme, …)` and `.preferredColorScheme(…)` (never nil). On a **light-mode phone**: open Get help (hub light) → start the urge guide (X2 dark, status bar light-on-dark) → let it finish to X3 (light again, status bar dark-on-light) → back to the hub (light) → close the cover to Home (light). Check the status bar and the colours at each stage, and repeat once with the phone in dark mode (everything dark). If X3 or the hub stays dark, present X2 as its own nested `.fullScreenCover` with a constant `.preferredColorScheme(.dark)` instead.
   - Error red in dark mode (review fix 2026-12-06): `Color.errorText` is now #FF8A80 in dark (#FFA59E with Increase Contrast), not the system red #FF453A (4.44:1 on Cocoa rows). Check "Turn off {Module}", "Delete module" (M2 danger section), "Delete account" (T2), "Erase notes and photos" (T7), "Unpair" (P1), the P5–P8 "Deny" pills and the X4 "That's over …" error in dark mode. Menu, alert and confirmation-dialog buttons stay the system's own red.
   - M1 Home toolbar: the brand mark has **no** glass capsule behind it (`.sharedBackgroundVisibility(.hidden)`), at iOS 26.5 and 27.
   - M4 level picker: a KindIcon header, a Sage `checkmark.circle.fill` on the selected card, an empty grey circle on the others.
   - M7 Commit reason: the counter is grey with ✕ / ✓ (no orange); VoiceOver reads "8 of 15 characters".
   - ShieldPreview S1–S3 from Settings › Debug.
   - Settings › Debug "Block-screen style": switch Hearth / B / C / Plain and check that each preview changes.
   - Also check German for the changed strings (M9, M1 Custom name, O1 page 2, X4, S6, M7, T2).
4. Check the app icon in Xcode's asset catalog and on the Simulator home screen in Default, Dark and Tinted. There should be no warning about an unassigned or alpha-channel image. The Any PNG is RGB with no alpha.
5. Confirm no interim blue is left:
   - AccentColor is Sage (`2F6B5E` / `8CC2B3`).
   - No `#0055CC` or `#409CFF` appears in the UI.
   - systemBlue appears only in the debug "Plain" block screen.
6. Archive build 3 with the **"Ungoon TestFlight"** scheme (`DEBUG_TESTFLIGHT` on) and include the App Review note from the plan. **Don't upload**: tell the owner when the archive is ready.

If you change the icon geometry or colours, change UngoonCore (`BrandMarkGeometry`, `AppIconAsset`) and rerun `scripts/gen-appicon.sh` on the NUC (or on the Mac after `pip3 install pillow`). Never edit the PNGs by hand: `scripts/gen-appicon.sh --check` would fail.

## Owner checks on the device (PF-33 and Step 5 checks)
- The block-screen icon is clearly visible on every blocked app, with the phone in light and in dark. Note its size on screen: it should be sharp, not cropped and not blurry.
- Take a screenshot of a block screen so we can sample the "Close" button's colour against Sage #2F6B5E.
- "Get help" (Sage on Mist) looks like something you can tap.
- Mist stays solid and readable under the light blur, and the block screen does not glare at night in dark mode.
- Switch the block screen between Hearth, B, C and Plain in Settings › Debug and look at each.
- Change light/dark **after** a block screen is set up. Does the block screen follow?
- Plain style: the title and subtitle still follow light/dark.
- On Home and the module page, each module shows one set of level dots and no lock pair. Lockdown is not red.
- With Increase Contrast and the largest text size, everything stays readable.
- The home-screen icon looks right in Default, Dark and Tinted.

## Finish
- Commit on a new branch `mac/2026-12-06-step5`. Don't push: the NUC fetches it.
- Write `docs/log/2026-12-06-mac-step5.md` with:
  - what you fixed
  - what you couldn't verify
  - the owner's on-device checklist for build 3
  - the PF-33 notes
