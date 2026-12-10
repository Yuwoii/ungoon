import Foundation
import UngoonCore

/// The protection dot on module rows (wireframes §2): ✓ Protected · ! Not protected · ↻ Needs re-picking · – Off ·
/// ◷ Change pending, plus "needs access" (M1-NoAccess) and "no targets yet" (M2-Empty).
nonisolated enum ProtectionStatus: String, Sendable, Hashable {
  case protected
  case notProtected
  case needsRepick
  case noTargets
  case off
  case changePending
  case needsAccess

  /// Failing modules sort to the top of M1 (⚙ order rule).
  var isFailing: Bool { self == .notProtected || self == .needsRepick }

  /// The dot's words (also VoiceOver).
  var label: String {
    switch self {
    case .protected: String(localized: "Protected")
    case .notProtected: String(localized: "Not protected")
    case .needsRepick: String(localized: "Needs re-picking")
    case .noTargets: String(localized: "No targets yet")
    case .off: String(localized: "Off")
    case .changePending: String(localized: "Change pending")
    case .needsAccess: String(localized: "Needs access")
    }
  }
}

/// Result of the last TA-5 self-check, with the time it ran.
nonisolated struct SelfCheckResult: Sendable, Hashable {
  var at: Date
  var before: SelfCheckReport
  var after: SelfCheckReport

  /// Modules whose protection the re-apply put back (M1-Repaired, T5-Repaired). A leftover shield that was cleared
  /// (outside the schedule window, after a grant) is no repair: nothing "was missing and is back on".
  var repairedSlots: [ModuleSlot] {
    let fixedBefore = before.discrepancies.filter(\.restoresProtection)
      .compactMap(DiscrepancySlot.of)
    let stillBroken = Set(after.discrepancies.compactMap(DiscrepancySlot.of))
    return Array(Set(fixedBefore).subtracting(stillBroken)).sorted()
  }
}

nonisolated enum DiscrepancySlot {
  static func of(_ issue: ShieldDiscrepancy) -> ModuleSlot? {
    switch issue {
    case .authorizationNotApproved: nil
    case .missing(let slot), .unexpected(let slot), .emptySelection(let slot): slot
    case .targetCountMismatch(let slot, _, _), .webFilterMismatch(let slot, _, _): slot
    }
  }
}

/// Maps device state + the self-check report to one dot per module. Pure; tested in AppTests.
nonisolated enum ProtectionResolver {
  static func status(
    for module: Module,
    authorization: ScreenTimeAuthorization,
    report: SelfCheckReport?,
    hasPendingChange: Bool,
    tokenRepick: Bool = false
  ) -> ProtectionStatus {
    guard authorization == .approved else { return .needsAccess }
    guard module.isEnabled else { return .off }
    if module.targets.counts.isEmpty && !module.webFilter.isActive { return .noTargets }
    // MO-7 / B1: expired tokens that could not be refreshed: same "Needs re-picking" as a rotated selection (TA-5).
    if tokenRepick { return .needsRepick }
    for issue in report?.discrepancies ?? [] where DiscrepancySlot.of(issue) == module.id {
      switch issue {
      case .targetCountMismatch: return .needsRepick
      case .emptySelection: return .noTargets
      case .missing, .webFilterMismatch: return .notProtected
      case .unexpected, .authorizationNotApproved: continue
      }
    }
    return hasPendingChange ? .changePending : .protected
  }

  /// M1 order (⚙): failing first, then Lockdown, Commit, Nudge, then Off; ties in slot order.
  static func homeOrder(_ modules: [(module: Module, status: ProtectionStatus)]) -> [Module] {
    modules.sorted { lhs, rhs in
      let left = rank(lhs.module, lhs.status)
      let right = rank(rhs.module, rhs.status)
      if left != right { return left < right }
      return lhs.module.id < rhs.module.id
    }.map(\.module)
  }

  private static func rank(_ module: Module, _ status: ProtectionStatus) -> Int {
    if status.isFailing { return 0 }
    if !module.isEnabled { return 4 }
    switch module.level {
    case .lockdown: return 1
    case .commit: return 2
    case .nudge: return 3
    }
  }
}
