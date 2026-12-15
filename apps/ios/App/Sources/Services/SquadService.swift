import Foundation
import UngoonCore

// Squads K4 (vault "11 Squads" §7, §9): the app's squad seam. A separate protocol, so `PartnerService` does not
// widen (§9). The live one (`LiveSquadService`) calls the `squad` Edge Function and two RPCs over the same
// `PartnerTransport` as `LivePartnerService`; `FakeSquadService` serves the Simulator, previews and tests (NFR-6).
//
// PRIVACY (brief D7): every outbound argument is an opaque account id, an invite code, a typed UngoonCore squad
// payload (`SquadCheckInPayload`, `SquadCheerPayload`, `SquadStatsPayload`) or a boolean. There is no method that
// takes a name, free text, a module, a time of day or anything about an app or site.

/// K1 (SQ-4, SQ-5): what `squad_overview()` returns for my squad. Current ISO week only (`lastCompleteWeek`: or last week).
nonisolated struct SquadOverview: Sendable, Hashable {
  var phase: SquadPhase
  /// My own role.
  var role: SquadRole
  var memberCount: Int
  /// nil while Forming (frozen, not shown); 0 after a missed week (D6).
  var streakWeeks: Int?
  var bestStreakWeeks: Int?
  /// SQ-7: the Monday of the last week the squad completed, by the server's rule (a member who joined that week is
  /// exempt). This or last week only, never from before I joined; nil while Forming or when there is none.
  var lastCompleteWeek: LocalDay?
  /// SQ-10: who becomes owner when I leave. Only when I am the owner and not alone.
  var nextOwnerID: UUID?
  /// Sorted by display name (the server's order).
  var members: [SquadMemberSummary]

  var me: SquadMemberSummary? { members.first(where: \.isMe) }
  /// "Invite N more" (K1-Forming).
  var membersNeededToActivate: Int { SquadRules.membersNeededToActivate(memberCount: memberCount) }
  /// "{owner}'s squad" (no squad names, §1).
  var ownerName: String? { members.first { $0.role == .owner }?.displayName }
  var nextOwnerName: String? { members.first { $0.id == nextOwnerID }?.displayName }
}

/// One row of K1. Everything a member can see about another member (SQ-5), nothing more.
nonisolated struct SquadMemberSummary: Sendable, Hashable, Identifiable {
  /// Opaque account id: the target of cheer / remove / block, never shown.
  var id: UUID
  var displayName: String
  var role: SquadRole
  var isMe: Bool
  /// "Weekly check-in ✓ / not yet"; nil while Forming.
  var checkedIn: Bool?
  /// Only with the member's consent, and another member's only after I answered this week (D5).
  var mood: SquadWeekMood?
  /// The kind-free overall streak; nil = "—" (not shared, stale > 7 days, or Forming).
  var overallStreak: Int?
  /// "Could use some encouragement this week" (opt-in + Rough, shown once I answered).
  var needsEncouragement: Bool
}

/// K3: a fresh squad code (shown once; the server keeps only its hash).
nonisolated struct SquadInvite: Sendable, Hashable {
  var code: String
  var expiresAt: Date
}

/// P4: what a code leads to before joining (`pairing` `lookup`, `kind`). The inviter's name only, never a size (D3).
nonisolated enum InviteLookup: Sendable, Hashable {
  /// A partner code: P4-Confirm runs the partner path (`PartnerService.lookUpInvite`).
  case partner(inviterName: String)
  /// P4-Squad.
  case squad(inviterName: String)
  /// P4-InSquad: a valid squad code, but I am already in a squad.
  case squadWhileInSquad(inviterName: String)
}

/// K6 toggles (`squad_members.share_streak`, `share_struggling_signal`).
nonisolated struct SquadSharing: Sendable, Hashable {
  /// SQ-13 "Share my streak" (default on).
  var shareStreak: Bool
  /// SQ-8 / D5 "Let my squad see my weekly answer" (default off).
  var shareAnswer: Bool
}

/// Squad failures, as the screens need them (no raw codes reach the UI, wireframes §2.1).
nonisolated enum SquadError: Error, Sendable, Hashable {
  case offline
  case notSignedIn
  /// `UG_NOT_FOUND`: I am in no squad (K1-None), or the member is no longer in it.
  case notInSquad
  /// SQ-1 / P4-InSquad: one squad per user.
  case alreadyInSquad
  /// K3-Full: members + open codes = 8.
  case squadFull
  /// D2: 3 open codes already.
  case inviteLimit
  /// P4-Error: one generic error (D13: unknown, expired, used, full, removed or blocked).
  case invalidCode
  /// The shared invite-code brake (PA-2).
  case rateLimited(retryAt: Date)
  /// SQ-6: the week is outside the server's window (the phone's clock is far off).
  case invalidWeek
  /// K5-CheerLimit (1 per member per day, 20 per squad per day).
  case cheerLimit
  case server
}

protocol SquadService: AnyObject {
  /// K1: my squad; nil = I am in no squad (K1-None).
  func overview() async throws(SquadError) -> SquadOverview?
  /// P4: kind and inviter of a code (shares the partner code brake; failures count).
  func lookUpInvite(code: String) async throws(SquadError) -> InviteLookup
  /// K2 "Start a squad" (SQ-1).
  func create() async throws(SquadError)
  /// K3 (SQ-2).
  func createInvite() async throws(SquadError) -> SquadInvite
  /// P4-Squad "Join" (SQ-3).
  func join(code: String) async throws(SquadError)
  /// K6 "Leave the squad" (SQ-10): silent.
  func leave() async throws(SquadError)
  /// K5 owner "Remove" (SQ-11).
  func remove(member: UUID) async throws(SquadError)
  /// K4 (SQ-6). Returns whether the server stored the mood (only with the opt-in, D5).
  @discardableResult
  func checkIn(_ payload: SquadCheckInPayload) async throws(SquadError) -> Bool
  /// K6 toggles; nil = unchanged. Both nil reads the current flags.
  func setSharing(shareStreak: Bool?, shareAnswer: Bool?) async throws(SquadError) -> SquadSharing
  /// K5 "Cheer" (SQ-9).
  func cheer(_ payload: SquadCheerPayload) async throws(SquadError)
  /// K5 "Block" / unblock (SQ-12).
  func block(member: UUID) async throws(SquadError)
  func unblock(member: UUID) async throws(SquadError)
  /// SQ-16: the kind-free overall streak (`publish_squad_stats`), from the day-close hook.
  func publishStats(_ payload: SquadStatsPayload) async throws(SquadError)
}
