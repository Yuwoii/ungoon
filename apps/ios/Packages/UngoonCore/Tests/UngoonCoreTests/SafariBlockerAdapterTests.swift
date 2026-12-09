import Foundation
import Testing

@testable import UngoonCore

/// Plan 09 §6.1 / §9.1: the seam and the scriptable fake (Simulator, previews, tests).
@Suite("Safari blocker adapter fake (plan 09 §6.1, §9.1)")
struct SafariBlockerAdapterTests {
  static let rules = SafariBlockerRules.build(
    categories: [.porn], ownSites: [],
    lists: SafariBlockerLists(version: 1, date: "2026-12-09", domains: [.porn: ["a.example"]]))

  /// A settable clock for the fake's Settings rate limit.
  final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date
    init(_ value: Date) { self.value = value }
    var now: Date {
      lock.lock()
      defer { lock.unlock() }
      return value
    }
    func advance(_ seconds: TimeInterval) {
      lock.lock()
      value = value.addingTimeInterval(seconds)
      lock.unlock()
    }
  }

  // MARK: State machine

  @Test func state_startsNotSetUp_andFollowsTheSettingsSwitch() async {
    let fake = FakeSafariBlockerAdapter()
    #expect(await fake.state() == .notSetUp)
    await fake.setSwitch(on: true)
    #expect(await fake.state() == .on)
    await fake.setSwitch(on: false)
    // It was on once, so this is "switched off", not "not set up".
    #expect(await fake.state() == .off)
    await fake.setSwitch(on: true)
    #expect(await fake.state() == .on)
    #expect(await fake.stateCallCount == 4)
  }

  static let faultStates: [SafariBlockerState] = SafariBlockerFault.allCases.map { .fault($0) }
  static let startStates = [SafariBlockerState.notSetUp, .on, .off] + faultStates

  @Test(arguments: startStates)
  func state_canStartInEveryState(start: SafariBlockerState) async {
    let fake = FakeSafariBlockerAdapter(state: start)
    #expect(await fake.state() == start)
  }

  @Test func state_scriptedFault_winsUntilCleared() async {
    let fake = FakeSafariBlockerAdapter(state: .on)
    await fake.setFault(.stateUnavailable)
    #expect(await fake.state() == .fault(.stateUnavailable))
    // The switch is untouched underneath: a failing state call says nothing about it.
    await fake.setFault(nil)
    #expect(await fake.state() == .on)
  }

  // MARK: apply

  @Test func apply_recordsTheRuleBytes_andStoresThem() async throws {
    let fake = FakeSafariBlockerAdapter(state: .on)
    #expect(await !fake.hasStoredRules())
    try await fake.apply(Self.rules)
    #expect(await fake.hasStoredRules())
    #expect(await fake.appliedRules == [Self.rules])
    #expect(await fake.storedRules == Self.rules)
    #expect(await fake.loadedRules == Self.rules)
    #expect(await fake.applyCallCount == 1)
  }

  @Test func apply_returnsOKWhileTheExtensionIsOff_butSafariLoadsNothing() async throws {
    // Spike finding (§9.1): a reload returns "ok" even when the extension is off. Success proves nothing.
    for start in [SafariBlockerState.notSetUp, .off] {
      let fake = FakeSafariBlockerAdapter(state: start)
      try await fake.apply(Self.rules)
      #expect(await fake.storedRules == Self.rules)
      #expect(await fake.loadedRules == nil)
      #expect(await fake.probe().result == .rulesNotActive)
      // Safari pulls the stored file itself once the switch goes on (§9.1).
      await fake.setSwitch(on: true)
      #expect(await fake.loadedRules == Self.rules)
      #expect(await fake.probe().result == .working)
    }
  }

  @Test func apply_scriptedFailures_keepTheLastGoodRules() async throws {
    let fake = FakeSafariBlockerAdapter(state: .on)
    try await fake.apply(Self.rules)
    await fake.failNextApply(.reloadFailed, times: 2)
    for _ in 0..<2 {
      await #expect(throws: SafariBlockerError.reloadFailed) {
        try await fake.apply(SafariBlockerRules.canaryOnly)
      }
    }
    #expect(await fake.storedRules == Self.rules)
    #expect(await fake.loadedRules == Self.rules)
    #expect(await fake.appliedRules == [Self.rules])
    #expect(await fake.applyCallCount == 3)
    // The script is used up: the next apply works.
    try await fake.apply(SafariBlockerRules.canaryOnly)
    #expect(await fake.storedRules == SafariBlockerRules.canaryOnly)
    #expect(await fake.applyCallCount == 4)
  }

  @Test(arguments: [SafariBlockerError.storageFailed, .reloadFailed, .rulesRejected])
  func apply_canFailWithEveryApplyError(error: SafariBlockerError) async {
    let fake = FakeSafariBlockerAdapter(state: .on)
    await fake.failNextApply(error)
    await #expect(throws: error) { try await fake.apply(Self.rules) }
    #expect(await !fake.hasStoredRules())
  }

  @Test func missingRuleFile_switchStaysOn_onlyTheFallbackIsLoaded() async throws {
    // Spike finding (§9.1): delete + reinstall keeps the switch on, but the rule file is gone.
    let fake = FakeSafariBlockerAdapter(state: .on)
    try await fake.apply(Self.rules)
    await fake.removeStoredRules()
    #expect(await fake.state() == .on)
    #expect(await !fake.hasStoredRules())
    #expect(await fake.loadedRules == SafariBlockerRules.fallbackOnly)
    // The fallback has its own canary, so "Test now" sees that only the backup is loaded.
    let probe = await fake.probe()
    #expect(probe == SafariBlockerProbe(canary: .loaded, control: .loaded, fallback: .blocked))
    #expect(probe.result == .rulesNotActive)
    #expect(probe.isBackupOnly)
  }

  @Test func probe_fullRulesLoaded_needsNoFallbackLoad() async throws {
    let fake = FakeSafariBlockerAdapter(state: .on)
    try await fake.apply(Self.rules)
    let probe = await fake.probe()
    #expect(probe == SafariBlockerProbe(canary: .blocked, control: .loaded))
    #expect(!probe.isBackupOnly)
  }

  @Test func switchOnWithoutStoredRules_loadsTheFallback() async {
    let fake = FakeSafariBlockerAdapter()
    await fake.setSwitch(on: true)
    #expect(await fake.loadedRules == SafariBlockerRules.fallbackOnly)
    await fake.setSwitch(on: false)
    #expect(await fake.loadedRules == nil)
  }

  // MARK: Settings

  @Test func openSettings_countsCalls_andCanSwitchTheExtensionOn() async throws {
    let fake = FakeSafariBlockerAdapter()
    try await fake.openSettings()
    #expect(await fake.openSettingsCallCount == 1)
    #expect(await fake.settingsOpenedCount == 1)
    #expect(await fake.state() == .notSetUp)
    // The Simulator and previews have no Settings page: the fake can play the user switching it on.
    await fake.setSwitchOnWhenSettingsOpen(true)
    try await fake.openSettings()
    #expect(await fake.state() == .on)
  }

  @Test func openSettings_scriptedRateLimit_throwsOnce() async throws {
    let fake = FakeSafariBlockerAdapter()
    await fake.failNextOpenSettings(.settingsRateLimited)
    await #expect(throws: SafariBlockerError.settingsRateLimited) { try await fake.openSettings() }
    #expect(await fake.openSettingsCallCount == 1)
    #expect(await fake.settingsOpenedCount == 0)
    try await fake.openSettings()
    #expect(await fake.settingsOpenedCount == 1)
  }

  @Test func openSettings_withAClock_isRateLimitedLikeTheSystem() async throws {
    // Spike (§9.1): a call 7 s after the previous one failed with SFErrorDomain 6; about 15 s worked.
    let clock = TestClock(TS.now)
    let fake = FakeSafariBlockerAdapter(settingsClock: { clock.now })
    try await fake.openSettings()
    clock.advance(7)
    await #expect(throws: SafariBlockerError.settingsRateLimited) { try await fake.openSettings() }
    clock.advance(8)
    try await fake.openSettings()
    #expect(await fake.openSettingsCallCount == 3)
    #expect(await fake.settingsOpenedCount == 2)
  }

  // MARK: Probe ("Test now" in the Simulator)

  @Test func probe_offlineIsInconclusive() async throws {
    let fake = FakeSafariBlockerAdapter(state: .on)
    try await fake.apply(Self.rules)
    #expect(await fake.probe(online: false).result == .inconclusive)
    #expect(
      await fake.probe(online: true) == SafariBlockerProbe(canary: .blocked, control: .loaded))
  }

  // MARK: Seam

  @Test func theFakeIsUsableThroughTheProtocol() async throws {
    let adapter: any SafariBlockerAdapter = FakeSafariBlockerAdapter(state: .on)
    try await adapter.apply(Self.rules)
    #expect(await adapter.state() == .on)
    #expect(await adapter.hasStoredRules())
    try await adapter.openSettings()
  }

  @Test func errors_mapToFaults_onlyForApplyErrors() {
    #expect(SafariBlockerError.storageFailed.fault == .storageFailed)
    #expect(SafariBlockerError.reloadFailed.fault == .reloadFailed)
    #expect(SafariBlockerError.rulesRejected.fault == .rulesRejected)
    #expect(SafariBlockerError.settingsRateLimited.fault == nil)
    #expect(SafariBlockerError.settingsUnavailable.fault == nil)
  }
}
