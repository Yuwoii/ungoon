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
}

/// M1-UnpairedCard (PA-5): the sentence and, after a "Got it" that did not reach the server, the reason.
struct UnpairedCardModel: Identifiable, Equatable {
  let id: UUID
  let sentence: String
  var errorText: String?
}

/// M1 Home.
@Observable
final class HomeStore {
  enum Variant: String {
    case empty = "M1-Empty"
    case protected = "M1-Protected"
    case repaired = "M1-Repaired"
    case notProtected = "M1-NotProtected"
    case needsRepick = "M1-NeedsRepick"
    case noAccess = "M1-NoAccess"
  }

  let app: AppModel
  var isAddPresented = false
  var repickItem: SlotItem?
  var isAuthorizationPresented = false

  init(app: AppModel) { self.app = app }

  var variant: Variant {
    if app.authorization != .approved { return .noAccess }
    if app.modules.isEmpty { return .empty }
    if firstSlot(with: .notProtected) != nil { return .notProtected }
    if firstSlot(with: .needsRepick) != nil { return .needsRepick }
    if app.activeRepairNotice != nil { return .repaired }
    return .protected
  }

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
        detail: detail(for: module, status: status))
    }
  }

  private func firstSlot(with status: ProtectionStatus) -> ModuleSlot? {
    app.homeModules.first { app.protection(for: $0) == status }?.id
  }

  /// "locked until 3 Mar", "18 of 30 min left", "4 of 10 opens used".
  private func detail(for module: Module, status: ProtectionStatus) -> String? {
    guard module.isEnabled, status != .needsAccess else { return nil }
    let runtime = app.runtime(for: module.id)
    switch module.level {
    case .lockdown:
      guard module.hasActiveLockPeriod(at: app.now), let end = module.lockPeriod?.end else {
        return nil
      }
      return String(localized: "Locked until \(Fmt.day(end, app.calendar))")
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

  /// One card at a time, the newest first; nil when signed out or when there is nothing to tell.
  var unpairedCard: UnpairedCardModel? {
    guard let notice = app.unpairedNotice else { return nil }
    let when = Fmt.dayTime(notice.occurredAt, app.calendar)
    return UnpairedCardModel(
      id: notice.id,
      sentence: String(
        localized:
          """
          \(notice.counterpartName) unpaired from you on \(when). You no longer see their modules or \
          alerts.
          """
      ),
      errorText: app.noticeDismissError.map { PartnerErrorText.message($0, calendar: app.calendar) }
    )
  }

  /// Home loaded (FL-09 step 11a "the next time Home loads").
  func load() async { await app.loadPartnerNotices() }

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

  func openSOS() { app.openSOS() }

  /// S5: a Commit-reason / Nudge-pause hand-off opens that module's M2 (S6 builds on it in Phase 1).
  var handoffDetail: SlotItem? {
    get { app.handoffSlot.map(SlotItem.init) }
    set { if newValue == nil { app.clearHandoff() } }
  }

  func dismissRepairBanner() { app.dismissRepairNotice() }

  /// M1-NoAccess "Turn back on": never approved → O2 prompt (no tamper event); revoked → T6 (TA-7).
  func turnBackOn() {
    if app.everApproved {
      app.isTakeoverPresented = true
    } else {
      isAuthorizationPresented = true
    }
  }

  func repick() { repickItem = bannerSlot.map(SlotItem.init) }

  /// MO-7: re-picking only adds targets back (a strengthening), so the gate is normally `applyNow`.
  func saveRepick(_ selection: PickerSelection) async {
    guard let slot = repickItem?.slot, var module = app.modules[slot] else { return }
    module.targets = ShieldTargetSet(opaque: selection.opaque, counts: selection.counts)
    if case .applyNow = app.gate(for: module, targetsRemoved: selection.removed) {
      await app.commit(module)
    }
    repickItem = nil
  }
}

/// "(+) Add module" (M1, O4 "+ Custom"): a preset that isn't set up yet, or the next Custom slot with an on-device
/// label (MO-4).
@Observable
final class AddModuleStore {
  let app: AppModel
  var customLabel = ""
  var addedSlot: ModuleSlot?
  var lockPeriodNeeded: ModuleSlot?

  init(app: AppModel) { self.app = app }

  var availablePresets: [ModuleSlot] { ModuleSlot.presets.filter { app.modules[$0] == nil } }
  var canAddCustom: Bool { app.nextCustomSlot != nil }

  var isLabelValid: Bool {
    RuleConstants.customLabelLength.contains(
      customLabel.trimmingCharacters(in: .whitespacesAndNewlines).count)
  }

  /// Adds the module at its D5 default level. If Lockdown needs a lock period first (LV-12), it is added **off**
  /// and the detail screen asks for a lock period or a lower level.
  func add(_ slot: ModuleSlot) async {
    var module = Module.withDefaults(slot)
    if slot.kind == .custom {
      module.customLabel = customLabel.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    if case .rejected(.lockdownWithoutPartnerNeedsLockPeriod) = app.gate(for: module) {
      module.isEnabled = false
      lockPeriodNeeded = slot
    }
    app.setUpModules([module])
    await app.commit(module)
    addedSlot = slot
  }

  func addCustom() async {
    guard let slot = app.nextCustomSlot, isLabelValid else { return }
    await add(slot)
  }
}
