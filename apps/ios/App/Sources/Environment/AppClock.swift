import Foundation

/// Wall clock + monotonic uptime + boot ID + calendar, injected so rules get explicit time (UngoonCore never calls
/// `Date()`).
protocol AppClock {
  var now: Date { get }
  /// Seconds since boot **including sleep** (monotonic), for `TimeReference` (SC-6). Nil when unknown.
  var uptime: TimeInterval? { get }
  /// Boot session ID, so `TimeReference` can tell a reboot apart from a long uptime. Nil when unknown.
  var bootID: String? { get }
  var calendar: Calendar { get }
}

struct SystemClock: AppClock {
  var now: Date { Date() }
  /// `CLOCK_MONOTONIC` on Darwin keeps counting while the device sleeps (`ProcessInfo.systemUptime` does not,
  /// which would make trusted time lag real time on a phone that sleeps most of the day).
  var uptime: TimeInterval? {
    TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1_000_000_000
  }
  var bootID: String? { Self.bootSessionID }
  var calendar: Calendar { Calendar.current }

  /// `kern.bootsessionuuid`: changes on every boot. Read once per process.
  static let bootSessionID: String? = {
    var size = 0
    guard sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0) == 0, size > 0 else {
      return nil
    }
    var buffer = [UInt8](repeating: 0, count: size)
    guard sysctlbyname("kern.bootsessionuuid", &buffer, &size, nil, 0) == 0 else { return nil }
    let text = String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
    return text.isEmpty ? nil : text
  }()
}

/// Settable clock for previews and tests. Default: Wed 3 Dec 2026, 14:02, Europe/Zurich.
final class FixedClock: AppClock {
  var now: Date
  var calendar: Calendar
  var uptime: TimeInterval? { nil }
  var bootID: String? { nil }

  init(
    now: Date = FixedClock.reference,
    timeZone: TimeZone = TimeZone(identifier: "Europe/Zurich") ?? .gmt
  ) {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    self.calendar = calendar
    self.now = now
  }

  func advance(by seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }

  /// 2026-12-03 13:02:00 UTC = 14:02 in Zurich.
  static let reference = Date(timeIntervalSince1970: 1_796_302_920)
}
