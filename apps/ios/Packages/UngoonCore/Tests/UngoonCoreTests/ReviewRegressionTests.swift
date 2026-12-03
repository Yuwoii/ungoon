import Foundation
import Testing

@testable import UngoonCore

/// Regressions for the adversarial core-rules review (2026-12-03) not covered next to their rules.
@Suite("Review regressions: decoding, Commit weakening cooldown, streak gaps")
struct ReviewRegressionTests {
  // MARK: Decoded state cannot bypass validation

  static func lockJSON(start: Date, end: Date) throws -> Data {
    try JSONSerialization.data(withJSONObject: [
      "start": start.timeIntervalSinceReferenceDate, "end": end.timeIntervalSinceReferenceDate,
    ])
  }

  @Test func decodedLockPeriodIsBoundsChecked() throws {
    let good = TS.lock(days: 30)
    #expect(try JSONDecoder().decode(LockPeriod.self, from: JSONEncoder().encode(good)) == good)
    let absurd = TS.now.addingTimeInterval(1_000_000_000_000)  // ≈ year 33 658
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode(LockPeriod.self, from: Self.lockJSON(start: TS.now, end: absurd))
    }
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode(
        LockPeriod.self, from: Self.lockJSON(start: TS.now, end: TS.now - 60))
    }
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode(
        LockPeriod.self, from: Self.lockJSON(start: TS.now, end: TS.now + TS.hours(2)))
    }
  }

  @Test func decodedModuleWithForgedLockFailsToDecode() throws {
    let module = TS.module(.porn, lock: TS.lock(days: 7))
    let data = try JSONEncoder().encode(module)
    var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    object["lockPeriod"] = [
      "start": TS.now.timeIntervalSinceReferenceDate,
      "end": TS.now.addingTimeInterval(1_000_000_000_000).timeIntervalSinceReferenceDate,
    ]
    let forged = try JSONSerialization.data(withJSONObject: object)
    #expect(throws: DecodingError.self) { try JSONDecoder().decode(Module.self, from: forged) }
  }

  // MARK: LV-10 Commit weakening cooldown counts as an open

  @Test func weakeningCooldownCountsAsAnOpenWithoutOpening() throws {
    let module = TS.module(.gaming)
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    var proposed = module
    proposed.level = .nudge
    #expect(
      ChangePolicy.gate(
        from: module, to: proposed, hasPartner: false, runtime: runtime, now: TS.now,
        calendar: TS.cal) == .commitCooldown(seconds: 30, reasonMinimumCharacters: 15))

    #expect(throws: RuleError.cooldownNotStarted) {
      try runtime.completeWeakeningCooldown(
        module: module, reason: "I want the gentler level", now: TS.now)
    }
    runtime.startCommitCooldown(module: module, now: TS.now)
    #expect(throws: RuleError.cooldownNotFinished(remainingSeconds: 10)) {
      try runtime.completeWeakeningCooldown(
        module: module, reason: "I want the gentler level", now: TS.now + 20)
    }
    #expect(throws: RuleError.reasonTooShort(minimum: 15)) {
      try runtime.completeWeakeningCooldown(module: module, reason: "short", now: TS.now + 30)
    }
    try runtime.completeWeakeningCooldown(
      module: module, reason: "I want the gentler level", now: TS.now + 30)
    #expect(runtime.usage.commitOpens == 1)
    #expect(runtime.sessionUntil == nil)
    #expect(runtime.usage.allowanceUsedMinutes == 0)
    #expect(
      UnlockEngine.decide(
        module: module, runtime: runtime,
        context: DecisionContext(now: TS.now + 31, calendar: TS.cal, hasPartner: false)
      ).isShielded)
    // The next gate (and the next open) waits one step longer.
    #expect(
      ChangePolicy.gate(
        from: module, to: proposed, hasPartner: false, runtime: runtime, now: TS.now + 31,
        calendar: TS.cal) == .commitCooldown(seconds: 60, reasonMinimumCharacters: 15))
  }

  @Test func weakeningCooldownOnlyAtCommit() {
    let module = TS.module(.social)
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    #expect(throws: RuleError.notAllowedNow) {
      try runtime.completeWeakeningCooldown(
        module: module, reason: "I want the gentler level", now: TS.now)
    }
  }

  // MARK: ST-1 days the app did not run

  @Test func threeDayGapFillsCleanDays() throws {
    let module = TS.module(.porn)
    var runtime = ModuleRuntime(module: module, now: TS.date(2026, 12, 3, 9), calendar: TS.cal)
    let closed = runtime.rollOver(module: module, now: TS.date(2026, 12, 7, 9), calendar: TS.cal)
    #expect(
      closed.map(\.day) == [
        LocalDay(year: 2026, month: 12, day: 3), LocalDay(year: 2026, month: 12, day: 4),
        LocalDay(year: 2026, month: 12, day: 5), LocalDay(year: 2026, month: 12, day: 6),
      ])
    let days = closed.map { StreakDay(day: $0.day, outcome: StreakRules.outcome(for: $0)) }
    #expect(days.allSatisfy { $0.outcome == .clean })
    #expect(StreakCalculator.summary(of: days) == StreakSummary(current: 4, best: 4))
    #expect(runtime.usage.day == LocalDay(year: 2026, month: 12, day: 7))
  }

  @Test func gapWhileDisabledIsFrozen() {
    var module = TS.module(.porn)
    var runtime = ModuleRuntime(module: module, now: TS.date(2026, 12, 3, 9), calendar: TS.cal)
    module.isEnabled = false
    let closed = runtime.rollOver(module: module, now: TS.date(2026, 12, 6, 9), calendar: TS.cal)
    #expect(closed.dropFirst().allSatisfy { StreakRules.outcome(for: $0) == .frozen })
  }
}
