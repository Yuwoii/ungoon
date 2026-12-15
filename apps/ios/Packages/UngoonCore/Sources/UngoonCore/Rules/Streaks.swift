import Foundation

/// How one closed local day counts for a module's streak (ST-1, ST-2, ST-6).
public enum DayOutcome: String, Sendable, Codable, Hashable, CaseIterable {
  /// Rules kept.
  case clean
  /// ST-2: Lockdown day with a partner-approved unlock — counts like clean, shown with a marker.
  case assisted
  /// Rules broken: resets the current streak.
  case broken
  /// ST-1: module off all day (or no record for that day) — neither counts nor breaks.
  case frozen

  public var countsTowardStreak: Bool { self == .clean || self == .assisted }
}

/// ST-2 / ST-5 clean-day rules (**Proposed — owner to confirm**, PRD ST-2/ST-5). Pure function over a day's usage.
///
/// 1. Module not enabled at any point that day → `frozen` (ST-1).
/// 2. Authorisation revoked that day → `broken` for every enabled module (ST-5). A silence alert alone does not
///    reset (ST-5) — it never reaches this function.
/// 3. The day is judged by the **strictest** level the module held that day (ST-2):
///    - Nudge: broken if the open cap was reached, else clean.
///    - Commit: broken if any allowance extension (LV-6) was used, else clean.
///    - Lockdown: broken if any target was opened without a partner grant (a bypass, or a Nudge/Commit open made
///      earlier that day before strengthening); otherwise `assisted` if a partner grant was applied, else clean.
public enum StreakRules {
  public static func outcome(for usage: DayUsage) -> DayOutcome {
    guard usage.wasEnabled else { return .frozen }
    if usage.authorizationRevoked { return .broken }
    switch usage.strictestLevel {
    case .nudge:
      return usage.nudgeCapReached ? .broken : .clean
    case .commit:
      return usage.commitExtensions > 0 ? .broken : .clean
    case .lockdown:
      let unassistedOpens = usage.lockdownBypasses + usage.nudgeOpens + usage.commitOpens
      if unassistedOpens > 0 { return .broken }
      return usage.approvedUnlocks > 0 ? .assisted : .clean
    }
  }
}

/// ST-1 / ST-6: one day of a module's history (device-only; the outcome never leaves the phone as such).
public struct StreakDay: Sendable, Codable, Hashable {
  public let day: LocalDay
  public let outcome: DayOutcome
  /// ST-6 / UR-6 (R2-5): the day's counts for M10. nil on days closed before R2-5 (decoded from older snapshots).
  public let detail: DayDetail?

  public init(day: LocalDay, outcome: DayOutcome, detail: DayDetail? = nil) {
    self.day = day
    self.outcome = outcome
    self.detail = detail
  }
}

/// ST-1: current and best streak.
public struct StreakSummary: Sendable, Codable, Hashable {
  public var current: Int
  public var best: Int
  public init(current: Int = 0, best: Int = 0) {
    self.current = current
    self.best = best
  }
}

/// ST-1 streak arithmetic.
///
/// - `clean` and `assisted` add 1; `broken` resets `current` to 0; `frozen` changes nothing.
/// - Days with no record (app not run, or calendar days skipped by an eastward time-zone jump, SC-4) are treated as
///   `frozen`: they neither count nor break.
/// - Duplicate records for one day merge to the worst outcome (broken > assisted > clean > frozen), so no day is
///   counted twice (SC-4).
public enum StreakCalculator {
  public static func summary(of days: [StreakDay]) -> StreakSummary {
    summary(of: days, from: StreakSummary())
  }

  /// R2-5: the summary of `days` continued from `baseline`, the fold of the older days the storage trim removed
  /// (`StreakHistoryBuilder.trim`), so a streak longer than the 90 stored days is never cut.
  public static func summary(of days: [StreakDay], from baseline: StreakSummary) -> StreakSummary {
    var merged: [LocalDay: DayOutcome] = [:]
    for entry in days {
      merged[entry.day] = worse(merged[entry.day], entry.outcome)
    }
    var summary = baseline
    for day in merged.keys.sorted() {
      summary = apply(merged[day] ?? .frozen, to: summary)
    }
    return summary
  }

  /// Incremental form: fold one more closed day into a summary.
  public static func apply(_ outcome: DayOutcome, to summary: StreakSummary) -> StreakSummary {
    var next = summary
    switch outcome {
    case .clean, .assisted:
      next.current += 1
      next.best = max(next.best, next.current)
    case .broken:
      next.current = 0
    case .frozen:
      break
    }
    return next
  }

  static func worse(_ lhs: DayOutcome?, _ rhs: DayOutcome) -> DayOutcome {
    guard let lhs else { return rhs }
    let rank: [DayOutcome: Int] = [.frozen: 0, .clean: 1, .assisted: 2, .broken: 3]
    return (rank[lhs] ?? 0) >= (rank[rhs] ?? 0) ? lhs : rhs
  }

  /// ST-6: the last `days` (default 90) entries for the calendar view, oldest first.
  public static func history(_ days: [StreakDay], last count: Int = RuleConstants.streakHistoryDays)
    -> [StreakDay]
  {
    Array(days.sorted { $0.day < $1.day }.suffix(count))
  }
}
