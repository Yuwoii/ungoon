import Foundation
import UngoonCore

/// Step 7 (ADR-0003): what the Safari content blocker needs from outside, built once with `AppEnvironment`.
/// Everything is a protocol-typed client, so the Simulator, previews and tests run on fakes.
struct SafariBlockerClients {
  /// The content blocker itself. The real adapter exists only in the Screen Time (device) build.
  var adapter: any SafariBlockerAdapter
  /// Non-nil while the content blocker is the fake (Simulator, previews, tests): script the switch, faults, the
  /// missing rule file and the Settings rate limit, and ask `probe()` for what "Test now" would see.
  var fake: FakeSafariBlockerAdapter?
  /// `blocker/meta.json`: the App Group file on the device, memory elsewhere.
  var meta: any SafariBlockerMetaStore
  /// The bundled website lists (`App/Resources/blocker`).
  var lists: any SafariBlockerListSource
  /// Clock and pause of the reload gate and the Settings throttle.
  var pacing: any SafariBlockerPacing
  /// "Test now": the two loads in the visible Safari sheet on the device, the fake's answer elsewhere.
  var probe: any SafariBlockerProbeClient

  /// The real app. Device build: SafariServices and the App Group file. Simulator build: the fake, which starts
  /// "not set up"; the Simulator's Settings has no page for the extension, so "Open Safari settings" plays the user
  /// turning it on. Nothing is kept across launches there.
  static func live() -> SafariBlockerClients {
    #if UNGOON_FAMILY_CONTROLS
      let adapter: any SafariBlockerAdapter = SafariContentBlockerAdapter()
      let fake: FakeSafariBlockerAdapter? = nil
      let meta: any SafariBlockerMetaStore = FileSafariBlockerMetaStore(
        url: SafariContentBlockerAdapter.metaURL)
      let probe: any SafariBlockerProbeClient = SafariViewProbeClient()
    #else
      let simulated = FakeSafariBlockerAdapter()
      Task { await simulated.setSwitchOnWhenSettingsOpen(true) }
      let adapter: any SafariBlockerAdapter = simulated
      let fake: FakeSafariBlockerAdapter? = simulated
      let meta: any SafariBlockerMetaStore = InMemorySafariBlockerMetaStore()
      let probe: any SafariBlockerProbeClient = FakeSafariBlockerProbeClient(adapter: simulated)
    #endif
    return SafariBlockerClients(
      adapter: adapter, fake: fake, meta: meta, lists: BundledSafariBlockerLists(),
      pacing: SystemSafariBlockerPacing(), probe: probe)
  }

  /// Previews and tests: everything fake, nothing persisted, a small sample list, no real waiting.
  static func fake(
    adapter: FakeSafariBlockerAdapter = FakeSafariBlockerAdapter(),
    meta: InMemorySafariBlockerMetaStore = InMemorySafariBlockerMetaStore(),
    lists: FixedSafariBlockerLists = FixedSafariBlockerLists(),
    pacing: FakeSafariBlockerPacing = FakeSafariBlockerPacing(),
    probe: FakeSafariBlockerProbeClient? = nil
  ) -> SafariBlockerClients {
    SafariBlockerClients(
      adapter: adapter, fake: adapter, meta: meta, lists: lists, pacing: pacing,
      probe: probe ?? FakeSafariBlockerProbeClient(adapter: adapter))
  }
}
