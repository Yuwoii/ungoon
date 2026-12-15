import Foundation
import Observation
import UngoonCore

/// FL-01b · First protection (just in time), and every later "add a module": kind → level (M4, with
/// M4-NeedsLockPeriod's three choices when Lockdown has no partner) → the Screen Time gate → M3 → apply + self-check
/// (`FirstProtectionApplyStore`). Entries: "Protect your first app", "+", "Set up ›" (M1-Supporter) and "Allow…"
/// (M1-NeedsAccess).
///
/// Saving rules: nothing is saved before targets are picked. "Don't Allow" saves the module **disabled** ("needs
/// access", M1-NeedsAccess) as soon as O3-Denied appears, so the choice survives iOS ending the app while the user is
/// in Settings. Swiping the pre-alert away (`.cancelled`), an O2-Error before any denial, cancelling the picker of a
/// new module or "Add a partner first" save nothing.
@Observable
final class AddModuleFlowStore {
  /// The step shown in the flow's one sheet over Home. M1 presents that sheet while `screen != nil` and switches the
  /// step inside it, so a step change never closes and reopens the sheet; the gate is one of the steps, so only one
  /// sheet modifier presents.
  enum Screen: String, Identifiable, Equatable {
    case kind, level, lockPeriod, access, picker, applying
    var id: String { rawValue }
  }

  let app: AppModel
  let gate: ScreenTimeAccessGate
  /// nil = closed. Set to nil by a swipe: on the gate's sheet that answers the gate (`.cancelled` from the
  /// pre-alert); on every other step the flow simply ends, nothing saved.
  var screen: Screen? {
    didSet {
      if oldValue == .access, screen == nil { gate.sheetDismissed() }
      if (oldValue == nil) != (screen == nil) { app.isAddModuleFlowOpen = screen != nil }
    }
  }
  private(set) var draft: Module?
  private(set) var levelStore: LevelPickerStore?
  private(set) var lockStore: LockPeriodStore?
  private(set) var pickerStore: TargetPickerStore?
  private(set) var applyStore: FirstProtectionApplyStore?
  var customLabel = ""

  init(app: AppModel, gate: ScreenTimeAccessGate) {
    self.app = app
    self.gate = gate
  }

  // MARK: Kind (the "+" sheet)

  var availablePresets: [ModuleSlot] { ModuleSlot.presets.filter { app.modules[$0] == nil } }
  var canAddCustom: Bool { app.nextCustomSlot != nil }

  /// What the partner will see for the next Custom module ("Custom 2" when Custom 1 is taken; PA-4, MO-4), for the
  /// "+" sheet's privacy footer. "Custom 1" when none is free: the Custom section is hidden then.
  var nextCustomPartnerName: String {
    ModuleText.partnerFacingName(app.nextCustomSlot ?? .custom1)
  }

  /// The Custom section's privacy footer. "Your partner sees …" only while that is true: with my consent for the
  /// kind Custom (PA-8 rule 11).
  var customNameNote: String {
    guard app.showsKindsToPartner, app.partnerConsent.covers([.custom]) else {
      return String(localized: "The name is never sent to \(AppBrand.name).")
    }
    return String(
      localized:
        "The name is never sent to \(AppBrand.name). Your partner sees “\(nextCustomPartnerName)”.")
  }

  /// The sheet has finished closing: a new kind is asked about now (P10-NewKind).
  func sheetDismissed() {
    guard screen == nil else { return }
    app.offerPartnerConsent()
  }

  var isLabelValid: Bool {
    RuleConstants.customLabelLength.contains(
      customLabel.trimmingCharacters(in: .whitespacesAndNewlines).count)
  }

  /// "Protect your first app", "+", "Set up ›".
  func start() {
    reset()
    screen = .kind
  }

  /// A kind was picked: M4 with the brief's default level (D5).
  func choose(_ slot: ModuleSlot) {
    var module = Module.withDefaults(slot)
    if slot.kind == .custom {
      module.customLabel = customLabel.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    draft = module
    levelStore = LevelPickerStore(app: app, draft: module)
    screen = .level
  }

  func chooseCustom() {
    guard let slot = app.nextCustomSlot, isLabelValid else { return }
    choose(slot)
  }

  // MARK: Level (M4) and lock period (M6)

  /// M4 "Continue": the level is set up as chosen.
  func levelChosen(_ module: Module) async {
    draft = module
    await continueToAccess()
  }

  /// M4-NeedsLockPeriod "Lower to Commit": continues at Commit.
  func lowerToCommit() async {
    guard var module = draft else { return }
    module.level = .commit
    levelStore?.lowerToCommit()
    await levelChosen(module)
  }

  /// M4-NeedsLockPeriod "Add a partner first": nothing is saved; P1 opens (FL-09).
  func addPartnerFirst() {
    reset()
    screen = nil
    app.selectedTab = .partner
  }

  /// M4-NeedsLockPeriod "Set a lock period": M6-Choose for the draft (nothing saved yet).
  func setLockPeriod() {
    guard var module = draft else { return }
    module.level = .lockdown
    lockStore = LockPeriodStore(app: app, draft: module) { [weak self] locked in
      await self?.levelChosen(locked)
    }
    screen = .lockPeriod
  }

  // MARK: Gate → picker

  /// The gate (FL-01b steps 4–6). Approved → M3 (without the pre-alert when access was already on). Not approved →
  /// saved disabled as "needs access" the moment O3-Denied appears; the later answers only close the sheet or, once
  /// access is on (O3-Resume, "Try again"), open M3 for the saved waiting module. Error or swipe before any denial →
  /// nothing saved.
  func continueToAccess() async {
    guard let module = draft else { return }
    if gate.needsPrompt { screen = .access }
    let outcome = await gate.requestJustInTime(
      moduleName: ModuleText.name(module),
      onDenied: { [weak self] in self?.saveNeedingAccess(module) })
    switch outcome {
    case .approved:
      openPicker(for: module)
    case .denied, .error, .cancelled:
      close()
    }
  }

  /// M1-NeedsAccess "Allow…": the same gate; once approved the module that waited opens in M3 (like O3-Resume).
  func allowAccess() async {
    reset()
    guard let waiting = waitingModule else {
      if gate.needsPrompt { screen = .access }
      _ = await gate.requestJustInTime()
      close()
      return
    }
    draft = waiting
    await continueToAccess()
  }

  /// The module saved by "Don't Allow" that still waits for access (`AppModel.awaitingAccess`, an explicit marker:
  /// a module that is merely off with nothing picked is never guessed to be waiting).
  var waitingModule: Module? {
    app.awaitingAccess.sorted().lazy.compactMap { self.app.modules[$0] }.first
  }

  private func openPicker(for module: Module) {
    pickerStore = TargetPickerStore(
      moduleName: ModuleText.name(module), kind: module.id.kind, webFilter: module.webFilter,
      targets: module.targets)
    screen = .picker
  }

  /// "Don't Allow": the choice is kept, switched off (no shield can exist without access) and marked as waiting. A
  /// module that is already saved (the waiting one, "Allow…") is left as it is.
  private func saveNeedingAccess(_ module: Module) {
    app.saveAwaitingAccess(module)
  }

  // MARK: M3 → O6

  /// M3 Cancel: nothing new saved (a module that waited for access keeps waiting).
  func pickerCancelled() { close() }

  /// M3 Done: only now is the module saved (on, with its picks), then applied and checked.
  func picked(_ selection: PickerSelection) async {
    guard var module = draft else { return }
    module.targets = ShieldTargetSet(opaque: selection.opaque, counts: selection.counts)
    module.isEnabled = true
    let apply = FirstProtectionApplyStore(
      app: app, module: module, targetsRemoved: selection.removed)
    applyStore = apply
    screen = .applying
    await apply.run()
  }

  /// O6 "Go to Home". WB-7 (build 8): a Porn or Gambling module added next to existing ones opens on M2 with the
  /// Safari setup offered there. Never for the first module (FL-01, the onboarding's first protection).
  func finish() {
    if let slot = draft?.id, app.onboardingComplete, app.modules[slot]?.isEnabled == true,
      slot.kind == .porn || slot.kind == .gambling, app.modules.count > 1
    {
      app.offerSafariSetup(on: slot)
    }
    close()
  }

  // MARK: Helpers

  private func close() {
    screen = nil
    reset()
  }

  private func reset() {
    draft = nil
    levelStore = nil
    lockStore = nil
    pickerStore = nil
    applyStore = nil
    customLabel = ""
  }
}
