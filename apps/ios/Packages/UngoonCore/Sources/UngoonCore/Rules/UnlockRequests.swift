import Foundation

/// UR-1: the only reasons a user can attach to a request (no free text, PR-2).
public enum UnlockPresetReason: String, Sendable, Codable, Hashable, CaseIterable {
  case work
  /// Wire code `talking` (api/openapi.yaml `reason_code`).
  case talkingToSomeone = "talking"
  case other
}

/// UR-2 / UR-4: lifecycle of an unlock request.
public enum UnlockRequestStatus: String, Sendable, Codable, Hashable, CaseIterable {
  case pending, approved, denied, expired, cancelled
}

/// One unlock request as remembered on device (mirror of the backend row; UR-4, UR-6).
public struct UnlockRequestRecord: Sendable, Codable, Hashable {
  public var slot: ModuleSlot
  public var requestedMinutes: Int
  public var sentAt: Date
  public var status: UnlockRequestStatus

  public init(
    slot: ModuleSlot, requestedMinutes: Int, sentAt: Date, status: UnlockRequestStatus = .pending
  ) {
    self.slot = slot
    self.requestedMinutes = requestedMinutes
    self.sentAt = sentAt
    self.status = status
  }

  /// UR-4: a pending request turns `.expired` 30 min after it was sent.
  public func effectiveStatus(at now: Date) -> UnlockRequestStatus {
    if status == .pending, now.timeIntervalSince(sentAt) >= RuleConstants.unlockRequestExpirySeconds
    {
      return .expired
    }
    return status
  }
}

/// UR-1, UR-4: client-side mirror of the request limits (the backend is authoritative).
///
/// - Needs a partner (UR-1); duration must be one of 5 / 15 / 30 / 60 min.
/// - At most 6 requests in any rolling 24 h across all modules (same window as the backend's
///   `create_unlock_request`, so client and server agree; PRD UR-4, **Proposed**); at least 10 min since the previous
///   request. `calendar` is no longer used by this check and is kept for call-site stability.
/// - At most one pending request per module: sending a new one cancels the older one (`replacing`).
public enum UnlockRequestPolicy {
  public static func validate(
    slot: ModuleSlot,
    minutes: Int,
    hasPartner: Bool,
    history: [UnlockRequestRecord],
    now: Date,
    calendar: Calendar
  ) throws(RuleError) {
    guard hasPartner else { throw .noPartner }
    guard RuleConstants.unlockDurationsMinutes.contains(minutes) else {
      throw .invalidUnlockDuration
    }
    let windowStart = now.addingTimeInterval(-RuleConstants.unlockRequestWindowSeconds)
    let sentInWindow = history.filter { $0.sentAt > windowStart && $0.sentAt <= now }
    guard sentInWindow.count < RuleConstants.unlockRequestsPerDay else {
      throw .unlockRequestDailyLimitReached
    }
    if let last = history.map(\.sentAt).filter({ $0 <= now }).max() {
      let retryAt = last.addingTimeInterval(RuleConstants.unlockRequestMinimumGapSeconds)
      guard now >= retryAt else { throw .unlockRequestTooSoon(retryAt: retryAt) }
    }
  }

  /// UR-4: the history after sending a new request for `slot` (older pending ones for that slot → cancelled).
  public static func replacing(
    _ history: [UnlockRequestRecord], with new: UnlockRequestRecord, now: Date
  ) -> [UnlockRequestRecord] {
    history.map { record in
      var copy = record
      if copy.slot == new.slot, copy.effectiveStatus(at: now) == .pending {
        copy.status = .cancelled
      }
      return copy
    } + [new]
  }

  /// UR-6: per-slot counts of requests, approvals and denials in the last `days` days (7 or 30).
  public static func counts(
    _ history: [UnlockRequestRecord], lastDays days: Int, now: Date
  ) -> [ModuleSlot: UnlockCounts] {
    let since = now.addingTimeInterval(-TimeInterval(days) * 86_400)
    var result: [ModuleSlot: UnlockCounts] = [:]
    for record in history where record.sentAt > since && record.sentAt <= now {
      var entry = result[record.slot] ?? UnlockCounts()
      entry.requests += 1
      switch record.effectiveStatus(at: now) {
      case .approved: entry.approvals += 1
      case .denied: entry.denials += 1
      default: break
      }
      result[record.slot] = entry
    }
    return result
  }
}

/// UR-6: counts only.
public struct UnlockCounts: Sendable, Codable, Hashable {
  public var requests = 0
  public var approvals = 0
  public var denials = 0
  public init(requests: Int = 0, approvals: Int = 0, denials: Int = 0) {
    self.requests = requests
    self.approvals = approvals
    self.denials = denials
  }
}

/// UR-3: a partner approval, time-boxed.
///
/// - The approval must be applied within 10 min of `approvedAt`, otherwise it expires unused.
/// - An approval time more than 2 min ahead of trusted time (clock skew, stale or forged value) is refused.
/// - Once applied, the module's shield is lifted from the trusted apply time `appliedAt` until
///   `appliedAt + minutes`, then re-applied. The grant is never active for more than `minutes`.
/// - A grant opens a Lockdown module even during an active lock period (brief D5: partner approval is one of the two
///   ways in); it never changes the module's settings.
public struct UnlockGrant: Sendable, Codable, Hashable {
  public enum State: Sendable, Equatable {
    case awaitingApply(applyBy: Date)
    case active(until: Date)
    case expiredUnused
    case ended
  }

  public let slot: ModuleSlot
  public let approvedAt: Date
  public let minutes: Int
  public private(set) var appliedAt: Date?

  public init(slot: ModuleSlot, approvedAt: Date, minutes: Int) throws(RuleError) {
    guard RuleConstants.unlockDurationsMinutes.contains(minutes) else {
      throw .invalidUnlockDuration
    }
    self.slot = slot
    self.approvedAt = approvedAt
    self.minutes = minutes
  }

  enum CodingKeys: String, CodingKey { case slot, approvedAt, minutes, appliedAt }

  /// Decoding re-checks the duration, so stored state cannot bypass `init`.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let minutes = try container.decode(Int.self, forKey: .minutes)
    guard RuleConstants.unlockDurationsMinutes.contains(minutes) else {
      throw DecodingError.dataCorruptedError(
        forKey: .minutes, in: container, debugDescription: "invalid unlock duration (UR-1)")
    }
    slot = try container.decode(ModuleSlot.self, forKey: .slot)
    approvedAt = try container.decode(Date.self, forKey: .approvedAt)
    self.minutes = minutes
    appliedAt = try container.decodeIfPresent(Date.self, forKey: .appliedAt)
  }

  public var applyBy: Date {
    approvedAt.addingTimeInterval(RuleConstants.unlockApprovalApplyWindowSeconds)
  }

  public func state(at now: Date) -> State {
    if let applied = appliedAt {
      let until = applied.addingTimeInterval(TimeInterval(minutes) * 60)
      return now >= applied && now < until ? .active(until: until) : .ended
    }
    return now <= applyBy ? .awaitingApply(applyBy: applyBy) : .expiredUnused
  }

  public func isActive(at now: Date) -> Bool {
    if case .active = state(at: now) { return true }
    return false
  }

  /// UR-3: lift the shield now (`now` = trusted time). Fails if already applied, older than 10 min, or approved
  /// "in the future" by more than the allowed skew.
  public mutating func apply(at now: Date) throws(RuleError) {
    guard appliedAt == nil else { throw .approvalAlreadyApplied }
    guard approvedAt.timeIntervalSince(now) <= RuleConstants.unlockApprovalMaxSkewSeconds else {
      throw .approvalTimeInFuture
    }
    guard now <= applyBy else { throw .approvalExpiredUnused }
    appliedAt = now
  }
}
