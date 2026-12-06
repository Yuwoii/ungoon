import Foundation
import UngoonCore

/// Which level and lock markers a place shows (feedback #9, 06 Wireframes §2 "Level badges"): one level-dot glyph per
/// module, never a lock glyph; a lock period is a calendar line ("Locked until 3 Mar") in secondary style. SwiftUI-free
/// so AppTests can check the rule on Linux; the views only draw what this says.
nonisolated struct ModuleBadgeContent: Sendable, Equatable {
  enum Place: Sendable, CaseIterable {
    /// M1 ModuleRow: badge next to the name, the lock line under it.
    case moduleRow
    /// M2 header: the one LevelBadge of the page, plus the lock line.
    case detailHeader
    /// M2 Settings "Level" row: the level word only (the header already carries the glyph).
    case detailLevelRow
  }

  /// The level shown (word, and glyph when `showsLevelGlyph`); nil when the place shows none (a module that is off
  /// on M1).
  let level: Level?
  let showsLevelGlyph: Bool
  /// End of the active lock period, shown as the calendar line; nil for none.
  let lockedUntil: Date?

  var levelGlyphCount: Int { level != nil && showsLevelGlyph ? 1 : 0 }
  var calendarLineCount: Int { lockedUntil == nil ? 0 : 1 }

  /// `activeLockEnd`: the end of a lock period that is active now (nil when there is none or it has ended).
  /// `awaitsAccess`: the module is saved but off because Screen Time access was never approved (M1-NeedsAccess); its
  /// row still shows the level it was set up with (wireframes M1-NeedsAccess: "Gambling LOCKDOWN – needs access").
  static func make(
    level: Level, isEnabled: Bool, activeLockEnd: Date?, place: Place, awaitsAccess: Bool = false
  ) -> ModuleBadgeContent {
    switch place {
    case .moduleRow:
      // A lock period belongs to Lockdown (LV-12); the row shows it only while the module is on.
      let lock = isEnabled && level == .lockdown ? activeLockEnd : nil
      let showsLevel = isEnabled || awaitsAccess
      return ModuleBadgeContent(
        level: showsLevel ? level : nil, showsLevelGlyph: showsLevel, lockedUntil: lock)
    case .detailHeader:
      return ModuleBadgeContent(
        level: level, showsLevelGlyph: true, lockedUntil: isEnabled ? activeLockEnd : nil)
    case .detailLevelRow:
      return ModuleBadgeContent(level: level, showsLevelGlyph: false, lockedUntil: nil)
    }
  }

  /// Everything M2 shows about the level, header first.
  static func detailPage(level: Level, isEnabled: Bool, activeLockEnd: Date?)
    -> [ModuleBadgeContent]
  {
    [Place.detailHeader, .detailLevelRow].map {
      make(level: level, isEnabled: isEnabled, activeLockEnd: activeLockEnd, place: $0)
    }
  }
}

// MARK: Lock line text (one wording everywhere; main actor like `Fmt`)

extension ModuleBadgeContent {
  /// Visible: "Locked until 3 Mar 2027" (the existing "Locked until %@" string, `Fmt.day`).
  @MainActor static func lockedUntilText(_ end: Date, _ calendar: Calendar) -> String {
    String(localized: "Locked until \(Fmt.day(end, calendar))")
  }

  /// VoiceOver: "Locked until 3 March 2027" (month written out, so it is never read as an abbreviation).
  @MainActor static func lockedUntilSpoken(_ end: Date, _ calendar: Calendar) -> String {
    String(localized: "Locked until \(Fmt.dayLong(end, calendar))")
  }

  /// Visible, with the time (M6, M7): "Locked until 3 Mar 2027, 14:00".
  @MainActor static func lockedUntilTimeText(_ end: Date, _ calendar: Calendar) -> String {
    String(localized: "Locked until \(Fmt.dayTime(end, calendar))")
  }

  /// VoiceOver, with the time: "Locked until 3 March 2027 at 14:00".
  @MainActor static func lockedUntilTimeSpoken(_ end: Date, _ calendar: Calendar) -> String {
    String(localized: "Locked until \(Fmt.dayLongTime(end, calendar))")
  }

  /// The SF Symbol of the lock line. Never `lock.fill` (feedback #9: a lock next to the level glyph read as a second,
  /// red-vs-grey level marker).
  static let lockLineSymbol = "calendar"
}
