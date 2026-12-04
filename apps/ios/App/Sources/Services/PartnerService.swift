import Foundation
import UngoonCore

/// The backend seam (Supabase later, brief D8; contract `api/openapi.yaml`). Phase 0 ships only
/// `FakePartnerService` (no network yet).
///
/// PRIVACY (brief D7): every outbound argument is a typed UngoonCore payload (`HeartbeatPayload`,
/// `UnlockRequestPayload`, `TamperEventPayload`, `StreakCountPayload`) or a slot/level enum. There is deliberately no
/// method that accepts free text, a selection, a token or a domain.
protocol PartnerService: AnyObject {
  // Account (P2, T2; ON-5, PR-4)
  func currentAccount() async -> Account?
  func signInWithApple() async throws(PartnerError) -> Account
  func sendMagicLink(to email: String) async throws(PartnerError)
  func setDisplayName(_ name: String) async throws(PartnerError) -> Account
  /// PR-5: writes `profiles.discreet_notifications` (PATCH /rest/v1/profiles). The server builds the partner's
  /// pushes from this column only, so it must be set at account creation (ON-5) and on every T4 change.
  func setNotificationPrivacy(discreet: Bool) async throws(PartnerError)
  func signOut() async
  /// T2 export: what the server holds (JSON), for the share sheet.
  func exportData() async throws(PartnerError) -> Data
  func deleteAccount() async throws(PartnerError)

  // Pairing (P1, P3, P4, P8; PA-1 … PA-6)
  func myPartner() async throws(PartnerError) -> MyPartnerState
  func friends() async throws(PartnerError) -> [FriendSummary]
  func createInvite() async throws(PartnerError) -> Invite
  func cancelInvite() async throws(PartnerError)
  /// P4: returns the inviter's display name for P4-Confirm.
  func lookUpInvite(code: String) async throws(PartnerError) -> String
  func acceptInvite(code: String) async throws(PartnerError) -> FriendSummary
  /// PA-5: ends the pairing with my partner at once, at any level; never gated and never a weakening. The server
  /// tells the other person with a tamper-style alert (who and when only) and cancels the pairing's open requests.
  func unpair() async throws(PartnerError)
  /// PA-5 · M1-UnpairedCard (`list_partner_notices`): my undismissed notices, newest first; usually none or one.
  /// Only the person who did not unpair has one.
  func listPartnerNotices() async throws(PartnerError) -> [PartnerNotice]
  /// "Got it" (`dismiss_partner_notice`, `p_id`): idempotent for my own notice; `.notFound` for any other id,
  /// including one the server already deleted (30 days after it was created).
  func dismissPartnerNotice(_ id: UUID) async throws(PartnerError)

  // Partner side (P5, P6, P7)
  func overview(friend: UUID) async throws(PartnerError) -> FriendOverview
  func answer(request: UUID, with answer: RequestAnswer) async throws(PartnerError)
  func alerts(friend: UUID) async throws(PartnerError) -> [PartnerAlert]

  // User side (M7, S8, X5, TA-1 … TA-4)
  func sendUnlockRequest(_ payload: UnlockRequestPayload) async throws(PartnerError)
  func sendWeakeningRequest(slot: ModuleSlot, from: Level, to: Level) async throws(PartnerError)
    -> UUID
  func weakeningRequestStatus(_ id: UUID) async throws(PartnerError) -> OutgoingRequestStatus
  func withdrawWeakeningRequest(_ id: UUID) async throws(PartnerError)
  /// X5: sender and time only (SO-4).
  func sendSOSPing() async throws(PartnerError)
  func sendHeartbeat(_ payload: HeartbeatPayload) async throws(PartnerError)
  func reportTamper(_ event: TamperEventPayload) async throws(PartnerError)
}
