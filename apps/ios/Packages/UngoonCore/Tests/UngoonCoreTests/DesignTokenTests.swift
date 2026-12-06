import Foundation
import Testing

@testable import UngoonCore

/// 06 Wireframes §2.2 + §10, PRD NFR-8 / NFR-14, 03 Tech Architecture AR-13 (Step 5 prep): tokens, contrast, level
/// glyphs and the block-screen style.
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
  }

  // MARK: - Every token has a value

  @Test func everyTokenHasAValueInEveryDirectionAndAppearance() {
    #expect(BrandToken.allCases.count == 24)
    for direction in BrandDirection.allCases {
      for appearance in BrandAppearance.allCases {
        for token in BrandToken.allCases {
          let value = BrandPalette.value(token, direction: direction, appearance: appearance)
          #expect((0...1).contains(value.red) && (0...1).contains(value.green) && (0...1).contains(value.blue))
        }
      }
    }
    // Every group of §2.2 is present, four tokens each, eight for the shield.
    let groups = Dictionary(grouping: BrandToken.allCases, by: \.group).mapValues(\.count)
    #expect(groups == [.brand: 4, .surface: 4, .level: 4, .status: 4, .shield: 8])
    // Raw values are the spec names.
    #expect(BrandToken(rawValue: "surface.onSurfaceSecondary") == .surfaceOnSurfaceSecondary)
    #expect(BrandToken(rawValue: "shield.markRing") == .shieldMarkRing)
  }

  @Test func shieldTokensAreFixedAcrossAppearances() {
    for direction in BrandDirection.allCases {
      for token in BrandToken.allCases where token.group == .shield {
        let values = Set(
          BrandAppearance.allCases.map {
            BrandPalette.value(token, direction: direction, appearance: $0)
          })
        #expect(values.count == 1, "\(direction) \(token.rawValue)")
      }
    }
  }

  @Test func candidateBaseColoursAreVerbatim() {
    func light(_ token: BrandToken, _ direction: BrandDirection) -> String {
      BrandPalette.value(token, direction: direction, appearance: .light).hexString
    }
    #expect(light(.brandPrimary, .a) == "#1F4E4A")
    #expect(light(.brandPrimary, .b) == "#3B2A8C")
    #expect(light(.brandPrimary, .c) == "#FFD43B")
    #expect(light(.brandAccent, .a) == "#C2522D")
    #expect(light(.brandAccent, .b) == "#FFB547")
    #expect(light(.brandAccent, .c) == "#E4572E")
    #expect(light(.surfaceBase, .a) == "#F6F1E7")
    #expect(light(.surfaceBase, .c) == "#F7F3EA")
    #expect(BrandPalette.value(.surfaceBase, direction: .b, appearance: .dark).hexString == "#14102B")
    // C's coral takes ink text only.
    #expect(light(.brandOnAccent, .c) == "#1B1B1B")
  }

  @Test func candidateBlockScreensAreVerbatim() {
    func shield(_ token: BrandToken, _ direction: BrandDirection) -> String {
      BrandPalette.value(token, direction: direction, appearance: .light).hexString
    }
    let expected: [BrandDirection: [BrandToken: String]] = [
      .a: [
        .shieldSurface: "#12302F", .shieldTitle: "#F6F1E7", .shieldSubtitle: "#C9D9D4", .shieldButton: "#F6F1E7",
        .shieldButtonLabel: "#12302F", .shieldSecondaryLabel: "#F2B8A0", .shieldMarkDisk: "#143C44",
        .shieldMarkRing: "#EBF0EF",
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
      for (token, hex) in tokens {
        #expect(shield(token, direction) == hex, "\(direction) \(token.rawValue)")
      }
    }
  }

  // MARK: - Declared pairs (NFR-8)

  @Test func declaredPairsPassInEveryDirectionAndAppearance() {
    #expect(BrandPalette.declaredPairs.count == 5)
    for direction in BrandDirection.allCases {
      for appearance in BrandAppearance.allCases {
        for pair in BrandPalette.declaredPairs {
          let foreground = BrandPalette.value(pair.foreground, direction: direction, appearance: appearance)
          let background = BrandPalette.value(pair.background, direction: direction, appearance: appearance)
          let value = Self.ratio(foreground, background)
          #expect(
            value >= pair.requirement.minimumRatio,
            "\(direction) \(appearance) \(pair.foreground.rawValue) on \(pair.background.rawValue) = \(value)")
        }
      }
    }
  }

  @Test func shieldPairsPass() {
    for direction in BrandDirection.allCases {
      for pair in BrandPalette.shieldPairs {
        let foreground = BrandPalette.value(pair.foreground, direction: direction, appearance: .dark)
        let background = BrandPalette.value(pair.background, direction: direction, appearance: .dark)
        let value = Self.ratio(foreground, background)
        #expect(
          value >= pair.requirement.minimumRatio,
          "\(direction) \(pair.foreground.rawValue) on \(pair.background.rawValue) = \(value)")
        // Text on a shield is always held to 4.5, the mark to 3.
        if pair.foreground == .shieldMarkRing {
          #expect(value >= 3)
        } else {
          #expect(value >= 4.5)
        }
      }
    }
  }

  @Test func requirementMinimums() {
    #expect(BrandContrastRequirement.text.minimumRatio == 4.5)
    #expect(BrandContrastRequirement.largeOrBoldText.minimumRatio == 3)
    #expect(BrandContrastRequirement.graphic.minimumRatio == 3)
  }

  // MARK: - Level ramp

  @Test func levelStepsAreGraphicsOnCardsAndGroupedBackground() {
    for direction in BrandDirection.allCases {
      for appearance in BrandAppearance.allCases {
        let card = BrandPalette.value(.surfaceCard, direction: direction, appearance: appearance)
        let grouped = SystemColorReference.groupedBackground(appearance)
        for token in BrandToken.levelSteps {
          let value = BrandPalette.value(token, direction: direction, appearance: appearance)
          #expect(Self.ratio(value, card) >= 3, "\(direction) \(appearance) \(token.rawValue) on card")
          #expect(Self.ratio(value, grouped) >= 3, "\(direction) \(appearance) \(token.rawValue) on grouped")
        }
      }
    }
  }

  @Test func interimRampIsGraphicOnEverySystemSurface() {
    for appearance in BrandAppearance.allCases {
      var surfaces = SystemColorReference.groupedSurfaces(appearance)
      surfaces.append(SystemColorReference.groupedBackground(appearance))
      for token in BrandToken.levelSteps {
        let value = try! #require(BrandPalette.interim(token, appearance: appearance))
        for surface in surfaces {
          #expect(
            Self.ratio(value, surface) >= 3,
            "interim \(appearance) \(token.rawValue) on \(surface.hexString) = \(Self.ratio(value, surface))")
        }
      }
    }
  }

  @Test func interimHoldsOnlyLevelAndStatusTokens() {
    for appearance in BrandAppearance.allCases {
      for token in BrandToken.allCases {
        let value = BrandPalette.interim(token, appearance: appearance)
        let expected = token.group == .level || token.group == .status
        #expect((value != nil) == expected, "\(token.rawValue)")
      }
    }
    #expect(Set(BrandPalette.interimTokens) == Set(BrandToken.allCases.filter { [.level, .status].contains($0.group) }))
  }

  @Test func interimRampMatchesTheSpec() {
    func hex(_ token: BrandToken, _ appearance: BrandAppearance) -> String? {
      BrandPalette.interim(token, appearance: appearance)?.hexString
    }
    // §2.2 dark values verbatim; light Commit and Lockdown verbatim.
    #expect(hex(.levelNudge, .dark) == "#5E9A93")
    #expect(hex(.levelCommit, .dark) == "#8CC7BF")
    #expect(hex(.levelLockdown, .dark) == "#B9E3DD")
    #expect(hex(.levelCommit, .light) == "#2F6F68")
    #expect(hex(.levelLockdown, .light) == "#143C44")
    // Light Nudge darkened from §2.2's #5E9A93, which is below 3:1 on #F2F2F7.
    #expect(Self.ratio(Self.rgb(0x5E9A93), SystemColorReference.groupedBackground(.light)) < 3)
    #expect(hex(.levelNudge, .light) == "#55908A")
  }

  /// The ramps in one appearance: every direction plus the interim.
  private static func ramps(_ appearance: BrandAppearance) -> [(String, [BrandRGB])] {
    var result = BrandDirection.allCases.map { direction in
      (
        "\(direction)",
        BrandToken.levelSteps.map { BrandPalette.value($0, direction: direction, appearance: appearance) }
      )
    }
    result.append(("interim", BrandToken.levelSteps.compactMap { BrandPalette.interim($0, appearance: appearance) }))
    return result
  }

  @Test func neighbouringLevelStepsDifferInGreyscale() {
    for appearance in BrandAppearance.allCases {
      for (name, ramp) in Self.ramps(appearance) {
        #expect(ramp.count == 3)
        let lightness = ramp.map(ContrastMath.greyscaleLightness)
        for index in 0..<(lightness.count - 1) {
          let gap = abs(lightness[index] - lightness[index + 1])
          #expect(
            gap >= ContrastMath.minimumNeighbourLightnessGap,
            "\(name) \(appearance) step \(index)→\(index + 1) gap \(gap)")
        }
        // Light → strong: more contrast against the background with every step.
        if appearance.isDark {
          #expect(lightness[0] < lightness[1] && lightness[1] < lightness[2], "\(name) \(appearance)")
        } else {
          #expect(lightness[0] > lightness[1] && lightness[1] > lightness[2], "\(name) \(appearance)")
        }
      }
    }
  }

  @Test func onlyStatusFaultIsRed() {
    for appearance in BrandAppearance.allCases {
      for (name, ramp) in Self.ramps(appearance) {
        for value in ramp {
          #expect(!ContrastMath.isInRedBand(value), "\(name) \(appearance) \(value.hexString)")
        }
      }
      for direction in BrandDirection.allCases {
        let track = BrandPalette.value(.levelTrack, direction: direction, appearance: appearance)
        #expect(!ContrastMath.isInRedBand(track))
        let fault = BrandPalette.value(.statusFault, direction: direction, appearance: appearance)
        #expect(ContrastMath.isInRedBand(fault), "\(direction) \(appearance) fault \(fault.hexString)")
        for token in [BrandToken.statusOk, .statusWarn, .statusNeutral] {
          let value = BrandPalette.value(token, direction: direction, appearance: appearance)
          #expect(!ContrastMath.isInRedBand(value), "\(token.rawValue) \(appearance)")
        }
      }
      let interimFault = try! #require(BrandPalette.interim(.statusFault, appearance: appearance))
      #expect(ContrastMath.isInRedBand(interimFault))
    }
  }

  @Test func levelTokenMapping() {
    #expect(BrandToken.level(.nudge) == .levelNudge)
    #expect(BrandToken.level(.commit) == .levelCommit)
    #expect(BrandToken.level(.lockdown) == .levelLockdown)
    #expect(BrandToken.levelSteps == Level.allCases.map(BrandToken.level))
  }

  // MARK: - Level glyphs

  @Test func glyphSpecsFollowTheRingFamily() {
    let nudge = LevelGlyphSpec.spec(for: .nudge)
    let commit = LevelGlyphSpec.spec(for: .commit)
    let lockdown = LevelGlyphSpec.spec(for: .lockdown)
    #expect(Self.approx(nudge.filledArcFraction, 1.0 / 3.0, tolerance: 1e-12))
    #expect(Self.approx(commit.filledArcFraction, 2.0 / 3.0, tolerance: 1e-12))
    #expect(lockdown.filledArcFraction == 1)
    #expect(!nudge.fillsCentre && !commit.fillsCentre && lockdown.fillsCentre)
    #expect(nudge.centreDiameterRatio == 0 && commit.centreDiameterRatio == 0)
    #expect(lockdown.isClosedRing && !nudge.isClosedRing && !commit.isClosedRing)
    // Pairwise different.
    let all = Level.allCases.map(LevelGlyphSpec.spec(for:))
    #expect(Set(all.map(\.filledArcFraction)).count == 3)
    #expect(all[0] != all[1] && all[1] != all[2] && all[0] != all[2])
    // Each spec belongs to its level.
    #expect(all.map(\.level) == Level.allCases)
    // Angles: start at 12 o'clock, clockwise.
    #expect(LevelGlyphSpec.startAngleDegrees == -90)
    #expect(Self.approx(nudge.endAngleDegrees, 30, tolerance: 1e-9))
    #expect(Self.approx(commit.endAngleDegrees, 150, tolerance: 1e-9))
    #expect(Self.approx(lockdown.endAngleDegrees, 270, tolerance: 1e-9))
  }

  @Test func glyphGeometryFitsTheFrame() {
    let stroke = LevelGlyphSpec.strokeRatio
    #expect(stroke > 0 && stroke < 0.25)
    #expect(Self.approx(LevelGlyphSpec.ringRadiusRatio + stroke / 2, 0.5, tolerance: 1e-12))
    #expect(LevelGlyphSpec.opticalCentreX == 0.5 && LevelGlyphSpec.opticalCentreY == 0.5)
    // The Lockdown centre disk sits inside the ring with a clear gap.
    let lockdown = LevelGlyphSpec.spec(for: .lockdown)
    let innerEdge = LevelGlyphSpec.ringRadiusRatio - stroke / 2
    #expect(lockdown.centreDiameterRatio > 0)
    #expect(lockdown.centreDiameterRatio / 2 < innerEdge)
    #expect(LevelGlyphSpec.trackOpacity > 0 && LevelGlyphSpec.trackOpacity < 1)
  }

  // MARK: - Block-screen style

  @Test func variantParsesOnlyExactUppercaseLetters() {
    #expect(ShieldStyleVariant(appGroupValue: "A") == .a)
    #expect(ShieldStyleVariant(appGroupValue: "B") == .b)
    #expect(ShieldStyleVariant(appGroupValue: "C") == .c)
    for value in [nil, "", "a", "b", "c", "D", "off", "Off", " A", "A ", "AB"] as [String?] {
      #expect(ShieldStyleVariant(appGroupValue: value) == .off, "\(String(describing: value))")
    }
    for variant in ShieldStyleVariant.allCases {
      #expect(ShieldStyleVariant(appGroupValue: variant.appGroupValue) == variant)
    }
    #expect(ShieldStyleVariant.off.appGroupValue == nil)
    #expect(ShieldStyleVariant.off.direction == nil)
    #expect(ShieldStyleVariant.b.direction == .b)
  }

  @Test func debugKeyIsStable() {
    #expect(ShieldAppGroupKeys.debugShieldStyleVariant == "debug.shieldStyleVariant")
  }

  @Test func variantStoreWritesExactStringAndOffRemovesTheKey() throws {
    let suite = "ungoon.tests.shieldStyle.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let key = ShieldAppGroupKeys.debugShieldStyleVariant
    for (variant, expected) in [(ShieldStyleVariant.a, "A"), (.b, "B"), (.c, "C")] {
      variant.store(in: defaults)
      #expect(defaults.string(forKey: key) == expected)
      #expect(ShieldStyleVariant.stored(in: defaults) == variant)
    }
    ShieldStyleVariant.off.store(in: defaults)
    #expect(defaults.object(forKey: key) == nil)
    #expect(ShieldStyleVariant.stored(in: defaults) == .off)
    // Unknown or wrong-typed values read back as Off.
    defaults.set("Z", forKey: key)
    #expect(ShieldStyleVariant.stored(in: defaults) == .off)
    defaults.set(2, forKey: key)
    #expect(ShieldStyleVariant.stored(in: defaults) == .off)
  }

  @Test func sameSurfaceForEveryLevel() {
    for variant in ShieldStyleVariant.allCases {
      let specs = Level.allCases.map { ShieldStyle.resolve(level: $0, variant: variant) }
      #expect(Set(specs.map(\.palette.surface)).count == 1, "\(variant)")
      #expect(specs.allSatisfy { $0.palette == specs[0].palette }, "\(variant)")
      #expect(specs.map(\.level) == Level.allCases)
      #expect(specs.map(\.glyph) == Level.allCases.map(LevelGlyphSpec.spec(for:)))
      #expect(specs.allSatisfy { $0.variant == variant })
    }
  }

  @Test func offKeepsStepOneStyling() {
    let palette = ShieldStyle.resolve(level: .commit, variant: .off).palette
    #expect(palette.blur == .systemThickMaterial)
    #expect(palette.surface == nil)
    #expect(palette.title == .system(.label))
    #expect(palette.subtitle == .system(.secondaryLabel))
    #expect(palette.button == .system(.systemBlue))
    #expect(palette.buttonLabel == .system(.white))
    #expect(palette.secondaryLabel == .system(.systemBlue))
    #expect(palette.markDisk.hexString == "#143C44")
    #expect(palette.markRing.hexString == "#EBF0EF")
    #expect(Self.ratio(palette.markRing, palette.markDisk) >= 3)
  }

  @Test func brandVariantsUseFixedShieldTokens() {
    for variant in [ShieldStyleVariant.a, .b, .c] {
      let direction = try! #require(variant.direction)
      let palette = ShieldStyle.palette(variant)
      #expect(palette.blur == .dark)
      let slots: [(ShieldPaint?, BrandToken)] = [
        (palette.surface, .shieldSurface), (palette.title, .shieldTitle), (palette.subtitle, .shieldSubtitle),
        (palette.button, .shieldButton), (palette.buttonLabel, .shieldButtonLabel),
        (palette.secondaryLabel, .shieldSecondaryLabel),
      ]
      for (paint, token) in slots {
        #expect(paint?.token == token)
        #expect(paint?.rgb == BrandPalette.value(token, direction: direction, appearance: .light))
      }
      #expect(palette.markDisk == BrandPalette.value(.shieldMarkDisk, direction: direction, appearance: .light))
      #expect(palette.markRing == BrandPalette.value(.shieldMarkRing, direction: direction, appearance: .light))
      // Every text slot readable on what it sits on.
      let surface = try! #require(palette.surface?.rgb)
      for paint in [palette.title, palette.subtitle, palette.secondaryLabel] {
        #expect(Self.ratio(try! #require(paint.rgb), surface) >= 4.5)
      }
      #expect(Self.ratio(try! #require(palette.buttonLabel.rgb), try! #require(palette.button.rgb)) >= 4.5)
      #expect(Self.ratio(palette.markRing, palette.markDisk) >= 3)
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
