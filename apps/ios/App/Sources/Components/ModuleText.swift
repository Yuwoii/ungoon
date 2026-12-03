import Foundation
import UngoonCore

/// Names, symbols and one-line explanations for modules and levels. Device-facing names may use a Custom label
/// (MO-4); partner-facing names never do (PA-4: "Custom 1").
enum ModuleText {
  static func kindName(_ kind: ModuleKind) -> String {
    switch kind {
    case .social: String(localized: "Social")
    case .gaming: String(localized: "Gaming")
    case .gambling: String(localized: "Gambling")
    case .porn: String(localized: "Porn")
    case .custom: String(localized: "Custom")
    }
  }

  /// On this phone only.
  static func name(_ module: Module) -> String {
    if let label = module.customLabel, !label.isEmpty { return label }
    return partnerFacingName(module.id)
  }

  /// What partners, pushes and the backend may show: the kind, or "Custom 1…3".
  static func partnerFacingName(_ slot: ModuleSlot) -> String {
    switch slot {
    case .custom1: String(localized: "Custom 1")
    case .custom2: String(localized: "Custom 2")
    case .custom3: String(localized: "Custom 3")
    default: kindName(slot.kind)
    }
  }

  static func symbol(_ kind: ModuleKind) -> String {
    switch kind {
    case .social: "bubble.left.and.bubble.right"
    case .gaming: "gamecontroller"
    case .gambling: "suit.spade"
    case .porn: "eye.slash"
    case .custom: "square.grid.2x2"
    }
  }

  static func levelName(_ level: Level) -> String {
    switch level {
    case .nudge: String(localized: "Nudge")
    case .commit: String(localized: "Commit")
    case .lockdown: String(localized: "Lockdown")
    }
  }

  /// M4 card sentences (numbers from the module's own settings).
  static func levelSummary(_ level: Level, module: Module) -> String {
    switch level {
    case .nudge:
      let cap = String(module.nudge.openCap)
      return String(localized: "A pause, then you choose. Up to \(cap) opens a day.")
    case .commit:
      let minutes = String(module.commit.allowanceMinutes)
      return String(localized: "A wait that grows, a typed reason, \(minutes) min a day.")
    case .lockdown:
      return String(localized: "No way in except your partner or the end of a lock period.")
    }
  }

  static func levelSymbol(_ level: Level) -> String {
    switch level {
    case .nudge: "hand.raised"
    case .commit: "hourglass"
    case .lockdown: "lock.fill"
    }
  }
}
