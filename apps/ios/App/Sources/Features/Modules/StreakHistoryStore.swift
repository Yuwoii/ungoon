import Foundation
import Observation
import UngoonCore

/// M10 · Streak history (R2-5; 05 User Flows M10, 06 Wireframes M10; PRD ST-1, ST-2, ST-5, ST-6, UR-6).
///
/// The 90 days before today per module (clean / assisted / broken / off), the user's own counts over 7 and 30 days
/// and their own Commit reasons. Everything comes from the phone's closed days (`AppModel.streakDays`, written by the
/// one day-close hook) and the private journal: nothing here is ever sent (brief D7, PR-2). Device-only screen, so
/// there is no loading state (wireframes §2.1).
@Observable
final class StreakHistoryStore {
  enum Variant: String {
    /// No closed day for this module yet ("Your first day counts from midnight tonight").
    case empty = "M10-Empty"
    case loaded = "M10-Loaded"
  }

  /// One row of "Your reasons" (on the device only).
  struct ReasonRow: Identifiable, Equatable {
    let id: Int
    /// "2 Dec 2026, 21:14".
    let when: String
    /// The same for VoiceOver ("2 December 2026 at 21:14").
    let whenSpoken: String
    /// The user's words in the language's quotation marks.
    let quoted: String
    /// LV-6: the reason opened a 5-min extension.
    let isExtension: Bool
  }

  let app: AppModel
  /// The module picker's selection. Falls back to the first module when the selected one is gone.
  var selectedSlot: ModuleSlot

  init(app: AppModel, slot: ModuleSlot) {
    self.app = app
    selectedSlot = slot
  }

  // MARK: Picker

  /// The modules on this phone, in Home's slot order.
  var slots: [ModuleSlot] { app.moduleList.map(\.id) }

  /// The module shown: the selection, or the first module when it was deleted meanwhile.
  var slot: ModuleSlot {
    if app.modules[selectedSlot] != nil { return selectedSlot }
    return slots.first ?? selectedSlot
  }

  /// The picker shows only with two or more modules.
  var showsPicker: Bool { slots.count > 1 }

  /// On this phone only (MO-4: a Custom label may show here).
  func name(for slot: ModuleSlot) -> String {
    app.modules[slot].map(ModuleText.name) ?? ModuleText.partnerFacingName(slot)
  }

  var name: String { name(for: slot) }

  // MARK: History

  var history: StreakHistory { app.streakHistory(for: slot) }

  var variant: Variant { history.isEmpty ? .empty : .loaded }

  /// "Now 3 d · best 21 d" (the same numbers as Home and M2).
  var summaryLine: String {
    let summary = history.summary
    return String(localized: "Now \(String(summary.current)) d · best \(String(summary.best)) d")
  }

  /// VoiceOver: "Current streak 3 days, best 21 days".
  var summarySpoken: String {
    let summary = history.summary
    return
      "\(String(localized: "Current streak \(summary.current) days")), \(String(localized: "best \(summary.best) days"))"
  }

  // MARK: Counts (UR-6)

  var counts7: HistoryCounts { app.historyCounts(for: slot, lastDays: 7) }
  var counts30: HistoryCounts { app.historyCounts(for: slot, lastDays: 30) }

  /// "Extensions 2 · Requests 1 · Approved 1 · Denied 0".
  static func countsLine(_ counts: HistoryCounts) -> String {
    String(
      localized: """
        Extensions \(String(counts.extensions)) · Requests \(String(counts.requests)) · \
        Approved \(String(counts.approvals)) · Denied \(String(counts.denials))
        """)
  }

  // MARK: Reasons (LV-5, on the device only)

  var reasons: [ReasonRow] {
    let calendar = app.calendar
    return app.historyReasons(for: slot).enumerated().map { index, record in
      ReasonRow(
        id: index, when: Fmt.dayTime(record.at, calendar),
        whenSpoken: Fmt.dayLongTime(record.at, calendar), quoted: Fmt.quoted(record.text),
        isExtension: record.isExtension)
    }
  }

  /// The "Your reasons" header: says the reasons never leave the phone.
  var reasonsHeader: String { String(localized: "Your reasons (never sent to \(AppBrand.name))") }

  // MARK: Words (never colour only)

  /// The legend word for a state.
  static func word(_ state: HistoryDayState) -> String {
    switch state {
    case .clean: String(localized: "clean")
    case .assisted: String(localized: "assisted")
    case .broken: String(localized: "broken")
    case .off: String(localized: "off")
    case .noRecord: String(localized: "no record")
    }
  }

  /// The SF Symbol for a state (shape differs per state, so colour is never the only cue).
  static func symbol(_ state: HistoryDayState) -> String {
    switch state {
    case .clean: "square.fill"
    case .assisted: "square.lefthalf.filled"
    case .broken: "xmark"
    case .off: "circle.fill"
    case .noRecord: "square.dashed"
    }
  }

  /// The legend's order (wireframes M10: ■ clean ◩ assisted ✕ broken · off).
  static let legend: [HistoryDayState] = [.clean, .assisted, .broken, .off]

  /// The legend for the grid shown: the fixed states, plus "no record" whenever a drawn cell has none (a gap, or
  /// the days of the first week before the first record), so no symbol on the grid goes unexplained.
  var legendStates: [HistoryDayState] {
    history.shownDays.contains { $0.state == .noRecord } ? Self.legend + [.noRecord] : Self.legend
  }

  /// VoiceOver for one day: "1 December 2026, clean", "30 November 2026, broken, Protection was off",
  /// "29 November 2026, assisted, 1 approved unlock".
  func dayLabel(_ day: HistoryDay) -> String {
    var parts = [dayText(day.day), Self.word(day.state)]
    if day.protectionWasOff { parts.append(String(localized: "Protection was off")) }
    if day.approvedUnlocks > 0 {
      parts.append(String(localized: "\(day.approvedUnlocks) approved unlocks"))
    }
    if day.extensions > 0 { parts.append(String(localized: "\(day.extensions) extensions")) }
    return parts.joined(separator: ", ")
  }

  /// VoiceOver for one calendar row: "Week of 30 November 2026: 3 clean, 1 broken". Zero counts are left out.
  func weekLabel(_ week: HistoryWeek) -> String {
    let tally = week.tally
    var parts: [String] = []
    if tally.clean > 0 { parts.append(String(localized: "\(tally.clean) clean")) }
    if tally.assisted > 0 { parts.append(String(localized: "\(tally.assisted) assisted")) }
    if tally.broken > 0 { parts.append(String(localized: "\(tally.broken) broken")) }
    if tally.off > 0 { parts.append(String(localized: "\(tally.off) off")) }
    if tally.noRecord > 0 { parts.append(String(localized: "\(tally.noRecord) no record")) }
    let start = week.days.first?.day ?? week.start
    return String(localized: "Week of \(dayText(start)): \(parts.joined(separator: ", "))")
  }

  /// "1 December 2026" (the month written out, as everywhere VoiceOver reads a day).
  func dayText(_ day: LocalDay) -> String {
    let calendar = app.calendar
    guard let date = day.start(in: calendar) else { return day.description }
    return Fmt.dayLong(date, calendar)
  }

  /// The day number shown in a cell ("1" … "31").
  static func dayNumber(_ day: LocalDay) -> String { String(day.day) }

  /// The calendar's weekday initials from its first weekday ("M T W T F S S"), for the grid header. Decorative:
  /// each day's own label names its date.
  var weekdayInitials: [String] {
    let calendar = app.calendar
    let symbols = calendar.veryShortStandaloneWeekdaySymbols
    guard symbols.count == 7 else { return [] }
    return (0..<7).map { symbols[(calendar.firstWeekday - 1 + $0) % 7] }
  }
}
