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
        // Solid light sage: X2 is always drawn in the Hearth dark set, where `brand.primary` is #8CC2B3 (§2.2),
        // 8.7:1 on the #1E1916 ground (IC #A6D4C7, 10.7:1). The 30 % tint it had was a dim #414B45 disc at 1.9:1.
        // S10 (phone's setting) draws Sage #2F6B5E on Oat in light, 5.8:1.
        .fill(BrandColor(.brandPrimary))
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
        // The cue on the circle is `brand.onPrimary` (the declared pair): #1E1916 on light sage 8.7:1 (IC 10.7:1),
        // white on Sage 6.2:1. Under the circle (above) it stays body text on the ground.
        circle
          .overlay { cue.foregroundStyle(BrandColor(.brandOnPrimary)) }
          .accessibilityHidden(true)
      }
    }
  }
}
