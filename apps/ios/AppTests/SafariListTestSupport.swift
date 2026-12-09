import Foundation
import UngoonCore

@testable import Ungoon

/// Step 7 screens: a `SafariFixture` whose "Test now" client is kept, so tests can count and script the check, plus
/// the row's store after its first load.
@MainActor
struct SafariListScreen {
  let fixture: SafariFixture
  let probe: FakeSafariBlockerProbeClient
  let store: SafariListStore

  /// Onboarded with `modules`, the content blocker in `state`, the first foreground done.
  /// - Parameter likeDevice: no fake handle, so the store behaves as on a real iPhone (the switch is read when
  ///   the app comes back from Settings, not right after the tap).
  static func make(
    modules: [Module] = [SafariFixture.module(.gambling)],
    state: SafariBlockerState = .notSetUp, paired: Bool = true, likeDevice: Bool = false
  ) async -> SafariListScreen {
    let adapter = FakeSafariBlockerAdapter(state: state)
    let probe = FakeSafariBlockerProbeClient(adapter: adapter)
    let meta = InMemorySafariBlockerMetaStore()
    let pacing = FakeSafariBlockerPacing()
    let screenTime = FakeScreenTimeAdapter(status: .approved)
    let partner = FakePartnerService()
    if paired {
      partner.account = PreviewData.alex
      partner.partnerState = .paired(PreviewData.sam)
    }
    var clients = SafariBlockerClients.fake(
      adapter: adapter, meta: meta, pacing: pacing, probe: probe)
    if likeDevice { clients.fake = nil }
    let env = AppEnvironment.fake(screenTime: screenTime, partner: partner, safari: clients)
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = true
    snapshot.modules = modules
    let model = AppModel(environment: env, snapshot: snapshot)
    await model.refresh()
    await model.safariBlocker.waitUntilIdle()
    let fixture = SafariFixture(
      model: model, partner: partner, screenTime: screenTime, safari: adapter, meta: meta,
      pacing: pacing)
    let store = SafariListStore(app: model)
    await store.load()
    return SafariListScreen(fixture: fixture, probe: probe, store: store)
  }
}
