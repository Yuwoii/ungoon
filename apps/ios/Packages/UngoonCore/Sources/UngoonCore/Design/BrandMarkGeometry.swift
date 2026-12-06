import Foundation

/// The block-screen ring mark as pure numbers (06 Wireframes §6 shared shield rules, §11; AR-13; Round 1 Step 5c
/// prep). The mark is a filled disk (`shield.markDisk`) with the level glyph (`LevelGlyphSpec`) inside it in
/// `shield.markRing`: the filled arc / sealed centre opaque, the unfilled track at `LevelGlyphSpec.trackOpacity`.
/// The UIKit `BrandMarkRenderer` (block screen) and the SwiftUI mark in `ShieldPreview` both draw from these numbers,
/// so the preview and the real shield stay the same picture.
///
/// Unit space as in `LevelGlyphSpec`: the mark's square frame is 1 × 1, origin top-left, y pointing down.
public enum BrandMarkGeometry {
  /// The disk fills the whole frame (its diameter is the frame's side).
  public static let diskDiameterRatio: Double = 1
  /// Margin between the disk's edge and the glyph's square frame, as a share of the mark's side (each side).
  public static let glyphInsetRatio: Double = 0.2
  /// Side of the glyph's square frame as a share of the mark's side.
  public static var glyphSideRatio: Double { diskDiameterRatio - 2 * glyphInsetRatio }

  /// Default bitmap size in points and the bitmap scale (@3x, fixed so the bitmap does not depend on the screen it is
  /// built on). 90 pt @3x = 270 × 270 px (~0.3 MB decoded): sharp at the ~60 pt the shield is guessed to draw it
  /// (PF-33: the rendered icon size is **UNVERIFIED**, compare on a device) while staying small for the
  /// ShieldConfiguration extension's undocumented memory budget and the XPC hop on every request.
  public static let defaultPointSize: Double = 90
  public static let renderScale: Double = 3

  /// The glyph's frame inside a mark of side `side`, as (x, y, side) from the mark's top-left corner.
  public static func glyphFrame(markSide side: Double) -> (x: Double, y: Double, side: Double) {
    let inset = side * glyphInsetRatio
    return (inset, inset, side * glyphSideRatio)
  }
}
