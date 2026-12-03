import Foundation

/// Screen Time authorisation state (ON-2, TA-1). Raw values are the heartbeat enum (TA-2).
public enum ScreenTimeAuthorization: String, Sendable, Codable, Hashable, CaseIterable {
  case notDetermined
  case denied
  case approved
}

/// Errors the adapter can report. No Apple types cross the seam (ADR-0001).
public enum ScreenTimeError: Error, Sendable, Equatable {
  case notAuthorized
  case tokenLimitExceeded([TokenType: Int])
  case tooManyWebFilterDomains
  case applyFailed
  case userCancelled
}

/// What to put on a module's shield (NFR-6). Device-only: contains the opaque selection.
public struct ShieldRequest: Sendable, Hashable {
  public var slot: ModuleSlot
  public var level: Level
  public var targets: ShieldTargetSet
  public var webFilter: WebFilterSetting

  public init(slot: ModuleSlot, level: Level, targets: ShieldTargetSet, webFilter: WebFilterSetting)
  {
    self.slot = slot
    self.level = level
    self.targets = targets
    self.webFilter = webFilter
  }
}

/// What the platform reports as applied for one module (TA-5). Counts only.
public struct AppliedShield: Sendable, Codable, Hashable {
  public var slot: ModuleSlot
  public var counts: TargetCounts
  public var webFilterApplied: Bool

  public init(slot: ModuleSlot, counts: TargetCounts, webFilterApplied: Bool) {
    self.slot = slot
    self.counts = counts
    self.webFilterApplied = webFilterApplied
  }
}

/// The only way UngoonCore and the app touch Screen Time (NFR-6, ADR-0001).
///
/// The real `FamilyControlsScreenTimeAdapter` lives in the app target inside `#if UNGOON_FAMILY_CONTROLS` and maps
/// each module to a named `ManagedSettingsStore`; `FakeScreenTimeAdapter` serves the Simulator and tests.
/// Implementations must check `TokenLimit` before writing (PF-07) and never log or upload target identity (D7).
/// Web filters are NOT written per module: the adapter keeps each applied module's `WebFilterSetting` and writes the
/// union through `WebFilterPlanner` into the one shared web store (PF-13, R-9, architecture §4.4).
public protocol ScreenTimeAdapter: Sendable {
  /// ON-2 / TA-1.
  func authorizationStatus() async -> ScreenTimeAuthorization
  /// ON-2: request `.individual` authorisation.
  func requestAuthorization() async throws(ScreenTimeError) -> ScreenTimeAuthorization
  /// LV-7 / TA-5: apply (or re-apply) a module's shield and web filter.
  func applyShield(_ request: ShieldRequest) async throws(ScreenTimeError)
  /// UR-3 / MO-5: remove a module's shield.
  func clearShield(for slot: ModuleSlot) async throws(ScreenTimeError)
  /// TA-5: what the platform says is applied now.
  func appliedShields() async -> [ModuleSlot: AppliedShield]
}

/// In-memory adapter for the Simulator, previews and tests (NFR-6). Scriptable: denial, revocation, silently missing
/// shields (brief §3 risk 2), apply failures. Enforces the 50-token cap like the real platform (PF-07).
public actor FakeScreenTimeAdapter: ScreenTimeAdapter {
  public private(set) var status: ScreenTimeAuthorization
  /// What `requestAuthorization()` will answer.
  public private(set) var authorizationResponse: ScreenTimeAuthorization
  /// When true, the next `applyShield` fails with `.applyFailed`.
  public private(set) var failNextApply = false
  public private(set) var applied: [ModuleSlot: AppliedShield] = [:]
  /// What the shared `ungoon.web` store would hold (PF-13), recomputed from every applied module's filter.
  public private(set) var webPlan: WebFilterPlan = .off
  private var webFilters: [ModuleSlot: WebFilterSetting] = [:]
  private let gamblingDomains: [String]
  /// How many times `applyShield` succeeded (for tests).
  public private(set) var applyCount = 0

  public init(
    status: ScreenTimeAuthorization = .approved,
    authorizationResponse: ScreenTimeAuthorization = .approved,
    gamblingDomains: [String] = []
  ) {
    self.status = status
    self.authorizationResponse = authorizationResponse
    self.gamblingDomains = gamblingDomains
  }

  public func authorizationStatus() async -> ScreenTimeAuthorization { status }

  public func requestAuthorization() async throws(ScreenTimeError) -> ScreenTimeAuthorization {
    status = authorizationResponse
    return status
  }

  public func applyShield(_ request: ShieldRequest) async throws(ScreenTimeError) {
    guard status == .approved else { throw .notAuthorized }
    if failNextApply {
      failNextApply = false
      throw .applyFailed
    }
    if case .overLimit(let excess) = TokenLimit.status(for: request.targets.counts) {
      throw .tokenLimitExceeded(excess)
    }
    // PF-13: the web store is shared, so the cap is checked across every module, not per request.
    var filters = webFilters
    filters[request.slot] = request.webFilter
    let plan: WebFilterPlan
    do {
      plan = try WebFilterPlanner.plan(
        filters: Array(filters.values), gamblingDomains: gamblingDomains)
    } catch {
      throw .tooManyWebFilterDomains
    }
    webFilters = filters
    webPlan = plan
    applied[request.slot] = AppliedShield(
      slot: request.slot, counts: request.targets.counts,
      webFilterApplied: request.webFilter.isActive)
    applyCount += 1
  }

  public func clearShield(for slot: ModuleSlot) async throws(ScreenTimeError) {
    guard status == .approved else { throw .notAuthorized }
    applied.removeValue(forKey: slot)
    webFilters.removeValue(forKey: slot)
    webPlan =
      (try? WebFilterPlanner.plan(
        filters: Array(webFilters.values), gamblingDomains: gamblingDomains)) ?? .off
  }

  public func appliedShields() async -> [ModuleSlot: AppliedShield] { applied }

  // MARK: Scripting

  public func setAuthorizationResponse(_ value: ScreenTimeAuthorization) {
    authorizationResponse = value
  }
  public func setFailNextApply(_ value: Bool) { failNextApply = value }

  /// PF-05: revoking authorisation drops every shield.
  public func simulateRevocation() {
    status = .denied
    applied.removeAll()
    webFilters.removeAll()
    webPlan = .off
  }

  /// Brief §3 risk 2: a shield silently disappears.
  public func simulateSilentDrop(_ slot: ModuleSlot) { applied.removeValue(forKey: slot) }

  /// MO-7 / PF-09: tokens rotated, the platform now reports fewer targets.
  public func simulateTokenRotation(_ slot: ModuleSlot, counts: TargetCounts) {
    applied[slot]?.counts = counts
  }
}
