import Foundation
import Observation
import UngoonCore

/// T1 Settings home (PR-4, PR-6, TA-5, PR-5). The Squad row opens K1 (SQ-1). There is no check-in
/// setting: the threshold is fixed at 36 h (TA-3; T3 retired 2026-12-05).
@Observable
final class SettingsStore {
  let app: AppModel

  init(app: AppModel) { self.app = app }

  var accountValue: String {
    guard let account = app.account else { return String(localized: "Not signed in") }
    return account.displayName.isEmpty ? String(localized: "Signed in") : account.displayName
  }

  var squadEntry: SquadEntry { app.squadEntry }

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

  /// Step 7: the fake Safari content blocker (Simulator). The user flips "Allow Extension" in Settings; the next
  /// read of the switch sees it (plan 09 §7.2: off → the partner is told once, on → "restored").
  var canSimulateSafariSwitch: Bool { app.env.safari.fake != nil }

  func simulateSafariSwitch(on isOn: Bool) async {
    await app.env.safari.fake?.setSwitch(on: isOn)
    await app.checkSafariBlocker()
  }

  /// Step 7: the next reloads fail, so "Try again" ends in "Not working" (a fault: the partner is not told).
  func simulateSafariReloadFault() async {
    await app.env.safari.fake?.failNextApply(.reloadFailed, times: 4)
    await app.retrySafariBlocker()
  }

  /// P1: someone accepted the pending invite.
  func simulateInviteAccepted() async {
    app.env.fakePartner?.simulateInviteAccepted(by: "Sam")
    await app.refreshPartner()
  }

  /// T1 "Get help" row (SO-1): the root's one X1 cover, origin Settings (X1-Home-*).
  func openHelp() { app.openHelp(.settings) }

  /// S5 rows exist only where the hand-off inbox is the fake one (never in the Screen Time build).
  var canSimulateShieldHandoff: Bool { app.env.fakeHandoffs != nil }
  /// Own row for a Gambling block (SOS Spielsucht first): "first enabled module" is Gambling only when nothing sorts
  /// before it.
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
    /// The account is deleted and signed out, but the journal on this phone could not be erased (the stored state
    /// could not be written). T2 says so and offers "Try again" (`retryErase()`).
    case eraseFailed
    case error(String)
  }

  /// "Sign in to pair" (ON-5, build 8): P2, then P3 · Invite in the same sheet, as from the Partner tab. Build 7
  /// closed the sheet after the name and never made an invite.
  enum Sheet: String, Identifiable {
    case signIn, invite
    var id: String { rawValue }
  }

  let app: AppModel
  var phase: Phase
  /// While a sheet is up (and until it has finished closing), O7 pre-prompts triggered inside it wait in `AppModel`.
  var sheet: Sheet? {
    didSet { if sheet != nil { app.holdPrePrompts() } }
  }
  var isNameEditPresented = false
  /// T2-Deleted / T2-EraseFailed: the Apple sign-in could not be removed (guideline 5.1.1(v)), so T2 shows how to
  /// remove it by hand in iPhone Settings. The account is deleted either way.
  private(set) var appleRevokeHint = false
  /// T2-DeleteConfirm after the Apple sheet was closed: offer "Delete without Apple confirmation" too. iOS may
  /// report a phone with no Apple Account (or with Sign in with Apple restricted) as a closed sheet, so without
  /// this second way the user could never delete (PR-4: deletion is never blocked).
  private(set) var appleSheetClosed = false

  init(
    app: AppModel, phase: Phase = .idle, appleRevokeHint: Bool = false,
    appleSheetClosed: Bool = false
  ) {
    self.app = app
    self.phase = phase
    self.appleRevokeHint = appleRevokeHint
    self.appleSheetClosed = appleSheetClosed
  }

  /// T2-SignedOut "Sign in to pair".
  func signInToPair() { sheet = .signIn }

  /// P2 finished: with an account (and its name) and no partner yet, the sheet continues to P3 (ON-5); otherwise it
  /// just closes.
  func signInFinished() {
    let named = app.isSignedIn && app.account?.displayName.isEmpty == false
    sheet = named && !app.hasPartner ? .invite : nil
  }

  /// The sheet has finished closing: an O7 pre-prompt queued by P3 is offered now (ON-7). Also runs when P2 is
  /// swapped for P3, where `sheet` is already set: then nothing happens.
  func sheetDismissed() {
    guard sheet == nil else { return }
    app.presentQueuedPrePrompt()
  }

  var variantID: String {
    switch phase {
    case .exporting: "T2-Exporting"
    case .deleteConfirm, .deleting: "T2-DeleteConfirm"
    case .deleted: "T2-Deleted"
    case .eraseFailed: "T2-EraseFailed"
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

  /// T2-DeleteConfirm: complete sentences (each translatable on its own). The server deletes at once (no grace
  /// period); my partner and the people I support are told; the on-device journal is erased too (PR-4, decision 6.2).
  var deleteMessage: String {
    var sentences = [
      String(
        localized:
          "Your account, pairing, requests and streak counts are deleted from our server right away."
      )
    ]
    if let partner = app.partnerName {
      sentences.append(String(localized: "\(partner) is told you left."))
      if app.isSupportingSomeone {
        sentences.append(String(localized: "People you support are told too."))
      }
    } else if app.isSupportingSomeone {
      sentences.append(String(localized: "People you support are told you left."))
    }
    if app.account?.method == .apple {
      sentences.append(
        String(
          localized:
            "You'll confirm with Sign in with Apple one more time, so we can also remove your Apple sign-in."
        ))
    }
    sentences.append(
      String(
        localized:
          """
          Your why, its photos and videos, reasons and urge answers are erased from this phone now. \
          Shields on this phone stay until you remove \(AppBrand.name).
          """
      ))
    return sentences.joined(separator: " ")
  }

  /// A failed delete (ending a pairing or the delete call): deleting is idempotent, so trying again is safe.
  static var deleteFailedMessage: String {
    String(localized: "Couldn't delete your account. Nothing was deleted yet. Try again.")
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

  func askDelete() {
    appleSheetClosed = false
    phase = .deleteConfirm
  }

  func cancelDelete() {
    appleSheetClosed = false
    phase = .idle
  }

  /// PR-4: deletion is never blocked (not by Lockdown, not by a lock period). Closing the Sign in with Apple sheet
  /// is the user backing out: T2-DeleteConfirm stays, nothing is deleted, no error. An Apple sign-in that could not
  /// be removed does not stop the deletion; T2-Deleted then shows the manual hint (guideline 5.1.1(v)). After a
  /// closed sheet T2-DeleteConfirm also offers `deleteWithoutApple()`, so a phone where the sheet can never finish
  /// can still delete.
  func delete() async { await delete(revokeApple: true) }

  /// T2-DeleteConfirm "Delete without Apple confirmation" (only after the Apple sheet was closed): deletes without
  /// the sheet; the Apple sign-in is not removed, so T2-Deleted shows the manual hint.
  func deleteWithoutApple() async { await delete(revokeApple: false) }

  private func delete(revokeApple: Bool) async {
    phase = .deleting
    do {
      let revocation = try await app.env.partner.deleteAccount(revokeApple: revokeApple)
      appleRevokeHint = revocation == .notConfirmed
      appleSheetClosed = false
      phase = await app.forgetAccountAndRecoveryCopies() ? .deleted : .eraseFailed
    } catch .cancelled {
      appleSheetClosed = true
      phase = .deleteConfirm
    } catch {
      phase = .error(Self.deleteFailedMessage)
    }
  }

  /// T2-DeleteConfirm after the Apple sheet was closed: explains the "Delete without Apple confirmation" button.
  static var appleSheetClosedMessage: String {
    String(
      localized:
        """
        The Apple confirmation didn't finish. You can still delete your account without it. Your Apple sign-in \
        then stays, and we'll show you how to remove it in iPhone Settings.
        """
    )
  }

  /// T2-Deleted / T2-EraseFailed: how to remove the Apple sign-in by hand (iPhone Settings path as of iOS 18).
  static var appleRevokeHintMessage: String {
    String(
      localized:
        """
        We couldn't remove your Apple sign-in. To do it yourself, open iPhone Settings, tap your name, then \
        Sign-In & Security, then Sign in with Apple, and stop using it for \(AppBrand.name).
        """
    )
  }

  /// T2-EraseFailed "Try again": only the erase on this phone (the account is already deleted and signed out).
  func retryErase() {
    guard phase == .eraseFailed else { return }
    if app.erasePrivateJournal() { phase = .deleted }
  }

  func acknowledge() {
    phase = .idle
    appleRevokeHint = false
  }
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

  /// T5-Failed "Try these:", numbered in the order shown. The re-pick step exists only when a module is failing
  /// (not when only Screen Time access is off), so the numbers are counted, never written into the text: the list
  /// read "1." then "3.". Never "restart the iPhone" (App Review 2.4.4).
  var failedSteps: [String] {
    var steps = [String(localized: "Check again")]
    if failedSlot != nil { steps.append(String(localized: "Re-pick \(failedName)'s apps")) }
    steps.append(String(localized: "Close \(AppBrand.name) and open it again"))
    return steps.enumerated().map { String(localized: "\($0.offset + 1). \($0.element)") }
  }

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
      await app.commit(module, targetsRemoved: selection.removed)
    }
    repickItem = nil
  }
}

/// T6 Protection off takeover (TA-1, TA-7, ST-5). No close button; "Not now" leads to M1-NoAccess.
@Observable
final class TakeoverStore {
  let app: AppModel
  /// X1 · Get help over T6. T6 is itself a root full-screen cover, and a second cover can't present from the root
  /// while it is up, so T6 presents its own (the same X1, the same context type, origin `.settings`).
  var helpContext: HelpContext?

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

  /// "Get help" from the takeover: presented by T6 itself (two full-screen covers can't stack on the root).
  func openHelp() { helpContext = HelpContext(origin: .settings) }

  func notNow() { app.dismissTakeover() }

  /// "Go to Home": M1 itself, also when T6 came up over a pushed page (Mac walk W-06: it stayed on Web blocking).
  func goHome() {
    app.showHome()
    app.dismissTakeover()
  }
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

  /// Example push as it would really arrive; a sample name stands in until there is a partner. A kind shows only with
  /// discreet mode off **and** my consent to show module kinds (PA-8 rule 11).
  var previewLine: String {
    let name = app.partnerName ?? String(localized: "Sam")
    return app.settings.discreetNotifications || !app.showsKindsToPartner
      ? String(localized: "Preview: “\(name) asks to unlock a module for 15 min”")
      : String(localized: "Preview: “\(name) asks to unlock Gaming for 15 min”")
  }

  func refresh() async { await app.refreshNotifications() }
  func turnOn() async { await app.requestNotifications() }
}

/// T7 "Erase notes and photos on this phone" (PR-4, decision 6.2): erases the private on-device journal with the
/// one erase function (`AppModel.erasePrivateJournal`). Works signed in or not and touches nothing on the server.
@Observable
final class EraseNotesStore {
  enum Phase: Equatable {
    /// T7-Default.
    case idle
    /// T7-EraseNotes: the destructive confirmation.
    case confirming
    /// T7-Erased.
    case erased
    /// T7-EraseFailed: the stored state could not be written (e.g. read while the phone was locked), so nothing was
    /// erased; the erase row stays to try again.
    case failed
  }

  let app: AppModel
  var phase: Phase
  /// T7 "Privacy policy" row (R2-3): shown only when the build carries a policy address
  /// (`PrivacyPolicyLink`, empty until R2-12 sets `UNGOON_PRIVACY_POLICY_URL`).
  let privacyPolicy: URL?

  init(app: AppModel, phase: Phase = .idle, privacyPolicy: URL? = PrivacyPolicyLink.current) {
    self.app = app
    self.phase = phase
    self.privacyPolicy = privacyPolicy
  }

  var variantID: String {
    switch phase {
    case .idle: "T7-Default"
    case .confirming: "T7-EraseNotes"
    case .erased: "T7-Erased"
    case .failed: "T7-EraseFailed"
    }
  }

  func askErase() { phase = .confirming }

  /// "Cancel" (or the sheet swiped away): nothing is erased.
  func cancel() {
    guard phase == .confirming else { return }
    phase = .idle
  }

  /// "Erase": only from the confirmation, so a stray call can never erase without it.
  func erase() {
    guard phase == .confirming else { return }
    phase = app.erasePrivateJournal() ? .erased : .failed
  }

  /// T7-Erased "OK".
  func acknowledge() { phase = .idle }
}

/// T7: what may leave the phone, generated from UngoonCore's PR-1 allowlist so it cannot drift.
enum PrivacyFacts {
  static var outboundFields: [String] { OutboundPayloadKeys.allowlist.sorted() }

  /// T7 "Gambling list" value (WB-3, wireframes T7-Default): "v1 · checked 5 Dec 2026" from the bundled list's
  /// header; "not available" when the file could not be read (the adapter logs why).
  static func gamblingListLine(
    _ list: BundledGamblingList.Loaded = BundledGamblingList.bundled,
    calendar: Calendar = .current
  ) -> String {
    guard let summary = list.summary else { return String(localized: "not available") }
    let checked = summary.checkedDay(in: calendar).map { Fmt.day($0, calendar) } ?? summary.checked
    return String(localized: "v\(summary.version) · checked \(checked)")
  }
}

#if DEBUG || DEBUG_TESTFLIGHT
  // TestFlight debug row (Improvement Round 1, shared conventions): never in an App Store build.
  extension SettingsStore {
    /// Settings > Debug is useful only with a Nudge module.
    var hasNudgeModule: Bool { app.enabledModules.contains { $0.level == .nudge } }

    /// "Opens left today = 0": uses up today's Nudge opens (X1-Shield-CapReached, S1-CapReached on the phone).
    func useAllNudgeOpensToday() { app.debugUseAllNudgeOpensToday() }

    /// "Check-in reminder after 2 min" needs what the real reminder needs (TA-3a): a partner and notifications.
    var canScheduleCheckInReminderSoon: Bool {
      app.hasPartner && app.notificationPermission == .allowed
    }

    /// "Check-in reminder after 2 min" (TA-3a, Step 2 device check 7).
    func scheduleCheckInReminderSoon() async { await app.debugScheduleCheckInReminderSoon() }

    /// "Block-screen style" Hearth · B · C · Plain (Step 5, 06 Wireframes §2.2 "Debug switch"): which style the block
    /// screens use. Read and written straight through to the App Group (`debug.shieldStyleVariant`);
    /// binding-friendly for the Picker.
    var shieldStyleVariant: ShieldStyleVariant {
      get { app.debugShieldStyleVariant }
      set { app.debugShieldStyleVariant = newValue }
    }

    /// The Picker's options, in order: Hearth · B · C · Plain.
    static let shieldStyleOptions: [ShieldStyleVariant] = [.hearth, .b, .c, .plain]

    /// The Picker label. Verbatim (owner testing only, not translated).
    static func shieldStyleLabel(_ variant: ShieldStyleVariant) -> String {
      ShieldPreviewContent.variantLabel(variant)
    }

    /// "Token expiries" (B1 device check): how many expiry messages arrived, and the newest few as
    /// "5 Dec 2026, 14:03 · 2 refreshed · 0 re-pick". Counts and dates only, never a token or module (D7).
    var tokenExpirySummary: String {
      let log = app.tokenExpiryLog
      guard let last = log.last else { return "Token expiries: none yet" }
      return "Token expiries: \(log.total) · last \(Fmt.dayTime(last.at, app.calendar))"
    }

    /// The newest entries first (at most `limit`).
    func tokenExpiryLines(limit: Int = 5) -> [String] {
      app.tokenExpiryLog.entries.suffix(limit).reversed().map {
        "\(Fmt.dayTime($0.at, app.calendar)) · \($0.refreshed) refreshed · \($0.needsRepick) re-pick"
          + ($0.dailyCheck == true ? " · daily check" : "")
      }
    }
  }
#endif
