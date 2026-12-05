import Foundation
import UngoonCore

/// Where X1 · Get help was opened from (Improvement Round 1, shared conventions "Code names").
///
/// Step 1 has `.shield` (a block screen's "Get help", G2) and `.sos` (the SOS hub from Home, a module page, M7,
/// unchanged until Step 3). Step 3 replaces `.sos` with `.home`, `.settings`, `.module` and `.weakeningGate`.
nonisolated enum HelpOrigin: Hashable, Sendable {
  /// A block screen's "Get help" (X1-Shield-*): the top card is built from the hand-off's module.
  case shield(ShieldHandoff)
  /// The SOS hub (X1-Paired / X1-Solo / X1-Gambling) until Step 3 merges it into Get help.
  case sos(SOSContext)
}

/// What the root's one help cover shows (`AppModel.helpPresentation`). Identifiable by the hand-off id for a shield
/// entry, so the same module handed off twice presents twice (05 User Flows G2: route by id, never by slot).
nonisolated struct HelpContext: Identifiable, Hashable, Sendable {
  var origin: HelpOrigin

  init(origin: HelpOrigin) { self.origin = origin }

  var id: UUID {
    switch origin {
    case .shield(let handoff): handoff.id
    case .sos(let context): context.id
    }
  }

  /// The shield hand-off, when X1 was opened from a block screen.
  var handoff: ShieldHandoff? {
    if case .shield(let handoff) = origin { return handoff }
    return nil
  }

  /// The SOS context, when X1 was opened as the SOS hub.
  var sos: SOSContext? {
    if case .sos(let context) = origin { return context }
    return nil
  }
}
