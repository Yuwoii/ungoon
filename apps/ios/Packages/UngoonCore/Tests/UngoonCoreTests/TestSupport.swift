import Foundation

@testable import UngoonCore

/// Fixed calendars and dates: tests never use `Date()`.
enum TS {
  static let zurich = "Europe/Zurich"

  static func calendar(_ identifier: String = zurich) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: identifier)!
    return calendar
  }

  static func date(
    _ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0,
    tz: String = zurich
  ) -> Date {
    calendar(tz).date(
      from: DateComponents(
        year: year, month: month, day: day, hour: hour, minute: minute, second: second))!
  }

  /// 2026-12-03 10:00 Zurich, a Thursday.
  static let now = date(2026, 12, 3, 10)
  static let cal = calendar()

  static func minutes(_ value: Double) -> TimeInterval { value * 60 }
  static func hours(_ value: Double) -> TimeInterval { value * 3600 }

  static func targets(apps: Int = 3, categories: Int = 1, web: Int = 0, tag: UInt8 = 1)
    -> ShieldTargetSet
  {
    ShieldTargetSet(
      opaque: Data([tag, UInt8(apps), UInt8(categories), UInt8(web)]),
      counts: TargetCounts(applications: apps, categories: categories, webDomains: web))
  }

  static func module(
    _ slot: ModuleSlot, level: Level? = nil, lock: LockPeriod? = nil, schedule: Schedule = .always,
    targets: ShieldTargetSet? = nil
  ) -> Module {
    Module(
      id: slot, level: level, schedule: schedule, targets: targets ?? Self.targets(),
      lockPeriod: lock)
  }

  static func lock(days: Int, from start: Date = now) -> LockPeriod {
    try! LockPeriod.make(start: start, days: days, calendar: cal)
  }
}
