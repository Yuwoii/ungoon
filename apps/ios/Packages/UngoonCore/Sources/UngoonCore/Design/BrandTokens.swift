import Foundation

// Design tokens (06 Wireframes §2.2 "Visual system: Hearth", 03 Tech Architecture AR-13 + §3 box "Design tokens and
// the block-screen style", PRD NFR-8 / NFR-14; Improvement Round 1 Step 5). Plain sRGB values, Foundation only, so
// contrast is tested on Linux. The app adapts them with a thin SwiftUI layer (`Components/Theme.swift`), the block
// screen with a thin UIKit layer (`Extensions/Shared/BrandUIKit.swift`); neither redefines a value.
//
// ✅ Decided 2026-12-06 (owner, brief D11): direction A **"Hearth"** is the one app-wide set (light, dark and both
// Increase Contrast columns of §2.2, verbatim). The earlier A "Harbour" set and the interim teal ramp are removed.
// B "Night Watch" and C "Buddy" survive only as **block-screen** sets for the TestFlight debug switch; they have no
// app colours.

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

/// The block-screen colour families (06 Wireframes §2.2). Only **Hearth** has app colours; B and C exist only as
/// block screens for the TestFlight debug switch ("Comparison block screens B and C").
public enum BrandDirection: String, Sendable, CaseIterable {
  /// "Hearth": warm, soft, unhurried (Oat / Cocoa / Stone / Sage / Mist, Ember for Get help only). App-wide.
  case hearth
  /// "Night Watch": dark indigo with amber. Block screen only (debug).
  case b
  /// "Buddy": ink with sun yellow. Block screen only (debug).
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
  case surfaceTint = "surface.tint"
  case surfaceFill = "surface.fill"
  case surfaceSeparator = "surface.separator"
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
    case .surfaceBase, .surfaceCard, .surfaceTint, .surfaceFill, .surfaceSeparator, .surfaceOnSurface,
      .surfaceOnSurfaceSecondary:
      .surface
    case .levelNudge, .levelCommit, .levelLockdown, .levelTrack: .level
    case .statusOk, .statusWarn, .statusFault, .statusNeutral: .status
    case .shieldSurface, .shieldTitle, .shieldSubtitle, .shieldButton, .shieldButtonLabel, .shieldSecondaryLabel,
      .shieldMarkDisk, .shieldMarkRing:
      .shield
    }
  }

  /// The level-dot colour of a level (§2). In Hearth every level is Sage: the **number of filled dots** carries the
  /// level, never the colour (NFR-8). `level.track` colours the unfilled dot rings (also Sage).
  public static func level(_ level: Level) -> BrandToken {
    switch level {
    case .nudge: .levelNudge
    case .commit: .levelCommit
    case .lockdown: .levelLockdown
    }
  }

  /// The three level tokens, weakest first (`level.track` is not a level step).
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

/// A declared foreground/background pair of §2.2, tested in every appearance.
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

  /// Every system surface a level glyph can sit on where a system list is not restyled (grouped background, rows,
  /// nested rows).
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

/// The named Hearth base colours of the board (§2.2), for code that needs one fixed value (the app icon, the
/// privacy-blur mark, tests).
public enum Hearth {
  /// Oat: the light ground, and the mark on the Sage disk.
  public static let oat = BrandRGB(hex: 0xFBF6F0)
  /// Cocoa: text in light mode, card in dark mode.
  public static let cocoa = BrandRGB(hex: 0x2B2521)
  /// Stone: quiet text in light mode.
  public static let stone = BrandRGB(hex: 0x6E625A)
  /// Sage: the one brand colour (primary actions, level dots, selection, AccentColor), white text on it.
  public static let sage = BrandRGB(hex: 0x2F6B5E)
  /// Light sage: Sage in dark mode.
  public static let lightSage = BrandRGB(hex: 0x8CC2B3)
  /// Mist: tint tiles and the block-screen surface.
  public static let mist = BrandRGB(hex: 0xE3EEE9)
  /// Ember: "Get help" only (never a fault, never a level).
  public static let ember = BrandRGB(hex: 0xA2442E)
  /// The dark ground (`surface.base` dark), also the text on light sage / light ember in dark mode.
  public static let night = BrandRGB(hex: 0x1E1916)
}

public enum BrandPalette {
  /// The Hearth value of `token` in `appearance` (the app-wide set). Shield tokens are fixed: the Hearth block
  /// screen, the same in all four appearances.
  public static func value(_ token: BrandToken, appearance: BrandAppearance) -> BrandRGB {
    hearth(token)[appearance]
  }

  /// A block-screen token's fixed value in one block-screen family (Hearth, or B / C for the debug switch).
  /// `preconditionFailure` for a non-shield token: B and C have no app colours.
  public static func shieldValue(_ token: BrandToken, direction: BrandDirection) -> BrandRGB {
    precondition(token.group == .shield, "\(token.rawValue) is not a shield token")
    let hex: UInt32 =
      switch (direction, token) {
      // Hearth (§2.2 "Hearth block screen"): light Mist surface, Sage "Close" with white label, Oat mark on a Sage
      // disk. `shieldSecondaryLabel` white (issue 11, 2026-12-09) is the dark-appearance value only: since build 8
      // the Hearth palette draws "Get help" with `ShieldStyle.secondaryButtonLabel` (system label, appearance-
      // dependent) because iOS draws the pill light in light mode on some devices (iPhone SE, 2026-12-11).
      case (.hearth, .shieldSurface): 0xE3EEE9
      case (.hearth, .shieldTitle): 0x1E4A41
      case (.hearth, .shieldSubtitle): 0x4A5A55
      case (.hearth, .shieldButton), (.hearth, .shieldMarkDisk): 0x2F6B5E
      case (.hearth, .shieldButtonLabel), (.hearth, .shieldSecondaryLabel): 0xFFFFFF
      case (.hearth, .shieldMarkRing): 0xFBF6F0

      // B "Night Watch" (debug comparison, unchanged from the Step 5 prep).
      case (.b, .shieldSurface), (.b, .shieldButtonLabel): 0x14102B
      case (.b, .shieldTitle): 0xFFFFFF
      case (.b, .shieldSubtitle): 0xCBC3F0
      case (.b, .shieldButton), (.b, .shieldSecondaryLabel), (.b, .shieldMarkRing): 0xFFB547
      case (.b, .shieldMarkDisk): 0x3B2A8C

      // C "Buddy" (debug comparison, unchanged from the Step 5 prep).
      case (.c, .shieldSurface), (.c, .shieldButtonLabel), (.c, .shieldMarkDisk): 0x1B1B1B
      case (.c, .shieldTitle): 0xF7F3EA
      case (.c, .shieldSubtitle): 0xD9D3C5
      case (.c, .shieldButton), (.c, .shieldSecondaryLabel), (.c, .shieldMarkRing): 0xFFD43B

      default: preconditionFailure("\(token.rawValue) is not a shield token")
      }
    return BrandRGB(hex: hex)
  }

  /// App pairs of §2.2 ("Declared contrast pairs"), tested in all four appearances.
  public static let declaredPairs: [BrandContrastPair] = [
    BrandContrastPair(.surfaceOnSurface, on: .surfaceBase, .text),
    BrandContrastPair(.surfaceOnSurface, on: .surfaceCard, .text),
    BrandContrastPair(.surfaceOnSurfaceSecondary, on: .surfaceBase, .text),
    BrandContrastPair(.surfaceOnSurfaceSecondary, on: .surfaceCard, .text),
    BrandContrastPair(.surfaceOnSurfaceSecondary, on: .surfaceTint, .text),
    BrandContrastPair(.brandOnPrimary, on: .brandPrimary, .text),
    BrandContrastPair(.brandPrimary, on: .surfaceBase, .text),
    BrandContrastPair(.brandPrimary, on: .surfaceCard, .text),
    BrandContrastPair(.brandPrimary, on: .surfaceTint, .text),
    BrandContrastPair(.brandOnAccent, on: .brandAccent, .text),
    BrandContrastPair(.brandAccent, on: .surfaceBase, .text),
    BrandContrastPair(.levelNudge, on: .surfaceCard, .graphic),
    BrandContrastPair(.levelCommit, on: .surfaceCard, .graphic),
    BrandContrastPair(.levelLockdown, on: .surfaceCard, .graphic),
    BrandContrastPair(.levelTrack, on: .surfaceCard, .graphic),
  ]

  /// Block-screen pairs of §2.2 / §6: shield text always 4.5:1; the mark 3:1 on its disk and the disk 3:1 on the
  /// surface (so the icon reads, feedback #1). The secondary label is not in this list: it sits on the grey pill iOS
  /// draws (`shieldSecondaryPillMeasured`), which is not a token we can set.
  public static let shieldPairs: [BrandContrastPair] = [
    BrandContrastPair(.shieldTitle, on: .shieldSurface, .text),
    BrandContrastPair(.shieldSubtitle, on: .shieldSurface, .text),
    BrandContrastPair(.shieldButtonLabel, on: .shieldButton, .text),
    BrandContrastPair(.shieldMarkRing, on: .shieldMarkDisk, .graphic),
  ]

  /// The background iOS draws behind the **secondary** shield button: a dark grey pill. `ShieldConfiguration` has no
  /// colour slot for it. **Measured**, not chosen: sampled from the owner's device screenshot
  /// `docs/log/assets/2026-12-08-safari-spike-ungoon-block-screen.png` (iOS 27.2.1, Hearth block screen, phone in
  /// light mode; pill interior left and right of the label: mode RGB 106/107/106, range 104…106 / 105…108 / 104…107).
  /// The Hearth secondary label (white) must reach 4.5:1 on it (issue 11). UNVERIFIED for dark mode and the other
  /// styles: the pill may be a material that shifts with what is behind it. Build 7 (2026-12-11): an iPhone SE in
  /// light mode drew the pill LIGHT, so since build 8 the label follows the appearance
  /// (`ShieldStyle.secondaryButtonLabel`).
  public static let shieldSecondaryPillMeasured = BrandRGB(hex: 0x6A6B6A)
  /// The lightest pixel sampled inside the pill (worst case for a white label).
  public static let shieldSecondaryPillMeasuredLightest = BrandRGB(hex: 0x6A6C6B)

  /// The disk-on-surface pair holds for Hearth only (B and C draw a disk the colour of, or close to, their dark
  /// surface; their mark ring carries the icon there).
  public static let hearthShieldIconPair = BrandContrastPair(.shieldMarkDisk, on: .shieldSurface, .graphic)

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

  /// Sage in the four appearances: `brand.primary` and every `level.*` token (§2.2 "`brand.primary` = `level.*`").
  private static let sage = FourWay(0x2F6B5E, 0x8CC2B3, 0x24564B, 0xA6D4C7)

  /// Hearth (§2.2 "Hearth app colours", verbatim): light · dark · light + IC · dark + IC.
  private static func hearth(_ token: BrandToken) -> FourWay {
    switch token {
    case .surfaceBase: FourWay(0xFBF6F0, 0x1E1916, 0xFBF6F0, 0x1E1916)
    case .surfaceCard: FourWay(0xFFFFFF, 0x2B2521, 0xFFFFFF, 0x2B2521)
    case .surfaceTint: FourWay(0xE3EEE9, 0x2E3B36, 0xE3EEE9, 0x2E3B36)
    case .surfaceFill: FourWay(0xEFE6DC, 0x3A322D, 0xEFE6DC, 0x3A322D)
    case .surfaceSeparator: FourWay(0xEDE4DA, 0x3A322D, 0xCFC3B6, 0x5A4F48)
    case .surfaceOnSurface: FourWay(0x2B2521, 0xFBF6F0, 0x2B2521, 0xFFFFFF)
    case .surfaceOnSurfaceSecondary: FourWay(0x6E625A, 0xC9BDB2, 0x5A4F48, 0xDDD3CA)
    case .brandPrimary, .levelNudge, .levelCommit, .levelLockdown, .levelTrack: sage
    case .brandOnPrimary: FourWay(0xFFFFFF, 0x1E1916, 0xFFFFFF, 0x1E1916)
    case .brandAccent: FourWay(0xA2442E, 0xE8907A, 0x8E3B27, 0xF0A893)
    case .brandOnAccent: FourWay(0xFFFFFF, 0x1E1916, 0xFFFFFF, 0x1E1916)
    case .statusOk, .statusWarn, .statusFault, .statusNeutral: statusReference(token)
    case .shieldSurface, .shieldTitle, .shieldSubtitle, .shieldButton, .shieldButtonLabel, .shieldSecondaryLabel,
      .shieldMarkDisk, .shieldMarkRing:
      FourWay(fixed: shieldValue(token, direction: .hearth))
    }
  }

  /// System green / orange / red / gray reference values (see `SystemColorReference`). The app draws status with the
  /// real system colours; these exist for the red-band tests.
  private static func statusReference(_ token: BrandToken) -> FourWay {
    switch token {
    case .statusOk: FourWay(0x34C759, 0x30D158, 0x248A3D, 0x30DB5B)
    case .statusWarn: FourWay(0xFF9500, 0xFF9F0A, 0xC93400, 0xFFB340)
    case .statusFault: FourWay(0xFF3B30, 0xFF453A, 0xD70015, 0xFF6961)
    case .statusNeutral: FourWay(0x8E8E93, 0x8E8E93, 0x6C6C70, 0xAEAEB2)
    default: preconditionFailure("\(token.rawValue) is not a status token")
    }
  }
}
