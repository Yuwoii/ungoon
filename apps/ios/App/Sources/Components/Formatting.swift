import Foundation

/// Date and duration text. Always takes the injected calendar so previews and tests are stable.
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

  /// "18 h 40 min", "29 d 23 h" (at most two units).
  static func duration(seconds: Int) -> String {
    Duration.seconds(max(0, seconds)).formatted(
      .units(
        allowed: [.days, .hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
  }

  /// "07:42" for the urge timer.
  static func clock(seconds: Int) -> String {
    let value = max(0, seconds)
    return String(format: "%02d:%02d", value / 60, value % 60)
  }

  /// "2 hours ago".
  static func relative(_ date: Date, now: Date) -> String {
    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .full
    return formatter.localizedString(for: date, relativeTo: now)
  }

  private static func style(
    date: Date.FormatStyle.DateStyle?, time: Date.FormatStyle.TimeStyle?, _ calendar: Calendar
  ) -> Date.FormatStyle {
    Date.FormatStyle(date: date, time: time, calendar: calendar, timeZone: calendar.timeZone)
  }
}
