import SwiftUI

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
        .fill(.tint.opacity(0.25))
        .frame(width: 160, height: 160)
        .scaleEffect(breathingIn ? 1.0 : 0.6)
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
