import Foundation
import UngoonCore

/// Why `AppModel.sendUnlockRequest` sent nothing (S8 states).
nonisolated enum UnlockSendError: Error, Sendable, Hashable {
  /// S8-LimitReached: 10 min between requests, or 6 in a rolling 24 h (UR-4), with the next allowed time.
  case limitReached(UnlockRequestLimit)
  /// S8-Offline: not queued (a stale request is no use, FL-05 step 6).
  case offline
  /// S8-Error: the backend refused or failed.
  case failed
  /// No partner, the module is gone, or the minutes are not 5 / 15 / 30 / 60.
  case notAvailable
}

/// Why `AppModel.applyUnlockApproval` did not open the module (S9-Approved).
nonisolated enum UnlockApplyError: Error, Sendable, Hashable {
  /// Not approved, already applied, already being applied, or the module is gone.
  case notAvailable
  /// UR-3: more than 10 min since the approval (S9-ApprovalStale).
  case stale
  /// UR-3: the approval time is more than 2 min ahead of trusted time; it becomes usable once the clocks agree.
  case notYetValid
  /// The platform could not lift the shield; nothing was counted (try again within the 10 min).
  case liftFailed
}
