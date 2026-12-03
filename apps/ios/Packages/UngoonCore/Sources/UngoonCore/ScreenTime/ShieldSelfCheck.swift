import Foundation

/// The shield a module should have right now (TA-5).
public struct ExpectedShield: Sendable, Hashable {
  public var slot: ModuleSlot
  public var level: Level
  public var targets: ShieldTargetSet
  public var webFilter: WebFilterSetting

  public var request: ShieldRequest {
    ShieldRequest(slot: slot, level: level, targets: targets, webFilter: webFilter)
  }
}

/// One difference between expected and applied state (TA-5, MO-7).
public enum ShieldDiscrepancy: Sendable, Hashable {
  /// Screen Time authorisation is not approved: nothing can be enforced (TA-1, TA-7).
  case authorizationNotApproved(ScreenTimeAuthorization)
  /// Expected but not applied (silent failure, brief §3 risk 2).
  case missing(ModuleSlot)
  /// Applied but not expected (e.g. a grant lifted it but the clear failed).
  case unexpected(ModuleSlot)
  /// Applied with different counts (token rotation, PF-09).
  case targetCountMismatch(ModuleSlot, expected: TargetCounts, applied: TargetCounts)
  /// Web filter state differs.
  case webFilterMismatch(ModuleSlot, expected: Bool, applied: Bool)
  /// MO-7: the stored selection is empty (and no web filter), so the module protects nothing: "Needs re-picking".
  case emptySelection(ModuleSlot)

  /// Whether re-applying the expected state can fix it (vs. user action: re-authorise or re-pick).
  public var isRepairable: Bool {
    switch self {
    case .missing, .unexpected, .targetCountMismatch, .webFilterMismatch: true
    case .authorizationNotApproved, .emptySelection: false
    }
  }
}

/// Result of a self-check; only `discrepancyCount` may ever be shared (TA-5, PR-1).
public struct SelfCheckReport: Sendable, Hashable {
  public let discrepancies: [ShieldDiscrepancy]
  /// TA-2 / TA-5: modules expected to be shielded (count only, sent in the heartbeat).
  public let expectedShieldCount: Int
  /// TA-2 / TA-5: expected modules whose applied shield matches (count only).
  public let appliedShieldCount: Int

  public init(
    discrepancies: [ShieldDiscrepancy], expectedShieldCount: Int = 0, appliedShieldCount: Int = 0
  ) {
    self.discrepancies = discrepancies
    self.expectedShieldCount = expectedShieldCount
    self.appliedShieldCount = appliedShieldCount
  }
  public var isHealthy: Bool { discrepancies.isEmpty }
  public var discrepancyCount: Int { discrepancies.count }
  public var needsRepair: Bool { discrepancies.contains { $0.isRepairable } }
}

/// TA-5: expected shields vs applied shields.
///
/// Expected rule: a module is expected to be shielded at `now` when it is enabled, inside its schedule (SC-1), and not
/// exempt by an open session (LV-2/LV-4/LV-6) or an applied partner grant (UR-3). Lockdown ignores weaker-level
/// sessions. Modules with an empty selection and no web filter are reported as `emptySelection` instead (MO-7).
public enum ShieldSelfCheck {
  public static func expectedShields(
    modules: [Module], runtimes: [ModuleSlot: ModuleRuntime], now: Date, calendar: Calendar
  ) -> [ModuleSlot: ExpectedShield] {
    var result: [ModuleSlot: ExpectedShield] = [:]
    for module in modules where module.isActive(at: now, calendar: calendar) {
      if let runtime = runtimes[module.id] {
        let grantActive = runtime.grant?.isActive(at: now) ?? false
        let sessionActive =
          module.level != .lockdown && (runtime.sessionUntil.map { now < $0 } ?? false)
        if grantActive || sessionActive { continue }
      }
      result[module.id] = ExpectedShield(
        slot: module.id, level: module.level, targets: module.targets, webFilter: module.webFilter)
    }
    return result
  }

  public static func check(
    expected: [ModuleSlot: ExpectedShield],
    applied: [ModuleSlot: AppliedShield],
    authorization: ScreenTimeAuthorization
  ) -> SelfCheckReport {
    var issues: [ShieldDiscrepancy] = []
    var matching = 0
    if authorization != .approved { issues.append(.authorizationNotApproved(authorization)) }
    for slot in expected.keys.sorted() {
      guard let want = expected[slot] else { continue }
      if want.targets.counts.isEmpty && !want.webFilter.isActive {
        issues.append(.emptySelection(slot))
        continue
      }
      guard let have = applied[slot] else {
        issues.append(.missing(slot))
        continue
      }
      if have.counts != want.targets.counts {
        issues.append(
          .targetCountMismatch(slot, expected: want.targets.counts, applied: have.counts))
      }
      if have.webFilterApplied != want.webFilter.isActive {
        issues.append(
          .webFilterMismatch(
            slot, expected: want.webFilter.isActive, applied: have.webFilterApplied))
      }
      if have.counts == want.targets.counts && have.webFilterApplied == want.webFilter.isActive {
        matching += 1
      }
    }
    for slot in applied.keys.sorted() where expected[slot] == nil {
      issues.append(.unexpected(slot))
    }
    return SelfCheckReport(
      discrepancies: issues, expectedShieldCount: expected.count, appliedShieldCount: matching)
  }

  /// TA-5 end to end against an adapter: check, re-apply what is repairable, check again.
  /// Returns (before, after). Never throws: failures show up as remaining discrepancies ("Not protected").
  public static func run(
    adapter: any ScreenTimeAdapter,
    modules: [Module],
    runtimes: [ModuleSlot: ModuleRuntime],
    now: Date,
    calendar: Calendar
  ) async -> (before: SelfCheckReport, after: SelfCheckReport) {
    let expected = expectedShields(
      modules: modules, runtimes: runtimes, now: now, calendar: calendar)
    let status = await adapter.authorizationStatus()
    let before = check(
      expected: expected, applied: await adapter.appliedShields(), authorization: status)
    guard before.needsRepair, status == .approved else { return (before, before) }
    for issue in before.discrepancies {
      switch issue {
      case .missing(let slot), .targetCountMismatch(let slot, _, _),
        .webFilterMismatch(let slot, _, _):
        if let shield = expected[slot] { try? await adapter.applyShield(shield.request) }
      case .unexpected(let slot):
        try? await adapter.clearShield(for: slot)
      case .authorizationNotApproved, .emptySelection:
        break
      }
    }
    let after = check(
      expected: expected, applied: await adapter.appliedShields(),
      authorization: await adapter.authorizationStatus())
    return (before, after)
  }
}
