import Foundation

/// UR-1 … UR-5 (S9 · Unlock status): the user's own unlock request as this phone tracks it. A mirror of the
/// backend row (`UnlockRequest` in `api/openapi.yaml`) plus, once the approval was applied here, the applied
/// `UnlockGrant` (UR-3). One per module (UR-4: a newer request replaces the older one).
///
/// Device-side state. The backend already holds every field except `grant` (module kind/slot, minutes, preset reason
/// code, status and timestamps; PR-1); no target, app or site is ever part of it (D7).
public struct OutgoingUnlockRequest: Sendable, Codable, Hashable, Identifiable {
  /// The backend's request id.
  public let id: UUID
  public let slot: ModuleSlot
  public let requestedMinutes: Int
  public let reason: UnlockPresetReason?
  public let sentAt: Date
  /// UR-4: `sentAt` + 30 min, as the backend set it.
  public let expiresAt: Date
  public var status: UnlockRequestStatus
  /// "Approve for…" (UR-2); nil = as asked.
  public var grantedMinutes: Int?
  /// When the partner answered (approval time for UR-3).
  public var respondedAt: Date?
  /// UR-3: the approval as applied on this phone (`UnlockGrant.appliedAt` set). Never from the backend.
  public private(set) var grant: UnlockGrant?

  public init(
    id: UUID, slot: ModuleSlot, requestedMinutes: Int, reason: UnlockPresetReason?, sentAt: Date,
    expiresAt: Date? = nil, status: UnlockRequestStatus = .pending, grantedMinutes: Int? = nil,
    respondedAt: Date? = nil
  ) {
    self.id = id
    self.slot = slot
    self.requestedMinutes = requestedMinutes
    self.reason = reason
    self.sentAt = sentAt
    self.expiresAt =
      expiresAt ?? sentAt.addingTimeInterval(RuleConstants.unlockRequestExpirySeconds)
    self.status = status
    self.grantedMinutes = grantedMinutes
    self.respondedAt = respondedAt
  }

  /// The minutes the partner approved (the requested ones unless "Approve for…").
  public var approvedMinutes: Int { grantedMinutes ?? requestedMinutes }

  /// UR-3: the approval waiting to be applied, or nil (not approved, already applied, or the approved minutes are
  /// not one of 5 / 15 / 30 / 60). A missing answer time counts as the send time, so the 10-min window can only get
  /// shorter, never longer (fails closed).
  public var pendingGrant: UnlockGrant? {
    guard status == .approved, grant == nil else { return nil }
    return try? UnlockGrant(
      slot: slot, approvedAt: respondedAt ?? sentAt, minutes: approvedMinutes)
  }

  /// Takes the backend's newer view of the same request (status, granted minutes, answer time). An applied grant is
  /// kept: the backend never knows about it. A row with another id is ignored.
  public mutating func update(from server: OutgoingUnlockRequest) {
    guard server.id == id else { return }
    // A request applied here stays approved, whatever a stale read says.
    guard grant == nil else { return }
    status = server.status
    grantedMinutes = server.grantedMinutes
    respondedAt = server.respondedAt
  }

  /// UR-3: records the grant this phone applied (it must be this request's approval, already applied).
  public mutating func recordApplied(_ applied: UnlockGrant) throws(RuleError) {
    guard applied.slot == slot else { throw .grantForOtherModule }
    guard applied.appliedAt != nil, status == .approved else { throw .approvalExpiredUnused }
    grant = applied
  }

  /// The UR-6 history entry for this request (counts only).
  public var historyRecord: UnlockRequestRecord {
    UnlockRequestRecord(
      slot: slot, requestedMinutes: requestedMinutes, sentAt: sentAt, status: status)
  }

  /// S9: the state to show at trusted time `now`.
  public func phase(at now: Date) -> UnlockRequestPhase {
    if let grant, let appliedAt = grant.appliedAt {
      if case .active(let until) = grant.state(at: now) {
        return .active(until: until, minutes: grant.minutes)
      }
      return .ended(at: appliedAt.addingTimeInterval(TimeInterval(grant.minutes) * 60))
    }
    switch status {
    case .pending:
      // UR-4: the backend expires it after 30 min; the phone does not wait for that to show "No answer".
      return now >= expiresAt ? .noAnswer : .waiting(expiresAt: expiresAt)
    case .approved:
      guard let pending = pendingGrant else {
        return .approvalStale(approvedAt: respondedAt ?? sentAt)
      }
      switch pending.state(at: now) {
      case .awaitingApply(let applyBy):
        return .approved(minutes: pending.minutes, applyBy: applyBy)
      case .expiredUnused, .active, .ended:
        return .approvalStale(approvedAt: pending.approvedAt)
      }
    case .denied:
      return .denied
    case .expired:
      return .noAnswer
    case .cancelled:
      return .withdrawn
    }
  }
}

/// S9 · Unlock status states (06 Wireframes S9-*), plus `withdrawn` (the user took the request back).
public enum UnlockRequestPhase: Sendable, Hashable {
  /// S9-Waiting: no answer yet; expires at `expiresAt` (UR-4).
  case waiting(expiresAt: Date)
  /// S9-Approved: the partner said yes; the phone applies it (must happen by `applyBy`, UR-3).
  case approved(minutes: Int, applyBy: Date)
  /// S9-Active: open until `until`.
  case active(until: Date, minutes: Int)
  /// S9-Ended: shielded again since `at`.
  case ended(at: Date)
  /// S9-Denied.
  case denied
  /// S9-NoAnswer: 30 min without an answer (UR-4, UR-5). Nothing was unlocked; no auto-approve.
  case noAnswer
  /// S9-ApprovalStale: approved at `approvedAt` but not applied within 10 min (UR-3).
  case approvalStale(approvedAt: Date)
  /// The user withdrew it (or a newer request / an unpairing cancelled it).
  case withdrawn

  /// The request is still in flight: the block screen says "Request sent at …" and a new one would replace it.
  public var isInFlight: Bool {
    switch self {
    case .waiting, .approved: true
    case .active, .ended, .denied, .noAnswer, .approvalStale, .withdrawn: false
    }
  }

  /// Nothing more will happen: the user only has to see it.
  public var isFinished: Bool {
    switch self {
    case .ended, .denied, .noAnswer, .approvalStale, .withdrawn: true
    case .waiting, .approved, .active: false
    }
  }

  /// The 06 Wireframes state ID (previews, tests; never sent anywhere).
  public var stateID: String {
    switch self {
    case .waiting: "S9-Waiting"
    case .approved: "S9-Approved"
    case .active: "S9-Active"
    case .ended: "S9-Ended"
    case .denied: "S9-Denied"
    case .noAnswer: "S9-NoAnswer"
    case .approvalStale: "S9-ApprovalStale"
    case .withdrawn: "S9-Withdrawn"
    }
  }
}

/// S8-LimitReached (UR-4): why no request can be sent now, and when the next one can.
public enum UnlockRequestLimit: Sendable, Hashable {
  /// Unlock requests only: less than 10 min since the previous unlock request (build 8).
  case tooSoon(retryAt: Date)
  /// 6 requests in the rolling 24 h; `retryAt` = when the oldest of them leaves the window.
  case dailyLimit(retryAt: Date)

  public var retryAt: Date {
    switch self {
    case .tooSoon(let date), .dailyLimit(let date): date
    }
  }
}

extension UnlockRequestPolicy {
  /// UR-4 client mirror: the limit that stops a request of `kind` at `now`, or nil when one may be sent. Same rules
  /// and window as `validate` (the backend stays authoritative): the daily cap counts every request; the 10-min gap
  /// applies only to an unlock request and only after an earlier unlock request (build 8). When both apply, the later
  /// `retryAt` wins (the daily limit on a tie), because only that time really allows the next request.
  public static func limit(
    history: [UnlockRequestRecord], now: Date, kind: PartnerRequestKind = .unlock
  ) -> UnlockRequestLimit? {
    var found: UnlockRequestLimit?
    let windowStart = now.addingTimeInterval(-RuleConstants.unlockRequestWindowSeconds)
    let inWindow = history.map(\.sentAt).filter { $0 > windowStart && $0 <= now }.sorted()
    if inWindow.count >= RuleConstants.unlockRequestsPerDay {
      // After this entry leaves the window, one fewer than the cap is left.
      let freeing = inWindow[inWindow.count - RuleConstants.unlockRequestsPerDay]
      found = .dailyLimit(retryAt: freeing.addingTimeInterval(RuleConstants.unlockRequestWindowSeconds))
    }
    if let retryAt = gapRetryAt(history: history, now: now, kind: kind) {
      let laterThanFound = found.map { retryAt > $0.retryAt } ?? true
      if now < retryAt && laterThanFound {
        found = .tooSoon(retryAt: retryAt)
      }
    }
    return found
  }

  /// UR-4: the backend refused with `rate_limited` and `retryAt` (authoritative). It does not say which limit, so: the
  /// daily limit when the phone's own history says so, when the wait is longer than the 10-min gap could cause, or
  /// for a weakening request (no gap applies to it).
  public static func limit(
    history: [UnlockRequestRecord], now: Date, serverRetryAt: Date,
    kind: PartnerRequestKind = .unlock
  ) -> UnlockRequestLimit {
    if case .dailyLimit(let local) = limit(history: history, now: now, kind: kind) {
      return .dailyLimit(retryAt: max(local, serverRetryAt))
    }
    guard kind == .unlock else { return .dailyLimit(retryAt: serverRetryAt) }
    return serverRetryAt.timeIntervalSince(now) > RuleConstants.unlockRequestMinimumGapSeconds
      ? .dailyLimit(retryAt: serverRetryAt) : .tooSoon(retryAt: serverRetryAt)
  }
}

extension UnlockDecision {
  /// UR-1: the block offers "Ask partner" (Lockdown with a partner, a Nudge cap reached or a Commit allowance used,
  /// both with a partner).
  public var canRequestPartner: Bool {
    switch self {
    case .lockedRequestPartner: true
    case .dailyLimitReached(let canAsk): canAsk
    case .cooldown(_, _, _, let canAsk), .reasonRequired(_, _, let canAsk): canAsk
    case .open, .pause, .lockedNoPartner: false
    }
  }
}
