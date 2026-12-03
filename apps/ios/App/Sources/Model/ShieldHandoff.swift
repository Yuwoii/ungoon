import Foundation
import UngoonCore

/// S5: one shield button press the Shield Action extension queued for the app (slot + kind + time only; never a
/// token, app or site, D7). Platform-neutral, so AppModel and its tests never see FamilyControls.
nonisolated struct ShieldHandoff: Sendable, Hashable {
  enum Kind: String, Sendable, Hashable {
    /// S1 Nudge "Pause, then choose" (flows Q4 fallback: the app runs the pause and lifts).
    case nudgePause
    /// S2 → S6: type the Commit reason in the app.
    case commitReason
    /// S1-CapReached / S3 "Get help" → S7 (Ask partner · SOS · my why).
    case help
  }

  var slot: ModuleSlot
  var kind: Kind
  var at: Date

  /// S5-Stale: hand-offs older than 10 min are ignored (⚙ Proposed).
  static let staleAfterSeconds: TimeInterval = 10 * 60
}

/// Where hand-offs come from: the App Group in the Screen Time build, a scriptable queue everywhere else.
protocol ShieldHandoffInbox {
  /// Returns and removes everything queued.
  func take() -> [ShieldHandoff]
}

/// Simulator, previews and tests.
final class FakeShieldHandoffInbox: ShieldHandoffInbox {
  var queued: [ShieldHandoff] = []
  init() {}
  func take() -> [ShieldHandoff] {
    defer { queued = [] }
    return queued
  }
}

#if UNGOON_FAMILY_CONTROLS
  /// Reads `ShieldSharedState`'s queue (written by Extensions/ShieldAction).
  struct AppGroupShieldHandoffInbox: ShieldHandoffInbox {
    func take() -> [ShieldHandoff] {
      ShieldSharedState.takeHandoffs().map { handoff in
        let kind: ShieldHandoff.Kind =
          switch handoff.kind {
          case .nudgePause: .nudgePause
          case .commitReason: .commitReason
          case .help: .help
          }
        return ShieldHandoff(slot: handoff.slot, kind: kind, at: handoff.at)
      }
    }
  }
#endif
