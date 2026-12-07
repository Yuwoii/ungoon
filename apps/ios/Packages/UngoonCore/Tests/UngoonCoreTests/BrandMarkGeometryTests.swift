import Foundation
import Testing

@testable import UngoonCore

/// 06 Wireframes §2.2 "mark" + "App icon", §6 shared shield rules + §11, AR-13, PF-33 (Step 5, Hearth 2026-12-06):
/// the open ring with a dot that `BrandMarkRenderer` (UIKit), `ShieldPreview` (SwiftUI) and the app icon all draw.
@Suite("Brand mark geometry (open ring with a dot)")
struct BrandMarkGeometryTests {
  private static func approx(_ value: Double, _ expected: Double, tolerance: Double = 1e-9) -> Bool {
    abs(value - expected) <= tolerance
  }

  @Test("The ring is about 300° and open at the top")
  func ringIsOpenAtTheTop() {
    #expect(Self.approx(BrandMarkGeometry.gapDegrees, 60))
    #expect(Self.approx(BrandMarkGeometry.arcFraction * 360, 300))
    #expect(Self.approx(BrandMarkGeometry.gapCentreDegrees, -90))
    // The arc runs clockwise from the gap's right end (-60°) around the bottom to its left end (240°).
    #expect(Self.approx(BrandMarkGeometry.arcStartDegrees, -60))
    #expect(Self.approx(BrandMarkGeometry.arcEndDegrees, 240))
    #expect(Self.approx(BrandMarkGeometry.arcEndDegrees - BrandMarkGeometry.arcStartDegrees, 300))
    // The gap is symmetric about 12 o'clock: both arc ends are at the same height, mirrored left / right.
    let start = BrandMarkGeometry.pointOnRing(degrees: BrandMarkGeometry.arcStartDegrees)
    let end = BrandMarkGeometry.pointOnRing(degrees: BrandMarkGeometry.arcEndDegrees)
    #expect(Self.approx(start.y, end.y))
    #expect(Self.approx(start.x - 0.5, 0.5 - end.x))
    #expect(start.x > 0.5 && start.y < 0.5)  // upper right (y points down)
    // The bottom of the ring is drawn (6 o'clock lies inside the arc).
    #expect(BrandMarkGeometry.arcStartDegrees < 90 && 90 < BrandMarkGeometry.arcEndDegrees)
  }

  @Test("The ring fills its square: outer edge touches the frame")
  func ringFitsTheFrame() {
    let stroke = BrandMarkGeometry.strokeRatio
    #expect(stroke > 0 && stroke < 0.25)
    #expect(Self.approx(BrandMarkGeometry.ringRadiusRatio + stroke / 2, 0.5))
    #expect(BrandMarkGeometry.centre == (0.5, 0.5))
    #expect(BrandMarkGeometry.roundCaps)
  }

  @Test("The dot sits in the gap, on the ring's centre line, without touching the arc")
  func dotSitsInTheGap() {
    let dot = BrandMarkGeometry.dotCentre
    #expect(Self.approx(dot.x, 0.5))
    #expect(Self.approx(dot.y, 0.5 - BrandMarkGeometry.ringRadiusRatio))
    // Inside the frame.
    #expect(dot.y - BrandMarkGeometry.dotDiameterRatio / 2 >= 0)
    // Clear of both round caps.
    #expect(BrandMarkGeometry.dotClearance > 0.03)
    // A visible dot: at least as thick as the ring.
    #expect(BrandMarkGeometry.dotDiameterRatio >= BrandMarkGeometry.strokeRatio)
  }

  @Test("App icon stroke is about 9 % of the icon width; the mark is centred")
  func iconGeometry() {
    #expect(Self.approx(BrandMarkGeometry.iconStrokeRatio, 0.09, tolerance: 0.005))
    let frame = BrandMarkGeometry.markFrame(iconSide: 1024)
    #expect(Self.approx(frame.side, 1024 * BrandMarkGeometry.iconMarkSideRatio))
    #expect(Self.approx(frame.x, frame.y))
    #expect(Self.approx(frame.x * 2 + frame.side, 1024))
    // On the block-screen disk the mark stays inside the circle with a margin of at least one stroke.
    let diskRadius = 1024 * BrandMarkGeometry.diskDiameterRatio / 2
    let markOuterRadius = frame.side / 2
    #expect(diskRadius - markOuterRadius >= frame.side * BrandMarkGeometry.strokeRatio)
  }

  @Test func markIsLargeEnoughToReadAtShieldSize() {
    // At a guessed rendered size of ~60 pt (PF-33, UNVERIFIED) the mark is ≥ 30 pt with a ≥ 4 pt stroke.
    let mark = 60 * BrandMarkGeometry.iconMarkSideRatio
    #expect(mark >= 30)
    #expect(mark * BrandMarkGeometry.strokeRatio >= 4)
  }

  @Test func bitmapSizeIsFixed() {
    #expect(BrandMarkGeometry.defaultPointSize == 90)
    #expect(BrandMarkGeometry.renderScale == 3)
  }

  @Test("The bitmap stays small for the extension but sharp at the guessed ~60 pt shield size")
  func bitmapIsSmallButSharp() {
    let pixels = BrandMarkGeometry.defaultPointSize * BrandMarkGeometry.renderScale
    #expect(pixels >= 60 * 3)
    #expect(pixels * pixels * 4 <= 300_000)
  }

  @Test("Every variant's mark reads on its disk (≥ 3:1, graphics)", arguments: ShieldStyleVariant.allCases)
  func markContrast(variant: ShieldStyleVariant) {
    let palette = ShieldStyle.palette(variant)
    #expect(ContrastMath.ratio(palette.markRing, palette.markDisk) >= 3)
  }

  @Test("The mark is the same for every level", arguments: ShieldStyleVariant.allCases)
  func sameMarkForEveryLevel(variant: ShieldStyleVariant) {
    let specs = Level.allCases.map { ShieldStyle.resolve(level: $0, variant: variant) }
    #expect(Set(specs.map(\.palette.markDisk)).count == 1)
    #expect(Set(specs.map(\.palette.markRing)).count == 1)
  }

  @Test func hearthMarkIsOatOnSage() {
    let palette = ShieldStyle.palette(.hearth)
    #expect(palette.markDisk.hexString == "#2F6B5E")
    #expect(palette.markRing.hexString == "#FBF6F0")
  }
}
