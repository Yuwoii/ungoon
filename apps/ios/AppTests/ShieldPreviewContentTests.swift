import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Round 1 Step 5c prep (06 Wireframes §11): `ShieldPreview` renders from the same `ShieldStyleSpec` as the
/// ShieldConfiguration extension, and the block screen is identical for every level except the glyph.
@Suite("Block-screen preview content (Step 5 prep)")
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

  @Test("Only the glyph changes between levels", arguments: ShieldStyleVariant.allCases)
  func onlyGlyphChanges(variant: ShieldStyleVariant) {
    let contents = Self.levels.map { ShieldPreviewContent(level: $0, variant: variant) }
    #expect(Set(contents.map(\.style.palette.markDisk)).count == 1)
    #expect(contents.allSatisfy { $0.style.palette == contents[0].style.palette })
    #expect(Set(contents.map(\.style.glyph.filledArcFraction)).count == 3)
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
      ShieldStyleVariant.allCases.map(ShieldPreviewContent.variantLabel) == ["Off", "A", "B", "C"])
  }

  @Test("Brand variants draw an opaque surface; Off keeps Step 1's blur only")
  func surfaceOnlyForBrandVariants() {
    #expect(ShieldPreviewContent(level: .nudge, variant: .off).style.palette.surface == nil)
    for variant in [ShieldStyleVariant.a, .b, .c] {
      #expect(ShieldPreviewContent(level: .lockdown, variant: variant).style.palette.surface != nil)
    }
  }
}
