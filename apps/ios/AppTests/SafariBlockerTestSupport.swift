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
    ownSites: OwnSiteList? = nil, storage: (any LocalStateStorage)? = nil
  ) -> SafariFixture {
    let screenTime = FakeScreenTimeAdapter(status: .approved)
    let partner = FakePartnerService()
    if paired {
      partner.account = PreviewData.alex
      partner.partnerState = .paired(PreviewData.sam)
    }
    let pacing = FakeSafariBlockerPacing()
    var env = AppEnvironment.fake(
      screenTime: screenTime, partner: partner,
      safari: .fake(adapter: safari, meta: meta, pacing: pacing))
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
    ownSites: OwnSiteList? = nil
  ) async -> SafariFixture {
    let fixture = stored(
      modules: modules, paired: paired, safari: safari, meta: meta, ownSites: ownSites)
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
