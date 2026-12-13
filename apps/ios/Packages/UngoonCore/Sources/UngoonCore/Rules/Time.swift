import Foundation

/// A local calendar day (SC-4). Days are computed in the device's *current* time zone through an injected
/// `Calendar`; rules never call `Date()` themselves.
public struct LocalDay: Sendable, Codable, Hashable, Comparable, CustomStringConvertible {
  public let year: Int
  public let month: Int
  public let day: Int

  public init(year: Int, month: Int, day: Int) {
    self.year = year
    self.month = month
    self.day = day
  }

  /// The local day containing `date` in `calendar.timeZone`.
  public init(_ date: Date, calendar: Calendar) {
    let parts = calendar.dateComponents([.year, .month, .day], from: date)
    self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
  }

  public static func < (lhs: LocalDay, rhs: LocalDay) -> Bool {
    (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
  }

  /// `yyyy-MM-dd`, the only day format that may reach the backend (ST-3).
  public var description: String {
    func pad(_ value: Int, _ width: Int) -> String {
      let text = String(value)
      return String(repeating: "0", count: max(0, width - text.count)) + text
    }
    return "\(pad(year, 4))-\(pad(month, 2))-\(pad(day, 2))"
  }

  /// Local midnight that starts this day.
  public func start(in calendar: Calendar) -> Date? {
    calendar.date(from: DateComponents(year: year, month: month, day: day))
  }

  /// The day after this one (calendar arithmetic, DST-safe).
  public func next(in calendar: Calendar) -> LocalDay {
    guard let start = start(in: calendar),
      let noon = calendar.date(byAdding: .hour, value: 12, to: start),
      let tomorrow = calendar.date(byAdding: .day, value: 1, to: noon)
    else { return self }
    return LocalDay(tomorrow, calendar: calendar)
  }

  /// The day before this one (calendar arithmetic, DST-safe).
  public func previous(in calendar: Calendar) -> LocalDay {
    guard let start = start(in: calendar),
      let noon = calendar.date(byAdding: .hour, value: 12, to: start),
      let yesterday = calendar.date(byAdding: .day, value: -1, to: noon)
    else { return self }
    return LocalDay(yesterday, calendar: calendar)
  }
}

/// Trusted clock against clock tampering (SC-6, LV-8, architecture §5.4).
///
/// Rule (**Proposed — owner to confirm**, PRD LV-8/SC-6):
/// - The reference keeps one **anchor**: a trusted time paired with the device's monotonic clock reading (seconds
///   since boot, counting sleep) and the boot session ID at that moment.
/// - **Same boot:** `trustedNow = anchor.time + (uptimeNow − anchor.uptime)`. The wall clock is ignored, so moving it
///   forward or back changes nothing; trusted time always keeps moving at real speed (it never freezes).
/// - **After a reboot:** at least `uptimeNow` seconds have passed since the anchor, but how long the device was off
///   is unknown. Trusted time is `anchor.time + uptimeNow`; a forward wall-clock jump is **not** accepted until a
///   trusted time source confirms it (`recordServerTime`: the backend's server time or an HTTPS `Date` header from
///   the project's own endpoint, which needs no account). Until then locks last longer and days close later than
///   real time — the fail-safe direction. `needsTimeConfirmation` tells the app when to fetch one.
/// - **No anchor yet** (first launch): the device clock is used as-is and becomes the first anchor on `observe`.
/// - **No monotonic reading** (`uptime == nil`, only in previews/tests): the device clock is used as-is (no
///   protection, but no freezing either). Production clocks always supply one.
/// - Server time is authoritative in both directions: `recordServerTime` replaces the anchor.
public struct TimeReference: Sendable, Codable, Equatable {
  public struct Anchor: Sendable, Codable, Equatable {
    /// Trusted time at the moment of `uptime`.
    public let time: Date
    /// Monotonic seconds since boot (including sleep) at that moment.
    public let uptime: TimeInterval
    /// Boot session ID (Darwin `kern.bootsessionuuid`), if known.
    public let bootID: String?
    /// The anchor came from a trusted server, not from the device clock.
    public let isServerTime: Bool

    public init(time: Date, uptime: TimeInterval, bootID: String?, isServerTime: Bool) {
      self.time = time
      self.uptime = uptime
      self.bootID = bootID
      self.isServerTime = isServerTime
    }
  }

  /// A device clock this far ahead of trusted time asks for confirmation (architecture §5.4: 2 min).
  public static let confirmationToleranceSeconds: TimeInterval = 120

  public private(set) var anchor: Anchor?

  public init(anchor: Anchor? = nil) {
    self.anchor = anchor
  }

  private static func isSameBoot(_ anchor: Anchor, uptime: TimeInterval, bootID: String?) -> Bool {
    if let then = anchor.bootID, let now = bootID, then != now { return false }
    return uptime >= anchor.uptime
  }

  /// The time the rules should use. `uptime` = monotonic seconds since boot including sleep (nil if unknown).
  public func trustedNow(deviceNow: Date, uptime: TimeInterval?, bootID: String? = nil) -> Date {
    guard let uptime, let anchor else { return deviceNow }
    if Self.isSameBoot(anchor, uptime: uptime, bootID: bootID) {
      return anchor.time.addingTimeInterval(uptime - anchor.uptime)
    }
    // Rebooted: only the time since boot is known for sure (fail-safe until confirmed).
    return anchor.time.addingTimeInterval(max(0, uptime))
  }

  /// Device clock minus trusted time (positive = device clock ahead).
  public func deviceClockOffset(deviceNow: Date, uptime: TimeInterval?, bootID: String? = nil)
    -> TimeInterval
  {
    deviceNow.timeIntervalSince(trustedNow(deviceNow: deviceNow, uptime: uptime, bootID: bootID))
  }

  /// The device clock is more than 2 min ahead of trusted time (after a reboot, or a manual change): the app
  /// should fetch a trusted time and call `recordServerTime`. A clock that is behind needs nothing.
  public func needsTimeConfirmation(deviceNow: Date, uptime: TimeInterval?, bootID: String? = nil)
    -> Bool
  {
    deviceClockOffset(deviceNow: deviceNow, uptime: uptime, bootID: bootID)
      > Self.confirmationToleranceSeconds
  }

  /// Call on every launch / foreground / monitor callback. Creates the first anchor, or re-anchors after a reboot
  /// (keeping the fail-safe trusted time). Within one boot it changes nothing.
  public mutating func observe(deviceNow: Date, uptime: TimeInterval?, bootID: String? = nil) {
    guard let uptime else { return }
    if let anchor, Self.isSameBoot(anchor, uptime: uptime, bootID: bootID) { return }
    anchor = Anchor(
      time: trustedNow(deviceNow: deviceNow, uptime: uptime, bootID: bootID), uptime: uptime,
      bootID: bootID, isServerTime: false)
  }

  /// Records a trusted server time with the monotonic reading at that moment. Replaces the anchor in either
  /// direction (the server is authoritative).
  public mutating func recordServerTime(
    _ serverTime: Date, uptime: TimeInterval, bootID: String? = nil
  ) {
    anchor = Anchor(time: serverTime, uptime: uptime, bootID: bootID, isServerTime: true)
  }
}
