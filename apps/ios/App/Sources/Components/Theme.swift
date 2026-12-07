import SwiftUI
import UIKit
import UngoonCore

// The SwiftUI adapter for the brand tokens (06 Wireframes §2.2, AR-13, Round 1 Step 5-prep). The decisions live in
// `BrandResolution.swift` (SwiftUI-free, Linux-tested); this file only turns them into colours, animations and
// transitions. Every token resolves to its Hearth value (brief D11, 2026-12-06); status stays the system colours.

/// A brand token as a `ShapeStyle`: `.foregroundStyle(BrandColor(.levelCommit))`. Resolved from the environment's
/// `colorScheme` and `colorSchemeContrast` (light, dark, and both with Increase Contrast).
nonisolated struct BrandColor: ShapeStyle {
  let token: BrandToken

  init(_ token: BrandToken) {
    self.token = token
  }

  func resolve(in environment: EnvironmentValues) -> Color {
    let appearance = BrandResolver.appearance(
      isDark: environment.colorScheme == .dark,
      isIncreasedContrast: environment.colorSchemeContrast == .increased)
    return Color(BrandResolver.resolve(token, appearance: appearance))
  }
}

extension Color {
  /// A brand token as a dynamic `Color` (resolved by the trait collection where it is drawn), for places that need
  /// a `Color` value rather than a `ShapeStyle` (`.tint`, `.opacity(_:)` fills).
  nonisolated static func brand(_ token: BrandToken) -> Color {
    // A system colour in every appearance: the SwiftUI colour itself (`.accentColor` = the app's accent, as
    // `BrandColor` draws it), never a trait-resolved UIColor.
    if let system = BrandResolver.uniformSystemColor(token) {
      return Color(system)
    }
    return Color(
      UIColor { traits in
        let appearance = BrandResolver.appearance(
          isDark: traits.userInterfaceStyle == .dark,
          isIncreasedContrast: traits.accessibilityContrast == .high)
        return UIColor(BrandResolver.resolve(token, appearance: appearance))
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
        // The app's AccentColor asset (Sage); never `.tintColor`, which resolves from the view hierarchy's tint,
        // not from a trait collection.
        // Fallback (asset missing): the same Sage values from the tokens, never the system blue.
        case .accent:
          UIColor(named: "AccentColor")
            ?? UIColor { traits in
              let appearance = BrandAppearance(
                isDark: traits.userInterfaceStyle == .dark, isHighContrast: traits.accessibilityContrast == .high)
              let rgb = BrandPalette.value(.brandPrimary, appearance: appearance)
              return UIColor(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
            }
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

  /// Status **graphics** (StatusBanner symbols, ProtectionDot icons): the same system colour, always in its Increase
  /// Contrast variant, so the symbol reaches 3:1 (NFR-8 "meaningful graphics ≥ 3:1"). Plain orange / green on their
  /// own 12 % banner tint were about 2.0:1 in light; the IC variants are 3.6 to 4.1:1 there and about 4.5:1 on white.
  /// Dark mode only gets lighter (higher contrast). Tints keep `color`.
  nonisolated var graphicColor: Color { Color(uiColor: graphicUIColor) }

  /// `graphicColor` as a trait-resolved UIColor (tested in AppTests). Nonisolated: UIKit may resolve it off the main
  /// actor.
  nonisolated var graphicUIColor: UIColor {
    let base = UIColor(BrandResolution.system(BrandResolver.statusColor(token)))
    return UIColor { traits in
      base.resolvedColor(with: traits.modifyingTraits { $0.accessibilityContrast = .high })
    }
  }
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

// MARK: Hearth type, ground and cards (§2.2, Round 1 Step 5 slice 5.2)

/// The Hearth type scale (§2.2): the **system font with the `.rounded` design** (SF Pro Rounded; no custom font) on
/// the system text styles, so every size follows Dynamic Type. RootView and every cover / sheet root set
/// `.fontDesign(.rounded)` (`hearthTypography()`), so plain `.font(.body)` is already rounded; these name the
/// board's roles.
extension Font {
  /// Large title 34 Bold: Home and module titles drawn in the content.
  static var hearthLargeTitle: Font { .largeTitle.bold() }
  /// Title 22 Semibold: card titles.
  static var hearthTitle: Font { .title2.weight(.semibold) }
  /// Headline / row titles 17 Semibold.
  static var hearthHeadline: Font { .headline }
  /// Footnote 13: section labels in quiet text, sentence case.
  static var hearthFootnote: Font { .footnote }

  /// The timer (X2, S6-Cooling, S10): Light with tabular digits, rounded. `size` comes from a `@ScaledMetric`
  /// relative to `.largeTitle` (72 pt at the default size), capped by the caller's `minimumScaleFactor`.
  static func hearthTimer(size: CGFloat) -> Font {
    .system(size: size, weight: .light, design: .rounded).monospacedDigit()
  }
}

extension View {
  /// SF Pro Rounded for everything below (the `.rounded` system design; §2.2). Applied on RootView and inside the root
  /// of every full-screen cover and sheet, because a presentation does not reliably inherit it.
  func hearthTypography() -> some View {
    fontDesign(.rounded)
  }

  /// The Hearth ground (`surface.base`: Oat in light, #1E1916 in dark) under a screen's List, Form or ScrollView,
  /// edge to edge under the system bars. Hides the system grouped background, which would otherwise cover it.
  /// Applied on each screen's root container (a pushed screen has its own hosting background).
  func hearthGround() -> some View {
    scrollContentBackground(.hidden)
      .background { Rectangle().fill(BrandColor(HearthPaint.ground)).ignoresSafeArea() }
  }

  /// List rows on the Hearth card colour (`surface.card`: white in light, Cocoa #2B2521 in dark). Apply on a
  /// `Section` (or a `ForEach`) inside a list that uses `hearthGround()`: the system's dark row grey (#1C1C1E) is
  /// almost the same as the dark ground and would make the cards disappear.
  /// Row separators use `surface.separator` (§2.2), so the stronger Increase Contrast separator applies too.
  func hearthRows() -> some View {
    listRowBackground(Color.brand(HearthPaint.card))
      .listRowSeparatorTint(Color.brand(HearthPaint.separator))
  }

  /// A Hearth card outside a List: `surface.card` with `Radius.l` corners (22 pt, continuous).
  func hearthCard(padding: CGFloat = Spacing.m) -> some View {
    self.padding(padding)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(
        BrandColor(HearthPaint.card), in: RoundedRectangle(cornerRadius: Radius.l, style: .continuous))
  }
}
