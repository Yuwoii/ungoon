import Foundation
import Testing

@testable import UngoonCore

/// Note 09 §6.1 seam, §9.1 spike findings, fake adapter state machine.
@Suite("Step 7 Safari blocker adapter + fake")
struct SafariBlockerAdapterTests {
  let rulesA = Data("[1]".utf8)
  let rulesB = Data("[2]".utf8)

  @Test func scenariosStartWhereScripted() async {
    #expect(await FakeSafariBlockerAdapter(scenario: .notSetUp).state() == .notSetUp)
    #expect(await FakeSafariBlockerAdapter(scenario: .on).state() == .on)
    #expect(await FakeSafariBlockerAdapter(scenario: .off).state() == .off)
    #expect(await FakeSafariBlockerAdapter(scenario: .fault).state() == .fault(.stateCallFailed))
  }

  @Test func s91ReloadIsOkWhileOffButSafariTakesNothing() async throws {
    let fake = FakeSafariBlockerAdapter(scenario: .notSetUp)
    #expect(try await fake.applyRules(rulesA, retryDelay: .zero) == .applied)
    #expect(await fake.servedRules == nil)
    #expect(await fake.blocksCanary == false)
    // Switching on makes Safari pull the file by itself.
    await fake.setSwitch(on: true)
    #expect(await fake.servedRules == rulesA)
    #expect(await fake.state() == .on)
    await fake.setSwitch(on: false)
    #expect(await fake.state() == .off)
  }

  @Test func s91ReinstallKeepsSwitchOnButLosesFileSoFallbackIsServed() async throws {
    let fake = FakeSafariBlockerAdapter(scenario: .on, ruleFile: rulesA)
    await fake.simulateReinstall()
    #expect(await fake.currentRules() == nil)
    #expect(await fake.state() == .on)
    try await fake.reload()
    #expect(await fake.servedRules == SafariBlockerRules.fallbackRules)
    // First launch rebuilds: the missing file is never "unchanged".
    #expect(try await fake.applyRules(rulesA, retryDelay: .zero) == .applied)
    #expect(await fake.servedRules == rulesA)
  }

  @Test func s52UnchangedBytesSkipWriteAndReload() async throws {
    let fake = FakeSafariBlockerAdapter(scenario: .on, ruleFile: rulesA)
    #expect(try await fake.applyRules(rulesA, retryDelay: .zero) == .unchanged)
    #expect(await fake.writeCount == 0)
    #expect(await fake.reloadCount == 0)
  }

  @Test func s61ReloadRetriesOnceThenSucceeds() async throws {
    let fake = FakeSafariBlockerAdapter(scenario: .on, ruleFile: rulesA)
    await fake.failNextReloads(1)
    #expect(try await fake.applyRules(rulesB, retryDelay: .zero) == .appliedAfterRetry)
    #expect(await fake.reloadCount == 2)
    #expect(await fake.servedRules == rulesB)
  }

  @Test func s61SecondReloadFailureRestoresLastGoodAndThrows() async {
    let fake = FakeSafariBlockerAdapter(scenario: .on, ruleFile: rulesA)
    await fake.failNextReloads(2)
    await #expect(throws: SafariBlockerError.reloadFailed) {
      try await fake.applyRules(rulesB, retryDelay: .zero)
    }
    #expect(await fake.ruleFile == rulesA)
    #expect(await fake.reloadCount == 2)
    #expect(SafariBlockerError.reloadFailed.fault == .reloadFailed)
  }

  @Test func s61WriteFailureKeepsOldFileAndNeverReloads() async {
    let fake = FakeSafariBlockerAdapter(scenario: .on, ruleFile: rulesA)
    await fake.setWriteError(.appGroupUnavailable)
    await #expect(throws: SafariBlockerError.appGroupUnavailable) {
      try await fake.applyRules(rulesB, retryDelay: .zero)
    }
    #expect(await fake.ruleFile == rulesA)
    #expect(await fake.reloadCount == 0)
    #expect(SafariBlockerError.appGroupUnavailable.fault == .writeFailed)
  }

  @Test func s91OpenSettingsIsRateLimitedTo15s() async throws {
    let clock = TestClock(TS.now)
    let fake = FakeSafariBlockerAdapter(scenario: .notSetUp, now: { clock.now })
    try await fake.openSettings()
    clock.advance(7)
    await #expect(throws: SafariBlockerError.settingsRateLimited(retryAfter: 8)) {
      try await fake.openSettings()
    }
    // The failed attempt restarts the window (conservative).
    clock.advance(14)
    await #expect(throws: SafariBlockerError.self) { try await fake.openSettings() }
    clock.advance(15)
    try await fake.openSettings()
    #expect(await fake.openSettingsCount == 2)
  }

  @Test func s91OpenSettingsOtherFailure() async {
    let fake = FakeSafariBlockerAdapter(scenario: .on, now: { TS.now })
    await fake.failNextOpenSettings(with: .settingsUnavailable)
    await #expect(throws: SafariBlockerError.settingsUnavailable) { try await fake.openSettings() }
    #expect(SafariBlockerError.settingsUnavailable.fault == nil)
  }

  @Test func limiterWaitTimes() {
    var limiter = SafariSettingsOpenLimiter()
    #expect(limiter.canOpen(now: TS.now))
    limiter.recordAttempt(at: TS.now)
    #expect(limiter.waitTime(now: TS.now.addingTimeInterval(10)) == 5)
    #expect(limiter.canOpen(now: TS.now.addingTimeInterval(15)))
    // Clock went backwards: wait the full interval.
    #expect(limiter.waitTime(now: TS.now.addingTimeInterval(-60)) == 15)
  }

  @Test func stateCallFailureAndRecovery() async {
    let fake = FakeSafariBlockerAdapter(scenario: .on)
    await fake.setStateCallFails(true)
    #expect(await fake.state() == .fault(.stateCallFailed))
    await fake.setStateCallFails(false)
    #expect(await fake.state() == .on)
  }

  /// End to end with the classifier: on → switched off in Settings → back on.
  @Test func fakeDrivesClassifier() async {
    let fake = FakeSafariBlockerAdapter(scenario: .notSetUp)
    var record = SafariBlockerRecord.initial
    func run() async -> SafariBlockerVerdict {
      let verdict = SafariBlockerTamperClassifier.classify(
        record: record, current: await fake.state(), expectedEnabled: true)
      record = verdict.record
      return verdict
    }
    #expect(await run().status == .notSetUp)
    await fake.setSwitch(on: true)
    #expect(await run().status == .on)
    await fake.setSwitch(on: false)
    #expect(await run().partner == .switchedOff)
    await fake.setSwitch(on: true)
    #expect(await run().partner == .restored)
  }
}

/// A settable clock for the rate limit (tests never read the wall clock).
final class TestClock: @unchecked Sendable {
  private let lock = NSLock()
  private var value: Date
  init(_ start: Date) { value = start }
  var now: Date { lock.withLock { value } }
  func advance(_ seconds: TimeInterval) { lock.withLock { value += seconds } }
}
