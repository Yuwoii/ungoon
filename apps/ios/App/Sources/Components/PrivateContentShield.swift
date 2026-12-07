import SwiftUI

// Wireframes §10 "Private content is hidden in the app switcher" (Round 1 Step 6, shared convention "Privacy blur"):
// the **one** modifier for it. A modifier on RootView alone does not cover full-screen covers or sheets (they are
// separate presentation hierarchies), so it is applied inside the root of every cover and sheet that can show private
// content (X1 Get help, X4 Your why and its editors, the X4 viewer) and on RootView.

/// Blur + brand mark whenever the scene is not active (app switcher snapshot, Control Center, a system alert).
struct PrivateContentShield: ViewModifier {
  @Environment(\.scenePhase) private var scenePhase

  func body(content: Content) -> some View {
    let isHidden = scenePhase != .active
    content
      .blur(radius: isHidden ? 28 : 0)
      .accessibilityHidden(isHidden)
      .overlay {
        if isHidden { PrivacyCover() }
      }
      // The snapshot is taken right after the phase change: no fade. Only this change; the content's own
      // animations (X2 breathing) are untouched.
      .animation(nil, value: isHidden)
  }
}

/// The brand mark over the blur (no private text, no photo).
private struct PrivacyCover: View {
  var body: some View {
    ZStack {
      Rectangle().fill(.regularMaterial)
      VStack(spacing: 12) {
        // The Hearth mark (open ring with a dot, §2.2), in Sage.
        BrandMarkView(side: 56, relativeTo: .largeTitle)
        Text(verbatim: AppBrand.name)
          .font(.title2.bold())
          .fontDesign(.rounded)
      }
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
  }
}

extension View {
  /// Hides private content (why text, photos, videos, Commit reasons, urge answers) whenever the app is not active.
  func privateContentShield() -> some View { modifier(PrivateContentShield()) }
}

#Preview("Private content shield · inactive") {
  Text(verbatim: "“I lost 600 francs in March.”")
    .font(.title3)
    .padding()
    .privateContentShield()
    .environment(\.scenePhase, .inactive)
}
