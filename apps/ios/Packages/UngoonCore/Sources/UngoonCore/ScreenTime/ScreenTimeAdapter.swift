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

  // MARK: Opens (Improvement Round 1 Step 1; 05 User Flows G11, architecture §4.1 ADR note)

  /// LV-2 / LV-4 / LV-6: lift one target (or, with no target, the module's whole per-slot store) until
  /// `request.until`. The real adapter writes `shield.session.<slot>` and starts the one-off re-shield monitor
  /// (`ReshieldSchedule`). Touches **only** the per-slot store, never the shared `ungoon.web` store (PF-13).
  func openSession(_ request: SessionRequest) async throws(ScreenTimeError)
  /// G11: end the open of `slot`: re-apply the slot's per-slot store and clear `shield.session.<slot>`. Never
  /// touches `ungoon.web`. No-op when the slot has no open session.
  func endSession(for slot: ModuleSlot) async
  /// The open sessions the adapter knows (`shield.session.*`), expired ones included, so the self-check can end
  /// them (FL-10 safety net).
  func openSessions() async -> [ModuleSlot: SessionRequest]
}

/// In-memory adapter for the Simulator, previews and tests (NFR-6). Scriptable: denial, revocation, silently missing
/// shields (brief §3 risk 2), apply failures. Enforces the 50-token cap like the real platform (PF-07).
public actor FakeScreenTimeAdapter: ScreenTimeAdapter {
  public private(set) var status: ScreenTimeAuthorization
  /// What `requestAuthorization()` will answer.
  public private(set) var authorizationResponse: ScreenTimeAuthorization
  /// When true, the next `applyShield` fails with `.applyFailed`.
  public private(set) var failNextApply = false
  /// How many times `requestAuthorization()` was called (for tests: "no prompt on this path").
  public private(set) var requestAuthorizationCallCount = 0
  /// When set, the next `requestAuthorization()` throws it (O2-Error paths) and leaves the status unchanged.
  public private(set) var failNextAuthorizationRequest: ScreenTimeError?
  public private(set) var applied: [ModuleSlot: AppliedShield] = [:]
  /// What the shared `ungoon.web` store would hold (PF-13), recomputed from every applied module's filter.
  public private(set) var webPlan: WebFilterPlan = .off
  private var webFilters: [ModuleSlot: WebFilterSetting] = [:]
  private let gamblingDomains: [String]
  /// How many times `applyShield` succeeded (for tests).
  public private(set) var applyCount = 0
  /// Open sessions by slot (what `shield.session.<slot>` would hold).
  public private(set) var sessions: [ModuleSlot: SessionRequest] = [:]
  /// Every `openSession` that succeeded, oldest first (for tests).
  public private(set) var openedSessions: [SessionRequest] = []
  /// Every slot whose session `endSession` ended, oldest first (for tests).
  public private(set) var endedSessions: [ModuleSlot] = []
  /// The per-slot shield as it was before an open lifted it; `endSession` puts it back.
  private var lifted: [ModuleSlot: AppliedShield] = [:]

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
    requestAuthorizationCallCount += 1
    if let error = failNextAuthorizationRequest {
      failNextAuthorizationRequest = nil
      throw error
    }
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
    // A full apply puts the whole per-slot store back: nothing is lifted any more (the session record stays until
    // `endSession`, like `shield.session.<slot>`).
    lifted.removeValue(forKey: request.slot)
    applyCount += 1
  }

  public func clearShield(for slot: ModuleSlot) async throws(ScreenTimeError) {
    guard status == .approved else { throw .notAuthorized }
    applied.removeValue(forKey: slot)
    lifted.removeValue(forKey: slot)
    sessions.removeValue(forKey: slot)
    webFilters.removeValue(forKey: slot)
    webPlan =
      (try? WebFilterPlanner.plan(
        filters: Array(webFilters.values), gamblingDomains: gamblingDomains)) ?? .off
  }

  public func appliedShields() async -> [ModuleSlot: AppliedShield] { applied }

  /// Models the per-slot store only: no target → the store's tokens are cleared; a target → one token is removed
  /// (the fake cannot tell its type, so it takes one from applications, then categories, then web domains). The
  /// module's web-filter contribution and `webPlan` are never touched (`ungoon.web` is not a per-slot store).
  public func openSession(_ request: SessionRequest) async throws(ScreenTimeError) {
    guard status == .approved else { throw .notAuthorized }
    if let current = applied[request.slot] {
      if lifted[request.slot] == nil { lifted[request.slot] = current }
      var shield = current
      if request.target == nil {
        shield.counts = .zero
      } else if shield.counts.applications > 0 {
        shield.counts.applications -= 1
      } else if shield.counts.categories > 0 {
        shield.counts.categories -= 1
      } else if shield.counts.webDomains > 0 {
        shield.counts.webDomains -= 1
      }
      if shield.counts.isEmpty && !shield.webFilterApplied {
        applied.removeValue(forKey: request.slot)
      } else {
        applied[request.slot] = shield
      }
    }
    sessions[request.slot] = request
    openedSessions.append(request)
  }

  public func endSession(for slot: ModuleSlot) async {
    guard sessions.removeValue(forKey: slot) != nil else { return }
    if let before = lifted.removeValue(forKey: slot) { applied[slot] = before }
    endedSessions.append(slot)
  }

  public func openSessions() async -> [ModuleSlot: SessionRequest] { sessions }

  // MARK: Scripting

  public func setAuthorizationResponse(_ value: ScreenTimeAuthorization) {
    authorizationResponse = value
  }
  public func setFailNextApply(_ value: Bool) { failNextApply = value }
  public func setFailNextAuthorizationRequest(_ error: ScreenTimeError?) {
    failNextAuthorizationRequest = error
  }

  /// ON-3 / O3-Resume: the user allowed access in iOS Settings (outside the app's prompt). Shields are unchanged.
  public func simulateApprovalInSettings() { status = .approved }

  /// PF-05: revoking authorisation drops every shield.
  public func simulateRevocation() {
    status = .denied
    applied.removeAll()
    lifted.removeAll()
    sessions.removeAll()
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
