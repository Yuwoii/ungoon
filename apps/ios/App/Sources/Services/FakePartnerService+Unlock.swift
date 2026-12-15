import Foundation
import UngoonCore

/// S8 / S9 (UR-1 … UR-5): what the fake backend keeps about the user's own unlock requests. Memory only: a fake
/// request never outlives the process (the Simulator relaunch then shows S9's "couldn't check" line).
final class FakeUnlockRequests {
  /// The rows by id, as `unlock_requests` would hold them.
  var rows: [UUID: OutgoingUnlockRequest] = [:]
  /// What the partner answers. Applied on the next read of a pending request (`unlockRequest(_:)`), at the fake
  /// clock's time. nil = no answer yet.
  var answer: RequestAnswer?
  /// Every payload `createUnlockRequest` received, oldest first (privacy tests, PR-1).
  private(set) var sentPayloads: [UnlockRequestPayload] = []
  /// Every id `withdrawUnlockRequest` cancelled, oldest first.
  private(set) var withdrawn: [UUID] = []

  func recordSent(_ payload: UnlockRequestPayload) { sentPayloads.append(payload) }
  func recordWithdrawn(_ id: UUID) { withdrawn.append(id) }
}

extension FakePartnerService {
  /// The same one-shot error / offline switch as every other fake call.
  private func unlockGate() throws(PartnerError) {
    if let error = nextError {
      nextError = nil
      throw error
    }
    if isOffline { throw .offline }
  }

  /// Mirrors `unlock-request`: needs a partner (409 `no_partner` → `.server` here), cancels the module's older
  /// pending request (UR-4) and sets the 30-min expiry. The limits are scripted with `nextError` (`.rateLimited`).
  func createUnlockRequest(_ payload: UnlockRequestPayload) async throws(PartnerError)
    -> OutgoingUnlockRequest
  {
    try unlockGate()
    guard account != nil else { throw .notSignedIn }
    guard partnerState.partner != nil, let slot = payload.slot else { throw .server }
    let now = clock()
    for (id, row) in unlocks.rows where row.slot == slot && row.status == .pending {
      unlocks.rows[id]?.status = .cancelled
    }
    let row = OutgoingUnlockRequest(
      id: UUID(), slot: slot, requestedMinutes: payload.requestedMinutes,
      reason: payload.reasonCode, sentAt: now)
    unlocks.rows[row.id] = row
    unlocks.recordSent(payload)
    recordKinds([slot.kind], isHistory: true)
    return row
  }

  /// Mirrors a read of `unlock_requests`: a pending row past `expires_at` reads as `expired` (the watchdog), and a
  /// scripted answer is applied to a pending row first.
  func unlockRequest(_ id: UUID) async throws(PartnerError) -> OutgoingUnlockRequest {
    try unlockGate()
    guard var row = unlocks.rows[id] else { throw .notFound }
    let now = clock()
    if row.status == .pending, now >= row.expiresAt {
      row.status = .expired
    } else if row.status == .pending, let answer = unlocks.answer {
      switch answer {
      case .approve(let minutes):
        row.status = .approved
        row.grantedMinutes = minutes
      case .deny:
        row.status = .denied
      }
      row.respondedAt = now
    }
    unlocks.rows[id] = row
    return row
  }

  func withdrawUnlockRequest(_ id: UUID) async throws(PartnerError) {
    try unlockGate()
    guard let row = unlocks.rows[id] else { throw .notFound }
    guard row.status == .pending, clock() < row.expiresAt else { throw .requestClosed }
    unlocks.rows[id]?.status = .cancelled
    unlocks.recordWithdrawn(id)
  }
}
