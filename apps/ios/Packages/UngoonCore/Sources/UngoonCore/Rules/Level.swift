import Foundation

/// Strictness level of a module (brief D5).
///
/// Implements LV-1 (one level per module). Ordering is "weaker than": `.nudge < .commit < .lockdown`, so the
/// strictest of several levels is `max(...)` (MO-6, ST-2).
public enum Level: String, Sendable, Codable, Hashable, CaseIterable, Comparable {
  /// Pause screen with a choice + daily open cap (LV-2, LV-3).
  case nudge
  /// Growing cooldown + typed reason + daily allowance (LV-4, LV-5, LV-6).
  case commit
  /// Hard shield; only partner approval or the end of a lock period opens it (LV-7, LV-8).
  case lockdown

  /// 0 = weakest.
  public var strictness: Int {
    switch self {
    case .nudge: 0
    case .commit: 1
    case .lockdown: 2
    }
  }

  public static func < (lhs: Level, rhs: Level) -> Bool { lhs.strictness < rhs.strictness }

  /// `true` when `self` is less strict than `other` (LV-10: a lower level is a weakening).
  public func isWeaker(than other: Level) -> Bool { self < other }

  /// `true` when `self` is stricter than `other` (LV-9: strengthening is immediate).
  public func isStronger(than other: Level) -> Bool { self > other }
}

/// The vice a module covers (brief D5, MO-1). The raw value is the only module descriptor that may reach the
/// backend (PR-1); custom modules are further numbered by `ModuleSlot`.
public enum ModuleKind: String, Sendable, Codable, Hashable, CaseIterable {
  case social, gaming, gambling, porn, custom

  /// Suggested default level from brief D5 (ON-6): Social → Nudge, Gaming → Commit, Gambling/Porn → Lockdown.
  /// Custom has no brief default; **Proposed — owner to confirm:** Nudge (the gentlest start).
  public var defaultLevel: Level {
    switch self {
    case .social: .nudge
    case .gaming: .commit
    case .gambling, .porn: .lockdown
    case .custom: .nudge
    }
  }
}

/// Stable, privacy-safe identity of a module (MO-1, MO-4).
///
/// There is exactly one module per preset kind plus up to `RuleConstants.maxCustomModules` custom ones, so the slot
/// doubles as the module ID. A custom module's user-typed label never appears here: the backend and partner only
/// ever see `custom_1` … `custom_3` (MO-4, PR-2).
public enum ModuleSlot: String, Sendable, Codable, Hashable, CaseIterable, Comparable {
  case social, gaming, gambling, porn
  case custom1 = "custom_1"
  case custom2 = "custom_2"
  case custom3 = "custom_3"

  public var kind: ModuleKind {
    switch self {
    case .social: .social
    case .gaming: .gaming
    case .gambling: .gambling
    case .porn: .porn
    case .custom1, .custom2, .custom3: .custom
    }
  }

  /// The slots for presets (one each) in display order.
  public static let presets: [ModuleSlot] = [.social, .gaming, .gambling, .porn]
  /// The custom slots (MO-1: up to 3, **Proposed**).
  public static let customSlots: [ModuleSlot] = [.custom1, .custom2, .custom3]

  public static func < (lhs: ModuleSlot, rhs: ModuleSlot) -> Bool {
    (allCases.firstIndex(of: lhs) ?? 0) < (allCases.firstIndex(of: rhs) ?? 0)
  }
}
