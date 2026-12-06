import Foundation

/// The {{APP}} mark as pure numbers (06 Wireframes §2.2 "mark", §6 shared shield rules, §11; AR-13). ✅ Decided
/// 2026-12-06 (owner, Hearth): an **open ring with a dot** (a loop, let go): a ring of 300° open at the top, with a
/// dot in the gap. It is the block-screen icon, the app icon and the privacy-blur mark, the same for every level (it
/// is not a level symbol). The UIKit `BrandMarkRenderer` (block screen), the SwiftUI mark in `ShieldPreview` and the
/// app-icon generator all draw from these numbers.
///
/// Two unit spaces, both 1 × 1 with the origin top-left and y pointing down:
/// - **mark space**: the ring's own square; the ring's outer edge touches it.
/// - **icon space**: the block-screen icon (a `shield.markDisk` disk filling the square) or the app icon (a full
///   square tile); the mark sits centred in it at `iconMarkSideRatio`.
/// Angles are in degrees from 3 o'clock, increasing clockwise on screen.
public enum BrandMarkGeometry {
  // MARK: Mark space

  /// Ring stroke as a share of the mark's side.
  public static let strokeRatio: Double = 0.15
  /// Radius of the ring's stroke centre line: the outer edge touches the mark's square.
  public static var ringRadiusRatio: Double { 0.5 - strokeRatio / 2 }
  /// The opening at the top, in degrees (the ring covers `360 − gapDegrees` = 300°).
  public static let gapDegrees: Double = 60
  /// 12 o'clock.
  public static let gapCentreDegrees: Double = -90
  /// The arc starts at the right end of the gap and runs clockwise around the bottom to the left end.
  public static var arcStartDegrees: Double { gapCentreDegrees + gapDegrees / 2 }
  public static var arcEndDegrees: Double { gapCentreDegrees - gapDegrees / 2 + 360 }
  /// Share of the full circle the ring covers.
  public static var arcFraction: Double { (360 - gapDegrees) / 360 }
  /// Round caps on both arc ends (softer, as on the board).
  public static let roundCaps = true
  /// Diameter of the dot in the gap, as a share of the mark's side: as thick as the ring, so it stays inside the
  /// mark's square and reads as part of the same line.
  public static var dotDiameterRatio: Double { strokeRatio }

  /// Centre of the ring in mark space.
  public static let centre: (x: Double, y: Double) = (0.5, 0.5)

  /// A point on the ring's centre line at `degrees`, in mark space.
  public static func pointOnRing(degrees: Double) -> (x: Double, y: Double) {
    let radians = degrees * .pi / 180
    return (centre.x + ringRadiusRatio * cos(radians), centre.y + ringRadiusRatio * sin(radians))
  }

  /// The dot's centre: on the ring's centre line, in the middle of the gap.
  public static var dotCentre: (x: Double, y: Double) { pointOnRing(degrees: gapCentreDegrees) }

  /// Clear space between the dot's edge and the nearest round cap, in mark space (> 0: they never touch).
  public static var dotClearance: Double {
    let end = pointOnRing(degrees: arcStartDegrees)
    let distance = hypot(end.x - dotCentre.x, end.y - dotCentre.y)
    return distance - dotDiameterRatio / 2 - (roundCaps ? strokeRatio / 2 : 0)
  }

  // MARK: Icon space

  /// Side of the mark inside the block-screen icon's disk (and the app icon tile), as a share of the icon's side.
  /// 0.6 makes the app icon's ring stroke 0.6 × 0.15 = 9 % of the icon width (§2.2 "App icon").
  public static let iconMarkSideRatio: Double = 0.6
  /// The disk fills the whole block-screen icon (its diameter is the icon's side).
  public static let diskDiameterRatio: Double = 1
  /// Ring stroke as a share of the icon's side (≈ 0.09).
  public static var iconStrokeRatio: Double { iconMarkSideRatio * strokeRatio }

  /// The mark's square inside an icon of side `side`, as (x, y, side) from the icon's top-left corner (centred).
  public static func markFrame(iconSide side: Double) -> (x: Double, y: Double, side: Double) {
    let markSide = side * iconMarkSideRatio
    let inset = (side - markSide) / 2
    return (inset, inset, markSide)
  }

  // MARK: Bitmap

  /// Default block-screen bitmap size in points and the bitmap scale (@3x, fixed so the bitmap does not depend on the
  /// screen it is built on). 90 pt @3x = 270 × 270 px (~0.3 MB decoded): sharp at the ~60 pt the shield is guessed to
  /// draw it (PF-33: the rendered icon size is **UNVERIFIED**, compare on a device) while staying small for the
  /// ShieldConfiguration extension's undocumented memory budget and the XPC hop on every request.
  public static let defaultPointSize: Double = 90
  public static let renderScale: Double = 3
}
