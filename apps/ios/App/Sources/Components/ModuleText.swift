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

  /// PA-8: "a module" when the module is not shared. Only for sentences whose German reads right with "ein Modul".
  static func partnerFacingName(_ slot: ModuleSlot?) -> String {
    slot.map { partnerFacingName($0) } ?? String(localized: "a module")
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
    // Issue 11 §4: the user-facing name of `Level.nudge` is "Pause first"; the code name and raw value stay `nudge`.
    case .nudge: String(localized: "Pause first")
    case .commit: String(localized: "Commit")
    case .lockdown: String(localized: "Lockdown")
    }
  }

  /// The one line shown under the level name wherever a level is picked or shown (issue 11 §4).
  static func levelDescription(_ level: Level) -> String {
    switch level {
    case .nudge: String(localized: "Opens after a short pause.")
    case .commit: String(localized: "Wait and write a reason to open.")
    case .lockdown: String(localized: "Only your partner or a set date can open it.")
    }
  }

  /// "Commit. Wait and write a reason to open.": name and description as one VoiceOver phrase.
  static func levelSpoken(_ level: Level) -> String {
    "\(levelName(level)). \(levelDescription(level))"
  }

  /// M4 card sentences (numbers from the module's own settings).
  static func levelSummary(_ level: Level, module: Module) -> String {
    switch level {
    case .nudge:
      let cap = module.nudge.openCap
      return String(localized: "A pause, then you choose. Up to \(cap) opens a day.")
    case .commit:
      let minutes = String(module.commit.allowanceMinutes)
      return String(localized: "A wait that grows, a typed reason, \(minutes) min of opens a day.")
    case .lockdown:
      return String(localized: "No way in except your partner or the end of a lock period.")
    }
  }
  // No level symbol API: levels are drawn with `LevelGlyph` (the three level dots, feedback #9), never an SF Symbol.
}
