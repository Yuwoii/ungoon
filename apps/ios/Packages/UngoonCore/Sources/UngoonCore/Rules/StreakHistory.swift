import Foundation

/// ST-6 / UR-6 (M10): what a closed day kept besides its outcome. Counts and one flag only; on the device only
/// (brief D7): never part of a payload, never sent. `nil` on days closed before R2-5 (they show the outcome only).
public struct DayDetail: Sendable, Codable, Hashable {
  /// LV-6: Commit extensions used that day (each one broke the day, ST-2).
  public var extensions: Int
  /// UR-3: partner-approved unlocks applied that day (a Lockdown day stays clean but assisted, ST-2).
  public var approvedUnlocks: Int
  /// ST-5: Screen Time access was switched off that day ("Protection was off" on M10).
  public var protectionOff: Bool

  public init(extensions: Int = 0, approvedUnlocks: Int = 0, protectionOff: Bool = false) {
    self.extensions = max(0, extensions)
    self.approvedUnlocks = max(0, approvedUnlocks)
    self.protectionOff = protectionOff
  }

  /// The detail of one closed day's usage.
  public init(usage: DayUsage) {
    self.init(
      extensions: usage.commitExtensions, approvedUnlocks: usage.approvedUnlocks,
      protectionOff: usage.authorizationRevoked)
  }

  /// Two records of one local day (a time-zone change, SC-4) add up; the flag sticks.
  func merged(with other: DayDetail) -> DayDetail {
    DayDetail(
      extensions: extensions + other.extensions,
      approvedUnlocks: approvedUnlocks + other.approvedUnlocks,
      protectionOff: protectionOff || other.protectionOff)
  }
}

extension StreakDay {
  /// The day-close hook (ST-1, ST-6): one closed day's usage → its outcome (`StreakRules`) and its M10 detail.
  public init(closing usage: DayUsage) {
    self.init(
      day: usage.day, outcome: StreakRules.outcome(for: usage), detail: DayDetail(usage: usage))
  }
}

/// M10: how one calendar day reads. Never colour only: every state has its own symbol and word (wireframes M10).
public enum HistoryDayState: String, Sendable, Codable, Hashable, CaseIterable {
  /// ■ The module's rules held (ST-2).
  case clean
  /// ◩ Clean, with a partner-approved unlock (ST-2).
  case assisted
  /// ✕ The rules did not hold, or protection was off (ST-5).
  case broken
  /// · The module was off all day (ST-1 `frozen`).
  case off
  /// No record: before the history starts, or a day a time-zone change skipped (SC-4). Neither counts nor breaks.
  case noRecord

  init(_ outcome: DayOutcome) {
    switch outcome {
    case .clean: self = .clean
    case .assisted: self = .assisted
    case .broken: self = .broken
    case .frozen: self = .off
    }
  }
}

/// M10: one cell of the calendar.
public struct HistoryDay: Sendable, Hashable, Identifiable {
  public let day: LocalDay
  public let state: HistoryDayState
  /// ST-5: a tamper break ("Protection was off"). Only ever true on a `broken` day.
  public let protectionWasOff: Bool
  /// LV-6 extensions that day (0 when the day has no detail).
  public let extensions: Int
  /// UR-3 approved unlocks applied that day.
  public let approvedUnlocks: Int

  public var id: LocalDay { day }

  public init(
    day: LocalDay, state: HistoryDayState, protectionWasOff: Bool = false, extensions: Int = 0,
    approvedUnlocks: Int = 0
  ) {
    self.day = day
    self.state = state
    self.protectionWasOff = protectionWasOff && state == .broken
    self.extensions = extensions
    self.approvedUnlocks = approvedUnlocks
  }
}

/// M10: how many days of each state (a week's VoiceOver summary, "5 clean, 1 assisted, 1 broken").
public struct HistoryTally: Sendable, Hashable {
  public var clean = 0
  public var assisted = 0
  public var broken = 0
  public var off = 0
  public var noRecord = 0

  public init(clean: Int = 0, assisted: Int = 0, broken: Int = 0, off: Int = 0, noRecord: Int = 0) {
    self.clean = clean
    self.assisted = assisted
    self.broken = broken
    self.off = off
    self.noRecord = noRecord
  }

  public init(_ days: [HistoryDay]) {
    self.init()
    for day in days {
      switch day.state {
      case .clean: clean += 1
      case .assisted: assisted += 1
      case .broken: broken += 1
      case .off: off += 1
      case .noRecord: noRecord += 1
      }
    }
  }
}

/// M10: one row of the calendar, seven weekday cells from the calendar's first weekday. Cells outside the 90-day
/// window (before it starts, or today and later) are nil.
public struct HistoryWeek: Sendable, Hashable, Identifiable {
  /// The week's first weekday (may lie before the window).
  public let start: LocalDay
  /// Always 7 entries.
  public let cells: [HistoryDay?]

  public var id: LocalDay { start }
  /// The days of the window in this week, oldest first.
  public var days: [HistoryDay] { cells.compactMap { $0 } }
  public var tally: HistoryTally { HistoryTally(days) }

  public init(start: LocalDay, cells: [HistoryDay?]) {
    self.start = start
    self.cells = cells
  }
}

/// UR-6 + LV-6 on M10: the user's own counts over the last 7 or 30 days. Shown on this phone only.
public struct HistoryCounts: Sendable, Hashable {
  public var requests: Int
  public var approvals: Int
  public var denials: Int
  public var extensions: Int

  public init(requests: Int = 0, approvals: Int = 0, denials: Int = 0, extensions: Int = 0) {
    self.requests = requests
    self.approvals = approvals
    self.denials = denials
    self.extensions = extensions
  }

  public var isZero: Bool { requests == 0 && approvals == 0 && denials == 0 && extensions == 0 }
}

/// M10 for one module.
public struct StreakHistory: Sendable, Hashable {
  /// The window, oldest first: exactly `RuleConstants.streakHistoryDays` local days, ending with the day before the
  /// open (not yet closed) day.
  public let days: [HistoryDay]
  /// The same days as calendar rows (first weekday first).
  public let weeks: [HistoryWeek]
  /// ST-1: the same current and best as Home and M2 (`StreakCalculator`).
  public let summary: StreakSummary

  /// M10-Empty: no closed day of this module in the window (a new module, or an install from before any day
  /// closed). A module whose days are all "off" is not empty: those days are its history.
  public var isEmpty: Bool { days.allSatisfy { $0.state == .noRecord } }

  /// The calendar rows M10 draws: from the first week that holds a record on. Leading weeks with no record say
  /// nothing (a module younger than 90 days would otherwise open on rows of "no record"); M10-Empty covers a history
  /// without any record, so an empty history shows no rows. Gaps after the first record stay (SC-4).
  public var shownWeeks: [HistoryWeek] {
    guard let first = weeks.firstIndex(where: { $0.days.contains { $0.state != .noRecord } }) else {
      return []
    }
    return Array(weeks[first...])
  }

  /// The days in `shownWeeks`, oldest first (what the grid and its legend cover).
  public var shownDays: [HistoryDay] { shownWeeks.flatMap(\.days) }

  public init(days: [HistoryDay], weeks: [HistoryWeek], summary: StreakSummary) {
    self.days = days
    self.weeks = weeks
    self.summary = summary
  }
}

/// ST-6 / UR-6 rules for M10 (R2-5). Pure functions over the stored closed days, which the app writes in its one
/// day-close hook (`StreakDay(closing:)` after `ModuleRuntime.rollOver`), the same records Home's and the partner's
/// streak counts come from (R2-2).
///
/// - **Window:** the 90 local days before the open day (today is not closed yet, so it is never shown). Days are
///   `LocalDay`s; stepping uses calendar arithmetic at noon, so a 23 h or 25 h DST day is one day, never zero or two.
/// - **Time-zone change (SC-4):** days stay as they were recorded. Two records of one day merge to the worst outcome
///   (as in `StreakCalculator`) with their counts added; a day skipped by an eastward jump shows "no record".
/// - **Storage trim:** days older than the window leave the stored list, but their streak arithmetic is kept in a
///   baseline (`trim`), so a streak longer than 90 days is never cut to 90.
/// - **No history** (a new module, or local data from before any day closed): `isEmpty`, M10-Empty.
public enum StreakHistoryBuilder {
  /// The window's local days, oldest first: the `length` days before `openDay`.
  public static func window(
    openDay: LocalDay, calendar: Calendar, length: Int = RuleConstants.streakHistoryDays
  ) -> [LocalDay] {
    var days: [LocalDay] = []
    var day = openDay
    for _ in 0..<max(0, length) {
      let previous = day.previous(in: calendar)
      guard previous < day else { break }
      day = previous
      days.append(day)
    }
    return days.reversed()
  }

  /// The first local day the window shows (nil for an empty window).
  public static func firstDay(
    openDay: LocalDay, calendar: Calendar, length: Int = RuleConstants.streakHistoryDays
  ) -> LocalDay? {
    window(openDay: openDay, calendar: calendar, length: length).first
  }

  /// M10 "Your reasons": the first instant of the window (local midnight of its first day). Reasons typed before it
  /// are not shown; reasons typed today are (they belong to the open day).
  public static func windowStart(
    openDay: LocalDay, calendar: Calendar, length: Int = RuleConstants.streakHistoryDays
  ) -> Date? {
    firstDay(openDay: openDay, calendar: calendar, length: length)?.start(in: calendar)
  }

  /// M10 for one module from its stored closed days.
  public static func build(
    records: [StreakDay], baseline: StreakSummary = StreakSummary(), openDay: LocalDay,
    calendar: Calendar, length: Int = RuleConstants.streakHistoryDays
  ) -> StreakHistory {
    let merged = merge(records)
    let days = window(openDay: openDay, calendar: calendar, length: length).map { day in
      guard let record = merged[day] else { return HistoryDay(day: day, state: .noRecord) }
      let detail = record.detail ?? DayDetail()
      return HistoryDay(
        day: day, state: HistoryDayState(record.outcome), protectionWasOff: detail.protectionOff,
        extensions: detail.extensions, approvedUnlocks: detail.approvedUnlocks)
    }
    return StreakHistory(
      days: days, weeks: weeks(of: days, calendar: calendar),
      summary: StreakCalculator.summary(of: records, from: baseline))
  }

  /// Groups window days into calendar rows that start on `calendar.firstWeekday`.
  public static func weeks(of days: [HistoryDay], calendar: Calendar) -> [HistoryWeek] {
    var rows: [HistoryWeek] = []
    var cells: [HistoryDay?] = []
    var start: LocalDay?
    for entry in days {
      let column = column(of: entry.day, calendar: calendar)
      if start == nil || column == 0 {
        if let start { rows.append(HistoryWeek(start: start, cells: padded(cells))) }
        start = entry.day.adding(days: -column, in: calendar)
        cells = Array(repeating: nil, count: column)
      }
      cells.append(entry)
    }
    if let start { rows.append(HistoryWeek(start: start, cells: padded(cells))) }
    return rows
  }

  /// UR-6 + LV-6: the last `lastDays` days (7 or 30). Requests, approvals and denials come from the request history
  /// (`UnlockRequestPolicy.counts`, a rolling window from `now`, the same figures a partner sees); extensions from
  /// the closed days in the last `lastDays − 1` local days plus today's open day (`todayExtensions`).
  public static func counts(
    lastDays: Int, slot: ModuleSlot, records: [StreakDay], todayExtensions: Int,
    unlockHistory: [UnlockRequestRecord], openDay: LocalDay, now: Date, calendar: Calendar
  ) -> HistoryCounts {
    let unlocks =
      UnlockRequestPolicy.counts(unlockHistory, lastDays: lastDays, now: now)[slot]
      ?? UnlockCounts()
    let closedDays = Set(window(openDay: openDay, calendar: calendar, length: lastDays - 1))
    let closedExtensions = merge(records).values
      .filter { closedDays.contains($0.day) }
      .reduce(0) { $0 + ($1.detail?.extensions ?? 0) }
    return HistoryCounts(
      requests: unlocks.requests, approvals: unlocks.approvals, denials: unlocks.denials,
      extensions: closedExtensions + max(0, todayExtensions))
  }

  /// The storage trim after a day closes: keeps the days of the window (and any later), and folds every older day
  /// into `baseline` in day order, so `StreakCalculator.summary(of: kept, from: newBaseline)` equals the summary of
  /// all days ever recorded. A local day is either kept or folded whole (its duplicates go together).
  public static func trim(
    _ records: [StreakDay], baseline: StreakSummary, openDay: LocalDay, calendar: Calendar,
    length: Int = RuleConstants.streakHistoryDays
  ) -> (kept: [StreakDay], baseline: StreakSummary) {
    guard let first = firstDay(openDay: openDay, calendar: calendar, length: length) else {
      return (records, baseline)
    }
    let old = records.filter { $0.day < first }
    let kept = records.filter { $0.day >= first }.sorted { $0.day < $1.day }
    guard !old.isEmpty else { return (kept, baseline) }
    return (kept, StreakCalculator.summary(of: old, from: baseline))
  }

  /// One record per local day: the worst outcome (as `StreakCalculator`), details added up.
  static func merge(_ records: [StreakDay]) -> [LocalDay: StreakDay] {
    var merged: [LocalDay: StreakDay] = [:]
    for record in records {
      guard let existing = merged[record.day] else {
        merged[record.day] = record
        continue
      }
      let detail: DayDetail? =
        switch (existing.detail, record.detail) {
        case (nil, nil): nil
        case (let lhs?, nil): lhs
        case (nil, let rhs?): rhs
        case (let lhs?, let rhs?): lhs.merged(with: rhs)
        }
      merged[record.day] = StreakDay(
        day: record.day, outcome: StreakCalculator.worse(existing.outcome, record.outcome),
        detail: detail)
    }
    return merged
  }

  /// 0 … 6: the day's column counted from `calendar.firstWeekday`.
  static func column(of day: LocalDay, calendar: Calendar) -> Int {
    guard let noon = day.noon(in: calendar) else { return 0 }
    let weekday = calendar.component(.weekday, from: noon)
    return ((weekday - calendar.firstWeekday) % 7 + 7) % 7
  }

  private static func padded(_ cells: [HistoryDay?]) -> [HistoryDay?] {
    cells + Array(repeating: nil, count: max(0, 7 - cells.count))
  }
}

extension LocalDay {
  /// Noon of this day: a time that exists on every day, also on DST change days.
  func noon(in calendar: Calendar) -> Date? {
    start(in: calendar).flatMap { calendar.date(byAdding: .hour, value: 12, to: $0) }
  }

  /// `count` days later (earlier when negative), calendar arithmetic at noon (DST-safe).
  public func adding(days count: Int, in calendar: Calendar) -> LocalDay {
    guard let noon = noon(in: calendar),
      let moved = calendar.date(byAdding: .day, value: count, to: noon)
    else { return self }
    return LocalDay(moved, calendar: calendar)
  }
}
