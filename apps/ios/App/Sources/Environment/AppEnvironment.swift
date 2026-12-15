import Foundation
import UngoonCore

/// Dependency container built once at the root (swiftui-conventions "State"). Every side effect goes through a
/// protocol-typed client so previews, tests and the Simulator run on fakes.
struct AppEnvironment {
  var screenTime: any ScreenTimeAdapter
  /// Non-nil only in builds without `UNGOON_FAMILY_CONTROLS`; drives the O2-Fake debug sheet (NFR-6).
  var fakeScreenTime: FakeScreenTimeAdapter?
  var partner: any PartnerService
  /// Non-nil while the backend is the fake (Simulator build): drives the T1 debug section. Nil with the live
  /// backend (`UNGOON_LIVE_BACKEND`, build 6).
  var fakePartner: FakePartnerService?
  /// Squads K4 (vault "11 Squads" §9): a separate seam from `partner` (one session, same transport when live).
  var squad: any SquadService
  /// Non-nil while the squad backend is the fake (Simulator build, previews, tests).
  var fakeSquad: FakeSquadService?
  var notifications: any NotificationPermissionClient
  /// TA-3a: the check-in reminder (local notifications).
  var reminders: any LocalNotificationScheduler
  /// TA-3b: the best-effort background check-in request.
  var backgroundRefresh: any BackgroundRefreshScheduler
  var clock: any AppClock
  var storage: any LocalStateStorage
  /// S5: shield hand-offs from the Shield Action extension.
  var handoffs: any ShieldHandoffInbox
  /// Non-nil while hand-offs are faked (no Screen Time build).
  var fakeHandoffs: FakeShieldHandoffInbox?
  /// X6: opens `tel:` and `https:` helpline links on the device (SO-5).
  var links: any ExternalLinkClient
  /// S1 / S3: the block-screen subtitle state `shield.subtitleState.<slot>` (App Group in the Screen Time build),
  /// plus the TestFlight debug key `debug.shieldStyleVariant` (Step 5 prep).
  var shieldSubtitles: any ShieldSubtitleWriter
  /// Non-nil while the subtitle state is faked (no Screen Time build, previews, tests).
  var fakeShieldSubtitles: FakeShieldSubtitleWriter?
  /// SO-3 (Round 1 Step 6): the why photos and videos on this phone (`Application Support/WhyMedia/`, app only).
  var media: any WhyMediaStore
  /// SO-3 (Round 1 Step 6): downscales stills and exports videos for the why (ImageIO / AVFoundation, on the phone only).
  var transcoder: any MediaTranscoder
  /// SO-3: extra time for a why-media import when the app leaves the screen (`beginBackgroundTask`).
  var backgroundTime: any BackgroundTimeClient
  /// SO-3: the why viewer's audio session (muted = mixes with other audio; "Sound on" plays on silent).
  var audio: any WhyMediaAudioSession
  /// Step 7 (ADR-0003): the Safari content blocker's clients (adapter, meta file, bundled lists, pacing).
  var safari: SafariBlockerClients

  /// The real app: fake Screen Time unless `UNGOON_FAMILY_CONTROLS` is set; the fake backend unless
  /// `UNGOON_LIVE_BACKEND` is set (build 6, `LivePartnerService` over `SupabasePartnerTransport`).
  static func live() -> AppEnvironment {
    #if UNGOON_FAMILY_CONTROLS
      let screenTime: any ScreenTimeAdapter = FamilyControlsScreenTimeAdapter()
      let fake: FakeScreenTimeAdapter? = nil
      let handoffs: any ShieldHandoffInbox = AppGroupShieldHandoffInbox()
      let fakeHandoffs: FakeShieldHandoffInbox? = nil
      let subtitles: any ShieldSubtitleWriter = AppGroupShieldSubtitleWriter()
      let fakeSubtitles: FakeShieldSubtitleWriter? = nil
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
      let fakeSubtitles = FakeShieldSubtitleWriter()
      let subtitles: any ShieldSubtitleWriter = fakeSubtitles
    #endif
    // Build 6: the live backend only where `project.screentime.yml` sets `UNGOON_LIVE_BACKEND` (with the
    // supabase-swift package and the two Info.plist keys). The Simulator build stays on the fake.
    #if UNGOON_LIVE_BACKEND
      guard let config = LiveBackendConfig.fromMainBundle() else {
        preconditionFailure(
          "UNGOON_LIVE_BACKEND needs UngoonSupabaseURL + UngoonSupabaseAnonKey in Info.plist")
      }
      // One transport (one Supabase client, one session) for the partner and the squad services.
      let transport = SupabasePartnerTransport(config: config)
      let partner: any PartnerService = LivePartnerService(
        transport: transport, apple: AppleSignInCoordinator())
      let fakePartner: FakePartnerService? = nil
      let squad: any SquadService = LiveSquadService(transport: transport)
      let fakeSquad: FakeSquadService? = nil
    #else
      // The fakes' memory files exist only in the DEBUG build without Screen Time (the Simulator build). A Screen
      // Time build or a Release build never reads or writes them: a fake pairing must not outlive the process there.
      #if DEBUG && !UNGOON_FAMILY_CONTROLS
        let fakeBackend = FakePartnerService(
          sessionFile: FakeStateFile(name: "phase0-fake-partner.json"))
      #else
        let fakeBackend = FakePartnerService()
      #endif
      let partner: any PartnerService = fakeBackend
      let fakePartner: FakePartnerService? = fakeBackend
      // Squads K4: in memory only (a fake squad never outlives the process).
      let fakeSquadBackend = FakeSquadService()
      let squad: any SquadService = fakeSquadBackend
      let fakeSquad: FakeSquadService? = fakeSquadBackend
    #endif
    return AppEnvironment(
      screenTime: screenTime,
      fakeScreenTime: fake,
      partner: partner,
      fakePartner: fakePartner,
      squad: squad,
      fakeSquad: fakeSquad,
      notifications: SystemNotificationPermissionClient(),
      reminders: SystemLocalNotificationScheduler(),
      backgroundRefresh: SystemBackgroundRefreshScheduler(),
      clock: SystemClock(),
      storage: FileLocalStateStorage(),
      handoffs: handoffs,
      fakeHandoffs: fakeHandoffs,
      links: SystemExternalLinkClient(),
      shieldSubtitles: subtitles,
      fakeShieldSubtitles: fakeSubtitles,
      media: FileWhyMediaStore(),
      transcoder: SystemMediaTranscoder(),
      backgroundTime: SystemBackgroundTimeClient(),
      audio: SystemWhyMediaAudioSession(),
      safari: .live())
  }

  /// Previews and tests: everything fake, nothing persisted.
  static func fake(
    screenTime: FakeScreenTimeAdapter = FakeScreenTimeAdapter(),
    partner: FakePartnerService = FakePartnerService(),
    squad: FakeSquadService = FakeSquadService(),
    notifications: FakeNotificationPermissionClient = FakeNotificationPermissionClient(),
    reminders: FakeLocalNotificationScheduler = FakeLocalNotificationScheduler(),
    backgroundRefresh: FakeBackgroundRefreshScheduler = FakeBackgroundRefreshScheduler(),
    clock: FixedClock = FixedClock(),
    handoffs: FakeShieldHandoffInbox = FakeShieldHandoffInbox(),
    links: FakeExternalLinkClient = FakeExternalLinkClient(),
    shieldSubtitles: FakeShieldSubtitleWriter = FakeShieldSubtitleWriter(),
    media: InMemoryWhyMediaStore = InMemoryWhyMediaStore(),
    transcoder: FakeMediaTranscoder = FakeMediaTranscoder(),
    backgroundTime: FakeBackgroundTimeClient = FakeBackgroundTimeClient(),
    audio: FakeWhyMediaAudioSession = FakeWhyMediaAudioSession(),
    safari: SafariBlockerClients = .fake()
  ) -> AppEnvironment {
    partner.clock = { [clock] in clock.now }
    squad.clock = { [clock] in clock.now }
    squad.timeZone = clock.calendar.timeZone
    return AppEnvironment(
      screenTime: screenTime,
      fakeScreenTime: screenTime,
      partner: partner,
      fakePartner: partner,
      squad: squad,
      fakeSquad: squad,
      notifications: notifications,
      reminders: reminders,
      backgroundRefresh: backgroundRefresh,
      clock: clock,
      storage: InMemoryLocalStateStorage(),
      handoffs: handoffs,
      fakeHandoffs: handoffs,
      links: links,
      shieldSubtitles: shieldSubtitles,
      fakeShieldSubtitles: shieldSubtitles,
      media: media,
      transcoder: transcoder,
      backgroundTime: backgroundTime,
      audio: audio,
      safari: safari)
  }
}
