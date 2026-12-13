import Foundation

/// SQ-7 / D6: the squad streak = consecutive ISO weeks in which every required member did the Weekly check-in.
///
/// Mirrors the server columns `squads.streak_weeks`, `best_streak_weeks`, `last_complete_week` (no streak cron: the
/// value changes in the same transaction as an answer, a leave or a remove). The inputs are weeks and member ids
/// only: there is no relapse, reset, unlock or module input, so **a relapse can never break it** by construction.
public struct SquadStreak: Sendable, Codable, Hashable {
  public private(set) var streakWeeks: Int
  public private(set) var bestStreakWeeks: Int
  /// The Monday of the last completed week, nil if none yet.
  public private(set) var lastCompleteWeek: LocalDay?

  public init(streakWeeks: Int = 0, bestStreakWeeks: Int = 0, lastCompleteWeek: LocalDay? = nil) {
    let range = 0...SquadLimits.maxStreakWeeks
    let current = min(max(streakWeeks, range.lowerBound), range.upperBound)
    self.streakWeeks = current
    self.bestStreakWeeks = min(max(bestStreakWeeks, current), range.upperBound)
    self.lastCompleteWeek = lastCompleteWeek
  }

  /// Records `week` as complete. Returns the new count when it changed (= one `squad_week_complete` push per
  /// member with this `week_count`), nil when nothing changed: the same week again (idempotent per
  /// `(squad, week)`), an older week, or a day that is not a Monday.
  ///
  /// The count continues when the previous Monday was the last complete week, else it restarts at 1.
  @discardableResult
  public mutating func recordComplete(week: LocalDay) -> Int? {
    guard SquadWeek.isWeekStart(week) else { return nil }
    if let last = lastCompleteWeek, week <= last { return nil }
    let continues = lastCompleteWeek == SquadWeek.previous(week)
    streakWeeks = min(continues ? streakWeeks + 1 : 1, SquadLimits.maxStreakWeeks)
    bestStreakWeeks = max(bestStreakWeeks, streakWeeks)
    lastCompleteWeek = week
    return streakWeeks
  }

  /// D6: Forming → Active again in `currentWeek`. If a streak exists, the Forming weeks are frozen by moving
  /// `last_complete_week` to the previous Monday (never backwards: a week already completed stays completed, so it
  /// cannot be counted twice).
  public mutating func resumeAfterForming(currentWeek: LocalDay) {
    guard streakWeeks > 0 else { return }
    let previous = SquadWeek.previous(currentWeek)
    if let last = lastCompleteWeek, last >= previous { return }
    lastCompleteWeek = previous
  }

  /// D6 reader: the shown value is 0 once a week was missed (`last_complete_week` before the previous Monday).
  /// The current week, still running, never breaks it. Nil while Forming (stats are null then, §7).
  public func displayed(currentWeek: LocalDay, phase: SquadPhase) -> Int? {
    guard phase == .active else { return nil }
    guard let last = lastCompleteWeek, last >= SquadWeek.previous(currentWeek) else { return 0 }
    return streakWeeks
  }
}

/// SQ-7: who must answer for a week to complete.
public enum SquadStreakRules {
  /// Members who were in the squad since that Monday: joined in an earlier week. Members who joined during `week`
  /// are exempt for it.
  ///
  /// **Founding week (spec gap, proposed):** when nobody predates `week` (the squad formed and reached 3 members in
  /// that same week, "Active from the current week", SQ-4), every current member is required, so the first week can
  /// count but is never complete with nobody answering.
  public static func requiredMembers(for week: LocalDay, members: [SquadMember]) -> Set<UUID> {
    let earlier = Set(members.filter { $0.joinedWeek < week }.map(\.userID))
    return earlier.isEmpty ? Set(members.map(\.userID)) : earlier
  }

  /// SQ-7: the week is complete when the squad is Active (≥ 3 members right now) and every required member has a
  /// check-in for it. Check-ins of people no longer in the squad do not count (leave deletes them).
  /// Re-run after a leave or remove: a leave can complete a week (D6), unless it drops the squad to Forming.
  public static func isComplete(
    week: LocalDay, members: [SquadMember], checkedIn: Set<UUID>
  ) -> Bool {
    guard SquadWeek.isWeekStart(week),
      SquadRules.phase(memberCount: members.count) == .active
    else { return false }
    let required = requiredMembers(for: week, members: members)
    return !required.isEmpty && required.isSubset(of: checkedIn)
  }

  /// Convenience: evaluate `week` and fold it into `streak`. Returns the `week_count` for the push, if any.
  @discardableResult
  public static func evaluate(
    _ streak: inout SquadStreak, week: LocalDay, members: [SquadMember], checkedIn: Set<UUID>
  ) -> Int? {
    guard isComplete(week: week, members: members, checkedIn: checkedIn) else { return nil }
    return streak.recordComplete(week: week)
  }
}
