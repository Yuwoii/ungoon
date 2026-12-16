import Foundation
import Observation
import UngoonCore

/// The three tabs (wireframes §1, W-Q4). Get help is a pill on Home, not a tab.
nonisolated enum AppTab: String, Sendable, Hashable {
  case home, partner, settings
}

/// A page pushed on the Home tab's stack by value, so the model can pop it (`AppModel.homePath`).
nonisolated enum HomeRoute: Sendable, Hashable {
  /// M2 · Module detail.
  case module(ModuleSlot)
  /// X4 · Your why (M1-NoAccess "Your why").
  case why
  /// T5 · Protection status (M1-NotProtected "Fix").
  case protectionStatus
  /// P5 · Friend overview (M1-Supporter's friend row).
  case friend(FriendSummary)
  /// P7 · Alerts feed of a friend (a tamper or hard-moment push tap, `AppModel.openPush`).
  case alerts(FriendSummary)
  /// S9 · Status of my own unlock request (an approved / denied / expired push tap). The view is WP-D's
  /// (`Features/Unlock`).
  case unlockStatus(requestID: UUID)
  /// M10 · Streak history (R2-5), opened from a module's streak on M1 (`ModuleRow`'s "Streak history" action).
  case streakHistory(ModuleSlot)
}

/// A page pushed on the Partner tab's stack by value (`AppModel.partnerPath`), so a push can open it.
nonisolated enum PartnerRoute: Sendable, Hashable {
  /// P9 · Requests (UR-7, PA-7).
  case requests
  /// K1 · Squad home (vault 11 Squads §4; a squad push tap). One squad per user, so no id. The view is K5's.
  case squad
}

/// P1-AskedBack after my partner-back request ended without becoming mutual (PA-7). No reason is ever given.
nonisolated enum PartnerBackEnded: Sendable, Hashable {
  case declined(name: String)
  case expired(name: String)
}

/// T6 phases.
nonisolated enum TakeoverPhase: Sendable, Hashable {
  case revoked, restoring, restored
}

/// X5 outcome.
nonisolated enum PingResult: Sendable, Hashable {
  case sent
  case queued
  case throttled(retryAt: Date)
  case failed
}

/// The app's single source of device truth: modules, runtimes, pending changes, streaks, authorisation, the last
/// self-check and the cached partner state. Screen stores read it and call its intents. Every rule decision is
/// delegated to UngoonCore (levels, gates, cooldowns, lock periods, streaks, payloads); this class only orchestrates
/// adapters and persistence.
@Observable
final class AppModel {
  let env: AppEnvironment

  // MARK: Device state (persisted)
  private(set) var modules: [ModuleSlot: Module] = [:]
  private(set) var runtimes: [ModuleSlot: ModuleRuntime] = [:]
  private(set) var pending = PendingChanges()
  /// LV-11 "Ask partner": the open request per module (see `OpenWeakeningRequest`).
  private(set) var weakeningRequests: [ModuleSlot: OpenWeakeningRequest] = [:]
  private(set) var streakDays: [ModuleSlot: [StreakDay]] = [:]
  /// R2-5: the streak arithmetic of closed days older than the 90 stored ones (`StreakHistoryBuilder.trim`).
  private(set) var streakBaselines: [ModuleSlot: StreakSummary] = [:]
  private(set) var onboardingComplete = false
  /// ON-3 / FL-01b: Screen Time access was `.approved` at least once on this install. Tells "never approved"
  /// (M1-NeedsAccess, amber, no tamper event) from "approved, then revoked" (M1-NoAccess, T6, TA-1).
  private(set) var everApprovedScreenTime = false
  /// FL-01: how the first run ended (`.unknown` for installs from before Round 1 Step 2).
  private(set) var firstRunIntent: FirstRunIntent = .unknown
  /// FL-01b: modules saved off by "Don't Allow" that still wait for Screen Time access and their targets (an explicit
  /// marker: "off with nothing picked" alone also describes build 1's Lockdown modules and modules switched off
  /// early). Cleared when the module is turned on or gets targets, and when it is deleted.
  private(set) var awaitingAccess: Set<ModuleSlot> = []
  private(set) var whyNote = ""
  private(set) var moduleWhy: [ModuleSlot: String] = [:]
  private(set) var urgeRecords: [UrgeRecord] = []
  private(set) var unlockHistory: [UnlockRequestRecord] = []
  /// S8 / S9 (UR-1 … UR-5): the latest own unlock request per module (UR-4: one per module; a newer one replaces
  /// it). Kept until the user has seen how it ended (`acknowledgeUnlockRequest`).
  private(set) var unlockRequests: [ModuleSlot: OutgoingUnlockRequest] = [:]
  /// UR-3: modules whose approval is being applied right now (one lift at a time per module).
  @ObservationIgnored private var applyingUnlocks: Set<ModuleSlot> = []
  /// PA-4 (build 8): the module set the server last accepted (`publish_module_states`); nil = nothing accepted in
  /// this process yet (so the first chance after launch or pairing publishes). A failed call leaves it as it was, so
  /// the next change, foreground or heartbeat tries again: a change is never dropped.
  @ObservationIgnored private(set) var publishedModuleStates: [ModuleStatePayload]?
  @ObservationIgnored private var isPublishingModuleStates = false
  @ObservationIgnored private var moduleStatesChangedWhilePublishing = false
  /// R2-2 / ST-3: the streak counts the server last accepted (`publish_streak_counts`), same rules as above.
  @ObservationIgnored let streakCountPublisher = ChangePublisher<StreakCountSnapshot>()
  /// R2-2: the day-close hook's publishers (`publishOnDayClose()`): the streak counts and (Squads K4) the kind-free
  /// squad stats (vault 11 Squads D7). Registered once, in `init`.
  @ObservationIgnored private(set) var dayClosePublishers: [DayClosePublisher] = []
  /// Squads K4 / SQ-16: the overall streak the server last accepted (`publish_squad_stats`); nil inside = nothing
  /// to send (no valid snapshot). Same rules as the streak counts (`AppModel+Squad.swift`).
  @ObservationIgnored let squadStatsPublisher = ChangePublisher<SquadStatsPayload?>()
  /// Squads K4: am I in a squad? nil = not known yet (signed in, `squad_overview` not answered in this process).
  /// Set by `refreshSquadMembership` and by the squad screens (`SquadStore`). Gates the squad stats upload and keeps
  /// the push token for a squad-only user.
  private(set) var isInSquad: Bool?
  /// Squads K1-Removed (SQ-11): shown once after the owner removed me, until "Got it". Raised by a `squad_removed`
  /// push tap, by a membership refresh that finds me gone, or by a refused stats upload; in memory only.
  private(set) var showsSquadRemovalNotice = false
  /// Squads (owner decision 2026-12-15, batch 2 item 6): my "Share my streak" switch (SQ-13) as last read or set in
  /// this process; nil = not known yet. While it is off the SQ-16 upload is skipped (`publishSquadStatsIfNeeded`);
  /// switching it on publishes at once. In memory only: an unknown value is read from the server before an upload.
  private(set) var squadSharesStreak: Bool?
  /// Squads: my weekly answer, the shown-once flags and what the Sunday reminder needs; stored in the snapshot
  /// (rules in `AppModel+Squad.swift`).
  private(set) var squadLocal = SquadLocalState()
  /// Squads P1 / T1: whose squad I am in and how many people; nil = in none, or not read in this process.
  private(set) var squadSummary: SquadSummary?
  /// Squads: what K1 opens once it has loaded (P1's "Start a squad" / "Join with a code", a reminder tap).
  private(set) var squadEntryRequest: SquadEntryRequest?
  /// SQ-6: the reminder plan last handed to the notification center in this process (nil = none yet).
  @ObservationIgnored var appliedSquadReminder: SquadReminderPlan?
  @ObservationIgnored var isSyncingSquadReminder = false
  /// Squads: how often `openSquad` asked for K1 in this process (an open K1 reloads on a change).
  var squadOpenCount = 0
  /// SQ-6: how many weekly answers were saved in this process, so an overview asked for earlier cannot undo one.
  @ObservationIgnored var squadAnswerCount = 0
  /// UR-7 / PA-7 (build 8): P9's lists and the Partner tab badge (`refreshRequests`).
  private(set) var incomingRequests: [PartnerRequest] = []
  private(set) var partnerBackRequests: [PartnerBackRequest] = []
  /// The last `refreshRequests` failed (P9-Offline / error line); the lists keep what was loaded before.
  private(set) var requestsSyncError: PartnerError?
  /// PA-7: my last partner-back request ended as "declined" or "expired" (P1 says so until I ask again).
  var partnerBackEnded: PartnerBackEnded?
  /// LV-5 / PR-4: Commit reasons typed in S6 (private on-device journal; never uploaded, PR-2).
  private(set) var commitReasons: [CommitReasonRecord] = []
  /// Issue 11 §3: the reason being typed in S6, per module, kept as long as the wait (never sent, PR-2).
  private(set) var commitReasonDrafts: [ModuleSlot: CommitReasonDraft] = [:]
  /// SO-3 / PR-4 (Round 1 Step 6): the why photos and videos, as references only (the bytes are in `env.media`).
  /// Private on-device journal: never sent, and nothing derived from them (count, size, "has media") leaves the
  /// device (PR-2).
  private(set) var whyMedia: [WhyMediaRef] = []
  /// PR-4: raised by every `erasePrivateJournal()`. An import that started under an older value throws its item away
  /// instead of adding it after the erase (`WhyMediaImportStore`). In memory only.
  @ObservationIgnored private(set) var privateJournalGeneration = 0
  /// SO-3: the **one** why-media importer for the whole app (every X4 uses it), so "one import at a time", its
  /// progress and its failure are global and two imports never share the scratch folder. Holds this model strongly;
  /// both live as long as the process.
  @ObservationIgnored private(set) lazy var whyMediaImporter = WhyMediaImportStore(app: self)
  /// PA-8: may my partner see module kinds? Changed only through `updatePartnerConsent` (rules and server writes in
  /// `AppModel+PartnerConsent.swift`).
  private(set) var partnerConsent = PartnerKindConsent()
  /// PA-8: the server confirmed `overall` in this process. Kinds I did not agree to are sent only while this holds.
  @ObservationIgnored var isOverallViewConfirmed = false
  /// PA-8: the one running write of `partner_view`.
  @ObservationIgnored var partnerViewWrite: PartnerViewWrite?
  /// PA-8: how many writes were started, so a slower read of the server never overrules a newer write.
  @ObservationIgnored var partnerViewWriteCount = 0
  /// PA-8: when an answer that could not be saved is tried again before the next refresh (tests: none).
  @ObservationIgnored var partnerViewRetryDelays: [Duration] = [
    .seconds(2), .seconds(6), .seconds(20),
  ]
  /// PA-8: raised when the answer is dropped (unpaired, signed out), so a write that started before counts for nothing.
  @ObservationIgnored var partnerConsentGeneration = 0
  /// PA-8: the running save of an answer given outside an invite (tests await it; screens never do).
  @ObservationIgnored var partnerConsentSave: Task<Void, Never>?
  /// P10 over the whole app: the question after the update, or a new kind.
  var partnerConsentPrompt: PartnerConsentPrompt?
  /// P10 over the whole app is on screen (until it has finished closing).
  @ObservationIgnored var isPartnerConsentOnScreen = false
  /// X1 / T6 waiting until P10 has closed (`presentHelp`, `presentTakeover`).
  @ObservationIgnored var waitingHelp: HelpContext?
  @ObservationIgnored var isTakeoverWaiting = false
  @ObservationIgnored var waitingRequest: PartnerRequest?
  /// Every other sheet, cover or dialog that is up (`holdsPartnerConsent`): P10 waits until there is none.
  @ObservationIgnored var openSheets: Set<UUID> = []
  /// PA-8: weakening alerts that name a kind the server does not hide yet; sent once it does. Kept on the phone.
  private(set) var heldTamperEvents: [TamperEventPayload] = []
  /// The add-module sheet is up: P10-NewKind waits until it has closed.
  @ObservationIgnored var isAddModuleFlowOpen = false
  private(set) var shownPrePrompts: Set<PrePromptTrigger> = []
  private(set) var settings = UserSettings()
  private(set) var repairNotice: RepairNotice?
  private(set) var repairsThisMonth: [Date] = []
  /// MO-7 / B1: modules whose expired tokens could not (all) be refreshed: "Needs re-picking" until the user re-picks
  /// or a later refresh brings every token back.
  private(set) var tokenRepickSlots: Set<ModuleSlot> = []
  /// MO-7 / B1: modules whose open weakening (pending change or "Ask partner" request) picked its own selection before
  /// the module's tokens were refreshed. Those tokens are as old as the expired ones, so applying the proposal marks
  /// the module "Needs re-picking" instead of clearing the mark (`commit(_:fromProposal:)`).
  private(set) var tokenRepickProposalSlots: Set<ModuleSlot> = []
  /// B1 fallback: when the once-a-day token refresh last ran (`refreshTokensDailyIfDue`). It does not depend on the
  /// expiry message, whose delivery to a name-based observer is UNVERIFIED.
  private var lastDailyTokenRefresh: Date?
  /// B1: one entry per token-expiry message (counts and dates only; shown in the TestFlight Debug row).
  private(set) var tokenExpiryLog = TokenExpiryLog()
  /// B1: the running listener for `ScreenTimeAdapter.tokenExpiries()` (one per process).
  private var tokenExpiryTask: Task<Void, Never>?
  private var revokedAt: Date?
  /// The one running foreground authorisation check (issue 10). A second caller waits for it (`checkAuthorization`).
  private var authorizationCheck: Task<Void, Never>?
  /// Set by the first authorisation read of this process (`readAuthorization`): that read is the one PF-06 affects.
  private var hasReadAuthorizationThisLaunch = false
  private var timeReference = TimeReference()
  /// TA-2: opaque per-install UUID for heartbeats (never a hardware identifier).
  private var deviceID = UUID()
  /// Step 7 (plan 09 §6.4): every own site in the order it was added, with its module. All of them go into the
  /// Safari list; the first 10 are also in their module's `webFilter.customDomains`. Edited through `updateOwnSites`.
  private(set) var ownSites = OwnSiteList()

  // MARK: Live state
  /// Step 7 (ADR-0003): the Safari content blocker's store (M9 row, setup, "Test now"). The wiring is in
  /// `AppModel+SafariBlocker.swift`.
  let safariBlocker: SafariBlockerCoordinator
  private(set) var authorization: ScreenTimeAuthorization = .notDetermined
  private(set) var lastCheck: SelfCheckResult?
  /// TA-2: the latest self-check's counts, kept in the snapshot so a heartbeat from a cold background launch (no
  /// `lastCheck` in memory) reports them instead of 0 / 0.
  private var storedShieldCounts: StoredShieldCounts?
  private(set) var isChecking = false
  private(set) var account: Account?
  private(set) var myPartner: MyPartnerState = .none {
    // Issue 11: every assignment is a known pairing state (fetched, paired, unpaired, signed out).
    didSet { env.shieldSubtitles.writePaired(hasPartner) }
  }
  private(set) var friends: [FriendSummary] = []
  private(set) var partnerSyncError: PartnerError?
  /// True when the last `refreshPartner()` reached a verdict (signed out, or the backend answered). While it is
  /// false (offline launch) "no partner" may just mean "not loaded yet", so TA-3a / TA-3b requests are kept.
  private(set) var isPartnerStateKnown = false
  /// PA-5 · M1-UnpairedCard (see `PartnerNoticeState`).
  let notices = PartnerNoticeState()
  private(set) var notificationPermission: NotificationPermission = .notDetermined {
    didSet { isNotificationPermissionRead = true }
  }
  /// False until the permission was read once in this process (`.notDetermined` then means "not read yet").
  @ObservationIgnored private var isNotificationPermissionRead = false
  private(set) var sosTimerStart: Date?
  private(set) var sosTimerResumed = false
  /// X3-Ask: when the guide ended (Stop, or X2-Done "Continue") and the outcome is still unanswered. Persisted
  /// (`DeviceSnapshot.urgeOutcomePendingSince`), so a kill or eviction on X3-Ask does not lose the session: a fresh
  /// one reopens X3-Ask, a stale one counts as a skipped session (ST-3). A time only, on the device (PR-4).
  private(set) var urgeOutcomePendingSince: Date?
  /// M8-Applied: weakenings applied since launch, by slot.
  private(set) var appliedChanges: [ModuleSlot: PendingChange] = [:]
  /// G2: the newest fresh shield hand-off taken while onboarding was not finished (or before the stored state could
  /// be read); presented once `onboardingComplete` (see `takeShieldHandoffsNow`).
  private var heldHandoff: ShieldHandoff?
  /// G11 / FL-03: the targets each module's live open has lifted (tokens, in memory only; see `LiftedTargets`).
  private(set) var liftedTargets: [ModuleSlot: LiftedTargets] = [:]
  private var wasBackgrounded = false
  /// True while a stored state file exists but could not be read (see `LocalStateLoad.unreadable`).
  private(set) var isStoredStateUnreadable = false
  /// True while the stored state file does not decode and no copy of it could be kept
  /// (`LocalStateLoad.damaged`): the app runs on an empty state in memory and does not save over the file.
  private(set) var isStoredStateDamaged = false
  /// TA-3b: the heartbeat context last written (so `persist()` rewrites the small file only when it changed).
  private var writtenHeartbeatContext: HeartbeatContext?
  /// PR-5: whether the server holds the current discreet flag (see `syncNotificationPrivacy`).
  private var notificationPrivacySynced = false
  /// §8.3 / ON-7: this install's APNs token and its server row (`AppModel+Push.swift`). In-memory defaults and a
  /// fake registrar until the app attaches the real ones (`attachPush`, `UngoonApp`).
  @ObservationIgnored var pushTokens = PushTokenStore()
  @ObservationIgnored var pushRegistrar: any RemotePushRegistrar = FakeRemotePushRegistrar()

  // MARK: Presentation
  var selectedTab: AppTab = .home
  /// The Home tab's pushed pages (M2, X4, T5, P5): every push from M1 is by value. Owned here so a page whose module
  /// is gone is popped (`deleteModule`) and "Go to Home" really lands on Home (`showHome`), whatever was pushed. A
  /// view-destination `NavigationLink` on M1 would not be in this path, and `showHome` could not pop it.
  var homePath: [HomeRoute] = []
  /// The Partner tab's stack (P9 from a partner-back push; K1 from a squad push).
  var partnerPath: [PartnerRoute] = []
  /// WB-7: M2 of this module offers the Safari setup when it appears (after the add-module flow).
  var safariSetupOfferSlot: ModuleSlot?
  var isTakeoverPresented = false
  private(set) var takeoverPhase: TakeoverPhase = .revoked
  /// The root's one help cover (X1 · Get help, every entry). A shield hand-off is identified by its
  /// id, so a newer one replaces what is shown and the same module twice presents twice.
  var helpPresentation: HelpContext?
  /// X1 from M7 "Ask {partner}" (LV-11, wireframes "X1 from M7 (block 0)"): Get help closes and M7, which holds
  /// the proposed level, sends the weakening request (`WeakeningGateStore.takeAskFromHelp`). nil = none waiting.
  private(set) var gateAskRequest: ModuleSlot?
  var prePrompt: PrePromptTrigger?
  /// A push tap's open request (P6), presented by Home (`HomeStore.takePushedRequest`).
  var pushedRequest: PartnerRequest?
  /// An O7 pre-prompt whose trigger fired inside a sheet (P3, P4). It is offered when that sheet has closed:
  /// the root presents O7, and it cannot present while another sheet of the same window is up or animating
  /// (UIKit drops the presentation, and SwiftUI then takes the other sheet down with it).
  private(set) var queuedPrePrompt: PrePromptTrigger?
  /// True from the moment a sheet that can trigger a pre-prompt (P1's sheets) is asked for until it has
  /// finished closing. Only then are triggers queued; with no such sheet up they are offered at once.
  private(set) var isSheetHoldingPrePrompts = false
  #if DEBUG || DEBUG_TESTFLIGHT
    /// TestFlight debug row "Block-screen style": bumped on every write so views reading `debugShieldStyleVariant`
    /// (which lives in the App Group, not here) update. Not persisted.
    private(set) var debugShieldStyleRevision = 0
  #endif

  /// X4 / O5: why-note length (PRD SO-3).
  static let whyLimit = 1000
  /// X2: urge timer length (SO-2). 10 minutes is an **assumption**: no study supports an exact length (the evidence
  /// comes from smoking and alcohol studies; Improvement Round 1 Step 3).
  static let urgeTimerSeconds = 600
  /// X2: how long after the timer ran out an unfinished guide still resumes (X2-Resumed / X2-Done). Older starts are
  /// stale (the app was killed mid-guide, days ago): they are dropped, so "Get help" opens X1 and an old session never
  /// lands in this month's "N of M" (SO-2).
  static let urgeTimerResumeGraceSeconds = 3600

  init(environment: AppEnvironment, snapshot: DeviceSnapshot? = nil) {
    env = environment
    safariBlocker = SafariBlockerCoordinator(environment: environment)
    if let snapshot {
      restore(snapshot)
    } else {
      loadStoredState()
    }
    registerDayClosePublisher(
      DayClosePublisher(name: "streak_counts") { [weak self] in
        await self?.publishStreakCountsIfNeeded()
      })
    // Squads K4 (SQ-16): the second publisher on the same hook, kind-free and only while I am in a squad.
    registerDayClosePublisher(
      DayClosePublisher(name: "squad_stats") { [weak self] in
        await self?.publishSquadStatsIfNeeded()
      })
  }

  // MARK: Time (SC-6)

  /// Trusted time: never earlier than the largest wall-clock time seen (TimeReference).
  var now: Date {
    timeReference.trustedNow(
      deviceNow: env.clock.now, uptime: env.clock.uptime, bootID: env.clock.bootID)
  }

  /// SC-6 / LV-8: the device clock is ahead of trusted time (after a reboot or a manual change). The app should
  /// fetch a trusted time (server time or an HTTPS `Date` header) and call `recordTrustedTime`.
  var needsTimeConfirmation: Bool {
    timeReference.needsTimeConfirmation(
      deviceNow: env.clock.now, uptime: env.clock.uptime, bootID: env.clock.bootID)
  }

  /// SC-6: records a trusted server time (authoritative in both directions).
  func recordTrustedTime(_ serverTime: Date) {
    guard let uptime = env.clock.uptime else { return }
    timeReference.recordServerTime(serverTime, uptime: uptime, bootID: env.clock.bootID)
    persist()
  }
  var calendar: Calendar { env.clock.calendar }

  // MARK: Derived

  var hasPartner: Bool { myPartner.partner != nil }
  /// M1-Supporter (ON-8): this user is someone's partner (P1 "I'm partner for" is not empty).
  var isSupportingSomeone: Bool { !friends.isEmpty }
  var partnerName: String? { myPartner.partner?.displayName }
  var isSignedIn: Bool { account != nil }
  var moduleList: [Module] { modules.values.sorted { $0.id < $1.id } }
  var enabledModules: [Module] { moduleList.filter(\.isEnabled) }

  func protection(for module: Module) -> ProtectionStatus {
    ProtectionResolver.status(
      for: module, authorization: authorization, report: lastCheck?.after,
      hasPendingChange: pending.bySlot[module.id] != nil,
      tokenRepick: tokenRepickSlots.contains(module.id))
  }

  /// M1 order rule.
  var homeModules: [Module] {
    ProtectionResolver.homeOrder(moduleList.map { (module: $0, status: protection(for: $0)) })
  }

  func runtime(for slot: ModuleSlot) -> ModuleRuntime {
    if let runtime = runtimes[slot] { return runtime }
    let module = modules[slot] ?? .withDefaults(slot)
    return ModuleRuntime(module: module, now: now, calendar: calendar)
  }

  /// ST-1: current and best streak from the closed days (today is not closed yet).
  func streak(for slot: ModuleSlot) -> StreakSummary {
    StreakCalculator.summary(
      of: streakDays[slot] ?? [], from: streakBaselines[slot] ?? StreakSummary())
  }

  /// M10 (R2-5, ST-6): the 90 days before the module's open day, from the same closed days as `streak(for:)`.
  func streakHistory(for slot: ModuleSlot) -> StreakHistory {
    StreakHistoryBuilder.build(
      records: streakDays[slot] ?? [], baseline: streakBaselines[slot] ?? StreakSummary(),
      openDay: runtime(for: slot).usage.day, calendar: calendar)
  }

  /// M10 (UR-6): requests, approvals, denials and extensions of the last `days` days (7 or 30). On this phone only.
  func historyCounts(for slot: ModuleSlot, lastDays days: Int) -> HistoryCounts {
    let runtime = runtime(for: slot)
    return StreakHistoryBuilder.counts(
      lastDays: days, slot: slot, records: streakDays[slot] ?? [],
      todayExtensions: runtime.usage.commitExtensions, unlockHistory: unlockHistory,
      openDay: runtime.usage.day, now: now, calendar: calendar)
  }

  /// M10 "Your reasons" (LV-5, UR-6): the module's Commit reasons of the 90-day window and today, newest first.
  /// Private on-device journal (PR-2): shown here, never sent; "Erase notes and photos" removes them.
  func historyReasons(for slot: ModuleSlot) -> [CommitReasonRecord] {
    let since =
      StreakHistoryBuilder.windowStart(openDay: runtime(for: slot).usage.day, calendar: calendar)
      ?? .distantPast
    return commitReasons.filter { $0.slot == slot && $0.at >= since }.sorted { $0.at > $1.at }
  }

  func decision(for module: Module) -> UnlockDecision {
    UnlockEngine.decide(
      module: module, runtime: runtime(for: module.id),
      context: DecisionContext(now: now, calendar: calendar, hasPartner: hasPartner))
  }

  /// ST-3: urge sessions in the current calendar month, answered or not (old rating-only records included).
  var urgesThisMonth: Int {
    let month = calendar.dateComponents([.year, .month], from: now)
    return urgeRecords.filter {
      calendar.dateComponents([.year, .month], from: $0.endedAt) == month
    }.count
  }

  /// X3-Saved: "You got through N of M urges this month" (SO-2). Skipped sessions and records from before the
  /// yes / no outcome count as sessions only. On the device only (PR-4).
  var urgeMonthSummary: UrgeMonthSummary {
    UrgeMonthSummary(entries: urgeRecords.map(\.summaryEntry), now: now, calendar: calendar)
  }

  // MARK: Lifecycle

  /// First launch of the process.
  func launch() async {
    // G2: a "Get help" tap that started the app is routed before the first await (and before any network call).
    takeShieldHandoffsNow()
    startObservingTokenExpiries()
    await refresh()
    writeShieldPaired()
  }

  /// Every foreground: time, day rollover, authorisation (TA-1/TA-7), matured weakenings (LV-11), self-check
  /// (TA-5), partner cache, heartbeat (TA-2).
  func refresh() async {
    // Stored state that could not be read at launch (device locked) is read now; until that works the app
    // knows nothing about this device, so it neither checks, reports nor saves anything.
    // A damaged file that could not be set aside is tried again as well; meanwhile the app works, unsaved.
    if isStoredStateUnreadable || isStoredStateDamaged { loadStoredState() }
    guard !isStoredStateUnreadable else { return }
    dropUnseenPartnerConsentPrompt()
    // TODO(SC-6): when `needsTimeConfirmation`, fetch server time / an HTTPS Date header → `recordTrustedTime`.
    timeReference.observe(
      deviceNow: env.clock.now, uptime: env.clock.uptime, bootID: env.clock.bootID)
    let closedADay = rollOverDays()
    // G2: before any network call, so a slow or hanging backend never delays X1 · Get help.
    takeShieldHandoffsNow()
    // An open X1 keeps its guide and its X3-Ask: dropping either under it would freeze X2 at 10:00 or lose the
    // answer (`GetHelpStore.timerDropped()` covers the rest).
    if helpPresentation == nil, waitingHelp == nil {
      if sosTimerStart != nil, !hasFreshUrgeTimer { endUrgeTimer() }
      settleStaleUrgeOutcome()
    }
    if wasBackgrounded, sosTimerStart != nil { sosTimerResumed = true }
    wasBackgrounded = false
    notificationPermission = await env.notifications.status()
    await checkAuthorization()
    if onboardingComplete {
      await applyMaturedChanges()
      await refreshTokensDailyIfDue()
      // WB-3: a new bundled gambling list reaches `ungoon.web` (the self-check cannot see a stale list).
      if authorization == .approved { await env.screenTime.reconcileWebPlan() }
      // G11 safety net: ends every expired open (`endSession` re-applies its per-slot store) before comparing.
      await runSelfCheck(reportRepairs: true)
      writeShieldSubtitles()
    }
    // Step 7: the Safari list follows the modules (launch, foreground, app update, a schedule that began or
    // ended). Started here and not waited for, so a slow reload never delays the partner state or the heartbeat;
    // what Ungoon expects is saved before this returns, so the state read below already knows it.
    startSafariBlockerSync()
    await refreshPartner()
    // R2-2 (ST-3): a day closed → its publishers run as soon as the partner state is known (the heartbeat below is
    // the backstop for a failed or skipped run).
    if closedADay { await publishOnDayClose() }
    if onboardingComplete {
      // LV-11: matured weakenings that waited for the partner state (the first foreground of this process).
      await applyMaturedChanges()
      await refreshWeakeningRequests()
      await refreshUnlockRequests()
    }
    await syncNotificationPrivacy()
    // Step 7 (plan 09 §7.3): one read of Safari's switch, after the partner state is known (a switch-off is told
    // to the partner at once) and before the heartbeat, which carries the settled state.
    await checkSafariBlocker(heartbeatFollows: true)
    await sendHeartbeatIfPaired()
    // UR-7: P9's lists and the Partner tab badge.
    await refreshRequests()
    scheduleBackgroundCheckIn()
    persist()
    offerPartnerConsent()
    await safariBlocker.waitUntilIdle()
  }

  /// TA-3b: the best-effort background check-in, run by `BGAppRefreshTask` `ch.phish.ungoon.heartbeat`
  /// (`UngoonApp`). Only what a heartbeat needs: the stored state (for the device ID), authorisation, notification
  /// permission and the partner state, then the heartbeat (which also moves the TA-3a reminder) and the next
  /// request. No self-check, no takeover and no Screen Time tamper report here: the next foreground does those
  /// (TA-1, TA-5); the server derives a revocation from the heartbeat's `auth_status` (03 Tech §7.3). The one
  /// exception is Safari's switch (plan 09 §7.3): it is read here too, a switch-off is reported at this run, and the
  /// heartbeat carries the state. The rules are not rebuilt in the background.
  func backgroundCheckIn() async {
    if isStoredStateUnreadable || isStoredStateDamaged { loadStoredState() }
    // Locked device: the snapshot has complete file protection and cannot be read, which is when iOS usually runs
    // this task (overnight, in a pocket). The heartbeat then comes from the small heartbeat context file (readable
    // after the first unlock; device ID, partner flag and counts only), and the snapshot is neither read nor written.
    guard !isStoredStateUnreadable else {
      await backgroundCheckInWhileLocked()
      return
    }
    timeReference.observe(
      deviceNow: env.clock.now, uptime: env.clock.uptime, bootID: env.clock.bootID)
    // The heartbeat carries this status and the server derives a revocation from it: never an unsettled read.
    authorization = await readAuthorization()
    if authorization == .approved { everApprovedScreenTime = true }
    notificationPermission = await env.notifications.status()
    await refreshPartner()
    // The next request is asked for as soon as the partner state is known, before the Safari read and the
    // heartbeat: neither may cost the next background run when it is slow (the read is bounded as well,
    // `SafariBlockerCoordinator.detect`).
    scheduleBackgroundCheckIn()
    await checkSafariBlocker(heartbeatFollows: true)
    await sendHeartbeatIfPaired()
    persist()
  }

  /// TA-3b on a locked phone. Without a stored context the device ID is unknown, and a heartbeat with a new random
  /// one would look like a second device: nothing is sent then. Either way the used-up request is asked for again
  /// (otherwise one locked run ends the background check-ins until the app is opened), and nothing is cancelled
  /// here: "no partner" read on a locked phone may only mean the session could not be read (Step 2D: the Keychain
  /// item needs `kSecAttrAccessibleAfterFirstUnlock`). The next readable run or foreground cancels what is stale.
  private func backgroundCheckInWhileLocked() async {
    // First, so nothing that follows (the Safari read, the network) can cost the next background run.
    env.backgroundRefresh.submit(
      identifier: BackgroundCheckIn.taskIdentifier,
      earliestBegin: env.clock.now.addingTimeInterval(BackgroundCheckIn.earliestDelay))
    if let context = env.storage.loadHeartbeatContext(), context.hasPartner {
      timeReference.observe(
        deviceNow: env.clock.now, uptime: env.clock.uptime, bootID: env.clock.bootID)
      // The snapshot is unreadable, so whether access was ever approved is unknown: always the settled answer
      // (this is a cold background start, where the first read can be `.notDetermined`, PF-06).
      authorization = await env.screenTime.settledAuthorizationStatus()
      notificationPermission = await env.notifications.status()
      await refreshPartner()
      if hasPartner {
        // Step 7: `blocker/meta.json` is readable on a locked phone (after the first unlock), the snapshot is not.
        await checkSafariBlocker(heartbeatFollows: true)
        await sendHeartbeat(context)
      }
    }
  }

  func noteBackgrounded() {
    wasBackgrounded = true
    // LV-4: a Commit wait counts only while Ungoon is in front. Pausing every running wait here (not only from S6)
    // closes "start the wait, leave S6, go back to the game, come back later". S6 and M7 resume it when they are
    // on screen again (continue within 10 min, restart at the same step after that).
    pauseAllCommitWaits()
    persist()
  }

  /// LV-4: stops every running Commit wait (S6 and the M7 weakening gate share one run per module).
  func pauseAllCommitWaits() {
    for slot in runtimes.keys.sorted() where runtimes[slot]?.cooldown?.isRunning == true {
      runtimes[slot]?.leaveCommitCooldown(now: now)
    }
  }

  /// Closes ended days (ST-1). Returns true when at least one day closed for some module (the day-close hook).
  @discardableResult
  private func rollOverDays() -> Bool {
    var closedAny = false
    for slot in runtimes.keys {
      guard var runtime = runtimes[slot] else { continue }
      let module = modules[slot] ?? .withDefaults(slot)
      // Closed day + any days skipped while the app did not run (ST-1).
      let closed = runtime.rollOver(module: module, now: now, calendar: calendar)
      if !closed.isEmpty {
        closedAny = true
        // R2-5: each closed day keeps its M10 detail (counts and one flag, on this phone only).
        streakDays[slot, default: []].append(contentsOf: closed.map(StreakDay.init(closing:)))
        // ST-6: only the 90-day window is stored; older days fold into the baseline, so the streak is not cut.
        let trimmed = StreakHistoryBuilder.trim(
          streakDays[slot] ?? [], baseline: streakBaselines[slot] ?? StreakSummary(),
          openDay: runtime.usage.day, calendar: calendar)
        streakDays[slot] = trimmed.kept
        streakBaselines[slot] = trimmed.baseline == StreakSummary() ? nil : trimmed.baseline
      }
      runtimes[slot] = runtime
    }
    return closedAny
  }

  // MARK: Screen Time authorisation (ON-2, TA-1, TA-7)

  /// TA-1 on every foreground, and O3-Denied's re-check. One check runs at a time: `launch()` and the first
  /// `.active` overlap on a cold start, and a second caller waits for the running check instead of starting its
  /// own, so one switch-off is concluded, reported and shown once.
  func checkAuthorization() async {
    if let running = authorizationCheck {
      await running.value
      return
    }
    let check = Task {
      await concludeAuthorization()
      authorizationCheck = nil
    }
    authorizationCheck = check
    await check.value
  }

  /// Access is expected to be on: it was approved before and is not known to be off. Only then would a
  /// non-approved answer be news (streaks restart, partner told, T6).
  private var expectsScreenTimeAccess: Bool { everApprovedScreenTime && revokedAt == nil }

  /// PF-06 (issue 10): right after a cold start the first read can be `.notDetermined` although access is on. The
  /// adapter's settled answer (re-read for about 3 s, never a silent request) is used while access is expected to be
  /// on, and for the first read of a launch on any phone that was approved before: after a known switch-off, access
  /// may be back on in Settings, and one wrong read would show M1-NoAccess until the next foreground. Otherwise one
  /// read is enough: nothing is concluded from it, and a phone without access (first run, supporter, already
  /// revoked) does not wait 3 s on every foreground.
  private func readAuthorization() async -> ScreenTimeAuthorization {
    let firstOfLaunch = !hasReadAuthorizationThisLaunch
    hasReadAuthorizationThisLaunch = true
    if expectsScreenTimeAccess || (firstOfLaunch && everApprovedScreenTime) {
      return await env.screenTime.settledAuthorizationStatus()
    }
    return await env.screenTime.authorizationStatus()
  }

  /// `authorization` keeps its last value until the answer has settled, so nothing on screen (M1-NoAccess, T1) and
  /// no heartbeat shows an unsettled read.
  private func concludeAuthorization() async {
    let wasExpected = expectsScreenTimeAccess
    let status = await readAuthorization()
    authorization = status
    if status == .approved {
      everApprovedScreenTime = true
      revokedAt = nil
      return
    }
    // "Switched off" only from a settled answer (`wasExpected` chose the settled read), never from one read.
    guard wasExpected, everApprovedScreenTime, revokedAt == nil else { return }
    revokedAt = now
    for slot in runtimes.keys { runtimes[slot]?.noteAuthorizationRevoked() }
    await report(.authRevoked(at: now))
    takeoverPhase = .revoked
    if onboardingComplete { presentTakeover() }
  }

  /// O2 / T6 / M1-NoAccess: Apple's `.individual` prompt via the adapter. The status is read again after the
  /// prompt (FL-01b): callers treat anything but `.approved` as "not approved", never `.denied` alone, because
  /// "Don't Allow" may leave it at `.notDetermined` (forum 747915, UNVERIFIED).
  func requestAuthorization() async throws(ScreenTimeError) -> ScreenTimeAuthorization {
    var status = try await env.screenTime.requestAuthorization()
    if status != .approved, await env.screenTime.authorizationStatus() == .approved {
      status = .approved
    }
    authorization = status
    if status == .approved {
      everApprovedScreenTime = true
      revokedAt = nil
    }
    persist()
    return status
  }

  /// O2-Error variants the fake can script (NFR-6) — kept out of UngoonCore's ScreenTimeError on purpose.
  func noteAuthorization(_ status: ScreenTimeAuthorization) {
    authorization = status
  }

  // MARK: T6 takeover

  func restoreProtection() async {
    takeoverPhase = .restoring
    let status = (try? await requestAuthorization()) ?? authorization
    guard status == .approved else {
      takeoverPhase = .revoked
      return
    }
    _ = await applyShields()
    await runSelfCheck(reportRepairs: false)
    await sendHeartbeatIfPaired()
    takeoverPhase = .restored
  }

  func dismissTakeover() { isTakeoverPresented = false }

  // MARK: Shields (TA-5)

  /// Applies every expected shield and clears unexpected ones. Returns per-slot success.
  @discardableResult
  func applyShields() async -> [ModuleSlot: Bool] {
    guard authorization == .approved else { return [:] }
    let expected = ShieldSelfCheck.expectedShields(
      modules: moduleList, runtimes: runtimes, now: now, calendar: calendar)
    var result: [ModuleSlot: Bool] = [:]
    for slot in expected.keys.sorted() {
      guard let shield = expected[slot] else { continue }
      do {
        try await env.screenTime.applyShield(shield.request)
        result[slot] = true
      } catch {
        result[slot] = false
      }
    }
    // A slot with a live open (S10 / S6, G11) is lifted on purpose and left out of `expected`. Clearing it would
    // wipe its whole store, session key, level and selection, so the re-shield monitor could not bring it back.
    let live = ShieldSelfCheck.liveSessions(await env.screenTime.openSessions(), now: now)
    let applied = await env.screenTime.appliedShields()
    for slot in applied.keys.sorted() where expected[slot] == nil && !live.contains(slot) {
      try? await env.screenTime.clearShield(for: slot)
    }
    return result
  }

  /// O6: apply one module (progress rows). True when its shield (or its clearing) succeeded.
  func applyShield(for slot: ModuleSlot) async -> Bool {
    let expected = ShieldSelfCheck.expectedShields(
      modules: moduleList, runtimes: runtimes, now: now, calendar: calendar)
    if let shield = expected[slot] {
      do {
        try await env.screenTime.applyShield(shield.request)
        return true
      } catch {
        return false
      }
    }
    // A live open (G11) is lifted on purpose: never cleared here (see `applyShields`).
    let live = ShieldSelfCheck.liveSessions(await env.screenTime.openSessions(), now: now)
    if live.contains(slot) { return true }
    do {
      try await env.screenTime.clearShield(for: slot)
      return true
    } catch {
      return false
    }
  }

  /// TA-5 self-check; `reportRepairs` raises the M1-Repaired banner when the re-apply fixed something.
  func runSelfCheck(reportRepairs: Bool) async {
    isChecking = true
    let result = await ShieldSelfCheck.run(
      adapter: env.screenTime, modules: moduleList, runtimes: runtimes, now: now, calendar: calendar
    )
    let check = SelfCheckResult(at: now, before: result.before, after: result.after)
    lastCheck = check
    storedShieldCounts = StoredShieldCounts(result.after)
    let repaired = check.repairedSlots
    if reportRepairs, !repaired.isEmpty {
      repairNotice = RepairNotice(slots: repaired, at: now)
      repairsThisMonth.append(now)
    }
    isChecking = false
    persist()
  }

  // MARK: Token expiry (Backlog B1; PRD MO-7, 05 User Flows FL-10 step 6a, architecture R-3)

  /// Starts listening for token-expiry messages while the app runs (once per process). The app is the only writer of
  /// a module's selection (R-8); the Monitor extension never refreshes.
  func startObservingTokenExpiries() {
    guard tokenExpiryTask == nil else { return }
    let screenTime = env.screenTime
    tokenExpiryTask = Task { [weak self] in
      for await event in await screenTime.tokenExpiries() {
        await self?.handleTokenExpiry(event)
      }
    }
  }

  /// MO-7: refreshes the expired tokens of the event's module (or, when the platform does not say which, of every
  /// enabled module). The adapter saves the refreshed selection and re-applies the slot (`ShieldApplier`, never
  /// `ungoon.web`); this stores the refreshed targets in the module record so later applies use them, and re-bases an
  /// open weakening of that module onto them (`rebaseOpenWeakenings`). A refresh that fails or loses tokens marks the
  /// module "Needs re-picking" (M1-NeedsRepick). Logs one counts-and-date entry; the daily fallback
  /// (`dailyCheck`) logs one only when it changed something, so the Debug row still shows whether the message fires.
  func handleTokenExpiry(_ event: TokenExpiryEvent, dailyCheck: Bool = false) async {
    guard !isStoredStateUnreadable else { return }
    let slots = event.slot.map { [$0] } ?? enabledModules.map(\.id)
    var refreshed = 0
    var changed = 0
    var repick = 0
    for slot in slots where modules[slot] != nil {
      let before = modules[slot]?.targets
      let result = await env.screenTime.refreshTokens(slot: slot)
      // A module deleted or re-picked while the refresh ran keeps what it has now.
      guard let module = modules[slot], module.targets == before else { continue }
      if let targets = result.targets, targets != module.targets {
        var updated = module
        updated.targets = targets
        modules[slot] = updated
        rebaseOpenWeakenings(slot, oldBase: module, newBase: updated)
        changed += 1
      }
      switch result {
      case .refreshed, .unchanged:
        tokenRepickSlots.remove(slot)
        refreshed += 1
      case .partial, .failed:
        tokenRepickSlots.insert(slot)
        repick += 1
      case .notApplied:
        break
      }
    }
    if !dailyCheck || changed > 0 || repick > 0 {
      tokenExpiryLog.record(
        .init(at: now, refreshed: refreshed, needsRepick: repick, dailyCheck: dailyCheck))
    }
    persist()
  }

  /// B1 fallback (does not rely on the expiry message): at most once a day, on a foreground with Screen Time access,
  /// refresh every enabled module as if a message had arrived. Refreshing tokens that are still valid hands them back
  /// unchanged (UNVERIFIED on a device, B1 device check); the adapter then answers `.unchanged` and nothing is stored,
  /// re-based or logged. A clock that went backwards runs it again.
  func refreshTokensDailyIfDue() async {
    guard authorization == .approved else { return }
    if let last = lastDailyTokenRefresh, now >= last, now.timeIntervalSince(last) < 24 * 3600 {
      return
    }
    lastDailyTokenRefresh = now
    await handleTokenExpiry(TokenExpiryEvent(), dailyCheck: true)
  }

  /// M1-Repaired: shown for 24 h or until tapped.
  var activeRepairNotice: RepairNotice? {
    guard let notice = repairNotice, now.timeIntervalSince(notice.at) < 24 * 3600 else {
      return nil
    }
    return notice
  }

  func dismissRepairNotice() {
    repairNotice = nil
    persist()
  }

  var repairsInCurrentMonth: Int {
    let month = calendar.dateComponents([.year, .month], from: now)
    return repairsThisMonth.filter { calendar.dateComponents([.year, .month], from: $0) == month }
      .count
  }

}

// MARK: - Module edits (LV-9 … LV-12, MO-5), notes, notifications, settings

extension AppModel {

  /// The gate for a proposed version of a module (new modules are gated as "off → on").
  func gate(for proposed: Module, targetsRemoved: Int? = nil) -> ChangeGate {
    guard let current = modules[proposed.id] else {
      var off = proposed
      off.isEnabled = false
      return ChangePolicy.gate(
        from: off, to: proposed, hasPartner: hasPartner, runtime: nil, now: now,
        calendar: calendar)
    }
    return ChangePolicy.gate(
      from: current, to: proposed, hasPartner: hasPartner,
      runtime: runtime(for: current.id), targetsRemoved: targetsRemoved,
      now: now, calendar: calendar)
  }

  func deleteGate(for slot: ModuleSlot) -> ChangeGate? {
    guard let module = modules[slot] else { return nil }
    return ChangePolicy.deleteGate(
      module, hasPartner: hasPartner, runtime: runtime(for: slot), now: now, calendar: calendar)
  }

  /// LV-10: the Commit weakening gate starts (or resumes) the module's real cooldown run.
  func startWeakeningCooldown(_ slot: ModuleSlot) { startCommitWait(slot) }

  /// LV-4: X1-Shield-Commit "Start 30 sec wait" starts (or resumes) the cooldown for today's next Commit open (S6).
  /// The same run the weakening gate uses: one cooldown per module and step.
  func startCommitWait(_ slot: ModuleSlot) {
    guard let module = modules[slot], module.level == .commit else { return }
    var runtime = runtime(for: slot)
    // Issue 11 §3: the typed reason lives exactly as long as the wait. Checked before the resume, which is what
    // restarts a wait left for more than 10 min.
    dropStaleCommitReasonDraft(slot, runtime: runtime)
    runtime.startCommitCooldown(module: module, now: now)
    runtimes[slot] = runtime
    persist()
  }

  /// Issue 11 §3: the reason typed so far in S6 for today's next open, if its wait is still the same one (back
  /// within 10 min, same step, same day). nil otherwise.
  func commitReasonDraft(for slot: ModuleSlot) -> String? {
    guard let draft = commitReasonDrafts[slot],
      runtime(for: slot).keepsCommitReasonDraft(forStep: draft.step, at: now)
    else { return nil }
    return draft.text
  }

  /// Issue 11 §3: S6 left the front (background, Back, Get help closed) with this text in the field. Kept in the
  /// local snapshot only (PR-2): never a payload, a backend call or the App Group. Empty text removes the draft.
  func saveCommitReasonDraft(_ text: String, for slot: ModuleSlot) {
    let draft: CommitReasonDraft? =
      text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      ? nil : CommitReasonDraft(text: text, step: runtime(for: slot).usage.commitOpens)
    guard commitReasonDrafts[slot] != draft else { return }
    commitReasonDrafts[slot] = draft
    persist()
  }

  private func dropStaleCommitReasonDraft(_ slot: ModuleSlot, runtime: ModuleRuntime) {
    guard let draft = commitReasonDrafts[slot],
      !runtime.keepsCommitReasonDraft(forStep: draft.step, at: now)
    else { return }
    commitReasonDrafts.removeValue(forKey: slot)
  }

  /// LV-10: passing the Commit weakening gate counts as an open (next cooldown step grows) without lifting the
  /// shield. Returns false if the cooldown or reason is not satisfied.
  func completeWeakeningCooldown(_ slot: ModuleSlot, reason: String) -> Bool {
    guard let module = modules[slot] else { return false }
    var runtime = runtime(for: slot)
    do {
      try runtime.completeWeakeningCooldown(module: module, reason: reason, now: now)
    } catch {
      return false
    }
    runtimes[slot] = runtime
    persist()
    return true
  }

  /// Applies a module version whose gate has been passed (or was `applyNow`). Reports a weakening to the partner
  /// (TA-4) with slot + levels only.
  /// `fromProposal`: the module is a matured pending change or an approved "Ask partner" request (LV-11).
  /// `targetsRemoved`: how many apps/categories/sites the picker removed (an `applyNow` edit passes
  /// `selection.removed`). The classifier needs it: without it a changed selection counts as a removal, and adding
  /// apps was reported to the partner as "weakened" (build 7 phone test). Gated, proposal and matured paths keep nil.
  func commit(_ module: Module, fromProposal: Bool = false, targetsRemoved: Int? = nil) async {
    // An open "Ask partner" request was computed against the old settings: it is closed, never applied later.
    await closeWeakeningRequest(module.id)
    let old = modules[module.id]
    modules[module.id] = module
    // Step 7: the ordered own-site list follows the module's Screen Time sites (a removed one is gone from the
    // Safari list too; a freed place among the first 10 is filled by the next oldest site).
    updateOwnSites {
      $0.reconcile(
        slot: module.id, old: old?.webFilter.customDomains ?? [],
        new: module.webFilter.customDomains)
    }
    // MO-7: a new pick replaces the expired tokens, unless it is a proposal whose own selection was picked before
    // the module's tokens expired (`rebaseOpenWeakenings`): those tokens are just as old.
    let proposalTokensOld = tokenRepickProposalSlots.remove(module.id) != nil && fromProposal
    if proposalTokensOld {
      tokenRepickSlots.insert(module.id)
    } else if old?.targets != module.targets {
      tokenRepickSlots.remove(module.id)
    }
    noteNoLongerAwaitingAccess(module)
    pending.moduleEdited(module.id)
    var runtime = runtimes[module.id] ?? ModuleRuntime(module: module, now: now, calendar: calendar)
    runtime.noteModuleState(module)
    runtimes[module.id] = runtime
    let weakened = old.flatMap { old in
      TamperEventPayload.moduleWeakened(
        from: old, to: module,
        classification: ModuleEditClassifier.classify(
          from: old, to: module, targetsRemoved: targetsRemoved),
        at: now)
    }
    if let event = weakened {
      await report(event)
    }
    persist()
    await applyShields()
    await runSelfCheck(reportRepairs: false)
    writeShieldSubtitles()
    // Step 7: every web-filter change (also one that passed its weakening gate) rebuilds the Safari rules; they are
    // reloaded only when the bytes changed. Not waited for: `safariBlocker.isSyncing` shows it.
    startSafariBlockerSync()
    // PA-4: the partner's P5 follows every change (R2-2: streak counts too, e.g. a module added or deleted).
    await publishSharedState()
  }

  /// Adds/updates modules without gates (FL-01b: a new module is a strengthening; "needs access" saves it off).
  func setUpModules(_ list: [Module]) {
    for module in list {
      modules[module.id] = module
      noteNoLongerAwaitingAccess(module)
      if runtimes[module.id] == nil {
        runtimes[module.id] = ModuleRuntime(module: module, now: now, calendar: calendar)
      }
    }
    updateOwnSites()
    persist()
  }

  /// FL-01b "Don't Allow": the chosen module is saved switched off and marked as waiting for access
  /// (M1-NeedsAccess; O3-Resume and "Allow…" continue it in M3). A module that already exists is left as it is.
  func saveAwaitingAccess(_ module: Module) {
    guard modules[module.id] == nil else { return }
    var disabled = module
    disabled.isEnabled = false
    setUpModules([disabled])
    awaitingAccess.insert(module.id)
    persist()
  }

  /// A module that is on, or has targets, no longer waits for access.
  private func noteNoLongerAwaitingAccess(_ module: Module) {
    if module.isEnabled || !module.targets.counts.isEmpty { awaitingAccess.remove(module.id) }
  }

  /// LV-11 "Wait 24 hours". Returns true when it replaced an older pending change (M8-Replaced).
  ///
  /// - Parameter holding: Step 7: the module the change was computed against, when that is the module "holding" a
  ///   Safari-only own site the change removes (`ownSiteRemoval`). It becomes the change's base only when it is
  ///   exactly the stored module plus such sites; anything else is ignored and the stored module is the base.
  @discardableResult
  func schedulePendingChange(_ proposed: Module, from holding: Module? = nil) async -> Bool {
    // "Wait 24 hours instead": one weakening per module is in flight, so the request to the partner is withdrawn.
    await closeWeakeningRequest(proposed.id)
    let replaced = pending.bySlot[proposed.id] != nil
    guard let live = modules[proposed.id] else { return replaced }
    var base = live
    if let holding, moduleHolding(proposed.id, removedFrom: holding, to: proposed) == holding {
      base = holding
    }
    let change = PendingChange(base: base, proposed: proposed, requestedAt: now)
    pending.submit(change)
    if let event = TamperEventPayload.weakeningEvent(
      .weakeningStarted, from: base, to: proposed,
      classification: ModuleEditClassifier.classify(from: base, to: proposed),
      effectiveAt: change.appliesAt, at: now
    ) {
      await report(event)
    }
    persist()
    return replaced
  }

  /// LV-11: cancelling is a strengthening, so it is immediate.
  func cancelPendingChange(_ slot: ModuleSlot) async {
    guard let change = pending.bySlot[slot] else { return }
    do {
      try pending.cancel(slot)
    } catch {
      return
    }
    if weakeningRequests[slot] == nil { tokenRepickProposalSlots.remove(slot) }
    if let event = TamperEventPayload.weakeningEvent(
      .weakeningCancelled, from: change.base, to: change.proposed,
      classification: ModuleEditClassifier.classify(from: change.base, to: change.proposed), at: now
    ) {
      await report(event)
    }
    persist()
  }

  private func applyMaturedChanges() async {
    // Stale changes (module edited or deleted since the request, or no longer valid) are dropped, never applied.
    // TODO(LV-11): tell the user about `resolution.dropped` (M8 copy).
    // LV-12 is re-checked with the partner state. Until that was loaded in this process (a cold launch, offline)
    // a change that needs it waits, instead of being dropped as "no partner" (`refresh` calls this again once the
    // partner state is known).
    let resolution = pending.takeMatured(
      current: modules, safariOnlySites: safariOnlyOwnSitesBySlot, hasPartner: hasPartner,
      isPartnerStateKnown: isPartnerStateKnown, now: now)
    for change in resolution.apply {
      appliedChanges[change.slot] = change
      await applyWaitedWeakening(from: change.base, to: change.proposed)
    }
    if !resolution.dropped.isEmpty { persist() }
  }

  // MARK: "Ask partner" requests (LV-11, M7-Sent / M7-Denied / M7-Expired)

  /// The open request for exactly this change, if there is one (M7 then resumes instead of asking again).
  func weakeningRequest(
    current: Module, proposed: Module, isDelete: Bool
  ) -> OpenWeakeningRequest? {
    guard let open = weakeningRequests[current.id], open.base == current,
      open.proposed == proposed, open.isDelete == isDelete
    else { return nil }
    return open
  }

  /// "Ask partner": the backend gets the slot, the two levels and the kind of change only (PR-1). The request is remembered until
  /// it is answered, withdrawn or expired. A newer request for the same module replaces the older one.
  @discardableResult
  func askPartner(
    current: Module, proposed: Module, isDelete: Bool = false
  ) async throws(PartnerError) -> OpenWeakeningRequest {
    // `weaken_change` is the KIND of the change (LV-10), never its target; deleting a module is its own kind.
    let change =
      isDelete
      ? WeakeningReason.deleteModule
      : ModuleEditClassifier.classify(from: current, to: proposed).weakenings.first
        ?? (proposed.level < current.level ? .lowerLevel : .removeTargets)
    // UR-4 (build 8): weakening requests count toward the 6 per 24 h but never wait for the 10-min gap.
    if let limit = weakeningRequestLimit { throw .rateLimited(retryAt: limit.retryAt) }
    // PA-8: a kind I did not agree to goes out only once the server hides it.
    try await clearKindsForSending([current.kind])
    let id: UUID
    do {
      id = try await env.partner.sendWeakeningRequest(
        slot: current.id, from: current.level, to: proposed.level, change: change)
    } catch {
      if case .rateLimited(let retryAt) = error {
        throw .rateLimited(
          retryAt: UnlockRequestPolicy.limit(
            history: unlockHistory, now: now, serverRetryAt: retryAt, kind: .weakening
          ).retryAt)
      }
      throw error
    }
    await closeWeakeningRequest(current.id)
    let open = OpenWeakeningRequest(
      id: id, base: current, proposed: proposed, isDelete: isDelete, sentAt: now)
    weakeningRequests[current.id] = open
    unlockHistory = UnlockRequestPolicy.replacing(
      unlockHistory,
      with: UnlockRequestRecord(
        slot: current.id, requestedMinutes: 0, sentAt: now, kind: .weakening),
      now: now)
    persist()
    return open
  }

  /// Re-reads the backend (never trusts a push alone, G10). An approval applies the change at once; a denial
  /// or an expiry is kept until the user has seen it (`acknowledgeWeakeningRequest`).
  @discardableResult
  func checkWeakeningRequest(
    _ slot: ModuleSlot
  ) async throws(PartnerError) -> WeakeningRequestOutcome {
    guard let open = weakeningRequests[slot] else { return .none }
    switch open.state {
    case .denied: return .denied
    case .expired: return .expired
    case .pending: break
    }
    let status = try await backendStatus(of: open)
    // The request may have been withdrawn or replaced while the call was under way.
    guard weakeningRequests[slot]?.id == open.id else { return .none }
    switch status {
    case .pending:
      return .pending
    case .approved:
      return await applyApproved(open)
    case .denied:
      weakeningRequests[slot]?.state = .denied
      persist()
      return .denied
    case .expired, .withdrawn:
      weakeningRequests[slot]?.state = .expired
      persist()
      return .expired
    }
  }

  private func backendStatus(
    of open: OpenWeakeningRequest
  ) async throws(PartnerError) -> OutgoingRequestStatus {
    do {
      return try await env.partner.weakeningRequestStatus(open.id)
    } catch {
      // The backend no longer has it as an open request: nothing will ever be answered.
      guard error == .requestClosed else { throw error }
      return .expired
    }
  }

  /// LV-11: the partner said yes, so the change applies at once, unless the module is no longer the one the
  /// request was made for.
  private func applyApproved(_ open: OpenWeakeningRequest) async -> WeakeningRequestOutcome {
    weakeningRequests[open.slot] = nil
    // Step 7: a request to remove a Safari-only own site was made for the module "holding" that site.
    guard moduleHolding(open.slot, removedFrom: open.base, to: open.proposed) == open.base else {
      persist()
      return .none
    }
    if open.isDelete {
      await deleteModule(open.slot)
    } else {
      await applyWaitedWeakening(from: open.base, to: open.proposed)
    }
    return .applied
  }

  /// Withdraws the module's open request (or forgets an answered one). Nothing about the module changes.
  func closeWeakeningRequest(_ slot: ModuleSlot) async {
    guard let open = weakeningRequests.removeValue(forKey: slot) else { return }
    persist()
    if open.state == .pending { try? await env.partner.withdrawWeakeningRequest(open.id) }
  }

  /// The user has seen M7-Denied / M7-Expired: the answered request is forgotten. A pending one stays.
  func acknowledgeWeakeningRequest(_ slot: ModuleSlot) {
    guard let open = weakeningRequests[slot], open.state != .pending else { return }
    weakeningRequests[slot] = nil
    persist()
  }

  /// Every foreground: answers that arrived while the app was closed or M7 was not on screen.
  private func refreshWeakeningRequests() async {
    guard !weakeningRequests.isEmpty else { return }
    // The pairing ended (either side): the backend cancelled its open requests (PA-5).
    guard hasPartner || partnerSyncError != nil else {
      weakeningRequests = [:]
      persist()
      return
    }
    for slot in weakeningRequests.keys.sorted() {
      _ = try? await checkWeakeningRequest(slot)
    }
  }

  // MARK: Unlock requests (S8 / S9; UR-1 … UR-5)

  /// S9 for a request id (a push tap, `HomeRoute.unlockStatus`): the module's request this phone knows, if any.
  func unlockRequest(id: UUID) -> OutgoingUnlockRequest? {
    unlockRequests.values.first { $0.id == id }
  }

  /// S8-LimitReached before anything is sent (UR-4 client mirror; the backend stays authoritative).
  var unlockRequestLimit: UnlockRequestLimit? {
    UnlockRequestPolicy.limit(history: unlockHistory, now: now, kind: .unlock)
  }

  /// UR-4 for an "Ask partner" weakening request (build 8): only the 6-in-24-h cap applies (no 10-min gap).
  var weakeningRequestLimit: UnlockRequestLimit? {
    UnlockRequestPolicy.limit(history: unlockHistory, now: now, kind: .weakening)
  }

  /// S8 Send (UR-1, UR-4): the backend gets the slot, the module's level, the minutes and the preset reason code
  /// only (`UnlockRequestPayload`, PR-1, PR-2). Never queued when offline (a stale request is no use, FL-05 step 6).
  /// The new request replaces the module's older one (UR-4) and the block screen says "Request sent at …".
  @discardableResult
  func sendUnlockRequest(
    slot: ModuleSlot, minutes: Int, reason: UnlockPresetReason?
  ) async throws(UnlockSendError) -> OutgoingUnlockRequest {
    guard let module = modules[slot], hasPartner else { throw .notAvailable }
    if let limit = unlockRequestLimit { throw .limitReached(limit) }
    let payload: UnlockRequestPayload
    do {
      payload = try UnlockRequestPayload(
        slot: slot, level: module.level, requestedMinutes: minutes, reason: reason)
    } catch {
      throw .notAvailable
    }
    let request: OutgoingUnlockRequest
    do {
      // PA-8: a kind I did not agree to goes out only once the server hides it.
      try await clearKindsForSending([slot.kind])
      request = try await env.partner.createUnlockRequest(payload)
    } catch {
      switch error {
      case .offline:
        throw .offline
      case .rateLimited(let retryAt):
        throw .limitReached(
          UnlockRequestPolicy.limit(
            history: unlockHistory, now: now, serverRetryAt: retryAt, kind: .unlock))
      default:
        throw .failed
      }
    }
    unlockHistory = UnlockRequestPolicy.replacing(
      unlockHistory, with: request.historyRecord, now: now)
    unlockRequests[slot] = request
    persist()
    writeShieldSubtitles()
    return request
  }

  /// S9: re-reads the module's request from the backend while it waits for an answer (never trusts a push alone,
  /// UR-3), and applies an approval at once (`applyUnlockApproval`). Returns the state to show; nil = no request.
  /// A failed read throws and changes nothing; a request the backend no longer has counts as unanswered.
  @discardableResult
  func checkUnlockRequest(_ slot: ModuleSlot) async throws(PartnerError) -> UnlockRequestPhase? {
    guard let local = unlockRequests[slot] else { return nil }
    if local.status == .pending {
      var server: OutgoingUnlockRequest
      do {
        server = try await env.partner.unlockRequest(local.id)
      } catch {
        guard error == .notFound || error == .requestClosed else { throw error }
        server = local
        server.status = .expired
      }
      // Replaced, withdrawn or acknowledged while the call was under way.
      guard unlockRequests[slot]?.id == local.id else { return unlockRequests[slot]?.phase(at: now) }
      unlockRequests[slot]?.update(from: server)
      noteUnlockStatusChanged(slot)
    }
    if case .approved = unlockRequests[slot]?.phase(at: now) {
      try? await applyUnlockApproval(slot)
    }
    return unlockRequests[slot]?.phase(at: now)
  }

  /// S9-Approved → S9-Active (UR-3): stores the approval in the module's runtime, applies it at trusted time and
  /// lifts the whole module through the adapter until `apply time + approved minutes` (`SessionRequest` kind
  /// `.partnerGrant`; the Monitor extension re-shields at the end, G11). Opens Lockdown too, also during a lock
  /// period (brief D5); never changes the module. Nothing is counted when the lift fails (try again within the
  /// 10 min).
  func applyUnlockApproval(_ slot: ModuleSlot) async throws(UnlockApplyError) {
    guard let request = unlockRequests[slot], let module = modules[slot],
      let approval = request.pendingGrant
    else { throw .notAvailable }
    guard applyingUnlocks.insert(slot).inserted else { throw .notAvailable }
    defer { applyingUnlocks.remove(slot) }
    let appliedAt = now
    var trial = runtime(for: slot)
    do {
      try trial.receiveGrant(approval, for: module)
      try trial.applyGrant(module: module, now: appliedAt)
    } catch {
      throw error == .approvalTimeInFuture ? .notYetValid : .stale
    }
    guard let grant = trial.grant, case .active(let until) = grant.state(at: appliedAt) else {
      throw .notAvailable
    }
    do {
      try await env.screenTime.openSession(
        SessionRequest(slot: slot, target: nil, until: until, kind: .partnerGrant))
    } catch {
      throw .liftFailed
    }
    // Applied on the current runtime (a refresh may have run during the platform call).
    var current = runtime(for: slot)
    do {
      try current.receiveGrant(approval, for: module)
      try current.applyGrant(module: module, now: appliedAt)
    } catch {
      current = trial
    }
    runtimes[slot] = current
    if unlockRequests[slot]?.id == request.id {
      try? unlockRequests[slot]?.recordApplied(current.grant ?? grant)
    }
    recordLift(nil, slot: slot, until: until)
    persist()
    writeShieldSubtitles()
  }

  /// S9-Waiting "Withdraw": the backend cancels the request. Already answered meanwhile → the answer is read instead.
  func withdrawUnlockRequest(_ slot: ModuleSlot) async throws(PartnerError) {
    guard let request = unlockRequests[slot], request.status == .pending else { return }
    do {
      try await env.partner.withdrawUnlockRequest(request.id)
    } catch {
      guard error == .requestClosed else { throw error }
      try await checkUnlockRequest(slot)
      return
    }
    guard unlockRequests[slot]?.id == request.id else { return }
    unlockRequests[slot]?.status = .cancelled
    noteUnlockStatusChanged(slot)
  }

  /// The user has seen how the request ended (S9-Ended, -Denied, -NoAnswer, -ApprovalStale, withdrawn): it is
  /// forgotten. A request still waiting, approved or open stays.
  func acknowledgeUnlockRequest(_ slot: ModuleSlot) {
    guard let request = unlockRequests[slot], request.phase(at: now).isFinished else { return }
    unlockRequests[slot] = nil
    persist()
  }

  /// A push tap for a request this phone does not know (reinstall, or the state was reset): the backend's row is
  /// taken over if its module exists here and no newer request of that module is known. Returns the module.
  @discardableResult
  func adoptUnlockRequest(id: UUID) async throws(PartnerError) -> ModuleSlot? {
    if let known = unlockRequest(id: id) {
      try await checkUnlockRequest(known.slot)
      return known.slot
    }
    let server = try await env.partner.unlockRequest(id)
    guard modules[server.slot] != nil else { return nil }
    if let newer = unlockRequests[server.slot], newer.sentAt > server.sentAt { return nil }
    unlockRequests[server.slot] = server
    noteUnlockStatusChanged(server.slot)
    if case .approved = server.phase(at: now) { try? await applyUnlockApproval(server.slot) }
    return server.slot
  }

  /// Every foreground: answers that arrived while the app was closed, and approvals still to apply (UR-3: push tap,
  /// foreground or Realtime). After the pairing ended the backend cancelled the open requests (PA-5).
  private func refreshUnlockRequests() async {
    guard !unlockRequests.isEmpty else { return }
    guard hasPartner || partnerSyncError != nil else {
      cancelPendingUnlockRequests()
      return
    }
    for slot in unlockRequests.keys.sorted() {
      _ = try? await checkUnlockRequest(slot)
    }
  }

  /// PA-5: the pairing ended (either side) or the user signed out; the backend cancels pending requests. An approval
  /// already given (applied or not) stays: it was given while paired.
  private func cancelPendingUnlockRequests() {
    var changed = false
    for (slot, request) in unlockRequests where request.status == .pending {
      unlockRequests[slot]?.status = .cancelled
      changed = true
    }
    guard changed else { return }
    for slot in unlockRequests.keys { syncUnlockHistory(slot) }
    persist()
    writeShieldSubtitles()
  }

  private func noteUnlockStatusChanged(_ slot: ModuleSlot) {
    syncUnlockHistory(slot)
    persist()
    writeShieldSubtitles()
  }

  /// UR-6: the history entry of the module's request follows its status (counts of approvals and denials).
  private func syncUnlockHistory(_ slot: ModuleSlot) {
    guard let request = unlockRequests[slot] else { return }
    for index in unlockHistory.indices
    where unlockHistory[index].slot == slot && unlockHistory[index].sentAt == request.sentAt {
      unlockHistory[index].status = request.status
    }
  }

  /// WB-7 (build 8): the add-module flow saved a module that wants the Safari list: Home shows its M2, which
  /// offers the setup sheet right away.
  func offerSafariSetup(on slot: ModuleSlot) {
    safariSetupOfferSlot = slot
    selectedTab = .home
    homePath = [.module(slot)]
  }

  /// "Go to Home" / "Back to Home": the Home tab, on M1 itself (anything pushed there is popped).
  func showHome() {
    selectedTab = .home
    homePath.removeAll()
  }

  /// MO-5: delete (after its gate). The module's own page leaves Home's stack with it: a page for a module that no
  /// longer exists must never stay on screen (Mac walk W-01: a ghost "Custom 1" page with a blank picker).
  func deleteModule(_ slot: ModuleSlot) async {
    await closeWeakeningRequest(slot)
    homePath.removeAll { $0 == .module(slot) || $0 == .streakHistory(slot) }
    modules.removeValue(forKey: slot)
    awaitingAccess.remove(slot)
    tokenRepickSlots.remove(slot)
    tokenRepickProposalSlots.remove(slot)
    runtimes.removeValue(forKey: slot)
    streakDays.removeValue(forKey: slot)
    streakBaselines.removeValue(forKey: slot)
    moduleWhy.removeValue(forKey: slot)
    // PR-4: the module's Commit reasons (private journal) go with it; nothing else shows or keeps them.
    commitReasons.removeAll { $0.slot == slot }
    commitReasonDrafts.removeValue(forKey: slot)
    // MO-5 / SO-3: the module's why photos and videos go with it (references and files).
    removeWhyMediaItems { $0.scope == .module(slot) }
    pending.moduleEdited(slot)
    // Step 7: the module's own sites go with it; a place this frees among the first 10 goes to the next oldest.
    let promoted = updateOwnSites()
    try? await env.screenTime.clearShield(for: slot)
    env.shieldSubtitles.write(.plain, for: slot)
    persist()
    if !promoted.isEmpty { await applyShields() }
    startSafariBlockerSync()
    await publishSharedState()
  }

  /// Next free custom slot (MO-1: up to 3).
  var nextCustomSlot: ModuleSlot? {
    ModuleSlot.customSlots.first { modules[$0] == nil }
  }

  /// FL-01: every first-run exit (finish the intro, cut back, support, skip) ends onboarding and records how.
  func completeOnboarding(intent: FirstRunIntent? = nil) {
    onboardingComplete = true
    if let intent { firstRunIntent = intent }
    persist()
    // G2: a hand-off that arrived during onboarding is shown now (if it is still fresh).
    takeShieldHandoffsNow()
  }

  // MARK: Notes (SO-3, PR-2: never uploaded)

  func setWhy(_ text: String) {
    whyNote = String(text.prefix(Self.whyLimit))
    persist()
  }

  /// X4: one note per module (SO-3), never uploaded. An empty text removes the note.
  func setModuleWhy(_ text: String, for slot: ModuleSlot) {
    let trimmed = String(text.prefix(Self.whyLimit))
    if trimmed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      moduleWhy.removeValue(forKey: slot)
    } else {
      moduleWhy[slot] = trimmed
    }
    persist()
  }

  // MARK: Why media (SO-3, Round 1 Step 6; PR-2: never uploaded)

  /// The items of one why (the general why or one module's), oldest first.
  func media(for scope: WhyMediaScope) -> [WhyMediaRef] {
    whyMedia.filter { $0.scope == scope }
  }

  /// X1 "Remember why": the module's own items when it has any (opened from its block screen or gate), else the
  /// general why's. The view shows the first one as the thumbnail.
  func rememberWhyMedia(preferring slot: ModuleSlot?) -> [WhyMediaRef] {
    if let slot {
      let own = media(for: .module(slot))
      if !own.isEmpty { return own }
    }
    return media(for: .general)
  }

  /// Adds a reference to an item the importer has already stored in `env.media` under `ref.id`. Refused with
  /// `.limitReached` when the scope is full (6 general, 3 per module, `WhyMediaRules`); the stored files of a refused
  /// item are removed again, so nothing is left without a reference. Adding an id that is already there changes
  /// nothing.
  func addWhyMedia(ref: WhyMediaRef) throws(WhyMediaRejection) {
    guard !whyMedia.contains(where: { $0.id == ref.id }) else { return }
    guard WhyMediaRules.canAdd(scope: ref.scope, existing: whyMedia) else {
      try? env.media.remove(id: ref.id)
      throw WhyMediaRejection.limitReached
    }
    whyMedia.append(ref)
    persist()
  }

  /// X4 "Delete": the reference and its files. A file that cannot be removed now is an orphan, and the next
  /// launch sweep removes it.
  func removeWhyMedia(_ id: UUID) {
    removeWhyMediaItems { $0.id == id }
    persist()
  }

  /// X4 "Caption": clamped to 120 characters (`WhyMediaRules.clampCaption`); an empty text removes the caption.
  func setWhyMediaCaption(_ id: UUID, _ text: String) {
    guard let index = whyMedia.firstIndex(where: { $0.id == id }) else { return }
    whyMedia[index].caption = text
    persist()
  }

  /// Drops the matching references and removes their files (the caller persists).
  private func removeWhyMediaItems(where matches: (WhyMediaRef) -> Bool) {
    let removed = whyMedia.filter(matches)
    guard !removed.isEmpty else { return }
    whyMedia.removeAll(where: matches)
    for ref in removed { try? env.media.remove(id: ref.id) }
  }

  /// Launch sweep (Tech Architecture §6.1): drops references whose file is gone and removes files no reference
  /// points to. Called **only** right after the stored state was read (`.loaded`): with an unreadable, damaged or
  /// missing state the reference list in memory is not the stored one, and every file would look like an orphan.
  private func sweepWhyMedia() {
    let result = WhyMediaRules.sweep(refs: whyMedia, fileIDs: env.media.storedIDs())
    for id in result.orphanFileIDs { try? env.media.remove(id: id) }
    guard result.changedReferences else { return }
    whyMedia = result.kept
    persist()
  }

  // MARK: Private on-device journal (PR-4)

  /// PR-4: the **one** erase function for the private on-device journal: why text (general and per module), why
  /// photos and videos (references and every file in `env.media`), Commit reasons and urge answers (including a
  /// still unanswered X3-Ask time), and my weekly squad answer. Also the set-aside recovery copies of earlier
  /// unreadable state files, which may hold old why notes. Modules, levels, shields, streaks and the account stay;
  /// nothing is sent to the server.
  /// T7 "Erase notes and photos on this phone" and "Delete account" both call it.
  ///
  /// Returns false, and changes nothing, when the stored state cannot be written (unreadable while the phone is
  /// locked, or damaged with no copy kept): clearing memory then would only look erased, while the file on disk still
  /// held the why text, reasons and answers and brought them back on the next launch. The caller shows an error and
  /// lets the user try again.
  @discardableResult
  func erasePrivateJournal() -> Bool {
    // The stored state is read first if it was not (it may hold the journal), so the erase is really saved.
    if isStoredStateUnreadable || isStoredStateDamaged { loadStoredState() }
    guard !isStoredStateUnreadable, !isStoredStateDamaged else { return false }
    // First: an import still preparing an item sees it and throws the item away instead of adding it afterwards.
    privateJournalGeneration += 1
    // A failure banner from before ("You can add 6 here…", "still in iCloud") would sit on the now empty X4. A
    // running import is not touched (it already sees the new generation).
    whyMediaImporter.dismissFailure()
    whyNote = ""
    moduleWhy = [:]
    whyMedia = []
    // A failure leaves orphan files only (no reference points to them); the next launch sweep removes them.
    try? env.media.removeAll()
    commitReasons = []
    commitReasonDrafts = [:]
    urgeRecords = []
    urgeOutcomePendingSince = nil
    // SQ-6: my weekly answer goes; that the week is answered stays, so its card and reminder do not come back.
    squadLocal.eraseAnswer()
    env.storage.removeSetAsideCopies()
    persist()
    return true
  }

  // MARK: Notifications (ON-7)

  func readNotificationPermissionOnce() async {
    guard !isNotificationPermissionRead else { return }
    notificationPermission = await env.notifications.status()
  }

  func refreshNotifications() async {
    notificationPermission = await env.notifications.status()
    await syncSquadReminder()
  }

  func requestNotifications() async {
    notificationPermission = await env.notifications.request()
    await syncSquadReminder()
    await syncPushRegistration()
  }

  /// Shows an O7 pre-prompt once per trigger, only while permission is undetermined.
  func offerPrePrompt(_ trigger: PrePromptTrigger) {
    guard notificationPermission == .notDetermined, !shownPrePrompts.contains(trigger.shownKey)
    else {
      return
    }
    shownPrePrompts.insert(trigger.shownKey)
    prePrompt = trigger
    persist()
  }

  /// A sheet that can trigger a pre-prompt is being presented: triggers are queued until it has closed.
  func holdPrePrompts() { isSheetHoldingPrePrompts = true }

  /// For triggers that fire inside a sheet (P3, P4). While the sheet is up the trigger is only remembered
  /// (nothing is recorded as shown until it is really offered). When the sheet has already closed (the call
  /// that triggers it came back late), nobody would present a queued trigger, so it is offered at once.
  func queuePrePrompt(_ trigger: PrePromptTrigger) {
    guard isSheetHoldingPrePrompts else {
      offerPrePrompt(trigger)
      return
    }
    guard notificationPermission == .notDetermined, !shownPrePrompts.contains(trigger.shownKey)
    else {
      return
    }
    queuedPrePrompt = trigger
  }

  /// Called once the sheet that queued the pre-prompt has finished closing.
  func presentQueuedPrePrompt() {
    isSheetHoldingPrePrompts = false
    if let trigger = queuedPrePrompt {
      queuedPrePrompt = nil
      offerPrePrompt(trigger)
    }
    offerPartnerConsent()
  }

  // MARK: Settings (T4)

  func setOverallStateOnly(_ value: Bool) {
    settings.overallStateOnly = value
    persist()
  }

  /// PR-5: device copy (local notifications, T4) right away, plus the server copy the partner's pushes are built
  /// from. Returns the upload task (tests await it).
  @discardableResult
  func setDiscreetNotifications(_ value: Bool) -> Task<Void, Never> {
    settings.discreetNotifications = value
    persist()
    notificationPrivacySynced = false
    return Task {
      // SQ-6: a reminder already scheduled carries the old wording.
      await syncSquadReminder()
      await syncNotificationPrivacy()
    }
  }

  /// PR-5: writes the discreet flag to the server while signed in. Retried on the next refresh if it failed, and
  /// resent once per launch (a reinstall or a second device must never leave the server on the old value).
  private func syncNotificationPrivacy() async {
    guard account != nil, !notificationPrivacySynced else { return }
    do {
      try await env.partner.setNotificationPrivacy(discreet: settings.discreetNotifications)
      notificationPrivacySynced = true
    } catch {
      notificationPrivacySynced = false
    }
  }

}

// MARK: - Get help (SO-1 … SO-5), partner cache, shield hand-offs, outbound, persistence

extension AppModel {
  // MARK: Get help (SO-1 … SO-5)

  /// X1 · Get help from M1, M2, M7, T1 or a block screen: the one root cover (`helpPresentation`, Step 1). A fresh
  /// context each time, so a second tap presents again. The origin stays on the phone (D7).
  func openHelp(_ origin: HelpOrigin) {
    presentHelp(HelpContext(origin: origin))
  }

  func requestGateAsk(_ slot: ModuleSlot) {
    gateAskRequest = slot
    closeHelp()
  }

  /// True once for the M7 of `slot` after X1 asked for it.
  func takeGateAsk(_ slot: ModuleSlot) -> Bool {
    guard gateAskRequest == slot else { return false }
    gateAskRequest = nil
    return true
  }

  /// Closes the help cover (X1 · Get help). A Commit wait started from X1 stops counting when Get
  /// help closes (LV-4): it resumes from X1 / S6 next time (within 10 min it continues, after that it restarts).
  func closeHelp() {
    if case .shield(let handoff) = helpPresentation?.origin, let slot = handoff.slot {
      pauseCommitWait(slot)
    }
    helpPresentation = nil
  }

  /// A guide started recently enough to resume (within the timer plus `urgeTimerResumeGraceSeconds`).
  var hasFreshUrgeTimer: Bool {
    guard let start = sosTimerStart else { return false }
    return now.timeIntervalSince(start)
      < Double(Self.urgeTimerSeconds + Self.urgeTimerResumeGraceSeconds)
  }

  func startUrgeTimer() {
    // A new guide while the last one is still unanswered: that one counts as a skipped session (ST-3).
    settlePendingUrgeOutcome()
    if sosTimerStart == nil || !hasFreshUrgeTimer { sosTimerStart = now }
    sosTimerResumed = false
    persist()
  }

  func urgeSecondsRemaining(at date: Date) -> Int {
    guard let start = sosTimerStart else { return Self.urgeTimerSeconds }
    return max(0, Self.urgeTimerSeconds - Int(date.timeIntervalSince(start)))
  }

  func endUrgeTimer() {
    sosTimerStart = nil
    sosTimerResumed = false
    persist()
  }

  /// X2 → X3-Ask: the timer ends and the session waits for its answer, persisted (see `urgeOutcomePendingSince`).
  func awaitUrgeOutcome() {
    sosTimerStart = nil
    sosTimerResumed = false
    urgeOutcomePendingSince = now
    persist()
  }

  /// An unanswered X3-Ask recent enough to ask again after a relaunch (same grace as `hasFreshUrgeTimer`).
  var hasFreshUrgeOutcomePending: Bool {
    guard let since = urgeOutcomePendingSince else { return false }
    return now.timeIntervalSince(since) < Double(Self.urgeTimerResumeGraceSeconds)
  }

  /// A pending X3-Ask that is too old to ask any more is kept as a skipped session (ST-3; not in "N of M").
  func settleStaleUrgeOutcome() {
    guard urgeOutcomePendingSince != nil, !hasFreshUrgeOutcomePending else { return }
    settlePendingUrgeOutcome()
  }

  /// Any pending X3-Ask becomes a skipped session (a new guide starts before the last one was answered).
  func settlePendingUrgeOutcome() {
    guard let since = urgeOutcomePendingSince else { return }
    urgeRecords.append(UrgeRecord(endedAt: since))
    urgeOutcomePendingSince = nil
    persist()
  }

  /// X3: the outcome and feeling stay on the device (private journal PR-4; never sent, PR-2 / D7). A nil outcome
  /// means X3 was skipped: the session still counts (ST-3), but not towards "N of M". The record's time is when
  /// the guide ended (X3-Ask), not when it was answered.
  func saveUrge(outcome: UrgeOutcome?, feeling: UrgeFeeling?) {
    urgeRecords.append(
      UrgeRecord(endedAt: urgeOutcomePendingSince ?? now, outcome: outcome, feeling: feeling))
    urgeOutcomePendingSince = nil
    sosTimerStart = nil
    persist()
  }

  /// X5: sender and time only.
  func pingPartner() async -> PingResult {
    do {
      try await env.partner.sendSOSPing()
      return .sent
    } catch {
      switch error {
      case .offline: return .queued
      case .rateLimited(let retryAt): return .throttled(retryAt: retryAt)
      default: return .failed
      }
    }
  }

  // MARK: Partner cache (P1)

  func refreshPartner() async {
    let wasPaired = hasPartner
    account = await env.partner.currentAccount()
    guard account != nil else {
      myPartner = .none
      friends = []
      notices.forget()
      isPartnerStateKnown = true
      forgetPublishedSharedState()
      clearRequestLists()
      applySquadMembership(false)
      await syncSquadReminder()
      return
    }
    do {
      myPartner = try await env.partner.myPartner()
      friends = try await env.partner.friends()
      partnerSyncError = nil
      isPartnerStateKnown = true
    } catch {
      partnerSyncError = error
      isPartnerStateKnown = false
    }
    if isPartnerStateKnown, !hasPartner { forgetPublishedSharedState() }
    // PA-8: before anything is uploaded. An answer that could not be stored earlier is tried again here.
    bindPartnerConsent()
    if isPartnerStateKnown, hasPartner {
      try? await storePartnerView()
      await checkPartnerSharing()
      await sendHeldTamperEvents()
    }
    await loadPartnerNotices()
    // Squads K4: whether I am in a squad (push token for a squad-only user; SQ-16 once per launch).
    await refreshSquadMembership()
    await syncPushRegistration()
    // PA-4 (build 8): right after pairing (my invite was accepted, or a partner-back request), the partner's P5 gets
    // the module states at once instead of at the next change.
    // R2-2: the streak counts go at the same moment.
    if !wasPaired, hasPartner { await publishSharedState() }
  }

  func setAccount(_ value: Account?) { account = value }
  /// Squads K4: the membership flag (rules in `AppModel+Squad.swift`).
  func setSquadMembership(_ value: Bool?) { isInSquad = value }
  func setSquadRemovalNotice(_ value: Bool) { showsSquadRemovalNotice = value }
  func setSquadSharesStreak(_ value: Bool?) { squadSharesStreak = value }
  func setSquadSummary(_ value: SquadSummary?) { squadSummary = value }
  func setSquadEntryRequest(_ value: SquadEntryRequest?) { squadEntryRequest = value }
  /// Changes the stored squad state and saves it when something really changed.
  func updateSquadLocal(_ change: (inout SquadLocalState) -> Void) {
    var updated = squadLocal
    change(&updated)
    guard updated != squadLocal else { return }
    squadLocal = updated
    persist()
  }

  /// PA-8: changes the stored consent and saves it at once (before any call that depends on it). Nothing while the
  /// stored state could not be read: the real answer is not known then.
  func updatePartnerConsent(_ change: (inout PartnerKindConsent) -> Void) {
    guard !isStoredStateUnreadable else { return }
    var updated = partnerConsent
    change(&updated)
    guard updated != partnerConsent else { return }
    partnerConsent = updated
    persist()
  }

  /// ON-5 / P2: an account now exists. The PR-5 flag is written before the first pairing, so the partner's very
  /// first push already follows the user's choice.
  func accountCreated(_ value: Account) async {
    account = value
    partnerConsentSignedIn()
    notificationPrivacySynced = false
    await syncNotificationPrivacy()
  }
  func setMyPartner(_ value: MyPartnerState) {
    myPartner = value
    schedulePushRegistrationSync()
  }
  func addFriend(_ friend: FriendSummary) {
    friends.removeAll { $0.id == friend.id }
    friends.append(friend)
    schedulePushRegistrationSync()
  }

  /// PA-5 / LV-12: the enabled Lockdown modules that have no active lock period. Once the user has no partner
  /// they keep blocking and need a lock period or a lower level at their next edit.
  var lockdownSlotsLeftByUnpair: [ModuleSlot] {
    ChangePolicy.lockdownSlotsLeftByUnpair(modules: moduleList, now: now)
  }

  /// LV-11 / LV-12: the pending 24 h changes that cannot apply once there is no partner (they would leave an
  /// enabled Lockdown module without a lock period). Unpairing cancels them.
  var pendingSlotsCancelledByUnpair: [ModuleSlot] {
    pending.bySlot.values.filter { change in
      guard
        let module = moduleHolding(change.slot, removedFrom: change.base, to: change.proposed)
      else { return false }
      do throws(RuleError) {
        try change.validateForApply(
          current: module, hasPartner: false, now: max(now, change.appliesAt))
        return false
      } catch {
        return error == .lockdownWithoutPartnerNeedsLockPeriod
      }
    }
    .map(\.slot).sorted()
  }

  /// PA-5 (owner decision 2026-12-04): unpairing is never gated, at any level, and takes effect at once. The
  /// backend tells the other person with a tamper-style alert (name and time only). Modules are not touched.
  ///
  /// What goes with the partner: open "Ask partner" requests (the backend cancels them, PA-5) and the pending
  /// 24 h changes that are not valid without a partner (LV-11: they would be dropped at maturity anyway; here
  /// they stop counting down at once, and P8 says so). Nothing is weakened by either.
  func unpair() async throws(PartnerError) {
    let cancelled = pendingSlotsCancelledByUnpair
    try await env.partner.unpair()
    myPartner = .none
    forgetPartnerConsent()
    forgetPublishedSharedState()
    await stopCheckIns()
    weakeningRequests = [:]
    cancelPendingUnlockRequests()
    for slot in cancelled { try? pending.cancel(slot) }
    // A mutual pairing is no longer mutual in the other direction.
    if let list = try? await env.partner.friends() { friends = list }
    persist()
    // §8.3: no partner, no invite and nobody I support → this install's token row goes.
    await syncPushRegistration()
  }

  /// PA-5 from the supporting side (P5): I stop being this friend's partner. Never gated; the friend is told. My own
  /// partner, if any, stays. The friend leaves my lists even when the re-read afterwards fails.
  func stopSupporting(_ friend: FriendSummary) async throws(PartnerError) {
    try await env.partner.stopSupporting(friend: friend.id)
    friends.removeAll { $0.id == friend.id }
    await refreshPartner()
    await refreshRequests()
  }

  func signOutAndForget() async {
    // §8.3: the token row is deleted while the session still exists (afterwards RLS would refuse it).
    await unregisterPushToken()
    await env.partner.signOut()
    account = nil
    myPartner = .none
    forgetPartnerConsent()
    forgetPublishedSharedState()
    clearRequestLists()
    // Squads K4: the next account starts with no membership and publishes its own stats (SQ-16).
    applySquadMembership(false)
    setSquadRemovalNotice(false)
    setSquadEntryRequest(nil)
    await syncSquadReminder()
    await stopCheckIns()
    friends = []
    notices.forget()
    notificationPrivacySynced = false
    if !weakeningRequests.isEmpty {
      weakeningRequests = [:]
      persist()
    }
    cancelPendingUnlockRequests()
  }

  /// "Delete account" (PR-4), device side: the session is forgotten, the private on-device journal is erased from
  /// this phone (decision 6.2: why text, why photos and videos, Commit reasons, urge answers) and the recovery copies
  /// of earlier, undecodable state files (why-notes, custom labels, selections) are removed. Modules, levels and
  /// shields stay (W-Q5).
  ///
  /// Returns false when the journal could not be erased (see `erasePrivateJournal()`); the session is forgotten
  /// anyway and T2 offers to try the erase again.
  @discardableResult
  func forgetAccountAndRecoveryCopies() async -> Bool {
    await signOutAndForget()
    let erased = erasePrivateJournal()
    env.storage.removeSetAsideCopies()
    return erased
  }

  // MARK: Shield hand-offs (G2, flows FL-03 / FL-04 / FL-05)

  /// G2 (Improvement Round 1 Step 1, slice B): takes what the Shield Action extension queued in the App Group and
  /// routes the newest fresh record to X1 · Get help, by its id (never by slot). Records older than 10 min are
  /// ignored (was S5-Stale).
  ///
  /// It reads the App Group queue, never the snapshot, so it works while the device is locked and the snapshot is
  /// unreadable. `launch()` calls it before its first await and `refresh()` before any network call. Until
  /// onboarding is finished (or known to be, once the stored state is read) the newest record is held and
  /// presented as soon as `onboardingComplete` is true, if it is still fresh then.
  func takeShieldHandoffsNow() {
    let fresh = env.handoffs.take().filter(isFresh)
    if let latest = fresh.max(by: { $0.at < $1.at }),
      heldHandoff.map({ $0.at <= latest.at }) ?? true
    {
      heldHandoff = latest
    }
    guard onboardingComplete, let handoff = heldHandoff else { return }
    heldHandoff = nil
    guard isFresh(handoff) else { return }
    presentHelp(HelpContext(origin: .shield(handoff)))
  }

  // MARK: Opens from Get help (S10 / S6; LV-2 … LV-6, G11)

  /// S10 "Open for 10 min" (LV-2, LV-3): counts one Nudge open today and lifts the block through the adapter for
  /// `RuleConstants.nudgeSessionMinutes`, for the hand-off's target (its opaque token; nil = the whole module's
  /// per-slot store). The adapter writes `shield.session.<slot>` and starts the re-shield schedule (G11).
  ///
  /// Nothing is counted when the lift fails. The session's end is kept in the module's runtime
  /// (`sessionUntil`), so Get help shows "open until" (X1-Shield-Open); the token itself never enters the snapshot.
  @discardableResult
  func openNudgeSession(route: ShieldHandoff) async throws(OpenSessionError) -> OpenedSession {
    guard let slot = route.slot, let module = modules[slot], module.level == .nudge else {
      throw .notAvailable
    }
    let openedAt = now
    var trial = runtime(for: slot)
    do {
      try trial.recordNudgeOpen(module: module, now: openedAt)
    } catch {
      if error == .dailyOpenCapReached {
        // The cap flag is part of today's record (ST-2) and of the block screen's subtitle.
        runtimes[slot] = trial
        persist()
        writeShieldSubtitles()
        throw .capReached
      }
      throw .notAvailable
    }
    guard let until = trial.sessionUntil else { throw .notAvailable }
    let request = SessionRequest(slot: slot, target: route.target, until: until, kind: .nudge)
    do {
      try await env.screenTime.openSession(request)
    } catch {
      throw .liftFailed
    }
    // Counted on the current runtime (a refresh may have run during the platform call).
    var current = runtime(for: slot)
    try? current.recordNudgeOpen(module: module, now: openedAt)
    runtimes[slot] = current
    recordLift(route.target, slot: slot, until: current.sessionUntil ?? until)
    persist()
    writeShieldSubtitles()
    return OpenedSession(slot: slot, kind: .nudge, until: current.sessionUntil ?? until)
  }

  /// S6 submit (LV-4, LV-5, LV-6): the wait must be over and the reason at least 15 trimmed characters. Opens for
  /// `min(allowance left, 10 min)`, or the 5-min extension once today's allowance is used (S6-AllowanceUsed), and
  /// counts the open (the next wait grows). The reason goes into the private on-device journal only (PR-2, PR-4):
  /// never into a payload, a backend call or the App Group.
  @discardableResult
  func openCommitSession(
    route: ShieldHandoff, reason: String
  ) async throws(OpenSessionError) -> OpenedSession {
    guard let slot = route.slot, let module = modules[slot], module.level == .commit else {
      throw .notAvailable
    }
    let openedAt = now
    var trial = runtime(for: slot)
    let extensionsBefore = trial.usage.commitExtensions
    do {
      try trial.completeCommitOpen(module: module, reason: reason, now: openedAt)
    } catch {
      throw Self.openError(error)
    }
    guard let until = trial.sessionUntil else { throw .notAvailable }
    let request = SessionRequest(slot: slot, target: route.target, until: until, kind: .commit)
    do {
      try await env.screenTime.openSession(request)
    } catch {
      throw .liftFailed
    }
    var current = runtime(for: slot)
    if (try? current.completeCommitOpen(module: module, reason: reason, now: openedAt)) == nil {
      // The wait changed during the platform call (day rollover): the computed result still holds.
      current = trial
    }
    runtimes[slot] = current
    recordLift(route.target, slot: slot, until: current.sessionUntil ?? until)
    let isExtension = current.usage.commitExtensions > extensionsBefore
    commitReasonDrafts.removeValue(forKey: slot)
    commitReasons.append(
      CommitReasonRecord(
        slot: slot, text: reason.trimmingCharacters(in: .whitespacesAndNewlines), at: openedAt,
        isExtension: isExtension))
    persist()
    writeShieldSubtitles()
    return OpenedSession(
      slot: slot, kind: .commit, until: current.sessionUntil ?? until, isExtension: isExtension)
  }

  /// Whether the hand-off's target is already open: the module has a live open (`sessionUntil`) and that open
  /// lifted this target (or the whole module). False for a second app or site of the same module, which stays
  /// blocked until it is opened too (X1-Shield-OpenToo, `openTargetToo`).
  func isTargetOpen(_ route: ShieldHandoff) -> Bool {
    guard let slot = route.slot, let until = runtime(for: slot).sessionUntil, now < until else {
      return false
    }
    return liftedTargets[slot]?.covers(route.target, until: until) ?? false
  }

  /// X1-Shield-OpenToo (G11, FL-03 step 6): the module already has a live open, but the hand-off's target is a
  /// different app or site, still blocked. Lifts that target too, **until the same time**: no open is counted, no
  /// wait or reason is asked and `sessionUntil` does not change (the open is one per module). The adapter lifts one
  /// more token from the per-slot store, overwrites `shield.session.<slot>` (any target; `endSession` re-applies the
  /// whole selection) and restarts the re-shield monitor with the same `until`.
  @discardableResult
  func openTargetToo(route: ShieldHandoff) async throws(OpenSessionError) -> OpenedSession {
    guard let slot = route.slot, let module = modules[slot],
      module.level == .nudge || module.level == .commit,
      let until = runtime(for: slot).sessionUntil, now < until
    else { throw .notAvailable }
    let kind: SessionKind = module.level == .commit ? .commit : .nudge
    let request = SessionRequest(slot: slot, target: route.target, until: until, kind: kind)
    do {
      try await env.screenTime.openSession(request)
    } catch {
      throw .liftFailed
    }
    recordLift(route.target, slot: slot, until: until)
    return OpenedSession(slot: slot, kind: kind, until: until)
  }

  private func recordLift(_ target: Data?, slot: ModuleSlot, until: Date) {
    var lifted =
      liftedTargets[slot].flatMap { $0.until == until ? $0 : nil } ?? LiftedTargets(until: until)
    lifted.insert(target)
    liftedTargets[slot] = lifted
  }

  private static func openError(_ error: RuleError) -> OpenSessionError {
    switch error {
    case .cooldownNotFinished(let remaining): .waitNotOver(remainingSeconds: remaining)
    case .cooldownNotStarted: .waitNotOver(remainingSeconds: 0)
    case .reasonTooShort: .reasonTooShort
    case .dailyOpenCapReached: .capReached
    default: .notAvailable
    }
  }

  /// S6-Cooling: Ungoon left the front (background), so the wait stops counting (LV-4).
  func pauseCommitWait(_ slot: ModuleSlot) {
    guard var runtime = runtimes[slot], runtime.cooldown?.isRunning == true else { return }
    runtime.leaveCommitCooldown(now: now)
    runtimes[slot] = runtime
    persist()
  }

  /// S6-Cooling: Ungoon is in front again. Back within 10 min the wait continues; after more than 10 min it restarts
  /// at the same step (LV-4). Starts the wait if none runs for today's step.
  func resumeCommitWait(_ slot: ModuleSlot) { startCommitWait(slot) }

  /// Issue 11: `shield.paired` for the Lockdown block screen ("Ask partner to open" vs "Open {app}"). One boolean,
  /// App Group only, never uploaded. While the pairing state is not known (offline launch, unreadable stored state)
  /// the key is removed, so the block screen falls back to "Open {app}". Later changes go through `myPartner`.
  func writeShieldPaired() {
    env.shieldSubtitles.writePaired(isPartnerStateKnown ? hasPartner : nil)
  }

  /// S1 / S3 subtitles: writes `shield.subtitleState.<slot>` for every slot ("No opens left today", "Locked until …",
  /// "Request sent at …" while the module's unlock request waits for an answer, S3-RequestPending). Slots without a
  /// module get `.plain` (the key is removed).
  func writeShieldSubtitles() {
    let now = self.now
    let context = DecisionContext(now: now, calendar: calendar, hasPartner: hasPartner)
    for slot in ModuleSlot.allCases {
      guard let module = modules[slot] else {
        env.shieldSubtitles.write(.plain, for: slot)
        continue
      }
      let waiting = unlockRequests[slot].flatMap { request -> Date? in
        if case .waiting = request.phase(at: now) { return request.sentAt }
        return nil
      }
      env.shieldSubtitles.write(
        ShieldSubtitleState.current(
          module: module, runtime: runtime(for: slot), context: context, requestSentAt: waiting),
        for: slot)
    }
  }

  /// G2: younger than 10 min (a minute of clock skew ahead is tolerated).
  private func isFresh(_ handoff: ShieldHandoff) -> Bool {
    let age = now.timeIntervalSince(handoff.at)
    return age >= -60 && age < ShieldHandoff.staleAfterSeconds
  }

  // MARK: Outbound (D7: typed payloads only)

  /// TA-2: only people with a partner of their own check in; supporters (ON-8) never do. A successful heartbeat
  /// moves the TA-3a reminder to last heartbeat + 30 h; a failed one leaves the earlier reminder in place (it is
  /// still counted from the last heartbeat the server has).
  func sendHeartbeatIfPaired() async {
    guard hasPartner else {
      // Unpaired on the other phone, or signed out: no reminder may stay behind. Not while the partner state
      // could not be loaded (offline launch): the reminder is most useful exactly then.
      if isPartnerStateKnown { await env.reminders.cancel(id: CheckInReminder.id) }
      return
    }
    await sendHeartbeat(heartbeatContext)
    // PA-4 (build 8): the backstop. Publishes when the set differs from what the server last accepted (a lock
    // period that ended, a change whose publish failed, the first heartbeat of this process). R2-2: the streak
    // counts and the other day-close publishers too (once per launch at the latest).
    await publishSharedState()
  }

  /// PA-4 + R2-2: everything the partner (and later the squad) sees, on the shared triggers: every change, right
  /// after pairing, the heartbeat (at least once per launch). Each part sends only what changed.
  func publishSharedState() async {
    await publishModuleStatesIfNeeded()
    await publishOnDayClose()
  }

  /// R2-2: the day-close hook. Runs every registered publisher in order (streak counts; squad stats later). Called
  /// when a day closed (`refresh`) and from `publishSharedState()`.
  func publishOnDayClose() async {
    for publisher in dayClosePublishers { await publisher.publish() }
  }

  /// R2-2: adds a publisher to the day-close hook (one per name; a second registration replaces the first).
  func registerDayClosePublisher(_ publisher: DayClosePublisher) {
    dayClosePublishers.removeAll { $0.name == publisher.name }
    dayClosePublishers.append(publisher)
  }

  /// Unpaired, signed out or no account: the next eligible chance publishes everything again.
  func forgetPublishedSharedState() {
    publishedModuleStates = nil
    streakCountPublisher.forget()
  }

  /// R2-2 / ST-3 (ST-4): per module kind + slot, current and best streak and the last closed day; nothing about
  /// opens, reasons, targets or minutes (D7). Only while I have a partner of my own (the server refuses it
  /// otherwise). The whole set goes, so a deleted module's counts disappear.
  func publishStreakCountsIfNeeded() async {
    guard hasPartner, streakCountPublisher.published != streakCountSnapshot,
      await canSendKinds(moduleKinds)
    else { return }
    await streakCountPublisher.publishIfNeeded(
      // PA-8: checked again before every pass (a module of a new kind may have been added meanwhile).
      eligible: { hasPartner && areKindsCleared(moduleKinds) }, current: { streakCountSnapshot },
      send: { try await env.partner.publishStreakCounts($0) })
  }

  /// R2-2: the snapshot `publishStreakCountsIfNeeded` sends, from the same calculator as the on-phone streaks (ST-1).
  var streakCountSnapshot: StreakCountSnapshot {
    StreakCountSnapshot(
      moduleList.map { module in
        StreakCountSnapshot.Entry(
          slot: module.id, summary: streak(for: module.id),
          day: StreakCountSnapshot.asOfDay(
            closed: streakDays[module.id] ?? [], openDay: runtime(for: module.id).usage.day,
            calendar: calendar))
      })
  }

  /// PA-4 / ST-4 (build 8): the partner's P5 reads `module_states`, which only this call writes (build 7 never
  /// wrote it, so the partner page was empty). The whole set goes (`publish_module_states` replaces it, so a
  /// deleted module disappears), built from typed payloads only: kind + slot, on/off, level, active lock end (D7).
  /// Only while I have a partner of my own. Nothing is sent when the set equals what the server last accepted.
  func publishModuleStatesIfNeeded() async {
    guard hasPartner else { return }
    guard !isPublishingModuleStates else {
      moduleStatesChangedWhilePublishing = true
      return
    }
    isPublishingModuleStates = true
    defer { isPublishingModuleStates = false }
    repeat {
      moduleStatesChangedWhilePublishing = false
      guard ModuleStatePayload.list(from: moduleList, now: now) != publishedModuleStates else {
        continue
      }
      // PA-8: a kind I did not agree to goes out only once the server hides it; until then nothing is sent.
      guard await canSendKinds(moduleKinds) else { return }
      guard areKindsCleared(moduleKinds) else {
        moduleStatesChangedWhilePublishing = true  // a new kind was added while the server answered
        continue
      }
      let list = ModuleStatePayload.list(from: moduleList, now: now)
      do {
        try await env.partner.publishModuleStates(list)
        publishedModuleStates = list
      } catch {
        // Kept for the next change, foreground or heartbeat (never dropped).
        return
      }
    } while moduleStatesChangedWhilePublishing && hasPartner
  }

  /// TA-3b: what a heartbeat needs, from the live state (see `HeartbeatContext`).
  var heartbeatContext: HeartbeatContext {
    HeartbeatContext(
      deviceID: deviceID, hasPartner: hasPartner, enabled: .enabled(in: moduleList),
      shieldCounts: lastCheck.map { StoredShieldCounts($0.after) } ?? storedShieldCounts,
      isPartnerViewUnsaved: hasPartner
        && partnerConsent.view(for: moduleKinds) != partnerConsent.storedView ? true : nil)
  }

  /// Sends one heartbeat built from `context` (paired is checked by the caller) and moves the TA-3a reminder.
  private func sendHeartbeat(_ context: HeartbeatContext) async {
    // PA-8: left out while my partner might read it without my consent; the next heartbeat carries it then.
    var safariState = safariBlocker.heartbeatState
    if safariState != nil, !(await canTellSafariState()) { safariState = nil }
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1"
    guard
      let payload = try? HeartbeatPayload.make(
        deviceID: context.deviceID, enabled: context.enabled, authorization: authorization,
        selfCheck: context.shieldCounts?.report, appVersion: version, now: now,
        // Step 7 (plan 09 §8): one state word from the last read, never a site, list or category (D7).
        webBlockerState: safariState)
    else { return }
    do {
      try await env.partner.sendHeartbeat(payload)
    } catch {
      return
    }
    // TA-3a + decision 3a: with no module on, the watchdog never alerts the partner, so a reminder would be a
    // false nag. Only then is it cancelled instead of moved.
    guard context.hasEnabledModule else {
      await env.reminders.cancel(id: CheckInReminder.id)
      return
    }
    await scheduleCheckInReminder(delay: CheckInReminder.delay)
  }

  /// TA-3a: one pending reminder, replaced (never added) after each successful heartbeat. Only while paired and
  /// with notifications allowed; otherwise a leftover one is removed.
  private func scheduleCheckInReminder(delay: TimeInterval) async {
    guard let partner = partnerName, notificationPermission == .allowed else {
      await env.reminders.cancel(id: CheckInReminder.id)
      return
    }
    await env.reminders.replace(CheckInReminder.request(partner: partner, delay: delay))
  }

  /// TA-3b: asks iOS for the next background check-in, no earlier than now + 8 h (wall clock: that is what
  /// BGTaskScheduler compares against). Supporters and unpaired users ask for none.
  private func scheduleBackgroundCheckIn() {
    if hasPartner {
      env.backgroundRefresh.submit(
        identifier: BackgroundCheckIn.taskIdentifier,
        earliestBegin: env.clock.now.addingTimeInterval(BackgroundCheckIn.earliestDelay))
    } else if isPartnerStateKnown {
      env.backgroundRefresh.cancel(identifier: BackgroundCheckIn.taskIdentifier)
    }
  }

  /// PA-5 / sign-out: no partner means no reminder and no background check-in.
  private func stopCheckIns() async {
    await env.reminders.cancel(id: CheckInReminder.id)
    env.backgroundRefresh.cancel(identifier: BackgroundCheckIn.taskIdentifier)
    writeHeartbeatContext(partnerKnown: true)
  }

  /// Tamper events go out only while paired (TA-6). Offline queueing (NFR-4) is a TODO for the Supabase client.
  func report(_ event: TamperEventPayload) async {
    guard hasPartner else { return }
    // PA-8: an event that names a module waits for the server to hide a kind I did not agree to. It is kept and sent
    // after the next stored view. Protection off and the like name none and always go.
    if let module = event.module, !(await canSendKinds([module.kind])) {
      heldTamperEvents = Array((heldTamperEvents + [event]).suffix(Self.heldTamperEventLimit))
      persist()
      return
    }
    // The Safari list hints at the kind. Not kept: the next heartbeat carries "off" and opens the same alert.
    if event.kind == .webBlockerOff, !(await canTellSafariState()) { return }
    try? await env.partner.reportTamper(event)
  }

  static let heldTamperEventLimit = 50

  /// PA-8: the alerts that waited for the server, oldest first. Offline again: the rest keeps waiting.
  func sendHeldTamperEvents() async {
    while hasPartner, let event = heldTamperEvents.first {
      if let module = event.module, !(await canSendKinds([module.kind])) { return }
      // Two callers at once: only the one that still finds it sends it.
      guard heldTamperEvents.first == event else { continue }
      heldTamperEvents.removeFirst()
      persist()
      do throws(PartnerError) {
        try await env.partner.reportTamper(event)
      } catch {
        guard error == .offline, hasPartner else { continue }
        heldTamperEvents.insert(event, at: 0)
        persist()
        return
      }
    }
  }

  /// The pairing they were for is over.
  func dropHeldTamperEvents() {
    guard !heldTamperEvents.isEmpty else { return }
    heldTamperEvents = []
    persist()
  }

  // MARK: Persistence

  private func restore(_ snapshot: DeviceSnapshot) {
    modules = Dictionary(uniqueKeysWithValues: snapshot.modules.map { ($0.id, $0) })
    runtimes = snapshot.runtimes
    pending = snapshot.pending
    weakeningRequests = snapshot.weakeningRequests ?? [:]
    streakDays = snapshot.streakDays
    streakBaselines = snapshot.streakBaselines ?? [:]
    partnerConsent = snapshot.partnerConsent ?? PartnerKindConsent()
    heldTamperEvents = snapshot.heldTamperEvents ?? []
    onboardingComplete =
      snapshot.onboardingComplete || Self.leftBuild1OnboardingMidway(snapshot)
    everApprovedScreenTime = snapshot.everApproved
    firstRunIntent = snapshot.firstRunIntent ?? .unknown
    whyNote = snapshot.whyNote
    moduleWhy = snapshot.moduleWhy
    timeReference = snapshot.timeReference
    deviceID = snapshot.deviceID ?? deviceID
    urgeRecords = snapshot.urgeRecords
    urgeOutcomePendingSince = snapshot.urgeOutcomePendingSince
    unlockHistory = snapshot.unlockHistory
    unlockRequests = (snapshot.unlockRequests ?? [:]).filter { modules[$0.key] != nil }
    commitReasons = snapshot.commitReasons ?? []
    commitReasonDrafts = snapshot.commitReasonDrafts ?? [:]
    whyMedia = snapshot.whyMedia ?? []
    shownPrePrompts = Set(snapshot.shownPrePrompts.compactMap(PrePromptTrigger.init(rawValue:)))
    settings = snapshot.settings
    repairNotice = snapshot.repairNotice
    repairsThisMonth = snapshot.repairsThisMonth
    revokedAt = snapshot.revokedAt
    // PF-06 (issue 10): until the first settled check of this launch, a phone whose access was approved and is not
    // known to be off counts as approved (the last settled answer), so Home does not show M1-NoAccess while the
    // status settles. Every restore is followed by a check (`refresh`, `backgroundCheckIn`).
    if expectsScreenTimeAccess { authorization = .approved }
    storedShieldCounts = snapshot.lastShieldCounts
    awaitingAccess = (snapshot.awaitingAccessSlots ?? []).filter { modules[$0] != nil }
    tokenRepickSlots = (snapshot.tokenRepickSlots ?? []).filter { modules[$0] != nil }
    tokenExpiryLog = snapshot.tokenExpiryLog ?? TokenExpiryLog()
    tokenRepickProposalSlots = (snapshot.tokenRepickProposalSlots ?? []).filter {
      modules[$0] != nil
    }
    lastDailyTokenRefresh = snapshot.lastDailyTokenRefresh
    squadLocal = snapshot.squad ?? SquadLocalState()
    // Step 7: a snapshot from before the ordered list (nil) is migrated here: every own site a module holds gets
    // its entry, so nobody loses a site.
    ownSites = snapshot.ownSites ?? OwnSiteList()
    updateOwnSites()
  }

  /// FL-01 step 3: a build-1 install closed somewhere in the old O2–O6 funnel stored `onboardingComplete = false`
  /// next to the progress it had made (approval, modules, a why note). Those steps no longer exist, so such a user
  /// lands on Home (M1-NeedsAccess, M1-Protected, …) with `firstRunIntent` `.unknown`. A Round 1 install cannot
  /// have any of these before its intro is finished (no Screen Time prompt and no modules on the first run).
  static func leftBuild1OnboardingMidway(_ snapshot: DeviceSnapshot) -> Bool {
    !snapshot.onboardingComplete
      && (snapshot.everApproved || !snapshot.modules.isEmpty || !snapshot.whyNote.isEmpty
        || !snapshot.moduleWhy.isEmpty)
  }

  var snapshot: DeviceSnapshot {
    DeviceSnapshot(
      modules: moduleList, runtimes: runtimes, pending: pending, streakDays: streakDays,
      onboardingComplete: onboardingComplete, everApproved: everApprovedScreenTime,
      firstRunIntent: firstRunIntent == .unknown ? nil : firstRunIntent, whyNote: whyNote,
      moduleWhy: moduleWhy, timeReference: timeReference, deviceID: deviceID,
      urgeRecords: urgeRecords,
      unlockHistory: unlockHistory, shownPrePrompts: Set(shownPrePrompts.map(\.rawValue)),
      settings: settings,
      repairNotice: repairNotice,
      repairsThisMonth: repairsThisMonth,
      revokedAt: revokedAt,
      weakeningRequests: weakeningRequests.isEmpty ? nil : weakeningRequests,
      commitReasons: commitReasons.isEmpty ? nil : commitReasons,
      commitReasonDrafts: commitReasonDrafts.isEmpty ? nil : commitReasonDrafts,
      whyMedia: whyMedia.isEmpty ? nil : whyMedia,
      lastShieldCounts: storedShieldCounts,
      awaitingAccessSlots: awaitingAccess.isEmpty ? nil : awaitingAccess,
      urgeOutcomePendingSince: urgeOutcomePendingSince,
      tokenRepickSlots: tokenRepickSlots.isEmpty ? nil : tokenRepickSlots,
      tokenExpiryLog: tokenExpiryLog.isEmpty ? nil : tokenExpiryLog,
      tokenRepickProposalSlots: tokenRepickProposalSlots.isEmpty ? nil : tokenRepickProposalSlots,
      lastDailyTokenRefresh: lastDailyTokenRefresh,
      ownSites: ownSites.isEmpty ? nil : ownSites,
      unlockRequests: unlockRequests.isEmpty ? nil : unlockRequests,
      squad: squadLocal == SquadLocalState() ? nil : squadLocal,
      streakBaselines: streakBaselines.isEmpty ? nil : streakBaselines,
      partnerConsent: partnerConsent == PartnerKindConsent() ? nil : partnerConsent,
      heldTamperEvents: heldTamperEvents.isEmpty ? nil : heldTamperEvents)
  }

  /// Reads the stored state. A file that exists but cannot be read is not a fresh install.
  private func loadStoredState() {
    let wasDamaged = isStoredStateDamaged
    isStoredStateDamaged = false
    switch env.storage.load() {
    case .loaded(let snapshot):
      restore(snapshot)
      isStoredStateUnreadable = false
      // Only here: the references in memory are the stored ones (never after `.unreadable`, `.damaged` or
      // `.missing`, where a stored file may still hold references to the media files).
      sweepWhyMedia()
    case .missing:
      isStoredStateUnreadable = false
      // The damaged file has been set aside since the last try: what was done in memory meanwhile is saved.
      if wasDamaged { persist() }
    case .unreadable:
      isStoredStateUnreadable = true
    case .damaged:
      isStoredStateUnreadable = false
      isStoredStateDamaged = true
    }
  }

  /// Never saves over stored state that was not read (or of which no copy could be kept): that would replace
  /// it with an empty one.
  func persist() {
    guard !isStoredStateUnreadable, !isStoredStateDamaged else { return }
    env.storage.save(snapshot)
    writeHeartbeatContext()
  }

  /// TA-3b: keeps the heartbeat context file next to the snapshot in step with it. Same guard as `persist()` (an
  /// unread or damaged state would write a new device ID). While the partner state is not known (offline launch)
  /// the last known "has a partner" is kept, so one offline foreground does not end the locked check-ins.
  private func writeHeartbeatContext(partnerKnown: Bool = false) {
    guard !isStoredStateUnreadable, !isStoredStateDamaged else { return }
    var context = heartbeatContext
    if !(isPartnerStateKnown || partnerKnown), !context.hasPartner {
      let previous = writtenHeartbeatContext ?? env.storage.loadHeartbeatContext()
      context.hasPartner = previous?.deviceID == deviceID && previous?.hasPartner == true
    }
    guard context != writtenHeartbeatContext else { return }
    if env.storage.saveHeartbeatContext(context) { writtenHeartbeatContext = context }
  }
}

// MARK: - Own sites (Step 7, plan 09 §6.4): the one place that edits the ordered list
extension AppModel {
  /// Applies `change` to the ordered own-site list, then brings list and modules in line: entries of deleted modules
  /// go, every Screen Time site has an entry, and a free place among the first 10 is filled with the oldest site not
  /// yet in Screen Time (it is added to its module's `webFilter.customDomains`: a strengthening, never gated).
  /// Nothing is ever taken out of Screen Time here.
  ///
  /// Returns the modules whose Screen Time sites grew; the caller applies shields and saves. Their open weakening
  /// (24 h change or "Ask partner" request) is re-based, so it is not dropped as stale by an edit the user did not
  /// make in that module.
  @discardableResult
  func updateOwnSites(_ change: (inout OwnSiteList) -> Void = { _ in }) -> Set<ModuleSlot> {
    change(&ownSites)
    let held = modules.mapValues(\.webFilter.customDomains)
    ownSites.keep(slots: Set(modules.keys))
    ownSites.adopt(screenTime: held)
    var promoted = Set<ModuleSlot>()
    for (slot, domains) in ownSites.screenTimeShare(current: held) {
      guard var module = modules[slot], module.webFilter.customDomains != domains else { continue }
      let old = module
      module.webFilter.customDomains = domains
      modules[slot] = module
      rebaseOpenWeakeningsAfterPromotion(
        slot, promoted: domains.subtracting(old.webFilter.customDomains), oldBase: old,
        newBase: module)
      promoted.insert(slot)
    }
    return promoted
  }

  /// B1 / MO-7: the module's targets were just refreshed (`oldBase` → `newBase`). Its open weakening was computed
  /// against `oldBase`; without this it would no longer match the module and be dropped as stale (LV-11). The pending
  /// change keeps its request time; an "Ask partner" request keeps its id (the backend only knows the slot and the
  /// two levels, PR-1). A proposal that kept the old selection gets the refreshed one; a proposal with its own
  /// selection is kept, and applying it later marks the module "Needs re-picking" (`tokenRepickProposalSlots`).
  ///
  /// Step 7: a weakening that removes a Safari-only own site was computed against the module "holding" that site
  /// (`SafariOnlySiteRemoval`), so both bases are compared and stored holding it.
  private func rebaseOpenWeakenings(_ slot: ModuleSlot, oldBase: Module, newBase: Module) {
    var ownSelection = false
    if let change = pending.bySlot[slot] {
      let held = safariOnlySites(removedFrom: change.base, to: change.proposed)
      let outcome = pending.rebaseAfterTokenRefresh(
        slot, oldBase: SafariOnlySiteRemoval.holding(oldBase, sites: held),
        newBase: SafariOnlySiteRemoval.holding(newBase, sites: held))
      ownSelection = ownSelection || outcome?.proposalHasOwnSelection == true
    }
    if var open = weakeningRequests[slot] {
      let held = safariOnlySites(removedFrom: open.base, to: open.proposed)
      if open.base == SafariOnlySiteRemoval.holding(oldBase, sites: held) {
        let outcome = TokenRefreshRebase.rebase(
          proposed: open.proposed, before: oldBase.targets, refreshed: newBase.targets)
        open.base = SafariOnlySiteRemoval.holding(newBase, sites: held)
        open.proposed = outcome.proposed
        weakeningRequests[slot] = open
        ownSelection = ownSelection || (outcome.proposalHasOwnSelection && !open.isDelete)
      }
    }
    if ownSelection { tokenRepickProposalSlots.insert(slot) }
  }

  /// The module's Screen Time sites grew by `promoted` (`oldBase` → the stored module). Its open weakening keeps
  /// its request time and its own edit, and gains the promoted sites, so applying it later does not remove them
  /// (`SafariOnlySiteRemoval.rebasedAfterPromotion`). A weakening that removes a Safari-only own site keeps
  /// removing it, also when that very site was promoted: it is then an ordinary removal from Screen Time.
  private func rebaseOpenWeakeningsAfterPromotion(
    _ slot: ModuleSlot, promoted: Set<String>, oldBase: Module, newBase: Module
  ) {
    // What was in the Safari list only before this promotion.
    let safariOnlyBefore = safariOnlyOwnSites(for: slot).union(promoted)
    func rebased(_ base: Module, _ proposed: Module) -> (base: Module, proposed: Module)? {
      let seen = SafariOnlySiteRemoval.comparable(
        oldBase, base: base, proposed: proposed, safariOnly: safariOnlyBefore)
      guard base == seen else { return nil }
      return SafariOnlySiteRemoval.rebasedAfterPromotion(
        base: base, proposed: proposed, promoted: promoted)
    }
    if let change = pending.bySlot[slot], let next = rebased(change.base, change.proposed) {
      pending.submit(
        PendingChange(base: next.base, proposed: next.proposed, requestedAt: change.requestedAt))
    }
    if var open = weakeningRequests[slot], let next = rebased(open.base, open.proposed) {
      open.base = next.base
      open.proposed = next.proposed
      weakeningRequests[slot] = open
    }
  }
}

// MARK: - Requests list (UR-7, P9), partner-back (PA-7) and foreground pushes (UR-3, build 8)

extension AppModel {
  /// The Partner tab badge (UR-7): open items I must answer (incoming unlock, weakening and partner-back
  /// requests). My own waiting requests do not count.
  var requestsToAnswerCount: Int {
    incomingRequests.count + partnerBackRequests.filter { $0.direction == .incoming }.count
  }

  /// P9 "Mine": my own unlock requests that wait for an answer or an approval still to use, newest first.
  var myOpenUnlockRequests: [OutgoingUnlockRequest] {
    unlockRequests.values.filter { request in
      switch request.phase(at: now) {
      case .waiting, .approved: true
      default: false
      }
    }
    .sorted { $0.sentAt > $1.sentAt }
  }

  /// P9 "Mine": my own "Ask partner" weakening requests still waiting, newest first.
  var myOpenWeakeningRequests: [OpenWeakeningRequest] {
    weakeningRequests.values.filter { $0.state == .pending }.sorted { $0.sentAt > $1.sentAt }
  }

  /// P1-AskedBack: my open partner-back request (at most one: I support at most one person without a partner of
  /// my own asking back at a time, the server keeps one per pair).
  var outgoingPartnerBack: PartnerBackRequest? {
    partnerBackRequests.first { $0.direction == .outgoing }
  }

  /// P1 "Requests (n)": everything open, to answer and mine.
  var openRequestsCount: Int {
    requestsToAnswerCount + myOpenUnlockRequests.count + myOpenWeakeningRequests.count
      + (outgoingPartnerBack == nil ? 0 : 1)
  }

  /// P1 shows the Requests row whenever a request can exist: I have a partner or I support someone.
  var showsRequestsEntry: Bool { isSignedIn && (hasPartner || !friends.isEmpty) }

  /// PA-7: B (me) may ask the friend to be my partner too when we are not mutual, I have no partner of my own and
  /// no request of mine is open (`partner_overview.mutual == false` and no outgoing `pending_partner_back` row).
  func offersPartnerBack(to friend: FriendSummary) -> Bool {
    isPartnerStateKnown && !friend.isMutual && myPartner == .none && outgoingPartnerBack == nil
  }

  /// Re-reads P9's lists (UR-7). A push about a request, an answer or an expiry calls this at once. A failed read
  /// keeps what was loaded before (P9-Offline).
  func refreshRequests() async {
    guard showsRequestsEntry else {
      clearRequestLists()
      return
    }
    let previousOutgoing = outgoingPartnerBack
    do {
      let back = try await env.partner.pendingPartnerBack()
      let incoming = friends.isEmpty ? [] : try await env.partner.incomingRequests()
      partnerBackRequests = back
      incomingRequests = incoming
      requestsSyncError = nil
    } catch {
      requestsSyncError = error
      return
    }
    noteOutgoingPartnerBackEnded(previousOutgoing)
  }

  func clearRequestLists() {
    incomingRequests = []
    partnerBackRequests = []
    requestsSyncError = nil
  }

  /// P1-AskedBack after the request left the server's list: accepted (the friend is mutual now: nothing to say),
  /// declined, or expired. The server does not say which of the last two, so the expiry time decides.
  private func noteOutgoingPartnerBackEnded(_ previous: PartnerBackRequest?) {
    guard let previous, outgoingPartnerBack == nil,
      let friend = friends.first(where: { $0.displayName == previous.displayName }),
      !friend.isMutual
    else { return }
    partnerBackEnded =
      now >= previous.expiresAt
      ? .expired(name: previous.displayName) : .declined(name: previous.displayName)
  }

  /// P1 / P5 "Ask {name} to be my partner too" (PA-7).
  func askPartnerBack(_ friend: FriendSummary) async throws(PartnerError) {
    let request = try await env.partner.requestPartnerBack(friend: friend.id)
    partnerBackRequests.removeAll { $0.id == request.id || $0.direction == .outgoing }
    partnerBackRequests.insert(request, at: 0)
    partnerBackEnded = nil
  }

  /// P1-AskedBack "Cancel request". Already gone on the server → it is gone here too.
  func cancelPartnerBack() async throws(PartnerError) {
    guard let request = outgoingPartnerBack else { return }
    do {
      try await env.partner.cancelPartnerBack(request.id)
    } catch {
      guard error == .requestClosed || error == .notFound else { throw error }
    }
    partnerBackRequests.removeAll { $0.id == request.id }
  }

  /// P9-PartnerBack Accept / Decline. Accept makes the pairing mutual: the partner state is re-read (P1-Mutual).
  /// A refusal at Accept (the asker got a partner, I support 5) changes nothing and names the asker.
  func answerPartnerBack(_ id: UUID, accept: Bool) async throws(PartnerError) {
    let name = partnerBackRequests.first { $0.id == id }?.displayName ?? ""
    do {
      try await env.partner.respondPartnerBack(id, accept: accept)
    } catch {
      if error == .requestClosed { partnerBackRequests.removeAll { $0.id == id } }
      if case .alreadyPaired(let known) = error, known.isEmpty { throw .alreadyPaired(name: name) }
      throw error
    }
    partnerBackRequests.removeAll { $0.id == id }
    if accept { await refreshPartner() }
  }

  /// UR-3 / UR-7 (build 8): a remote push that arrives while Ungoon is in front. Its content is never trusted
  /// alone: the matching state is re-read from the backend at once, so S9, M7, P1 and P9 change without waiting for
  /// their poll (build 7: S9 changed 10–15 s after the push).
  func handleForegroundPush(_ payload: PushPayload) async {
    guard account != nil else { return }
    switch payload.type {
    case "unlock_approved", "unlock_denied", "unlock_expired":
      if let id = payload.requestID, let known = unlockRequest(id: id) {
        _ = try? await checkUnlockRequest(known.slot)
      } else {
        await refreshUnlockRequests()
      }
    case "weakening_approved", "weakening_denied", "weakening_expired":
      if let id = payload.requestID,
        let slot = weakeningRequests.first(where: { $0.value.id == id })?.key
      {
        _ = try? await checkWeakeningRequest(slot)
      } else {
        await refreshWeakeningRequests()
      }
    case "unlock_requested", "weakening_requested", "partner_back_requested":
      await refreshRequests()
    case "partner_paired", "partner_unpaired":
      await refreshPartner()
      await refreshRequests()
    default:
      return
    }
  }
}

// TestFlight debug rows "Opens left today = 0", "Check-in reminder after 2 min" and "Block-screen style"
// (Improvement Round 1, shared conventions). Compiled only into DEBUG
// builds and the TestFlight configuration (`DEBUG_TESTFLIGHT`), never into an App Store build.
#if DEBUG || DEBUG_TESTFLIGHT
  extension AppModel {
    /// Uses up today's opens of every Nudge module, so X1-Shield-CapReached and S1-CapReached can be checked on a
    /// real phone. Nothing is opened.
    func debugUseAllNudgeOpensToday() {
      for module in moduleList where module.level == .nudge {
        var runtime = runtime(for: module.id)
        runtime.useAllNudgeOpens(module: module)
        runtimes[module.id] = runtime
      }
      persist()
      writeShieldSubtitles()
    }

    /// "Check-in reminder after 2 min" (TA-3a, device check 7): the same reminder, due in 2 min instead of 30 h,
    /// under the same rules (paired, notifications allowed). The next successful heartbeat moves it back to 30 h.
    func debugScheduleCheckInReminderSoon() async {
      await scheduleCheckInReminder(delay: CheckInReminder.debugDelay)
    }

    /// "Block-screen style" Hearth · B · C · Plain (Round 1 Step 5; 06 Wireframes §2.2 "Debug switch"): the App Group
    /// key `debug.shieldStyleVariant` that the ShieldConfiguration extension reads. Changes only the block screens
    /// and `ShieldPreview`, never the app's own screens; nothing is persisted in the device snapshot and nothing is
    /// sent to the backend (D7).
    var debugShieldStyleVariant: ShieldStyleVariant {
      get {
        _ = debugShieldStyleRevision
        return env.shieldSubtitles.debugShieldStyleVariant()
      }
      set {
        env.shieldSubtitles.writeDebugShieldStyleVariant(newValue)
        debugShieldStyleRevision += 1
      }
    }
  }
#endif

// Previews and tests only: seed the live (non-persisted) state synchronously. Lives in this file because the
// setters are `private(set)`. DEBUG-only like PreviewData (every #Preview is wrapped in `#if DEBUG` too).
#if DEBUG
  extension AppModel {
    func debugSeed(
      authorization: ScreenTimeAuthorization? = nil,
      lastCheck: SelfCheckResult? = nil,
      notificationPermission: NotificationPermission? = nil,
      appliedChange: PendingChange? = nil,
      sosTimerStart: Date? = nil,
      sosTimerResumed: Bool = false,
      takeoverPhase: TakeoverPhase? = nil,
      isChecking: Bool = false,
      weakeningRequest: OpenWeakeningRequest? = nil,
      partnerNotices: [PartnerNotice]? = nil,
      tokenRepickSlots: Set<ModuleSlot>? = nil,
      tokenExpiryLog: TokenExpiryLog? = nil
    ) {
      if let tokenRepickSlots { self.tokenRepickSlots = tokenRepickSlots }
      if let tokenExpiryLog { self.tokenExpiryLog = tokenExpiryLog }
      if let authorization { self.authorization = authorization }
      if let lastCheck { self.lastCheck = lastCheck }
      if let notificationPermission { self.notificationPermission = notificationPermission }
      if let appliedChange { appliedChanges[appliedChange.slot] = appliedChange }
      if let sosTimerStart { self.sosTimerStart = sosTimerStart }
      self.sosTimerResumed = sosTimerResumed
      if let takeoverPhase { self.takeoverPhase = takeoverPhase }
      self.isChecking = isChecking
      if let weakeningRequest { weakeningRequests[weakeningRequest.slot] = weakeningRequest }
      if let partnerNotices { notices.seed(partnerNotices) }
    }

    /// P9 / P1-AskedBack previews (UR-7, PA-7): the request lists as a refresh would leave them.
    func debugSeedRequests(
      incoming: [PartnerRequest] = [], partnerBack: [PartnerBackRequest] = [],
      error: PartnerError? = nil, ended: PartnerBackEnded? = nil
    ) {
      incomingRequests = incoming
      partnerBackRequests = partnerBack
      requestsSyncError = error
      partnerBackEnded = ended
    }

    /// X1-Shield-Open / X1-Shield-OpenToo previews: a live Nudge open of `slot` that lifted `target` (no adapter call).
    func debugSeedNudgeOpen(_ slot: ModuleSlot, target: Data?) {
      guard let module = modules[slot] else { return }
      var runtime = runtime(for: slot)
      guard (try? runtime.recordNudgeOpen(module: module, now: now)) != nil,
        let until = runtime.sessionUntil
      else { return }
      runtimes[slot] = runtime
      recordLift(target, slot: slot, until: until)
    }
  }
#endif
