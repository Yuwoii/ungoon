import Foundation
import Observation
import UngoonCore

/// O1–O6 onboarding. No network calls (ON-4); no account. Default levels come from UngoonCore (D5, ON-6).
@Observable
final class OnboardingStore {
  enum Step: Equatable {
    case explainer
    case authorization
    case denied
    case resume
    case modules
    case why
    case applying
    case result
  }

  enum ApplyState: Equatable {
    /// `needsTargets`: switched on with nothing picked. Not an iOS failure (FL-01 step 7: such a module can be
    /// finished later), so "Try again" does not apply to it; the fix is to pick.
    case waiting, checking, applied, failed, needsTargets
  }

  let app: AppModel
  var step: Step
  var page = 0
  var drafts: [ModuleSlot: Module]
  var pickerItem: SlotItem?
  var lockItem: SlotItem?
  var isLockDialogPresented = false
  var customLabel = ""
  var isAddingCustom = false
  var whyDraft = ""
  var applyStates: [ModuleSlot: ApplyState] = [:]
  /// True while `applyAll()` runs (applies, then the self-check).
  private(set) var isApplyInFlight = false

  static let pageCount = 3

  init(app: AppModel, step: Step = .explainer) {
    self.app = app
    self.step = step
    var drafts: [ModuleSlot: Module] = [:]
    for slot in ModuleSlot.presets {
      var module = app.modules[slot] ?? .withDefaults(slot)
      if app.modules[slot] == nil { module.isEnabled = false }
      drafts[slot] = module
    }
    for slot in ModuleSlot.customSlots {
      if let module = app.modules[slot] { drafts[slot] = module }
    }
    self.drafts = drafts
  }

  // MARK: O1

  func next() {
    if page < Self.pageCount - 1 { page += 1 } else { step = .authorization }
  }

  /// ⚙ Skip jumps to Page 3, so the honesty page is never skipped.
  func skip() { page = Self.pageCount - 1 }

  // MARK: O2 / O3

  func authorizationFinished(_ status: ScreenTimeAuthorization) {
    step = status == .approved ? .modules : .denied
  }

  func retryAuthorization() { step = .authorization }

  func continueWithoutBlocking() { step = .modules }

  /// O3-Resume: access turned on in Settings, detected on return to the foreground (ON-3).
  func recheckAccess() async {
    await app.checkAuthorization()
    if step == .denied, app.authorization == .approved { step = .resume }
  }

  // MARK: O4

  var hasAccess: Bool { app.authorization == .approved }
  var orderedSlots: [ModuleSlot] { drafts.keys.sorted() }
  var enabledDrafts: [Module] { orderedSlots.compactMap { drafts[$0] }.filter(\.isEnabled) }

  var o4VariantID: String {
    if !hasAccess { return "O4-NoAccess" }
    if orderedSlots.contains(where: needsLockPeriod) { return "O4-NeedsLockPeriod" }
    return "O4-Default"
  }

  /// LV-12 via ChangePolicy (no partner during onboarding).
  func needsLockPeriod(_ slot: ModuleSlot) -> Bool {
    guard let draft = drafts[slot], draft.isEnabled else { return false }
    if case .rejected(.lockdownWithoutPartnerNeedsLockPeriod) = app.gate(for: draft) { return true }
    return false
  }

  var canProtect: Bool {
    guard hasAccess else { return true }
    return !enabledDrafts.isEmpty && !orderedSlots.contains(where: needsLockPeriod)
  }

  func setEnabled(_ slot: ModuleSlot, _ isOn: Bool) {
    drafts[slot]?.isEnabled = isOn
  }

  /// O4 toggle binding.
  subscript(enabled slot: ModuleSlot) -> Bool {
    get { drafts[slot]?.isEnabled ?? false }
    set { setEnabled(slot, newValue) }
  }

  /// O4-NeedsLockPeriod "Lower": Lockdown → Commit.
  func lower(_ slot: ModuleSlot) {
    drafts[slot]?.level = .commit
  }

  func askLockPeriod(_ slot: ModuleSlot) {
    lockItem = SlotItem(slot: slot)
    isLockDialogPresented = true
  }

  /// O4-NeedsLockPeriod "Set lock period": preset days from now (LV-8 bounds from UngoonCore).
  func setLockPeriod(_ slot: ModuleSlot, days: Int) {
    guard let period = try? LockPeriod.make(start: app.now, days: days, calendar: app.calendar)
    else { return }
    drafts[slot]?.lockPeriod = period
    lockItem = nil
  }

  func savePick(_ selection: PickerSelection) {
    guard let slot = pickerItem?.slot else { return }
    drafts[slot]?.targets = ShieldTargetSet(opaque: selection.opaque, counts: selection.counts)
    pickerItem = nil
    // O6-Partial re-pick: the module already exists, so update it before retrying.
    if step == .result, let module = drafts[slot] { app.setUpModules([module]) }
  }

  func targetsLine(_ module: Module) -> String {
    if module.targets.counts.isEmpty, module.webFilter.isActive {
      return String(localized: "Web filter on · 0 apps")
    }
    if module.targets.counts.isEmpty { return String(localized: "Pick apps") }
    return TargetText.counts(module.targets.counts)
  }

  var canAddCustom: Bool { ModuleSlot.customSlots.contains { drafts[$0] == nil } }

  func addCustom() {
    let label = customLabel.trimmingCharacters(in: .whitespacesAndNewlines)
    guard RuleConstants.customLabelLength.contains(label.count),
      let slot = ModuleSlot.customSlots.first(where: { drafts[$0] == nil })
    else { return }
    drafts[slot] = Module(id: slot, customLabel: label)
    customLabel = ""
    isAddingCustom = false
  }

  var protectTitle: String {
    if !hasAccess { return String(localized: "Continue") }
    if enabledDrafts.isEmpty { return String(localized: "Turn on at least one") }
    return String(localized: "Protect \(enabledDrafts.count) modules")
  }

  func protect() { step = .why }

  // MARK: O5

  var whyCount: Int { whyDraft.count }
  var isWhyTooLong: Bool { whyDraft.count > AppModel.whyLimit }

  func saveWhy() async {
    guard !isWhyTooLong else { return }
    app.setWhy(whyDraft)
    await startApplying()
  }

  func skipWhy() async { await startApplying() }

  // MARK: O6

  private func startApplying() async {
    let enabled = enabledDrafts
    app.setUpModules(
      orderedSlots.compactMap { drafts[$0] }.filter { $0.isEnabled || app.modules[$0.id] != nil })
    guard hasAccess, !enabled.isEmpty else {
      finish()
      return
    }
    step = .applying
    applyStates = Dictionary(uniqueKeysWithValues: enabled.map { ($0.id, ApplyState.waiting) })
    await applyAll()
  }

  func applyAll() async {
    guard !isApplyInFlight else { return }
    isApplyInFlight = true
    defer { isApplyInFlight = false }
    for module in enabledDrafts {
      applyStates[module.id] = .checking
      let didApply = await app.applyShield(for: module.id)
      applyStates[module.id] = didApply ? .applied : .failed
    }
    // The self-check re-applies what is missing (TA-5), so its verdict is final for each row.
    await app.runSelfCheck(reportRepairs: false)
    for module in enabledDrafts {
      let status = app.modules[module.id].map(app.protection(for:)) ?? .off
      applyStates[module.id] =
        status == .noTargets ? .needsTargets : status.isFailing ? .failed : .applied
    }
    step = .result
  }

  /// True from the first apply until the self-check has given its verdict, on the first run and on every retry
  /// ("Try again", or after picking on O6-Partial, where `step` stays `.result`).
  var isApplying: Bool {
    step == .applying || isApplyInFlight
      || applyStates.values.contains { $0 == .waiting || $0 == .checking }
  }
  /// O6-Protected ("You're protected." + "Go to Home") is a verdict: never shown while anything is still
  /// being applied or checked.
  var showsProtectedResult: Bool { !isApplying && unprotectedSlots.isEmpty }

  /// Modules whose shield iOS did not put in place (TA-5). "Try again" and "Re-pick" are for these.
  var failedSlots: [ModuleSlot] { applyStates.filter { $0.value == .failed }.keys.sorted() }
  /// Modules switched on with nothing picked: nothing to shield yet, and nothing iOS did wrong.
  var unpickedSlots: [ModuleSlot] {
    applyStates.filter { $0.value == .needsTargets }.keys.sorted()
  }
  /// Everything the O6-Partial banner counts.
  var unprotectedSlots: [ModuleSlot] { (failedSlots + unpickedSlots).sorted() }
  var resultVariantID: String {
    if isApplying { return "O6-Applying" }
    return unprotectedSlots.isEmpty ? "O6-Protected" : "O6-Partial"
  }

  func name(_ slot: ModuleSlot) -> String {
    drafts[slot].map(ModuleText.name) ?? ModuleText.partnerFacingName(slot)
  }

  /// O6-Partial "Re-pick X apps": opens M3 for the first failed module.
  func repickFailed() { pickerItem = failedSlots.first.map(SlotItem.init) }

  /// O6-Partial "Pick X apps": opens M3 for the first module with nothing picked.
  func pickUnpicked() { pickerItem = unpickedSlots.first.map(SlotItem.init) }

  func retryFailed() async {
    for slot in failedSlots { applyStates[slot] = .waiting }
    await applyAll()
  }

  /// Done: Home. No notification pre-prompt here: on iOS 26.5+ "Get help" opens Ungoon directly, so
  /// O7-ShieldHandoff is dropped (05 User Flows G5, Wireframes O7-ShieldHandoff; it returns only with slice F).
  func finish() {
    app.completeOnboarding()
  }
}
