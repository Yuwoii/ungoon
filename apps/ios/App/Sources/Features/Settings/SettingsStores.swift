import Foundation
import Observation
import UngoonCore

/// T1 Settings home (PR-4, PR-6, TA-3, TA-5, PR-5). Squads is a disabled stub.
@Observable
final class SettingsStore {
  let app: AppModel

  init(app: AppModel) { self.app = app }

  var accountValue: String {
    guard let account = app.account else { return String(localized: "Not signed in") }
    return account.displayName.isEmpty ? String(localized: "Signed in") : account.displayName
  }

  var checkInValue: String {
    String(localized: "\(String(app.settings.heartbeatThresholdHours)) h")
  }

  var notificationsValue: String {
    switch app.notificationPermission {
    case .allowed: String(localized: "On")
    case .denied: String(localized: "Off")
    case .notDetermined: String(localized: "Not asked")
    }
  }

  var protectionValue: String {
    if app.authorization != .approved { return String(localized: "Off") }
    guard let check = app.lastCheck else { return String(localized: "Not checked") }
    return check.after.isHealthy ? String(localized: "OK") : String(localized: "Problem")
  }

  /// "Ungoon 0.1 (1)"; the view adds the bundle ID below it in debug builds only (⚙ T1).
  var versionLine: String {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? "0.1"
    let build = info?["CFBundleVersion"] as? String ?? "1"
    return "\(AppBrand.name) \(version) (\(build))"
  }

  // MARK: Simulator scripting (debug builds with fakes only)

  var hasFakes: Bool { app.env.fakeScreenTime != nil || app.env.fakePartner != nil }

  /// Revocation: the fake drops every shield, then the foreground refresh raises T6 (TA-1).
  func simulateRevocation() async {
    await app.env.fakeScreenTime?.simulateRevocation()
    await app.refresh()
  }

  /// Brief §3 risk 2: the first enabled module's shield silently disappears; the self-check repairs it (M1-Repaired).
  func simulateSilentDrop() async {
    guard let slot = app.enabledModules.first?.id else { return }
    await app.env.fakeScreenTime?.simulateSilentDrop(slot)
    await app.refresh()
  }

  /// P1: someone accepted the pending invite.
  func simulateInviteAccepted() async {
    app.env.fakePartner?.simulateInviteAccepted(by: "Sam")
    await app.refreshPartner()
  }

  /// S5 rows exist only where the hand-off inbox is the fake one (never in the Screen Time build).
  var canSimulateShieldHandoff: Bool { app.env.fakeHandoffs != nil }
  /// Own row for X1-Gambling: "first enabled module" is Gambling only when nothing sorts before it.
  var canSimulateGamblingHelp: Bool {
    canSimulateShieldHandoff && app.enabledModules.contains { $0.id.kind == .gambling }
  }

  /// G2: queues what the Shield Action extension would queue ("Get help", no target token) for the first enabled
  /// module, the first enabled module at `level`, or the Gambling module, then refreshes like a foreground.
  func simulateShieldHandoff(level: Level? = nil, fromGambling: Bool = false) async {
    let modules = app.enabledModules
    let target =
      fromGambling
      ? modules.first { $0.id.kind == .gambling }
      : modules.first { level == nil || $0.level == level }
    guard let inbox = app.env.fakeHandoffs, let slot = target?.id else { return }
    inbox.queued.append(ShieldHandoff(slot: slot, at: app.now))
    await app.refresh()
  }
}

/// T2 Account (ON-4, ON-5, PR-4). Export = what the server holds, as JSON for the share sheet; delete is never blocked.
@Observable
final class AccountStore {
  enum Phase: Equatable {
    case idle
    case exporting
    case exported(String)
    case deleteConfirm
    case deleting
    case deleted
    case error(String)
  }

  let app: AppModel
  var phase: Phase
  var isSignInPresented = false
  var isNameEditPresented = false

  init(app: AppModel, phase: Phase = .idle) {
    self.app = app
    self.phase = phase
  }

  var variantID: String {
    switch phase {
    case .exporting: "T2-Exporting"
    case .deleteConfirm, .deleting: "T2-DeleteConfirm"
    case .deleted: "T2-Deleted"
    default: app.isSignedIn ? "T2-SignedIn" : "T2-SignedOut"
    }
  }

  var methodLine: String {
    switch app.account?.method {
    case .apple: String(localized: "Signed in with Apple")
    case .email: String(localized: "Signed in with email")
    case nil: ""
    }
  }

  /// Two complete sentences (with / without a partner) so translators can reorder freely.
  var deleteMessage: String {
    if let partner = app.partnerName {
      return String(
        localized:
          """
          Your account, pairing, requests and streak counts are deleted from our server within 24 \
          h. \(partner) is told you left. Shields on this phone stay until you remove \
          \(AppBrand.name).
          """
      )
    }
    return String(
      localized:
        """
        Your account, pairing, requests and streak counts are deleted from our server within 24 \
        h. Shields on this phone stay until you remove \(AppBrand.name).
        """
    )
  }

  func export() async {
    phase = .exporting
    do {
      let data = try await app.env.partner.exportData()
      phase = .exported(String(decoding: data, as: UTF8.self))
    } catch {
      phase = .error(String(localized: "Couldn't export. Try again."))
    }
  }

  func signOut() async {
    await app.signOutAndForget()
    phase = .idle
  }

  func askDelete() { phase = .deleteConfirm }

  func cancelDelete() { phase = .idle }

  /// PR-4: deletion is never blocked (not by Lockdown, not by a lock period).
  func delete() async {
    phase = .deleting
    do {
      try await app.env.partner.deleteAccount()
      await app.forgetAccountAndRecoveryCopies()
      phase = .deleted
    } catch {
      phase = .error(PartnerErrorText.message(error, calendar: app.calendar))
    }
  }

  func acknowledge() { phase = .idle }
}

/// T5 Protection status (TA-5, NFR-7, MO-7).
@Observable
final class ProtectionStatusStore {
  enum Variant: String {
    case ok = "T5-OK"
    case repaired = "T5-Repaired"
    case failed = "T5-Failed"
    case checking = "T5-Checking"
  }

  struct Row: Identifiable, Equatable {
    let id: ModuleSlot
    let name: String
    let status: ProtectionStatus
    let detail: String
  }

  let app: AppModel
  var repickItem: SlotItem?

  init(app: AppModel) { self.app = app }

  var variant: Variant {
    if app.isChecking { return .checking }
    if failedSlot != nil || app.authorization != .approved { return .failed }
    if let check = app.lastCheck, !check.repairedSlots.isEmpty { return .repaired }
    return .ok
  }

  var rows: [Row] {
    app.enabledModules.map { module in
      let status = app.protection(for: module)
      return Row(
        id: module.id, name: ModuleText.name(module), status: status, detail: detail(module, status)
      )
    }
  }

  private func detail(_ module: Module, _ status: ProtectionStatus) -> String {
    switch status {
    case .protected, .changePending:
      let hasShield = !module.targets.counts.isEmpty
      if module.webFilter.isActive && hasShield { return String(localized: "filter + shield") }
      if module.webFilter.isActive { return String(localized: "filter on") }
      return String(localized: "shield on")
    default:
      return status.label
    }
  }

  var failedSlot: ModuleSlot? { rows.first { $0.status.isFailing }?.id }
  var failedName: String { rows.first { $0.status.isFailing }?.name ?? "" }

  var summary: String {
    if app.authorization != .approved { return String(localized: "Screen Time access is off.") }
    switch variant {
    case .failed: return String(localized: "\(failedName) isn't protected.")
    case .repaired:
      let count = app.lastCheck?.repairedSlots.count ?? 0
      return String(localized: "Repaired \(count) modules.")
    default:
      return String(localized: "All \(rows.count) modules protected.")
    }
  }

  var checkedLine: String? {
    guard let check = app.lastCheck else { return nil }
    return String(localized: "Checked \(Fmt.dayTime(check.at, app.calendar)).")
  }

  var repairedDetail: String? {
    guard let check = app.lastCheck, let slot = check.repairedSlots.first else { return nil }
    let name = app.modules[slot].map(ModuleText.name) ?? ModuleText.partnerFacingName(slot)
    return String(
      localized:
        "\(name)'s shield was missing at \(Fmt.time(check.at, app.calendar)) and was put back.")
  }

  /// T5 keeps the repaired count (TA-5 diagnostic count) after a later clean check; nil while there is none.
  var repairsThisMonthLine: String? {
    guard app.repairsInCurrentMonth > 0 else { return nil }
    return String(localized: "Repairs this month: \(String(app.repairsInCurrentMonth))")
  }

  func checkNow() async {
    await app.runSelfCheck(reportRepairs: true)
  }

  func repick() { repickItem = failedSlot.map(SlotItem.init) }

  /// MO-7: re-picking adds targets back (a strengthening); anything else goes through M2's gate.
  func saveRepick(_ selection: PickerSelection) async {
    guard let slot = repickItem?.slot, var module = app.modules[slot] else { return }
    module.targets = ShieldTargetSet(opaque: selection.opaque, counts: selection.counts)
    if case .applyNow = app.gate(for: module, targetsRemoved: selection.removed) {
      await app.commit(module)
    }
    repickItem = nil
  }
}

/// T6 Protection off takeover (TA-1, TA-7, ST-5). No close button; "Not now" leads to M1-NoAccess.
@Observable
final class TakeoverStore {
  let app: AppModel
  var sosContext: SOSContext?

  init(app: AppModel) { self.app = app }

  var variantID: String {
    switch app.takeoverPhase {
    case .revoked: "T6-Revoked"
    case .restoring: "T6-Restoring"
    case .restored: "T6-Restored"
    }
  }

  var revokedMessage: String {
    if let partner = app.partnerName {
      return String(
        localized:
          """
          Screen Time access for \(AppBrand.name) was switched off, so nothing is blocked. \
          \(partner) has been told. Your streaks restarted today.
          """
      )
    }
    return String(
      localized:
        "Screen Time access for \(AppBrand.name) was switched off, so nothing is blocked. Your streaks restarted today."
    )
  }

  var restoredMessage: String {
    let count = app.enabledModules.count
    if let partner = app.partnerName {
      return String(localized: "\(count) modules protected. \(partner) was told.")
    }
    return String(localized: "\(count) modules protected.")
  }

  func turnBackOn() async { await app.restoreProtection() }

  /// SOS from the takeover is presented by T6 itself (two full-screen covers can't stack on the root).
  func openSOS() { sosContext = SOSContext() }

  func notNow() { app.dismissTakeover() }

  func goHome() {
    app.selectedTab = .home
    app.dismissTakeover()
  }
}

/// T3 Check-ins (TA-2, TA-3, PA-4): heartbeat threshold. The overall-state-only switch is kept for a later privacy
/// option but not offered in v1 (brief D6, 2026-12-03: the partner always sees per-module levels).
@Observable
final class CheckInsStore {
  let app: AppModel

  init(app: AppModel) { self.app = app }

  /// T3-Default vs T3-NoPartner.
  var partnerName: String? { app.partnerName }
  var thresholdOptions: [Int] { RuleConstants.heartbeatThresholdOptionsHours }

  var threshold: Int {
    get { app.settings.heartbeatThresholdHours }
    set { app.setHeartbeatThreshold(newValue) }
  }

  /// Brief D6 (2026-12-03): v1 shows the partner each module's level; no "overall state only" toggle in T3.
  static let offersOverallOption = false

  var overallOnly: Bool {
    get { app.settings.overallStateOnly }
    set { app.setOverallStateOnly(newValue) }
  }

  func optionLabel(_ hours: Int) -> String { String(localized: "\(hours) h") }
  func optionAccessibilityLabel(_ hours: Int) -> String { String(localized: "\(hours) hours") }

  func addPartner() { app.selectedTab = .partner }
}

/// T4 Notifications and discreet mode (ON-7, PR-5). The discreet flag is also written to the server
/// (`profiles.discreet_notifications`), which builds the partner's pushes from it.
@Observable
final class NotificationsStore {
  let app: AppModel

  init(app: AppModel) { self.app = app }

  var permission: NotificationPermission { app.notificationPermission }

  var discreet: Bool {
    get { app.settings.discreetNotifications }
    set { app.setDiscreetNotifications(newValue) }
  }

  /// Example push in the current mode; a sample name stands in until there is a partner.
  var previewLine: String {
    let name = app.partnerName ?? String(localized: "Sam")
    return app.settings.discreetNotifications
      ? String(localized: "Preview: “\(name) asks to unlock a module for 15 min”")
      : String(localized: "Preview: “\(name) asks to unlock Gaming for 15 min”")
  }

  func refresh() async { await app.refreshNotifications() }
  func turnOn() async { await app.requestNotifications() }
}

/// T7: what may leave the phone, generated from UngoonCore's PR-1 allowlist so it cannot drift.
enum PrivacyFacts {
  static var outboundFields: [String] { OutboundPayloadKeys.allowlist.sorted() }
}

#if DEBUG || DEBUG_TESTFLIGHT
  // TestFlight debug row (Improvement Round 1, shared conventions): never in an App Store build.
  extension SettingsStore {
    /// Settings > Debug is useful only with a Nudge module.
    var hasNudgeModule: Bool { app.enabledModules.contains { $0.level == .nudge } }

    /// "Opens left today = 0": uses up today's Nudge opens (X1-Shield-CapReached, S1-CapReached on the phone).
    func useAllNudgeOpensToday() { app.debugUseAllNudgeOpensToday() }
  }
#endif
