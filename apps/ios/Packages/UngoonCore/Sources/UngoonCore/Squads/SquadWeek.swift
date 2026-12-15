import Foundation

// Squads (note 11 §1, §5, §9): week and day arithmetic.
//
// Everything here works on `LocalDay` values with plain integer day numbers (proleptic Gregorian, 1970-01-01 = 0).
// No `Calendar.date(byAdding:)` is involved after the one conversion from a `Date` to a local day, so daylight
// saving changes (23 h / 25 h days) and New Year cannot shift a week. The user's calendar *identifier* is never
// used either: a phone set to the Japanese or Buddhist calendar must still produce Gregorian `yyyy-MM-dd` Mondays.

extension LocalDay {
  /// Days since 1970-01-01 (negative before). Proleptic Gregorian (H. Hinnant's `days_from_civil`).
  public var dayNumber: Int {
    let y = month <= 2 ? year - 1 : year
    let era = (y >= 0 ? y : y - 399) / 400
    let yoe = y - era * 400
    let shiftedMonth = month > 2 ? month - 3 : month + 9
    let doy = (153 * shiftedMonth + 2) / 5 + day - 1
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
    return era * 146_097 + doe - 719_468
  }

  /// The day with this day number (inverse of `dayNumber`).
  public init(dayNumber: Int) {
    let z = dayNumber + 719_468
    let era = (z >= 0 ? z : z - 146_096) / 146_097
    let doe = z - era * 146_097
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
    let mp = (5 * doy + 2) / 153
    let d = doy - (153 * mp + 2) / 5 + 1
    let m = mp < 10 ? mp + 3 : mp - 9
    self.init(year: yoe + era * 400 + (m <= 2 ? 1 : 0), month: m, day: d)
  }

  /// A real calendar date (rejects 2026-02-30, month 13, …).
  public var isValidDate: Bool { LocalDay(dayNumber: dayNumber) == self }

  /// This day moved by `days` (negative = earlier).
  public func adding(days: Int) -> LocalDay { LocalDay(dayNumber: dayNumber + days) }

  /// Whole days from `self` to `other` (positive when `other` is later).
  public func days(until other: LocalDay) -> Int { other.dayNumber - dayNumber }

  /// ISO weekday: Monday = 1 … Sunday = 7 (Postgres `isodow`).
  public var isoWeekday: Int {
    // 1970-01-01 was a Thursday (4).
    let offset = (dayNumber + 3) % 7
    return (offset < 0 ? offset + 7 : offset) + 1
  }

  /// The Monday that starts this day's ISO week.
  public var isoWeekStart: LocalDay { adding(days: 1 - isoWeekday) }
}

/// The squad week: an ISO week (Monday … Sunday) identified by its Monday, `week_start` on the wire (SQ-6).
public enum SquadWeek {
  /// A Gregorian calendar in `timeZone`, independent of the user's calendar setting.
  static func gregorian(_ timeZone: TimeZone) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    return calendar
  }

  /// The local day containing `date` in `timeZone` (Gregorian, whatever the phone's calendar setting).
  public static func localDay(_ date: Date, in timeZone: TimeZone) -> LocalDay {
    LocalDay(date, calendar: gregorian(timeZone))
  }

  /// §9 "ISO week start in local time": the Monday of the week that contains `date` in the user's time zone.
  public static func start(containing date: Date, in timeZone: TimeZone) -> LocalDay {
    localDay(date, in: timeZone).isoWeekStart
  }

  /// `week_start` must be a Monday (pgTAP / DB check `extract(isodow from week_start) = 1`).
  public static func isWeekStart(_ day: LocalDay) -> Bool {
    day.isValidDate && day.isoWeekday == 1
  }

  /// The Monday before `week`.
  public static func previous(_ week: LocalDay) -> LocalDay { week.adding(days: -7) }

  /// The server's time zone: `squad_today()` is the Europe/Zurich date.
  static let serverTimeZone = TimeZone(identifier: "Europe/Zurich") ?? TimeZone(secondsFromGMT: 3600)!

  /// The week `squad_overview()` calls "this week" (`checked_in`): the ISO week of the Zurich date.
  public static func serverWeekStart(at now: Date) -> LocalDay { start(containing: now, in: serverTimeZone) }

  /// SQ-6: the weeks the server accepts against `now()`, mirroring `squad_checkin`
  /// (`p_week_start - 1 <= today <= p_week_start + 7`, today = the Zurich date):
  /// the ISO weeks of the Zurich dates `today − 1`, `today` and `today + 1` (day arithmetic, not ±24 h instants).
  /// Every time zone's local date is within one day of the Zurich date, so the user's own local week is always in
  /// this set (tests prove it).
  public static func serverAcceptedWeekStarts(at now: Date) -> Set<LocalDay> {
    let today = localDay(now, in: serverTimeZone)
    return Set([-1, 0, 1].map { today.adding(days: $0).isoWeekStart })
  }

  /// SQ-6: the client sends only its own current local week, and only when the server window accepts it.
  public static func isAcceptedByServer(_ weekStart: LocalDay, at now: Date) -> Bool {
    isWeekStart(weekStart) && serverAcceptedWeekStarts(at: now).contains(weekStart)
  }
}
