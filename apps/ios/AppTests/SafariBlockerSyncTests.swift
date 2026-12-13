import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Step 7 (plan 09 §6.1, §9.1, §10): the app model builds the Safari rules from the modules, reloads them only when
/// their bytes changed, and rebuilds them when the rule file is gone. Everything on `FakeSafariBlockerAdapter`.
@MainActor
@Suite("Safari blocker: sync (rules, reload, rule file)")
struct SafariBlockerSyncTests {
  typealias Fixture = SafariFixture

  static var pornAndGambling: [Module] { [Fixture.module(.porn), Fixture.module(.gambling)] }

  @Test("First foreground writes the rule file although the extension is not set up yet")
  func firstLaunchWritesTheRuleFile() async {
    let fixture = await Fixture.launched(modules: Self.pornAndGambling)
    #expect(await fixture.safari.applyCallCount == 1)
    #expect(await fixture.safari.storedRules == Fixture.rules([.porn, .gambling]))
    // A reload returns "ok" while the extension is off, and Safari then holds nothing (plan 09 §9.1).
    #expect(await fixture.safari.loadedRules == nil)
    let coordinator = fixture.model.safariBlocker
    #expect(coordinator.lastReloadReason == .firstLaunch)
    #expect(coordinator.meta?.expectedEnabled == true)
    #expect(coordinator.meta?.listVersion == Fixture.lists.version)
    #expect(
      coordinator.meta?.rulesFingerprint
        == SafariBlockerRules.fingerprint(of: Fixture.rules([.porn, .gambling])))
    #expect(coordinator.ruleSummary == SafariBlockerRuleSummary(domainCount: 5, ruleCount: 2))
    #expect(coordinator.listInfo?.version == 1)
    #expect(coordinator.listInfo?.totalCount == 5)
    #expect(coordinator.isSyncing == false)
    #expect(fixture.meta.meta == coordinator.meta, "the meta file holds what the store holds")
  }

  @Test("No module with a web filter: the canary-only file is written and the list is not expected")
  func nothingOnWritesTheCanaryOnly() async {
    let fixture = await Fixture.launched(modules: [Fixture.module(.social)])
    #expect(await fixture.safari.storedRules == SafariBlockerRules.canaryOnly)
    #expect(fixture.model.safariBlocker.expectedEnabled == false)
    #expect(fixture.model.safariBlocker.rowStatus == .off)
  }

  @Test(
    "No reload when the rule bytes are unchanged: a second foreground, and an edit that is not a web change"
  )
  func unchangedBytesAreNotReloaded() async throws {
    let fixture = await Fixture.launched(modules: [Fixture.module(.porn)])
    #expect(await fixture.safari.applyCallCount == 1)
    await fixture.model.refresh()
    await fixture.model.refresh()
    #expect(await fixture.safari.applyCallCount == 1)

    var stricter = try #require(fixture.model.modules[.porn])
    stricter.commit.allowanceMinutes -= RuleConstants.allowanceStepMinutes
    #expect(fixture.model.gate(for: stricter) == .applyNow)
    await fixture.model.commit(stricter)
    await fixture.model.safariBlocker.waitUntilIdle()
    #expect(await fixture.safari.applyCallCount == 1)
    #expect(fixture.pacing.sleeps.isEmpty)
  }

  @Test("A weakening that passed its gate (web filter off) rebuilds and reloads the rules")
  func weakeningRebuildsAndReloads() async {
    let fixture = await Fixture.launched(modules: Self.pornAndGambling)
    let store = fixture.webStore(.porn)
    await store.setFilter(false)
    // Nothing changes while the gate is open.
    #expect(await fixture.safari.applyCallCount == 1)
    #expect(await fixture.passGate(of: store))
    #expect(fixture.model.modules[.porn]?.webFilter.adultFilter == false)
    #expect(await fixture.safari.applyCallCount == 2)
    #expect(await fixture.safari.storedRules == Fixture.rules([.gambling]))
    #expect(fixture.model.safariBlocker.lastReloadReason == .rulesChanged)
    #expect(fixture.model.safariBlocker.expectedEnabled, "the gambling list is still wanted")
    #expect(fixture.webBlockerOffReports.isEmpty, "Ungoon's own change is never a switch-off")
  }

  @Test(
    "Removing an own site through its gate (remove_custom_domain) takes it out of the Safari rules")
  func removedOwnSiteLeavesTheRules() async {
    let fixture = await Fixture.launched(modules: [Fixture.module(.custom1, own: ["a.example"])])
    #expect(await fixture.safari.storedRules == Fixture.rules([], ownSites: ["a.example"]))
    #expect(fixture.model.safariBlocker.expectedEnabled)
    let store = fixture.webStore(.custom1)
    await store.removeSite("a.example")
    #expect(await fixture.passGate(of: store))
    #expect(await fixture.safari.storedRules == SafariBlockerRules.canaryOnly)
    #expect(fixture.model.ownSites(for: .custom1).isEmpty)
    #expect(fixture.model.safariBlocker.expectedEnabled == false)
  }

  @Test(
    "The rule file is missing although the switch reads on (delete + reinstall): rebuilt and reloaded"
  )
  func missingRuleFileIsRebuilt() async {
    let safari = FakeSafariBlockerAdapter(state: .on)
    let fixture = await Fixture.launched(modules: [Fixture.module(.porn)], safari: safari)
    #expect(await safari.loadedRules == Fixture.rules([.porn]))
    #expect(await safari.applyCallCount == 1)

    await safari.removeStoredRules()
    #expect(
      await safari.loadedRules == SafariBlockerRules.fallbackOnly, "only the fallback is loaded")
    await fixture.model.refresh()
    #expect(await safari.applyCallCount == 2)
    #expect(await safari.loadedRules == Fixture.rules([.porn]))
    #expect(fixture.model.safariBlocker.lastReloadReason == .ruleFileMissing)
    #expect(fixture.webBlockerOffReports.isEmpty)
  }

  @Test(
    "A failed reload is retried once after 2 s, then it is a fault; the meta is not saved and the next sync tries again"
  )
  func failedReloadIsAFaultAndNotRecorded() async {
    let safari = FakeSafariBlockerAdapter(state: .on)
    await safari.failNextApply(.reloadFailed, times: 2)
    let fixture = await Fixture.launched(modules: [Fixture.module(.porn)], safari: safari)
    let coordinator = fixture.model.safariBlocker
    #expect(await safari.applyCallCount == 2)
    #expect(fixture.pacing.sleeps == [2])
    #expect(coordinator.reloadFault == .reloadFailed)
    #expect(coordinator.meta?.rulesFingerprint == nil, "never recorded after a failure")
    #expect(coordinator.rowStatus == .notWorking)
    // A fault never reaches the partner: no tamper report, and the heartbeat says what the switch says.
    #expect(fixture.webBlockerOffReports.isEmpty)
    #expect(fixture.lastHeartbeatState == .on)

    await fixture.model.refresh()
    #expect(await safari.applyCallCount == 3)
    #expect(coordinator.reloadFault == nil)
    #expect(coordinator.meta?.rulesFingerprint != nil)
    #expect(coordinator.rowStatus == .on)
  }

  @Test(
    "Review H3: a reload that failed after rules were applied is planned again, also with the same bytes"
  )
  func failedReloadIsNeverTakenForUnchanged() async {
    let safari = FakeSafariBlockerAdapter(state: .on)
    let fixture = await Fixture.launched(modules: [Fixture.module(.porn)], safari: safari)
    let coordinator = fixture.model.safariBlocker
    #expect(coordinator.meta?.rulesFingerprint != nil)
    // "Try again" with unchanged rules, and the reload fails twice.
    await safari.failNextApply(.reloadFailed, times: 2)
    await fixture.model.retrySafariBlocker()
    #expect(coordinator.reloadFault == .reloadFailed)
    #expect(coordinator.meta?.rulesFingerprint == nil, "cleared before the reload, not restored")
    #expect(fixture.meta.meta?.rulesFingerprint == nil, "and saved that way")
    let applies = await safari.applyCallCount

    // A new process (the old one was killed, or the user reopens the app): the same rules are reloaded.
    let relaunched = Fixture.stored(
      modules: [Fixture.module(.porn)], safari: safari,
      meta: InMemorySafariBlockerMetaStore(meta: fixture.meta.meta))
    await relaunched.model.refresh()
    #expect(await safari.applyCallCount == applies + 1)
    #expect(relaunched.model.safariBlocker.reloadFault == nil)
    #expect(relaunched.meta.meta?.rulesFingerprint != nil)
    // Then unchanged really means no reload.
    await relaunched.model.refresh()
    #expect(await safari.applyCallCount == applies + 1)
  }

  @Test(
    "Review M2: no meta file and no sync yet (background run): the heartbeat leaves the state out")
  func missingMetaInTheBackgroundSendsNoState() async throws {
    let safari = FakeSafariBlockerAdapter(state: .off)
    let fixture = Fixture.stored(modules: [Fixture.module(.porn)], safari: safari)
    await fixture.model.backgroundCheckIn()
    #expect(fixture.partner.sentHeartbeats.count == 1)
    #expect(fixture.lastHeartbeatState == nil, "never not_set_up from a stand-in meta")
    #expect(fixture.webBlockerOffReports.isEmpty)
    // Once a foreground wrote what Ungoon wants, the state is known.
    await fixture.model.refresh()
    #expect(fixture.lastHeartbeatState == .notSetUp, "never seen on by this install")
  }

  @Test("One failure, then the retry works: no fault")
  func retryThatWorksIsNoFault() async {
    let safari = FakeSafariBlockerAdapter(state: .on)
    await safari.failNextApply(.storageFailed)
    let fixture = await Fixture.launched(modules: [Fixture.module(.porn)], safari: safari)
    #expect(await safari.applyCallCount == 2)
    #expect(fixture.model.safariBlocker.reloadFault == nil)
    #expect(await safari.storedRules == Fixture.rules([.porn]))
  }

  @Test("Two changes in quick succession: the second reload waits for the 2 s spacing")
  func reloadsAreSpaced() async {
    let fixture = await Fixture.launched(modules: [Fixture.module(.custom1)])
    #expect(await fixture.model.addOwnSite("a.example", to: .custom1) == .added(inScreenTime: true))
    await fixture.model.safariBlocker.waitUntilIdle()
    #expect(await fixture.safari.applyCallCount == 2)
    #expect(fixture.pacing.sleeps == [2], "the first launch reload ended just before")
    #expect(await fixture.safari.storedRules == Fixture.rules([], ownSites: ["a.example"]))
  }

  @Test("\"Try again\" reloads even when nothing changed, and forgets the last test")
  func tryAgainForcesAReload() async {
    let safari = FakeSafariBlockerAdapter(state: .on)
    let fixture = await Fixture.launched(modules: [Fixture.module(.porn)], safari: safari)
    let coordinator = fixture.model.safariBlocker
    coordinator.recordTest(SafariBlockerProbe(canary: .loaded, control: .loaded))
    #expect(coordinator.lastTest == .rulesNotActive)
    #expect(coordinator.rowStatus == .notWorking)
    await fixture.model.retrySafariBlocker()
    #expect(await safari.applyCallCount == 2)
    #expect(coordinator.lastTest == nil)
    #expect(coordinator.rowStatus == .on)
    coordinator.recordTest(await safari.probe())
    #expect(coordinator.lastTest == .working)
  }

  @Test("Stored state that cannot be read (locked) or is damaged never rewrites the rules")
  func unreadableStateNeverSyncs() async {
    for answer in [LocalStateLoad.unreadable, .damaged] {
      let safari = FakeSafariBlockerAdapter(state: .on, storedRules: Fixture.rules([.porn]))
      let fixture = Fixture.stored(
        modules: [], safari: safari, storage: ScriptedStateStorage(answer: answer))
      await fixture.model.refresh()
      #expect(await safari.applyCallCount == 0)
      #expect(await safari.storedRules == Fixture.rules([.porn]))
    }
  }

  @Test(
    "A meta file that cannot be read: no sync, no conclusion, and the heartbeat leaves the state out"
  )
  func unreadableMetaDoesNothing() async {
    let meta = InMemorySafariBlockerMetaStore()
    meta.isUnreadable = true
    let safari = FakeSafariBlockerAdapter(state: .off)
    let fixture = await Fixture.launched(
      modules: [Fixture.module(.porn)], safari: safari, meta: meta)
    #expect(await safari.applyCallCount == 0)
    #expect(await safari.stateCallCount == 0)
    #expect(fixture.model.safariBlocker.rowStatus == nil)
    #expect(fixture.partner.sentHeartbeats.count == 1)
    #expect(fixture.lastHeartbeatState == nil)
    #expect(fixture.webBlockerOffReports.isEmpty)
    #expect(meta.saveCount == 0)
  }

  @Test(
    "A switched-off module contributes nothing (schedules do not count, owner decision 2026-12-09)"
  )
  func inputsFollowEnabledModules() async throws {
    let off = Fixture.module(.porn, own: ["a.example"], enabled: false)
    let fixture = await Fixture.launched(modules: [off, Fixture.module(.gambling)])
    #expect(fixture.model.safariBlockerInputs == SafariBlockerInputs(categories: [.gambling]))
    #expect(await fixture.safari.storedRules == Fixture.rules([.gambling]))
  }

  @Test("Settings: 15 s between opens, and the system's own rate limit is kept as a call time")
  func settingsThrottle() async {
    let fixture = await Fixture.launched(modules: [Fixture.module(.porn)])
    let coordinator = fixture.model.safariBlocker
    #expect(await coordinator.openSettings() == .opened)
    #expect(await coordinator.openSettings() == .wait(seconds: 15))
    #expect(await fixture.safari.openSettingsCallCount == 1, "too soon: the system is not called")
    fixture.pacing.advance(by: 15)
    await fixture.safari.failNextOpenSettings(.settingsRateLimited)
    #expect(await coordinator.openSettings() == .wait(seconds: 15))
    #expect(coordinator.settingsDecision == .wait(seconds: 15))
    fixture.pacing.advance(by: 15)
    await fixture.safari.failNextOpenSettings(.settingsUnavailable)
    #expect(await coordinator.openSettings() == .unavailable)
    #expect(coordinator.settingsDecision == .open, "an unavailable call starts no window")
  }

  @Test(
    "Setup in the Simulator: opening Settings plays the switch-on, the next read says on and Safari has the rules"
  )
  func setupThroughSettings() async {
    let fixture = await Fixture.launched(modules: [Fixture.module(.porn)])
    #expect(fixture.model.safariBlocker.rowStatus == .notSetUp)
    #expect(fixture.lastHeartbeatState == .notSetUp)
    await fixture.safari.setSwitchOnWhenSettingsOpen(true)
    #expect(await fixture.model.safariBlocker.openSettings() == .opened)
    #expect(await fixture.model.checkSafariBlocker() == .nothing)
    #expect(fixture.model.safariBlocker.rowStatus == .on)
    #expect(
      await fixture.safari.loadedRules == Fixture.rules([.porn]), "Safari pulled the stored file")
    #expect(await fixture.safari.probe().result == .working)
  }
}
