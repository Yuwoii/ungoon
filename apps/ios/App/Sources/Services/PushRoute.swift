import Foundation

// A tapped remote notification → the screen it opens. The server's payload (backend
// `functions/_shared/push.ts` `buildPayload`) is `{ "aps": {…}, "ungoon": { "type", "request_id"?, "event_id"? } }`:
// the text is worded on the phone from the loc-key, and `ungoon` carries only a closed type and opaque ids (D7).
// Pure Foundation: parsed and tested on Linux; the app delegate (`PushRegistration.swift`) only hands the
// `userInfo` over.

/// The `ungoon` part of a remote notification.
nonisolated struct PushPayload: Sendable, Equatable {
  /// `Message["type"]` in `push.ts`. Unknown values are kept (a newer server) and open Home.
  var type: String
  var requestID: UUID?
  var eventID: UUID?
  /// `aps.category` (an APNs action set, never an app category): `SQUAD` for the squad pushes (Squads K2).
  var category: String?

  init(type: String, requestID: UUID? = nil, eventID: UUID? = nil, category: String? = nil) {
    self.type = type
    self.requestID = requestID
    self.eventID = eventID
    self.category = category
  }

  /// The APNs category of the squad pushes (`functions/_shared/push.ts`).
  static let squadCategory = "SQUAD"

  /// nil for anything without an `ungoon` part (the TA-3a check-in reminder, a malformed payload).
  init?(userInfo: [AnyHashable: Any]) {
    guard let data = userInfo["ungoon"] as? [AnyHashable: Any], let type = data["type"] as? String,
      !type.isEmpty
    else { return nil }
    self.type = type
    requestID = (data["request_id"] as? String).flatMap(UUID.init(uuidString:))
    eventID = (data["event_id"] as? String).flatMap(UUID.init(uuidString:))
    category = (userInfo["aps"] as? [AnyHashable: Any])?["category"] as? String
  }

  /// SQ-6: the local Sunday reminder (`SquadReminderPlan`), the one local notification that carries an `ungoon` part.
  var isSquadCheckInReminder: Bool { type == SquadReminderPlan.type }

  /// SQ-11: `squad_removed` opens K1-Removed (once), not K1-None (`AppModel.showsSquadRemovalNotice`).
  var isSquadRemoval: Bool { type == "squad_removed" }

  var destination: PushDestination {
    // Squads (vault 11 Squads §4 "Push taps open K1"): squad_member_joined, squad_rough_week, squad_cheer,
    // squad_removed, squad_week_complete, and any newer squad type with the SQUAD category. No ids: one squad per user.
    if category == Self.squadCategory || type.hasPrefix("squad_") { return .squad }
    switch type {
    // UR-2 / LV-11, partner side: the friend asks me → P6.
    case "unlock_requested", "weakening_requested":
      return requestID.map(PushDestination.answerRequest) ?? .home
    // UR-2 / UR-4, my own unlock request was answered or ran out → S9.
    case "unlock_approved", "unlock_denied", "unlock_expired":
      return requestID.map(PushDestination.unlockStatus) ?? .home
    // LV-11, my own "Ask partner" weakening request → M2 of that module (M7 states), if it is still open here.
    case "weakening_approved", "weakening_denied", "weakening_expired":
      return requestID.map(PushDestination.weakeningAnswer) ?? .home
    // Tamper kinds (TA-1, TA-3, TA-4, TA-6, TA-7, note 09 §7.2) and the hard moment (SO-4): P7 of that friend.
    case "auth_revoked", "web_blocker_off", "heartbeat_missing", "back_online",
      "protection_restored",
      "module_weakened", "weakening_started", "weakening_cancelled", "threshold_raised", "sos":
      return .alerts
    // PA-2: my invite was accepted → P1.
    case "partner_paired":
      return .partnerTab
    // PA-7 (build 8): someone who supports me asks me to support them too → P9 (Accept / Decline there).
    case "partner_back_requested":
      return .requests
    // PA-5: the other person ended the pairing. Home shows M1-UnpairedCard; the friend is no longer in my list,
    // so P7 could not be opened for them.
    case "partner_unpaired":
      return .home
    default:
      return .home
    }
  }
}

/// Where a push tap goes (resolved against the app state by `AppModel.openPush`).
nonisolated enum PushDestination: Sendable, Hashable {
  /// P6 · Request decision for this request id.
  case answerRequest(UUID)
  /// S9 · Unlock status of my own request (the screen is WP-D's).
  case unlockStatus(UUID)
  /// M2 · the module whose "Ask partner" request this is.
  case weakeningAnswer(UUID)
  /// P7 · Alerts of the friend (the payload names no friend: one friend → their P7, several → P1).
  case alerts
  case partnerTab
  /// P9 · Requests (PA-7, UR-7).
  case requests
  /// K1 · Squad home (a squad push; K1 itself is K5's). `squad_removed` also raises the K1-Removed notice
  /// (`PushPayload.isSquadRemoval`).
  case squad
  case home
}
