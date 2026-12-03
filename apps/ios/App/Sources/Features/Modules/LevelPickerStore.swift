import Foundation
import Observation
import UngoonCore

/// M4 Level picker. The outcome of a choice comes from `ChangePolicy` via `AppModel.gate` (LV-9 … LV-12).
@Observable
final class LevelPickerStore {
  enum Outcome: Equatable {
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

  let app: AppModel
  let current: Module
  var selected: Level

  init(app: AppModel, module: Module, selected: Level? = nil) {
    self.app = app
    current = module
    self.selected = selected ?? module.level
  }

  var proposed: Module {
    var module = current
    module.level = selected
    return module
  }

  var outcome: Outcome {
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

  var weakeningRequest: WeakeningRequest? {
    guard case .weakening(let gate) = outcome else { return nil }
    return WeakeningRequest(current: current, proposed: proposed, gate: gate)
  }

  /// "At Commit that means a wait and a typed reason first." (the current level's price, LV-10).
  var weakeningPrice: String {
    switch current.level {
    case .nudge: String(localized: "At Nudge that means a short pause first.")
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
