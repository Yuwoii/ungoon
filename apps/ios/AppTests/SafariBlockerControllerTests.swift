import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Step 7 slice 3 (note 09 §6, §7, §9.1, §10 AppTests): the Safari blocker wiring in `AppModel` +
/// `SafariBlockerController` + M9's `SafariListStore`, all on `FakeSafariBlockerAdapter`.
@MainActor
@Suite("Step 7 Safari blocker (controller, M9 section)")
struct SafariBlockerControllerTests {
  static let lists = SafariListSource(
    load: {
      SafariBlockerLists(porn: ["porn-a.example", "porn-b.example"], gambling: ["bet.example"])
    },
    summary: SafariListSummary(date: "2026-12-09", pornCount: 41838, gamblingCount: 4820))

  struct Harness {
    let model: AppModel
    let safari: FakeSafariBlockerAdapter
    let meta: InMemorySafariBlockerMetaStore
    let partner: FakePartnerService
  }

  static func harness(
    modules: [Module], paired: Bool = false,
    safari: FakeSafariBlockerAdapter = FakeSafariBlockerAdapter(),
    meta: InMemorySafariBlockerMetaStore = InMemorySafariBlockerMetaStore()
  ) async -> Harness {
    let partner = FakePartnerService()
    if paired {
      partner.account = PreviewData.alex
      partner.partnerState = .paired(PreviewData.sam)
    }
    let screenTime = FakeScreenTimeAdapter(status: .approved)
    var env = AppEnvironment.fake(
      screenTime: screenTime, partner: partner, safari: safari, safariMeta: meta,
      safariLists: lists)
    env.fakeScreenTime = nil
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = true
    snapshot.modules = modules
    let model = AppModel(environment: env, snapshot: snapshot)
    await model.refresh()
    return Harness(model: model, safari: safari, meta: meta, partner: partner)
  }

  static func porn(own: Set<String> = [], enabled: Bool = true) -> Module {
    var module = Module.withDefaults(.porn)
    module.level = .commit
    module.isEnabled = enabled
    module.webFilter.customDomains = own
    return module
  }

  static func text(_ data: Data?) -> String {
    data.map { String(decoding: $0, as: UTF8.self) } ?? ""
  }

  // MARK: Rules

  static let builtCanaryOnly = Data(("[" + SafariBlockerRules.canaryRuleJSON + "]").utf8)

  @Test("No web module: the canary-only file is written, the blocker is Off, nothing is expected")
  func noWebModuleWritesCanaryOnly() async {
    let h = await Self.harness(modules: [])
    #expect(await h.safari.ruleFile == Self.builtCanaryOnly)
    #expect(h.model.safariBlocker.status == .off)
    #expect(h.meta.stored?.expectedEnabled != true)
    #expect(h.model.safariBlocker.heartbeatValue == .notSetUp)
  }

  @Test(
    "Porn on: expectedEnabled is written, the list and own sites are in the file, status Not set up"
  )
  func pornBuildsRules() async {
    let h = await Self.harness(modules: [Self.porn(own: ["mine.example"])])
    #expect(h.meta.stored?.expectedEnabled == true)
    let file = Self.text(await h.safari.ruleFile)
    #expect(file.contains("*porn-a.example"))
    #expect(file.contains("*mine.example"))
    #expect(!file.contains("bet.example"))
    #expect(h.model.safariBlocker.status == .notSetUp)
    #expect(h.model.safariBlocker.heartbeatValue == .notSetUp)
  }

  @Test(
    "An unchanged foreground neither writes nor reloads (§5.2); a new process rewrites a lost file (§9.1)"
  )
  func unchangedSkipsAndReinstallRebuilds() async {
    let h = await Self.harness(modules: [Self.porn()])
    let writes = await h.safari.writeCount
    let reloads = await h.safari.reloadCount
    await h.model.refresh()
    #expect(await h.safari.writeCount == writes)
    #expect(await h.safari.reloadCount == reloads)
    // Delete + reinstall: the switch stays, the App Group file is gone; the first launch writes it again.
    await h.safari.setSwitch(on: true)
    await h.safari.simulateReinstall()
    let again = await Self.harness(modules: [Self.porn()], safari: h.safari)
    #expect(Self.text(await again.safari.ruleFile).contains("*porn-a.example"))
    #expect(again.model.safariBlocker.status == .on)
  }

  @Test(
    "Adding an own site rebuilds through persist(); more than 10 stay in Safari only for Screen Time"
  )
  func ownSitesGoIntoTheSafariList() async {
    let own = Set((1...12).map { "own\($0).example" })
    let h = await Self.harness(modules: [Self.porn(own: own)])
    let file = Self.text(await h.safari.ruleFile)
    #expect(own.allSatisfy { file.contains("*\($0)") })
    let store = WebBlockingStore(app: h.model, slot: .porn)
    #expect(store.ownSitesCount == "12 of 500")
    #expect(
      store.ownSitesScreenTimeNote
        == "The first 10 sites you add also block in other browsers and apps. The others block in Safari only."
    )
  }

  // MARK: §7.2 truth table through the app

  @Test(
    "Switched off in Settings while paired: partner told once, heartbeat off; back on: heartbeat on"
  )
  func switchOffIsReportedOnce() async {
    let safari = FakeSafariBlockerAdapter(scenario: .on)
    let h = await Self.harness(modules: [Self.porn()], paired: true, safari: safari)
    #expect(h.model.safariBlocker.status == .on)
    await safari.setSwitch(on: false)
    await h.model.refresh()
    #expect(h.model.safariBlocker.status == .switchedOff)
    #expect(h.partner.sentTamperEvents.filter { $0.kind == .webBlockerOff }.count == 1)
    #expect(h.partner.sentHeartbeats.last?.webBlockerState == .off)
    await h.model.refresh()
    #expect(h.partner.sentTamperEvents.filter { $0.kind == .webBlockerOff }.count == 1)
    await safari.setSwitch(on: true)
    await h.model.refresh()
    #expect(h.model.safariBlocker.status == .on)
    #expect(h.partner.sentHeartbeats.last?.webBlockerState == .on)
    #expect(h.partner.sentTamperEvents.filter { $0.kind == .webBlockerOff }.count == 1)
  }

  @Test("Reload fails twice: Not working, no partner alert; Try again recovers")
  func reloadFaultIsUserOnly() async {
    let safari = FakeSafariBlockerAdapter(scenario: .on)
    await safari.failNextReloads(2)
    let h = await Self.harness(modules: [Self.porn()], paired: true, safari: safari)
    #expect(h.model.safariBlocker.status == .notWorking(.reloadFailed))
    #expect(h.partner.sentHeartbeats.last?.webBlockerState == .fault)
    #expect(h.partner.sentTamperEvents.isEmpty)
    let store = SafariListStore(app: h.model)
    #expect(store.action == .tryAgain)
    await store.performAction()
    #expect(h.model.safariBlocker.status == .on)
  }

  @Test(
    "Turning the module off (Ungoon's own change) is no tamper, even with the switch off afterwards"
  )
  func ownChangeIsNoTamper() async {
    let safari = FakeSafariBlockerAdapter(scenario: .on)
    let h = await Self.harness(modules: [Self.porn()], paired: true, safari: safari)
    await h.model.commit(Self.porn(enabled: false))
    await safari.setSwitch(on: false)
    await h.model.refresh()
    #expect(h.meta.stored?.expectedEnabled == false)
    #expect(h.model.safariBlocker.status == .off)
    #expect(h.partner.sentTamperEvents.filter { $0.kind == .webBlockerOff }.isEmpty)
    #expect(await h.safari.ruleFile == Self.builtCanaryOnly)
  }

  @Test("The background check-in reads the switch without building rules")
  func backgroundReadsOnly() async {
    let safari = FakeSafariBlockerAdapter(scenario: .on)
    let h = await Self.harness(modules: [Self.porn()], paired: true, safari: safari)
    let writes = await safari.writeCount
    await safari.setSwitch(on: false)
    await h.model.backgroundCheckIn()
    #expect(await safari.writeCount == writes)
    #expect(h.model.safariBlocker.status == .switchedOff)
    #expect(h.partner.sentHeartbeats.last?.webBlockerState == .off)
  }

  // MARK: M9 section, setup, Test now

  @Test(
    "Setup: Settings rate limit says wait; after Settings the next 'on' foreground runs Test now once"
  )
  func setupOpensSettingsAndTestsOnce() async {
    let h = await Self.harness(modules: [Self.porn()])
    let store = SafariListStore(app: h.model)
    #expect(store.action == .setUp)
    await store.performAction()
    #expect(store.isSetupPresented)
    await store.openSettings()
    #expect(!store.isSetupPresented)
    #expect(await h.safari.openSettingsCount == 1)
    store.isSetupPresented = true
    await store.openSettings()
    #expect(store.settingsMessage == .wait)
    #expect(store.settingsMessageText == "Wait a few seconds, then try again.")
    store.isSetupPresented = false
    // The earlier successful open still counts: switching on runs the test once on the next foreground.
    await h.safari.setSwitch(on: true)
    await h.model.refresh()
    // Review L1: the test runs in its own task after the heartbeat.
    await h.model.safariBlocker.autoTestTask?.value
    #expect(h.model.safariBlocker.lastTest == .blocking)
    #expect(store.testResultText == "Test passed: Safari blocked the test page.")
    #expect(!h.model.safariBlocker.testAfterSetup)
  }

  @Test("Test now never runs by itself on a plain launch")
  func noSilentTest() async {
    let h = await Self.harness(
      modules: [Self.porn()], safari: FakeSafariBlockerAdapter(scenario: .on))
    #expect(h.model.safariBlocker.lastTest == nil)
    await h.model.safariBlocker.runTest()
    #expect(h.model.safariBlocker.lastTest == .blocking)
  }

  @Test("Status copy and the list title")
  func copy() async {
    let h = await Self.harness(modules: [Self.porn()])
    let store = SafariListStore(app: h.model)
    #expect(
      store.title == "Safari list (~47000 sites)" || store.title == "Safari list (~47,000 sites)")
    #expect(store.statusText == "Not set up")
    #expect(store.limitsText.contains("can't see that"))
    #expect(!store.limitsText.lowercased().contains(".example"))
    #expect(WebBlockingStore(app: h.model, slot: .porn).showsBrowserTip)
  }

  @Test("The manifest summary reads date and counts")
  func manifestSummary() {
    let json = #"{"date":"2026-12-09","lists":{"porn":{"count":41838},"gambling":{"count":4820}}}"#
    let summary = BundledSafariBlockerLists.summary(manifest: Data(json.utf8))
    #expect(summary == SafariListSummary(date: "2026-12-09", pornCount: 41838, gamblingCount: 4820))
    #expect(summary?.approximateCount == 47000)
    #expect(BundledSafariBlockerLists.summary(manifest: Data("{}".utf8)) == nil)
  }

  // MARK: Review fixes (H2, H3, M1, M2, L1)

  @Test("H2: Safari runs only the backup rules; Test now says so and reloads the list")
  func H2_backupOnlyIsDetectedAndReloaded() async throws {
    let safari = FakeSafariBlockerAdapter(scenario: .on)
    let h = await Self.harness(modules: [Self.porn()], safari: safari)
    let built = try #require(await safari.ruleFile)
    // Safari asked while the file was missing (reinstall), then the file came back without a reload.
    await safari.simulateReinstall()
    await safari.setSwitch(on: true)
    try await safari.writeRules(built)
    #expect(await safari.servedRules == SafariBlockerRules.fallbackRules)
    let reloads = await safari.reloadCount
    await h.model.safariBlocker.runTest()
    #expect(h.model.safariBlocker.lastTest == .backupOnly)
    #expect(SafariListStore(app: h.model).testResultText?.contains("backup rules") == true)
    // The forced reload put the full list in place; the next test passes.
    #expect(await safari.reloadCount == reloads + 1)
    await h.model.safariBlocker.runTest()
    #expect(h.model.safariBlocker.lastTest == .blocking)
  }

  @Test("H3: the digest of the last successful reload is in the meta; a failed reload is retried next foreground")
  func H3_digestStoredOnlyAfterSuccessfulReload() async {
    let safari = FakeSafariBlockerAdapter(scenario: .on)
    await safari.failNextReloads(2)
    let h = await Self.harness(modules: [Self.porn()], safari: safari)
    #expect(h.meta.stored?.appliedRulesDigest == nil)
    #expect(await safari.ruleFile == nil)  // no previous file: the never-reloaded one was deleted
    // A new process (same App Group): the rules are applied again although nothing changed.
    let again = await Self.harness(modules: [Self.porn()], safari: safari, meta: h.meta)
    let file = await safari.ruleFile
    #expect(file != nil)
    #expect(h.meta.stored?.appliedRulesDigest == file.map(SHA256Digest.hex))
    #expect(again.model.safariBlocker.status == .on)
    // And a third process skips it.
    let reloads = await safari.reloadCount
    _ = await Self.harness(modules: [Self.porn()], safari: safari, meta: h.meta)
    #expect(await safari.reloadCount == reloads)
  }

  @Test("M1: a standing reload fault does not hide a real switch-off from the partner")
  func M1_switchOffWinsOverAStandingFault() async {
    let safari = FakeSafariBlockerAdapter(scenario: .on)
    let h = await Self.harness(modules: [Self.porn()], paired: true, safari: safari)
    #expect(h.model.safariBlocker.status == .on)
    await safari.failNextReloads(100)
    await h.model.commit(Self.porn(own: ["new.example"]))
    await h.model.refresh()
    #expect(h.model.safariBlocker.applyFault == .reloadFailed)
    #expect(h.model.safariBlocker.status == .notWorking(.reloadFailed))
    #expect(h.partner.sentHeartbeats.last?.webBlockerState == .fault)
    await safari.setSwitch(on: false)
    await h.model.refresh()
    #expect(h.model.safariBlocker.status == .switchedOff)
    #expect(h.partner.sentTamperEvents.filter { $0.kind == .webBlockerOff }.count == 1)
    #expect(h.partner.sentHeartbeats.last?.webBlockerState == .off)
  }

  @Test("M2: a background run that cannot read the meta leaves web_blocker_state out")
  func M2_unreadableMetaSendsNoState() async {
    let safari = FakeSafariBlockerAdapter(scenario: .off)
    let controller = SafariBlockerController(
      adapter: safari, metaStore: InMemorySafariBlockerMetaStore(), testRunner:
        FakeSafariBlockerTestRunner(adapter: safari), lists: .empty, retryDelay: .zero,
      autoTestDelay: .zero)
    await controller.background()
    #expect(controller.heartbeatValue == nil)
    // Read and not wanted: not_set_up is sent.
    let stored = InMemorySafariBlockerMetaStore(stored: SafariBlockerMeta(expectedEnabled: false))
    let known = SafariBlockerController(
      adapter: safari, metaStore: stored,
      testRunner: FakeSafariBlockerTestRunner(adapter: safari), lists: .empty, retryDelay: .zero,
      autoTestDelay: .zero)
    await known.background()
    #expect(known.heartbeatValue == .notSetUp)
  }

  @Test("L1: the setup test expires after 10 minutes")
  func L1_setupTestExpires() async throws {
    let h = await Self.harness(modules: [Self.porn()])
    _ = await h.model.safariBlocker.openSettings()
    #expect(h.model.safariBlocker.testAfterSetup)
    let clock = try #require(h.model.env.clock as? FixedClock)
    clock.now += SafariBlockerController.testAfterSetupWindow + 1
    await h.safari.setSwitch(on: true)
    await h.model.refresh()
    await h.model.safariBlocker.autoTestTask?.value
    #expect(h.model.safariBlocker.lastTest == nil)
    #expect(!h.model.safariBlocker.testAfterSetup)
  }

  @Test("L1: the setup test retries once when the canary still opened")
  func L1_setupTestRetriesOnce() async {
    let safari = FakeSafariBlockerAdapter(scenario: .on)
    let meta = InMemorySafariBlockerMetaStore()
    let runner = ScriptedTestRunner(canary: [.loaded, .failed])
    let controller = SafariBlockerController(
      adapter: safari, metaStore: meta, testRunner: runner, lists: .empty, retryDelay: .zero,
      autoTestDelay: .zero)
    _ = await controller.openSettings()
    await controller.foreground(modules: [Self.porn()])
    await controller.autoTestTask?.value
    #expect(controller.lastTest == .blocking)
    #expect(runner.canaryLoads == 2)
  }
}

/// Answers the built-rules canary from a script; everything else opens.
@MainActor
final class ScriptedTestRunner: SafariBlockerTestRunner {
  private var canary: [SafariBlockerTestLoad]
  private(set) var canaryLoads = 0

  init(canary: [SafariBlockerTestLoad]) { self.canary = canary }

  func load(_ address: URL) async -> SafariBlockerTestLoad {
    guard address.absoluteString == SafariBlockerRules.canaryURL else { return .loaded }
    canaryLoads += 1
    return canary.isEmpty ? .loaded : canary.removeFirst()
  }
}
