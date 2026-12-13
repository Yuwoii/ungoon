import Foundation
import Testing

@testable import UngoonCore

@Suite("Squads SQ-7, D6: weekly squad streak")
struct SquadStreakTests {
  static func week(_ n: Int) -> LocalDay { SQ.thisWeek.adding(days: 7 * n) }
  static func ids(_ list: UInt8...) -> Set<UUID> { Set(list.map(SQ.id)) }

  @Test func SQ7_incrementsOncePerWeek() {
    var streak = SquadStreak()
    #expect(streak.recordComplete(week: Self.week(0)) == 1)
    #expect(streak.recordComplete(week: Self.week(0)) == nil)  // idempotent per (squad, week)
    #expect(streak.streakWeeks == 1)
    #expect(streak.recordComplete(week: Self.week(1)) == 2)
    #expect(streak.recordComplete(week: Self.week(2)) == 3)
    #expect(streak.bestStreakWeeks == 3)
    #expect(streak.lastCompleteWeek == Self.week(2))
  }

  @Test func SQ7_olderWeeksAndNonMondaysAreIgnored() {
    var streak = SquadStreak()
    streak.recordComplete(week: Self.week(2))
    #expect(streak.recordComplete(week: Self.week(1)) == nil)
    #expect(streak.recordComplete(week: Self.week(3).adding(days: 1)) == nil)
    #expect(streak.streakWeeks == 1)
  }

  @Test func D6_missedWeekRestartsAtOneAndKeepsBest() {
    var streak = SquadStreak()
    for n in 0..<4 { streak.recordComplete(week: Self.week(n)) }
    #expect(streak.recordComplete(week: Self.week(5)) == 1)  // week 4 missed
    #expect(streak.bestStreakWeeks == 4)
  }

  @Test func D6_readerShowsZeroAfterAMissedWeek() {
    var streak = SquadStreak()
    streak.recordComplete(week: Self.week(0))
    streak.recordComplete(week: Self.week(1))
    // Current week 2, still running: last week complete → shown.
    #expect(streak.displayed(currentWeek: Self.week(2), phase: .active) == 2)
    #expect(streak.displayed(currentWeek: Self.week(1), phase: .active) == 2)
    // Week 2 ended incomplete: in week 3 the reader shows 0 although the column still says 2.
    #expect(streak.displayed(currentWeek: Self.week(3), phase: .active) == 0)
    #expect(streak.streakWeeks == 2)
    #expect(SquadStreak().displayed(currentWeek: Self.week(0), phase: .active) == 0)
    #expect(streak.displayed(currentWeek: Self.week(2), phase: .forming) == nil)
  }

  @Test func D6_formingFreezesTheStreak() {
    var streak = SquadStreak()
    streak.recordComplete(week: Self.week(0))
    streak.recordComplete(week: Self.week(1))
    // Weeks 2–4 Forming (someone left), Active again in week 5.
    streak.resumeAfterForming(currentWeek: Self.week(5))
    #expect(streak.lastCompleteWeek == Self.week(4))
    #expect(streak.displayed(currentWeek: Self.week(5), phase: .active) == 2)
    #expect(streak.recordComplete(week: Self.week(5)) == 3)
  }

  @Test func D6_resumeInTheSameWeekNeverCountsTwice() {
    var streak = SquadStreak()
    streak.recordComplete(week: Self.week(0))
    // Completed this week, dropped to Forming and back to Active in the same week.
    streak.resumeAfterForming(currentWeek: Self.week(0))
    #expect(streak.lastCompleteWeek == Self.week(0))
    #expect(streak.recordComplete(week: Self.week(0)) == nil)
    // Resuming with no streak changes nothing.
    var empty = SquadStreak()
    empty.resumeAfterForming(currentWeek: Self.week(3))
    #expect(empty.lastCompleteWeek == nil)
  }

  @Test func boundsAreClamped() {
    var streak = SquadStreak(
      streakWeeks: 5300, bestStreakWeeks: 5300, lastCompleteWeek: Self.week(0))
    #expect(streak.recordComplete(week: Self.week(1)) == 5300)
    let odd = SquadStreak(streakWeeks: 10, bestStreakWeeks: 3)
    #expect(odd.bestStreakWeeks == 10)
    #expect(SquadStreak(streakWeeks: -4).streakWeeks == 0)
  }

  @Test func streakAcrossNewYearAndDST() {
    var streak = SquadStreak()
    let lastOf2026 = SQ.day(2026, 12, 28)
    streak.recordComplete(week: SQ.day(2026, 12, 21))
    #expect(streak.recordComplete(week: lastOf2026) == 2)
    #expect(streak.recordComplete(week: SQ.day(2027, 1, 4)) == 3)
    var dst = SquadStreak()
    dst.recordComplete(week: SQ.day(2026, 10, 19))
    #expect(dst.recordComplete(week: SQ.day(2026, 10, 26)) == 2)
  }

  // MARK: Who must answer

  @Test func SQ7_everyoneInSinceMondayMustAnswer() {
    let members = SQ.squad(4)
    let week = SQ.thisWeek
    #expect(
      !SquadStreakRules.isComplete(week: week, members: members, checkedIn: Self.ids(1, 2, 3)))
    #expect(
      SquadStreakRules.isComplete(week: week, members: members, checkedIn: Self.ids(1, 2, 3, 4)))
  }

  @Test func SQ7_memberWhoJoinedThisWeekIsExempt() {
    var members = SQ.squad(3)
    members.append(SQ.member(4, joinedWeek: SQ.thisWeek))
    #expect(
      SquadStreakRules.requiredMembers(for: SQ.thisWeek, members: members) == Self.ids(1, 2, 3))
    #expect(
      SquadStreakRules.isComplete(week: SQ.thisWeek, members: members, checkedIn: Self.ids(1, 2, 3))
    )
    // Next week they count.
    let next = SQ.thisWeek.adding(days: 7)
    #expect(
      !SquadStreakRules.isComplete(week: next, members: members, checkedIn: Self.ids(1, 2, 3)))
  }

  @Test func SQ7_joinOnMondayMorningIsStillDuringTheWeek() {
    var members = SQ.squad(3)
    members.append(
      SquadMember(
        userID: SQ.id(4), role: .member, joinedAt: SQ.thisWeek.start(in: TS.cal)!,
        joinedWeek: SquadWeek.start(containing: SQ.thisWeek.start(in: TS.cal)!, in: SQ.zurich)))
    #expect(
      !SquadStreakRules.requiredMembers(for: SQ.thisWeek, members: members).contains(SQ.id(4)))
  }

  @Test func SQ4_twoToThreeMembers() {
    // Forming squad of 2 since two weeks; the third joins this week → Active, the two founders must answer.
    var members = SQ.squad(2)
    #expect(
      !SquadStreakRules.isComplete(week: SQ.thisWeek, members: members, checkedIn: Self.ids(1, 2)))
    members.append(SQ.member(3, joinedWeek: SQ.thisWeek))
    #expect(
      SquadStreakRules.isComplete(week: SQ.thisWeek, members: members, checkedIn: Self.ids(1, 2)))
  }

  @Test func SQ4_foundingWeekNeedsEveryone() {
    // All three joined this week (proposed rule for the spec gap): everyone is required, nobody → never complete.
    let members = SQ.squad(3, joinedWeek: SQ.thisWeek)
    #expect(
      SquadStreakRules.requiredMembers(for: SQ.thisWeek, members: members) == Self.ids(1, 2, 3))
    #expect(!SquadStreakRules.isComplete(week: SQ.thisWeek, members: members, checkedIn: []))
    #expect(
      !SquadStreakRules.isComplete(week: SQ.thisWeek, members: members, checkedIn: Self.ids(1, 2)))
    #expect(
      SquadStreakRules.isComplete(week: SQ.thisWeek, members: members, checkedIn: Self.ids(1, 2, 3))
    )
  }

  @Test func D6_leaveCanCompleteTheWeek() {
    var members = SQ.squad(4)
    var streak = SquadStreak()
    #expect(
      SquadStreakRules.evaluate(
        &streak, week: SQ.thisWeek, members: members, checkedIn: Self.ids(1, 2, 3)) == nil)
    members.removeAll { $0.userID == SQ.id(4) }  // the only missing member leaves (or is removed)
    #expect(
      SquadStreakRules.evaluate(
        &streak, week: SQ.thisWeek, members: members, checkedIn: Self.ids(1, 2, 3)) == 1)
  }

  @Test func leaveToFormingNeverCompletes() {
    var members = SQ.squad(3)
    members.removeAll { $0.userID == SQ.id(3) }
    #expect(
      !SquadStreakRules.isComplete(
        week: SQ.thisWeek, members: members, checkedIn: Self.ids(1, 2, 3)))
  }

  @Test func checkInsOfFormerMembersDoNotCount() {
    let members = SQ.squad(3)
    #expect(
      !SquadStreakRules.isComplete(
        week: SQ.thisWeek, members: members, checkedIn: Self.ids(1, 2, 9)))
  }

  @Test func relapseCannotBreakTheSquadStreak() {
    // The rule has no relapse/reset/module input at all: the same members and check-ins give the same result
    // whatever happens to anyone's own streak. Proven by the API: evaluate takes weeks and account ids only.
    var streak = SquadStreak()
    let members = SQ.squad(3)
    for n in 0..<3 {
      #expect(
        SquadStreakRules.evaluate(
          &streak, week: Self.week(n), members: members, checkedIn: Self.ids(1, 2, 3)) == n + 1)
    }
  }
}
