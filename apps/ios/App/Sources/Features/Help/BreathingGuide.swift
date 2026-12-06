import SwiftUI
import UngoonCore

/// X2 breathing guide: 4 s in, 4 s out. With Reduce Motion the circle becomes text (wireframes §10).
struct BreathingGuide: View {
  let date: Date
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    let breathingIn = Int(date.timeIntervalSinceReferenceDate / 4).isMultiple(of: 2)
    if reduceMotion {
      Text(breathingIn ? String(localized: "In…") : String(localized: "Out…"))
        .font(.title2)
    } else {
      let circle = Circle()
        // Light sage: X2 is always drawn in the Hearth dark set, where `brand.primary` is #8CC2B3 (§2.2).
        .fill(BrandColor(.brandPrimary).opacity(0.3))
        // 180 pt, never under 117 pt: "breathe out" (about 90 pt wide) keeps a margin inside the small circle.
        .frame(width: 180, height: 180)
        .scaleEffect(breathingIn ? 1.0 : 0.65)
        .animation(.easeInOut(duration: 4), value: breathingIn)
      let cue = Text(
        breathingIn ? String(localized: "breathe in") : String(localized: "breathe out"))
      if dynamicTypeSize.isAccessibilitySize {
        // The cue no longer fits inside the fixed circle at these sizes, so it sits under it.
        VStack(spacing: 8) {
          circle
          cue
        }
        .accessibilityHidden(true)
      } else {
        circle
          .overlay { cue }
          .accessibilityHidden(true)
      }
    }
  }
}
