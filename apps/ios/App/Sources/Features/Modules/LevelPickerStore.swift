import Foundation
import Observation
import UngoonCore

/// M4 Level picker. The outcome of a choice comes from `ChangePolicy` via `AppModel.gate` (LV-9 … LV-12).
/// Two uses: editing a saved module (M2), and setting up a new one in the add-module flow (FL-01b step 2,
/// `isSetup`), where nothing is saved yet and the chosen version is handed back.
@Observable
final class LevelPickerStore {
  enum Outcome: Equatable {
    /// Setup (FL-01b): the chosen level can be set up as it is ("Continue").
    case setUp
    /// Same level as now.
    case keep
    /// LV-9: stricter → immediate.
    case stricterNow
    /// LV-12: Lockdown without a partner needs a lock period first.
    case needsLockPeriod
    /// LV-10: less strict → M7 at the current level's gate.
    case weakening(ChangeGate)
    /// LV-8: an active lock period blocks the change.
    case blocked(String)
  }

  enum Variant: String {
    case `default` = "M4-Default"
    case needsLockPeriod = "M4-NeedsLockPeriod"
    case weakening = "M4-Weakening"
  }

  /// M4-NeedsLockPeriod (LV-12, 2026-12-05): Lockdown without a partner offers exactly these, in this order.
  enum LockPeriodChoice: CaseIterable, Hashable {
    /// → P1 (FL-09); in setup nothing is saved.
    case addPartnerFirst
    /// → M6-Choose.
    case setLockPeriod
    /// Continue at Commit (in setup not a weakening: nothing is applied yet).
    case lowerToCommit
  }

  let app: AppModel
  let current: Module
  var selected: Level
  /// FL-01b: a module that is not saved yet (`current` is the draft with the brief's default level).
  let isSetup: Bool

  init(app: AppModel, module: Module, selected: Level? = nil) {
    self.app = app
    current = module
    self.selected = selected ?? module.level
    isSetup = false
  }

  /// Setup (FL-01b step 2): the draft is gated as "off → on", like every new module.
  init(app: AppModel, draft: Module, selected: Level? = nil) {
    self.app = app
    current = draft
    self.selected = selected ?? draft.level
    isSetup = true
  }

  var proposed: Module {
    var module = current
    module.level = selected
    return module
  }

  var outcome: Outcome {
    if isSetup {
      switch app.gate(for: proposed) {
      case .rejected(.lockdownWithoutPartnerNeedsLockPeriod): return .needsLockPeriod
      case .rejected(let error):
        return .blocked(RuleErrorText.message(error, calendar: app.calendar))
      default: return .setUp
      }
    }
    if selected == current.level { return .keep }
    switch app.gate(for: proposed) {
    case .applyNow: return .stricterNow
    case .rejected(.lockdownWithoutPartnerNeedsLockPeriod): return .needsLockPeriod
    case .rejected(let error): return .blocked(RuleErrorText.message(error, calendar: app.calendar))
    case let gate: return .weakening(gate)
    }
  }

  var variant: Variant {
    switch outcome {
    case .needsLockPeriod: .needsLockPeriod
    case .weakening: .weakening
    default: .default
    }
  }

  /// M4-NeedsLockPeriod: the three choices; none when a partner exists (the state never shows then).
  var lockPeriodChoices: [LockPeriodChoice] {
    outcome == .needsLockPeriod ? LockPeriodChoice.allCases : []
  }

  /// "Lower to Commit".
  func lowerToCommit() { selected = .commit }

  var weakeningRequest: WeakeningRequest? {
    guard case .weakening(let gate) = outcome else { return nil }
    return WeakeningRequest(current: current, proposed: proposed, gate: gate)
  }

  /// "At Commit that means a wait and a typed reason first." (the current level's price, LV-10).
  var weakeningPrice: String {
    switch current.level {
    case .nudge: String(localized: "At Pause first that means a short pause.")
    case .commit: String(localized: "At Commit that means a wait and a typed reason first.")
    case .lockdown:
      if app.hasPartner {
        String(localized: "At Lockdown that means your partner says yes, or a 24-hour wait.")
      } else {
        String(localized: "At Lockdown without a partner that means a 24-hour wait.")
      }
    }
  }

  func applyStricter() async {
    guard outcome == .stricterNow else { return }
    await app.commit(proposed)
  }
}
