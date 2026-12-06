import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Round 1 Step 5-prep, slice 2 (feedback #9): one level glyph per module, a lock period as a calendar line, no level
/// in the fault colour, and the 4 appearances picked from the two environment switches. The SwiftUI views
/// (`LevelGlyph`, `LevelBadge`, `LockPeriodLine`, `Theme.swift`) need the Mac; these test the decisions behind them.
@MainActor
@Suite("Level glyphs, lock line and theme resolution")
struct LevelGlyphBadgeTests {
  private static let end = Date(timeIntervalSince1970: 1_800_000_000)

  // MARK: Module row / M2

  @Test("M2, Lockdown + active lock period: exactly one level glyph and one calendar line")
  func detailLockdownLocked() {
    let page = ModuleBadgeContent.detailPage(level: .lockdown, isEnabled: true, activeLockEnd: Self.end)
    #expect(page.map(\.levelGlyphCount).reduce(0, +) == 1)
    #expect(page.map(\.calendarLineCount).reduce(0, +) == 1)
    // The glyph and the lock line are in the header; the Level row shows the word only.
    #expect(page[0].showsLevelGlyph && page[0].lockedUntil == Self.end)
    #expect(page[1].level == .lockdown && !page[1].showsLevelGlyph && page[1].lockedUntil == nil)
  }

  @Test("M2, every level without a lock period: one glyph, no calendar line", arguments: Level.allCases)
  func detailUnlocked(level: Level) {
    let page = ModuleBadgeContent.detailPage(level: level, isEnabled: true, activeLockEnd: nil)
    #expect(page.map(\.levelGlyphCount).reduce(0, +) == 1)
    #expect(page.map(\.calendarLineCount).reduce(0, +) == 0)
  }

  @Test("Module row, Lockdown + active lock period: one glyph and one calendar line")
  func rowLockdownLocked() {
    let row = ModuleBadgeContent.make(
      level: .lockdown, isEnabled: true, activeLockEnd: Self.end, place: .moduleRow)
    #expect(row.levelGlyphCount == 1)
    #expect(row.calendarLineCount == 1)
  }

  @Test("Module row, off: no glyph and no lock line")
  func rowOff() {
    let row = ModuleBadgeContent.make(
      level: .lockdown, isEnabled: false, activeLockEnd: Self.end, place: .moduleRow)
    #expect(row.level == nil)
    #expect(row.levelGlyphCount == 0)
    #expect(row.calendarLineCount == 0)
  }

  @Test("The lock line's symbol is the calendar, never a lock")
  func lockLineSymbol() {
    #expect(ModuleBadgeContent.lockLineSymbol == "calendar")
    #expect(!ModuleBadgeContent.lockLineSymbol.contains("lock"))
  }

  @Test("Home (protected preview): the locked Gambling row has one glyph and its lock as the calendar line")
  func homeRows() throws {
    let model = PreviewData.model(.protected)
    let rows = HomeStore(app: model).rows
    let gambling = try #require(rows.first { $0.id == .gambling })
    #expect(gambling.level == .lockdown)
    #expect(gambling.badge.levelGlyphCount == 1)
    #expect(gambling.badge.calendarLineCount == 1)
    // The lock is no longer repeated as detail text.
    #expect(gambling.detail == nil)
    for row in rows { #expect(row.badge.levelGlyphCount <= 1) }
  }

  @Test("M2 (protected preview, Gambling locked): header glyph + calendar line, Level row word only")
  func detailStore() throws {
    let store = ModuleDetailStore(
      app: PreviewData.model(.protected), slot: .gambling, gamblingList: PreviewData.gamblingList())
    let header = try #require(store.headerBadge)
    let levelRow = try #require(store.levelRowBadge)
    #expect(header.levelGlyphCount + levelRow.levelGlyphCount == 1)
    #expect(header.calendarLineCount + levelRow.calendarLineCount == 1)
    #expect(header.lockedUntil == store.lockEnd)
  }

  @Test("M2-Locked renders exactly one lock-date line (the locked banner), none under the header")
  func detailPageLockLineOnce() throws {
    let store = ModuleDetailStore(
      app: PreviewData.model(.protected), slot: .gambling, gamblingList: PreviewData.gamblingList())
    #expect(store.variant == .locked)
    #expect(store.lockLineCount == 1)
    #expect(store.headerLockLineEnd == nil)
    #expect(store.lockedBannerLineEnd == store.lockEnd)
    #expect(store.lockEnd != nil)
  }

  @Test("Lock line text reuses \"Locked until …\"; VoiceOver writes the month out")
  func lockLineText() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Zurich") ?? .gmt
    calendar.locale = Locale(identifier: "en_GB")
    let visible = ModuleBadgeContent.lockedUntilText(Self.end, calendar)
    let spoken = ModuleBadgeContent.lockedUntilSpoken(Self.end, calendar)
    #expect(visible.hasPrefix("Locked until "))
    #expect(spoken.hasPrefix("Locked until "))
    #expect(visible == "Locked until \(Fmt.day(Self.end, calendar))")
    #expect(spoken == "Locked until \(Fmt.dayLong(Self.end, calendar))")
    #expect(Fmt.dayLong(Self.end, calendar) != Fmt.day(Self.end, calendar))
  }

  // MARK: Colours

  @Test("Interim accent tokens are the system accent in every appearance, so Color.brand and BrandColor agree")
  func accentIsUniformSystemColour() {
    for token in [BrandToken.brandPrimary, .brandAccent, .shieldButton, .shieldSecondaryLabel] {
      #expect(BrandResolver.uniformSystemColor(token) == .accent, "\(token)")
      for appearance in BrandAppearance.allCases {
        #expect(BrandResolver.resolve(token, appearance: appearance) == .system(.accent))
      }
    }
    #expect(BrandResolver.uniformSystemColor(.statusFault) == .red)
    // Brand values (the level ramp, any token under a direction) keep the per-appearance path.
    for level in Level.allCases {
      #expect(BrandResolver.uniformSystemColor(.level(level)) == nil)
    }
    for direction in BrandDirection.allCases {
      #expect(BrandResolver.uniformSystemColor(.brandAccent, direction: direction) == nil)
    }
  }

  private static let directions: [BrandDirection?] = [nil] + BrandDirection.allCases.map { $0 }

  @Test("No level ever resolves to the fault colour (any direction, any appearance)", arguments: Level.allCases)
  func levelNeverFault(level: Level) {
    for direction in Self.directions {
      for appearance in BrandAppearance.allCases {
        let resolved = BrandResolver.resolve(
          BrandToken.level(level), direction: direction, appearance: appearance)
        #expect(resolved != .system(.red))
        #expect(resolved != BrandResolver.resolve(.statusFault, direction: direction, appearance: appearance))
        if case .rgb(let rgb) = resolved {
          #expect(!ContrastMath.isInRedBand(rgb), "\(level) \(String(describing: direction)) \(appearance)")
        } else {
          Issue.record("level \(level) should be a brand value, not a system colour")
        }
      }
    }
  }

  @Test("Interim (no direction): the level ramp is the §2.2 interim teal")
  func interimLevelRamp() {
    for appearance in BrandAppearance.allCases {
      for token in BrandToken.levelSteps + [.levelTrack] {
        let interim = BrandPalette.interim(token, appearance: appearance)
        #expect(interim != nil)
        #expect(BrandResolver.resolve(token, appearance: appearance) == interim.map(BrandResolution.rgb))
      }
    }
  }

  @Test("Interim: brand and surface tokens stay system colours (no direction applied app-wide)")
  func interimNoDirection() {
    for appearance in BrandAppearance.allCases {
      for token in BrandToken.allCases where token.group == .brand || token.group == .surface {
        guard case .system = BrandResolver.resolve(token, appearance: appearance) else {
          Issue.record("\(token.rawValue) resolved to a brand value before D11")
          continue
        }
      }
    }
  }

  @Test("Status tokens are system colours; only status.fault is red")
  func statusColours() {
    for direction in Self.directions {
      for appearance in BrandAppearance.allCases {
        for token in BrandToken.allCases where token.group == .status {
          let resolved = BrandResolver.resolve(token, direction: direction, appearance: appearance)
          #expect((resolved == .system(.red)) == (token == .statusFault))
        }
      }
    }
  }

  @Test("Red only for faults: ProtectionDot (.notProtected) and StatusBanner (.error)")
  func faultToneOnlyForFaults() {
    let protection: [ProtectionStatus] = [
      .protected, .notProtected, .needsRepick, .noTargets, .off, .changePending, .needsAccess,
    ]
    for status in protection {
      #expect((StatusTone(status) == .fault) == (status == .notProtected), "\(status)")
    }
    for kind in StatusBannerKind.allCases {
      #expect((kind.tone == .fault) == (kind == .error), "\(kind)")
    }
    // Info is neutral: it no longer borrows a level colour.
    #expect(StatusBannerKind.info.tone == .neutral)
    #expect(BrandResolver.statusColor(StatusTone.fault.token) == .red)
    for tone in StatusTone.allCases where tone != .fault {
      #expect(BrandResolver.statusColor(tone.token) != .red)
    }
  }

  // MARK: Appearance, spacing, radii

  @Test(
    "Appearance from colour scheme + contrast picks all four",
    arguments: [
      (false, false, BrandAppearance.light), (true, false, .dark),
      (false, true, .lightHighContrast), (true, true, .darkHighContrast),
    ])
  func appearance(isDark: Bool, isIncreasedContrast: Bool, expected: BrandAppearance) {
    #expect(BrandResolver.appearance(isDark: isDark, isIncreasedContrast: isIncreasedContrast) == expected)
  }

  @Test("Spacing 4/8/12/16/24/32 and radii 8/12/20 (§2.2)")
  func scales() {
    #expect(Spacing.scale == [4, 8, 12, 16, 24, 32])
    #expect([Radius.s, Radius.m, Radius.l] == [8, 12, 20])
  }

  @Test("The three glyph specs differ by shape (greyscale-safe)")
  func glyphSpecsDiffer() {
    let specs = Level.allCases.map(LevelGlyphSpec.spec(for:))
    #expect(Set(specs.map(\.filledArcFraction)).count == 3)
    #expect(specs.filter(\.fillsCentre).map(\.level) == [.lockdown])
  }
}
