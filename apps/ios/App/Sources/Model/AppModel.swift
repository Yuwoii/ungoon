import Foundation
import Observation
import UngoonCore

/// Where SOS was opened from (X1-Gambling is shown when it opens from the Gambling module, SO-5).
nonisolated struct SOSContext: Identifiable, Hashable, Sendable {
  var id = UUID()
  var fromGambling = false
}

/// The three tabs (wireframes §1, W-Q4). SOS is a pill on Home, not a tab.
nonisolated enum AppTab: String, Sendable, Hashable {
  case home, partner, settings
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
  private(set) var onboardingComplete = false
  private(set) var everApproved = false
  private(set) var whyNote = ""
  private(set) var moduleWhy: [ModuleSlot: String] = [:]
  private(set) var urgeRecords: [UrgeRecord] = []
  private(set) var unlockHistory: [UnlockRequestRecord] = []
  /// LV-5 / PR-4: Commit reasons typed in S6 (private on-device journal; never uploaded, PR-2).
  private(set) var commitReasons: [CommitReasonRecord] = []
  private(set) var shownPrePrompts: Set<PrePromptTrigger> = []
  private(set) var settings = UserSettings()
  private(set) var repairNotice: RepairNotice?
  private(set) var repairsThisMonth: [Date] = []
  private var revokedAt: Date?
  private var timeReference = TimeReference()
  /// TA-2: opaque per-install UUID for heartbeats (never a hardware identifier).
  private var deviceID = UUID()

  // MARK: Live state
  private(set) var authorization: ScreenTimeAuthorization = .notDetermined
  private(set) var lastCheck: SelfCheckResult?
  private(set) var isChecking = false
  private(set) var account: Account?
  private(set) var myPartner: MyPartnerState = .none
  private(set) var friends: [FriendSummary] = []
  private(set) var partnerSyncError: PartnerError?
  /// PA-5 · M1-UnpairedCard (see `PartnerNoticeState`).
  let notices = PartnerNoticeState()
  private(set) var notificationPermission: NotificationPermission = .notDetermined
  private(set) var sosTimerStart: Date?
  private(set) var sosTimerResumed = false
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
  /// PR-5: whether the server holds the current discreet flag (see `syncNotificationPrivacy`).
  private var notificationPrivacySynced = false

  // MARK: Presentation
  var selectedTab: AppTab = .home
  var isTakeoverPresented = false
  private(set) var takeoverPhase: TakeoverPhase = .revoked
  /// The root's one help cover (X1 · Get help, and the SOS hub until Step 3). A shield hand-off is identified by its
  /// id, so a newer one replaces what is shown and the same module twice presents twice.
  var helpPresentation: HelpContext?
  var prePrompt: PrePromptTrigger?
  /// An O7 pre-prompt whose trigger fired inside a sheet (P3, P4). It is offered when that sheet has closed:
  /// the root presents O7, and it cannot present while another sheet of the same window is up or animating
  /// (UIKit drops the presentation, and SwiftUI then takes the other sheet down with it).
  private(set) var queuedPrePrompt: PrePromptTrigger?
  /// True from the moment a sheet that can trigger a pre-prompt (P1's sheets) is asked for until it has
  /// finished closing. Only then are triggers queued; with no such sheet up they are offered at once.
  private(set) var isSheetHoldingPrePrompts = false

  /// X4 / O5: why-note length (PRD SO-3).
  static let whyLimit = 1000
  /// X2: urge timer length (SO-2).
  static let urgeTimerSeconds = 600

  init(environment: AppEnvironment, snapshot: DeviceSnapshot? = nil) {
    env = environment
    if let snapshot {
      restore(snapshot)
    } else {
      loadStoredState()
    }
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
  var partnerName: String? { myPartner.partner?.displayName }
  var isSignedIn: Bool { account != nil }
  var moduleList: [Module] { modules.values.sorted { $0.id < $1.id } }
  var enabledModules: [Module] { moduleList.filter(\.isEnabled) }

  func protection(for module: Module) -> ProtectionStatus {
    ProtectionResolver.status(
      for: module, authorization: authorization, report: lastCheck?.after,
      hasPendingChange: pending.bySlot[module.id] != nil)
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
    StreakCalculator.summary(of: streakDays[slot] ?? [])
  }

  func decision(for module: Module) -> UnlockDecision {
    UnlockEngine.decide(
      module: module, runtime: runtime(for: module.id),
      context: DecisionContext(now: now, calendar: calendar, hasPartner: hasPartner))
  }

  /// X3-Saved: urges ridden out in the current calendar month.
  var urgesThisMonth: Int {
    let month = calendar.dateComponents([.year, .month], from: now)
    return urgeRecords.filter {
      calendar.dateComponents([.year, .month], from: $0.endedAt) == month
    }.count
  }

  // MARK: Lifecycle

  /// First launch of the process.
  func launch() async {
    // G2: a "Get help" tap that started the app is routed before the first await (and before any network call).
    takeShieldHandoffsNow()
    await refresh()
  }

  /// Every foreground: time, day rollover, authorisation (TA-1/TA-7), matured weakenings (LV-11), self-check
  /// (TA-5), partner cache, heartbeat (TA-2).
  func refresh() async {
    // Stored state that could not be read at launch (device locked) is read now; until that works the app
    // knows nothing about this device, so it neither checks, reports nor saves anything.
    // A damaged file that could not be set aside is tried again as well; meanwhile the app works, unsaved.
    if isStoredStateUnreadable || isStoredStateDamaged { loadStoredState() }
    guard !isStoredStateUnreadable else { return }
    // TODO(SC-6): when `needsTimeConfirmation`, fetch server time / an HTTPS Date header → `recordTrustedTime`.
    timeReference.observe(
      deviceNow: env.clock.now, uptime: env.clock.uptime, bootID: env.clock.bootID)
    rollOverDays()
    // G2: before any network call, so a slow or hanging backend never delays X1 · Get help.
    takeShieldHandoffsNow()
    if wasBackgrounded, sosTimerStart != nil { sosTimerResumed = true }
    wasBackgrounded = false
    notificationPermission = await env.notifications.status()
    await checkAuthorization()
    if onboardingComplete {
      await applyMaturedChanges()
      // G11 safety net: ends every expired open (`endSession` re-applies its per-slot store) before comparing.
      await runSelfCheck(reportRepairs: true)
      writeShieldSubtitles()
    }
    await refreshPartner()
    if onboardingComplete { await refreshWeakeningRequests() }
    await syncNotificationPrivacy()
    await sendHeartbeatIfPaired()
    persist()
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

  private func rollOverDays() {
    for slot in runtimes.keys {
      guard var runtime = runtimes[slot] else { continue }
      let module = modules[slot] ?? .withDefaults(slot)
      // Closed day + any days skipped while the app did not run (ST-1).
      let closed = runtime.rollOver(module: module, now: now, calendar: calendar)
      if !closed.isEmpty {
        streakDays[slot, default: []].append(
          contentsOf: closed.map { StreakDay(day: $0.day, outcome: StreakRules.outcome(for: $0)) })
        streakDays[slot] = StreakCalculator.history(streakDays[slot] ?? [])
      }
      runtimes[slot] = runtime
    }
  }

  // MARK: Screen Time authorisation (ON-2, TA-1, TA-7)

  func checkAuthorization() async {
    let status = await env.screenTime.authorizationStatus()
    authorization = status
    if status == .approved {
      everApproved = true
      revokedAt = nil
      return
    }
    guard everApproved, revokedAt == nil else { return }
    revokedAt = now
    for slot in runtimes.keys { runtimes[slot]?.noteAuthorizationRevoked() }
    await report(.authRevoked(at: now))
    takeoverPhase = .revoked
    isTakeoverPresented = onboardingComplete
  }

  /// O2 / T6 / M1-NoAccess: Apple's `.individual` prompt via the adapter.
  func requestAuthorization() async throws(ScreenTimeError) -> ScreenTimeAuthorization {
    let status = try await env.screenTime.requestAuthorization()
    authorization = status
    if status == .approved {
      everApproved = true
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
    let repaired = check.repairedSlots
    if reportRepairs, !repaired.isEmpty {
      repairNotice = RepairNotice(slots: repaired, at: now)
      repairsThisMonth.append(now)
    }
    isChecking = false
    persist()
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

  /// LV-4: X1-Shield-Commit "Start the wait" starts (or resumes) the cooldown for today's next Commit open (S6).
  /// The same run the weakening gate uses: one cooldown per module and step.
  func startCommitWait(_ slot: ModuleSlot) {
    guard let module = modules[slot], module.level == .commit else { return }
    var runtime = runtime(for: slot)
    runtime.startCommitCooldown(module: module, now: now)
    runtimes[slot] = runtime
    persist()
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
  func commit(_ module: Module) async {
    // An open "Ask partner" request was computed against the old settings: it is closed, never applied later.
    await closeWeakeningRequest(module.id)
    let old = modules[module.id]
    modules[module.id] = module
    pending.moduleEdited(module.id)
    var runtime = runtimes[module.id] ?? ModuleRuntime(module: module, now: now, calendar: calendar)
    runtime.noteModuleState(module)
    runtimes[module.id] = runtime
    let weakened = old.flatMap { old in
      TamperEventPayload.moduleWeakened(
        from: old, to: module, classification: ModuleEditClassifier.classify(from: old, to: module),
        at: now)
    }
    if let event = weakened {
      await report(event)
    }
    persist()
    await applyShields()
    await runSelfCheck(reportRepairs: false)
    writeShieldSubtitles()
  }

  /// O4: adds/updates modules without gates (onboarding: everything is new, so everything is a strengthening).
  func setUpModules(_ list: [Module]) {
    for module in list {
      modules[module.id] = module
      if runtimes[module.id] == nil {
        runtimes[module.id] = ModuleRuntime(module: module, now: now, calendar: calendar)
      }
    }
    persist()
  }

  /// LV-11 "Wait 24 hours". Returns true when it replaced an older pending change (M8-Replaced).
  @discardableResult
  func schedulePendingChange(_ proposed: Module) async -> Bool {
    // "Wait 24 hours instead": one weakening per module is in flight, so the request to the partner is withdrawn.
    await closeWeakeningRequest(proposed.id)
    let replaced = pending.bySlot[proposed.id] != nil
    guard let base = modules[proposed.id] else { return replaced }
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
    let resolution = pending.takeMatured(current: modules, hasPartner: hasPartner, now: now)
    for change in resolution.apply {
      appliedChanges[change.slot] = change
      await commit(change.proposed)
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

  /// "Ask partner": the backend gets the slot and the two levels only (PR-1). The request is remembered until
  /// it is answered, withdrawn or expired. A newer request for the same module replaces the older one.
  @discardableResult
  func askPartner(
    current: Module, proposed: Module, isDelete: Bool = false
  ) async throws(PartnerError) -> OpenWeakeningRequest {
    let id = try await env.partner.sendWeakeningRequest(
      slot: current.id, from: current.level, to: proposed.level)
    await closeWeakeningRequest(current.id)
    let open = OpenWeakeningRequest(
      id: id, base: current, proposed: proposed, isDelete: isDelete, sentAt: now)
    weakeningRequests[current.id] = open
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
    guard modules[open.slot] == open.base else {
      persist()
      return .none
    }
    if open.isDelete {
      await deleteModule(open.slot)
    } else {
      await commit(open.proposed)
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

  /// MO-5: delete (after its gate).
  func deleteModule(_ slot: ModuleSlot) async {
    await closeWeakeningRequest(slot)
    modules.removeValue(forKey: slot)
    runtimes.removeValue(forKey: slot)
    streakDays.removeValue(forKey: slot)
    moduleWhy.removeValue(forKey: slot)
    // PR-4: the module's Commit reasons (private journal) go with it; nothing else shows or keeps them.
    commitReasons.removeAll { $0.slot == slot }
    pending.moduleEdited(slot)
    try? await env.screenTime.clearShield(for: slot)
    env.shieldSubtitles.write(.plain, for: slot)
    persist()
  }

  /// Next free custom slot (MO-1: up to 3).
  var nextCustomSlot: ModuleSlot? {
    ModuleSlot.customSlots.first { modules[$0] == nil }
  }

  func completeOnboarding() {
    onboardingComplete = true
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

  // MARK: Notifications (ON-7)

  func refreshNotifications() async {
    notificationPermission = await env.notifications.status()
  }

  func requestNotifications() async {
    notificationPermission = await env.notifications.request()
  }

  /// Shows an O7 pre-prompt once per trigger, only while permission is undetermined.
  func offerPrePrompt(_ trigger: PrePromptTrigger) {
    guard notificationPermission == .notDetermined, !shownPrePrompts.contains(trigger) else {
      return
    }
    shownPrePrompts.insert(trigger)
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
    guard notificationPermission == .notDetermined, !shownPrePrompts.contains(trigger) else {
      return
    }
    queuedPrePrompt = trigger
  }

  /// Called once the sheet that queued the pre-prompt has finished closing.
  func presentQueuedPrePrompt() {
    isSheetHoldingPrePrompts = false
    guard let trigger = queuedPrePrompt else { return }
    queuedPrePrompt = nil
    offerPrePrompt(trigger)
  }

  // MARK: Settings (T3, T4)

  func setHeartbeatThreshold(_ hours: Int) {
    guard RuleConstants.heartbeatThresholdOptionsHours.contains(hours) else { return }
    settings.heartbeatThresholdHours = hours
    persist()
  }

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
    return Task { await syncNotificationPrivacy() }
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

// MARK: - SOS (SO-1 … SO-5), partner cache, shield hand-offs, outbound, persistence

extension AppModel {
  // MARK: SOS (SO-1 … SO-5)

  func openSOS(fromGambling: Bool = false) {
    helpPresentation = HelpContext(origin: .sos(SOSContext(fromGambling: fromGambling)))
  }

  /// Closes the help cover (X1 · Get help or the SOS hub). A Commit wait started from X1 stops counting when Get
  /// help closes (LV-4): it resumes from X1 / S6 next time (within 10 min it continues, after that it restarts).
  func closeHelp() {
    if case .shield(let handoff) = helpPresentation?.origin, let slot = handoff.slot {
      pauseCommitWait(slot)
    }
    helpPresentation = nil
  }

  func startUrgeTimer() {
    if sosTimerStart == nil { sosTimerStart = now }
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

  /// X3: the rating stays on the device (PR-2). Nil = skipped.
  func saveUrge(rating: Int?) {
    urgeRecords.append(UrgeRecord(endedAt: now, rating: rating.map { min(5, max(1, $0)) }))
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
    account = await env.partner.currentAccount()
    guard account != nil else {
      myPartner = .none
      friends = []
      notices.forget()
      return
    }
    do {
      myPartner = try await env.partner.myPartner()
      friends = try await env.partner.friends()
      partnerSyncError = nil
    } catch {
      partnerSyncError = error
    }
    await loadPartnerNotices()
  }

  func setAccount(_ value: Account?) { account = value }

  /// ON-5 / P2: an account now exists. The PR-5 flag is written before the first pairing, so the partner's very
  /// first push already follows the user's choice.
  func accountCreated(_ value: Account) async {
    account = value
    notificationPrivacySynced = false
    await syncNotificationPrivacy()
  }
  func setMyPartner(_ value: MyPartnerState) { myPartner = value }
  func addFriend(_ friend: FriendSummary) {
    friends.removeAll { $0.id == friend.id }
    friends.append(friend)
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
      guard let module = modules[change.slot] else { return false }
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
    weakeningRequests = [:]
    for slot in cancelled { try? pending.cancel(slot) }
    // A mutual pairing is no longer mutual in the other direction.
    if let list = try? await env.partner.friends() { friends = list }
    persist()
  }

  func signOutAndForget() async {
    await env.partner.signOut()
    account = nil
    myPartner = .none
    friends = []
    notices.forget()
    notificationPrivacySynced = false
    if !weakeningRequests.isEmpty {
      weakeningRequests = [:]
      persist()
    }
  }

  /// "Delete account" (PR-4), device side: the session is forgotten and the recovery copies of earlier,
  /// undecodable state files (why-notes, custom labels, selections) are removed.
  func forgetAccountAndRecoveryCopies() async {
    await signOutAndForget()
    env.storage.removeSetAsideCopies()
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
    helpPresentation = HelpContext(origin: .shield(handoff))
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
    var lifted = liftedTargets[slot].flatMap { $0.until == until ? $0 : nil } ?? LiftedTargets(until: until)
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

  /// S1 / S3 subtitles: writes `shield.subtitleState.<slot>` for every slot ("No opens left today", "Locked until …";
  /// "Request sent at …" once S8 exists in Step 2D). Slots without a module get `.plain` (the key is removed).
  func writeShieldSubtitles() {
    let context = DecisionContext(now: now, calendar: calendar, hasPartner: hasPartner)
    for slot in ModuleSlot.allCases {
      guard let module = modules[slot] else {
        env.shieldSubtitles.write(.plain, for: slot)
        continue
      }
      env.shieldSubtitles.write(
        ShieldSubtitleState.current(module: module, runtime: runtime(for: slot), context: context),
        for: slot)
    }
  }

  /// G2: younger than 10 min (a minute of clock skew ahead is tolerated).
  private func isFresh(_ handoff: ShieldHandoff) -> Bool {
    let age = now.timeIntervalSince(handoff.at)
    return age >= -60 && age < ShieldHandoff.staleAfterSeconds
  }

  // MARK: Outbound (D7: typed payloads only)

  private func sendHeartbeatIfPaired() async {
    guard hasPartner else { return }
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1"
    guard
      let payload = try? HeartbeatPayload.make(
        deviceID: deviceID, modules: moduleList, authorization: authorization,
        selfCheck: lastCheck?.after, appVersion: version, now: now)
    else { return }
    try? await env.partner.sendHeartbeat(payload)
  }

  /// Tamper events go out only while paired (TA-6). Offline queueing (NFR-4) is a TODO for the Supabase client.
  private func report(_ event: TamperEventPayload) async {
    guard hasPartner else { return }
    try? await env.partner.reportTamper(event)
  }

  // MARK: Persistence

  private func restore(_ snapshot: DeviceSnapshot) {
    modules = Dictionary(uniqueKeysWithValues: snapshot.modules.map { ($0.id, $0) })
    runtimes = snapshot.runtimes
    pending = snapshot.pending
    weakeningRequests = snapshot.weakeningRequests ?? [:]
    streakDays = snapshot.streakDays
    onboardingComplete = snapshot.onboardingComplete
    everApproved = snapshot.everApproved
    whyNote = snapshot.whyNote
    moduleWhy = snapshot.moduleWhy
    timeReference = snapshot.timeReference
    deviceID = snapshot.deviceID ?? deviceID
    urgeRecords = snapshot.urgeRecords
    unlockHistory = snapshot.unlockHistory
    commitReasons = snapshot.commitReasons ?? []
    shownPrePrompts = snapshot.shownPrePrompts
    settings = snapshot.settings
    repairNotice = snapshot.repairNotice
    repairsThisMonth = snapshot.repairsThisMonth
    revokedAt = snapshot.revokedAt
  }

  var snapshot: DeviceSnapshot {
    DeviceSnapshot(
      modules: moduleList, runtimes: runtimes, pending: pending, streakDays: streakDays,
      onboardingComplete: onboardingComplete, everApproved: everApproved, whyNote: whyNote,
      moduleWhy: moduleWhy, timeReference: timeReference, deviceID: deviceID,
      urgeRecords: urgeRecords,
      unlockHistory: unlockHistory, shownPrePrompts: shownPrePrompts, settings: settings,
      repairNotice: repairNotice,
      repairsThisMonth: repairsThisMonth,
      revokedAt: revokedAt,
      weakeningRequests: weakeningRequests.isEmpty ? nil : weakeningRequests,
      commitReasons: commitReasons.isEmpty ? nil : commitReasons)
  }

  /// Reads the stored state. A file that exists but cannot be read is not a fresh install.
  private func loadStoredState() {
    let wasDamaged = isStoredStateDamaged
    isStoredStateDamaged = false
    switch env.storage.load() {
    case .loaded(let snapshot):
      restore(snapshot)
      isStoredStateUnreadable = false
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
  private func persist() {
    guard !isStoredStateUnreadable, !isStoredStateDamaged else { return }
    env.storage.save(snapshot)
  }
}

// TestFlight debug row "Opens left today = 0" (Improvement Round 1, shared conventions). Compiled only into DEBUG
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
      partnerNotices: [PartnerNotice]? = nil
    ) {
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
