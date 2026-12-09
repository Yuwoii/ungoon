import Foundation
import UngoonCore

/// A weakening waiting for its gate (M7): the current and proposed module, the gate UngoonCore chose, and what to do
/// once the gate is passed.
struct WeakeningRequest: Identifiable, Equatable {
  enum Action: Equatable {
    /// Apply `proposed`.
    case apply
    /// MO-5: delete the module (the gate is the "turn off" gate).
    case delete
    /// Step 7: remove an own site that is in the Safari list only. `current` is the module as if it held the
    /// site, `proposed` the module as it is (`AppModel.ownSiteRemoval`). The site stays in this value on the
    /// phone: the partner side gets the weakening code only (D7). At Lockdown the removal waits like every
    /// weakening (LV-11) and `AppModel` applies it later.
    case removeSafariOnlySite(String)
  }

  let id = UUID()
  let current: Module
  let proposed: Module
  let gate: ChangeGate
  var action: Action = .apply

  var name: String { ModuleText.name(current) }

  /// "Gaming: Commit → Nudge", "Social: 10 → 20 opens a day", "Turn off Gaming" (M7 summary line).
  var summary: String {
    if action == .delete { return String(localized: "Delete \(name)") }
    if proposed.level != current.level {
      let from = ModuleText.levelName(current.level)
      let to = ModuleText.levelName(proposed.level)
      return String(localized: "\(name): \(from) → \(to)")
    }
    if current.isEnabled && !proposed.isEnabled { return String(localized: "Turn off \(name)") }
    if proposed.nudge.openCap != current.nudge.openCap {
      let from = String(current.nudge.openCap)
      return String(localized: "\(name): \(from) → \(proposed.nudge.openCap) opens a day")
    }
    let web = ModuleEditClassifier.classify(from: current, to: proposed).weakenings
    if web.contains(.webFilterOff) {
      return String(localized: "\(name): web filter off")
    }
    if web.contains(.removeCustomDomain) {
      return String(localized: "\(name): remove one of your own sites")
    }
    if proposed.targets != current.targets {
      return String(localized: "\(name): fewer apps and sites")
    }
    return String(localized: "\(name): less strict settings")
  }
}

/// Copy for gate rejections (RuleError → plain words; raw codes never shown).
enum RuleErrorText {
  static func message(_ error: RuleError, calendar: Calendar) -> String {
    switch error {
    case .lockPeriodActive(let until):
      String(
        localized: "Locked until \(Fmt.dayTime(until, calendar)). Making it stricter still works.")
    case .lockPeriodCannotBeShortened:
      String(localized: "A lock period can't be shortened or ended early.")
    case .lockdownWithoutPartnerNeedsLockPeriod:
      String(localized: "You have no partner, so Lockdown needs a lock period (1 day to 1 year).")
    case .tokenLimitExceeded:
      TargetText.capRule
    default:
      String(localized: "That change isn't possible right now.")
    }
  }
}
