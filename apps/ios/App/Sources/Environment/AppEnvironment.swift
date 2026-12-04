import Foundation
import UngoonCore

/// Dependency container built once at the root (swiftui-conventions "State"). Every side effect goes through a
/// protocol-typed client so previews, tests and the Simulator run on fakes.
struct AppEnvironment {
  var screenTime: any ScreenTimeAdapter
  /// Non-nil only in builds without `UNGOON_FAMILY_CONTROLS`; drives the O2-Fake debug sheet (NFR-6).
  var fakeScreenTime: FakeScreenTimeAdapter?
  var partner: any PartnerService
  /// Non-nil while the backend is the fake (Phase 0): drives the T1 debug section.
  var fakePartner: FakePartnerService?
  var notifications: any NotificationPermissionClient
  var clock: any AppClock
  var storage: any LocalStateStorage
  /// S5: shield hand-offs from the Shield Action extension.
  var handoffs: any ShieldHandoffInbox
  /// Non-nil while hand-offs are faked (no Screen Time build).
  var fakeHandoffs: FakeShieldHandoffInbox?
  /// X6: opens `tel:` and `https:` helpline links on the device (SO-5).
  var links: any ExternalLinkClient

  /// The real app. Phase 0: fake Screen Time unless the build flag is set; the backend is always the fake until
  /// the Supabase client lands (no network yet).
  static func live() -> AppEnvironment {
    #if UNGOON_FAMILY_CONTROLS
      let screenTime: any ScreenTimeAdapter = FamilyControlsScreenTimeAdapter()
      let fake: FakeScreenTimeAdapter? = nil
      let handoffs: any ShieldHandoffInbox = AppGroupShieldHandoffInbox()
      let fakeHandoffs: FakeShieldHandoffInbox? = nil
    #else
      #if DEBUG
        // The fake remembers its authorisation and shields across launches, like the real system does.
        let persisted = PersistingFakeScreenTimeAdapter(
          file: FakeStateFile(name: "phase0-fake-screen-time.json"))
        let fake = persisted.fake
        let screenTime: any ScreenTimeAdapter = persisted
      #else
        let fake = FakeScreenTimeAdapter()
        let screenTime: any ScreenTimeAdapter = fake
      #endif
      let fakeHandoffs = FakeShieldHandoffInbox()
      let handoffs: any ShieldHandoffInbox = fakeHandoffs
    #endif
    // The fakes' memory files exist only in the DEBUG build without Screen Time (the Simulator build). A Screen
    // Time build or a Release build never reads or writes them: a fake pairing must not outlive the process there.
    #if DEBUG && !UNGOON_FAMILY_CONTROLS
      let partner = FakePartnerService(sessionFile: FakeStateFile(name: "phase0-fake-partner.json"))
    #else
      let partner = FakePartnerService()
    #endif
    return AppEnvironment(
      screenTime: screenTime,
      fakeScreenTime: fake,
      partner: partner,
      fakePartner: partner,
      notifications: SystemNotificationPermissionClient(),
      clock: SystemClock(),
      storage: FileLocalStateStorage(),
      handoffs: handoffs,
      fakeHandoffs: fakeHandoffs,
      links: SystemExternalLinkClient())
  }

  /// Previews and tests: everything fake, nothing persisted.
  static func fake(
    screenTime: FakeScreenTimeAdapter = FakeScreenTimeAdapter(),
    partner: FakePartnerService = FakePartnerService(),
    notifications: FakeNotificationPermissionClient = FakeNotificationPermissionClient(),
    clock: FixedClock = FixedClock(),
    handoffs: FakeShieldHandoffInbox = FakeShieldHandoffInbox(),
    links: FakeExternalLinkClient = FakeExternalLinkClient()
  ) -> AppEnvironment {
    partner.clock = { [clock] in clock.now }
    return AppEnvironment(
      screenTime: screenTime,
      fakeScreenTime: screenTime,
      partner: partner,
      fakePartner: partner,
      notifications: notifications,
      clock: clock,
      storage: InMemoryLocalStateStorage(),
      handoffs: handoffs,
      fakeHandoffs: handoffs,
      links: links)
  }
}
