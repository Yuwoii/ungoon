import Foundation

/// The block-screen style the debug switch picks (06 Wireframes §2.2 "Debug switch"; T1 Settings › Debug, TestFlight
/// only). The app writes `ShieldAppGroupKeys.debugShieldStyleVariant` (`"A"`, `"B"`, `"C"`; removed = Off); the
/// ShieldConfiguration extension only reads it. Removed when brief D11 is closed.
public enum ShieldStyleVariant: String, Sendable, CaseIterable {
  /// Step 1's styling (system blur, no background colour, system-blue button) with the ring mark as the icon.
  case off
  case a
  case b
  case c

  /// Parses the App Group string. Exactly `"A"`, `"B"` or `"C"`; anything else (nil, empty, lowercase, unknown)
  /// counts as Off (after D11: the chosen direction).
  public init(appGroupValue: String?) {
    switch appGroupValue {
    case "A": self = .a
    case "B": self = .b
    case "C": self = .c
    default: self = .off
    }
  }

  /// The string the app writes; `nil` means "remove the key".
  public var appGroupValue: String? {
    switch self {
    case .off: nil
    case .a: "A"
    case .b: "B"
    case .c: "C"
    }
  }

  public var direction: BrandDirection? {
    switch self {
    case .off: nil
    case .a: .a
    case .b: .b
    case .c: .c
    }
  }
}

extension ShieldStyleVariant {
  /// Reads `ShieldAppGroupKeys.debugShieldStyleVariant` from `defaults` (the App Group suite on the phone). A
  /// missing key, a non-string value or an unknown string counts as Off.
  public static func stored(in defaults: UserDefaults) -> ShieldStyleVariant {
    ShieldStyleVariant(appGroupValue: defaults.string(forKey: ShieldAppGroupKeys.debugShieldStyleVariant))
  }

  /// Writes `"A"`, `"B"` or `"C"` under `ShieldAppGroupKeys.debugShieldStyleVariant`; Off removes the key. App
  /// only (the TestFlight debug row); device-only, never sent to the backend (D7).
  public func store(in defaults: UserDefaults) {
    if let value = appGroupValue {
      defaults.set(value, forKey: ShieldAppGroupKeys.debugShieldStyleVariant)
    } else {
      defaults.removeObject(forKey: ShieldAppGroupKeys.debugShieldStyleVariant)
    }
  }
}

/// The shield's blur style as a core value; the UIKit adapter maps it to `UIBlurEffect.Style`
/// (`.systemThickMaterial` / `.dark`).
public enum ShieldBlurKind: Sendable, Equatable {
  /// Step 1 (Off): follows the system appearance.
  case systemThickMaterial
  /// Brand directions: dark blur under an opaque `shield.surface`.
  case dark
}

/// System colours the Off style keeps from Step 1. The UIKit adapter maps them to `.label`, `.secondaryLabel`,
/// `.systemBlue` and `.white`; core never holds their values (they are dynamic and not redefined, HIG Color).
public enum ShieldSystemColor: Sendable, Hashable {
  case label
  case secondaryLabel
  case systemBlue
  case white
}

/// One colour slot of a block screen: a system colour (Off only) or a fixed brand token with its value.
public enum ShieldPaint: Sendable, Hashable {
  case system(ShieldSystemColor)
  case brand(BrandToken, BrandRGB)

  /// The fixed value, or `nil` for a system colour.
  public var rgb: BrandRGB? {
    switch self {
    case .system: nil
    case .brand(_, let value): value
    }
  }

  /// The token ID, or `nil` for a system colour.
  public var token: BrandToken? {
    switch self {
    case .system: nil
    case .brand(let token, _): token
    }
  }
}

/// Every colour of one block screen. Identical for every level and module (§6: only the ring glyph and the words
/// change).
public struct ShieldPalette: Sendable, Equatable {
  public let blur: ShieldBlurKind
  /// Opaque background; `nil` = no background colour (Step 1: blur only).
  public let surface: ShieldPaint?
  public let title: ShieldPaint
  public let subtitle: ShieldPaint
  /// "Close" background and label.
  public let button: ShieldPaint
  public let buttonLabel: ShieldPaint
  /// "Get help" label.
  public let secondaryLabel: ShieldPaint
  /// The ring mark (icon): disk and ring, always fixed colours (`.alwaysOriginal`, no appearance variant, PF-33).
  public let markDisk: BrandRGB
  public let markRing: BrandRGB
}

/// What the ShieldConfiguration extension (and the in-app `ShieldPreview`) draw for one level (§6, §11).
public struct ShieldStyleSpec: Sendable, Equatable {
  public let variant: ShieldStyleVariant
  public let palette: ShieldPalette
  /// The level glyph drawn in the mark; the only part that changes with the level.
  public let glyph: LevelGlyphSpec

  public var level: Level { glyph.level }
}

public enum ShieldStyle {
  /// Today's icon colours (deep teal disk, off-white ring), used by the Off style's mark.
  public static let todayIconDisk = BrandRGB(hex: 0x143C44)
  public static let todayIconRing = BrandRGB(hex: 0xEBF0EF)

  /// The block-screen style for `level` under `variant`. The palette does not depend on the level.
  public static func resolve(level: Level, variant: ShieldStyleVariant) -> ShieldStyleSpec {
    ShieldStyleSpec(variant: variant, palette: palette(variant), glyph: .spec(for: level))
  }

  public static func palette(_ variant: ShieldStyleVariant) -> ShieldPalette {
    guard let direction = variant.direction else {
      return ShieldPalette(
        blur: .systemThickMaterial,
        surface: nil,
        title: .system(.label),
        subtitle: .system(.secondaryLabel),
        button: .system(.systemBlue),
        buttonLabel: .system(.white),
        secondaryLabel: .system(.systemBlue),
        markDisk: todayIconDisk,
        markRing: todayIconRing)
    }
    // Shield tokens are fixed, so any appearance gives the same value.
    func paint(_ token: BrandToken) -> ShieldPaint {
      .brand(token, BrandPalette.value(token, direction: direction, appearance: .dark))
    }
    return ShieldPalette(
      blur: .dark,
      surface: paint(.shieldSurface),
      title: paint(.shieldTitle),
      subtitle: paint(.shieldSubtitle),
      button: paint(.shieldButton),
      buttonLabel: paint(.shieldButtonLabel),
      secondaryLabel: paint(.shieldSecondaryLabel),
      markDisk: BrandPalette.value(.shieldMarkDisk, direction: direction, appearance: .dark),
      markRing: BrandPalette.value(.shieldMarkRing, direction: direction, appearance: .dark))
  }
}
