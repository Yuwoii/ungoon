import Foundation

/// The block-screen style the debug switch picks (06 Wireframes §2.2 "Debug switch"; T1 Settings › Debug, TestFlight
/// only): **Hearth · B · C · Plain**. The app writes `ShieldAppGroupKeys.debugShieldStyleVariant` (`"B"`, `"C"`,
/// `"off"`; removed = Hearth); the ShieldConfiguration extension only reads it. App Store builds always use Hearth.
public enum ShieldStyleVariant: String, Sendable, CaseIterable {
  /// ✅ Decided 2026-12-06 (owner, brief D11): the Hearth block screen. The default.
  case hearth
  /// B "Night Watch", debug comparison only.
  case b
  /// C "Buddy", debug comparison only.
  case c
  /// Step 1's system styling (system blur, no background colour, system-blue button) with the mark as the icon.
  case plain

  /// Parses the App Group string. Exactly `"B"`, `"C"` or `"off"`; anything else (missing, empty, `"A"` from the
  /// Step 5 prep, lowercase, unknown) is **Hearth**, so a stale or broken value can never leave the owner on a
  /// comparison style.
  public init(appGroupValue: String?) {
    switch appGroupValue {
    case "B": self = .b
    case "C": self = .c
    case "off": self = .plain
    default: self = .hearth
    }
  }

  /// The string the app writes; `nil` means "remove the key" (Hearth).
  public var appGroupValue: String? {
    switch self {
    case .hearth: nil
    case .b: "B"
    case .c: "C"
    case .plain: "off"
    }
  }

  /// The colour family, or `nil` for Plain (system colours).
  public var direction: BrandDirection? {
    switch self {
    case .hearth: .hearth
    case .b: .b
    case .c: .c
    case .plain: nil
    }
  }
}

extension ShieldStyleVariant {
  /// Reads `ShieldAppGroupKeys.debugShieldStyleVariant` from `defaults` (the App Group suite on the phone). A
  /// missing key, a non-string value or an unknown string counts as Hearth.
  public static func stored(in defaults: UserDefaults) -> ShieldStyleVariant {
    ShieldStyleVariant(appGroupValue: defaults.string(forKey: ShieldAppGroupKeys.debugShieldStyleVariant))
  }

  /// Writes `"B"`, `"C"` or `"off"` under `ShieldAppGroupKeys.debugShieldStyleVariant`; Hearth removes the key. App
  /// only (the TestFlight debug row); device-only, never sent to the backend (D7).
  public func store(in defaults: UserDefaults) {
    if let value = appGroupValue {
      defaults.set(value, forKey: ShieldAppGroupKeys.debugShieldStyleVariant)
    } else {
      defaults.removeObject(forKey: ShieldAppGroupKeys.debugShieldStyleVariant)
    }
  }
}

/// The shield's blur style as a core value; the UIKit adapter maps it to `UIBlurEffect.Style`.
public enum ShieldBlurKind: Sendable, Equatable {
  /// Plain (Step 1): follows the system appearance (`.systemThickMaterial`).
  case systemThickMaterial
  /// Hearth: a light material under the opaque Mist surface, whatever the phone's setting (§2.2, PF-33).
  case lightMaterial
  /// B / C: a dark blur under their opaque dark surface.
  case dark
}

/// System colours the Plain style keeps from Step 1. The UIKit adapter maps them to `.label`, `.secondaryLabel`,
/// `.systemBlue` and `.white`; core never holds their values (they are dynamic and not redefined, HIG Color).
public enum ShieldSystemColor: Sendable, Hashable {
  case label
  case secondaryLabel
  case systemBlue
  case white
}

/// One colour slot of a block screen: a system colour (Plain only) or a fixed brand token with its value.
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

/// Every colour of one block screen. Identical for every level and module (§2.2: only the words change).
public struct ShieldPalette: Sendable, Equatable {
  public let blur: ShieldBlurKind
  /// Opaque background; `nil` = no background colour (Plain: blur only).
  public let surface: ShieldPaint?
  public let title: ShieldPaint
  public let subtitle: ShieldPaint
  /// "Close" background and label.
  public let button: ShieldPaint
  public let buttonLabel: ShieldPaint
  /// "Get help" label.
  public let secondaryLabel: ShieldPaint
  /// The mark (icon): disk and the open ring with a dot, always fixed colours (`.alwaysOriginal`, no appearance
  /// variant, PF-33).
  public let markDisk: BrandRGB
  public let markRing: BrandRGB
}

/// What the ShieldConfiguration extension (and the in-app `ShieldPreview`) draw for one level (§2.2, §6, §11). The
/// palette and the mark are the same for every level; `level` only picks the Step 1 / 3 texts.
public struct ShieldStyleSpec: Sendable, Equatable {
  public let variant: ShieldStyleVariant
  public let palette: ShieldPalette
  public let level: Level
}

public enum ShieldStyle {
  /// The "Get help" label on Hearth and Plain (build 8, phone test 2026-12-11). iOS draws the second button's pill
  /// itself and it follows the appearance: light (about #FFFFFF / #F2F2F7) on an iPhone SE in light mode, dark grey
  /// (about #3A3A3C) in dark mode. A fixed white label (issue 11) was invisible on the light pill. The system `label`
  /// colour is near-black in light and white in dark, and as a NAMED system colour it archives by name across the
  /// extension's process boundary (a `UIColor(dynamicProvider:)` would not, forums 734995 / 762306).
  public static let secondaryButtonLabel: ShieldPaint = .system(.label)

  /// The block-screen style for `level` under `variant`. The palette does not depend on the level.
  public static func resolve(level: Level, variant: ShieldStyleVariant) -> ShieldStyleSpec {
    ShieldStyleSpec(variant: variant, palette: palette(variant), level: level)
  }

  public static func palette(_ variant: ShieldStyleVariant) -> ShieldPalette {
    guard let direction = variant.direction else {
      // Plain: Step 1's system colours, with the Hearth mark (Oat on Sage) as the icon.
      return ShieldPalette(
        blur: .systemThickMaterial,
        surface: nil,
        title: .system(.label),
        subtitle: .system(.secondaryLabel),
        button: .system(.systemBlue),
        buttonLabel: .system(.white),
        // Appearance-dependent, as Hearth (build 8, `secondaryButtonLabel`): iOS draws the pill itself.
        secondaryLabel: ShieldStyle.secondaryButtonLabel,
        markDisk: BrandPalette.shieldValue(.shieldMarkDisk, direction: .hearth),
        markRing: BrandPalette.shieldValue(.shieldMarkRing, direction: .hearth))
    }
    func paint(_ token: BrandToken) -> ShieldPaint {
      .brand(token, BrandPalette.shieldValue(token, direction: direction))
    }
    return ShieldPalette(
      blur: direction == .hearth ? .lightMaterial : .dark,
      surface: paint(.shieldSurface),
      title: paint(.shieldTitle),
      subtitle: paint(.shieldSubtitle),
      button: paint(.shieldButton),
      buttonLabel: paint(.shieldButtonLabel),
      // Hearth: appearance-dependent (build 8); B / C (debug comparison only) keep their fixed token.
      secondaryLabel: direction == .hearth ? secondaryButtonLabel : paint(.shieldSecondaryLabel),
      markDisk: BrandPalette.shieldValue(.shieldMarkDisk, direction: direction),
      markRing: BrandPalette.shieldValue(.shieldMarkRing, direction: direction))
  }
}
