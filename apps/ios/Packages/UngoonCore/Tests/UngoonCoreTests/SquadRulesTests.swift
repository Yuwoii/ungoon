import Foundation
import Testing

@testable import UngoonCore

enum SQ {
  static func id(_ n: UInt8) -> UUID {
    UUID(uuid: (n, 0, 0, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, n))
  }
  static func day(_ y: Int, _ m: Int, _ d: Int) -> LocalDay { LocalDay(year: y, month: m, day: d) }
  static let zurich = TimeZone(identifier: "Europe/Zurich")!
  /// Monday of the TS.now week (2026-11-30) and its neighbours.
  static let thisWeek = day(2026, 11, 30)
  static let lastWeek = day(2026, 11, 23)
  static let twoWeeksAgo = day(2026, 11, 16)

  static func member(
    _ n: UInt8, _ role: SquadRole = .member, joinedWeek: LocalDay = twoWeeksAgo, hour: Double = 0
  ) -> SquadMember {
    SquadMember(
      userID: id(n), role: role,
      joinedAt: joinedWeek.start(in: TS.cal)! + hour * 3600, joinedWeek: joinedWeek)
  }

  static func squad(_ count: Int, joinedWeek: LocalDay = twoWeeksAgo) -> [SquadMember] {
    (1...count).map {
      member(UInt8($0), $0 == 1 ? .owner : .member, joinedWeek: joinedWeek, hour: Double($0))
    }
  }
}

@Suite("Squads SQ-1…SQ-4, SQ-10, SQ-11: phase, invites, membership")
struct SquadMembershipTests {
  @Test(arguments: 0...8)
  func SQ4_formingBelowThreeActiveFromThree(count: Int) {
    #expect(SquadRules.phase(memberCount: count) == (count >= 3 ? .active : .forming))
    #expect(SquadRules.membersNeededToActivate(memberCount: count) == max(0, 3 - count))
  }

  @Test func SQ4_twoToThreeAndBack() {
    #expect(SquadRules.phase(memberCount: 2) == .forming)
    #expect(SquadRules.phase(memberCount: 3) == .active)
    #expect(SquadRules.phase(memberCount: 3 - 1) == .forming)  // a leave drops it back
  }

  @Test func phaseWireWordsAreTheProposedOnes() {
    #expect(SquadPhase.allCases.map(\.rawValue) == ["forming", "active"])
    #expect(SquadRole.allCases.map(\.rawValue) == ["owner", "member"])
    #expect(SquadWeekMood.allCases.map(\.rawValue) == ["good", "mixed", "rough"])
  }

  static func invites(open: Int = 0, used: Int = 0, expired: Int = 0) -> [SquadInviteStatus] {
    Array(repeating: SquadInviteStatus(expiresAt: TS.now + 3600), count: open)
      + Array(
        repeating: SquadInviteStatus(expiresAt: TS.now + 3600, usedAt: TS.now - 60), count: used)
      + Array(repeating: SquadInviteStatus(expiresAt: TS.now - 1), count: expired)
  }

  @Test func D2_maxThreeOpenCodes() throws {
    try SquadRules.canCreateInvite(memberCount: 1, invites: Self.invites(open: 2), now: TS.now)
    #expect(throws: SquadRefusal.tooManyOpenInvites) {
      try SquadRules.canCreateInvite(memberCount: 1, invites: Self.invites(open: 3), now: TS.now)
    }
    // Used and expired codes do not count as open.
    try SquadRules.canCreateInvite(
      memberCount: 1, invites: Self.invites(open: 2, used: 5, expired: 5), now: TS.now)
  }

  @Test func D2_membersPlusOpenCodesNeverExceedEight() throws {
    try SquadRules.canCreateInvite(memberCount: 5, invites: Self.invites(open: 2), now: TS.now)
    #expect(throws: SquadRefusal.squadFull) {
      try SquadRules.canCreateInvite(memberCount: 6, invites: Self.invites(open: 2), now: TS.now)
    }
    #expect(throws: SquadRefusal.squadFull) {
      try SquadRules.canCreateInvite(memberCount: 8, invites: [], now: TS.now)
    }
    try SquadRules.canCreateInvite(memberCount: 7, invites: Self.invites(expired: 3), now: TS.now)
    // Full wins over "too many codes" (K3-Full is the screen to show).
    #expect(throws: SquadRefusal.squadFull) {
      try SquadRules.canCreateInvite(memberCount: 5, invites: Self.invites(open: 3), now: TS.now)
    }
  }

  @Test func SQ2_codesAreSingleUseAndLive24Hours() {
    let created = TS.now
    let expiry = SquadRules.inviteExpiry(createdAt: created)
    #expect(expiry == created + 86_400)
    let code = SquadInviteStatus(expiresAt: expiry)
    #expect(code.isOpen(at: expiry - 1))
    #expect(!code.isOpen(at: expiry))
    #expect(!SquadInviteStatus(expiresAt: expiry, usedAt: created + 10).isOpen(at: created + 11))
  }

  @Test func SQ1_SQ3_oneSquadPerUser() throws {
    try SquadRules.canCreateSquad(isInSquad: false)
    try SquadRules.canStartJoin(isInSquad: false)
    #expect(throws: SquadRefusal.alreadyInSquad) { try SquadRules.canCreateSquad(isInSquad: true) }
    #expect(throws: SquadRefusal.alreadyInSquad) { try SquadRules.canStartJoin(isInSquad: true) }
  }

  @Test func D9_thirtyDayRejoinBar() {
    let removed = SQ.day(2026, 12, 1)
    #expect(SquadRules.isRejoinBarred(removedOn: removed, today: removed))
    #expect(SquadRules.isRejoinBarred(removedOn: removed, today: removed.adding(days: 29)))
    #expect(!SquadRules.isRejoinBarred(removedOn: removed, today: removed.adding(days: 30)))
  }

  @Test func SQ10_memberLeavingKeepsTheOwner() {
    let members = SQ.squad(4)
    #expect(SquadRules.ownerAfterLeave(of: members, leaving: SQ.id(3)) == SQ.id(1))
  }

  @Test func SQ10_ownerLeavingPromotesEarliestJoined() {
    var members = SQ.squad(4)
    // Member 4 joined a week earlier than everyone else.
    members[3] = SQ.member(4, joinedWeek: SQ.day(2026, 11, 9))
    #expect(SquadRules.ownerAfterLeave(of: members, leaving: SQ.id(1)) == SQ.id(4))
  }

  @Test func SQ10_promotionTieBreaksDeterministically() {
    let at = TS.now
    let members = [
      SquadMember(userID: SQ.id(1), role: .owner, joinedAt: at - 10, joinedWeek: SQ.thisWeek),
      SquadMember(userID: SQ.id(9), role: .member, joinedAt: at, joinedWeek: SQ.thisWeek),
      SquadMember(userID: SQ.id(5), role: .member, joinedAt: at, joinedWeek: SQ.thisWeek),
    ]
    #expect(SquadRules.ownerAfterLeave(of: members, leaving: SQ.id(1)) == SQ.id(5))
    #expect(SquadRules.ownerAfterLeave(of: members.reversed(), leaving: SQ.id(1)) == SQ.id(5))
  }

  @Test func SQ10_lastMemberLeavingDeletesTheSquad() {
    #expect(SquadRules.ownerAfterLeave(of: SQ.squad(1), leaving: SQ.id(1)) == nil)
    #expect(SquadRules.ownerAfterLeave(of: [], leaving: SQ.id(1)) == nil)
  }

  @Test func SQ11_onlyTheOwnerRemovesOthers() throws {
    let members = SQ.squad(4)
    try SquadRules.canRemove(SQ.id(3), by: SQ.id(1), in: members)
    #expect(throws: SquadRefusal.notOwner) {
      try SquadRules.canRemove(SQ.id(3), by: SQ.id(2), in: members)
    }
    #expect(throws: SquadRefusal.cannotRemoveSelf) {
      try SquadRules.canRemove(SQ.id(1), by: SQ.id(1), in: members)
    }
    #expect(throws: SquadRefusal.notAMember) {
      try SquadRules.canRemove(SQ.id(7), by: SQ.id(1), in: members)
    }
    #expect(throws: SquadRefusal.notAMember) {
      try SquadRules.canRemove(SQ.id(3), by: SQ.id(7), in: members)
    }
  }
}

@Suite("Squads SQ-9: cheers")
struct SquadCheerTests {
  static let members = Set((1...8).map { SQ.id(UInt8($0)) })
  static let today = SQ.day(2026, 12, 3)

  func check(_ from: UInt8, _ to: UInt8, sent: [SquadCheerRecord]) throws {
    try SquadRules.canCheer(
      from: SQ.id(from), to: SQ.id(to), members: Self.members, sentToday: sent, today: Self.today)
  }

  @Test func onePerPairPerDay() throws {
    let sent = [SquadCheerRecord(from: SQ.id(1), to: SQ.id(2), day: Self.today)]
    #expect(throws: SquadRefusal.cheerAlreadySentToday) { try check(1, 2, sent: sent) }
    try check(2, 1, sent: sent)  // the other direction is a different pair
    try check(1, 3, sent: sent)
    // Yesterday's cheer does not count.
    try check(
      1, 2, sent: [SquadCheerRecord(from: SQ.id(1), to: SQ.id(2), day: Self.today.adding(days: -1))]
    )
  }

  @Test func twentyPerSquadPerDay() throws {
    var sent: [SquadCheerRecord] = []
    for from in 1...8 {
      for to in 1...8 where from != to && sent.count < 20 {
        sent.append(
          SquadCheerRecord(from: SQ.id(UInt8(from)), to: SQ.id(UInt8(to)), day: Self.today))
      }
    }
    #expect(sent.count == 20)
    #expect(throws: SquadRefusal.squadCheerLimitReached) { try check(8, 7, sent: sent) }
    try check(8, 7, sent: Array(sent.prefix(19)))
  }

  @Test func neverToSelfAndMembersOnly() {
    #expect(throws: SquadRefusal.cannotCheerSelf) { try check(1, 1, sent: []) }
    #expect(throws: SquadRefusal.notAMember) { try check(1, 9, sent: []) }
    #expect(throws: SquadRefusal.notAMember) { try check(9, 1, sent: []) }
  }
}

@Suite("Squads SQ-6, SQ-8, D5: Weekly check-in, reveal and Rough signal")
struct SquadCheckInTests {
  @Test func answersAndMoods() {
    #expect(SquadCheckInAnswer.allCases.count == 4)
    #expect(SquadCheckInAnswer.good.mood == .good)
    #expect(SquadCheckInAnswer.mixed.mood == .mixed)
    #expect(SquadCheckInAnswer.rough.mood == .rough)
    #expect(SquadCheckInAnswer.justCheckingIn.mood == nil)
  }

  @Test(arguments: SquadCheckInAnswer.allCases)
  func D5_moodStoredOnlyWithConsent(answer: SquadCheckInAnswer) {
    #expect(SquadRules.storedMood(for: answer, sharesAnswer: false) == nil)
    #expect(SquadRules.storedMood(for: answer, sharesAnswer: true) == answer.mood)
  }

  @Test func SQ6_answerChangeableWithinTheWeekOnly() {
    let sunday = TS.date(2026, 12, 6, 23, 59)
    #expect(SquadRules.canChangeAnswer(answeredWeek: SQ.thisWeek, now: sunday, timeZone: SQ.zurich))
    #expect(
      !SquadRules.canChangeAnswer(answeredWeek: SQ.thisWeek, now: sunday + 60, timeZone: SQ.zurich))
    #expect(
      !SquadRules.canChangeAnswer(answeredWeek: SQ.lastWeek, now: TS.now, timeZone: SQ.zurich))
  }

  @Test func SQ6_reminderDaysAreTheNextUnansweredSundays() {
    let sunday = LocalDay(year: 2026, month: 12, day: 6)
    func days(_ answered: Set<LocalDay>, _ now: Date, count: Int = 2) -> [LocalDay] {
      SquadRules.reminderDays(answeredWeeks: answered, now: now, timeZone: SQ.zurich, count: count)
    }
    #expect(SQ.thisWeek == LocalDay(year: 2026, month: 11, day: 30))
    // Unanswered: this Sunday, until 18:00 sharp.
    #expect(days([], TS.date(2026, 11, 30, 0, 0)) == [sunday, sunday.adding(days: 7)])
    #expect(days([], TS.date(2026, 12, 6, 17, 59)).first == sunday)
    #expect(days([], TS.date(2026, 12, 6, 18, 0)).first == sunday.adding(days: 7))
    // Answered: this week is left out, the following ones stay; last week's answer changes nothing.
    #expect(days([SQ.thisWeek], TS.date(2026, 12, 2, 9)) == [sunday.adding(days: 7), sunday.adding(days: 14)])
    #expect(days([SQ.lastWeek], TS.date(2026, 12, 2, 9)).first == sunday)
    // The other week of the server's window may be answered too (a phone far east or west of Zurich).
    #expect(days([SQ.thisWeek, SQ.thisWeek.adding(days: 7)], TS.date(2026, 12, 6, 20)).first == sunday.adding(days: 14))
    #expect(days([], TS.now, count: 0).isEmpty)
    let all = SquadRules.reminderDays(answeredWeeks: [], now: TS.now, timeZone: SQ.zurich)
    #expect(all.count == SquadLimits.remindersAhead && all.allSatisfy { $0.isoWeekday == 7 })
  }

  @Test func SQ6_reminderDaysFollowTheLocalZone() throws {
    // Sunday 18:30 in Zurich is still Sunday noon in New York.
    let now = TS.date(2026, 12, 6, 18, 30)
    let newYork = try #require(TimeZone(identifier: "America/New_York"))
    let sunday = LocalDay(year: 2026, month: 12, day: 6)
    #expect(SquadRules.reminderDays(answeredWeeks: [], now: now, timeZone: newYork).first == sunday)
    #expect(SquadRules.reminderDays(answeredWeeks: [], now: now, timeZone: SQ.zurich).first == sunday.adding(days: 7))
  }

  @Test func serverWeekIsTheZurichWeek() {
    #expect(SquadWeek.serverWeekStart(at: TS.date(2026, 12, 6, 23, 59)) == SQ.thisWeek)
    #expect(SquadWeek.serverWeekStart(at: TS.date(2026, 12, 7, 0, 0)) == SQ.thisWeek.adding(days: 7))
  }

  @Test func wireDaysReadBack() {
    let day = LocalDay(year: 2026, month: 2, day: 3)
    #expect(LocalDay(wire: day.description) == day)
    for bad in ["", "2026-2-3", "2026-02-30", "2026-13-01", "2026-02-03T10:00:00Z", "-026-02-03", "2026-02"] {
      #expect(LocalDay(wire: bad) == nil)
    }
  }

  @Test func D5_othersMoodsOnlyAfterMyOwnAnswer() {
    #expect(SquadRules.visibleMood(.rough, isMe: false, viewerAnsweredThisWeek: false) == nil)
    #expect(SquadRules.visibleMood(.rough, isMe: false, viewerAnsweredThisWeek: true) == .rough)
    #expect(SquadRules.visibleMood(nil, isMe: false, viewerAnsweredThisWeek: true) == nil)
    #expect(SquadRules.visibleMood(.good, isMe: true, viewerAnsweredThisWeek: false) == .good)
  }

  @Test func SQ5_encouragementFlagNeedsOptInRoughAndMyAnswer() {
    func flag(_ mood: SquadWeekMood?, shares: Bool = true, me: Bool = false, answered: Bool = true)
      -> Bool
    {
      SquadRules.showsNeedsEncouragement(
        sharedMood: mood, sharesAnswer: shares, isMe: me, viewerAnsweredThisWeek: answered)
    }
    #expect(flag(.rough))
    #expect(!flag(.rough, answered: false))  // same reveal gate as the mood
    #expect(!flag(.rough, shares: false))
    #expect(!flag(.mixed))
    #expect(!flag(nil))
    #expect(!flag(.rough, me: true))
  }

  @Test func SQ5_joinWeekCutOff() {
    #expect(!SquadRules.isVisible(week: SQ.lastWeek, toViewerWhoJoined: SQ.thisWeek))
    #expect(SquadRules.isVisible(week: SQ.thisWeek, toViewerWhoJoined: SQ.thisWeek))
  }

  @Test func SQ8_roughSignalAtMostOncePerWeek() {
    var checkIn = SquadWeekCheckIn(weekStart: SQ.thisWeek, mood: .rough)
    #expect(SquadRules.roughSignalDue(checkIn, sharesAnswer: true))
    #expect(!SquadRules.roughSignalDue(checkIn, sharesAnswer: false))
    checkIn.roughPushed = true  // the digest sent it
    #expect(!SquadRules.roughSignalDue(checkIn, sharesAnswer: true))
    // Rough → Good → Rough in the same week: still no second signal.
    checkIn.mood = .good
    checkIn.mood = .rough
    #expect(!SquadRules.roughSignalDue(checkIn, sharesAnswer: true))
    // A new week starts fresh.
    #expect(
      SquadRules.roughSignalDue(
        SquadWeekCheckIn(weekStart: SQ.day(2026, 12, 7), mood: .rough), sharesAnswer: true))
  }

  @Test func SQ8_changedAwayFromRoughBeforeTheDigestSendsNothing() {
    let checkIn = SquadWeekCheckIn(weekStart: SQ.thisWeek, mood: .mixed)
    #expect(!SquadRules.roughSignalDue(checkIn, sharesAnswer: true))
    // "Just checking in" has no mood at all.
    #expect(
      !SquadRules.roughSignalDue(
        SquadWeekCheckIn(weekStart: SQ.thisWeek, mood: nil), sharesAnswer: true))
  }

  @Test func SQ8_optOutNullsCurrentAndPreviousWeekOnly() {
    let rows = [
      SquadWeekCheckIn(weekStart: SQ.thisWeek, mood: .rough, roughPushed: true),
      SquadWeekCheckIn(weekStart: SQ.lastWeek, mood: .good),
      SquadWeekCheckIn(weekStart: SQ.twoWeeksAgo, mood: .mixed),
    ]
    let after = SquadRules.applyOptOut(rows, currentWeek: SQ.thisWeek)
    #expect(after.map(\.mood) == [nil, nil, .mixed])
    // Re-enabling cannot resend this week.
    #expect(after.map(\.roughPushed) == [true, false, false])
    #expect(!SquadRules.roughSignalDue(after[0], sharesAnswer: true))
  }

  @Test func SQ8_optInResendsTheCurrentWeekOnce() {
    let now = TS.now
    #expect(
      SquadRules.shouldResendAfterOptIn(
        localAnswerWeek: SQ.thisWeek, alreadyResentWeek: nil, now: now, timeZone: SQ.zurich))
    #expect(
      !SquadRules.shouldResendAfterOptIn(
        localAnswerWeek: SQ.thisWeek, alreadyResentWeek: SQ.thisWeek, now: now, timeZone: SQ.zurich)
    )
    #expect(
      !SquadRules.shouldResendAfterOptIn(
        localAnswerWeek: SQ.lastWeek, alreadyResentWeek: nil, now: now, timeZone: SQ.zurich))
    #expect(
      !SquadRules.shouldResendAfterOptIn(
        localAnswerWeek: nil, alreadyResentWeek: nil, now: now, timeZone: SQ.zurich))
  }

  @Test func D10_retentionKeepsTwoWeeks() {
    #expect(SquadRules.oldestRetainedWeek(currentWeek: SQ.thisWeek) == SQ.twoWeeksAgo)
  }
}

@Suite("Squads SQ-5, SQ-16: kind-free overall streak")
struct SquadOverallStreakTests {
  @Test func overallIsMaxOverAllModules() {
    let summaries = [
      StreakSummary(current: 3, best: 40), StreakSummary(current: 12, best: 12),
      StreakSummary(current: 0, best: 5),
    ]
    #expect(SquadRules.overallStreak(of: summaries) == StreakSummary(current: 12, best: 40))
    #expect(SquadRules.overallStreak(of: []) == StreakSummary(current: 0, best: 0))
    // A relapse in one module only drops the overall number if that module was the longest.
    let afterReset = [StreakSummary(current: 0, best: 40), StreakSummary(current: 12, best: 12)]
    #expect(SquadRules.overallStreak(of: afterReset).current == 12)
  }

  @Test func SQ5_staleAfterSevenDaysAndHiddenWhenNotShared() {
    let today = SQ.day(2026, 12, 13)
    func shown(_ asOf: LocalDay?, shares: Bool = true, phase: SquadPhase = .active) -> Int? {
      SquadRules.displayedOverall(
        current: 9, asOf: asOf, sharesStreak: shares, phase: phase, today: today)
    }
    #expect(shown(today) == 9)
    #expect(shown(today.adding(days: -7)) == 9)
    #expect(shown(today.adding(days: -8)) == nil)
    #expect(shown(today.adding(days: 1)) == 9)  // a member east of me is already a day ahead
    #expect(shown(today, shares: false) == nil)
    #expect(shown(nil) == nil)
    #expect(shown(today, phase: .forming) == nil)
  }
}
