import Foundation
import UngoonCore

/// G2: one "Get help" press the Shield Action extension queued for the app (hand-off record v2, 2026-12-05).
/// Platform-neutral, so AppModel and its tests never see FamilyControls.
///
/// The app routes by `id` (never by slot), so the same module twice presents twice. `slot` is nil when the token
/// matched no module (→ X1-Shield-Generic, PF-09). `target` is the opaque token bytes, device-only: it is used to
/// lift that one target (`SessionRequest`) and never enters the snapshot or any outbound payload (brief D7).
nonisolated struct ShieldHandoff: Sendable, Hashable, Identifiable {
  enum Kind: String, Sendable, Hashable {
    /// The block screen's only hand-off since Step 1 ("Get help" on every level → X1 · Get help).
    case getHelp
  }

  var id = UUID()
  var slot: ModuleSlot?
  var kind: Kind = .getHelp
  var target: Data?
  var at: Date

  /// From the App Group record (v1 or v2; a v1 record got its id when it was decoded).
  init(record: ShieldHandoffRecord) {
    self.init(
      id: record.id, slot: record.slot, kind: .getHelp, target: record.target, at: record.at)
  }

  init(id: UUID = UUID(), slot: ModuleSlot?, kind: Kind = .getHelp, target: Data? = nil, at: Date) {
    self.id = id
    self.slot = slot
    self.kind = kind
    self.target = target
    self.at = at
  }

  /// G2: hand-offs older than 10 min are ignored (⚙ Proposed).
  static let staleAfterSeconds: TimeInterval = RuleConstants.shieldHandoffStaleSeconds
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
      ShieldSharedState.takeHandoffs().map(ShieldHandoff.init(record:))
    }
  }
#endif
