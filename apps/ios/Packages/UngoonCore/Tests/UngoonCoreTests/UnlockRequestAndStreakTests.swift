import Foundation
import Testing

@testable import UngoonCore

@Suite("UR-1…UR-6 unlock requests and grants")
struct UnlockRequestTests {
  func validate(
    _ history: [UnlockRequestRecord], minutes: Int = 15, partner: Bool = true, now: Date = TS.now
  ) throws {
    try UnlockRequestPolicy.validate(
      slot: .gaming, minutes: minutes, hasPartner: partner, history: history, now: now,
      calendar: TS.cal)
  }

  @Test(arguments: [5, 15, 30, 60])
  func allowedDurations(minutes: Int) throws {
    try validate([], minutes: minutes)
    _ = try UnlockGrant(slot: .porn, approvedAt: TS.now, minutes: minutes)
  }

  @Test(arguments: [0, 1, 10, 45, 61, 120])
  func otherDurationsRejected(minutes: Int) {
    #expect(throws: RuleError.invalidUnlockDuration) { try validate([], minutes: minutes) }
    #expect(throws: RuleError.invalidUnlockDuration) {
      try UnlockGrant(slot: .porn, approvedAt: TS.now, minutes: minutes)
    }
  }

  @Test func needsPartner() {
    #expect(throws: RuleError.noPartner) { try validate([], partner: false) }
  }

  @Test func sixPerRollingTwentyFourHours() throws {
    let morning = TS.date(2026, 12, 3, 8)
    let history = (0..<6).map {
      UnlockRequestRecord(
        slot: .gaming, requestedMinutes: 15, sentAt: morning + TS.minutes(Double($0) * 20))
    }
    #expect(throws: RuleError.unlockRequestDailyLimitReached) {
      try validate(Array(history), now: TS.now)
    }
    try validate(Array(history.prefix(5)), now: TS.now)
    // Rolling window, not local midnight (matches the backend): still blocked just after midnight …
    #expect(throws: RuleError.unlockRequestDailyLimitReached) {
      try validate(history, now: TS.date(2026, 12, 4, 0, 0))
    }
    #expect(throws: RuleError.unlockRequestDailyLimitReached) {
      try validate(history, now: morning + 24 * 3600 - 1)
    }
    // … and allowed once the oldest request is 24 h old.
    try validate(history, now: morning + 24 * 3600)
  }

  @Test func tenMinuteGapBoundary() throws {
    let history = [UnlockRequestRecord(slot: .porn, requestedMinutes: 15, sentAt: TS.now)]
    #expect(throws: RuleError.unlockRequestTooSoon(retryAt: TS.now + 600)) {
      try validate(history, now: TS.now + 599)
    }
    try validate(history, now: TS.now + 600)
  }

  @Test func pendingExpiresAfterThirtyMinutes() {
    let record = UnlockRequestRecord(slot: .porn, requestedMinutes: 15, sentAt: TS.now)
    #expect(record.effectiveStatus(at: TS.now + 1_799) == .pending)
    #expect(record.effectiveStatus(at: TS.now + 1_800) == .expired)
    var denied = record
    denied.status = .denied
    #expect(denied.effectiveStatus(at: TS.now + 9_999) == .denied)
  }

  @Test func newRequestReplacesPendingForSameModuleOnly() {
    let history = [
      UnlockRequestRecord(slot: .porn, requestedMinutes: 15, sentAt: TS.now),
      UnlockRequestRecord(slot: .gaming, requestedMinutes: 5, sentAt: TS.now),
      UnlockRequestRecord(slot: .porn, requestedMinutes: 5, sentAt: TS.now - 60, status: .approved),
    ]
    let new = UnlockRequestRecord(slot: .porn, requestedMinutes: 30, sentAt: TS.now + 700)
    let result = UnlockRequestPolicy.replacing(history, with: new, now: TS.now + 700)
    #expect(result.map(\.status) == [.cancelled, .pending, .approved, .pending])
  }

  @Test func countsForSevenAndThirtyDays() {
    let history = [
      UnlockRequestRecord(
        slot: .porn, requestedMinutes: 15, sentAt: TS.now - TS.hours(24 * 2), status: .approved),
      UnlockRequestRecord(
        slot: .porn, requestedMinutes: 15, sentAt: TS.now - TS.hours(24 * 3), status: .denied),
      UnlockRequestRecord(
        slot: .porn, requestedMinutes: 15, sentAt: TS.now - TS.hours(24 * 10), status: .approved),
      UnlockRequestRecord(slot: .gaming, requestedMinutes: 15, sentAt: TS.now - TS.hours(1)),
      UnlockRequestRecord(
        slot: .gaming, requestedMinutes: 15, sentAt: TS.now - TS.hours(24 * 40), status: .denied),
    ]
    let week = UnlockRequestPolicy.counts(history, lastDays: 7, now: TS.now)
    #expect(week[.porn] == UnlockCounts(requests: 2, approvals: 1, denials: 1))
    #expect(week[.gaming] == UnlockCounts(requests: 1))
    let month = UnlockRequestPolicy.counts(history, lastDays: 30, now: TS.now)
    #expect(month[.porn] == UnlockCounts(requests: 3, approvals: 2, denials: 1))
    #expect(month[.gaming] == UnlockCounts(requests: 1))
  }

  @Test func grantLifecycle() throws {
    var grant = try UnlockGrant(slot: .porn, approvedAt: TS.now, minutes: 30)
    #expect(grant.state(at: TS.now + 60) == .awaitingApply(applyBy: TS.now + 600))
    #expect(grant.state(at: TS.now + 601) == .expiredUnused)
    try grant.apply(at: TS.now + 600)
    #expect(grant.state(at: TS.now + 600) == .active(until: TS.now + 600 + 1_800))
    #expect(grant.state(at: TS.now + 2_400) == .ended)
    #expect(throws: RuleError.approvalAlreadyApplied) { try grant.apply(at: TS.now + 601) }
  }

  /// UR-3 (review finding): an approval time slightly ahead of trusted time (skew) still gives exactly `minutes`
  /// from the trusted apply time, never more.
  @Test func grantAppliedBeforeApprovalTimeLastsOnlyItsMinutes() throws {
    var grant = try UnlockGrant(slot: .porn, approvedAt: TS.now, minutes: 5)
    try grant.apply(at: TS.now - 30)
    #expect(grant.appliedAt == TS.now - 30)
    #expect(grant.state(at: TS.now - 30) == .active(until: TS.now - 30 + TS.minutes(5)))
    #expect(grant.state(at: TS.now - 30 + TS.minutes(5)) == .ended)
  }

  /// UR-3 (review finding): approvedAt 1 h ahead of trusted time must not open the shield for 65 min.
  @Test func grantApprovedFarInTheFutureIsRefused() throws {
    var grant = try UnlockGrant(slot: .porn, approvedAt: TS.now + TS.hours(1), minutes: 5)
    #expect(throws: RuleError.approvalTimeInFuture) { try grant.apply(at: TS.now) }
    #expect(grant.appliedAt == nil)
    #expect(!grant.isActive(at: TS.now + TS.minutes(30)))
    var skewed = try UnlockGrant(slot: .porn, approvedAt: TS.now + 120, minutes: 5)
    try skewed.apply(at: TS.now)
    #expect(skewed.isActive(at: TS.now + TS.minutes(5) - 1))
    #expect(!skewed.isActive(at: TS.now + TS.minutes(5)))
  }

  @Test func grantStateNeverActiveOutsideItsWindow() throws {
    var grant = try UnlockGrant(slot: .porn, approvedAt: TS.now, minutes: 15)
    try grant.apply(at: TS.now)
    #expect(!grant.isActive(at: TS.now - 1))
    #expect(grant.isActive(at: TS.now))
    #expect(!grant.isActive(at: TS.now + TS.minutes(15)))
  }

  @Test func grantForAnotherModuleIsRefused() throws {
    let porn = TS.module(.porn)
    var runtime = ModuleRuntime(module: porn, now: TS.now, calendar: TS.cal)
    let foreign = try UnlockGrant(slot: .gambling, approvedAt: TS.now, minutes: 15)
    #expect(throws: RuleError.grantForOtherModule) { try runtime.receiveGrant(foreign, for: porn) }
    try runtime.receiveGrant(
      try UnlockGrant(slot: .porn, approvedAt: TS.now, minutes: 15), for: porn)
    #expect(throws: RuleError.grantForOtherModule) {
      try runtime.applyGrant(module: TS.module(.gambling), now: TS.now)
    }
  }

  @Test func decodedGrantWithInvalidMinutesIsRejected() throws {
    let good = try UnlockGrant(slot: .porn, approvedAt: TS.now, minutes: 15)
    let data = try JSONEncoder().encode(good)
    #expect(try JSONDecoder().decode(UnlockGrant.self, from: data) == good)
    var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    object["minutes"] = 600
    let bad = try JSONSerialization.data(withJSONObject: object)
    #expect(throws: DecodingError.self) { try JSONDecoder().decode(UnlockGrant.self, from: bad) }
  }
}

@Suite("ST-1…ST-6 streaks")
struct StreakTests {
  static let day = LocalDay(year: 2026, month: 12, day: 3)

  static func usage(_ level: Level, _ edit: (inout DayUsage) -> Void = { _ in }) -> DayUsage {
    var usage = DayUsage(day: day, level: level, enabled: true)
    edit(&usage)
    return usage
  }

  @Test func nudgeRules() {
    #expect(StreakRules.outcome(for: Self.usage(.nudge) { $0.nudgeOpens = 9 }) == .clean)
    #expect(StreakRules.outcome(for: Self.usage(.nudge) { $0.nudgeCapReached = true }) == .broken)
  }

  @Test func commitRules() {
    #expect(StreakRules.outcome(for: Self.usage(.commit) { $0.commitOpens = 5 }) == .clean)
    #expect(StreakRules.outcome(for: Self.usage(.commit) { $0.commitExtensions = 1 }) == .broken)
  }

  @Test func lockdownRules() {
    #expect(StreakRules.outcome(for: Self.usage(.lockdown)) == .clean)
    #expect(StreakRules.outcome(for: Self.usage(.lockdown) { $0.approvedUnlocks = 2 }) == .assisted)
    #expect(StreakRules.outcome(for: Self.usage(.lockdown) { $0.lockdownBypasses = 1 }) == .broken)
  }

  @Test func strictestLevelOfTheDayDecides() {
    // Opened twice at Nudge in the morning, then strengthened to Lockdown → Lockdown rule → broken.
    let usage = Self.usage(.nudge) {
      $0.nudgeOpens = 2
      $0.strictestLevel = .lockdown
    }
    #expect(StreakRules.outcome(for: usage) == .broken)
    var runtime = ModuleRuntime(day: Self.day, level: .nudge)
    var module = TS.module(.social)
    module.level = .lockdown
    runtime.noteModuleState(module)
    module.level = .nudge
    runtime.noteModuleState(module)
    #expect(runtime.usage.strictestLevel == .lockdown)
  }

  @Test(arguments: Level.allCases)
  func revocationBreaksEveryLevel(level: Level) {
    #expect(
      StreakRules.outcome(for: Self.usage(level) { $0.authorizationRevoked = true }) == .broken)
  }

  @Test(arguments: Level.allCases)
  func disabledAllDayIsFrozen(level: Level) {
    let usage = DayUsage(day: Self.day, level: level, enabled: false)
    #expect(StreakRules.outcome(for: usage) == .frozen)
  }

  func days(
    _ outcomes: [DayOutcome], from start: LocalDay = LocalDay(year: 2026, month: 11, day: 1)
  ) -> [StreakDay] {
    var day = start
    var result: [StreakDay] = []
    for outcome in outcomes {
      result.append(StreakDay(day: day, outcome: outcome))
      day = day.next(in: TS.cal)
    }
    return result
  }

  @Test(arguments: [
    ([DayOutcome](), 0, 0),
    ([.clean, .clean, .clean], 3, 3),
    ([.clean, .assisted, .clean], 3, 3),
    ([.clean, .clean, .broken, .clean], 1, 2),
    ([.clean, .frozen, .clean], 2, 2),
    ([.clean, .clean, .clean, .broken], 0, 3),
    ([.broken, .frozen, .frozen], 0, 0),
    ([.clean, .broken, .clean, .clean, .clean, .broken, .clean], 1, 3),
  ])
  func summaries(outcomes: [DayOutcome], current: Int, best: Int) {
    #expect(
      StreakCalculator.summary(of: days(outcomes)) == StreakSummary(current: current, best: best))
  }

  @Test func incrementalMatchesBatch() {
    let outcomes: [DayOutcome] = [.clean, .assisted, .broken, .clean, .frozen, .clean]
    let incremental = outcomes.reduce(StreakSummary()) { StreakCalculator.apply($1, to: $0) }
    #expect(incremental == StreakCalculator.summary(of: days(outcomes)))
  }

  @Test func missingDaysAreFrozenAndDuplicatesMergeToWorst() {
    let first = LocalDay(year: 2026, month: 12, day: 1)
    let entries = [
      StreakDay(day: first, outcome: .clean),
      StreakDay(day: LocalDay(year: 2026, month: 12, day: 5), outcome: .clean),
      StreakDay(day: LocalDay(year: 2026, month: 12, day: 5), outcome: .broken),
      StreakDay(day: LocalDay(year: 2026, month: 12, day: 6), outcome: .clean),
      StreakDay(day: LocalDay(year: 2026, month: 12, day: 6), outcome: .clean),
    ]
    #expect(StreakCalculator.summary(of: entries) == StreakSummary(current: 1, best: 1))
  }

  @Test func historyKeepsLast90DaysInOrder() {
    let all = days(Array(repeating: .clean, count: 120))
    let history = StreakCalculator.history(all.reversed())
    #expect(history.count == 90)
    #expect(history.first?.day == all[30].day)
    #expect(history.last?.day == all[119].day)
  }

  @Test func endToEndDayClosingFeedsStreak() throws {
    var module = TS.module(.social)
    module.nudge.openCap = 1
    var runtime = ModuleRuntime(module: module, now: TS.date(2026, 12, 3, 9), calendar: TS.cal)
    var summary = StreakSummary()
    for closed in runtime.rollOver(module: module, now: TS.date(2026, 12, 4, 9), calendar: TS.cal) {
      summary = StreakCalculator.apply(StreakRules.outcome(for: closed), to: summary)
    }
    try runtime.recordNudgeOpen(module: module, now: TS.date(2026, 12, 4, 10))
    for closed in runtime.rollOver(module: module, now: TS.date(2026, 12, 5, 9), calendar: TS.cal) {
      summary = StreakCalculator.apply(StreakRules.outcome(for: closed), to: summary)
    }
    #expect(summary == StreakSummary(current: 0, best: 1))
  }
}
