import Foundation
import Testing

@testable import UngoonCore

/// S1-CapReached / S3-LockedUntil / S3-RequestPending: what the app writes to `shield.subtitleState.<slot>`.
@Suite("Block-screen subtitle state")
struct ShieldSubtitleRulesTests {
  private static func context(partner: Bool = false) -> DecisionContext {
    DecisionContext(now: TS.now, calendar: TS.cal, hasPartner: partner)
  }

  private static func runtime(_ module: Module) -> ModuleRuntime {
    ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
  }

  @Test func nudgeWithOpensLeftIsPlain() {
    let module = TS.module(.social, level: .nudge)
    #expect(
      ShieldSubtitleState.current(
        module: module, runtime: Self.runtime(module), context: Self.context()) == .plain)
  }

  @Test func nudgeCapUsedSaysNoOpensLeft() {
    let module = TS.module(.social, level: .nudge)
    var runtime = Self.runtime(module)
    runtime.useAllNudgeOpens(module: module)
    let dayEnd = try! #require(runtime.dayEndsAt)
    #expect(
      ShieldSubtitleState.current(module: module, runtime: runtime, context: Self.context())
        == .capReached(until: dayEnd))
    // The count resets at local midnight (LV-3): the state carries that end.
    #expect(dayEnd == TS.date(2026, 12, 4, 0))
  }

  @Test func capReachedExpiresAtTheEndOfItsDay() {
    let midnight = TS.date(2026, 12, 4, 0)
    let state = ShieldSubtitleState.capReached(until: midnight)
    #expect(state.effective(at: TS.now) == state)
    #expect(state.effective(at: midnight - 1) == state)
    #expect(state.effective(at: midnight) == .plain)
    #expect(state.effective(at: midnight + TS.hours(3)) == .plain)
  }

  @Test func lockedUntilExpiresOnceTheLockEnds() {
    let end = TS.now + TS.hours(2)
    let state = ShieldSubtitleState.lockedUntil(end)
    #expect(state.effective(at: TS.now) == state)
    #expect(state.effective(at: end) == .plain)
    #expect(state.effective(at: end + 60) == .plain)
  }

  @Test func plainNeverExpiresAndRequestPendingEndsWithTheRequest() {
    let pending = ShieldSubtitleState.requestPending(sentAt: TS.now)
    // UR-4: an unanswered request expires after 30 min, so "Request sent at …" goes with it.
    #expect(pending.effective(at: TS.now + TS.minutes(29)) == pending)
    #expect(pending.effective(at: TS.now + TS.minutes(30)) == .plain)
    #expect(ShieldSubtitleState.plain.effective(at: TS.now + TS.hours(48)) == .plain)
  }

  @Test func commitAllowanceUsedSaysTodaysMinutesAreUsed() {
    let module = TS.module(.gaming, level: .commit)
    var runtime = Self.runtime(module)
    #expect(module.commit.allowanceMinutes > 0)
    runtime.recordAllowanceUsed(minutes: module.commit.allowanceMinutes)
    let state = ShieldSubtitleState.current(
      module: module, runtime: runtime, context: Self.context())
    #expect(state == .allowanceUsed(until: TS.date(2026, 12, 4, 0)))
    #expect(state.effective(at: TS.date(2026, 12, 4, 0)) == .plain)
  }

  @Test func commitWithAllowanceLeftIsPlain() {
    let module = TS.module(.gaming, level: .commit)
    var runtime = Self.runtime(module)
    runtime.recordAllowanceUsed(minutes: max(0, module.commit.allowanceMinutes - 1))
    #expect(
      ShieldSubtitleState.current(module: module, runtime: runtime, context: Self.context())
        == .plain)
  }

  @Test func lockdownWithLockPeriodSaysLockedUntil() {
    let lock = TS.lock(days: 7)
    let module = TS.module(.gambling, level: .lockdown, lock: lock)
    #expect(
      ShieldSubtitleState.current(
        module: module, runtime: Self.runtime(module), context: Self.context())
        == .lockedUntil(lock.end))
    #expect(
      ShieldSubtitleState.current(
        module: module, runtime: Self.runtime(module), context: Self.context(partner: true))
        == .lockedUntil(lock.end))
  }

  @Test func lockdownWithARequestInFlightSaysRequestSent() {
    let module = TS.module(.porn, level: .lockdown)
    let sent = TS.now - 120
    #expect(
      ShieldSubtitleState.current(
        module: module, runtime: Self.runtime(module), context: Self.context(partner: true),
        requestSentAt: sent) == .requestPending(sentAt: sent))
  }

  @Test func lockdownWithoutLockPeriodAndCommitArePlain() {
    let lockdown = TS.module(.porn, level: .lockdown)
    let commit = TS.module(.gaming, level: .commit)
    #expect(
      ShieldSubtitleState.current(
        module: lockdown, runtime: Self.runtime(lockdown), context: Self.context(partner: true))
        == .plain)
    #expect(
      ShieldSubtitleState.current(
        module: commit, runtime: Self.runtime(commit), context: Self.context()) == .plain)
  }

  @Test func usingAllOpensNeverLiftsTheShield() {
    let module = TS.module(.social, level: .nudge)
    var runtime = Self.runtime(module)
    runtime.useAllNudgeOpens(module: module)
    #expect(runtime.sessionUntil == nil)
    #expect(runtime.usage.nudgeOpens == module.nudge.openCap)
    #expect(throws: RuleError.dailyOpenCapReached) {
      try runtime.recordNudgeOpen(module: module, now: TS.now)
    }
  }
}
