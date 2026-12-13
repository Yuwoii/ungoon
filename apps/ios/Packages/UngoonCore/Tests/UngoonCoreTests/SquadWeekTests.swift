import Foundation
import Testing

@testable import UngoonCore

/// Note 11 §9 "ISO week start in local time (DST and New Year safe)"; SQ-6 week window.
@Suite("Squads: ISO week arithmetic")
struct SquadWeekTests {
  static func day(_ y: Int, _ m: Int, _ d: Int) -> LocalDay { LocalDay(year: y, month: m, day: d) }
  static func tz(_ id: String) -> TimeZone { TimeZone(identifier: id)! }
  static let zurich = tz("Europe/Zurich")

  @Test func epochIsThursdayAndDayNumbersRoundTrip() {
    #expect(Self.day(1970, 1, 1).dayNumber == 0)
    #expect(Self.day(1970, 1, 1).isoWeekday == 4)
    #expect(Self.day(1969, 12, 29).isoWeekday == 1)
    #expect(Self.day(1969, 12, 29).dayNumber == -3)
    for n in stride(from: -800_000, through: 800_000, by: 997) {
      let d = LocalDay(dayNumber: n)
      #expect(d.dayNumber == n)
      #expect(d.isValidDate)
    }
  }

  @Test func matchesFoundationGregorianForEveryDayOfTenYears() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    cal.firstWeekday = 2
    cal.minimumDaysInFirstWeek = 4
    let start = Self.day(2024, 1, 1)
    for offset in 0..<(366 * 10) {
      let d = start.adding(days: offset)
      let date = d.start(in: cal)!
      #expect(LocalDay(date, calendar: cal) == d)
      let monday = LocalDay(cal.dateInterval(of: .weekOfYear, for: date)!.start, calendar: cal)
      #expect(d.isoWeekStart == monday, "\(d)")
      // Calendar weekday: Sunday = 1 … Saturday = 7.
      let weekday = cal.component(.weekday, from: date)
      #expect(d.isoWeekday == (weekday == 1 ? 7 : weekday - 1), "\(d)")
    }
  }

  @Test func invalidDatesAreRejected() {
    #expect(!Self.day(2026, 2, 29).isValidDate)
    #expect(Self.day(2028, 2, 29).isValidDate)
    #expect(!Self.day(2026, 13, 1).isValidDate)
    #expect(!Self.day(2026, 4, 31).isValidDate)
    #expect(!Self.day(2026, 1, 0).isValidDate)
    #expect(!SquadWeek.isWeekStart(Self.day(2026, 2, 30)))
  }

  @Test(arguments: [
    // (y, m, d) → Monday
    ((2026, 12, 13), (2026, 12, 7)),  // Sunday stays in its week
    ((2026, 12, 14), (2026, 12, 14)),  // Monday starts a new one
    ((2027, 1, 1), (2026, 12, 28)),  // New Year inside a week
    ((2027, 1, 3), (2026, 12, 28)),  // Sunday after New Year
    ((2027, 1, 4), (2027, 1, 4)),
    ((2021, 1, 1), (2020, 12, 28)),  // ISO week 53
    ((2024, 3, 1), (2024, 2, 26)),  // leap day inside the week
    ((2028, 3, 1), (2028, 2, 28)),
    ((2026, 3, 29), (2026, 3, 23)),  // EU DST start (Sunday)
    ((2026, 10, 25), (2026, 10, 19)),  // EU DST end (Sunday)
  ])
  func weekStartOfDay(_ input: (Int, Int, Int), _ monday: (Int, Int, Int)) {
    let d = Self.day(input.0, input.1, input.2)
    #expect(d.isoWeekStart == Self.day(monday.0, monday.1, monday.2))
    #expect(SquadWeek.isWeekStart(d.isoWeekStart))
  }

  @Test func sundayToMondayBoundaryInZurich() {
    let sunday = TS.date(2026, 12, 13, 23, 59, 59)
    let monday = TS.date(2026, 12, 14, 0, 0, 0)
    #expect(SquadWeek.start(containing: sunday, in: Self.zurich) == Self.day(2026, 12, 7))
    #expect(SquadWeek.start(containing: monday, in: Self.zurich) == Self.day(2026, 12, 14))
    #expect(SquadWeek.start(containing: monday - 1, in: Self.zurich) == Self.day(2026, 12, 7))
  }

  @Test func dstSundaysStayInTheirWeek() {
    // 2026-03-29 has 23 h, 2026-10-25 has 25 h in Zurich. Late on those Sundays is still the old week, and the
    // next Monday 00:00 is the new one.
    #expect(
      SquadWeek.start(containing: TS.date(2026, 3, 29, 23, 30), in: Self.zurich)
        == Self.day(2026, 3, 23))
    #expect(
      SquadWeek.start(containing: TS.date(2026, 3, 30, 0, 0), in: Self.zurich)
        == Self.day(2026, 3, 30))
    #expect(
      SquadWeek.start(containing: TS.date(2026, 10, 25, 23, 30), in: Self.zurich)
        == Self.day(2026, 10, 19))
    #expect(
      SquadWeek.start(containing: TS.date(2026, 10, 26, 0, 0), in: Self.zurich)
        == Self.day(2026, 10, 26))
    // The repeated hour 02:00–03:00 on 2026-10-25: both instants are the same week.
    let first = TS.date(2026, 10, 25, 2, 30)
    #expect(SquadWeek.start(containing: first, in: Self.zurich) == Self.day(2026, 10, 19))
    #expect(SquadWeek.start(containing: first + 3600, in: Self.zurich) == Self.day(2026, 10, 19))
  }

  @Test func sameInstantCanBeDifferentWeeksInDifferentZones() {
    // Monday 2026-12-14 08:00 in Kiritimati (+14) is Sunday 18:00 UTC and Sunday 08:00 in Honolulu (−10).
    let instant = TS.date(2026, 12, 13, 18, tz: "UTC")
    #expect(
      SquadWeek.start(containing: instant, in: Self.tz("Pacific/Kiritimati"))
        == Self.day(2026, 12, 14))
    #expect(
      SquadWeek.start(containing: instant, in: Self.tz("Pacific/Honolulu")) == Self.day(2026, 12, 7)
    )
  }

  @Test func usesGregorianWhateverThePhoneCalendar() {
    // The API takes a time zone only; a Japanese-calendar phone still gets a Gregorian 2026 Monday.
    var japanese = Calendar(identifier: .japanese)
    japanese.timeZone = Self.zurich
    let week = SquadWeek.start(containing: TS.now, in: japanese.timeZone)
    #expect(week == Self.day(2026, 11, 30))
    #expect(week.description == "2026-11-30")
  }

  @Test func serverWindowIsTheWeeksOfNowPlusMinusOneDay() {
    // Thursday: only the current week.
    #expect(SquadWeek.serverAcceptedWeekStarts(at: TS.now) == [Self.day(2026, 11, 30)])
    // Sunday 12:00 UTC: this week and next.
    let sunday = TS.date(2026, 12, 13, 12, tz: "UTC")
    #expect(
      SquadWeek.serverAcceptedWeekStarts(at: sunday) == [
        Self.day(2026, 12, 7), Self.day(2026, 12, 14),
      ])
    // Monday 12:00 UTC: this week and last.
    let monday = TS.date(2026, 12, 14, 12, tz: "UTC")
    #expect(
      SquadWeek.serverAcceptedWeekStarts(at: monday) == [
        Self.day(2026, 12, 7), Self.day(2026, 12, 14),
      ])
    // The window is the Zurich DATE ±1 day, like squad_checkin in 20261214000300.
    // Monday 23:30 UTC = Tuesday 00:30 in Zurich: only this week, not last week.
    let lateMonday = TS.date(2026, 12, 14, 23, 30, tz: "UTC")
    #expect(SquadWeek.serverAcceptedWeekStarts(at: lateMonday) == [Self.day(2026, 12, 14)])
    // Saturday 23:30 UTC = Sunday 00:30 in Zurich: this week and next.
    let lateSaturday = TS.date(2026, 12, 12, 23, 30, tz: "UTC")
    #expect(
      SquadWeek.serverAcceptedWeekStarts(at: lateSaturday) == [
        Self.day(2026, 12, 7), Self.day(2026, 12, 14),
      ])
    // Sunday 22:30 UTC in summer = Monday 00:30 in Zurich (CEST): this week and last.
    let summerSunday = TS.date(2026, 7, 5, 22, 30, tz: "UTC")
    #expect(
      SquadWeek.serverAcceptedWeekStarts(at: summerSunday) == [
        Self.day(2026, 6, 29), Self.day(2026, 7, 6),
      ])
    // Two weeks back or a Tuesday are never accepted.
    #expect(!SquadWeek.isAcceptedByServer(Self.day(2026, 11, 23), at: TS.now))
    #expect(!SquadWeek.isAcceptedByServer(Self.day(2026, 12, 1), at: TS.now))
    #expect(!SquadWeek.isAcceptedByServer(Self.day(2026, 12, 7), at: TS.now))
  }

  @Test(arguments: [
    "Pacific/Kiritimati", "Etc/GMT+12", "Pacific/Pago_Pago", "Europe/Zurich", "America/New_York",
    "Asia/Kolkata", "Asia/Kathmandu", "Australia/Lord_Howe", "Pacific/Chatham", "America/St_Johns",
  ])
  func everyZonesLocalWeekIsInsideTheServerWindow(_ id: String) {
    let zone = Self.tz(id)
    // Around both EU DST switches, the US/AU switches and New Year, every 30 minutes.
    let windows: [(Date, Int)] = [
      (TS.date(2026, 3, 26, tz: "UTC"), 12 * 48),
      (TS.date(2026, 10, 22, tz: "UTC"), 14 * 48),
      (TS.date(2026, 12, 26, tz: "UTC"), 10 * 48),
      (TS.date(2026, 4, 2, tz: "UTC"), 5 * 48),
    ]
    for (start, steps) in windows {
      for step in 0..<steps {
        let now = start + Double(step) * 1800
        let week = SquadWeek.start(containing: now, in: zone)
        #expect(SquadWeek.isAcceptedByServer(week, at: now), "\(id) \(now)")
      }
    }
  }

  @Test func addingAndDaysUntil() {
    let d = Self.day(2026, 12, 31)
    #expect(d.adding(days: 1) == Self.day(2027, 1, 1))
    #expect(d.adding(days: -365) == Self.day(2025, 12, 31))
    #expect(Self.day(2026, 3, 29).days(until: Self.day(2026, 3, 30)) == 1)
    #expect(Self.day(2026, 1, 1).days(until: Self.day(2025, 12, 25)) == -7)
    #expect(SquadWeek.previous(Self.day(2027, 1, 4)) == Self.day(2026, 12, 28))
  }
}
