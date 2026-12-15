import Foundation
import Testing

@testable import UngoonCore

/// Lane U1 (plan 08 §4.1, ADR-0004): the raw-reading mapping, the configuration check and the fake adapter's
/// state machine (Settings switch-off, service outage across a restart, extension failure, app deletion).
@Suite("URL filter adapter seam (plan 08 §4.1)")
struct UrlFilterAdapterTests {
  static let config = UrlFilterConfig(
    pirServerHost: "https://pir.example.com", privacyPassIssuerHost: "https://issuer.example.com",
    authenticationToken: "shared-app-token")

  // MARK: Mapping a raw reading

  @Test func resolve_mapsEveryRawReading() {
    func state(
      _ configured: Bool, _ enabled: Bool, _ run: UrlFilterRunState,
      _ reason: UrlFilterDisconnectReason? = nil
    ) -> UrlFilterState {
      .resolve(
        UrlFilterReading(
          isConfigured: configured, isEnabled: enabled, runState: run, lastDisconnect: reason))
    }
    #expect(UrlFilterState.resolve(.unavailable) == .fault(.stateUnavailable))
    #expect(state(false, false, .invalid) == .notSetUp)
    #expect(state(false, true, .running) == .notSetUp)
    #expect(state(true, false, .running) == .off)
    #expect(state(true, false, .stopped, .serverSetupIncomplete) == .off)
    #expect(state(true, true, .running) == .on)
    #expect(state(true, true, .starting) == .starting)
    #expect(state(true, true, .invalid) == .fault(.invalidConfig))
    #expect(state(true, true, .stopped, .serverSetupIncomplete) == .fault(.serverNotReady))
    #expect(state(true, true, .stopping, .extensionNotFound) == .fault(.extensionFailed))
    #expect(state(true, true, .stopped, .extensionFailed) == .fault(.extensionFailed))
    #expect(state(true, true, .stopped, .invalidConfiguration) == .fault(.invalidConfig))
    #expect(state(true, true, .stopped, .other) == .fault(.unknown))
    #expect(state(true, true, .stopped) == .fault(.unknown))
  }

  @Test func isSwitchOn_unknownOnlyForAnUnreadableState() {
    #expect(UrlFilterState.notSetUp.isSwitchOn == false)
    #expect(UrlFilterState.off.isSwitchOn == false)
    #expect(UrlFilterState.on.isSwitchOn == true)
    #expect(UrlFilterState.starting.isSwitchOn == true)
    for fault in UrlFilterFault.allCases {
      #expect(UrlFilterState.fault(fault).isSwitchOn == (fault == .stateUnavailable ? nil : true))
    }
  }

  // MARK: Configuration

  @Test func config_defaultsFollowThePlan() throws {
    let config = Self.config
    try config.validate()
    #expect(config.failClosed)
    #expect(config.prefilterFetchInterval == 2700)
    #expect(config.controlProviderBundleIdentifier == "ch.phish.ungoon.URLFilter")
  }

  @Test(arguments: [
    "http://pir.example.com", "https://pir.example.com/", "https://pir.example.com/x",
    "https://pir.example.com:8443", "https://192.168.1.10", "https://user@pir.example.com",
    "https://PIR.example.com", "pir.example.com", "https://",
  ])
  func config_refusesAnythingButAnHTTPSHost(host: String) {
    var config = Self.config
    config.pirServerHost = host
    #expect(throws: UrlFilterError.invalidConfig) { try config.validate() }
    config = Self.config
    config.privacyPassIssuerHost = host
    #expect(throws: UrlFilterError.invalidConfig) { try config.validate() }
  }

  @Test func config_refusesEmptyTokenOtherExtensionOrBadInterval() {
    var config = Self.config
    config.authenticationToken = "  "
    #expect(throws: UrlFilterError.invalidConfig) { try config.validate() }
    config = Self.config
    config.controlProviderBundleIdentifier = "ch.phish.ungoon.SafariBlocker"
    #expect(throws: UrlFilterError.invalidConfig) { try config.validate() }
    config = Self.config
    config.prefilterFetchInterval = 0
    #expect(throws: UrlFilterError.invalidConfig) { try config.validate() }
  }

  @Test func config_hasNoReportEndpoint() {
    // Plan 08 §4.1 / §7 item 6: Ungoon never sets reportEndpoint / reportFormat / reportInterval.
    let labels = Mirror(reflecting: Self.config).children.compactMap(\.label)
    #expect(!labels.contains { $0.lowercased().contains("report") })
  }

  // MARK: Fake adapter

  @Test func fake_install_turnsOnAndRuns() async throws {
    let fake = FakeUrlFilterAdapter()
    #expect(await fake.status() == .notSetUp)
    try await fake.install(Self.config)
    #expect(await fake.status() == .on)
    #expect(await fake.config == Self.config)
  }

  @Test func fake_install_refusesAnInvalidConfig() async {
    let fake = FakeUrlFilterAdapter()
    var config = Self.config
    config.pirServerHost = "http://10.0.0.1:8080"
    await #expect(throws: UrlFilterError.invalidConfig) { try await fake.install(config) }
    #expect(await fake.status() == .notSetUp)
  }

  @Test func fake_consentDeniedAndSaveFailure_leaveTheStateAlone() async throws {
    let fake = FakeUrlFilterAdapter()
    await fake.denyNextConsent()
    await #expect(throws: UrlFilterError.consentDenied) { try await fake.install(Self.config) }
    await fake.failNextSave()
    await #expect(throws: UrlFilterError.saveFailed) { try await fake.install(Self.config) }
    #expect(await fake.status() == .notSetUp)
    try await fake.install(Self.config)
    #expect(await fake.status() == .on)
  }

  @Test func fake_settingsSwitchOff_readsOff_andBackOnRuns() async {
    let fake = FakeUrlFilterAdapter(state: .on)
    await fake.switchInSettings(on: false)
    #expect(await fake.status() == .off)
    await fake.switchInSettings(on: true)
    #expect(await fake.status() == .on)
  }

  @Test func fake_ungoonsOwnSwitch() async throws {
    let fake = FakeUrlFilterAdapter(state: .on)
    try await fake.setEnabled(false)
    #expect(await fake.status() == .off)
    await fake.denyNextConsent()
    await #expect(throws: UrlFilterError.consentDenied) { try await fake.setEnabled(true) }
    #expect(await fake.status() == .off)
    try await fake.setEnabled(true)
    #expect(await fake.status() == .on)
    let fresh = FakeUrlFilterAdapter()
    await #expect(throws: UrlFilterError.notConfigured) { try await fresh.setEnabled(true) }
  }

  @Test func fake_outage_breaksOnlyTheNextStart() async {
    let fake = FakeUrlFilterAdapter(state: .on)
    await fake.setServiceUp(false)
    // A running filter keeps running…
    #expect(await fake.status() == .on)
    // …until the phone restarts: the start needs the server (plan 08 §12, UNVERIFIED).
    await fake.restart()
    #expect(await fake.status() == .fault(.serverNotReady))
    await fake.setServiceUp(true)
    #expect(await fake.status() == .fault(.serverNotReady))
    await fake.retryStart()
    #expect(await fake.status() == .on)
  }

  @Test func fake_extensionFailure() async {
    let fake = FakeUrlFilterAdapter(state: .on)
    await fake.setExtensionHealthy(false)
    await fake.restart()
    #expect(await fake.status() == .fault(.extensionFailed))
  }

  @Test func fake_deleteApp_removesTheConfiguration() async {
    let fake = FakeUrlFilterAdapter(state: .on)
    await fake.deleteApp()
    #expect(await fake.status() == .notSetUp)
    #expect(await fake.config == nil)
  }

  @Test func fake_removeInSettings_readsNotSetUp_andTheClassifierAlerts() async {
    let fake = FakeUrlFilterAdapter(state: .on)
    await fake.removeInSettings()
    let state = await fake.status()
    #expect(state == .notSetUp)
    let result = UrlFilterTamperClassifier.classify(
      state: state, meta: UrlFilterMeta(expectedEnabled: true, everSeenOn: true), now: TS.now)
    #expect(result.decision == .alertPartnerSwitchedOff)
  }

  @Test func fake_remove_andResetCache() async throws {
    let fake = FakeUrlFilterAdapter(state: .on)
    try await fake.resetCache()
    #expect(await fake.resetCacheCallCount == 1)
    try await fake.remove()
    #expect(await fake.status() == .notSetUp)
    await #expect(throws: UrlFilterError.notConfigured) { try await fake.resetCache() }
  }

  @Test func fake_unreadableState_isAFault() async {
    let fake = FakeUrlFilterAdapter(state: .on)
    await fake.setStateUnavailable(true)
    #expect(await fake.status() == .fault(.stateUnavailable))
    await fake.setStateUnavailable(false)
    #expect(await fake.status() == .on)
  }

  @Test(arguments: [
    UrlFilterState.notSetUp, .off, .on, .starting, .fault(.serverNotReady),
    .fault(.extensionFailed), .fault(.invalidConfig), .fault(.stateUnavailable), .fault(.unknown),
  ])
  func fake_startsInTheGivenState(state: UrlFilterState) async {
    #expect(await FakeUrlFilterAdapter(state: state).status() == state)
  }

  @Test func fake_statusChanges_pushesEveryChange() async throws {
    let fake = FakeUrlFilterAdapter()
    let stream = await fake.statusChanges()
    var iterator = stream.makeAsyncIterator()
    try await fake.install(Self.config)
    #expect(await iterator.next() == .on)
    await fake.switchInSettings(on: false)
    #expect(await iterator.next() == .off)
    await fake.deleteApp()
    #expect(await iterator.next() == .notSetUp)
  }
}
