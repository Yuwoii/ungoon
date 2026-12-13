import Foundation
import Testing

@testable import UngoonCore

/// 06 Wireframes §2.2 + §10, PRD NFR-8 / NFR-14, 03 Tech Architecture AR-13 + §11 (Step 5, Hearth 2026-12-06):
/// tokens, contrast, level dots and the block-screen style.
@Suite("Design tokens")
struct DesignTokenTests {
  private static func rgb(_ hex: UInt32) -> BrandRGB { BrandRGB(hex: hex) }

  private static func ratio(_ a: BrandRGB, _ b: BrandRGB) -> Double { ContrastMath.ratio(a, b) }

  private static func approx(_ value: Double, _ expected: Double, tolerance: Double = 0.01) -> Bool {
    abs(value - expected) <= tolerance
  }

  // MARK: - BrandRGB

  @Test func hexInitAndStringRoundTrip() {
    let color = BrandRGB(hex: 0x143C44)
    #expect(Self.approx(color.red, 20.0 / 255, tolerance: 1e-12))
    #expect(Self.approx(color.green, 60.0 / 255, tolerance: 1e-12))
    #expect(Self.approx(color.blue, 68.0 / 255, tolerance: 1e-12))
    #expect(color.hexString == "#143C44")
    #expect(BrandRGB(hexString: "#143c44") == color)
    #expect(BrandRGB(hexString: "143C44") == color)
    #expect(BrandRGB(hexString: "#143C4") == nil)
    #expect(BrandRGB(hexString: "#GG3C44") == nil)
    #expect(BrandRGB(hexString: "") == nil)
  }

  @Test func appearanceFromTraits() {
    #expect(BrandAppearance(isDark: false, isHighContrast: false) == .light)
    #expect(BrandAppearance(isDark: true, isHighContrast: false) == .dark)
    #expect(BrandAppearance(isDark: false, isHighContrast: true) == .lightHighContrast)
    #expect(BrandAppearance(isDark: true, isHighContrast: true) == .darkHighContrast)
    for appearance in BrandAppearance.allCases {
      #expect(
        BrandAppearance(isDark: appearance.isDark, isHighContrast: appearance.isHighContrast) == appearance)
    }
  }

  // MARK: - Contrast maths

  @Test func contrastMatchesKnownValues() {
    let white = Self.rgb(0xFFFFFF)
    let black = Self.rgb(0x000000)
    #expect(Self.approx(Self.ratio(white, SystemColorReference.systemBlueLight), 3.52))
    #expect(Self.approx(Self.ratio(white, SystemColorReference.legacySystemBlue), 4.02))
    #expect(Self.approx(Self.ratio(black, white), 21, tolerance: 1e-9))
    #expect(Self.approx(Self.ratio(white, white), 1, tolerance: 1e-12))
    // Symmetric.
    #expect(Self.ratio(white, Self.rgb(0x1F4E4A)) == Self.ratio(Self.rgb(0x1F4E4A), white))
    // §2.2 / research numbers.
    #expect(Self.approx(Self.ratio(white, Self.rgb(0x1F4E4A)), 9.35))
    #expect(Self.approx(Self.ratio(white, Self.rgb(0xC2522D)), 4.63))
    #expect(Self.approx(Self.ratio(white, Self.rgb(0xE4572E)), 3.68))
    #expect(Self.approx(Self.ratio(Self.rgb(0xFFB547), Self.rgb(0x14102B)), 10.5, tolerance: 0.05))
    #expect(Self.approx(ContrastMath.relativeLuminance(white), 1, tolerance: 1e-12))
    #expect(ContrastMath.relativeLuminance(black) == 0)
  }

  @Test func greyscaleLightnessAndHueHelpers() {
    #expect(Self.approx(ContrastMath.greyscaleLightness(Self.rgb(0xFFFFFF)), 100, tolerance: 1e-6))
    #expect(ContrastMath.greyscaleLightness(Self.rgb(0x000000)) == 0)
    #expect(Self.approx(ContrastMath.greyscaleLightness(Self.rgb(0x777777)), 50, tolerance: 0.5))
    #expect(ContrastMath.hue(Self.rgb(0x808080)) == nil)
    #expect(Self.approx(ContrastMath.hue(Self.rgb(0xFF0000)) ?? -1, 0, tolerance: 1e-9))
    #expect(Self.approx(ContrastMath.hue(Self.rgb(0x00FF00)) ?? -1, 120, tolerance: 1e-9))
    #expect(Self.approx(ContrastMath.hue(Self.rgb(0x0000FF)) ?? -1, 240, tolerance: 1e-9))
    #expect(Self.approx(ContrastMath.hue(Self.rgb(0xFF00FF)) ?? -1, 300, tolerance: 1e-9))
    #expect(ContrastMath.isInRedBand(Self.rgb(0xFF3B30)))
    #expect(ContrastMath.isInRedBand(Self.rgb(0xD70015)))
    #expect(!ContrastMath.isInRedBand(Self.rgb(0x143C44)))
    #expect(!ContrastMath.isInRedBand(Self.rgb(0x8E8E93)))  // grey: no hue
    #expect(!ContrastMath.isInRedBand(Self.rgb(0xFFB547)))  // amber
    #expect(!ContrastMath.isInRedBand(Self.rgb(0x2F6B5E)))  // Sage
  }

  // MARK: - Every token has a value

  @Test func everyTokenHasAValueInEveryAppearance() {
    #expect(BrandToken.allCases.count == 27)
    for appearance in BrandAppearance.allCases {
      for token in BrandToken.allCases {
        let value = BrandPalette.value(token, appearance: appearance)
        #expect((0...1).contains(value.red) && (0...1).contains(value.green) && (0...1).contains(value.blue))
      }
    }
    // Every group of §2.2 is present: seven surface tokens since 2026-12-06, eight for the shield.
    let groups = Dictionary(grouping: BrandToken.allCases, by: \.group).mapValues(\.count)
    #expect(groups == [.brand: 4, .surface: 7, .level: 4, .status: 4, .shield: 8])
    // Raw values are the spec names.
    #expect(BrandToken(rawValue: "surface.onSurfaceSecondary") == .surfaceOnSurfaceSecondary)
    #expect(BrandToken(rawValue: "surface.tint") == .surfaceTint)
    #expect(BrandToken(rawValue: "surface.fill") == .surfaceFill)
    #expect(BrandToken(rawValue: "surface.separator") == .surfaceSeparator)
    #expect(BrandToken(rawValue: "shield.markRing") == .shieldMarkRing)
    // Only Hearth has app colours; B and C are block screens only.
    #expect(BrandDirection.allCases == [.hearth, .b, .c])
  }

  @Test func shieldTokensAreFixedAcrossAppearances() {
    for token in BrandToken.allCases where token.group == .shield {
      let values = Set(BrandAppearance.allCases.map { BrandPalette.value(token, appearance: $0) })
      #expect(values == [BrandPalette.shieldValue(token, direction: .hearth)], "\(token.rawValue)")
    }
  }

  /// §2.2 "Hearth app colours", verbatim (light · dark · light + IC · dark + IC).
  @Test func hearthAppColoursAreVerbatim() {
    let expected: [BrandToken: [String]] = [
      .surfaceBase: ["#FBF6F0", "#1E1916", "#FBF6F0", "#1E1916"],
      .surfaceCard: ["#FFFFFF", "#2B2521", "#FFFFFF", "#2B2521"],
      .surfaceTint: ["#E3EEE9", "#2E3B36", "#E3EEE9", "#2E3B36"],
      .surfaceFill: ["#EFE6DC", "#3A322D", "#EFE6DC", "#3A322D"],
      .surfaceSeparator: ["#EDE4DA", "#3A322D", "#CFC3B6", "#5A4F48"],
      .surfaceOnSurface: ["#2B2521", "#FBF6F0", "#2B2521", "#FFFFFF"],
      .surfaceOnSurfaceSecondary: ["#6E625A", "#C9BDB2", "#5A4F48", "#DDD3CA"],
      .brandPrimary: ["#2F6B5E", "#8CC2B3", "#24564B", "#A6D4C7"],
      .brandOnPrimary: ["#FFFFFF", "#1E1916", "#FFFFFF", "#1E1916"],
      .brandAccent: ["#A2442E", "#E8907A", "#8E3B27", "#F0A893"],
      .brandOnAccent: ["#FFFFFF", "#1E1916", "#FFFFFF", "#1E1916"],
    ]
    let order: [BrandAppearance] = [.light, .dark, .lightHighContrast, .darkHighContrast]
    #expect(order == BrandAppearance.allCases)
    for (token, hexes) in expected {
      #expect(order.map { BrandPalette.value(token, appearance: $0).hexString } == hexes, "\(token.rawValue)")
    }
    // Named base colours of the board.
    #expect(Hearth.oat.hexString == "#FBF6F0")
    #expect(Hearth.cocoa.hexString == "#2B2521")
    #expect(Hearth.stone.hexString == "#6E625A")
    #expect(Hearth.sage.hexString == "#2F6B5E")
    #expect(Hearth.mist.hexString == "#E3EEE9")
    #expect(Hearth.ember.hexString == "#A2442E")
    #expect(BrandPalette.value(.surfaceBase, appearance: .light) == Hearth.oat)
    #expect(BrandPalette.value(.surfaceOnSurface, appearance: .light) == Hearth.cocoa)
    #expect(BrandPalette.value(.surfaceOnSurfaceSecondary, appearance: .light) == Hearth.stone)
    #expect(BrandPalette.value(.brandPrimary, appearance: .light) == Hearth.sage)
    #expect(BrandPalette.value(.brandPrimary, appearance: .dark) == Hearth.lightSage)
    #expect(BrandPalette.value(.surfaceTint, appearance: .light) == Hearth.mist)
    #expect(BrandPalette.value(.brandAccent, appearance: .light) == Hearth.ember)
    #expect(BrandPalette.value(.surfaceBase, appearance: .dark) == Hearth.night)
  }

  @Test func blockScreensAreVerbatim() {
    let expected: [BrandDirection: [BrandToken: String]] = [
      .hearth: [
        .shieldSurface: "#E3EEE9", .shieldTitle: "#1E4A41", .shieldSubtitle: "#4A5A55", .shieldButton: "#2F6B5E",
        .shieldButtonLabel: "#FFFFFF", .shieldSecondaryLabel: "#FFFFFF", .shieldMarkDisk: "#2F6B5E",
        .shieldMarkRing: "#FBF6F0",
      ],
      .b: [
        .shieldSurface: "#14102B", .shieldTitle: "#FFFFFF", .shieldSubtitle: "#CBC3F0", .shieldButton: "#FFB547",
        .shieldButtonLabel: "#14102B", .shieldSecondaryLabel: "#FFB547", .shieldMarkDisk: "#3B2A8C",
        .shieldMarkRing: "#FFB547",
      ],
      .c: [
        .shieldSurface: "#1B1B1B", .shieldTitle: "#F7F3EA", .shieldSubtitle: "#D9D3C5", .shieldButton: "#FFD43B",
        .shieldButtonLabel: "#1B1B1B", .shieldSecondaryLabel: "#FFD43B", .shieldMarkDisk: "#1B1B1B",
        .shieldMarkRing: "#FFD43B",
      ],
    ]
    for (direction, tokens) in expected {
      #expect(tokens.count == 8)
      for (token, hex) in tokens {
        #expect(BrandPalette.shieldValue(token, direction: direction).hexString == hex, "\(direction) \(token.rawValue)")
      }
    }
    // The old A "Harbour" block screen is gone.
    for direction in BrandDirection.allCases {
      #expect(BrandPalette.shieldValue(.shieldSurface, direction: direction).hexString != "#12302F")
    }
  }

  // MARK: - Declared pairs (NFR-8)

  @Test func declaredPairsPassInEveryAppearance() {
    #expect(BrandPalette.declaredPairs.count == 15)
    for appearance in BrandAppearance.allCases {
      for pair in BrandPalette.declaredPairs {
        let foreground = BrandPalette.value(pair.foreground, appearance: appearance)
        let background = BrandPalette.value(pair.background, appearance: appearance)
        let value = Self.ratio(foreground, background)
        #expect(
          value >= pair.requirement.minimumRatio,
          "\(appearance) \(pair.foreground.rawValue) on \(pair.background.rawValue) = \(value)")
      }
    }
  }

  /// §2.2 "Declared contrast pairs" numbers (rounded to one decimal), so a value edit that keeps the minimum but
  /// silently changes the published table fails.
  @Test func declaredPairsMatchTheSpecTable() {
    // The spec rounds half up from the exact ratio (7.549… prints as 7.55 → 7.6), so compare within 0.06.
    struct Ratios: Equatable {
      let values: [Double]
      static func == (lhs: Ratios, rhs: Ratios) -> Bool {
        lhs.values.count == rhs.values.count && zip(lhs.values, rhs.values).allSatisfy { abs($0 - $1) <= 0.06 }
      }
    }
    func r(_ fg: BrandToken, _ bg: BrandToken) -> Ratios {
      Ratios(
        values: BrandAppearance.allCases.map {
          Self.ratio(BrandPalette.value(fg, appearance: $0), BrandPalette.value(bg, appearance: $0))
        })
    }
    #expect(r(.surfaceOnSurface, .surfaceBase) == Ratios(values: [14.1, 16.2, 14.1, 17.4]))
    #expect(r(.surfaceOnSurface, .surfaceCard) == Ratios(values: [15.1, 14.1, 15.1, 15.1]))
    #expect(r(.surfaceOnSurfaceSecondary, .surfaceBase) == Ratios(values: [5.5, 9.5, 7.4, 11.8]))
    #expect(r(.surfaceOnSurfaceSecondary, .surfaceCard) == Ratios(values: [5.9, 8.2, 7.9, 10.3]))
    #expect(r(.surfaceOnSurfaceSecondary, .surfaceTint) == Ratios(values: [5.0, 6.4, 6.7, 7.9]))
    #expect(r(.brandOnPrimary, .brandPrimary) == Ratios(values: [6.2, 8.7, 8.4, 10.7]))
    #expect(r(.brandPrimary, .surfaceBase) == Ratios(values: [5.8, 8.7, 7.8, 10.7]))
    #expect(r(.brandPrimary, .surfaceCard) == Ratios(values: [6.2, 7.6, 8.4, 9.3]))
    #expect(r(.brandPrimary, .surfaceTint) == Ratios(values: [5.2, 5.8, 7.1, 7.2]))
    #expect(r(.brandOnAccent, .brandAccent) == Ratios(values: [6.2, 7.2, 7.5, 8.9]))
    #expect(r(.brandAccent, .surfaceBase) == Ratios(values: [5.7, 7.2, 7.0, 8.9]))
  }

  @Test func shieldPairsPassInEveryBlockScreen() {
    for direction in BrandDirection.allCases {
      for pair in BrandPalette.shieldPairs {
        let foreground = BrandPalette.shieldValue(pair.foreground, direction: direction)
        let background = BrandPalette.shieldValue(pair.background, direction: direction)
        let value = Self.ratio(foreground, background)
        #expect(
          value >= pair.requirement.minimumRatio,
          "\(direction) \(pair.foreground.rawValue) on \(pair.background.rawValue) = \(value)")
        // Text on a shield is always held to 4.5, the mark to 3.
        #expect(value >= (pair.foreground == .shieldMarkRing ? 3 : 4.5))
      }
    }
    // Hearth: the Sage disk reads on the Mist surface (feedback #1, "disk on Mist 5.2:1").
    let pair = BrandPalette.hearthShieldIconPair
    let disk = BrandPalette.shieldValue(pair.foreground, direction: .hearth)
    let surface = BrandPalette.shieldValue(pair.background, direction: .hearth)
    #expect(Self.ratio(disk, surface) >= 3)
    #expect(Self.approx(Self.ratio(disk, surface), 5.2, tolerance: 0.05))
    // §2.2 table: title 8.4, subtitle 6.1, Close 6.2, mark on disk 5.8 (second button: see the pill test).
    func hearth(_ fg: BrandToken, _ bg: BrandToken) -> Double {
      Self.ratio(
        BrandPalette.shieldValue(fg, direction: .hearth), BrandPalette.shieldValue(bg, direction: .hearth))
    }
    #expect(Self.approx(hearth(.shieldTitle, .shieldSurface), 8.4, tolerance: 0.05))
    #expect(Self.approx(hearth(.shieldSubtitle, .shieldSurface), 6.1, tolerance: 0.05))
    #expect(Self.approx(hearth(.shieldButtonLabel, .shieldButton), 6.2, tolerance: 0.05))
    #expect(Self.approx(hearth(.shieldMarkRing, .shieldMarkDisk), 5.8, tolerance: 0.05))
  }

  /// Issue 11 §1: iOS draws the second shield button as a dark grey pill. The grey is **measured** from the device
  /// screenshot `docs/log/assets/2026-12-08-safari-spike-ungoon-block-screen.png` (iOS 27.2.1; pill interior beside
  /// the label, 1 250 samples: mode RGB 106/107/106 = #6A6B6A, lightest 106/108/107 = #6A6C6B).
  @Test func hearthSecondaryLabelIsWhiteAndReadsOnTheMeasuredGreyPill() {
    #expect(BrandPalette.shieldSecondaryPillMeasured.hexString == "#6A6B6A")
    #expect(BrandPalette.shieldSecondaryPillMeasuredLightest.hexString == "#6A6C6B")
    let label = BrandPalette.shieldValue(.shieldSecondaryLabel, direction: .hearth)
    #expect(label.hexString == "#FFFFFF")
    let onPill = Self.ratio(label, BrandPalette.shieldSecondaryPillMeasured)
    #expect(onPill >= 4.5)
    #expect(Self.approx(onPill, 5.4, tolerance: 0.05))
    #expect(Self.ratio(label, BrandPalette.shieldSecondaryPillMeasuredLightest) >= 4.5)
    // The old Sage label on the same pill: the bug the owner saw (nearly invisible).
    #expect(Self.ratio(BrandRGB(hex: 0x2F6B5E), BrandPalette.shieldSecondaryPillMeasured) < 1.5)
    // The secondary label is no longer declared against the surface (white on Mist would fail, and is never drawn).
    #expect(!BrandPalette.shieldPairs.contains { $0.foreground == .shieldSecondaryLabel })
  }

  // MARK: Build 8: the second shield button's label per appearance

  /// ASSUMPTION (not measured on every device): the pill iOS draws behind the second shield button follows the
  /// appearance. Light: about #FFFFFF (iPhone SE, build 7 phone test 2026-12-11) or #F2F2F7 (systemGroupedBackground
  /// light). Dark: about #3A3A3C (systemGray4 / tertiarySystemFill dark). The 2026-12-08 screenshot measured #6A6B6A in
  /// light mode on another device (`shieldSecondaryPillMeasured`); white passes there, the light-mode label does not
  /// (no single colour can pass on both #FFFFFF and #6A6B6A), so the device check decides if that grey still occurs.
  static let assumedLightPills = [BrandRGB(hex: 0xFFFFFF), BrandRGB(hex: 0xF2F2F7)]
  static let assumedDarkPills = [BrandRGB(hex: 0x3A3A3C)]

  /// What `UIColor.label` resolves to (Apple's documented values: black in light, white in dark; the high-contrast
  /// variants are the same). Test reference only: core never holds system colour values.
  static func systemLabel(isDark: Bool) -> BrandRGB {
    isDark ? BrandRGB(hex: 0xFFFFFF) : BrandRGB(hex: 0x000000)
  }

  static func resolve(_ paint: ShieldPaint, isDark: Bool) -> BrandRGB? {
    switch paint {
    case .brand(_, let rgb): rgb
    case .system(.label): systemLabel(isDark: isDark)
    case .system(.white): BrandRGB(hex: 0xFFFFFF)
    case .system(.secondaryLabel), .system(.systemBlue): nil
    }
  }

  @Test func secondaryLabelReadsOnThePillInEachAppearance() throws {
    for variant in [ShieldStyleVariant.hearth, .plain] {
      let paint = ShieldStyle.palette(variant).secondaryLabel
      for (isDark, pills) in [(false, Self.assumedLightPills), (true, Self.assumedDarkPills)] {
        let label = try #require(Self.resolve(paint, isDark: isDark))
        for pill in pills {
          #expect(Self.ratio(label, pill) >= 4.5, "\(variant) dark=\(isDark) on \(pill.hexString)")
        }
      }
    }
    // The bug: the old fixed white on the light pill.
    #expect(Self.ratio(BrandRGB(hex: 0xFFFFFF), Self.assumedLightPills[1]) < 1.2)
    // The label must differ between the appearances (one fixed colour cannot read on both pills).
    let paint = ShieldStyle.secondaryButtonLabel
    #expect(Self.resolve(paint, isDark: false) != Self.resolve(paint, isDark: true))
    #expect(paint.rgb == nil, "must be a dynamic (named system) colour, not a fixed value")
  }

  @Test func requirementMinimums() {
    #expect(BrandContrastRequirement.text.minimumRatio == 4.5)
    #expect(BrandContrastRequirement.largeOrBoldText.minimumRatio == 3)
    #expect(BrandContrastRequirement.graphic.minimumRatio == 3)
  }

  // MARK: - Levels and red

  @Test func levelsAreAllSage() {
    for appearance in BrandAppearance.allCases {
      let primary = BrandPalette.value(.brandPrimary, appearance: appearance)
      for token in BrandToken.levelSteps + [.levelTrack] {
        #expect(BrandPalette.value(token, appearance: appearance) == primary, "\(appearance) \(token.rawValue)")
      }
    }
  }

  @Test func levelDotsAreGraphicsOnCardsAndSystemSurfaces() {
    for appearance in BrandAppearance.allCases {
      var surfaces = SystemColorReference.groupedSurfaces(appearance)
      surfaces.append(BrandPalette.value(.surfaceCard, appearance: appearance))
      surfaces.append(BrandPalette.value(.surfaceBase, appearance: appearance))
      for token in BrandToken.levelSteps {
        let value = BrandPalette.value(token, appearance: appearance)
        for surface in surfaces {
          #expect(
            Self.ratio(value, surface) >= 3,
            "\(appearance) \(token.rawValue) on \(surface.hexString) = \(Self.ratio(value, surface))")
        }
      }
    }
  }

  @Test func onlyStatusFaultIsRed() {
    for appearance in BrandAppearance.allCases {
      let fault = BrandPalette.value(.statusFault, appearance: appearance)
      #expect(ContrastMath.isInRedBand(fault), "\(appearance) fault \(fault.hexString)")
      for token in [BrandToken.statusOk, .statusWarn, .statusNeutral] {
        let value = BrandPalette.value(token, appearance: appearance)
        #expect(!ContrastMath.isInRedBand(value), "\(token.rawValue) \(appearance)")
      }
      // No level, no surface, no brand.primary is red.
      for token in BrandToken.allCases
      where token.group == .level || token.group == .surface || token == .brandPrimary || token == .brandOnPrimary {
        let value = BrandPalette.value(token, appearance: appearance)
        #expect(!ContrastMath.isInRedBand(value), "\(appearance) \(token.rawValue) \(value.hexString)")
      }
    }
  }

  @Test("Ember is Get help only: never a level, never equal to the fault colour")
  func emberIsNotAFault() {
    for appearance in BrandAppearance.allCases {
      let ember = BrandPalette.value(.brandAccent, appearance: appearance)
      let fault = BrandPalette.value(.statusFault, appearance: appearance)
      #expect(ember != fault)
      // Clearly a different colour from the system red, not a shade of it.
      #expect(Self.ratio(ember, fault) > 1.2, "\(appearance) Ember too close to the fault red")
      for token in BrandToken.allCases where token != .brandAccent {
        #expect(BrandPalette.value(token, appearance: appearance) != ember, "\(token.rawValue) uses Ember")
      }
      for token in BrandToken.levelSteps + [.levelTrack] {
        #expect(BrandPalette.value(token, appearance: appearance) != fault)
      }
    }
    // Ember never appears on any block screen.
    for direction in BrandDirection.allCases {
      for token in BrandToken.allCases where token.group == .shield {
        #expect(BrandPalette.shieldValue(token, direction: direction) != Hearth.ember)
      }
    }
  }

  @Test func levelTokenMapping() {
    #expect(BrandToken.level(.nudge) == .levelNudge)
    #expect(BrandToken.level(.commit) == .levelCommit)
    #expect(BrandToken.level(.lockdown) == .levelLockdown)
    #expect(BrandToken.levelSteps == Level.allCases.map(BrandToken.level))
  }

  // MARK: - Level glyphs (three dots)

  @Test("Glyphs have 1, 2 and 3 filled dots")
  func glyphsHaveOneTwoThreeFilledDots() {
    let specs = Level.allCases.map(LevelGlyphSpec.spec(for:))
    #expect(specs.map(\.level) == Level.allCases)
    #expect(specs.map(\.filledDotCount) == [1, 2, 3])
    #expect(LevelGlyphSpec.dotCount == 3)
    for spec in specs {
      let filled = (0..<LevelGlyphSpec.dotCount).filter(spec.isFilled)
      #expect(filled == Array(0..<spec.filledDotCount), "\(spec.level)")
      #expect(!spec.isFilled(-1) && !spec.isFilled(LevelGlyphSpec.dotCount))
    }
    // Pairwise different: the number of filled dots tells the levels apart in greyscale.
    #expect(Set(specs.map(\.filledDotCount)).count == 3)
  }

  @Test func dotGeometryFitsTheFrame() {
    #expect(LevelGlyphSpec.gapRatio > 0)
    #expect(Self.approx(LevelGlyphSpec.aspectRatio, 4, tolerance: 1e-12))
    let centres = (0..<LevelGlyphSpec.dotCount).map(LevelGlyphSpec.dotCentre)
    // Same baseline, evenly spaced, first and last dots touch the frame's edges.
    #expect(centres.allSatisfy { $0.y == 0.5 })
    #expect(Self.approx(centres[0].x - 0.5, 0, tolerance: 1e-12))
    #expect(Self.approx(centres[2].x + 0.5, LevelGlyphSpec.aspectRatio, tolerance: 1e-12))
    #expect(Self.approx(centres[1].x - centres[0].x, centres[2].x - centres[1].x, tolerance: 1e-12))
    // Dots never overlap.
    #expect(centres[1].x - centres[0].x > 1)
    // Unfilled ring: 1.5 pt at the default 7 pt dot, outer edge = the filled dot's edge.
    #expect(Self.approx(LevelGlyphSpec.ringStrokeRatio * LevelGlyphSpec.defaultDotDiameter, 1.5, tolerance: 1e-12))
    #expect(Self.approx(LevelGlyphSpec.ringRadiusRatio + LevelGlyphSpec.ringStrokeRatio / 2, 0.5, tolerance: 1e-12))
    #expect(LevelGlyphSpec.ringStrokeRatio < 0.5)
  }

  // MARK: - Block-screen style

  @Test func variantParsing() {
    #expect(ShieldStyleVariant(appGroupValue: "B") == .b)
    #expect(ShieldStyleVariant(appGroupValue: "C") == .c)
    #expect(ShieldStyleVariant(appGroupValue: "off") == .plain)
    for value in [nil, "", "A", "a", "b", "c", "D", "Off", "OFF", " B", "B ", "BC", "hearth"] as [String?] {
      #expect(ShieldStyleVariant(appGroupValue: value) == .hearth, "\(String(describing: value))")
    }
    for variant in ShieldStyleVariant.allCases {
      #expect(ShieldStyleVariant(appGroupValue: variant.appGroupValue) == variant)
    }
    #expect(ShieldStyleVariant.allCases == [.hearth, .b, .c, .plain])
    #expect(ShieldStyleVariant.hearth.appGroupValue == nil)
    #expect(ShieldStyleVariant.plain.appGroupValue == "off")
    #expect(ShieldStyleVariant.plain.direction == nil)
    #expect(ShieldStyleVariant.hearth.direction == .hearth)
    #expect(ShieldStyleVariant.b.direction == .b)
  }

  @Test("Unknown debug value → Hearth", arguments: ["A", "Z", "", "harbour", "a"])
  func unknownDebugValueIsHearth(value: String) {
    #expect(ShieldStyleVariant(appGroupValue: value) == .hearth)
    #expect(ShieldStyle.resolve(level: .lockdown, variant: .init(appGroupValue: value)).palette == ShieldStyle.palette(.hearth))
  }

  @Test func debugKeyIsStable() {
    #expect(ShieldAppGroupKeys.debugShieldStyleVariant == "debug.shieldStyleVariant")
  }

  @Test func variantStoreWritesExactStringAndHearthRemovesTheKey() throws {
    let suite = "ungoon.tests.shieldStyle.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let key = ShieldAppGroupKeys.debugShieldStyleVariant
    #expect(ShieldStyleVariant.stored(in: defaults) == .hearth)
    for (variant, expected) in [(ShieldStyleVariant.b, "B"), (.c, "C"), (.plain, "off")] {
      variant.store(in: defaults)
      #expect(defaults.string(forKey: key) == expected)
      #expect(ShieldStyleVariant.stored(in: defaults) == variant)
    }
    ShieldStyleVariant.hearth.store(in: defaults)
    #expect(defaults.object(forKey: key) == nil)
    #expect(ShieldStyleVariant.stored(in: defaults) == .hearth)
    // The Step 5 prep value, unknown or wrong-typed values read back as Hearth.
    for stale in ["A", "Z"] {
      defaults.set(stale, forKey: key)
      #expect(ShieldStyleVariant.stored(in: defaults) == .hearth)
    }
    defaults.set(2, forKey: key)
    #expect(ShieldStyleVariant.stored(in: defaults) == .hearth)
  }

  @Test func sameSurfaceAndMarkForEveryLevel() {
    for variant in ShieldStyleVariant.allCases {
      let specs = Level.allCases.map { ShieldStyle.resolve(level: $0, variant: variant) }
      #expect(Set(specs.map(\.palette.surface)).count == 1, "\(variant)")
      #expect(specs.allSatisfy { $0.palette == specs[0].palette }, "\(variant)")
      #expect(Set(specs.map(\.palette.markDisk)).count == 1)
      #expect(Set(specs.map(\.palette.markRing)).count == 1)
      #expect(specs.map(\.level) == Level.allCases)
      #expect(specs.allSatisfy { $0.variant == variant })
    }
  }

  @Test func hearthBlockScreen() {
    let palette = ShieldStyle.palette(.hearth)
    #expect(palette.blur == .lightMaterial)
    #expect(palette.surface?.rgb == Hearth.mist)
    #expect(palette.title.rgb?.hexString == "#1E4A41")
    #expect(palette.subtitle.rgb?.hexString == "#4A5A55")
    #expect(palette.button.rgb == Hearth.sage)
    #expect(palette.buttonLabel.rgb?.hexString == "#FFFFFF")
    // Build 8: appearance-dependent system label, not the fixed white token (blank on a light pill).
    #expect(palette.secondaryLabel == .system(.label))
    #expect(palette.secondaryLabel == ShieldStyle.secondaryButtonLabel)
    #expect(palette.markDisk == Hearth.sage)
    #expect(palette.markRing == Hearth.oat)
    // No red anywhere on the Hearth block screen.
    for paint in [palette.surface, palette.title, palette.subtitle, palette.button, palette.buttonLabel] {
      #expect(!ContrastMath.isInRedBand(try! #require(paint?.rgb)))
    }
    for appearance in [false, true] {
      #expect(!ContrastMath.isInRedBand(Self.systemLabel(isDark: appearance)))
    }
  }

  @Test func plainKeepsStepOneStylingWithTheHearthMark() {
    let palette = ShieldStyle.resolve(level: .commit, variant: .plain).palette
    #expect(palette.blur == .systemThickMaterial)
    #expect(palette.surface == nil)
    #expect(palette.title == .system(.label))
    #expect(palette.subtitle == .system(.secondaryLabel))
    #expect(palette.button == .system(.systemBlue))
    #expect(palette.buttonLabel == .system(.white))
    // The second button sits on the pill iOS draws: appearance-dependent system label, as Hearth (build 8; not system
    // blue, 1.5:1 on the grey pill, issue 11; not fixed white, blank on the light pill, build 7).
    #expect(palette.secondaryLabel == ShieldStyle.secondaryButtonLabel)
    #expect(palette.markDisk == Hearth.sage)
    #expect(palette.markRing == Hearth.oat)
    #expect(Self.ratio(palette.markRing, palette.markDisk) >= 3)
  }

  @Test func brandVariantsUseFixedShieldTokens() {
    for variant in [ShieldStyleVariant.hearth, .b, .c] {
      let direction = try! #require(variant.direction)
      let palette = ShieldStyle.palette(variant)
      #expect(palette.blur == (variant == .hearth ? .lightMaterial : .dark))
      let slots: [(ShieldPaint?, BrandToken)] = [
        (palette.surface, .shieldSurface), (palette.title, .shieldTitle), (palette.subtitle, .shieldSubtitle),
        (palette.button, .shieldButton), (palette.buttonLabel, .shieldButtonLabel),
      ] + (variant == .hearth ? [] : [(palette.secondaryLabel, .shieldSecondaryLabel)])
      for (paint, token) in slots {
        #expect(paint?.token == token)
        #expect(paint?.rgb == BrandPalette.shieldValue(token, direction: direction))
      }
      #expect(palette.markDisk == BrandPalette.shieldValue(.shieldMarkDisk, direction: direction))
      #expect(palette.markRing == BrandPalette.shieldValue(.shieldMarkRing, direction: direction))
      // Every text slot readable on what it sits on.
      let surface = try! #require(palette.surface?.rgb)
      for paint in [palette.title, palette.subtitle] {
        #expect(Self.ratio(try! #require(paint.rgb), surface) >= 4.5)
      }
      // The second button: Hearth follows the appearance on the pill iOS draws (build 8,
      // `secondaryLabelReadsOnThePillInEachAppearance`). B and C (debug comparison only) are left as they were,
      // declared against their surface.
      if variant != .hearth {
        #expect(Self.ratio(try! #require(palette.secondaryLabel.rgb), surface) >= 4.5)
      }
      #expect(Self.ratio(try! #require(palette.buttonLabel.rgb), try! #require(palette.button.rgb)) >= 4.5)
      #expect(Self.ratio(palette.markRing, palette.markDisk) >= 3)
    }
    // The Hearth tokens through the app resolver are the Hearth block screen.
    for token in BrandToken.allCases where token.group == .shield {
      #expect(BrandPalette.value(token, appearance: .dark) == BrandPalette.shieldValue(token, direction: .hearth))
    }
  }

  @Test func variantsDifferFromEachOther() {
    let palettes = ShieldStyleVariant.allCases.map(ShieldStyle.palette)
    for i in palettes.indices {
      for j in palettes.indices where i < j {
        #expect(palettes[i] != palettes[j])
      }
    }
  }
}
