import Foundation
import UngoonCore

/// Where X1 · Get help was opened from (Improvement Round 1, shared conventions "Code names"; Step 3).
///
/// The origin only chooses X1's block 0 (the context card) and the helpline order. It stays on the phone: it is never
/// sent or logged (05 User Flows FL-08 step 1, G1, brief D7).
nonisolated enum HelpOrigin: Hashable, Sendable {
  /// A block screen's "Get help" (X1-Shield-*): the top card is built from the hand-off's module.
  case shield(ShieldHandoff)
  /// M1 · Home, every variant (X1-Home-*; no block 0).
  case home
  /// T1 · Settings, or T6 (X1-Home-*; no block 0).
  case settings
  /// M2 · a module page (X1-Home-*; no block 0; the helpline order follows the module's kind).
  case module(ModuleSlot)
  /// M7 · the weakening gate (X1-Home-* with a block 0 "Lower the level" card, LV-11).
  case weakeningGate(ModuleSlot)

  /// The module this help is about, if any (shield hand-off without a slot, Home and Settings: nil).
  var slot: ModuleSlot? {
    switch self {
    case .shield(let handoff): handoff.slot
    case .module(let slot), .weakeningGate(let slot): slot
    case .home, .settings: nil
    }
  }
}

/// What the root's one help cover shows (`AppModel.helpPresentation`).
///
/// Identifiable by the hand-off id for a shield entry, so the same module handed off twice presents twice (05 User
/// Flows G2: route by id, never by slot). Every other entry gets a fresh id, so it presents each time too.
nonisolated struct HelpContext: Identifiable, Hashable, Sendable {
  let id: UUID
  let origin: HelpOrigin

  init(origin: HelpOrigin, id: UUID = UUID()) {
    self.origin = origin
    if case .shield(let handoff) = origin {
      self.id = handoff.id
    } else {
      self.id = id
    }
  }

  /// The shield hand-off, when X1 was opened from a block screen.
  var handoff: ShieldHandoff? {
    if case .shield(let handoff) = origin { return handoff }
    return nil
  }
}
