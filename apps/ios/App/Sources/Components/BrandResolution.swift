import Foundation
import UngoonCore

// The SwiftUI-free half of the app's theme (06 Wireframes §2.2, Round 1 Step 5-prep): which brand value or system
// colour a token resolves to, the spacing and radius scales, and the status tones. `Theme.swift` turns these into
// SwiftUI colours; keeping the decisions here lets the Linux typecheck and AppTests cover them.

/// Spacing scale (§2.2): 4 / 8 / 12 / 16 / 24 / 32 pt.
nonisolated enum Spacing {
  static let xxs: CGFloat = 4
  static let xs: CGFloat = 8
  static let s: CGFloat = 12
  static let m: CGFloat = 16
  static let l: CGFloat = 24
  static let xl: CGFloat = 32

  /// The whole scale, smallest first.
  static let scale: [CGFloat] = [xxs, xs, s, m, l, xl]
}

/// Corner radii (§2.2): `Radius.s` 8, `.m` 12, `.l` 20.
nonisolated enum Radius {
  static let s: CGFloat = 8
  static let m: CGFloat = 12
  static let l: CGFloat = 20
}

/// A system colour the app keeps instead of a brand value (HIG Color: semantic colours are not redefined).
nonisolated enum BrandSystemColor: Sendable, Equatable, CaseIterable {
  /// The app's accent (AccentColor, unchanged until D11).
  case accent
  case groupedBackground
  case secondaryGroupedBackground
  case label
  case secondaryLabel
  case white
  case green
  case orange
  /// System red: **faults only** (`status.fault`, NFR-8 "red only for faults").
  case red
}

/// What a token resolves to in one appearance.
nonisolated enum BrandResolution: Sendable, Equatable {
  /// A brand value (sRGB), from the interim ramp or a candidate direction.
  case rgb(BrandRGB)
  /// A system colour, which iOS resolves for the appearance itself.
  case system(BrandSystemColor)
}

/// Token → value, per appearance. `direction == nil` is the interim state until D11: only the level ramp (and the
/// today's-icon mark colours) are brand values; everything else stays a system colour, so no direction is applied
/// app-wide before the owner picks one.
nonisolated enum BrandResolver {
  /// Light / dark from the colour scheme, Increase Contrast from the colour-scheme contrast: the 4 appearances.
  static func appearance(isDark: Bool, isIncreasedContrast: Bool) -> BrandAppearance {
    BrandAppearance(isDark: isDark, isHighContrast: isIncreasedContrast)
  }

  static func resolve(
    _ token: BrandToken, direction: BrandDirection? = nil, appearance: BrandAppearance
  ) -> BrandResolution {
    // Status always draws with the system green / orange / red (§2.2), in every direction.
    if token.group == .status { return .system(statusColor(token)) }
    if let direction {
      return .rgb(BrandPalette.value(token, direction: direction, appearance: appearance))
    }
    if let interim = BrandPalette.interim(token, appearance: appearance) { return .rgb(interim) }
    return interimFallback(token)
  }

  /// The system colour a token resolves to in EVERY appearance, or nil when any appearance gives a brand value (or
  /// two appearances give different system colours). Adapters draw such a token as the system colour itself
  /// (`Color.accentColor`, `.label`, …) instead of resolving it per trait collection, so `Color.brand(_:)` and
  /// `BrandColor` agree (`.tintColor` resolved from traits alone is system blue, not the app's accent).
  static func uniformSystemColor(_ token: BrandToken, direction: BrandDirection? = nil) -> BrandSystemColor? {
    var found: BrandSystemColor?
    for appearance in BrandAppearance.allCases {
      guard case .system(let system) = resolve(token, direction: direction, appearance: appearance) else {
        return nil
      }
      if let found, found != system { return nil }
      found = system
    }
    return found
  }

  /// The system colour behind each status token.
  static func statusColor(_ token: BrandToken) -> BrandSystemColor {
    switch token {
    case .statusOk: .green
    case .statusWarn: .orange
    case .statusFault: .red
    default: .secondaryLabel
    }
  }

  /// Interim (no direction) values for the tokens the interim palette does not hold: today's system look.
  private static func interimFallback(_ token: BrandToken) -> BrandResolution {
    switch token {
    case .brandPrimary, .brandAccent, .shieldButton, .shieldSecondaryLabel: .system(.accent)
    case .brandOnPrimary, .brandOnAccent, .shieldButtonLabel: .system(.white)
    case .surfaceBase, .shieldSurface: .system(.groupedBackground)
    case .surfaceCard: .system(.secondaryGroupedBackground)
    case .surfaceOnSurface, .shieldTitle: .system(.label)
    case .surfaceOnSurfaceSecondary, .shieldSubtitle: .system(.secondaryLabel)
    case .shieldMarkDisk: .rgb(ShieldStyle.todayIconDisk)
    case .shieldMarkRing: .rgb(ShieldStyle.todayIconRing)
    case .levelNudge, .levelCommit, .levelLockdown, .levelTrack, .statusOk, .statusWarn, .statusFault,
      .statusNeutral:
      // Covered by the interim palette / the status branch above; kept total so a new token fails to compile.
      .system(statusColor(token))
    }
  }
}

/// The four status tones. Red (`.fault`) is only for "not protected" and errors (NFR-8, Round 1 decision 5.2).
nonisolated enum StatusTone: Sendable, Equatable, CaseIterable {
  case neutral, ok, warn, fault

  var token: BrandToken {
    switch self {
    case .neutral: .statusNeutral
    case .ok: .statusOk
    case .warn: .statusWarn
    case .fault: .statusFault
    }
  }

  /// ProtectionDot's tone.
  init(_ status: ProtectionStatus) {
    switch status {
    case .protected: self = .ok
    case .notProtected: self = .fault
    case .needsRepick, .changePending: self = .warn
    case .noTargets, .off, .needsAccess: self = .neutral
    }
  }
}

/// StatusBanner's kinds. Info is neutral: it no longer borrows a level colour (it was blue, Nudge's old colour).
nonisolated enum StatusBannerKind: Sendable, Equatable, CaseIterable {
  case info, success, warning, error

  var symbol: String {
    switch self {
    case .info: "info.circle.fill"
    case .success: "checkmark.circle.fill"
    case .warning: "exclamationmark.triangle.fill"
    case .error: "xmark.octagon.fill"
    }
  }

  var tone: StatusTone {
    switch self {
    case .info: .neutral
    case .success: .ok
    case .warning: .warn
    case .error: .fault
    }
  }
}
