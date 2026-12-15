import Foundation
import Observation
import UngoonCore

/// A module slot as a sheet item (ModuleSlot itself stays free of UI conformances).
nonisolated struct SlotItem: Identifiable, Hashable, Sendable {
  let slot: ModuleSlot
  var id: ModuleSlot { slot }
}

/// One row on M1 (ModuleRow): everything is precomputed so the view only lays it out.
struct ModuleRowModel: Identifiable, Equatable {
  let id: ModuleSlot
  let name: String
  let kind: ModuleKind
  let level: Level
  let isEnabled: Bool
  let streakDays: Int
  let status: ProtectionStatus
  let detail: String?
  /// Level glyph and lock line (feedback #9): one glyph, a calendar line for an active lock period.
  let badge: ModuleBadgeContent

  /// VoiceOver value: the lines under the name, in order ("18 of 30 min left", "Locked until 3 March 2027"); empty
  /// when the row shows neither.
  func spokenValue(_ calendar: Calendar) -> String {
    [detail, badge.lockedUntil.map { ModuleBadgeContent.lockedUntilSpoken($0, calendar) }]
      .compactMap { $0 }
      .joined(separator: ", ")
  }
}

/// M1-UnpairedCard (PA-5): the sentence and, after a "Got it" that did not reach the server, the reason.
struct UnpairedCardModel: Identifiable, Equatable {
  let id: UUID
  let sentence: String
  var errorText: String?
}

/// M1-Supporter: one friend as P5 summarises them (name, state, last check-in, the fixed 36 h alert as information).
struct SupporterFriendRow: Identifiable, Equatable {
  let friend: FriendSummary
  let stateText: String
  let hasAlert: Bool
  let lastCheckInText: String?
  /// TA-3: describes the alert, never the phone's timing (TA-3b). With no module on, no alert is ever sent
  /// (decision 3a), so the line says that instead. nil until the friend's P5 data is loaded.
  let thresholdText: String?
  var id: UUID { friend.id }
}

/// M1 Home.
@Observable
final class HomeStore {
  /// First match wins (05 User Flows §1 M1, 2026-12-05).
  enum Variant: String, CaseIterable {
    /// No modules, supporting nobody: three cards.
    case start = "M1-Start"
    /// No modules, partner for at least one friend.
    case supporter = "M1-Supporter"
    /// A module is saved but Screen Time was never approved (amber).
    case needsAccess = "M1-NeedsAccess"
    case protected = "M1-Protected"
    case repaired = "M1-Repaired"
    case notProtected = "M1-NotProtected"
    case needsRepick = "M1-NeedsRepick"
    /// Access was approved before and is off now (red, T6).
    case noAccess = "M1-NoAccess"
  }

  let app: AppModel
  /// FL-01b: one gate for every Home entry that needs Screen Time.
  let gate: ScreenTimeAccessGate
  /// "+", "Protect your first app", "Set up ›", "Allow…".
  let flow: AddModuleFlowStore
  var repickItem: SlotItem?
  /// FL-09b: the supporter path's sheet ("Supporting a friend? Enter a code"). While it is up, O7 waits.
  var supporterFlow: SupporterOnboardingStore? {
    didSet { if supporterFlow != nil { app.holdPrePrompts() } }
  }
  /// M1-Supporter: an open request opens P6.
  var openRequest: PartnerRequest?
  /// M1-Supporter: P5 data per friend, loaded with Home (fake partner service until Step 2D).
  private(set) var friendOverviews: [UUID: FriendOverview] = [:]

  init(app: AppModel) {
    self.app = app
    let gate = ScreenTimeAccessGate(app: app)
    self.gate = gate
    flow = AddModuleFlowStore(app: app, gate: gate)
  }

  var variant: Variant {
    if app.authorization != .approved {
      if app.everApprovedScreenTime { return .noAccess }
      if !app.modules.isEmpty { return .needsAccess }
    }
    if app.modules.isEmpty { return app.isSupportingSomeone ? .supporter : .start }
    if firstSlot(with: .notProtected) != nil { return .notProtected }
    if firstSlot(with: .needsRepick) != nil { return .needsRepick }
    if app.activeRepairNotice != nil { return .repaired }
    return .protected
  }

  /// "(+)" shows on every variant (FL-01b: it is one of the gate's entries).
  var showsAddButton: Bool { true }

  /// "Get help" shows on every variant (SO-1); on M1-Supporter it is drawn smaller, never hidden.
  var getHelpStyle: GetHelpStyle { variant == .supporter ? .link : .prominent }

  /// O3-Resume on Home (ON-3, FL-01b "access found on foreground"): Screen Time is on now, but a module saved while
  /// access was missing still waits (O3 was closed before access was turned on in Settings). Home offers
  /// "Continue with {Module}" until it is set up. nil while the add-module flow is open.
  var resumeModule: Module? {
    guard app.authorization == .approved, flow.screen == nil else { return nil }
    return flow.waitingModule
  }

  var resumeModuleName: String { resumeModule.map(ModuleText.name) ?? "" }

  /// The "Your why" / partner section: on every variant except the start and supporter cards.
  var showsModules: Bool { variant != .start && variant != .supporter }

  /// The "Your modules" section: only with at least one row (M1-NoAccess can have none: access was approved, then
  /// every module deleted, then access turned off), so its header never labels an empty card.
  var showsModuleList: Bool { showsModules && !rows.isEmpty }

  /// The module the error/warning banner talks about.
  var bannerSlot: ModuleSlot? {
    switch variant {
    case .notProtected: firstSlot(with: .notProtected)
    case .needsRepick: firstSlot(with: .needsRepick)
    case .repaired: app.activeRepairNotice?.slots.first
    default: nil
    }
  }

  var bannerModuleName: String {
    guard let slot = bannerSlot, let module = app.modules[slot] else { return "" }
    return ModuleText.name(module)
  }

  var rows: [ModuleRowModel] {
    app.homeModules.map { module in
      let status = app.protection(for: module)
      return ModuleRowModel(
        id: module.id, name: ModuleText.name(module), kind: module.kind, level: module.level,
        isEnabled: module.isEnabled, streakDays: app.streak(for: module.id).current, status: status,
        detail: detail(for: module, status: status),
        badge: ModuleBadgeContent.make(
          level: module.level, isEnabled: module.isEnabled,
          activeLockEnd: module.hasActiveLockPeriod(at: app.now) ? module.lockPeriod?.end : nil,
          place: .moduleRow, awaitsAccess: status == .needsAccess))
    }
  }

  private func firstSlot(with status: ProtectionStatus) -> ModuleSlot? {
    app.homeModules.first { app.protection(for: $0) == status }?.id
  }

  /// "18 of 30 min left", "4 of 10 opens used". Lockdown has none: its lock period is the row's calendar line
  /// (`badge.lockedUntil`), not a detail text.
  private func detail(for module: Module, status: ProtectionStatus) -> String? {
    guard module.isEnabled, status != .needsAccess else { return nil }
    let runtime = app.runtime(for: module.id)
    switch module.level {
    case .lockdown:
      return nil
    case .commit:
      let left = String(runtime.allowanceRemainingMinutes(module: module))
      let total = String(module.commit.allowanceMinutes)
      return String(localized: "\(left) of \(total) min left")
    case .nudge:
      let used = String(runtime.usage.nudgeOpens)
      let cap = String(module.nudge.openCap)
      return String(localized: "\(used) of \(cap) opens used")
    }
  }

  // MARK: Unpaired card (PA-5, M1-UnpairedCard)

  // MARK: Unlock request banner (S9 "reached as an M1 banner while a request is active"; build 6)

  /// One banner per own unlock request that is waiting, being applied or open now, the newest first. The copy is
  /// S9's header and first timeline line; "Details" opens S9. Finished requests show no banner (S9 is reached from
  /// X1 or a push for those).
  var unlockBanners: [UnlockBanner] {
    _ = clockTicks
    let now = app.now
    return app.unlockRequests.values
      .filter { request in
        switch request.phase(at: now) {
        case .waiting, .approved, .active: true
        default: false
        }
      }
      .sorted { $0.sentAt > $1.sentAt }
      .map { request in
        let status = UnlockStatusStore(app: app, slot: request.slot, followsBackend: false)
        let isOpen: Bool = if case .active = status.phase { true } else { false }
        return UnlockBanner(
          id: request.id, stateID: status.variantID, kind: isOpen ? .success : .info,
          title: status.headline, message: status.detailLines.first)
      }
  }

  /// When a banner changes by the clock alone (expiry, the end of an open, the 10-min apply window).
  var unlockBannersChangeAt: Date? {
    _ = clockTicks
    let now = app.now
    return app.unlockRequests.values.compactMap { request -> Date? in
      switch request.phase(at: now) {
      case .waiting(let expiresAt): expiresAt
      case .approved(_, let applyBy): applyBy
      case .active(let until, _): until
      default: nil
      }
    }.min()
  }

  /// Counts clock-driven redraws (`clockDidPass`); read by the banners.
  private var clockTicks = 0

  /// Called by M1 when the time of `unlockBannersChangeAt` has passed.
  func clockDidPass() { clockTicks += 1 }

  /// "Details" → S9 for that request on Home's stack.
  func openUnlockStatus(_ id: UUID) {
    app.homePath.append(.unlockStatus(requestID: id))
  }

  /// One card at a time, the newest first; nil when signed out or when there is nothing to tell.
  var unpairedCard: UnpairedCardModel? {
    guard let notice = app.unpairedNotice else { return nil }
    let when = Fmt.dayTime(notice.occurredAt, app.calendar)
    return UnpairedCardModel(
      id: notice.id,
      sentence: String(
        localized:
          """
          \(notice.counterpartName) unpaired from you on \(when). You two no longer share levels, requests \
          or alerts.
          """
      ),
      errorText: app.noticeDismissError.map { PartnerErrorText.message($0, calendar: app.calendar) }
    )
  }

  /// Home loaded (FL-09 step 11a "the next time Home loads"). M1-Supporter also loads each friend's P5 summary.
  func load() async {
    await app.loadPartnerNotices()
    if variant == .supporter { await loadFriendOverviews() }
  }

  // MARK: M1-Supporter (ON-8)

  func loadFriendOverviews() async {
    var loaded: [UUID: FriendOverview] = [:]
    for friend in app.friends {
      if let overview = try? await app.env.partner.overview(friend: friend.id) {
        loaded[friend.id] = overview
      }
    }
    friendOverviews = loaded
  }

  var supporterRows: [SupporterFriendRow] {
    app.friends.map { friend in
      let overview = friendOverviews[friend.id]
      let lastCheckIn: String? = overview.map { overview in
        guard let last = overview.lastCheckIn else { return String(localized: "No check-in yet") }
        return String(localized: "Last check-in \(Fmt.relative(last, now: app.now))")
      }
      let thresholdText: String? = overview.map { overview in
        guard overview.hasEnabledModules else {
          return String(localized: "\(friend.displayName) hasn't turned on any modules yet.")
        }
        let hours = String(overview.thresholdHours)
        return String(localized: "You're alerted if there's no check-in for \(hours) h")
      }
      return SupporterFriendRow(
        friend: friend,
        stateText: friend.openAlerts > 0
          ? String(localized: "\(friend.openAlerts) alerts") : String(localized: "ok"),
        hasAlert: friend.openAlerts > 0,
        lastCheckInText: lastCheckIn,
        thresholdText: thresholdText)
    }
  }

  /// Open requests from the friends (P6), oldest first.
  var openRequests: [PartnerRequest] {
    friendOverviews.values.compactMap(\.openRequest).sorted { $0.sentAt < $1.sentAt }
  }

  /// "Request: Gaming 15 min" (same sentences as P5).
  func requestLine(_ request: PartnerRequest) -> String {
    let module = ModuleText.partnerFacingName(request.slot)
    switch request.kind {
    case .unlock(let minutes, _):
      return String(localized: "Request: \(module) \(String(minutes)) min")
    case .weakening:
      return String(localized: "Request: make \(module) less strict")
    }
  }

  /// "Got it".
  func dismissUnpairedCard() async {
    guard let id = unpairedCard?.id else { return }
    await app.dismissPartnerNotice(id)
  }

  // MARK: Partner card

  var partnerLine: String {
    if let name = app.partnerName { return String(localized: "Partner: \(name) · paired") }
    if case .invitePending = app.myPartner { return String(localized: "Partner: invite sent") }
    return String(localized: "Partner: none yet")
  }

  /// Where to add a partner: only while there is none and no invite is out (the line above already says
  /// "invite sent").
  var partnerHint: String? {
    if app.hasPartner { return nil }
    if case .invitePending = app.myPartner { return nil }
    return String(localized: "Add in the Partner tab")
  }

  // MARK: Intents

  func openHelp() { app.openHelp(.home) }

  func dismissRepairBanner() { app.dismissRepairNotice() }

  /// "(+)", "Protect your first app" (M1-Start) and "Set up ›" (M1-Supporter): the add-module flow (FL-01b).
  func addModule() { flow.start() }

  /// M1-NeedsAccess "Allow…": the FL-01b gate again.
  func allowAccess() async { await flow.allowAccess() }

  /// O3-Resume on Home, "Continue with {Module}": access is on, so the gate is invisible and M3 opens at once.
  func resumeWaitingModule() async { await flow.allowAccess() }

  /// M1-Start "Add a partner": P1.
  func addPartner() { app.selectedTab = .partner }

  /// M1 → M10 (R2-5, wireframes M1 "Tapping a streak opens M10"): the row's "Streak history" action.
  func openStreakHistory(_ slot: ModuleSlot) { app.homePath.append(.streakHistory(slot)) }

  /// M1-Start "Supporting a friend? Enter a code" → the supporter path (FL-09b): P4-Entry with Paste, P2 if signed
  /// out, P4-Confirm. Never asks for Screen Time (ON-8).
  func enterCode() { supporterFlow = SupporterOnboardingStore(app: app) }

  /// The supporter sheet has finished closing: O7-Partner queued by P4 is offered now (ON-7), and M1-Supporter
  /// loads its friends' P5 data (Home stayed on screen under the sheet, so its `.task` does not run again).
  func supporterFlowDismissed() {
    guard supporterFlow == nil else { return }
    app.presentQueuedPrePrompt()
    if variant == .supporter { Task { await loadFriendOverviews() } }
  }

  /// After P6 closes: the decided request leaves the list.
  func requestSheetDismissed() { Task { await loadFriendOverviews() } }

  /// A push tap's P6 request (`AppModel.openPush`): Home presents it in its request sheet.
  func takePushedRequest() {
    guard let request = app.pushedRequest else { return }
    app.pushedRequest = nil
    openRequest = request
  }

  /// M1-NoAccess "Turn back on": only shown after a revoke, so it is always T6 (TA-7).
  func turnBackOn() { app.isTakeoverPresented = true }

  func repick() { repickItem = bannerSlot.map(SlotItem.init) }

  /// MO-7: re-picking only adds targets back (a strengthening), so the gate is normally `applyNow`.
  func saveRepick(_ selection: PickerSelection) async {
    guard let slot = repickItem?.slot, var module = app.modules[slot] else { return }
    module.targets = ShieldTargetSet(opaque: selection.opaque, counts: selection.counts)
    if case .applyNow = app.gate(for: module, targetsRemoved: selection.removed) {
      await app.commit(module, targetsRemoved: selection.removed)
    }
    repickItem = nil
  }
}

/// M1's banner for an own unlock request in flight or open (S9 · Unlock status, build 6).
struct UnlockBanner: Identifiable, Hashable {
  let id: UUID
  /// The S9 state it mirrors ("S9-Waiting", "S9-Approved", "S9-Active").
  let stateID: String
  let kind: StatusBannerKind
  let title: String
  let message: String?
}
