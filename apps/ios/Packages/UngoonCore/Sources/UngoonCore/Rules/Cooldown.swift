import Foundation

/// LV-4: the Commit cooldown formula.
///
/// `cooldown(n) = min(base × 2ⁿ, cap)` seconds, where `n` is the 0-based index of the open within the current
/// local day. Defaults base 30 s, cap 15 min: 30 s, 1 min, 2 min, 4 min, 8 min, 15 min, 15 min, …
/// `n` resets to 0 at local midnight (SC-4) — never earlier, even if the clock is set back (SC-6).
public enum CommitCooldown {
  public static func cooldown(
    forOpenIndex index: Int,
    base: Int = RuleConstants.commitCooldownBaseSeconds,
    cap: Int = RuleConstants.commitCooldownCapSeconds
  ) -> Int {
    let step = max(0, index)
    var value = max(0, base)
    for _ in 0..<min(step, 40) {
      value *= RuleConstants.commitCooldownGrowth
      if value >= cap { return cap }
    }
    return min(value, cap)
  }

  public static func cooldown(forOpenIndex index: Int, settings: CommitSettings) -> Int {
    cooldown(
      forOpenIndex: index, base: settings.cooldownBaseSeconds, cap: settings.cooldownCapSeconds)
  }
}

/// LV-4: one running cooldown, with the leave-and-return rule (S6-Cooling, Improvement Round 1 Step 1).
///
/// - Time only counts while **Ungoon is in front** (the wait runs in the app since Step 1, not on the shield). The
///   app calls `leave(at:)` when it goes to the background and `resume(at:)` when it is active again, so leaving is
///   never a shortcut.
/// - Back within `RuleConstants.commitCooldownResumeWindowSeconds` (10 min) of leaving, inclusive → the remaining time
///   continues.
/// - Back after more than 10 min → the cooldown restarts from zero at the **same step** (same duration).
/// - Durations come from `CommitCooldown`: first open of the day 30 s, then 1, 2, 4, 8 and 15 min (all
///   `RuleConstants`).
public struct CooldownRun: Sendable, Codable, Hashable {
  /// Index of the open this cooldown gates (LV-4 `n`).
  public let step: Int
  /// Full length in seconds.
  public let duration: Int
  /// Seconds already waited before the current running segment.
  public private(set) var elapsedBeforeSegment: TimeInterval
  /// Start of the running segment; nil while the user is away.
  public private(set) var runningSince: Date?
  /// When the user left (nil while running).
  public private(set) var leftAt: Date?

  public init(step: Int, duration: Int, startedAt: Date) {
    self.step = step
    self.duration = duration
    self.elapsedBeforeSegment = 0
    self.runningSince = startedAt
    self.leftAt = nil
  }

  public func elapsed(at now: Date) -> TimeInterval {
    guard let since = runningSince else { return elapsedBeforeSegment }
    return elapsedBeforeSegment + max(0, now.timeIntervalSince(since))
  }

  /// Whole seconds left (rounded up), never negative.
  public func remainingSeconds(at now: Date) -> Int {
    let left = TimeInterval(duration) - elapsed(at: now)
    return left <= 0 ? 0 : Int(left.rounded(.up))
  }

  public func isFinished(at now: Date) -> Bool { remainingSeconds(at: now) == 0 }

  /// The count is running (Ungoon is in front).
  public var isRunning: Bool { runningSince != nil }

  /// Whether coming back at `now` would restart the wait (away for more than 10 min). False while running.
  public func restartsOnReturn(at now: Date) -> Bool {
    guard runningSince == nil, let left = leftAt else { return false }
    return now.timeIntervalSince(left)
      > TimeInterval(RuleConstants.commitCooldownResumeWindowSeconds)
  }

  /// S6-Cooling "Ready at 14:03": when the wait ends if Ungoon stays in front from `now` on.
  public func readyAt(ifInFrontFrom now: Date) -> Date {
    var copy = self
    copy.resume(at: now)
    return now.addingTimeInterval(TimeInterval(copy.remainingSeconds(at: now)))
  }

  /// Ungoon left the front (background, or the user switched apps).
  public mutating func leave(at now: Date) {
    guard runningSince != nil else { return }
    elapsedBeforeSegment = elapsed(at: now)
    runningSince = nil
    leftAt = now
  }

  /// Ungoon is in front again.
  public mutating func resume(at now: Date) {
    guard runningSince == nil else { return }
    if let left = leftAt,
      now.timeIntervalSince(left) > TimeInterval(RuleConstants.commitCooldownResumeWindowSeconds)
    {
      elapsedBeforeSegment = 0
    }
    runningSince = now
    leftAt = nil
  }
}
