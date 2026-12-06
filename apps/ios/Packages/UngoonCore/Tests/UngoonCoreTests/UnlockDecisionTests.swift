import Foundation
import Testing

@testable import UngoonCore

@Suite("LV-2…LV-7 unlock decisions, SC-3/SC-4/SC-6 daily counters")
struct UnlockDecisionTests {
  func context(_ now: Date = TS.now, partner: Bool = true, cal: Calendar = TS.cal)
    -> DecisionContext
  {
    DecisionContext(now: now, calendar: cal, hasPartner: partner)
  }

  // MARK: Nudge

  @Test func nudgeShowsPauseThenSessionThenCap() throws {
    var module = TS.module(.social)
    module.nudge.openCap = 2
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    #expect(
      UnlockEngine.decide(module: module, runtime: runtime, context: context())
        == .pause(seconds: 8, opensRemaining: 2))

    try runtime.recordNudgeOpen(module: module, now: TS.now)
    #expect(
      UnlockEngine.decide(module: module, runtime: runtime, context: context(TS.now + 60))
        == .open(until: TS.now + TS.minutes(10), reason: .nudgeSession))
    let afterSession = TS.now + TS.minutes(10)
    #expect(
      UnlockEngine.decide(module: module, runtime: runtime, context: context(afterSession))
        == .pause(seconds: 8, opensRemaining: 1))
    #expect(!runtime.usage.nudgeCapReached)

    try runtime.recordNudgeOpen(module: module, now: afterSession)
    #expect(runtime.usage.nudgeCapReached)
    let later = afterSession + TS.minutes(11)
    #expect(
      UnlockEngine.decide(module: module, runtime: runtime, context: context(later))
        == .dailyLimitReached(canRequestPartner: true))
    #expect(
      UnlockEngine.decide(module: module, runtime: runtime, context: context(later, partner: false))
        == .dailyLimitReached(canRequestPartner: false))
    #expect(throws: RuleError.dailyOpenCapReached) {
      try runtime.recordNudgeOpen(module: module, now: later)
    }
    #expect(runtime.usage.nudgeOpens == 2)
  }

  @Test func nudgeCountResetsAtLocalMidnight() throws {
    var module = TS.module(.social)
    module.nudge.openCap = 1
    let late = TS.date(2026, 12, 3, 23, 50)
    var runtime = ModuleRuntime(module: module, now: late, calendar: TS.cal)
    try runtime.recordNudgeOpen(module: module, now: late)
    #expect(
      runtime.rollOver(module: module, now: TS.date(2026, 12, 3, 23, 59, 59), calendar: TS.cal)
        .isEmpty)
    let closed = runtime.rollOver(
      module: module, now: TS.date(2026, 12, 4, 0, 0, 0), calendar: TS.cal)
    #expect(closed.count == 1)
    #expect(closed.first?.nudgeOpens == 1)
    #expect(closed.first?.day == LocalDay(year: 2026, month: 12, day: 3))
    #expect(runtime.usage.nudgeOpens == 0)
    #expect(runtime.usage.day == LocalDay(year: 2026, month: 12, day: 4))
  }

  @Test func clockSetBackDoesNotResetCounts() throws {
    let module = TS.module(.social)
    var reference = TimeReference()
    reference.observe(deviceNow: TS.now, uptime: 1_000)
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    try runtime.recordNudgeOpen(module: module, now: TS.now)
    // User sets the clock back two days a minute later: trusted time moves on by a minute, the day does not change.
    let fake = TS.now - TS.hours(48)
    let trusted = reference.trustedNow(deviceNow: fake, uptime: 1_060)
    #expect(trusted == TS.now + 60)
    #expect(runtime.rollOver(module: module, now: trusted, calendar: TS.cal).isEmpty)
    // Even if a raw earlier date reached rollOver, the day never moves backwards.
    #expect(runtime.rollOver(module: module, now: fake, calendar: TS.cal).isEmpty)
    #expect(runtime.usage.nudgeOpens == 1)
  }

  @Test func westwardTimeZoneChangeNeverReopensADay() throws {
    let module = TS.module(.social)
    // 00:30 on Dec 4 in Zurich; fly to New York where it is still Dec 3, 18:30.
    let instant = TS.date(2026, 12, 4, 0, 30)
    var runtime = ModuleRuntime(module: module, now: instant, calendar: TS.cal)
    try runtime.recordNudgeOpen(module: module, now: instant)
    let newYork = TS.calendar("America/New_York")
    #expect(runtime.rollOver(module: module, now: instant + TS.hours(1), calendar: newYork).isEmpty)
    #expect(runtime.usage.day == LocalDay(year: 2026, month: 12, day: 4))
    #expect(runtime.usage.nudgeOpens == 1)
    // Next real midnight in New York (Dec 5 00:00 NY) closes Dec 4 exactly once.
    let nyMidnight = TS.date(2026, 12, 5, 0, 0, tz: "America/New_York")
    #expect(
      runtime.rollOver(module: module, now: nyMidnight, calendar: newYork).first?.nudgeOpens == 1)
    #expect(runtime.rollOver(module: module, now: nyMidnight + 1, calendar: newYork).isEmpty)
  }

  /// SC-6 (review finding): a manual eastward time-zone change (Honolulu → Kiritimati, +24 h) must not close the day
  /// early and restore the allowance, open count or cooldown step.
  @Test func eastwardTimeZoneChangeDoesNotResetCounters() throws {
    var nudge = TS.module(.social)
    nudge.nudge.openCap = 1
    var gaming = TS.module(.gaming)
    gaming.commit.allowanceMinutes = 30
    let honolulu = TS.calendar("Pacific/Honolulu")
    let kiritimati = TS.calendar("Pacific/Kiritimati")
    let instant = TS.date(2026, 12, 3, 22, tz: "Pacific/Honolulu")
    var runtime = ModuleRuntime(module: nudge, now: instant, calendar: honolulu)
    try runtime.recordNudgeOpen(module: nudge, now: instant)
    var commit = ModuleRuntime(module: gaming, now: instant, calendar: honolulu)
    commit.recordAllowanceUsed(minutes: 30)
    // One minute later the user picks Kiritimati: it is already Dec 4 22:01 there.
    #expect(runtime.rollOver(module: nudge, now: instant + 60, calendar: kiritimati).isEmpty)
    #expect(commit.rollOver(module: gaming, now: instant + 60, calendar: kiritimati).isEmpty)
    #expect(runtime.usage.nudgeOpens == 1)
    #expect(commit.allowanceRemainingMinutes(module: gaming) == 0)
    // After the 10-min session the cap still holds.
    let later = instant + TS.minutes(11)
    #expect(runtime.rollOver(module: nudge, now: later, calendar: kiritimati).isEmpty)
    #expect(
      UnlockEngine.decide(
        module: nudge, runtime: runtime,
        context: DecisionContext(now: later, calendar: kiritimati, hasPartner: false))
        == .dailyLimitReached(canRequestPartner: false))
    // The Honolulu day still ends at Honolulu midnight (trusted instant), and only then.
    let hnlMidnight = TS.date(2026, 12, 4, 0, tz: "Pacific/Honolulu")
    #expect(runtime.rollOver(module: nudge, now: hnlMidnight - 1, calendar: kiritimati).isEmpty)
    let closed = runtime.rollOver(module: nudge, now: hnlMidnight, calendar: kiritimati)
    #expect(closed.first?.day == LocalDay(year: 2026, month: 12, day: 3))
    #expect(closed.first?.nudgeOpens == 1)
  }

  /// SC-6: after a rollover, a day lasts at least 20 h of trusted time, whatever time zone is picked.
  @Test func zoneHoppingCannotCloseTwoDaysInARow() throws {
    let module = TS.module(.social)
    let marquesas = TS.calendar("Pacific/Marquesas")
    let kiritimati = TS.calendar("Pacific/Kiritimati")
    let start = TS.date(2026, 12, 3, 12, tz: "Pacific/Marquesas")
    var runtime = ModuleRuntime(module: module, now: start, calendar: marquesas)
    let end = TS.date(2026, 12, 4, 0, tz: "Pacific/Marquesas")
    #expect(!runtime.rollOver(module: module, now: end, calendar: kiritimati).isEmpty)
    // Kiritimati is 23.5 h ahead: its local day would end 30 min later. The 20 h minimum holds it.
    #expect(runtime.rollOver(module: module, now: end + TS.hours(1), calendar: kiritimati).isEmpty)
    #expect(runtime.rollOver(module: module, now: end + TS.hours(19), calendar: kiritimati).isEmpty)
    #expect(
      !runtime.rollOver(module: module, now: end + TS.hours(20), calendar: kiritimati).isEmpty)
  }

  @Test func midnightOnDSTDays() {
    let module = TS.module(.social)
    var runtime = ModuleRuntime(module: module, now: TS.date(2027, 3, 27, 23, 59), calendar: TS.cal)
    #expect(
      !runtime.rollOver(module: module, now: TS.date(2027, 3, 28, 1, 59), calendar: TS.cal).isEmpty)
    #expect(
      runtime.rollOver(module: module, now: TS.date(2027, 3, 28, 3, 0), calendar: TS.cal).isEmpty)
    #expect(
      !runtime.rollOver(module: module, now: TS.date(2027, 3, 29, 0, 0), calendar: TS.cal).isEmpty)
    var autumn = ModuleRuntime(module: module, now: TS.date(2027, 10, 30, 23), calendar: TS.cal)
    let repeatedHour = TS.date(2027, 10, 31, 2, 30)
    #expect(!autumn.rollOver(module: module, now: repeatedHour, calendar: TS.cal).isEmpty)
    #expect(
      autumn.rollOver(module: module, now: repeatedHour + TS.hours(1), calendar: TS.cal).isEmpty)
  }

  @Test func nudgeOpenRefusedAtOtherLevels() {
    let module = TS.module(.gaming)
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    #expect(throws: RuleError.notAllowedNow) {
      try runtime.recordNudgeOpen(module: module, now: TS.now)
    }
  }

  // MARK: Commit

  @Test func commitFullFlow() throws {
    var module = TS.module(.gaming)
    module.commit.allowanceMinutes = 15
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    #expect(
      UnlockEngine.decide(module: module, runtime: runtime, context: context())
        == .cooldown(
          remainingSeconds: 30, step: 0, allowanceRemainingMinutes: 15, canRequestPartner: false))
    runtime.startCommitCooldown(module: module, now: TS.now)
    #expect(
      UnlockEngine.decide(module: module, runtime: runtime, context: context(TS.now + 12))
        == .cooldown(
          remainingSeconds: 18, step: 0, allowanceRemainingMinutes: 15, canRequestPartner: false))
    #expect(throws: RuleError.cooldownNotFinished(remainingSeconds: 18)) {
      try runtime.completeCommitOpen(
        module: module, reason: "I really need this now", now: TS.now + 12)
    }
    let done = TS.now + 30
    #expect(
      UnlockEngine.decide(module: module, runtime: runtime, context: context(done))
        == .reasonRequired(
          minimumCharacters: 15, allowanceRemainingMinutes: 15, canRequestPartner: false))
    #expect(throws: RuleError.reasonTooShort(minimum: 15)) {
      try runtime.completeCommitOpen(module: module, reason: "   too short   ", now: done)
    }
    try runtime.completeCommitOpen(module: module, reason: "Playing with my brother", now: done)
    #expect(runtime.usage.commitOpens == 1)
    #expect(runtime.usage.commitExtensions == 0)
    #expect(
      UnlockEngine.decide(module: module, runtime: runtime, context: context(done + 1))
        == .open(until: done + TS.minutes(10), reason: .commitSession))
    // Second open: step 1 = 60 s.
    let next = done + TS.minutes(10)
    #expect(
      UnlockEngine.decide(module: module, runtime: runtime, context: context(next))
        == .cooldown(
          remainingSeconds: 60, step: 1, allowanceRemainingMinutes: 5, canRequestPartner: false))
  }

  @Test(arguments: [(14, false), (15, true), (16, true)])
  func reasonLengthBoundary(length: Int, valid: Bool) {
    #expect(
      ModuleRuntime.isValidReason("  " + String(repeating: "a", count: length) + "\n") == valid)
  }

  @Test func sessionIsCappedByRemainingAllowance() throws {
    let module = TS.module(.gaming)
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    runtime.recordAllowanceUsed(minutes: 27)
    runtime.startCommitCooldown(module: module, now: TS.now)
    try runtime.completeCommitOpen(
      module: module, reason: "finishing a quick match", now: TS.now + 30)
    #expect(runtime.sessionUntil == TS.now + 30 + TS.minutes(3))
  }

  @Test func afterAllowanceOpensAreExtensions() throws {
    let module = TS.module(.gaming)
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    runtime.recordAllowanceUsed(minutes: 30)
    runtime.recordAllowanceUsed(minutes: 12)  // never goes down
    #expect(runtime.allowanceRemainingMinutes(module: module) == 0)
    #expect(
      UnlockEngine.decide(module: module, runtime: runtime, context: context())
        == .cooldown(
          remainingSeconds: 30, step: 0, allowanceRemainingMinutes: 0, canRequestPartner: true))
    runtime.startCommitCooldown(module: module, now: TS.now)
    try runtime.completeCommitOpen(
      module: module, reason: "one more round please", now: TS.now + 30)
    #expect(runtime.usage.commitExtensions == 1)
    #expect(runtime.sessionUntil == TS.now + 30 + TS.minutes(5))
  }

  /// SC-3 / LV-6 (Mac walk W-03): an open inside the allowance takes its minutes from today's allowance, so the
  /// allowance runs out (30 min = 10 + 10 + 10) and the fourth open is the 5-min extension. It never went down
  /// before, which made S6-AllowanceUsed unreachable.
  @Test func opensUseUpTheAllowance() throws {
    let module = TS.module(.gaming)
    #expect(module.commit.allowanceMinutes == 30)
    var time = TS.now
    var runtime = ModuleRuntime(module: module, now: time, calendar: TS.cal)
    for left in [20, 10, 0] {
      runtime.startCommitCooldown(module: module, now: time)
      time += TimeInterval(CommitCooldown.cooldown(forOpenIndex: runtime.usage.commitOpens))
      try runtime.completeCommitOpen(module: module, reason: "reason long enough!", now: time)
      #expect(runtime.sessionUntil == time + TS.minutes(10))
      #expect(runtime.allowanceRemainingMinutes(module: module) == left)
      #expect(runtime.usage.commitExtensions == 0)
      time += TS.minutes(11)
    }
    runtime.startCommitCooldown(module: module, now: time)
    time += TimeInterval(CommitCooldown.cooldown(forOpenIndex: runtime.usage.commitOpens))
    try runtime.completeCommitOpen(module: module, reason: "reason long enough!", now: time)
    #expect(runtime.sessionUntil == time + TS.minutes(5))
    #expect(runtime.usage.commitExtensions == 1)
    #expect(runtime.usage.allowanceUsedMinutes == 30)
  }

  /// A short last open takes only what is left; a later report from the monitor never lowers the figure.
  @Test func cappedOpenUsesOnlyWhatIsLeft() throws {
    let module = TS.module(.gaming)
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    runtime.recordAllowanceUsed(minutes: 27)
    runtime.startCommitCooldown(module: module, now: TS.now)
    try runtime.completeCommitOpen(
      module: module, reason: "finishing a quick match", now: TS.now + 30)
    #expect(runtime.usage.allowanceUsedMinutes == 30)
    runtime.recordAllowanceUsed(minutes: 12)
    #expect(runtime.allowanceRemainingMinutes(module: module) == 0)
  }

  @Test func zeroAllowanceMakesEveryOpenAnExtension() throws {
    var module = TS.module(.gaming)
    module.commit.allowanceMinutes = 0
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    runtime.startCommitCooldown(module: module, now: TS.now)
    try runtime.completeCommitOpen(module: module, reason: "checking a message", now: TS.now + 30)
    #expect(runtime.usage.commitExtensions == 1)
  }

  @Test func cooldownStepResetsAtMidnightButNotBefore() throws {
    let module = TS.module(.gaming)
    var time = TS.date(2026, 12, 3, 22)
    var runtime = ModuleRuntime(module: module, now: time, calendar: TS.cal)
    for _ in 0..<3 {
      runtime.startCommitCooldown(module: module, now: time)
      time += TimeInterval(CommitCooldown.cooldown(forOpenIndex: runtime.usage.commitOpens))
      try runtime.completeCommitOpen(module: module, reason: "reason long enough!", now: time)
      time += TS.minutes(11)
    }
    #expect(runtime.usage.commitOpens == 3)
    runtime.startCommitCooldown(module: module, now: time)
    #expect(runtime.cooldown?.duration == 240)
    runtime.rollOver(module: module, now: TS.date(2026, 12, 4, 0, 0, 1), calendar: TS.cal)
    #expect(runtime.cooldown == nil)
    #expect(
      UnlockEngine.decide(
        module: module, runtime: runtime, context: context(TS.date(2026, 12, 4, 0, 1)))
        == .cooldown(
          remainingSeconds: 30, step: 0, allowanceRemainingMinutes: 30, canRequestPartner: false))
  }

  @Test func commitOpenWithoutCooldownIsRefused() {
    let module = TS.module(.gaming)
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    #expect(throws: RuleError.cooldownNotStarted) {
      try runtime.completeCommitOpen(module: module, reason: "reason long enough!", now: TS.now)
    }
  }

  @Test func leavingCooldownAndReturningLate() {
    let module = TS.module(.gaming)
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    runtime.startCommitCooldown(module: module, now: TS.now)
    runtime.leaveCommitCooldown(now: TS.now + 20)
    runtime.startCommitCooldown(module: module, now: TS.now + 20 + 300)
    #expect(runtime.cooldown?.remainingSeconds(at: TS.now + 320) == 10)
    runtime.leaveCommitCooldown(now: TS.now + 325)
    runtime.startCommitCooldown(module: module, now: TS.now + 325 + 700)
    #expect(runtime.cooldown?.remainingSeconds(at: TS.now + 1_025) == 30)
  }

  // MARK: Lockdown

  @Test func lockdownWithAndWithoutPartner() {
    let lock = TS.lock(days: 30)
    let locked = TS.module(.gambling, lock: lock)
    let runtime = ModuleRuntime(module: locked, now: TS.now, calendar: TS.cal)
    #expect(
      UnlockEngine.decide(module: locked, runtime: runtime, context: context())
        == .lockedRequestPartner(lockedUntil: lock.end))
    #expect(
      UnlockEngine.decide(module: locked, runtime: runtime, context: context(partner: false))
        == .lockedNoPartner(lockedUntil: lock.end))
    // After the period ends the module stays at Lockdown (no auto-weaken), without a date.
    #expect(
      UnlockEngine.decide(module: locked, runtime: runtime, context: context(lock.end))
        == .lockedRequestPartner(lockedUntil: nil))
  }

  @Test func partnerGrantOpensLockdownEvenInsideLockPeriodAndExpires() throws {
    let module = TS.module(.porn, lock: TS.lock(days: 90))
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    try runtime.receiveGrant(
      try UnlockGrant(slot: .porn, approvedAt: TS.now, minutes: 15), for: module)
    #expect(
      UnlockEngine.decide(module: module, runtime: runtime, context: context()).isShielded)
    try runtime.applyGrant(module: module, now: TS.now + TS.minutes(2))
    let until = TS.now + TS.minutes(17)
    #expect(
      UnlockEngine.decide(
        module: module, runtime: runtime, context: context(TS.now + TS.minutes(5)))
        == .open(until: until, reason: .partnerGrant))
    #expect(
      UnlockEngine.decide(module: module, runtime: runtime, context: context(until)).isShielded)
    #expect(runtime.usage.approvedUnlocks == 1)
  }

  @Test func grantNotAppliedWithinTenMinutesExpires() throws {
    let module = TS.module(.porn)
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    try runtime.receiveGrant(
      try UnlockGrant(slot: .porn, approvedAt: TS.now, minutes: 15), for: module)
    #expect(throws: RuleError.approvalExpiredUnused) {
      try runtime.applyGrant(module: module, now: TS.now + TS.minutes(10) + 1)
    }
    #expect(throws: RuleError.approvalExpiredUnused) {
      var empty = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
      try empty.applyGrant(module: module, now: TS.now)
    }
  }

  @Test func strengtheningToLockdownEndsANudgeSessionImmediately() throws {
    var module = TS.module(.social)
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    try runtime.recordNudgeOpen(module: module, now: TS.now)
    module.level = .lockdown
    runtime.noteModuleState(module)
    #expect(
      UnlockEngine.decide(module: module, runtime: runtime, context: context(TS.now + 60))
        .isShielded)
    #expect(runtime.usage.strictestLevel == .lockdown)
  }

  // MARK: Schedules and overlap

  @Test func outsideScheduleOrDisabledIsOpen() {
    let night = Schedule.windows([
      ScheduleWindow(weekdays: Weekday.everyDay, startMinute: 22 * 60, endMinute: 6 * 60)
    ])
    let module = TS.module(.gambling, schedule: night)
    let runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    #expect(
      UnlockEngine.decide(module: module, runtime: runtime, context: context())
        == .open(until: nil, reason: .notShielded))
    #expect(
      UnlockEngine.decide(
        module: module, runtime: runtime, context: context(TS.date(2026, 12, 3, 23))
      ).isShielded)
    var off = TS.module(.social)
    off.isEnabled = false
    #expect(!UnlockEngine.decide(module: off, runtime: runtime, context: context()).isShielded)
  }

  @Test func overlappingTargetsTakeStrictestLevel() {
    let social = TS.module(.social)
    let gambling = TS.module(.gambling, lock: TS.lock(days: 7))
    let gaming = TS.module(.gaming)
    let entries = [social, gaming, gambling].map {
      (module: $0, runtime: ModuleRuntime(module: $0, now: TS.now, calendar: TS.cal))
    }
    let result = UnlockEngine.decide(overlapping: entries, context: context())
    #expect(result?.slot == .gambling)
    #expect(UnlockEngine.decide(overlapping: [], context: context()) == nil)
  }

  @Test func overlapIgnoresModulesOutsideTheirSchedule() {
    let night = Schedule.windows([
      ScheduleWindow(weekdays: Weekday.everyDay, startMinute: 22 * 60, endMinute: 6 * 60)
    ])
    let lockdown = TS.module(.gambling, lock: TS.lock(days: 7), schedule: night)
    let nudge = TS.module(.social)
    let entries = [lockdown, nudge].map {
      (module: $0, runtime: ModuleRuntime(module: $0, now: TS.now, calendar: TS.cal))
    }
    let result = UnlockEngine.decide(overlapping: entries, context: context())
    #expect(result?.slot == .social)
    #expect(result?.decision == .pause(seconds: 8, opensRemaining: 10))
  }

  @Test func overlapTieGoesToMoreRestrictiveDecision() throws {
    var a = TS.module(.social)
    a.nudge.openCap = 1
    let b = TS.module(.custom1)
    var runtimeA = ModuleRuntime(module: a, now: TS.now, calendar: TS.cal)
    try runtimeA.recordNudgeOpen(module: a, now: TS.now - TS.minutes(20))
    let entries = [
      (module: b, runtime: ModuleRuntime(module: b, now: TS.now, calendar: TS.cal)),
      (module: a, runtime: runtimeA),
    ]
    let result = UnlockEngine.decide(overlapping: entries, context: context())
    #expect(result?.slot == .social)
    #expect(result?.decision == .dailyLimitReached(canRequestPartner: true))
  }
}

// MARK: X1-Shield top cards (Improvement Round 1 Step 1)

extension UnlockDecisionTests {
  func card(
    _ module: Module?, _ runtime: ModuleRuntime? = nil, at now: Date = TS.now, partner: Bool = false
  ) -> ShieldTopCard {
    UnlockEngine.topCard(module: module, runtime: runtime, context: context(now, partner: partner))
  }

  @Test func shieldNudgeShowsOpensLeft() throws {
    var module = TS.module(.social)
    module.nudge.openCap = 3
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    #expect(card(module, runtime) == .nudge(pauseSeconds: 8, opensRemaining: 3))
    try runtime.recordNudgeOpen(module: module, now: TS.now - TS.hours(1))
    #expect(card(module, runtime) == .nudge(pauseSeconds: 8, opensRemaining: 2))
    #expect(card(module, runtime).stateID == "X1-Shield-Nudge")
    #expect(card(module, runtime).canOpen)
  }

  @Test(arguments: [false, true])
  func shieldCapReachedHasNoOpen(partner: Bool) throws {
    var module = TS.module(.social)
    module.nudge.openCap = 1
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    try runtime.recordNudgeOpen(module: module, now: TS.now - TS.hours(1))
    let result = card(module, runtime, partner: partner)
    #expect(result == .capReached)
    #expect(result.stateID == "X1-Shield-CapReached")
    #expect(!result.canOpen)
  }

  @Test func shieldCommitCarriesTheWait() throws {
    var module = TS.module(.gaming)
    module.commit.allowanceMinutes = 15
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    #expect(card(module, runtime) == .commit(waitSeconds: 30, allowanceRemainingMinutes: 15))
    runtime.startCommitCooldown(module: module, now: TS.now)
    #expect(
      card(module, runtime, at: TS.now + 10)
        == .commit(waitSeconds: 20, allowanceRemainingMinutes: 15))
    // Wait done → S6-Entry (wait 0).
    #expect(
      card(module, runtime, at: TS.now + 30)
        == .commit(waitSeconds: 0, allowanceRemainingMinutes: 15))
    try runtime.completeCommitOpen(
      module: module, reason: "Playing with my brother", now: TS.now + 30)
    // Second open of the day: 1 min.
    let later = TS.now + 30 + TS.minutes(10)
    #expect(
      card(module, runtime, at: later) == .commit(waitSeconds: 60, allowanceRemainingMinutes: 5))
    #expect(card(module, runtime, at: later).stateID == "X1-Shield-Commit")
    // Allowance used → the next open is an extension (allowance 0).
    runtime.recordAllowanceUsed(minutes: 15)
    #expect(
      card(module, runtime, at: later) == .commit(waitSeconds: 60, allowanceRemainingMinutes: 0))
  }

  @Test func shieldLockdownPairedIsItsOwnCard() {
    let lock = TS.lock(days: 30)
    let module = TS.module(.gambling, lock: lock)
    #expect(card(module, partner: true) == .lockdownPaired(lockedUntil: lock.end))
    let noLock = TS.module(.gambling)
    #expect(card(noLock, partner: true) == .lockdownPaired(lockedUntil: nil))
    #expect(card(noLock, partner: true).stateID == "X1-Shield-Lockdown-Paired")
    #expect(!card(noLock, partner: true).canOpen)
  }

  @Test func shieldLockdownSoloAndLockActive() {
    let solo = TS.module(.porn)
    #expect(solo.level == .lockdown)
    #expect(card(solo) == .lockdownSolo)
    #expect(card(solo).stateID == "X1-Shield-Lockdown-Solo")
    let lock = TS.lock(days: 7)
    let locked = TS.module(.porn, lock: lock)
    #expect(card(locked) == .lockActive(until: lock.end))
    #expect(card(locked).stateID == "X1-Shield-LockActive")
    #expect(!card(locked).canOpen)
  }

  @Test func shieldOpenShowsUntil() throws {
    let module = TS.module(.social)
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    try runtime.recordNudgeOpen(module: module, now: TS.now)
    #expect(card(module, runtime, at: TS.now + 60) == .open(until: TS.now + TS.minutes(10)))
    #expect(card(module, runtime, at: TS.now + 60).stateID == "X1-Shield-Open")
    var off = module
    off.isEnabled = false
    #expect(card(off) == .open(until: nil))
  }

  @Test func shieldGenericForANilSlot() {
    #expect(card(nil) == .generic)
    #expect(ShieldTopCard(nil) == .generic)
    #expect(card(nil).stateID == "X1-Shield-Generic")
  }

  @Test func everyShieldStateHasItsOwnCard() throws {
    var nudge = TS.module(.social)
    nudge.nudge.openCap = 1
    var capped = ModuleRuntime(module: nudge, now: TS.now, calendar: TS.cal)
    try capped.recordNudgeOpen(module: nudge, now: TS.now - TS.hours(2))
    var open = ModuleRuntime(module: TS.module(.social), now: TS.now, calendar: TS.cal)
    try open.recordNudgeOpen(module: TS.module(.social), now: TS.now)
    let cards = [
      card(TS.module(.social)),
      card(nudge, capped),
      card(TS.module(.gaming)),
      card(TS.module(.gambling), partner: true),
      card(TS.module(.gambling)),
      card(TS.module(.gambling, lock: TS.lock(days: 3))),
      card(TS.module(.social), open, at: TS.now + 1),
      card(nil),
    ]
    #expect(
      cards.map(\.stateID) == [
        "X1-Shield-Nudge", "X1-Shield-CapReached", "X1-Shield-Commit", "X1-Shield-Lockdown-Paired",
        "X1-Shield-Lockdown-Solo", "X1-Shield-LockActive", "X1-Shield-Open", "X1-Shield-Generic",
      ])
    #expect(Set(cards.map(\.stateID)).count == cards.count)
  }
}
