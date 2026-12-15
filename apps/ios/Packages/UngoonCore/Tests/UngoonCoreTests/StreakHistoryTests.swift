import Foundation
import Testing

@testable import UngoonCore

/// R2-5 (ST-6, UR-6, screen M10): the 90-day history per module, on the device only.
@Suite("ST-6 streak history (M10)")
struct StreakHistoryTests {
  static func day(_ year: Int, _ month: Int, _ day: Int) -> LocalDay {
    LocalDay(year: year, month: month, day: day)
  }

  static let dec3 = day(2026, 12, 3)

  /// `count` consecutive days ending the day before `openDay`, all `outcome`.
  static func run(
    _ count: Int, before openDay: LocalDay = dec3, outcome: DayOutcome = .clean,
    calendar: Calendar = TS.cal
  ) -> [StreakDay] {
    StreakHistoryBuilder.window(openDay: openDay, calendar: calendar, length: count).map {
      StreakDay(day: $0, outcome: outcome)
    }
  }

  // MARK: Window and day boundaries

  @Test func windowIsTheNinetyDaysBeforeTheOpenDay() {
    let window = StreakHistoryBuilder.window(openDay: Self.dec3, calendar: TS.cal)
    #expect(window.count == 90)
    #expect(window.last == Self.day(2026, 12, 2))
    #expect(window.first == Self.day(2026, 9, 4))
    #expect(Set(window).count == 90)
    #expect(zip(window, window.dropFirst()).allSatisfy { $0.next(in: TS.cal) == $1 })
    #expect(!window.contains(Self.dec3))
  }

  @Test func openDayFollowsLocalMidnight() {
    // 23:59 still belongs to 2 December, 00:00 is 3 December (Zurich).
    let late = LocalDay(TS.date(2026, 12, 2, 23, 59), calendar: TS.cal)
    let midnight = LocalDay(TS.date(2026, 12, 3, 0, 0), calendar: TS.cal)
    #expect(late == Self.day(2026, 12, 2))
    #expect(midnight == Self.dec3)
    #expect(StreakHistoryBuilder.window(openDay: late, calendar: TS.cal).last == Self.day(2026, 12, 1))
    #expect(StreakHistoryBuilder.window(openDay: midnight, calendar: TS.cal).last == late)
  }

  @Test(
    "DST change days are one day each, never skipped or doubled",
    arguments: [(2026, 3, 30), (2026, 10, 26), (2026, 4, 15), (2026, 11, 20)])
  func windowAcrossDST(year: Int, month: Int, day: Int) {
    let openDay = Self.day(year, month, day)
    let window = StreakHistoryBuilder.window(openDay: openDay, calendar: TS.cal)
    #expect(window.count == 90)
    #expect(Set(window).count == 90)
    #expect(zip(window, window.dropFirst()).allSatisfy { $0.next(in: TS.cal) == $1 })
    #expect(window.last?.next(in: TS.cal) == openDay)
  }

  @Test func dstDaysKeepTheirRecords() {
    // 29 March 2026 (23 h) and 25 October 2026 (25 h) in Zurich.
    let spring = Self.day(2026, 3, 29)
    let records = [
      StreakDay(day: spring, outcome: .broken),
      StreakDay(day: Self.day(2026, 3, 28), outcome: .clean),
    ]
    let history = StreakHistoryBuilder.build(
      records: records, openDay: Self.day(2026, 3, 30), calendar: TS.cal)
    #expect(history.days.last?.day == spring)
    #expect(history.days.last?.state == .broken)
    #expect(history.days.dropLast().last?.state == .clean)
    #expect(StreakHistoryBuilder.column(of: spring, calendar: TS.cal) == 0)  // a Sunday, US first weekday
  }

  @Test func addingDaysIsCalendarArithmetic() {
    #expect(Self.day(2026, 3, 28).adding(days: 2, in: TS.cal) == Self.day(2026, 3, 30))
    #expect(Self.day(2026, 10, 26).adding(days: -2, in: TS.cal) == Self.day(2026, 10, 24))
    #expect(Self.day(2027, 1, 1).adding(days: -1, in: TS.cal) == Self.day(2026, 12, 31))
  }

  // MARK: States

  @Test func statesFromOutcomesAndNoRecord() {
    let dec1 = Self.day(2026, 12, 1)
    let nov30 = Self.day(2026, 11, 30)
    let nov29 = Self.day(2026, 11, 29)
    let records = [
      StreakDay(day: Self.day(2026, 12, 2), outcome: .clean),
      StreakDay(day: dec1, outcome: .assisted, detail: DayDetail(approvedUnlocks: 1)),
      StreakDay(day: nov30, outcome: .broken, detail: DayDetail(protectionOff: true)),
      StreakDay(day: nov29, outcome: .frozen),
    ]
    let history = StreakHistoryBuilder.build(records: records, openDay: Self.dec3, calendar: TS.cal)
    let byDay = Dictionary(uniqueKeysWithValues: history.days.map { ($0.day, $0) })
    #expect(byDay[Self.day(2026, 12, 2)]?.state == .clean)
    #expect(byDay[dec1]?.state == .assisted)
    #expect(byDay[dec1]?.approvedUnlocks == 1)
    #expect(byDay[nov30]?.state == .broken)
    #expect(byDay[nov30]?.protectionWasOff == true)
    #expect(byDay[nov29]?.state == .off)
    #expect(byDay[Self.day(2026, 11, 28)]?.state == .noRecord)
    #expect(!history.isEmpty)
    #expect(HistoryTally(history.days) == HistoryTally(clean: 1, assisted: 1, broken: 1, off: 1, noRecord: 86))
  }

  @Test func protectionOffIsOnlyShownOnBrokenDays() {
    #expect(
      HistoryDay(day: Self.dec3, state: .clean, protectionWasOff: true).protectionWasOff == false)
  }

  @Test func closingADayKeepsItsDetail() {
    var usage = DayUsage(day: Self.day(2026, 12, 2), level: .commit, enabled: true)
    usage.commitExtensions = 2
    usage.authorizationRevoked = true
    let closed = StreakDay(closing: usage)
    #expect(closed.outcome == .broken)
    #expect(closed.detail == DayDetail(extensions: 2, approvedUnlocks: 0, protectionOff: true))
    var lockdown = DayUsage(day: Self.day(2026, 12, 2), level: .lockdown, enabled: true)
    lockdown.approvedUnlocks = 1
    #expect(StreakDay(closing: lockdown).outcome == .assisted)
  }

  // MARK: Empty state and migration

  @Test func noRecordsIsEmpty() {
    let history = StreakHistoryBuilder.build(records: [], openDay: Self.dec3, calendar: TS.cal)
    #expect(history.isEmpty)
    #expect(history.days.count == 90)
    #expect(history.summary == StreakSummary())
  }

  @Test func onlyOffDaysIsNotEmpty() {
    let history = StreakHistoryBuilder.build(
      records: Self.run(3, outcome: .frozen), openDay: Self.dec3, calendar: TS.cal)
    #expect(!history.isEmpty)
  }

  @Test func snapshotsFromBeforeR25DecodeWithoutDetail() throws {
    let old = Data(#"{"day":{"year":2026,"month":12,"day":2},"outcome":"assisted"}"#.utf8)
    let decoded = try JSONDecoder().decode(StreakDay.self, from: old)
    #expect(decoded == StreakDay(day: Self.day(2026, 12, 2), outcome: .assisted))
    #expect(decoded.detail == nil)
    let history = StreakHistoryBuilder.build(records: [decoded], openDay: Self.dec3, calendar: TS.cal)
    #expect(history.days.last == HistoryDay(day: Self.day(2026, 12, 2), state: .assisted))
    // And a new record round-trips.
    let new = StreakDay(day: Self.dec3, outcome: .broken, detail: DayDetail(extensions: 1))
    #expect(try JSONDecoder().decode(StreakDay.self, from: JSONEncoder().encode(new)) == new)
  }

  // MARK: Time-zone change (SC-4)

  @Test func timeZoneChangeMergesDuplicatesAndShowsSkippedDays() {
    // A westward flight recorded 1 December twice; an eastward one skipped 28 November.
    let dec1 = Self.day(2026, 12, 1)
    let records = [
      StreakDay(day: Self.day(2026, 11, 27), outcome: .clean),
      StreakDay(day: Self.day(2026, 11, 29), outcome: .clean),
      StreakDay(day: Self.day(2026, 11, 30), outcome: .clean),
      StreakDay(day: dec1, outcome: .clean, detail: DayDetail(extensions: 0)),
      StreakDay(day: dec1, outcome: .broken, detail: DayDetail(extensions: 1)),
      StreakDay(day: Self.day(2026, 12, 2), outcome: .clean),
    ]
    let tokyo = TS.calendar("Asia/Tokyo")
    let history = StreakHistoryBuilder.build(records: records, openDay: Self.dec3, calendar: tokyo)
    let byDay = Dictionary(uniqueKeysWithValues: history.days.map { ($0.day, $0) })
    #expect(history.days.count == 90)
    #expect(byDay[dec1]?.state == .broken)
    #expect(byDay[dec1]?.extensions == 1)
    #expect(byDay[Self.day(2026, 11, 28)]?.state == .noRecord)
    // Same arithmetic as Home: the skipped day neither counts nor breaks; the merged day breaks once.
    #expect(history.summary == StreakCalculator.summary(of: records))
    #expect(history.summary == StreakSummary(current: 1, best: 3))
  }

  // MARK: Weeks (calendar rows, VoiceOver per week)

  @Test func weeksStartOnTheFirstWeekdayAndHoldSevenCells() {
    var monday = TS.cal
    monday.firstWeekday = 2
    let history = StreakHistoryBuilder.build(
      records: Self.run(10), openDay: Self.dec3, calendar: monday)
    #expect(history.weeks.allSatisfy { $0.cells.count == 7 })
    #expect(history.weeks.flatMap(\.days) == history.days)
    // 3 Dec 2026 is a Thursday: the last row is Mon 30 Nov … Sun 6 Dec with Mon–Wed in the window.
    let last = history.weeks.last
    #expect(last?.start == Self.day(2026, 11, 30))
    #expect(last?.days.map(\.day) == [Self.day(2026, 11, 30), Self.day(2026, 12, 1), Self.day(2026, 12, 2)])
    #expect(last?.cells.suffix(4).allSatisfy { $0 == nil } == true)
    #expect(last?.tally == HistoryTally(clean: 3))
    // The first row starts before the window (4 Sep 2026 is a Friday): Mon–Thu are empty cells.
    #expect(history.weeks.first?.start == Self.day(2026, 8, 31))
    #expect(history.weeks.first?.cells.prefix(4).allSatisfy { $0 == nil } == true)
    #expect(history.weeks.count == 14)
  }

  @Test func shownWeeksStartAtTheFirstWeekWithARecord() {
    var monday = TS.cal
    monday.firstWeekday = 2
    // 10 days before 3 Dec 2026: 23 Nov (a Monday) … 2 Dec. The 12 earlier rows hold only "no record".
    let young = StreakHistoryBuilder.build(records: Self.run(10), openDay: Self.dec3, calendar: monday)
    #expect(young.shownWeeks.map(\.start) == [Self.day(2026, 11, 23), Self.day(2026, 11, 30)])
    #expect(young.shownDays.count == 10)
    #expect(young.shownDays.allSatisfy { $0.state == .clean })
    // A record mid-week: that week's earlier days stay as "no record" cells; a later gap stays too.
    let gappy = StreakHistoryBuilder.build(
      records: [
        StreakDay(day: Self.day(2026, 11, 19), outcome: .clean),
        StreakDay(day: Self.day(2026, 12, 2), outcome: .broken),
      ], openDay: Self.dec3, calendar: monday)
    #expect(gappy.shownWeeks.first?.start == Self.day(2026, 11, 16))
    #expect(gappy.shownWeeks.count == 3)
    #expect(HistoryTally(gappy.shownDays) == HistoryTally(clean: 1, broken: 1, noRecord: 15))
    // A full window shows every row; no record at all shows none (M10-Empty).
    let full = StreakHistoryBuilder.build(records: Self.run(90), openDay: Self.dec3, calendar: monday)
    #expect(full.shownWeeks == full.weeks)
    let empty = StreakHistoryBuilder.build(records: [], openDay: Self.dec3, calendar: monday)
    #expect(empty.shownWeeks.isEmpty)
    #expect(empty.isEmpty)
  }

  @Test func sundayFirstCalendar() {
    var sunday = TS.cal
    sunday.firstWeekday = 1
    let weeks = StreakHistoryBuilder.build(records: [], openDay: Self.dec3, calendar: sunday).weeks
    #expect(weeks.last?.start == Self.day(2026, 11, 29))
    #expect(weeks.allSatisfy { StreakHistoryBuilder.column(of: $0.start, calendar: sunday) == 0 })
  }

  // MARK: Counts (UR-6 + extensions)

  @Test func countsOverSevenAndThirtyDays() {
    let records = [
      StreakDay(day: Self.day(2026, 12, 2), outcome: .broken, detail: DayDetail(extensions: 1)),
      // 6 days before the open day: inside "last 7 days" (today + 6 closed days).
      StreakDay(day: Self.day(2026, 11, 27), outcome: .broken, detail: DayDetail(extensions: 2)),
      // 7 days before: only in the 30-day count.
      StreakDay(day: Self.day(2026, 11, 26), outcome: .broken, detail: DayDetail(extensions: 4)),
      StreakDay(day: Self.day(2026, 11, 1), outcome: .broken, detail: DayDetail(extensions: 8)),
    ]
    let requests = [
      UnlockRequestRecord(slot: .gaming, requestedMinutes: 15, sentAt: TS.now - TS.hours(2), status: .approved),
      UnlockRequestRecord(slot: .gaming, requestedMinutes: 15, sentAt: TS.now - TS.hours(30), status: .denied),
      UnlockRequestRecord(slot: .gaming, requestedMinutes: 15, sentAt: TS.now - 10 * 86_400, status: .approved),
      UnlockRequestRecord(slot: .social, requestedMinutes: 15, sentAt: TS.now - TS.hours(1)),
      UnlockRequestRecord(
        slot: .gaming, requestedMinutes: 15, sentAt: TS.now - TS.hours(3), status: .approved, kind: .weakening),
    ]
    func counts(_ days: Int) -> HistoryCounts {
      StreakHistoryBuilder.counts(
        lastDays: days, slot: .gaming, records: records, todayExtensions: 1, unlockHistory: requests,
        openDay: Self.dec3, now: TS.now, calendar: TS.cal)
    }
    #expect(counts(7) == HistoryCounts(requests: 2, approvals: 1, denials: 1, extensions: 4))
    #expect(counts(30) == HistoryCounts(requests: 3, approvals: 2, denials: 1, extensions: 8))
    #expect(HistoryCounts().isZero)
  }

  @Test func windowStartIsMidnightOfTheFirstDay() {
    #expect(StreakHistoryBuilder.windowStart(openDay: Self.dec3, calendar: TS.cal) == TS.date(2026, 9, 4))
  }

  // MARK: 90-day trim

  @Test func trimDropsOldDaysButKeepsTheStreak() {
    // 120 clean days: storage keeps 90, the streak stays 120.
    let all = Self.run(120)
    let trimmed = StreakHistoryBuilder.trim(
      all, baseline: StreakSummary(), openDay: Self.dec3, calendar: TS.cal)
    #expect(trimmed.kept.count == 90)
    #expect(trimmed.kept.first?.day == Self.day(2026, 9, 4))
    #expect(trimmed.baseline == StreakSummary(current: 30, best: 30))
    #expect(StreakCalculator.summary(of: trimmed.kept, from: trimmed.baseline) == StreakSummary(current: 120, best: 120))
    let history = StreakHistoryBuilder.build(
      records: trimmed.kept, baseline: trimmed.baseline, openDay: Self.dec3, calendar: TS.cal)
    #expect(history.summary == StreakSummary(current: 120, best: 120))
    #expect(history.days.allSatisfy { $0.state == .clean })
  }

  @Test func trimIsIncrementalAndKeepsBest() {
    // 40 clean, 1 broken, then clean: trimmed day by day like the day-close hook, best stays 40.
    var stored: [StreakDay] = []
    var baseline = StreakSummary()
    var day = Self.day(2026, 6, 1)
    for index in 0..<150 {
      stored.append(StreakDay(day: day, outcome: index == 40 ? .broken : .clean))
      day = day.next(in: TS.cal)
      (stored, baseline) = StreakHistoryBuilder.trim(
        stored, baseline: baseline, openDay: day, calendar: TS.cal)
      #expect(stored.count <= 90)
    }
    #expect(StreakCalculator.summary(of: stored, from: baseline) == StreakSummary(current: 109, best: 109))
    let early = (0..<60).map { StreakDay(day: Self.day(2026, 6, 1).adding(days: $0, in: TS.cal), outcome: $0 == 40 ? .broken : .clean) }
    #expect(StreakCalculator.summary(of: early) == StreakSummary(current: 19, best: 40))
  }

  @Test func trimFoldsDuplicatesOfOneDayTogether() {
    let old = Self.day(2026, 8, 1)
    let records = [
      StreakDay(day: old, outcome: .clean), StreakDay(day: old, outcome: .broken),
      StreakDay(day: Self.day(2026, 12, 2), outcome: .clean),
    ]
    let trimmed = StreakHistoryBuilder.trim(
      records, baseline: StreakSummary(current: 5, best: 5), openDay: Self.dec3, calendar: TS.cal)
    #expect(trimmed.kept == [StreakDay(day: Self.day(2026, 12, 2), outcome: .clean)])
    #expect(trimmed.baseline == StreakSummary(current: 0, best: 5))
  }

  @Test func trimWithNothingOldChangesNothing() {
    let records = Self.run(5)
    let trimmed = StreakHistoryBuilder.trim(
      records, baseline: StreakSummary(current: 2, best: 9), openDay: Self.dec3, calendar: TS.cal)
    #expect(trimmed.kept == records)
    #expect(trimmed.baseline == StreakSummary(current: 2, best: 9))
  }
}
