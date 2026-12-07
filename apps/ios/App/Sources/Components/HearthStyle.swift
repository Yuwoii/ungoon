import Foundation
import UngoonCore

// Which Hearth token paints which part of the shared controls (06 Wireframes §2.1 / §2.2, Round 1 Step 5, slice 5.2).
// SwiftUI-free, so the Linux typecheck and AppTests cover the decisions; `Theme.swift`, `Controls.swift`,
// `KindIcon.swift` and `BrandMark.swift` only draw what this says. ✅ Direction A "Hearth" (owner, 2026-12-06).

/// A filled control: its fill token and the token of the text / symbol on it.
nonisolated struct HearthPair: Sendable, Equatable {
  let fill: BrandToken
  let label: BrandToken
}

/// The paint decisions. Red is never here: faults keep the system red (`status.fault`, `Color.errorText`,
/// `Color.emergencyFill`), and no brand or level token is red (NFR-8).
nonisolated enum HearthPaint {
  /// Screen ground under the system bars (Oat in light, #1E1916 in dark).
  static let ground: BrandToken = .surfaceBase
  /// Cards and list rows (white in light, Cocoa in dark).
  static let card: BrandToken = .surfaceCard
  /// Body text (Cocoa in light, Oat in dark).
  static let text: BrandToken = .surfaceOnSurface
  /// Quiet text: explanations, captions, section labels (Stone in light, #C9BDB2 in dark).
  static let secondaryText: BrandToken = .surfaceOnSurfaceSecondary
  /// Row separators (`hearthRows()`) and the unselected M4 card border.
  static let separator: BrandToken = .surfaceSeparator

  /// `PrimaryButton` (`[[ Label ]]`): white on Sage in light, #1E1916 on light sage in dark (6.2:1 / 8.7:1).
  static let primaryButton = HearthPair(fill: .brandPrimary, label: .brandOnPrimary)
  /// `GetHelpButton` `.prominent`: white on Ember in light, #1E1916 on #E8907A in dark (6.2:1 / 7.2:1). Ember is used
  /// for nothing else.
  static let getHelpProminent = HearthPair(fill: .brandAccent, label: .brandOnAccent)
  /// `GetHelpButton` `.link`: Ember text on the ground or a card (5.7:1 / 7.2:1).
  static let getHelpLink: BrandToken = .brandAccent

  /// `LevelBadge`: the word in body text on a Mist capsule, the dots in Sage.
  static let levelBadge = HearthPair(fill: .surfaceTint, label: .surfaceOnSurface)
  /// `KindIcon` and `EmptyStateView`'s symbol: Sage on a Mist tile (5.2:1 light, 5.8:1 dark).
  static let iconTile = HearthPair(fill: .surfaceTint, label: .brandPrimary)
  /// The {{APP}} mark in the app (Home header, privacy blur, onboarding): Sage.
  static let mark: BrandToken = .brandPrimary

  /// The label of a disabled `PrimaryButton` / `SecondaryButton`: body text. The buttons keep the system's bordered
  /// styles in every state (one view, so VoiceOver focus stays), and those fade a disabled label to about 75 % on
  /// their pale pill: quiet text (Stone) came out at 2.9–3.0:1, faded body text stays at 4.5:1 or more and still
  /// reads as disabled.
  static let disabledButtonLabel: BrandToken = .surfaceOnSurface
  /// StatusBanner's action: Sage on an opaque card capsule (6.2:1 light to 9.3:1 dark + IC), so the banner's status
  /// tint never sits under the label (Sage on the system's grey pill over the tint was 4.3–4.4:1).
  static let bannerAction = HearthPair(fill: .surfaceCard, label: .brandPrimary)
  /// Text inputs (`hearthField()`): body text on the card colour, `Radius.m` corners (§2.2).
  static let field = HearthPair(fill: .surfaceCard, label: .surfaceOnSurface)
  /// The input's boundary: quiet text, at least 3:1 against the card and the ground (non-text contrast) in every
  /// appearance (5.5:1 or more); `surface.separator` is only 1.2–1.9:1.
  static let fieldBorder: BrandToken = .surfaceOnSurfaceSecondary

  /// Every token this file hands to the app's own screens. None is a shield token (block screens are styled only by
  /// `ShieldStyleSpec`) and none is a status token (status stays the system colours).
  static var appTokens: [BrandToken] {
    [
      ground, card, text, secondaryText, separator, primaryButton.fill, primaryButton.label, getHelpProminent.fill,
      getHelpProminent.label, getHelpLink, levelBadge.fill, levelBadge.label, iconTile.fill, iconTile.label, mark,
      disabledButtonLabel, bannerAction.fill, bannerAction.label, field.fill, field.label,
      fieldBorder,
    ]
  }
}

/// `Color.errorText`'s values (a fault, so red; NFR-8 "red only for faults"): small error text, destructive
/// `SecondaryButton` labels and destructive list rows. Light: #B3261E (6.5:1 on white, 6.1:1 on Oat); #8C1D18 under
/// Increase Contrast. Dark: #FF8A80, because the system red #FF453A is only 4.44:1 on the Cocoa rows (#2B2521) and
/// 3.72:1 on a destructive pill over Cocoa; #FF8A80 is 6.6:1 on Cocoa, 7.6:1 on #1E1916 and 5.0:1 on that pill.
/// Dark with Increase Contrast: #FFA59E (8.0:1 on Cocoa), lighter still, so Increase Contrast never lowers it.
/// SwiftUI-free so AppTests check the contrast on `surface.card` and `surface.base` on Linux.
nonisolated enum ErrorTextPalette {
  static func value(isDark: Bool, isIncreasedContrast: Bool) -> BrandRGB {
    switch (isDark, isIncreasedContrast) {
    case (false, false): BrandRGB(hex: 0xB3261E)
    case (false, true): BrandRGB(hex: 0x8C1D18)
    case (true, false): BrandRGB(hex: 0xFF8A80)
    case (true, true): BrandRGB(hex: 0xFFA59E)
    }
  }
}

/// KindIcon (06 Wireframes §2.1, Step 5): the module kind's SF Symbol in `brand.primary` on a `surface.tint` rounded
/// tile, as on the Hearth board. 40 pt on M1 rows, 56 pt on the M2 header, corner radius `Radius.m`. Both sizes grow
/// with the text (`@ScaledMetric`). Decorative: the row or header says the module's name.
nonisolated enum KindIconSize: Sendable, CaseIterable {
  /// M1 module rows, M4.
  case row
  /// M2 header.
  case header

  /// The tile's side at the default text size.
  var side: CGFloat {
    switch self {
    case .row: 40
    case .header: 56
    }
  }

  /// The symbol's point size at the default text size: half the tile, so the symbol keeps a margin at every size.
  var symbolPointSize: CGFloat { side / 2 }

  /// Corner radius of the tile (`Radius.m`, 14 pt).
  var cornerRadius: CGFloat { Radius.m }
}

/// The urge guide X2 is always drawn in the Hearth **dark** set, whatever the phone's setting (§2.2 "X2 always uses
/// the dark set": the dark ground #1E1916, Cocoa cards, Oat text, a light-sage breathing circle), because it is used
/// in hard moments, often at night. Increase Contrast is still honoured.
nonisolated enum UrgeGuideAppearance {
  /// X2 overrides the colour scheme to dark.
  static let isAlwaysDark = true

  /// Whether the Get help cover forces dark right now: only while X2 (the guide) is on screen. The hub, X3 and X5
  /// follow the phone.
  static func forcesDark(isGuide: Bool) -> Bool { isGuide && isAlwaysDark }

  /// The cover's scheme as an explicit value (never "withdraw the override"): dark while X2 is on screen, otherwise
  /// the phone's setting, which the presenter reads outside the cover and passes in. GetHelpView uses it for both
  /// `.environment(\.colorScheme, …)` and `.preferredColorScheme(…)`.
  static func isDark(isGuide: Bool, phoneIsDark: Bool) -> Bool { forcesDark(isGuide: isGuide) || phoneIsDark }

  static func appearance(isIncreasedContrast: Bool) -> BrandAppearance {
    BrandResolver.appearance(isDark: true, isIncreasedContrast: isIncreasedContrast)
  }
}

/// LevelBadge's VoiceOver wording (wireframes §2.1): the level word only ("Level Lockdown"); the dots are hidden
/// from VoiceOver (the number of filled dots is what the word already says).
enum LevelBadgeAccessibility {
  static func label(_ level: Level) -> String {
    String(localized: "Level \(ModuleText.levelName(level))")
  }

  /// `LevelGlyph` sets `.accessibilityHidden(true)`; the badge reads `label(_:)` as one element.
  static let glyphIsHiddenFromVoiceOver = true
}
