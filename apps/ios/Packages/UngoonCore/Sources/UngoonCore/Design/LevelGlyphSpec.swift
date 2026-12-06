import Foundation

/// The level glyph as pure numbers (06 Wireframes §2 "Level badges", §2.2; AR-13). ✅ Decided 2026-12-06 (owner,
/// Hearth): **three dots that fill up with the level** — Nudge ●○○, Commit ●●○, Lockdown ●●●. One colour (`level.*`,
/// Sage) for every level, no locks and never red: the **number of filled dots** carries the level, so the glyphs read
/// in greyscale and for colour-blind users (NFR-8). The SwiftUI `LevelGlyph` draws from this.
///
/// Geometry is in unit space: the glyph's frame is `aspectRatio` × 1 (width × height; one dot diameter = 1), origin
/// top-left, y pointing down (the SwiftUI and UIKit convention). The three dots share size, spacing and baseline.
public struct LevelGlyphSpec: Sendable, Equatable {
  public let level: Level
  /// How many of the three dots are filled, from the left (1, 2 or 3).
  public let filledDotCount: Int

  /// Dots in every glyph.
  public static let dotCount = 3
  /// Gap between neighbouring dots, as a share of the dot diameter.
  public static let gapRatio: Double = 0.5
  /// Width of the glyph frame when its height (one dot diameter) is 1: `3 + 2 × gapRatio`.
  public static var aspectRatio: Double { Double(dotCount) + Double(dotCount - 1) * gapRatio }
  /// Dot diameter in points at the default text size (the badge's `@ScaledMetric` base value).
  public static let defaultDotDiameter: Double = 7
  /// Stroke of an unfilled dot's ring as a share of the dot diameter: 1.5 pt at the default 7 pt dot (§2).
  public static let ringStrokeRatio: Double = 1.5 / 7
  /// Radius of an unfilled ring's stroke centre line, as a share of the dot diameter: the ring's outer edge is the
  /// filled dot's edge, so filled and unfilled dots have the same outer size.
  public static var ringRadiusRatio: Double { 0.5 - ringStrokeRatio / 2 }

  /// Whether dot `index` (0 = leftmost) is filled.
  public func isFilled(_ index: Int) -> Bool { index >= 0 && index < filledDotCount }

  /// Centre of dot `index` in unit space (x from the left in dot diameters, y = 0.5 for every dot).
  public static func dotCentre(_ index: Int) -> (x: Double, y: Double) {
    (0.5 + Double(index) * (1 + gapRatio), 0.5)
  }

  public static func spec(for level: Level) -> LevelGlyphSpec {
    switch level {
    case .nudge: LevelGlyphSpec(level: .nudge, filledDotCount: 1)
    case .commit: LevelGlyphSpec(level: .commit, filledDotCount: 2)
    case .lockdown: LevelGlyphSpec(level: .lockdown, filledDotCount: 3)
    }
  }
}
