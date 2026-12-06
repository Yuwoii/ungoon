import Foundation

// Design tokens (06 Wireframes §2.2, 03 Tech Architecture AR-13 + §3 box "Design tokens and the block-screen style",
// PRD NFR-8 / NFR-14; Improvement Round 1 Step 5 prep). Plain sRGB values, Foundation only, so contrast is tested on
// Linux. The app adapts them with a thin SwiftUI layer (`Components/Theme.swift`), the block screen with a thin UIKit
// layer (`Extensions/Shared/BrandUIKit.swift`); neither redefines a value.
//
// The visual direction is OPEN (brief D11, owner question 5.1): all three candidates live here under the same names.
// Until D11 is closed the app uses only `BrandPalette.interim(_:appearance:)` (today's icon teal) for level glyphs and
// keeps system colours everywhere else. Values that are not in §2.2 verbatim were picked here so every declared pair
// passes (gated by `DesignTokenTests`); they are **Proposed**.

/// One colour as sRGB components in 0…1 (no alpha: every token is opaque).
public struct BrandRGB: Sendable, Equatable, Hashable {
  public let red: Double
  public let green: Double
  public let blue: Double

  public init(red: Double, green: Double, blue: Double) {
    self.red = min(max(red, 0), 1)
    self.green = min(max(green, 0), 1)
    self.blue = min(max(blue, 0), 1)
  }

  /// `BrandRGB(hex: 0x143C44)`.
  public init(hex: UInt32) {
    self.init(
      red: Double((hex >> 16) & 0xFF) / 255,
      green: Double((hex >> 8) & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255)
  }

  /// Parses `"#143C44"` or `"143C44"` (case-insensitive); `nil` for anything else.
  public init?(hexString: String) {
    let digits = hexString.hasPrefix("#") ? String(hexString.dropFirst()) : hexString
    guard digits.count == 6, digits.allSatisfy(\.isHexDigit), let value = UInt32(digits, radix: 16)
    else { return nil }
    self.init(hex: value)
  }

  /// `"#143C44"` (8-bit, rounded), for colour-set generation and test messages.
  public var hexString: String {
    let parts = [red, green, blue].map { Int(($0 * 255).rounded()) }
    return "#" + parts.map { String(format: "%02X", $0) }.joined()
  }
}

/// The four appearances every app token has a value for (HIG Color: light, dark and Increase Contrast for each).
public enum BrandAppearance: String, Sendable, CaseIterable {
  case light, dark, lightHighContrast, darkHighContrast

  public var isDark: Bool { self == .dark || self == .darkHighContrast }
  public var isHighContrast: Bool { self == .lightHighContrast || self == .darkHighContrast }

  public init(isDark: Bool, isHighContrast: Bool) {
    switch (isDark, isHighContrast) {
    case (false, false): self = .light
    case (true, false): self = .dark
    case (false, true): self = .lightHighContrast
    case (true, true): self = .darkHighContrast
    }
  }
}

/// The three candidate directions (06 Wireframes §2.2). Open until brief D11 is closed.
public enum BrandDirection: String, Sendable, CaseIterable {
  /// "Harbour": calm, warm; deep teal and cream, grows out of today's icon.
  case a
  /// "Night Watch": dark, premium; indigo with amber.
  case b
  /// "Buddy": playful; sun yellow with ink and coral (no figures in v1, decision 5.3).
  case c
}

/// Every token name of 06 Wireframes §2.2. The raw value is the spec name.
public enum BrandToken: String, Sendable, CaseIterable {
  case brandPrimary = "brand.primary"
  case brandOnPrimary = "brand.onPrimary"
  case brandAccent = "brand.accent"
  case brandOnAccent = "brand.onAccent"
  case surfaceBase = "surface.base"
  case surfaceCard = "surface.card"
  case surfaceOnSurface = "surface.onSurface"
  case surfaceOnSurfaceSecondary = "surface.onSurfaceSecondary"
  case levelNudge = "level.nudge"
  case levelCommit = "level.commit"
  case levelLockdown = "level.lockdown"
  case levelTrack = "level.track"
  case statusOk = "status.ok"
  case statusWarn = "status.warn"
  case statusFault = "status.fault"
  case statusNeutral = "status.neutral"
  case shieldSurface = "shield.surface"
  case shieldTitle = "shield.title"
  case shieldSubtitle = "shield.subtitle"
  case shieldButton = "shield.button"
  case shieldButtonLabel = "shield.buttonLabel"
  case shieldSecondaryLabel = "shield.secondaryLabel"
  case shieldMarkDisk = "shield.markDisk"
  case shieldMarkRing = "shield.markRing"

  public enum Group: String, Sendable, CaseIterable { case brand, surface, level, status, shield }

  public var group: Group {
    switch self {
    case .brandPrimary, .brandOnPrimary, .brandAccent, .brandOnAccent: .brand
    case .surfaceBase, .surfaceCard, .surfaceOnSurface, .surfaceOnSurfaceSecondary: .surface
    case .levelNudge, .levelCommit, .levelLockdown, .levelTrack: .level
    case .statusOk, .statusWarn, .statusFault, .statusNeutral: .status
    case .shieldSurface, .shieldTitle, .shieldSubtitle, .shieldButton, .shieldButtonLabel, .shieldSecondaryLabel,
      .shieldMarkDisk, .shieldMarkRing:
      .shield
    }
  }

  /// The glyph fill of a level (one hue, light → strong; never red, §2). `level.track` is the unfilled part.
  public static func level(_ level: Level) -> BrandToken {
    switch level {
    case .nudge: .levelNudge
    case .commit: .levelCommit
    case .lockdown: .levelLockdown
    }
  }

  /// The three level fills, weakest first (`level.track` is not a level step).
  public static let levelSteps: [BrandToken] = [.levelNudge, .levelCommit, .levelLockdown]
}

/// How strong a declared contrast pair must be (NFR-8, HIG Accessibility).
public enum BrandContrastRequirement: Sendable, Equatable {
  /// Text up to 17 pt: 4.5:1.
  case text
  /// Text 18 pt or larger, or bold: 3:1.
  case largeOrBoldText
  /// Non-text graphics (glyphs, marks): 3:1.
  case graphic

  public var minimumRatio: Double {
    switch self {
    case .text: 4.5
    case .largeOrBoldText, .graphic: 3.0
    }
  }
}

/// A declared foreground/background pair of §2.2, tested in every direction × appearance.
public struct BrandContrastPair: Sendable, Equatable {
  public let foreground: BrandToken
  public let background: BrandToken
  public let requirement: BrandContrastRequirement

  public init(_ foreground: BrandToken, on background: BrandToken, _ requirement: BrandContrastRequirement) {
    self.foreground = foreground
    self.background = background
    self.requirement = requirement
  }
}

/// Reference values of iOS system colours. The app keeps the real system colours (HIG Color: semantic colours are
/// not redefined); these exist only so tests can check brand values against what they sit on or next to.
/// `systemGroupedBackground` uses the §2.2 references (#F2F2F7 light, #1C1C1E dark; in dark iOS draws grouped rows
/// on #1C1C1E over #000000). The status reference values are the long-standing system green / orange / red / gray
/// (light, dark and their accessible variants); the exact iOS 26/27 hex values are **UNVERIFIED** and do not matter:
/// only the hue band is tested.
public enum SystemColorReference {
  public static func groupedBackground(_ appearance: BrandAppearance) -> BrandRGB {
    appearance.isDark ? BrandRGB(hex: 0x1C1C1E) : BrandRGB(hex: 0xF2F2F7)
  }

  /// Every system surface a level glyph can sit on in the interim (grouped background, rows, nested rows).
  public static func groupedSurfaces(_ appearance: BrandAppearance) -> [BrandRGB] {
    appearance.isDark
      ? [BrandRGB(hex: 0x1C1C1E), BrandRGB(hex: 0x000000), BrandRGB(hex: 0x2C2C2E)]
      : [BrandRGB(hex: 0xF2F2F7), BrandRGB(hex: 0xFFFFFF)]
  }

  /// systemBlue since the June 2025 HIG update (light #0088FF, dark #0091FF) and the pre-iOS-26 value #007AFF.
  public static let systemBlueLight = BrandRGB(hex: 0x0088FF)
  public static let systemBlueDark = BrandRGB(hex: 0x0091FF)
  public static let legacySystemBlue = BrandRGB(hex: 0x007AFF)
}

public enum BrandPalette {
  /// The value of `token` in a candidate direction. Shield tokens are fixed: the same value in all four appearances.
  public static func value(
    _ token: BrandToken, direction: BrandDirection, appearance: BrandAppearance
  ) -> BrandRGB {
    let set: FourWay =
      switch direction {
      case .a: directionA(token)
      case .b: directionB(token)
      case .c: directionC(token)
      }
    return set[appearance]
  }

  /// Tokens the interim palette (no direction, until D11) holds: the level ramp, its track and the status references.
  public static let interimTokens: [BrandToken] = BrandToken.allCases.filter {
    $0.group == .level || $0.group == .status
  }

  /// The interim palette (06 Wireframes §2.2 "Interim, until D11"): today's icon teal as the level ramp, plus status
  /// references (the app draws status with system green / orange / red, not these values). `nil` for every other
  /// token: brand, surface and shield values exist only per direction.
  ///
  /// Light Nudge is #55908A, not §2.2's #5E9A93: #5E9A93 is 2.89:1 on the grouped background #F2F2F7, below the 3:1
  /// graphic minimum (it is 3.22:1 on white only). Dark values are §2.2 verbatim; IC values are chosen here.
  public static func interim(_ token: BrandToken, appearance: BrandAppearance) -> BrandRGB? {
    let set: FourWay? =
      switch token {
      case .levelNudge: FourWay(0x55908A, 0x5E9A93, 0x3F7770, 0x6BA69E)
      case .levelCommit: FourWay(0x2F6F68, 0x8CC7BF, 0x245A54, 0xAEDDD6)
      case .levelLockdown: FourWay(0x143C44, 0xB9E3DD, 0x0B2A30, 0xE3F6F3)
      case .levelTrack: FourWay(0xD8E3E1, 0x2C403D, 0xB9CBC8, 0x4A615D)
      case .statusOk, .statusWarn, .statusFault, .statusNeutral: statusReference(token)
      case .brandPrimary, .brandOnPrimary, .brandAccent, .brandOnAccent, .surfaceBase, .surfaceCard,
        .surfaceOnSurface, .surfaceOnSurfaceSecondary, .shieldSurface, .shieldTitle, .shieldSubtitle, .shieldButton,
        .shieldButtonLabel, .shieldSecondaryLabel, .shieldMarkDisk, .shieldMarkRing:
        nil
      }
    return set?[appearance]
  }

  /// Text pairs of §2.2 ("Declared contrast pairs"), per direction × appearance.
  public static let declaredPairs: [BrandContrastPair] = [
    BrandContrastPair(.brandOnPrimary, on: .brandPrimary, .text),
    BrandContrastPair(.brandOnAccent, on: .brandAccent, .text),
    BrandContrastPair(.surfaceOnSurface, on: .surfaceBase, .text),
    BrandContrastPair(.surfaceOnSurface, on: .surfaceCard, .text),
    BrandContrastPair(.surfaceOnSurfaceSecondary, on: .surfaceCard, .text),
  ]

  /// Block-screen pairs of §2.2 / §6: shield text always 4.5:1; the mark ring 3:1 on its disk.
  public static let shieldPairs: [BrandContrastPair] = [
    BrandContrastPair(.shieldTitle, on: .shieldSurface, .text),
    BrandContrastPair(.shieldSubtitle, on: .shieldSurface, .text),
    BrandContrastPair(.shieldSecondaryLabel, on: .shieldSurface, .text),
    BrandContrastPair(.shieldButtonLabel, on: .shieldButton, .text),
    BrandContrastPair(.shieldMarkRing, on: .shieldMarkDisk, .graphic),
  ]

  // MARK: - Tables

  /// One value per appearance.
  struct FourWay {
    let light: BrandRGB
    let dark: BrandRGB
    let lightHighContrast: BrandRGB
    let darkHighContrast: BrandRGB

    init(_ light: UInt32, _ dark: UInt32, _ lightHighContrast: UInt32, _ darkHighContrast: UInt32) {
      self.light = BrandRGB(hex: light)
      self.dark = BrandRGB(hex: dark)
      self.lightHighContrast = BrandRGB(hex: lightHighContrast)
      self.darkHighContrast = BrandRGB(hex: darkHighContrast)
    }

    /// Fixed colour (shield tokens, PF-33).
    init(fixed: BrandRGB) {
      light = fixed
      dark = fixed
      lightHighContrast = fixed
      darkHighContrast = fixed
    }

    subscript(_ appearance: BrandAppearance) -> BrandRGB {
      switch appearance {
      case .light: light
      case .dark: dark
      case .lightHighContrast: lightHighContrast
      case .darkHighContrast: darkHighContrast
      }
    }
  }

  /// System green / orange / red / gray reference values (see `SystemColorReference`); the same in every direction.
  private static func statusReference(_ token: BrandToken) -> FourWay {
    switch token {
    case .statusOk: FourWay(0x34C759, 0x30D158, 0x248A3D, 0x30DB5B)
    case .statusWarn: FourWay(0xFF9500, 0xFF9F0A, 0xC93400, 0xFFB340)
    case .statusFault: FourWay(0xFF3B30, 0xFF453A, 0xD70015, 0xFF6961)
    case .statusNeutral: FourWay(0x8E8E93, 0x8E8E93, 0x6C6C70, 0xAEAEB2)
    default: preconditionFailure("\(token.rawValue) is not a status token")
    }
  }

  /// Candidate block screens of §2.2 (verbatim). Fixed, no light / dark switch.
  static func shieldValue(_ token: BrandToken, direction: BrandDirection) -> BrandRGB {
    let hex: UInt32 =
      switch (direction, token) {
      case (.a, .shieldSurface), (.a, .shieldButtonLabel): 0x12302F
      case (.a, .shieldTitle), (.a, .shieldButton): 0xF6F1E7
      case (.a, .shieldSubtitle): 0xC9D9D4
      case (.a, .shieldSecondaryLabel): 0xF2B8A0
      case (.a, .shieldMarkDisk): 0x143C44
      case (.a, .shieldMarkRing): 0xEBF0EF

      case (.b, .shieldSurface), (.b, .shieldButtonLabel): 0x14102B
      case (.b, .shieldTitle): 0xFFFFFF
      case (.b, .shieldSubtitle): 0xCBC3F0
      case (.b, .shieldButton), (.b, .shieldSecondaryLabel), (.b, .shieldMarkRing): 0xFFB547
      case (.b, .shieldMarkDisk): 0x3B2A8C

      case (.c, .shieldSurface), (.c, .shieldButtonLabel), (.c, .shieldMarkDisk): 0x1B1B1B
      case (.c, .shieldTitle): 0xF7F3EA
      case (.c, .shieldSubtitle): 0xD9D3C5
      case (.c, .shieldButton), (.c, .shieldSecondaryLabel), (.c, .shieldMarkRing): 0xFFD43B

      default: preconditionFailure("\(token.rawValue) is not a shield token")
      }
    return BrandRGB(hex: hex)
  }

  // MARK: - Direction tables (Proposed; base colours from §2.2, the rest chosen so every declared pair passes)

  /// Direction A (light, dark, light + IC, dark + IC). Status and shield tokens come from the shared helpers.
  private static func directionA(_ token: BrandToken) -> FourWay {
    switch token {
    case .brandPrimary: FourWay(0x1F4E4A, 0x6FBFB4, 0x163A37, 0x94D8CF)
    case .brandOnPrimary: FourWay(0xFFFFFF, 0x0C1B1A, 0xFFFFFF, 0x000000)
    case .brandAccent: FourWay(0xC2522D, 0xE98A66, 0xA0401F, 0xF5A788)
    case .brandOnAccent: FourWay(0xFFFFFF, 0x1A0D08, 0xFFFFFF, 0x000000)
    case .surfaceBase: FourWay(0xF6F1E7, 0x0E1B1A, 0xF6F1E7, 0x000000)
    case .surfaceCard: FourWay(0xFFFDF8, 0x172826, 0xFFFFFF, 0x0F1F1D)
    case .surfaceOnSurface: FourWay(0x1A2A28, 0xEEF3F1, 0x0B1514, 0xFFFFFF)
    case .surfaceOnSurfaceSecondary: FourWay(0x4E5E5B, 0xA8BAB6, 0x36433F, 0xCAD7D4)
    case .levelNudge: FourWay(0x55908A, 0x5E9A93, 0x3F7770, 0x6BA69E)
    case .levelCommit: FourWay(0x2F6F68, 0x8CC7BF, 0x245A54, 0xAEDDD6)
    case .levelLockdown: FourWay(0x143C44, 0xB9E3DD, 0x0B2A30, 0xE3F6F3)
    case .levelTrack: FourWay(0xD8E3E1, 0x2C403D, 0xB9CBC8, 0x4A615D)
    case .statusOk, .statusWarn, .statusFault, .statusNeutral: statusReference(token)
    case .shieldSurface, .shieldTitle, .shieldSubtitle, .shieldButton, .shieldButtonLabel, .shieldSecondaryLabel,
      .shieldMarkDisk, .shieldMarkRing:
      FourWay(fixed: shieldValue(token, direction: .a))
    }
  }

  /// Direction B (light, dark, light + IC, dark + IC). Status and shield tokens come from the shared helpers.
  private static func directionB(_ token: BrandToken) -> FourWay {
    switch token {
    case .brandPrimary: FourWay(0x3B2A8C, 0xA89BF2, 0x2E2070, 0xC5BCFF)
    case .brandOnPrimary: FourWay(0xFFFFFF, 0x14102B, 0xFFFFFF, 0x000000)
    case .brandAccent: FourWay(0xFFB547, 0xFFB547, 0xFFC56E, 0xFFC979)
    case .brandOnAccent: FourWay(0x14102B, 0x14102B, 0x000000, 0x000000)
    case .surfaceBase: FourWay(0xF4F2FB, 0x14102B, 0xF4F2FB, 0x000000)
    case .surfaceCard: FourWay(0xFFFFFF, 0x1F1A40, 0xFFFFFF, 0x1A1633)
    case .surfaceOnSurface: FourWay(0x1A1533, 0xF1EEFF, 0x0D0A1F, 0xFFFFFF)
    case .surfaceOnSurfaceSecondary: FourWay(0x56507A, 0xB9B2DE, 0x3D3862, 0xD6D0F5)
    case .levelNudge: FourWay(0x7F72CC, 0x7C6FD6, 0x6255B5, 0x9A8FEA)
    case .levelCommit: FourWay(0x4F3FAE, 0xA99EF0, 0x3D2E96, 0xC2B9FF)
    case .levelLockdown: FourWay(0x2A1D6E, 0xD6CFFF, 0x1C1150, 0xECE8FF)
    case .levelTrack: FourWay(0xE2DEF3, 0x322B5C, 0xC9C2E6, 0x4C4480)
    case .statusOk, .statusWarn, .statusFault, .statusNeutral: statusReference(token)
    case .shieldSurface, .shieldTitle, .shieldSubtitle, .shieldButton, .shieldButtonLabel, .shieldSecondaryLabel,
      .shieldMarkDisk, .shieldMarkRing:
      FourWay(fixed: shieldValue(token, direction: .b))
    }
  }

  /// Direction C (light, dark, light + IC, dark + IC). Status and shield tokens come from the shared helpers.
  private static func directionC(_ token: BrandToken) -> FourWay {
    switch token {
    case .brandPrimary: FourWay(0xFFD43B, 0xFFD43B, 0xFFCC1F, 0xFFE07A)
    case .brandOnPrimary: FourWay(0x1B1B1B, 0x1B1B1B, 0x000000, 0x000000)
    case .brandAccent: FourWay(0xE4572E, 0xFF7A52, 0xE4572E, 0xFF9572)
    case .brandOnAccent: FourWay(0x1B1B1B, 0x1B1B1B, 0x000000, 0x000000)
    case .surfaceBase: FourWay(0xF7F3EA, 0x1B1B1B, 0xF7F3EA, 0x000000)
    case .surfaceCard: FourWay(0xFFFFFF, 0x262522, 0xFFFFFF, 0x1C1B19)
    case .surfaceOnSurface: FourWay(0x1B1B1B, 0xF7F3EA, 0x000000, 0xFFFFFF)
    case .surfaceOnSurfaceSecondary: FourWay(0x5A554B, 0xC2BBAD, 0x3E3A32, 0xDDD7CA)
    case .levelNudge: FourWay(0xA97A00, 0xA88420, 0x8A6300, 0xC9A238)
    case .levelCommit: FourWay(0x765400, 0xE0B53A, 0x5E4300, 0xF0CC5E)
    case .levelLockdown: FourWay(0x3D2C00, 0xFFE38F, 0x2A1E00, 0xFFF0C2)
    case .levelTrack: FourWay(0xEDE6D3, 0x3D3A33, 0xD6CDB5, 0x5C574C)
    case .statusOk, .statusWarn, .statusFault, .statusNeutral: statusReference(token)
    case .shieldSurface, .shieldTitle, .shieldSubtitle, .shieldButton, .shieldButtonLabel, .shieldSecondaryLabel,
      .shieldMarkDisk, .shieldMarkRing:
      FourWay(fixed: shieldValue(token, direction: .c))
    }
  }
}
