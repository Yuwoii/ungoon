import Foundation

/// Day of the week, numbered like `Calendar.component(.weekday)` (1 = Sunday … 7 = Saturday).
public enum Weekday: Int, Sendable, Codable, Hashable, CaseIterable, Comparable {
  case sunday = 1
  case monday, tuesday, wednesday, thursday, friday, saturday

  public static func < (lhs: Weekday, rhs: Weekday) -> Bool { lhs.rawValue < rhs.rawValue }

  /// The day before (Sunday → Saturday).
  public var previous: Weekday { Weekday(rawValue: rawValue == 1 ? 7 : rawValue - 1) ?? .saturday }

  public static let everyDay = Set(Weekday.allCases)
}

/// One schedule window (SC-1): weekdays + start and end as minutes after local midnight.
///
/// - `startMinute` in 0..<1440, `endMinute` in 0...1440, `start != end`.
/// - `end > start`: the window lies inside the start day.
/// - `end < start`: the window crosses midnight (22:00–07:00) and runs into the next day; `weekdays` name the day it
///   *starts* on.
/// - Minutes are wall-clock minutes (`hour * 60 + minute`), so a window keeps its local times across DST.
public struct ScheduleWindow: Sendable, Codable, Hashable {
  public var weekdays: Set<Weekday>
  public var startMinute: Int
  public var endMinute: Int

  public init(weekdays: Set<Weekday>, startMinute: Int, endMinute: Int) {
    self.weekdays = weekdays
    self.startMinute = startMinute
    self.endMinute = endMinute
  }

  public var crossesMidnight: Bool { endMinute < startMinute }

  public var isValid: Bool {
    !weekdays.isEmpty && (0..<1440).contains(startMinute) && (0...1440).contains(endMinute)
      && startMinute != endMinute
  }

  /// Whether a wall-clock (weekday, minute of day) is inside this window.
  public func contains(weekday: Weekday, minuteOfDay minute: Int) -> Bool {
    if crossesMidnight {
      return (weekdays.contains(weekday) && minute >= startMinute)
        || (weekdays.contains(weekday.previous) && minute < endMinute)
    }
    return weekdays.contains(weekday) && minute >= startMinute && minute < endMinute
  }
}

/// A module's schedule (SC-1, SC-2). New modules are `.always` (SC-2).
public enum Schedule: Sendable, Codable, Hashable {
  /// 00:00–24:00 every day (SC-2 default).
  case always
  /// 1 … `RuleConstants.maxScheduleWindows` windows; the module is active inside any of them.
  case windows([ScheduleWindow])

  public var isValid: Bool {
    switch self {
    case .always: true
    case .windows(let list):
      !list.isEmpty && list.count <= RuleConstants.maxScheduleWindows && list.allSatisfy(\.isValid)
    }
  }

  /// Whether the module is active at `date` in `calendar.timeZone` (SC-1).
  public func isActive(at date: Date, calendar: Calendar) -> Bool {
    switch self {
    case .always: return true
    case .windows(let list):
      let parts = calendar.dateComponents([.weekday, .hour, .minute], from: date)
      guard let weekday = Weekday(rawValue: parts.weekday ?? 1) else { return false }
      let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
      return list.contains { $0.contains(weekday: weekday, minuteOfDay: minute) }
    }
  }

  /// Weekly coverage as a bitmap of 7 × 1440 wall-clock minutes (index = (weekday − 1) × 1440 + minute).
  public var weeklyCoverage: [Bool] {
    var bits = [Bool](repeating: false, count: 7 * 1440)
    for day in Weekday.allCases {
      for minute in 0..<1440 {
        let covered: Bool
        switch self {
        case .always: covered = true
        case .windows(let list):
          covered = list.contains { $0.contains(weekday: day, minuteOfDay: minute) }
        }
        bits[(day.rawValue - 1) * 1440 + minute] = covered
      }
    }
    return bits
  }

  /// LV-9/LV-10: `true` when `other` covers every minute this schedule covers (so moving to `other` is not a
  /// weakening). A schedule that drops any covered minute is narrower = weakening (SC-2).
  public func isCovered(by other: Schedule) -> Bool {
    if case .always = other { return true }
    let mine = weeklyCoverage
    let theirs = other.weeklyCoverage
    for index in mine.indices where mine[index] && !theirs[index] { return false }
    return true
  }
}
