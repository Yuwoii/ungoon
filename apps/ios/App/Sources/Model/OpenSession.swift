import Foundation
import UngoonCore

/// What an open from S10 (Nudge pause) or S6 (Commit wait + reason) lifted (LV-2, LV-4, LV-6; 05 User Flows G11).
/// Device-only: the slot and the time, never the target (the token stays with the adapter, D7).
nonisolated struct OpenedSession: Sendable, Hashable {
  var slot: ModuleSlot
  var kind: SessionKind
  /// When the block comes back by itself (the re-shield schedule starts here, G11).
  var until: Date
  /// LV-6: a Commit open after the allowance was used (5 min, S6-AllowanceUsed; the day is not clean, ST-2).
  var isExtension = false
}

/// Why `AppModel.openNudgeSession` / `openCommitSession` did not open anything.
nonisolated enum OpenSessionError: Error, Sendable, Hashable {
  /// The hand-off has no slot, the module is gone, or it is not at the level this screen is for.
  case notAvailable
  /// LV-3: no Nudge opens left today.
  case capReached
  /// LV-4: the Commit wait is not over (or was never started).
  case waitNotOver(remainingSeconds: Int)
  /// LV-5: fewer than 15 characters after trimming.
  case reasonTooShort
  /// The platform could not lift the block (S6 / S10 "Couldn't open … Try again."). Nothing was counted.
  case liftFailed
}

/// G11 / FL-03: which targets the module's live open has lifted. An open is tracked per module (`sessionUntil`), but
/// it lifts only the tapped app or site, so a second target of the same module can still be blocked during the open
/// (X1-Shield-OpenToo). In memory only, never persisted (the tokens stay off the snapshot, D7). After a relaunch it is
/// empty, which is safe: a fresh hand-off is only written for a target that is blocked.
nonisolated struct LiftedTargets: Sendable, Hashable {
  /// The open these targets belong to (the module's `sessionUntil`). A different `until` means a new open.
  var until: Date
  /// The opaque target tokens lifted during this open.
  var targets: Set<Data> = []
  /// An open without a token lifted the module's whole per-slot store.
  var wholeModule = false

  mutating func insert(_ target: Data?) {
    if let target { targets.insert(target) } else { wholeModule = true }
  }

  /// Whether `target` was lifted by the open that ends at `until`.
  func covers(_ target: Data?, until: Date) -> Bool {
    guard self.until == until else { return false }
    if wholeModule { return true }
    return target.map(targets.contains) ?? false
  }
}
