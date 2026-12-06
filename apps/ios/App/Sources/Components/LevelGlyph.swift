import SwiftUI
import UngoonCore

/// One part of the level-dot glyph (06 Wireframes §2 "Level badges", feedback #9; Hearth 2026-12-06), drawn from
/// `LevelGlyphSpec`: three dots in one colour that fill up with the level — Nudge ●○○, Commit ●●○, Lockdown ●●●.
/// Filled dots are solid; unfilled dots are a ring (1.5 pt at the default size) in the same colour. Mac build pending:
/// written on the NUC (2026-12-06), not compiled yet.
nonisolated struct LevelGlyphShape: Shape {
  enum Part: Sendable {
    /// The rings of the unfilled dots (`level.track`). Empty for Lockdown.
    case track
    /// The filled dots (`level.*`).
    case fill
  }

  let spec: LevelGlyphSpec
  let part: Part

  func path(in rect: CGRect) -> Path {
    // One dot diameter = the frame's height, unless the frame is too narrow for the three dots and their gaps.
    let diameter = min(rect.height, rect.width / LevelGlyphSpec.aspectRatio)
    let width = diameter * LevelGlyphSpec.aspectRatio
    let origin = CGPoint(x: rect.midX - width / 2, y: rect.midY - diameter / 2)
    var path = Path()
    for index in 0..<LevelGlyphSpec.dotCount {
      let filled = spec.isFilled(index)
      guard filled == (part == .fill) else { continue }
      let unit = LevelGlyphSpec.dotCentre(index)
      let centre = CGPoint(x: origin.x + unit.x * diameter, y: origin.y + unit.y * diameter)
      if filled {
        path.addEllipse(
          in: CGRect(x: centre.x - diameter / 2, y: centre.y - diameter / 2, width: diameter, height: diameter))
      } else {
        let radius = diameter * LevelGlyphSpec.ringRadiusRatio
        let ring = Path(
          ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: 2 * radius, height: 2 * radius))
        path.addPath(ring.strokedPath(StrokeStyle(lineWidth: diameter * LevelGlyphSpec.ringStrokeRatio)))
      }
    }
    return path
  }
}

/// The level glyph, sized with the text it sits next to and hidden from VoiceOver (LevelBadge supplies the words).
/// Sage (`level.*` and `level.track`, the same colour in Hearth): the number of filled dots carries the level.
struct LevelGlyph: View {
  let level: Level
  /// One dot's diameter; the glyph is `LevelGlyphSpec.aspectRatio` times as wide.
  @ScaledMetric private var dotDiameter: CGFloat

  /// `dotDiameter` is the dot size at the default text size; it scales with `textStyle`.
  init(
    level: Level, dotDiameter: CGFloat = CGFloat(LevelGlyphSpec.defaultDotDiameter),
    relativeTo textStyle: Font.TextStyle = .caption
  ) {
    self.level = level
    _dotDiameter = ScaledMetric(wrappedValue: dotDiameter, relativeTo: textStyle)
  }

  var body: some View {
    let spec = LevelGlyphSpec.spec(for: level)
    ZStack {
      LevelGlyphShape(spec: spec, part: .track).fill(BrandColor(.levelTrack))
      LevelGlyphShape(spec: spec, part: .fill).fill(BrandColor(BrandToken.level(level)))
    }
    .frame(width: dotDiameter * CGFloat(LevelGlyphSpec.aspectRatio), height: dotDiameter)
    .accessibilityHidden(true)
  }
}

#if DEBUG
  /// The three badges and a large glyph row, for the light / dark / AX5 previews.
  private struct LevelBadgePreviewBoard: View {
    var body: some View {
      List {
        Section {
          ForEach([Level.nudge, .commit, .lockdown], id: \.self) { level in
            HStack {
              LevelBadge(level: level)
              Spacer()
              LevelGlyph(level: level, dotDiameter: 14, relativeTo: .title)
            }
          }
        }
      }
    }
  }

  #Preview("LevelBadge") {
    LevelBadgePreviewBoard()
  }

  #Preview("LevelBadge · dark") {
    LevelBadgePreviewBoard().preferredColorScheme(.dark)
  }

  #Preview("LevelBadge · AX5") {
    LevelBadgePreviewBoard().dynamicTypeSize(.accessibility5)
  }
#endif
