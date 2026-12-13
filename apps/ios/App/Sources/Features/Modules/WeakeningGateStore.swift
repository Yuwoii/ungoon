import Foundation
import Observation
import UngoonCore

/// M7 Weakening gate: the price of making a module less strict, set by the **current** level (LV-10, LV-11).
/// The gate itself comes from `ChangePolicy`; this store only runs it (timers, reason, partner request, 24 h wait).
@Observable
final class WeakeningGateStore {
  enum Phase: Equatable {
    case nudge(readyAt: Date)
    case commit(readyAt: Date)
    case lockdownChoice(canAsk: Bool, delayUntil: Date)
    case lockActive(until: Date)
    case sent(requestID: UUID, at: Date)
    case denied
    case expired
    case scheduled(replaced: Bool)
    case done
    case rejected(String)
  }

  let app: AppModel
  let request: WeakeningRequest
  var phase: Phase
  var reason = ""
  var isWorking = false
  var errorText: String?
  /// M7-Sent: when "Check for an answer" last found the request still unanswered.
  private(set) var checkedAt: Date?
  /// M8 content shown after "Wait 24 hours": one store for the life of this sheet, so its state (Cancel →
  /// M8-Cancelled) survives re-renders of M7.
  private(set) var pendingStore: PendingChangeStore?
  @ObservationIgnored private var didStart = false

  init(app: AppModel, request: WeakeningRequest, phase: Phase? = nil) {
    self.app = app
    self.request = request
    // An open "Ask partner" request for exactly this change is resumed (M7-Sent, or its answer), never re-asked.
    let start =
      phase ?? Self.resumedPhase(Self.openRequest(app, request))
      ?? Self.initialPhase(request.gate, now: app.now, calendar: app.calendar)
    self.phase = start
    if case .scheduled(let replaced) = start {
      pendingStore = PendingChangeStore(app: app, slot: request.current.id, replaced: replaced)
    }
  }

  /// LV-10: the Commit gate runs the module's real cooldown run (resumed if one is already running), and the
  /// "ready at" time follows that run. Called once when M7 appears (`.task`), never from `init`: a store may be
  /// built while a view body runs, and writing AppModel state there re-renders that body without end.
  func start() {
    guard !didStart else { return }
    didStart = true
    // M7-Denied / M7-Expired are now on screen: the answered request is forgotten (its M2 banner goes away).
    if (phase == .denied || phase == .expired) && Self.openRequest(app, request) != nil {
      app.acknowledgeWeakeningRequest(request.current.id)
    }
    guard case .commit = phase else { return }
    let slot = request.current.id
    app.startWeakeningCooldown(slot)
    if let run = app.runtime(for: slot).cooldown {
      let now = app.now
      phase = .commit(readyAt: now.addingTimeInterval(TimeInterval(run.remainingSeconds(at: now))))
    }
  }

  /// LV-4: Ungoon is in front again. Going to the background paused the cooldown (`AppModel.noteBackgrounded`), so
  /// M7 resumes it (back within 10 min it continues, after that it restarts at the same step) and moves its
  /// "ready at" with the run.
  func sceneBecameActive() {
    guard didStart, case .commit = phase else { return }
    let slot = request.current.id
    app.startWeakeningCooldown(slot)
    if let run = app.runtime(for: slot).cooldown {
      let now = app.now
      phase = .commit(readyAt: now.addingTimeInterval(TimeInterval(run.remainingSeconds(at: now))))
    }
  }

  private static func openRequest(
    _ app: AppModel, _ request: WeakeningRequest
  ) -> OpenWeakeningRequest? {
    app.weakeningRequest(
      current: request.current, proposed: request.proposed, isDelete: request.action == .delete)
  }

  static func resumedPhase(_ open: OpenWeakeningRequest?) -> Phase? {
    guard let open else { return nil }
    return switch open.state {
    case .pending: .sent(requestID: open.id, at: open.sentAt)
    case .denied: .denied
    case .expired: .expired
    }
  }

  static func initialPhase(_ gate: ChangeGate, now: Date, calendar: Calendar) -> Phase {
    switch gate {
    case .applyNow: .done
    case .nudgePause(let seconds): .nudge(readyAt: now.addingTimeInterval(TimeInterval(seconds)))
    case .commitCooldown(let seconds, _):
      .commit(readyAt: now.addingTimeInterval(TimeInterval(seconds)))
    case .partnerApprovalOrDelay(let until): .lockdownChoice(canAsk: true, delayUntil: until)
    case .delayOnly(let until): .lockdownChoice(canAsk: false, delayUntil: until)
    case .rejected(.lockPeriodActive(let until)): .lockActive(until: until)
    case .rejected(let error): .rejected(RuleErrorText.message(error, calendar: calendar))
    }
  }

  var variantID: String {
    switch phase {
    case .nudge: "M7-Nudge"
    case .commit: "M7-Commit"
    case .lockdownChoice: "M7-LockdownChoice"
    case .lockActive: "M7-LockActive"
    case .sent: "M7-Sent"
    case .denied: "M7-Denied"
    case .expired: "M7-Expired"
    case .scheduled(let replaced): replaced ? "M8-Replaced" : "M8-Waiting"
    case .done: "done"
    case .rejected: "rejected"
    }
  }

  var name: String { request.name }
  var partnerName: String { app.partnerName ?? String(localized: "your partner") }
  var currentLevelName: String { ModuleText.levelName(request.current.level) }

  // MARK: Nudge / Commit timers

  var readyAt: Date? {
    switch phase {
    case .nudge(let date), .commit(let date): date
    default: nil
    }
  }

  func secondsLeft(at now: Date) -> Int {
    guard let readyAt else { return 0 }
    return max(0, Int(readyAt.timeIntervalSince(now).rounded(.up)))
  }

  /// The pause / cooldown is over (LV-10): M7 then says "Ready now." instead of a time that has passed.
  func isReady(at now: Date) -> Bool { readyAt != nil && secondsLeft(at: now) == 0 }

  /// "Confirm (in 3 s)" while the pause / cooldown runs, then "Confirm".
  func confirmTitle(at now: Date) -> String {
    let left = secondsLeft(at: now)
    return left > 0 ? String(localized: "Confirm (in \(left) s)") : String(localized: "Confirm")
  }

  var reasonCount: Int { reason.trimmingCharacters(in: .whitespacesAndNewlines).count }
  var isReasonValid: Bool { ModuleRuntime.isValidReason(reason) }

  func canConfirm(at now: Date) -> Bool {
    switch phase {
    case .nudge: secondsLeft(at: now) == 0
    case .commit: secondsLeft(at: now) == 0 && isReasonValid
    default: false
    }
  }

  /// Nudge / Commit: passes the gate. The typed reason stays on the device and is not stored (PR-2).
  func confirm() async {
    guard canConfirm(at: app.now) else { return }
    // LV-10: passing the Commit gate counts as an open (the next cooldown step grows), without opening anything.
    if case .commit = phase {
      guard app.completeWeakeningCooldown(request.current.id, reason: reason) else {
        errorText = String(localized: "The cooldown isn't finished yet.")
        return
      }
    }
    await perform()
    phase = .done
  }

  private func perform() async {
    switch request.action {
    case .apply: await app.commit(request.proposed)
    case .delete: await app.deleteModule(request.current.id)
    // Nudge and Commit only: at Lockdown the removal waits (`askPartner`, `waitInstead`) and `AppModel` applies it.
    case .removeSafariOnlySite(let domain):
      await app.removeSafariOnlyOwnSite(domain, from: request.current.id)
    }
  }

  // MARK: Lockdown (LV-11)

  /// "Ask partner": slot + levels only (PR-1). The request lives in `AppModel`, so it survives closing M7.
  func askPartner() async {
    isWorking = true
    defer { isWorking = false }
    do {
      let open = try await app.askPartner(
        current: request.current, proposed: request.proposed, isDelete: request.action == .delete)
      phase = .sent(requestID: open.id, at: open.sentAt)
      checkedAt = nil
      errorText = nil
    } catch {
      errorText = Self.askErrorText(error, app: app)
    }
  }

  /// UR-4 (build 8): a weakening request is refused only by the 6-in-24-h cap, never by the 10-min gap between
  /// unlock requests, so its limit line names the daily cap and the next allowed time.
  static func askErrorText(_ error: PartnerError, app: AppModel) -> String {
    guard case .rateLimited(let retryAt) = error else {
      return PartnerErrorText.message(error, calendar: app.calendar)
    }
    let at = UnlockRequestStore.retryText(retryAt, now: app.now, calendar: app.calendar)
    return String(
      localized: "That's \(RuleConstants.unlockRequestsPerDay) in 24 hours. You can ask again at \(at).")
  }

  /// Re-reads the backend (never trusts a push alone, G10).
  func checkAnswer() async {
    guard case .sent = phase else { return }
    let slot = request.current.id
    isWorking = true
    defer { isWorking = false }
    do {
      switch try await app.checkWeakeningRequest(slot) {
      case .applied: phase = .done
      case .denied:
        app.acknowledgeWeakeningRequest(slot)
        phase = .denied
      case .expired:
        app.acknowledgeWeakeningRequest(slot)
        phase = .expired
      case .pending: checkedAt = app.now
      case .none: phase = choicePhase
      }
      errorText = nil
    } catch {
      errorText = PartnerErrorText.message(error, calendar: app.calendar)
    }
  }

  func withdraw() async {
    guard case .sent = phase else { return }
    await app.closeWeakeningRequest(request.current.id)
    phase = choicePhase
  }

  private var choicePhase: Phase {
    .lockdownChoice(
      canAsk: app.hasPartner,
      delayUntil: app.now.addingTimeInterval(RuleConstants.lockdownWeakeningDelaySeconds))
  }

  /// "Wait 24 hours": a pending change (M8). For a delete, the module turns off after the wait. An open request
  /// to the partner is withdrawn by `schedulePendingChange` ("instead"). Step 7: for a Safari-only own site
  /// `request.current` is the module "holding" the site; it becomes the change's base.
  func waitInstead() async {
    let replaced = await app.schedulePendingChange(request.proposed, from: request.current)
    pendingStore = PendingChangeStore(app: app, slot: request.current.id, replaced: replaced)
    phase = .scheduled(replaced: replaced)
  }

  func askAgain() async { await askPartner() }

  /// X1's "Ask {partner}" on the M7 card (LV-11): asks from here, where the proposed level is known. Only from the
  /// choice (or after a denial / expiry: "Ask again"); a request already sent is not sent twice.
  func takeAskFromHelp() async {
    guard app.takeGateAsk(request.current.id) else { return }
    switch phase {
    case .lockdownChoice(canAsk: true, _), .denied, .expired:
      guard app.hasPartner else { return }
      await askPartner()
    default:
      return
    }
  }

  func openHelp() { app.openHelp(.weakeningGate(request.current.id)) }

  /// SO-1: the GetHelpButton at the bottom of every M7 state, `.prominent` on M7-Denied (wireframes M7). nil while
  /// the sheet is closing (`.done`).
  var getHelpStyle: GetHelpStyle? {
    switch phase {
    case .denied: .prominent
    case .done: nil
    default: .link
    }
  }
}

/// M8 Pending change (LV-11): countdown + cancel (cancelling is a strengthening, so immediate).
@Observable
final class PendingChangeStore {
  enum Variant: String {
    case waiting = "M8-Waiting"
    case applied = "M8-Applied"
    case cancelled = "M8-Cancelled"
    case replaced = "M8-Replaced"
    case none
  }

  let app: AppModel
  let slot: ModuleSlot
  var replaced: Bool
  var didCancel = false

  init(app: AppModel, slot: ModuleSlot, replaced: Bool = false) {
    self.app = app
    self.slot = slot
    self.replaced = replaced
  }

  var change: PendingChange? { app.pending.bySlot[slot] }
  var appliedChange: PendingChange? { app.appliedChanges[slot] }
  var module: Module? { app.modules[slot] }
  var name: String { module.map(ModuleText.name) ?? ModuleText.partnerFacingName(slot) }

  var variant: Variant {
    if didCancel { return .cancelled }
    if change != nil { return replaced ? .replaced : .waiting }
    if appliedChange != nil { return .applied }
    return .none
  }

  /// "Lockdown → Commit" (or the edit summary when the level is unchanged).
  var changeLine: String {
    guard let change else { return "" }
    let current = module ?? change.proposed
    if change.proposed.level != current.level {
      let from = ModuleText.levelName(current.level)
      let to = ModuleText.levelName(change.proposed.level)
      return String(localized: "\(from) → \(to)")
    }
    // From the change's own base: for a Safari-only own site that is the module "holding" the site, and the
    // stored module would show no difference at all.
    return WeakeningRequest(current: change.base, proposed: change.proposed, gate: .applyNow)
      .summary
  }

  /// M8-Applied: the level the module is at now.
  var appliedLevelName: String {
    appliedChange.map { ModuleText.levelName($0.proposed.level) } ?? ""
  }

  var appliesText: String {
    guard let change else { return "" }
    return String(localized: "Applies \(Fmt.dayTime(change.appliesAt, app.calendar))")
  }

  var partnerToldLine: String? {
    guard let name = app.partnerName else { return nil }
    return String(localized: "\(name) was told when you started.")
  }

  func cancel() async {
    await app.cancelPendingChange(slot)
    didCancel = true
  }
}
