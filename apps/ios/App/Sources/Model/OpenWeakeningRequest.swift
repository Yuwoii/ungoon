import Foundation
import UngoonCore

/// LV-11 "Ask partner": the user's own weakening request that the partner has not answered yet, or whose answer
/// the user has not seen yet. Kept in `AppModel` (and in the device snapshot, like a pending 24 h change), so it
/// outlives the M7 sheet and a relaunch. At most one per module; a newer one replaces the older.
///
/// Device-only (brief D7): `base` and `proposed` never leave the phone. The backend got the slot and the two
/// levels when the request was sent (PR-1) and is asked about the request by `id` only.
nonisolated struct OpenWeakeningRequest: Codable, Sendable, Equatable {
  nonisolated enum State: String, Codable, Sendable {
    /// Sent, no answer yet (M7-Sent).
    case pending
    /// The partner said no (M7-Denied); kept until the user has seen it.
    case denied
    /// No answer in time, or the backend closed it (M7-Expired); kept until the user has seen it.
    case expired
  }

  /// The backend's request id.
  var id: UUID
  /// The module as it was when the request was sent. Any later edit of the module closes the request, so an
  /// approval is never applied over newer settings (same rule as `PendingChange`, LV-11).
  var base: Module
  var proposed: Module
  /// MO-5: the approval deletes the module instead of applying `proposed`.
  var isDelete = false
  var sentAt: Date
  var state: State = .pending

  var slot: ModuleSlot { base.id }
}

/// What asking the backend about an open request led to (`AppModel.checkWeakeningRequest`).
nonisolated enum WeakeningRequestOutcome: Sendable, Equatable {
  /// There is no open request for the module (withdrawn, or closed by an edit).
  case none
  case pending
  /// Approved: the change was applied at once (LV-11).
  case applied
  case denied
  case expired
}
