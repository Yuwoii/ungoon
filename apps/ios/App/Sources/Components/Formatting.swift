import Foundation

/// Date and duration text. Dates take the injected calendar so previews and tests are stable; `relative` is the
/// exception (it has no calendar-dependent output and follows the current locale).
enum Fmt {
  static func time(_ date: Date, _ calendar: Calendar) -> String {
    date.formatted(style(date: nil, time: .shortened, calendar))
  }

  static func day(_ date: Date, _ calendar: Calendar) -> String {
    date.formatted(style(date: .abbreviated, time: nil, calendar))
  }

  static func dayTime(_ date: Date, _ calendar: Calendar) -> String {
    date.formatted(style(date: .abbreviated, time: .shortened, calendar))
  }

  /// "3 March 2027": the month written out, for VoiceOver (the visible text uses `day`).
  static func dayLong(_ date: Date, _ calendar: Calendar) -> String {
    date.formatted(style(date: .long, time: nil, calendar))
  }

  /// "3 March 2027 at 14:00": `dayLong` with the time, for VoiceOver (the visible text uses `dayTime`).
  static func dayLongTime(_ date: Date, _ calendar: Calendar) -> String {
    date.formatted(style(date: .long, time: .shortened, calendar))
  }

  /// "18 h 40 min", "29 d 23 h" (at most two units).
  static func duration(seconds: Int) -> String {
    Duration.seconds(max(0, seconds)).formatted(
      .units(
        allowed: [.days, .hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
  }

  /// The user's own words in the language's quotation marks: “…” in English, «…» in German (Swiss style, as the
  /// rest of the German UI). The marks live in the String Catalog.
  static func quoted(_ text: String) -> String { String(localized: "“\(text)”") }

  /// "07:42" for the urge timer.
  static func clock(seconds: Int) -> String {
    let value = max(0, seconds)
    return String(format: "%02d:%02d", value / 60, value % 60)
  }

  /// "2 hours ago". Always past tense: a time at or after `now` (a check-in stamped by a clock that runs ahead
  /// of this phone's) reads "1 second ago", never "in 0 seconds" or "in 1 hour".
  static func relative(_ date: Date, now: Date) -> String {
    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .full
    return formatter.localizedString(for: min(date, now.addingTimeInterval(-1)), relativeTo: now)
  }

  private static func style(
    date: Date.FormatStyle.DateStyle?, time: Date.FormatStyle.TimeStyle?, _ calendar: Calendar
  ) -> Date.FormatStyle {
    Date.FormatStyle(date: date, time: time, calendar: calendar, timeZone: calendar.timeZone)
  }
}
