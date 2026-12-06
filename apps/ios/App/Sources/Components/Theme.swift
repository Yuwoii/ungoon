import SwiftUI
import UIKit
import UngoonCore

// The SwiftUI adapter for the brand tokens (06 Wireframes §2.2, AR-13, Round 1 Step 5-prep). The decisions live in
// `BrandResolution.swift` (SwiftUI-free, Linux-tested); this file only turns them into colours, animations and
// transitions. `direction` defaults to nil = the interim teal level ramp only; no direction is applied app-wide
// before D11.

/// A brand token as a `ShapeStyle`: `.foregroundStyle(BrandColor(.levelCommit))`. Resolved from the environment's
/// `colorScheme` and `colorSchemeContrast` (light, dark, and both with Increase Contrast).
nonisolated struct BrandColor: ShapeStyle {
  let token: BrandToken
  var direction: BrandDirection?

  init(_ token: BrandToken, direction: BrandDirection? = nil) {
    self.token = token
    self.direction = direction
  }

  func resolve(in environment: EnvironmentValues) -> Color {
    let appearance = BrandResolver.appearance(
      isDark: environment.colorScheme == .dark,
      isIncreasedContrast: environment.colorSchemeContrast == .increased)
    return Color(BrandResolver.resolve(token, direction: direction, appearance: appearance))
  }
}

extension Color {
  /// A brand token as a dynamic `Color` (resolved by the trait collection where it is drawn), for places that need
  /// a `Color` value rather than a `ShapeStyle` (`.tint`, `.opacity(_:)` fills).
  nonisolated static func brand(_ token: BrandToken, direction: BrandDirection? = nil) -> Color {
    // A system colour in every appearance: the SwiftUI colour itself (`.accentColor` = the app's accent, as
    // `BrandColor` draws it), never a trait-resolved UIColor.
    if let system = BrandResolver.uniformSystemColor(token, direction: direction) {
      return Color(system)
    }
    return Color(
      UIColor { traits in
        let appearance = BrandResolver.appearance(
          isDark: traits.userInterfaceStyle == .dark,
          isIncreasedContrast: traits.accessibilityContrast == .high)
        return UIColor(BrandResolver.resolve(token, direction: direction, appearance: appearance))
      })
  }

  /// A resolved token: brand values as sRGB, system colours as themselves.
  nonisolated init(_ resolution: BrandResolution) {
    switch resolution {
    case .rgb(let rgb): self.init(rgb)
    case .system(let system): self = Color(system)
    }
  }

  nonisolated init(_ rgb: BrandRGB) {
    self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue, opacity: 1)
  }

  nonisolated init(_ system: BrandSystemColor) {
    switch system {
    case .accent: self = .accentColor
    case .groupedBackground: self.init(uiColor: .systemGroupedBackground)
    case .secondaryGroupedBackground: self.init(uiColor: .secondarySystemGroupedBackground)
    case .label: self.init(uiColor: .label)
    case .secondaryLabel: self.init(uiColor: .secondaryLabel)
    case .white: self = .white
    case .green: self = .green
    case .orange: self = .orange
    case .red: self = .red
    }
  }
}

extension UIColor {
  nonisolated convenience init(_ resolution: BrandResolution) {
    switch resolution {
    case .rgb(let rgb):
      self.init(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
    case .system(let system):
      let color: UIColor =
        switch system {
        // The app's AccentColor (system blue while the asset catalog has none, as `Color.accentColor`); never
        // `.tintColor`, which resolves from the view hierarchy's tint, not from a trait collection.
        case .accent: UIColor(named: "AccentColor") ?? .systemBlue
        case .groupedBackground: .systemGroupedBackground
        case .secondaryGroupedBackground: .secondarySystemGroupedBackground
        case .label: .label
        case .secondaryLabel: .secondaryLabel
        case .white: .white
        case .green: .systemGreen
        case .orange: .systemOrange
        case .red: .systemRed
        }
      self.init(dynamicProvider: { color.resolvedColor(with: $0) })
    }
  }
}

extension StatusTone {
  /// The tone's colour: system green / orange / red, neutral = secondary label. Red only for `.fault`.
  /// System colours resolve per appearance themselves, so no appearance is needed here.
  var color: Color { Color(BrandResolver.statusColor(token)) }
}

/// One spring for appearing and disappearing; with Reduce Motion a short crossfade instead (no movement, no
/// scaling) (§2.2).
enum Motion {
  static func spring(reduceMotion: Bool) -> Animation {
    reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.35, bounce: 0.15)
  }

  /// The matching transition: scale + fade, or only a fade under Reduce Motion.
  static func transition(reduceMotion: Bool) -> AnyTransition {
    reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity)
  }
}
