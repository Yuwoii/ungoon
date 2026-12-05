import Foundation

/// The ring-mark level glyph as pure numbers (06 Wireframes §2 "Level badges", §2.2; AR-13). The SwiftUI `LevelGlyph`
/// shape and the UIKit `BrandMarkRenderer` both draw from this, so the in-app badge and the block-screen mark stay one
/// family: Nudge = ring with a ⅓ arc filled, Commit = ⅔ arc, Lockdown = closed ring with a filled centre ("sealed").
/// All three share stroke weight, size and optical centre and differ by **shape**, so they read in greyscale (NFR-8).
///
/// Geometry is in unit space: the glyph's square frame is 1 × 1 with the origin top-left and y pointing down (the
/// SwiftUI and UIKit convention). Angles are in degrees, measured from 3 o'clock, increasing clockwise on screen.
public struct LevelGlyphSpec: Sendable, Equatable {
  public let level: Level
  /// Share of the ring drawn in the level colour, from `startAngleDegrees` clockwise (0…1).
  public let filledArcFraction: Double
  /// `true` only for Lockdown: a filled disk inside the closed ring.
  public let fillsCentre: Bool
  /// Diameter of the centre disk as a share of the frame (0 when `fillsCentre` is false).
  public let centreDiameterRatio: Double

  /// Stroke width as a share of the frame, the same for every level.
  public static let strokeRatio: Double = 0.14
  /// 12 o'clock: the filled arc starts at the top and runs clockwise.
  public static let startAngleDegrees: Double = -90
  /// Round caps on the filled arc (a closed ring has none).
  public static let roundCaps = true
  /// Optical centre of the ring in unit space. The ring is symmetric, so it is the geometric centre.
  public static let opticalCentreX: Double = 0.5
  public static let opticalCentreY: Double = 0.5
  /// Radius of the stroke's centre line, as a share of the frame: the outer edge touches the frame.
  public static var ringRadiusRatio: Double { 0.5 - strokeRatio / 2 }
  /// Opacity of the unfilled track when it is drawn in the fill colour (the block-screen mark, which has only
  /// `shield.markRing`); in the app the track uses the `level.track` token instead.
  public static let trackOpacity: Double = 0.35

  /// End of the filled arc in degrees (`startAngleDegrees + 360 × filledArcFraction`).
  public var endAngleDegrees: Double { Self.startAngleDegrees + 360 * filledArcFraction }

  /// `true` when the filled arc closes the ring (no caps, no visible track).
  public var isClosedRing: Bool { filledArcFraction >= 1 }

  public static func spec(for level: Level) -> LevelGlyphSpec {
    switch level {
    case .nudge:
      LevelGlyphSpec(level: .nudge, filledArcFraction: 1.0 / 3.0, fillsCentre: false, centreDiameterRatio: 0)
    case .commit:
      LevelGlyphSpec(level: .commit, filledArcFraction: 2.0 / 3.0, fillsCentre: false, centreDiameterRatio: 0)
    case .lockdown:
      // The centre disk leaves a clear gap of one stroke width inside the ring.
      LevelGlyphSpec(
        level: .lockdown, filledArcFraction: 1, fillsCentre: true, centreDiameterRatio: 1 - 4 * strokeRatio)
    }
  }
}
