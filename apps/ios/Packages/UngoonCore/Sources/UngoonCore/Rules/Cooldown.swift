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

/// LV-4: one running cooldown, with the leave-and-return rule.
///
/// - Time only counts while the user is on the shield (leaving pauses it, so leaving is never a shortcut).
/// - Return within 10 min of leaving → the remaining time continues.
/// - Return after more than 10 min → the cooldown restarts from zero at the **same step**.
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

  /// The user left the shield.
  public mutating func leave(at now: Date) {
    guard runningSince != nil else { return }
    elapsedBeforeSegment = elapsed(at: now)
    runningSince = nil
    leftAt = now
  }

  /// The user came back.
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
