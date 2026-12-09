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
  /// Step 7 (note 09 §6.1, ADR-0003): Safari's content blocker. Real only in the device build (`UNGOON_FAMILY_CONTROLS`).
  var safari: any SafariBlockerAdapter
  /// Non-nil while the Safari blocker is the fake (Simulator, previews, tests).
  var fakeSafari: FakeSafariBlockerAdapter?
  /// Step 7 §7.3: the classifier's memory and `expectedEnabled` (App Group `blocker/meta.json` on the device).
  var safariMeta: any SafariBlockerMetaStore
  /// Step 7 §6.4: "Test now" (a visible Safari sheet on the device).
  var safariTest: any SafariBlockerTestRunner
  /// Step 7 §5.1: the bundled Safari lists.
  var safariLists: SafariListSource

  /// The real app. Phase 0: fake Screen Time unless the build flag is set; the backend is always the fake until
  /// the Supabase client lands (no network yet).
  static func live() -> AppEnvironment {
    #if UNGOON_FAMILY_CONTROLS
      let screenTime: any ScreenTimeAdapter = FamilyControlsScreenTimeAdapter()
      let fake: FakeScreenTimeAdapter? = nil
      let handoffs: any ShieldHandoffInbox = AppGroupShieldHandoffInbox()
      let fakeHandoffs: FakeShieldHandoffInbox? = nil
      let subtitles: any ShieldSubtitleWriter = AppGroupShieldSubtitleWriter()
      let fakeSubtitles: FakeShieldSubtitleWriter? = nil
      let safari: any SafariBlockerAdapter = SafariContentBlockerAdapter()
      let fakeSafari: FakeSafariBlockerAdapter? = nil
      let safariMeta: any SafariBlockerMetaStore = AppGroupSafariBlockerMetaStore()
      let safariTest: any SafariBlockerTestRunner = SafariViewTestRunner()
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
      // No content-blocker extension in the Simulator build: the fake (in memory, starts "not set up").
      let fakeSafari = FakeSafariBlockerAdapter()
      let safari: any SafariBlockerAdapter = fakeSafari
      let safariMeta: any SafariBlockerMetaStore = InMemorySafariBlockerMetaStore()
      let safariTest: any SafariBlockerTestRunner = FakeSafariBlockerTestRunner(adapter: fakeSafari)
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
      safari: safari,
      fakeSafari: fakeSafari,
      safariMeta: safariMeta,
      safariTest: safariTest,
      safariLists: .bundled)
  }

  /// Previews and tests: everything fake, nothing persisted.
  static func fake(
    screenTime: FakeScreenTimeAdapter = FakeScreenTimeAdapter(),
    partner: FakePartnerService = FakePartnerService(),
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
    safari: FakeSafariBlockerAdapter = FakeSafariBlockerAdapter(),
    safariMeta: InMemorySafariBlockerMetaStore = InMemorySafariBlockerMetaStore(),
    safariLists: SafariListSource = .empty
  ) -> AppEnvironment {
    partner.clock = { [clock] in clock.now }
    return AppEnvironment(
      screenTime: screenTime,
      fakeScreenTime: screenTime,
      partner: partner,
      fakePartner: partner,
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
      safari: safari,
      fakeSafari: safari,
      safariMeta: safariMeta,
      safariTest: FakeSafariBlockerTestRunner(adapter: safari),
      safariLists: safariLists)
  }
}
