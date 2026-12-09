import Foundation
import Testing

@testable import UngoonCore

/// Note 09 §6.1 seam, §9.1 spike findings, fake adapter state machine.
@Suite("Step 7 Safari blocker adapter + fake")
struct SafariBlockerAdapterTests {
  let rulesA = Data("[1]".utf8)
  let rulesB = Data("[2]".utf8)
  var digestA: String { SHA256Digest.hex(rulesA) }

  @Test func scenariosStartWhereScripted() async {
    #expect(await FakeSafariBlockerAdapter(scenario: .notSetUp).state() == .notSetUp)
    #expect(await FakeSafariBlockerAdapter(scenario: .on).state() == .on)
    #expect(await FakeSafariBlockerAdapter(scenario: .off).state() == .off)
    #expect(await FakeSafariBlockerAdapter(scenario: .fault).state() == .fault(.stateCallFailed))
  }

  @Test func s91ReloadIsOkWhileOffButSafariTakesNothing() async throws {
    let fake = FakeSafariBlockerAdapter(scenario: .notSetUp)
    #expect(try await fake.applyRules(rulesA, lastAppliedDigest: nil, retryDelay: .zero) == .applied)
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
    // Review H2: the fallback blocks only its own canary, never the built-rules one.
    #expect(await fake.blocks(SafariBlockerRules.fallbackCanaryURL))
    #expect(await !fake.blocksCanary)
    // First launch rebuilds: the missing file is never "unchanged".
    #expect(try await fake.applyRules(rulesA, lastAppliedDigest: nil, retryDelay: .zero) == .applied)
    #expect(await fake.servedRules == rulesA)
  }

  @Test func s52UnchangedBytesSkipWriteAndReload() async throws {
    let fake = FakeSafariBlockerAdapter(scenario: .on, ruleFile: rulesA)
    #expect(
      try await fake.applyRules(rulesA, lastAppliedDigest: digestA, retryDelay: .zero) == .unchanged)
    #expect(await fake.writeCount == 0)
    #expect(await fake.reloadCount == 0)
  }

  @Test func sha256KnownVectors() {
    #expect(
      SHA256Digest.hex(Data())
        == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    #expect(
      SHA256Digest.hex(Data("abc".utf8))
        == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    #expect(
      SHA256Digest.hex(Data("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq".utf8))
        == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
    #expect(
      SHA256Digest.hex(Data(repeating: UInt8(ascii: "a"), count: 1_000_000))
        == "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0")
  }

  /// Review H3: the process is killed after the write and before the reload. The file holds the new bytes, but
  /// Safari never took them: the next run must reload (the stored digest is still the old one).
  @Test func H3_killedBetweenWriteAndReloadIsReloadedNextRun() async throws {
    let fake = FakeSafariBlockerAdapter(scenario: .on, ruleFile: rulesA)
    try await fake.writeRules(rulesB)  // … and the process dies here
    #expect(await fake.servedRules == rulesA)
    let outcome = try await fake.applyRules(rulesB, lastAppliedDigest: digestA, retryDelay: .zero)
    #expect(outcome == .applied)
    #expect(await fake.reloadCount == 1)
    #expect(await fake.servedRules == rulesB)
  }

  /// Review H3: a failed reload (both tries) is never "unchanged" on the next run, even if the file was not put back.
  @Test func H3_failedReloadIsRetriedOnTheNextRun() async throws {
    let fake = FakeSafariBlockerAdapter(scenario: .on, ruleFile: rulesA)
    await fake.failNextReloads(2)
    await #expect(throws: SafariBlockerError.reloadFailed) {
      try await fake.applyRules(rulesB, lastAppliedDigest: digestA, retryDelay: .zero)
    }
    // The caller did not store the digest of B; even with B in the file the next run reloads.
    try await fake.writeRules(rulesB)
    #expect(
      try await fake.applyRules(rulesB, lastAppliedDigest: digestA, retryDelay: .zero) == .applied)
    #expect(await fake.servedRules == rulesB)
  }

  /// Review H3: no previous file (fresh install / reinstall) and the reload fails twice: the never-reloaded file is
  /// deleted, so the extension serves its fallback instead of rules Safari never compiled.
  @Test func H3_failedReloadWithoutPreviousFileDeletesTheNewFile() async {
    let fake = FakeSafariBlockerAdapter(scenario: .on)
    await fake.failNextReloads(2)
    await #expect(throws: SafariBlockerError.reloadFailed) {
      try await fake.applyRules(rulesA, lastAppliedDigest: nil, retryDelay: .zero)
    }
    #expect(await fake.ruleFile == nil)
    #expect(await fake.removeCount == 1)
  }

  /// Review H3: delete + reinstall removes the file and the meta (same App Group); a stale digest with a missing file
  /// is never "unchanged" either.
  @Test func H3_reinstallAlwaysRebuilds() async throws {
    let fake = FakeSafariBlockerAdapter(scenario: .on, ruleFile: rulesA)
    await fake.simulateReinstall()
    #expect(
      try await fake.applyRules(rulesA, lastAppliedDigest: digestA, retryDelay: .zero) == .applied)
    #expect(await fake.servedRules == rulesA)
    await fake.simulateReinstall()
    #expect(
      try await fake.applyRules(rulesA, lastAppliedDigest: nil, retryDelay: .zero) == .applied)
  }

  @Test func s61ReloadRetriesOnceThenSucceeds() async throws {
    let fake = FakeSafariBlockerAdapter(scenario: .on, ruleFile: rulesA)
    await fake.failNextReloads(1)
    #expect(try await fake.applyRules(rulesB, lastAppliedDigest: digestA, retryDelay: .zero) == .appliedAfterRetry)
    #expect(await fake.reloadCount == 2)
    #expect(await fake.servedRules == rulesB)
  }

  @Test func s61SecondReloadFailureRestoresLastGoodAndThrows() async {
    let fake = FakeSafariBlockerAdapter(scenario: .on, ruleFile: rulesA)
    await fake.failNextReloads(2)
    await #expect(throws: SafariBlockerError.reloadFailed) {
      try await fake.applyRules(rulesB, lastAppliedDigest: digestA, retryDelay: .zero)
    }
    #expect(await fake.ruleFile == rulesA)
    #expect(await fake.reloadCount == 2)
    #expect(SafariBlockerError.reloadFailed.fault == .reloadFailed)
  }

  @Test func s61WriteFailureKeepsOldFileAndNeverReloads() async {
    let fake = FakeSafariBlockerAdapter(scenario: .on, ruleFile: rulesA)
    await fake.setWriteError(.appGroupUnavailable)
    await #expect(throws: SafariBlockerError.appGroupUnavailable) {
      try await fake.applyRules(rulesB, lastAppliedDigest: digestA, retryDelay: .zero)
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
    // Review L2: a rate-limited call never reached the system, so it does not restart the window.
    clock.advance(7)
    await #expect(throws: SafariBlockerError.settingsRateLimited(retryAfter: 1)) {
      try await fake.openSettings()
    }
    clock.advance(1)
    try await fake.openSettings()
    #expect(await fake.openSettingsCount == 2)
    #expect(await fake.limiter.lastAttempt == clock.now)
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
