import Foundation
import UngoonCore

/// Squads K4: the `squad` Edge Function bodies and the squad response rows (`api/openapi.yaml` `/functions/v1/squad`,
/// `SquadOverview`). Encoded with `LiveWire.encoder()` (snake_case keys, sorted), decoded with `LiveWire.decoder()`.
///
/// PRIVACY (brief D7): the bodies carry an action word plus at most an invite code, another member's opaque account
/// id or two booleans; the check-in, cheer and stats bodies are the UngoonCore squad payloads
/// (`SquadPayloadKeys.allowlist`). Their keys are listed in `squadControlKeys`.
extension LiveWire {
  /// Keys of the squad control bodies (`SquadPayloadKeys.allowlist` covers the check-in, cheer and stats payloads).
  static let squadControlKeys: Set<String> = [
    "action", "code", "user_id", "share_streak", "share_struggling_signal",
  ]

  /// `create`, `invite`, `leave` (`SquadNoArgs`), `join` (`SquadJoin`), `remove` / `block` / `unblock`
  /// (`SquadMemberAction`), `set_sharing` (`SquadSetSharing`). nil fields are left out.
  struct Squad: Encodable {
    var action: String
    var code: String?
    var userId: String?
    var shareStreak: Bool?
    var shareStrugglingSignal: Bool?

    static func plain(_ action: SquadAction) -> Squad { Squad(action: action.rawValue) }
    static func join(_ code: String) -> Squad { Squad(action: SquadAction.join.rawValue, code: code) }
    static func member(_ action: SquadAction, _ user: UUID) -> Squad {
      Squad(action: action.rawValue, userId: LiveWire.id(user))
    }
    static func sharing(streak: Bool?, answer: Bool?) -> Squad {
      Squad(
        action: SquadAction.setSharing.rawValue, shareStreak: streak, shareStrugglingSignal: answer)
    }
  }

  /// `squad_overview()` (`SquadOverview` schema).
  struct SquadOverviewRow: Decodable {
    var state: String
    var role: String
    var memberCount: Int
    var streakWeeks: Int?
    var bestStreakWeeks: Int?
    /// `yyyy-MM-dd`.
    var lastCompleteWeek: String?
    var nextOwnerId: UUID?
    var members: [SquadMemberRow]?
  }

  struct SquadMemberRow: Decodable {
    var userId: UUID
    var displayName: String
    var role: String
    var isMe: Bool
    var checkedIn: Bool?
    var mood: String?
    var overallCurrent: Int?
    var needsEncouragement: Bool?
  }

  /// `pairing` `lookup` with `kind` (Squads K2).
  struct InviteLookupRow: Decodable {
    var kind: String?
    var status: String
    var displayName: String
  }

  /// `invite` → `201 Invite`.
  struct SquadInviteRow: Decodable {
    var inviteCode: String
    var expiresAt: Date
  }

  /// `set_sharing` → `SquadSharing`.
  struct SquadSharingRow: Decodable {
    var shareStreak: Bool
    var shareStrugglingSignal: Bool
  }

  /// `checkin` → `SquadCheckedIn`.
  struct SquadCheckedInRow: Decodable {
    var weekStart: String
    var moodShared: Bool
  }
}
