import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Round 1 Step 5, slice 5.2 (Hearth app-wide, 06 Wireframes §2.1 / §2.2): which token paints which control, the
/// values each resolves to per trait (light, dark, both with Increase Contrast), the LevelBadge VoiceOver wording, X2's
/// fixed dark set, KindIcon sizes, and a source guard against the interim colours of build 2. The SwiftUI views
/// (`Theme.swift`, `Controls.swift`, `KindIcon`, `BrandMarkView`) need the Mac; these test the decisions behind them.
@MainActor
@Suite("Hearth theme (slice 5.2)")
struct HearthThemeTests {
  /// (isDark, Increase Contrast) → the four appearances, as `BrandColor` / `Color.brand` pick them from the traits.
  private static let traits: [(isDark: Bool, isIncreasedContrast: Bool)] = [
    (false, false), (true, false), (false, true), (true, true),
  ]

  private static func resolved(_ token: BrandToken, isDark: Bool, isIncreasedContrast: Bool) -> BrandRGB? {
    let appearance = BrandResolver.appearance(isDark: isDark, isIncreasedContrast: isIncreasedContrast)
    guard case .rgb(let rgb) = BrandResolver.resolve(token, appearance: appearance) else { return nil }
    return rgb
  }

  // MARK: Colours per trait (§2.2 table)

  @Test(
    "Colours resolve per trait: light · dark · light + IC · dark + IC (§2.2 Hearth table)",
    arguments: [
      (BrandToken.surfaceBase, [0xFBF6F0, 0x1E1916, 0xFBF6F0, 0x1E1916]),
      (.surfaceCard, [0xFFFFFF, 0x2B2521, 0xFFFFFF, 0x2B2521]),
      (.surfaceTint, [0xE3EEE9, 0x2E3B36, 0xE3EEE9, 0x2E3B36]),
      (.surfaceOnSurface, [0x2B2521, 0xFBF6F0, 0x2B2521, 0xFFFFFF]),
      (.surfaceOnSurfaceSecondary, [0x6E625A, 0xC9BDB2, 0x5A4F48, 0xDDD3CA]),
      (.brandPrimary, [0x2F6B5E, 0x8CC2B3, 0x24564B, 0xA6D4C7]),
      (.brandOnPrimary, [0xFFFFFF, 0x1E1916, 0xFFFFFF, 0x1E1916]),
      (.brandAccent, [0xA2442E, 0xE8907A, 0x8E3B27, 0xF0A893]),
      (.brandOnAccent, [0xFFFFFF, 0x1E1916, 0xFFFFFF, 0x1E1916]),
      (.levelLockdown, [0x2F6B5E, 0x8CC2B3, 0x24564B, 0xA6D4C7]),
    ] as [(BrandToken, [UInt32])])
  func perTrait(token: BrandToken, expected: [UInt32]) {
    for (index, trait) in Self.traits.enumerated() {
      #expect(
        Self.resolved(token, isDark: trait.isDark, isIncreasedContrast: trait.isIncreasedContrast)
          == BrandRGB(hex: expected[index]),
        "\(token.rawValue) dark=\(trait.isDark) IC=\(trait.isIncreasedContrast)")
    }
  }

  @Test("Every app paint token is a brand value (never a system colour) and never the fault red")
  func appTokensAreHearth() {
    for token in HearthPaint.appTokens {
      #expect(token.group != .shield && token.group != .status, "\(token.rawValue)")
      for trait in Self.traits {
        let rgb = Self.resolved(token, isDark: trait.isDark, isIncreasedContrast: trait.isIncreasedContrast)
        #expect(rgb != nil, "\(token.rawValue) should resolve to a Hearth value")
      }
    }
    // Ember is the only accent, and only for Get help; Sage is the primary button and the mark.
    #expect(HearthPaint.getHelpProminent.fill == .brandAccent)
    #expect(HearthPaint.getHelpLink == .brandAccent)
    #expect(HearthPaint.primaryButton.fill == .brandPrimary)
    #expect(HearthPaint.mark == .brandPrimary)
    #expect(!HearthPaint.appTokens.contains(.statusFault))
  }

  @Test(
    "Filled controls and text pairs reach 4.5:1 in all four appearances",
    arguments: [
      (HearthPaint.primaryButton.label, HearthPaint.primaryButton.fill),
      (HearthPaint.getHelpProminent.label, HearthPaint.getHelpProminent.fill),
      (HearthPaint.levelBadge.label, HearthPaint.levelBadge.fill),
      (HearthPaint.iconTile.label, HearthPaint.iconTile.fill),
      (HearthPaint.text, HearthPaint.ground),
      (HearthPaint.text, HearthPaint.card),
      (HearthPaint.secondaryText, HearthPaint.ground),
      (HearthPaint.secondaryText, HearthPaint.card),
      (HearthPaint.getHelpLink, HearthPaint.ground),
      (HearthPaint.getHelpLink, HearthPaint.card),
      (HearthPaint.mark, HearthPaint.ground),
    ] as [(BrandToken, BrandToken)])
  func contrast(foreground: BrandToken, background: BrandToken) throws {
    for trait in Self.traits {
      let fg = try #require(
        Self.resolved(foreground, isDark: trait.isDark, isIncreasedContrast: trait.isIncreasedContrast))
      let bg = try #require(
        Self.resolved(background, isDark: trait.isDark, isIncreasedContrast: trait.isIncreasedContrast))
      #expect(
        ContrastMath.ratio(fg, bg) >= 4.5,
        "\(foreground.rawValue) on \(background.rawValue) dark=\(trait.isDark) IC=\(trait.isIncreasedContrast)")
    }
  }

  @Test(
    "Error text (errorText) is at least 4.5:1 on the ground and on cards, in all four appearances",
    arguments: [BrandToken.surfaceBase, .surfaceCard])
  func errorTextContrast(background: BrandToken) throws {
    for trait in Self.traits {
      let fg = ErrorTextPalette.value(isDark: trait.isDark, isIncreasedContrast: trait.isIncreasedContrast)
      let bg = try #require(
        Self.resolved(background, isDark: trait.isDark, isIncreasedContrast: trait.isIncreasedContrast))
      #expect(
        ContrastMath.ratio(fg, bg) >= 4.5,
        "errorText on \(background.rawValue) dark=\(trait.isDark) IC=\(trait.isIncreasedContrast)")
    }
    // The plain system red #FF453A on Cocoa (4.44:1) is why dark mode has its own value.
    #expect(ContrastMath.ratio(BrandRGB(hex: 0xFF453A), BrandRGB(hex: 0x2B2521)) < 4.5)
    #expect(ErrorTextPalette.value(isDark: true, isIncreasedContrast: false) == BrandRGB(hex: 0xFF8A80))
  }

  @Test("Get help in dark: #1E1916 on #E8907A; in light: white on Ember #A2442E")
  func getHelpColours() {
    let pair = HearthPaint.getHelpProminent
    #expect(Self.resolved(pair.fill, isDark: true, isIncreasedContrast: false) == BrandRGB(hex: 0xE8907A))
    #expect(Self.resolved(pair.label, isDark: true, isIncreasedContrast: false) == BrandRGB(hex: 0x1E1916))
    #expect(Self.resolved(pair.fill, isDark: false, isIncreasedContrast: false) == Hearth.ember)
    #expect(Self.resolved(pair.label, isDark: false, isIncreasedContrast: false) == BrandRGB(hex: 0xFFFFFF))
  }

  // MARK: LevelBadge VoiceOver

  @Test("LevelBadge VoiceOver reads the level word and hides the glyph", arguments: Level.allCases)
  func levelBadgeVoiceOver(level: Level) {
    let label = LevelBadgeAccessibility.label(level)
    #expect(label == "Level \(ModuleText.levelName(level))")
    // Only the word: no dot characters and no count of dots.
    #expect(!label.contains("●") && !label.contains("○") && !label.contains("dot"))
    #expect(LevelBadgeAccessibility.glyphIsHiddenFromVoiceOver)
  }

  // MARK: Module page (M2) with Lockdown + lock period

  @Test("M2 with Lockdown + lock period: exactly one level glyph and one calendar label")
  func modulePageLockdownLocked() throws {
    let store = ModuleDetailStore(
      app: PreviewData.model(.protected), slot: .gambling, gamblingList: PreviewData.gamblingList())
    let header = try #require(store.headerBadge)
    let levelRow = try #require(store.levelRowBadge)
    #expect(header.level == .lockdown)
    #expect(store.lockEnd != nil)
    #expect(header.levelGlyphCount + levelRow.levelGlyphCount == 1)
    // The page draws the date once (M2-Locked: in the locked banner), always as the calendar line.
    #expect(store.lockLineCount == 1)
    #expect(ModuleBadgeContent.lockLineSymbol == "calendar")
  }

  // MARK: KindIcon, X2

  @Test("KindIcon: 40 pt on rows, 56 pt on the M2 header, Radius.m corners, Sage on Mist")
  func kindIcon() {
    #expect(KindIconSize.row.side == 40)
    #expect(KindIconSize.header.side == 56)
    for size in KindIconSize.allCases {
      #expect(size.cornerRadius == Radius.m)
      #expect(size.symbolPointSize * 2 == size.side)
    }
    #expect(HearthPaint.iconTile == HearthPair(fill: .surfaceTint, label: .brandPrimary))
  }

  @Test("X2 urge guide is always the dark set, Increase Contrast still honoured")
  func urgeGuideAlwaysDark() {
    #expect(UrgeGuideAppearance.isAlwaysDark)
    #expect(UrgeGuideAppearance.forcesDark(isGuide: true))
    #expect(!UrgeGuideAppearance.forcesDark(isGuide: false))
    // The cover always gets an explicit scheme: X2 dark on either phone setting, every other phase the phone's.
    #expect(UrgeGuideAppearance.isDark(isGuide: true, phoneIsDark: false))
    #expect(UrgeGuideAppearance.isDark(isGuide: true, phoneIsDark: true))
    #expect(!UrgeGuideAppearance.isDark(isGuide: false, phoneIsDark: false))
    #expect(UrgeGuideAppearance.isDark(isGuide: false, phoneIsDark: true))
    #expect(UrgeGuideAppearance.appearance(isIncreasedContrast: false) == .dark)
    #expect(UrgeGuideAppearance.appearance(isIncreasedContrast: true) == .darkHighContrast)
  }

  // MARK: Source guard

  /// App/Sources from the checkout.
  private static func appSources() throws -> [(name: String, text: String)] {
    let source = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
    let root = source.deletingLastPathComponent().deletingLastPathComponent().appending(path: "App/Sources")
    let enumerator = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
    var files: [(String, String)] = []
    for case let url as URL in enumerator where url.pathExtension == "swift" {
      files.append((url.lastPathComponent, try String(contentsOf: url, encoding: .utf8)))
    }
    return files
  }

  @Test("No interim or hard-coded colours left in App/Sources (pink, blue, orange, red, interim fills)")
  func noHardCodedColours() throws {
    let forbidden = [
      "primaryFill", ".pink", "Color.blue", ".tint(.blue)", "Color.orange", ".foregroundStyle(.orange)",
      ".tint(.red)", "Color.red", ".foregroundStyle(.red)", "Color.green", ".foregroundStyle(.green)",
      "Color.gray", "194 / 255, green: 24 / 255",
    ]
    // ShieldPreview's stand-in for a blocked app behind the blur is deliberately colourful (debug only);
    // BrandResolution / Theme map the status tokens to the system colours.
    let allowed: Set<String> = ["ShieldPreview.swift", "Theme.swift", "BrandResolution.swift"]
    let files = try Self.appSources()
    #expect(files.count > 50)
    for file in files where !allowed.contains(file.name) {
      for line in file.text.split(separator: "\n") where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
        for word in forbidden {
          #expect(!line.contains(word), "\(file.name): \(word)")
        }
      }
    }
  }

  @Test("No lock glyph as a level or lock-period marker in App/Sources")
  func noLockGlyph() throws {
    for file in try Self.appSources() {
      #expect(!file.text.contains("\"lock.fill\""), "\(file.name)")
      #expect(!file.text.contains("\"lock.circle"), "\(file.name)")
    }
  }
}
