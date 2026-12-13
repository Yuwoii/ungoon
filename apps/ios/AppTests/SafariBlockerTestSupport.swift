import Foundation
import UngoonCore

@testable import Ungoon

/// Step 7: an onboarded app on fakes with handles to the Safari blocker fakes. The lists are
/// `SafariBlockerListBundle.sample` (five reserved example sites), never the bundled 46,000.
@MainActor
struct SafariFixture {
  let model: AppModel
  let partner: FakePartnerService
  let screenTime: FakeScreenTimeAdapter
  let safari: FakeSafariBlockerAdapter
  let meta: InMemorySafariBlockerMetaStore
  let pacing: FakeSafariBlockerPacing

  static let lists = SafariBlockerListBundle.sample.lists

  /// A module at Commit (its own gate, no partner needed) with one fake pick and `own` Screen Time sites.
  static func module(
    _ slot: ModuleSlot, own: Set<String> = [], level: Level = .commit, enabled: Bool = true
  ) -> Module {
    var picks = FakeSelection()
    picks.apps = ["App 1"]
    var module = Module.withDefaults(slot)
    module.level = level
    module.isEnabled = enabled
    module.targets = ShieldTargetSet(opaque: picks.opaque, counts: picks.counts)
    module.webFilter.customDomains = own
    if slot.kind == .custom { module.customLabel = "Shopping" }
    return module
  }

  /// The app as stored (not yet in the foreground). `storage` replaces the in-memory state file.
  static func stored(
    modules: [Module], paired: Bool = true,
    safari: FakeSafariBlockerAdapter = FakeSafariBlockerAdapter(),
    meta: InMemorySafariBlockerMetaStore = InMemorySafariBlockerMetaStore(),
    ownSites: OwnSiteList? = nil, storage: (any LocalStateStorage)? = nil,
    through gate: GatedSafariBlockerAdapter? = nil, clock: FixedClock = FixedClock()
  ) -> SafariFixture {
    let screenTime = FakeScreenTimeAdapter(status: .approved)
    let partner = FakePartnerService()
    if paired {
      partner.account = PreviewData.alex
      partner.partnerState = .paired(PreviewData.sam)
    }
    let pacing = FakeSafariBlockerPacing()
    var clients = SafariBlockerClients.fake(adapter: safari, meta: meta, pacing: pacing)
    // The app talks to the content blocker through the gate; the tests still script and read the fake behind it.
    if let gate { clients.adapter = gate }
    var env = AppEnvironment.fake(
      screenTime: screenTime, partner: partner, clock: clock, safari: clients)
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = true
    snapshot.modules = modules
    snapshot.ownSites = ownSites
    let model: AppModel
    if let storage {
      env.storage = storage
      model = AppModel(environment: env)
    } else {
      model = AppModel(environment: env, snapshot: snapshot)
    }
    return SafariFixture(
      model: model, partner: partner, screenTime: screenTime, safari: safari, meta: meta,
      pacing: pacing)
  }

  /// `stored`, then the first foreground (sync, state read, heartbeat).
  static func launched(
    modules: [Module], paired: Bool = true,
    safari: FakeSafariBlockerAdapter = FakeSafariBlockerAdapter(),
    meta: InMemorySafariBlockerMetaStore = InMemorySafariBlockerMetaStore(),
    ownSites: OwnSiteList? = nil, through gate: GatedSafariBlockerAdapter? = nil
  ) async -> SafariFixture {
    let fixture = stored(
      modules: modules, paired: paired, safari: safari, meta: meta, ownSites: ownSites,
      through: gate)
    await fixture.model.refresh()
    return fixture
  }

  /// The rule bytes for these lists and own sites, from the sample lists.
  static func rules(_ categories: Set<SafariBlockerCategory>, ownSites: [String] = []) -> Data {
    SafariBlockerRules.build(categories: categories, ownSites: ownSites, lists: lists)
  }

  var webBlockerOffReports: [TamperEventPayload] {
    partner.sentTamperEvents.filter { $0.kind == .webBlockerOff }
  }

  var lastHeartbeatState: WireWebBlockerState? { partner.sentHeartbeats.last?.webBlockerState }

  /// Passes the module's Commit gate for the M9 change that is on screen (wait, reason, confirm).
  func passGate(of store: WebBlockingStore) async -> Bool {
    guard case .gate(let gate)? = store.sheet else { return false }
    gate.start()
    (model.env.clock as? FixedClock)?.advance(by: 3600)
    gate.reason = "I set this up twice by mistake"
    await gate.confirm()
    await model.safariBlocker.waitUntilIdle()
    return gate.phase == .done
  }

  func webStore(_ slot: ModuleSlot) -> WebBlockingStore {
    WebBlockingStore(app: model, slot: slot, gamblingList: PreviewData.gamblingList(count: 40))
  }
}

/// A content blocker whose state read or rule-file check can be held back, like a system call that has not
/// answered yet. Everything else is the fake's.
actor GatedSafariBlockerAdapter: SafariBlockerAdapter {
  enum Call: Hashable, Sendable {
    case state
    case hasStoredRules
  }

  let fake: FakeSafariBlockerAdapter
  private var held: Set<Call> = []
  private var waiting: [Call: [CheckedContinuation<Void, Never>]] = [:]

  init(fake: FakeSafariBlockerAdapter) { self.fake = fake }

  /// From now on `call` does not answer until `release`.
  func hold(_ call: Call) { held.insert(call) }

  func release(_ call: Call) {
    held.remove(call)
    for continuation in waiting.removeValue(forKey: call) ?? [] { continuation.resume() }
  }

  /// How many callers are waiting in `call` right now.
  func waiterCount(_ call: Call) -> Int { waiting[call]?.count ?? 0 }

  /// Returns once a caller waits in `call` (or after about 2 s, so a broken test fails instead of hanging).
  func waitForCaller(in call: Call) async -> Bool {
    for _ in 0..<2_000 where waiterCount(call) == 0 {
      try? await Task.sleep(for: .milliseconds(1))
    }
    return waiterCount(call) > 0
  }

  private func pass(_ call: Call) async {
    guard held.contains(call) else { return }
    await withCheckedContinuation { waiting[call, default: []].append($0) }
  }

  func state() async -> SafariBlockerState {
    await pass(.state)
    return await fake.state()
  }

  func apply(_ rules: Data) async throws(SafariBlockerError) { try await fake.apply(rules) }

  func openSettings() async throws(SafariBlockerError) { try await fake.openSettings() }

  func hasStoredRules() async -> Bool {
    await pass(.hasStoredRules)
    return await fake.hasStoredRules()
  }
}
