import Foundation
import Testing

@testable import UngoonCore

/// 06 Wireframes §6 shared shield rules + §11, AR-13, PF-33 (Round 1 Step 5c prep): the block-screen ring mark that
/// `BrandMarkRenderer` (UIKit) and `ShieldPreview` (SwiftUI) both draw.
@Suite("Block-screen ring mark geometry")
struct BrandMarkGeometryTests {
  @Test func glyphSitsInsideTheDiskWithAMargin() {
    let frame = BrandMarkGeometry.glyphFrame(markSide: 180)
    #expect(abs(frame.x - 36) < 1e-9)
    #expect(abs(frame.y - 36) < 1e-9)
    #expect(abs(frame.side - 108) < 1e-9)
    // The glyph's outer edge (a circle of diameter = glyph side) stays inside the disk, with at least one stroke
    // width of disk around it so the ring never touches the disk's edge.
    let diskRadius = 180 * BrandMarkGeometry.diskDiameterRatio / 2
    let glyphOuterRadius = frame.side / 2
    let stroke = frame.side * LevelGlyphSpec.strokeRatio
    #expect(diskRadius - glyphOuterRadius >= stroke)
  }

  @Test func glyphIsLargeEnoughToReadAtShieldSize() {
    // At a guessed rendered size of ~60 pt (PF-33, UNVERIFIED) the glyph is still ≥ 30 pt with a ≥ 4 pt stroke.
    let glyph = 60 * BrandMarkGeometry.glyphSideRatio
    #expect(glyph >= 30)
    #expect(glyph * LevelGlyphSpec.strokeRatio >= 4)
  }

  @Test func bitmapSizeIsFixed() {
    #expect(BrandMarkGeometry.defaultPointSize == 90)
    #expect(BrandMarkGeometry.renderScale == 3)
  }

  @Test("The bitmap stays small for the extension but sharp at the guessed ~60 pt shield size")
  func bitmapIsSmallButSharp() {
    let pixels = BrandMarkGeometry.defaultPointSize * BrandMarkGeometry.renderScale
    // At least @3x of the guessed rendered size (PF-33, UNVERIFIED) …
    #expect(pixels >= 60 * 3)
    // … and at most ~0.3 MB decoded RGBA (4 bytes per pixel).
    #expect(pixels * pixels * 4 <= 300_000)
  }

  @Test(
    "Every variant's mark ring reads on its disk (≥ 3:1, graphics)",
    arguments: ShieldStyleVariant.allCases)
  func markRingContrast(variant: ShieldStyleVariant) {
    let palette = ShieldStyle.palette(variant)
    #expect(ContrastMath.ratio(palette.markRing, palette.markDisk) >= 3)
  }

  @Test("The mark differs between levels only by the glyph", arguments: ShieldStyleVariant.allCases)
  func markDiffersOnlyByGlyph(variant: ShieldStyleVariant) {
    let specs = [Level.nudge, .commit, .lockdown].map {
      ShieldStyle.resolve(level: $0, variant: variant)
    }
    #expect(Set(specs.map(\.palette.markDisk)).count == 1)
    #expect(Set(specs.map(\.palette.markRing)).count == 1)
    #expect(Set(specs.map(\.glyph.filledArcFraction)).count == 3)
  }

  @Test func offMarkUsesTodaysIconColours() {
    let palette = ShieldStyle.palette(.off)
    #expect(palette.markDisk.hexString == "#143C44")
    #expect(palette.markRing.hexString == "#EBF0EF")
  }
}
