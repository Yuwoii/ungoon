import SwiftUI
import UngoonCore

// The {{APP}} mark in the app (06 Wireframes §2.2 "mark"; Round 1 Step 5, slice 5.2): an open ring with a dot, drawn
// from `BrandMarkGeometry` (the same numbers as the block-screen `BrandMarkRenderer` and the app icon). Used in the
// Home header, on the privacy blur and on the first onboarding page. It is not a level symbol.
// Mac build pending: written on the NUC (2026-12-06), not compiled yet.

/// The open ring with a dot, in mark space (`BrandMarkGeometry`): the 300° ring and the dot in the gap at the top.
/// Also drawn by the Simulator-build `ShieldMarkView` (ShieldPreview).
nonisolated struct BrandMarkShape: Shape {
  func path(in rect: CGRect) -> Path {
    let side = min(rect.width, rect.height)
    let origin = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)
    func point(_ unit: (x: Double, y: Double)) -> CGPoint {
      CGPoint(x: origin.x + unit.x * side, y: origin.y + unit.y * side)
    }
    var ring = Path()
    // SwiftUI's y axis points down, so `clockwise: false` draws clockwise on screen.
    ring.addArc(
      center: point(BrandMarkGeometry.centre), radius: side * BrandMarkGeometry.ringRadiusRatio,
      startAngle: .degrees(BrandMarkGeometry.arcStartDegrees),
      endAngle: .degrees(BrandMarkGeometry.arcEndDegrees), clockwise: false)
    var path = ring.strokedPath(
      StrokeStyle(
        lineWidth: side * BrandMarkGeometry.strokeRatio,
        lineCap: BrandMarkGeometry.roundCaps ? .round : .butt))
    let dot = point(BrandMarkGeometry.dotCentre)
    let diameter = side * BrandMarkGeometry.dotDiameterRatio
    path.addEllipse(
      in: CGRect(x: dot.x - diameter / 2, y: dot.y - diameter / 2, width: diameter, height: diameter))
    return path
  }
}

/// The mark in Sage (`brand.primary`), sized with the text and hidden from VoiceOver (the screen title or the app
/// name next to it says what it is).
struct BrandMarkView: View {
  @ScaledMetric private var side: CGFloat

  /// `side` is the mark's side at the default text size; it scales with `textStyle`.
  init(side: CGFloat = 28, relativeTo textStyle: Font.TextStyle = .title2) {
    _side = ScaledMetric(wrappedValue: side, relativeTo: textStyle)
  }

  var body: some View {
    BrandMarkShape()
      .fill(BrandColor(HearthPaint.mark))
      .frame(width: side, height: side)
      .accessibilityHidden(true)
  }
}

#if DEBUG
  #Preview("Brand mark") {
    HStack(spacing: Spacing.l) {
      BrandMarkView(side: 20)
      BrandMarkView()
      BrandMarkView(side: 56, relativeTo: .largeTitle)
    }
    .padding()
    .background(BrandColor(.surfaceBase))
  }

  #Preview("Brand mark · dark") {
    HStack(spacing: Spacing.l) {
      BrandMarkView()
      BrandMarkView(side: 56, relativeTo: .largeTitle)
    }
    .padding()
    .background(BrandColor(.surfaceBase))
    .preferredColorScheme(.dark)
  }
#endif
