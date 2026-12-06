import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Round 1 Step 5 (Hearth, 2026-12-06; 06 Wireframes §2.2 "Hearth block screen", §6, §11): `ShieldPreview` renders
/// from the same `ShieldStyleSpec` as the ShieldConfiguration extension, and the block screen is identical for every
/// level except the words (same surface, same mark).
@Suite("Block-screen preview content (Step 5, Hearth)")
struct ShieldPreviewContentTests {
  private static let levels: [Level] = [.nudge, .commit, .lockdown]

  @Test(
    "The preview uses exactly the extension's style spec", arguments: ShieldStyleVariant.allCases)
  func sameSpecAsTheExtension(variant: ShieldStyleVariant) {
    for level in Self.levels {
      let content = ShieldPreviewContent(level: level, variant: variant)
      #expect(content.style == ShieldStyle.resolve(level: level, variant: variant))
      #expect(content.level == level)
      #expect(content.variant == variant)
    }
  }

  @Test("Only the words change between levels (same colours, same mark)", arguments: ShieldStyleVariant.allCases)
  func onlyWordsChange(variant: ShieldStyleVariant) {
    let contents = Self.levels.map { ShieldPreviewContent(level: $0, variant: variant) }
    #expect(Set(contents.map(\.style.palette.markDisk)).count == 1)
    #expect(Set(contents.map(\.style.palette.markRing)).count == 1)
    #expect(contents.allSatisfy { $0.style.palette == contents[0].style.palette })
    #expect(Set(contents.map(\.title)).count == 3)
    #expect(contents.allSatisfy { $0.primaryLabel == "Close" && $0.secondaryLabel == "Get help" })
  }

  @Test func textsMirrorTheExtensionCopy() {
    #expect(ShieldPreviewContent.title(level: .nudge, module: "Gaming") == "Gaming: pause first")
    #expect(
      ShieldPreviewContent.title(level: .commit, module: "Porn") == "Porn: wait, then say why")
    #expect(
      ShieldPreviewContent.title(level: .lockdown, module: "Gambling") == "Gambling is locked")
    #expect(!ShieldPreviewContent.title(level: .commit, module: "Gaming").contains("pause"))
    #expect(
      ShieldPreviewContent.subtitle(level: .nudge)
        == "Take a moment. Get help opens a pause in Ungoon.")
    #expect(ShieldPreviewContent.subtitle(level: .commit) == "Get help starts the wait in Ungoon.")
    #expect(ShieldPreviewContent.subtitle(level: .lockdown) == "Get help has tools for the urge.")
    for level in Self.levels {
      #expect(ShieldPreviewContent.title(level: level, module: "Custom 3").count <= 32)
      #expect(ShieldPreviewContent.subtitle(level: level).count <= 90)
    }
  }

  @Test func labelsForTheBoard() {
    #expect(Self.levels.map(ShieldPreviewContent.screenID) == ["S1", "S2", "S3"])
    #expect(
      ShieldStyleVariant.allCases.map(ShieldPreviewContent.variantLabel) == ["Hearth", "B", "C", "Plain"])
  }

  @Test("Hearth: Mist surface, light blur, deep-sage title, Sage \"Close\" with white label, Sage \"Get help\"")
  func hearthPalette() {
    for level in Self.levels {
      let palette = ShieldPreviewContent(level: level, variant: .hearth).style.palette
      #expect(palette.blur == .lightMaterial)
      #expect(palette.surface == .brand(.shieldSurface, BrandRGB(hex: 0xE3EEE9)))
      #expect(palette.surface?.rgb == Hearth.mist)
      #expect(palette.title == .brand(.shieldTitle, BrandRGB(hex: 0x1E4A41)))
      #expect(palette.subtitle == .brand(.shieldSubtitle, BrandRGB(hex: 0x4A5A55)))
      #expect(palette.button == .brand(.shieldButton, BrandRGB(hex: 0x2F6B5E)))
      #expect(palette.button.rgb == Hearth.sage)
      #expect(palette.buttonLabel == .brand(.shieldButtonLabel, BrandRGB(hex: 0xFFFFFF)))
      // "Get help" is the same Sage as the button, so the two read as one pair (feedback #2).
      #expect(palette.secondaryLabel.rgb == palette.button.rgb)
      #expect(palette.secondaryLabel.token == .shieldSecondaryLabel)
      // The icon: Oat mark on a Sage disk (feedback #1).
      #expect(palette.markDisk == Hearth.sage)
      #expect(palette.markRing == Hearth.oat)
    }
  }

  @Test("Every Hearth slot is a fixed brand colour (no system colour, nothing dynamic)")
  func hearthIsFixed() {
    let palette = ShieldPreviewContent(level: .commit, variant: .hearth).style.palette
    let slots = [palette.surface, palette.title, palette.subtitle, palette.button, palette.buttonLabel,
                 palette.secondaryLabel]
    #expect(slots.allSatisfy { $0?.rgb != nil })
  }

  @Test("Hearth text on the block screen meets 4.5:1; the mark reads on its disk and the disk on Mist")
  func hearthContrast() {
    let palette = ShieldPreviewContent(level: .nudge, variant: .hearth).style.palette
    let mist = Hearth.mist
    #expect(ContrastMath.ratio(palette.title.rgb!, mist) >= 4.5)
    #expect(ContrastMath.ratio(palette.subtitle.rgb!, mist) >= 4.5)
    #expect(ContrastMath.ratio(palette.secondaryLabel.rgb!, mist) >= 4.5)
    #expect(ContrastMath.ratio(palette.buttonLabel.rgb!, palette.button.rgb!) >= 4.5)
    #expect(ContrastMath.ratio(palette.markRing, palette.markDisk) >= 3)
    #expect(ContrastMath.ratio(palette.markDisk, mist) >= 3)
  }

  @Test("Same mark on every block screen: every level and Plain use the Hearth mark")
  func sameMarkEverywhere() {
    let hearth = ShieldPreviewContent(level: .nudge, variant: .hearth).style.palette
    for level in Self.levels {
      let plain = ShieldPreviewContent(level: level, variant: .plain).style.palette
      #expect(plain.markDisk == hearth.markDisk && plain.markRing == hearth.markRing)
      let other = ShieldPreviewContent(level: level, variant: .hearth).style.palette
      #expect(other.markDisk == hearth.markDisk && other.markRing == hearth.markRing)
    }
  }

  @Test("Hearth, B and C draw an opaque surface; Plain keeps Step 1's blur only")
  func surfaceOnlyForBrandVariants() {
    #expect(ShieldPreviewContent(level: .nudge, variant: .plain).style.palette.surface == nil)
    #expect(ShieldPreviewContent(level: .nudge, variant: .hearth).style.palette.surface?.rgb == Hearth.mist)
    for variant in [ShieldStyleVariant.hearth, .b, .c] {
      #expect(ShieldPreviewContent(level: .lockdown, variant: variant).style.palette.surface != nil)
    }
  }
}
