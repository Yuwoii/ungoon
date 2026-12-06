import SwiftUI
import UngoonCore

/// One part of the ring-mark level glyph (06 Wireframes §2 "Level badges", feedback #9), drawn from
/// `LevelGlyphSpec`: Nudge = ring with a ⅓ arc, Commit = ⅔ arc, Lockdown = closed ring with a filled ("sealed")
/// centre. The same numbers drive the block-screen mark (Step 5c), so both stay one family.
nonisolated struct LevelGlyphShape: Shape {
  enum Part: Sendable {
    /// The unfilled rest of the ring (`level.track`). Empty for a closed ring.
    case track
    /// The level arc, plus the centre disk for Lockdown (`level.*`).
    case fill
  }

  let spec: LevelGlyphSpec
  let part: Part

  func path(in rect: CGRect) -> Path {
    let side = min(rect.width, rect.height)
    let centre = CGPoint(
      x: rect.midX + (LevelGlyphSpec.opticalCentreX - 0.5) * side,
      y: rect.midY + (LevelGlyphSpec.opticalCentreY - 0.5) * side)
    let radius = side * LevelGlyphSpec.ringRadiusRatio
    let lineWidth = side * LevelGlyphSpec.strokeRatio
    let ringBox = CGRect(x: centre.x - radius, y: centre.y - radius, width: 2 * radius, height: 2 * radius)

    switch part {
    case .track:
      guard !spec.isClosedRing else { return Path() }
      return Path(ellipseIn: ringBox).strokedPath(StrokeStyle(lineWidth: lineWidth))
    case .fill:
      var ring = Path()
      if spec.isClosedRing {
        ring.addEllipse(in: ringBox)
      } else {
        // SwiftUI's y axis points down, so `clockwise: false` draws clockwise on screen (12 o'clock onwards).
        ring.addArc(
          center: centre, radius: radius,
          startAngle: .degrees(LevelGlyphSpec.startAngleDegrees),
          endAngle: .degrees(spec.endAngleDegrees), clockwise: false)
      }
      var path = ring.strokedPath(
        StrokeStyle(
          lineWidth: lineWidth, lineCap: LevelGlyphSpec.roundCaps && !spec.isClosedRing ? .round : .butt))
      if spec.fillsCentre {
        let diameter = side * spec.centreDiameterRatio
        path.addEllipse(
          in: CGRect(
            x: centre.x - diameter / 2, y: centre.y - diameter / 2, width: diameter, height: diameter))
      }
      return path
    }
  }
}

/// The level glyph, sized with the text it sits next to and hidden from VoiceOver (LevelBadge supplies the words).
/// Interim colours: the teal `level.*` ramp on the `level.track` ring (no direction until D11).
struct LevelGlyph: View {
  let level: Level
  @ScaledMetric private var size: CGFloat

  /// `size` is the glyph's side at the default text size; it scales with `textStyle`.
  init(level: Level, size: CGFloat = 14, relativeTo textStyle: Font.TextStyle = .caption) {
    self.level = level
    _size = ScaledMetric(wrappedValue: size, relativeTo: textStyle)
  }

  var body: some View {
    let spec = LevelGlyphSpec.spec(for: level)
    ZStack {
      LevelGlyphShape(spec: spec, part: .track).fill(BrandColor(.levelTrack))
      LevelGlyphShape(spec: spec, part: .fill).fill(BrandColor(BrandToken.level(level)))
    }
    .frame(width: size, height: size)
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
              LevelGlyph(level: level, size: 32, relativeTo: .title)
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
