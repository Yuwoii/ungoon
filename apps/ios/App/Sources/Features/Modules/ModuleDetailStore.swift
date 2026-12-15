import Foundation
import Observation
import UngoonCore

/// M2 Module detail: one module on one screen. Every edit goes through `AppModel.gate` (ChangePolicy).
@Observable
final class ModuleDetailStore {
  enum Variant: String {
    case empty = "M2-Empty"
    case loaded = "M2-Loaded"
    case error = "M2-Error"
    case locked = "M2-Locked"
    case pendingChange = "M2-PendingChange"
    case off = "M2-Off"
  }

  enum Sheet: Identifiable {
    case level
    /// FL-01b: the Screen Time gate before "Pick apps" / "Turn on" when access is not approved.
    case access
    case picker
    case lockPeriod(makesLockdown: Bool)
    /// M7. The store is made once by the intent that opens the gate, never inside a view body.
    case gate(WeakeningGateStore)

    var id: String {
      switch self {
      case .level: "level"
      case .access: "access"
      case .picker: "picker"
      case .lockPeriod(let makesLockdown): "lock-\(makesLockdown)"
      case .gate(let gate): "gate-\(gate.request.id)"
      }
    }
  }

  let app: AppModel
  let slot: ModuleSlot
  /// FL-01b: one gate for "Pick apps" and "Turn on".
  let gate: ScreenTimeAccessGate
  /// A swipe on the gate's sheet answers the gate (`.cancelled`).
  var sheet: Sheet? {
    didSet {
      if case .access? = oldValue, sheet == nil { gate.sheetDismissed() }
    }
  }
  /// M3-Saved banner.
  var savedCounts: TargetCounts?
  /// LV-12 after "Turn on": Lockdown without a partner needs a lock period.
  var needsLockPeriod = false
  var infoText: String?
  var isDeleteConfirming = false
  var isDeleted = false

  /// The bundled gambling list (M2 label count, M9); tests and previews inject one.
  let gamblingList: BundledGamblingList.Loaded
  /// M9, made once by `openWebBlocking()` (never inside a view body).
  private(set) var webBlocking: WebBlockingStore?
  /// Step 7: the "Safari list" row of a Porn or Gambling module and its just-in-time setup sheet.
  let safari: SafariListStore

  init(
    app: AppModel, slot: ModuleSlot,
    gamblingList: BundledGamblingList.Loaded = BundledGamblingList.bundled
  ) {
    self.app = app
    self.slot = slot
    self.gamblingList = gamblingList
    gate = ScreenTimeAccessGate(app: app)
    safari = SafariListStore(app: app)
  }

  var module: Module? { app.modules[slot] }
  var name: String { module.map(ModuleText.name) ?? ModuleText.partnerFacingName(slot) }
  var status: ProtectionStatus { module.map(app.protection(for:)) ?? .off }
  var streak: StreakSummary { app.streak(for: slot) }
  var pendingChange: PendingChange? { app.pending.bySlot[slot] }
  /// LV-11 "Ask partner": the request that is waiting for the partner, or whose answer has not been seen yet.
  var partnerRequest: OpenWeakeningRequest? { app.weakeningRequests[slot] }

  var variant: Variant {
    guard let module else { return .empty }
    if !module.isEnabled { return .off }
    if pendingChange != nil { return .pendingChange }
    if module.hasActiveLockPeriod(at: app.now) { return .locked }
    switch status {
    case .notProtected, .needsRepick: return .error
    case .noTargets: return .empty
    default: return .loaded
    }
  }

  var lockEnd: Date? {
    guard let module, module.hasActiveLockPeriod(at: app.now) else { return nil }
    return module.lockPeriod?.end
  }

  /// M2 header: the page's one LevelBadge (with glyph) and the calendar line of an active lock period.
  var headerBadge: ModuleBadgeContent? {
    module.map {
      ModuleBadgeContent.make(
        level: $0.level, isEnabled: $0.isEnabled, activeLockEnd: lockEnd, place: .detailHeader)
    }
  }

  /// Where the page draws the lock period's calendar line (06 Wireframes M2-Locked: one `▦ Locked until …` line).
  /// M2-Locked shows it once, in the locked banner with the time; every other variant with an active lock period
  /// (M2-PendingChange, say) shows it under the header badge instead.
  var headerLockLineEnd: Date? {
    variant == .locked ? nil : headerBadge?.lockedUntil
  }

  /// The locked banner's calendar line (with the time); only on M2-Locked.
  var lockedBannerLineEnd: Date? {
    variant == .locked ? lockEnd : nil
  }

  /// How many lock-date lines the page renders: at most one (on-device check 7).
  var lockLineCount: Int {
    (headerLockLineEnd == nil ? 0 : 1) + (lockedBannerLineEnd == nil ? 0 : 1)
  }

  /// M2 Settings "Level" row: the level word only, no glyph and no lock marker.
  var levelRowBadge: ModuleBadgeContent? {
    module.map {
      ModuleBadgeContent.make(
        level: $0.level, isEnabled: $0.isEnabled, activeLockEnd: lockEnd, place: .detailLevelRow)
    }
  }

  // MARK: Display lines

  /// M3-Saved banner: only while it is still true. After a later change to the picks (an M7 removal, say)
  /// the module no longer covers what the banner says, so it goes away.
  var savedBannerCounts: TargetCounts? {
    guard let savedCounts, savedCounts == module?.targets.counts else { return nil }
    return savedCounts
  }

  /// M2 "Targets" line: "6 apps · 1 category". A Gambling module with its list on leads with the list (wireframes
  /// M2-Locked, Step 4): "Gambling list (40) · 2 apps"; with nothing picked it shows only the list.
  var targetsLine: String {
    let counts = module?.targets.counts ?? .zero
    guard slot.kind == .gambling, module?.webFilter.gamblingList == true else {
      return TargetText.counts(counts)
    }
    let count = gamblingList.summary?.count ?? WebFilterPlanner.gamblingDomainCap
    let list = String(localized: "Gambling list (\(count))")
    return counts == .zero ? list : "\(list) · \(TargetText.counts(counts))"
  }

  /// M2 "Blocks" row (R2-4, owner 2026-12-13): v1.0 has no schedule editor (F5 / M5 come after release), so every
  /// module blocks all day and the row says so, read-only, without the word "schedule" or a chevron. The `.windows`
  /// case cannot occur in v1.0 (nothing creates windows); it stays for the post-release M5 build.
  var scheduleLine: String {
    switch module?.schedule ?? .always {
    case .always: String(localized: "All day, every day")
    case .windows(let list): String(localized: "\(list.count) time windows")
    }
  }

  /// M2 Commit "Open time" row (R2-4): the fixed daily minutes for opens. Nothing measures real use in v1.0; an open
  /// takes its minutes when it starts (`ModuleRuntime.completeCommitOpen`), so the row names minutes of opens, not
  /// a usage allowance.
  var allowanceLine: String {
    String(localized: "\(String(module?.commit.allowanceMinutes ?? 0)) min a day")
  }

  /// M2 Commit footer (R2-4): how the open time is counted, in the terms the app really uses (07 callout "Owner
  /// decisions 2026-12-06": charged at the start of an open). Nil for the other levels.
  var allowanceFooter: String? {
    guard let module, module.level == .commit else { return nil }
    let perOpen = String(RuleConstants.commitSessionMaxMinutes)
    let extra = String(RuleConstants.commitExtensionMinutes)
    return String(
      localized:
        "Each open takes up to \(perOpen) min from today's minutes when it starts. When they are used, an open lasts \(extra) min and today is not a clean day."
    )
  }

  /// "30 s → 15 min" (LV-4).
  var cooldownLine: String {
    guard let commit = module?.commit else { return "" }
    let first = Fmt.duration(seconds: CommitCooldown.cooldown(forOpenIndex: 0, settings: commit))
    let cap = Fmt.duration(seconds: commit.cooldownCapSeconds)
    return String(localized: "\(first) → \(cap)")
  }

  var nudgeLine: String {
    guard let nudge = module?.nudge else { return "" }
    return String(
      localized: "\(String(nudge.pauseSeconds)) s pause · \(nudge.openCap) opens a day")
  }

  /// WB-1/WB-2/WB-4: Porn, Gambling and Custom modules have a web-blocking row.
  var showsWebBlocking: Bool { slot.kind.supportsWebBlocking }

  /// M2 "Web blocking" value (wireframes M2, Step 4): "Apple adult filter" (Porn), "Swiss + top foreign gambling
  /// sites (40)" (Gambling), then "· N of your own sites" when N > 0; Custom: "N of your own sites" or "Add sites".
  /// The count in brackets is what the bundled list actually applies (`GamblingListSummary.count`).
  var webLine: String {
    let web = module?.webFilter ?? .off
    var parts: [String] = []
    if web.adultFilter { parts.append(String(localized: "Apple adult filter")) }
    if web.gamblingList {
      let count = gamblingList.summary?.count ?? WebFilterPlanner.gamblingDomainCap
      parts.append(String(localized: "Swiss + top foreign gambling sites (\(count))"))
    }
    // Every own site of the module, as M9 lists them: `customDomains` is only the Screen Time part (the first 10),
    // so the Safari-only sites were missing from the count.
    let ownSites = app.ownSites(for: slot).count
    if ownSites > 0 {
      parts.append(String(localized: "\(ownSites) of your own sites"))
    }
    if parts.isEmpty {
      return slot.kind == .custom ? String(localized: "Add sites") : String(localized: "Off")
    }
    return parts.joined(separator: " · ")
  }

  // MARK: Safari list (Step 7, plan 09 §6.4, §13 answer 1)

  /// Porn and Gambling are the modules whose filter fills the Safari list.
  var showsSafariList: Bool { module != nil && (slot.kind == .porn || slot.kind == .gambling) }

  /// What a tap on the "Safari list" row does: the setup sheet while it was never set up (just in time), M9 with
  /// the full row otherwise.
  var safariListHint: String {
    safari.status == .notSetUp
      ? String(localized: "Opens the setup") : String(localized: "Opens web blocking")
  }

  /// The optional one-line tip under Targets (owner answer 1, 2026-12-07): the Safari list does not reach other
  /// browsers; the user can pick those apps in Apple's picker ({{APP}} cannot pick them).
  var browserTip: String? {
    guard showsSafariList else { return nil }
    return String(
      localized:
        "The Safari list doesn't work in Chrome or other browsers. You can block those apps here.")
  }

  var pendingLine: String {
    guard let change = pendingChange, let module else { return "" }
    let from = ModuleText.levelName(module.level)
    let to = ModuleText.levelName(change.proposed.level)
    let left = Fmt.duration(seconds: Int(change.appliesAt.timeIntervalSince(app.now)))
    if change.proposed.level != module.level {
      return String(localized: "\(from) → \(to) in \(left)")
    }
    return String(localized: "Change applies in \(left)")
  }

  private var partnerName: String { app.partnerName ?? String(localized: "your partner") }

  /// Same sentences as M7-Sent / M7-Denied / M7-Expired.
  var requestTitle: String? {
    guard let open = partnerRequest else { return nil }
    let level = ModuleText.levelName(open.base.level)
    return switch open.state {
    case .pending:
      String(localized: "Asked \(partnerName) at \(Fmt.time(open.sentAt, app.calendar)).")
    case .denied: String(localized: "\(partnerName) said no. \(name) stays at \(level).")
    case .expired: String(localized: "No answer from \(partnerName) within 24 h. Nothing changed.")
    }
  }

  var requestMessage: String? {
    guard let open = partnerRequest, open.state == .pending else { return nil }
    return String(
      localized: "\(name) stays at \(ModuleText.levelName(open.base.level)) until they answer.")
  }

  var canWithdrawRequest: Bool { partnerRequest?.state == .pending }

  // MARK: Intents

  /// Re-opens M7 for the open request (M7-Sent, M7-Denied or M7-Expired).
  /// Step 7: a request to remove a Safari-only own site was made for the module "holding" that site, so M7 is
  /// opened for the same pair; for every other request `current` is the module itself.
  func viewRequest() {
    guard let open = partnerRequest,
      let current = app.moduleHolding(slot, removedFrom: open.base, to: open.proposed),
      let gate = open.isDelete
        ? app.deleteGate(for: slot) : app.gate(from: current, to: open.proposed)
    else { return }
    let held = app.safariOnlySites(removedFrom: open.base, to: open.proposed)
    let site = held.count == 1 ? held.first : nil
    let removal = site.map(WeakeningRequest.Action.removeSafariOnlySite)
    showGate(
      WeakeningRequest(
        current: current, proposed: open.proposed, gate: gate,
        action: open.isDelete ? .delete : removal ?? .apply))
  }

  func withdrawRequest() async { await app.closeWeakeningRequest(slot) }

  /// "Pick apps" / "Re-pick apps": through the FL-01b gate when Screen Time is not approved; then M3 replaces the
  /// gate's sheet in one step.
  func openPicker() async {
    // Never for a module that is gone (deleted while its page was still on screen): M3 would be a blank sheet.
    guard module != nil, await hasAccess() else { return }
    guard module != nil else { return }
    sheet = .picker
  }

  /// The gate (FL-01b rule 1). Approved → true, with the gate's sheet still up for the caller to replace. Anything
  /// else closes it; nothing changes.
  private func hasAccess() async -> Bool {
    let shows = gate.needsPrompt
    if shows { sheet = .access }
    let outcome = await gate.requestJustInTime(moduleName: name)
    if outcome == .approved { return true }
    if shows { sheet = nil }
    return false
  }
  func openLevel() { sheet = .level }

  /// "Web blocking ›" → M9 (one store per visit; the view pushes it while `webBlocking != nil`).
  func openWebBlocking() {
    guard showsWebBlocking else { return }
    webBlocking = WebBlockingStore(app: app, slot: slot, gamblingList: gamblingList)
  }

  func closeWebBlocking() { webBlocking = nil }

  /// M10, made once by `openHistory()` (never inside a view body).
  private(set) var history: StreakHistoryStore?

  /// "History ›" in the Streak section → M10 (R2-5). One store per visit; the view pushes it while `history != nil`.
  /// Pushed by M2 itself, so it works on Home's stack and inside Get help's.
  func openHistory() { history = StreakHistoryStore(app: app, slot: slot) }

  func closeHistory() { history = nil }

  /// "Safari list ›": the setup sheet just in time, or M9.
  func openSafariList() {
    if safari.status == .notSetUp {
      safari.startSetup()
    } else {
      openWebBlocking()
    }
  }
  func openLockPeriod(makesLockdown: Bool = false) {
    sheet = .lockPeriod(makesLockdown: makesLockdown)
  }

  func showGate(_ request: WeakeningRequest) {
    sheet = .gate(WeakeningGateStore(app: app, request: request))
  }

  /// M3 Done: additions apply now (LV-9); removals route to M7 (⚙ Q11).
  func savePicked(_ selection: PickerSelection) async {
    guard let current = module else { return }
    var proposed = current
    proposed.targets = ShieldTargetSet(opaque: selection.opaque, counts: selection.counts)
    sheet = nil
    await route(
      proposed, gate: app.gate(for: proposed, targetsRemoved: selection.removed),
      targetsRemoved: selection.removed)
  }

  func turnOff() async {
    guard var proposed = module else { return }
    proposed.isEnabled = false
    await route(proposed, gate: app.gate(for: proposed))
  }

  /// Turning on is a strengthening (immediate), except LV-12. Through the FL-01b gate when access is missing.
  func turnOn() async {
    guard module != nil, await hasAccess() else { return }
    if case .access? = sheet { sheet = nil }
    guard var proposed = module else { return }
    proposed.isEnabled = true
    let gate = app.gate(for: proposed)
    if case .rejected(.lockdownWithoutPartnerNeedsLockPeriod) = gate {
      needsLockPeriod = true
      return
    }
    await route(proposed, gate: gate)
    await offerSafariSetupIfNeeded()
  }

  /// WB-7 (build 8): right after a module that wants the Safari list is turned on (and saved), the setup sheet
  /// (`M9-SafariSetup`) opens while the list is "Not set up" or "Switched off in Settings". It runs after saving, so
  /// it never blocks it; M2 is never part of onboarding. "Not now" closes it and the next turn-on offers it again.
  func offerSafariSetupIfNeeded() async {
    guard showsSafariList, module?.isEnabled == true, !safari.isSetupPresented else { return }
    // The list's wanted state follows the module first (the sync was started by `commit`).
    await app.safariBlocker.waitUntilIdle()
    await safari.load()
    guard safari.status == .notSetUp || safari.status == .switchedOff else { return }
    safari.startSetup()
  }

  /// WB-7: the add-module flow saved this module and handed over to M2 (`AppModel.safariSetupOfferSlot`).
  func takeSafariSetupOffer() async {
    guard app.safariSetupOfferSlot == slot else { return }
    app.safariSetupOfferSlot = nil
    await offerSafariSetupIfNeeded()
  }

  /// MO-5: deleting an enabled module is gated like turning it off; from Off it is immediate. Inside a lock
  /// period the answer is M7-LockActive (FL-06 step 2c), the same sheet every other weakening gets.
  func requestDelete() async {
    guard let current = module, let gate = app.deleteGate(for: slot) else { return }
    switch gate {
    case .applyNow:
      isDeleteConfirming = true
    case .rejected(.lockPeriodActive), .nudgePause, .commitCooldown, .partnerApprovalOrDelay,
      .delayOnly:
      var disabled = current
      disabled.isEnabled = false
      showGate(WeakeningRequest(current: current, proposed: disabled, gate: gate, action: .delete))
    case .rejected(let error):
      infoText = RuleErrorText.message(error, calendar: app.calendar)
    }
  }

  /// The page closes first (`isDeleted` → the view dismisses, the model pops Home's path), then the module goes.
  func confirmDelete() async {
    sheet = nil
    webBlocking = nil
    isDeleted = true
    await app.deleteModule(slot)
  }

  /// M2-Error "Try again": re-apply + self-check (TA-5).
  func retryProtection() async {
    await app.applyShields()
    await app.runSelfCheck(reportRepairs: true)
  }

  func cancelPending() async { await app.cancelPendingChange(slot) }

  func openHelp() { app.openHelp(.module(slot)) }

  /// `targetsRemoved`: the picker's count of removed targets (M3), so an add-only edit is never reported as a
  /// weakening; nil for every other edit.
  private func route(_ proposed: Module, gate: ChangeGate, targetsRemoved: Int? = nil) async {
    guard let current = module else { return }
    switch gate {
    case .applyNow:
      let countsBefore = current.targets.counts
      await app.commit(proposed, targetsRemoved: targetsRemoved)
      if proposed.targets.counts != countsBefore { savedCounts = proposed.targets.counts }
      infoText = nil
    case .rejected(.lockPeriodActive), .nudgePause, .commitCooldown, .partnerApprovalOrDelay,
      .delayOnly:
      showGate(WeakeningRequest(current: current, proposed: proposed, gate: gate))
    case .rejected(let error):
      infoText = RuleErrorText.message(error, calendar: app.calendar)
    }
  }
}
