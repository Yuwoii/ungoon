import Foundation
import UngoonCore

/// The backend seam (Supabase later, brief D8; contract `api/openapi.yaml`). Phase 0 ships only
/// `FakePartnerService` (no network yet).
///
/// PRIVACY (brief D7): every outbound argument is a typed UngoonCore payload (`HeartbeatPayload`,
/// `UnlockRequestPayload`, `TamperEventPayload`, `StreakCountPayload` / `StreakCountSnapshot`) or a slot/level enum. There is deliberately no
/// method that accepts free text, a selection, a token or a domain.
protocol PartnerService: AnyObject {
  // Account (P2, T2; ON-5, PR-4)
  func currentAccount() async -> Account?
  func signInWithApple() async throws(PartnerError) -> Account
  func sendMagicLink(to email: String) async throws(PartnerError)
  /// P2 offers "Email me a link" only when the backend has email sign-in (the live build is Sign in with Apple only).
  var supportsEmailSignIn: Bool { get }
  /// P2-DisplayName prefill after a FIRST sign-in (no profile yet): Apple's given name, at most 30 characters, kept
  /// on the phone only until the user saves a name. nil otherwise.
  var signInNameSuggestion: String? { get }
  func setDisplayName(_ name: String) async throws(PartnerError) -> Account
  /// PR-5: writes `profiles.discreet_notifications` (PATCH /rest/v1/profiles). The server builds the partner's
  /// pushes from this column only, so it must be set at account creation (ON-5) and on every T4 change.
  func setNotificationPrivacy(discreet: Bool) async throws(PartnerError)
  /// PA-8: writes `profiles.partner_view` (PATCH /rest/v1/profiles): whether my partner's reads and pushes carry
  /// module kinds (`per_module`) or the overall state only (`overall`, the server's default). Returns only once the
  /// server has it; `per_module` without a profile row is an error, never a silent success.
  func setPartnerView(_ view: PartnerView) async throws(PartnerError)
  /// PA-8: what the server holds about my own sharing (`rpc/my_partner_sharing`). My own data only.
  func partnerSharing() async throws(PartnerError) -> PartnerSharing
  func signOut() async
  /// §8.3 / ON-7: registers this install's APNs token (`rpc/register_device_token`: `p_device_id`, `p_apns_token`,
  /// `p_apns_env`). Signed in only.
  func registerPushToken(_ registration: DeviceTokenRegistration) async throws(PartnerError)
  /// §8.3: removes this install's row (`rpc/unregister_device_token`, `p_device_id`), before sign-out and when the
  /// last pairing ends. Idempotent: no row is not an error.
  func deletePushToken(deviceID: UUID) async throws(PartnerError)
  /// §8.3: after every successful sign-in (`rpc/claim_device`, `p_device_id`): the server drops other accounts'
  /// rows for this install, so a phone that changed accounts never pushes to the previous one.
  func claimDevice(deviceID: UUID) async throws(PartnerError)
  /// T2 export: what the server holds (JSON), for the share sheet.
  func exportData() async throws(PartnerError) -> Data
  /// T2 "Delete account". For an Apple account the Sign in with Apple sheet comes first: closing it throws
  /// `.cancelled` and nothing is deleted. The result says whether the Apple sign-in was revoked too
  /// (guideline 5.1.1(v)); a revoke that did not work never stops the deletion. `revokeApple: false` is the
  /// fallback after a closed sheet (T2-DeleteConfirm "Delete without Apple confirmation", PR-4): no sheet, no
  /// `revoke-apple`, and an Apple account reports `.notConfirmed` so T2-Deleted shows the manual hint.
  @discardableResult
  func deleteAccount(revokeApple: Bool) async throws(PartnerError) -> AppleRevocation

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
  /// PA-5 from the other side (P5 "Stop being {name}'s partner"): ends my role as partner of the friend with this user
  /// id. Same server call and same notice as `unpair()`; my own partner, if any, is not touched.
  func stopSupporting(friend: UUID) async throws(PartnerError)
  /// PA-5 · M1-UnpairedCard (`list_partner_notices`): my undismissed notices, newest first; usually none or one.
  /// Only the person who did not unpair has one.
  func listPartnerNotices() async throws(PartnerError) -> [PartnerNotice]
  /// "Got it" (`dismiss_partner_notice`, `p_id`): idempotent for my own notice; `.notFound` for any other id,
  /// including one the server already deleted (30 days after it was created).
  func dismissPartnerNotice(_ id: UUID) async throws(PartnerError)

  // Partner-back (PA-7, build 8) and the Requests list (UR-7, P9)
  /// `rpc/pending_partner_back`: my open partner-back requests, incoming and outgoing, newest first.
  func pendingPartnerBack() async throws(PartnerError) -> [PartnerBackRequest]
  /// P1 / P5 "Ask {name} to be my partner too" (`pairing` `request_back`) for the friend with this user id (the
  /// person I support). An open request is returned as it is (idempotent).
  func requestPartnerBack(friend: UUID) async throws(PartnerError) -> PartnerBackRequest
  /// P9-PartnerBack Accept / Decline (`pairing` `respond_back`). Accept makes the pairing mutual.
  func respondPartnerBack(_ id: UUID, accept: Bool) async throws(PartnerError)
  /// P1-AskedBack "Cancel request" (`pairing` `cancel_back`).
  func cancelPartnerBack(_ id: UUID) async throws(PartnerError)
  /// P9 "To answer": every pending unlock and weakening request from the people I support, newest first (the same
  /// rows P5 / P6 read, `unlock_requests` under partner RLS).
  func incomingRequests() async throws(PartnerError) -> [PartnerRequest]

  // Partner side (P5, P6, P7)
  func overview(friend: UUID) async throws(PartnerError) -> FriendOverview
  func answer(request: UUID, with answer: RequestAnswer) async throws(PartnerError)
  func alerts(friend: UUID) async throws(PartnerError) -> [PartnerAlert]

  // User side (M7, S8, X5, TA-1 … TA-4)
  func sendUnlockRequest(_ payload: UnlockRequestPayload) async throws(PartnerError)
  /// LV-11 "Ask partner": `change` is the KIND of the weakening (`weaken_change`, never its target); `to` is sent
  /// only for `.lowerLevel`.
  func sendWeakeningRequest(
    slot: ModuleSlot, from: Level, to: Level, change: WeakeningReason
  ) async throws(PartnerError) -> UUID
  func weakeningRequestStatus(_ id: UUID) async throws(PartnerError) -> OutgoingRequestStatus
  func withdrawWeakeningRequest(_ id: UUID) async throws(PartnerError)
  /// X5: sender and time only (SO-4).
  func sendSOSPing() async throws(PartnerError)
  func sendHeartbeat(_ payload: HeartbeatPayload) async throws(PartnerError)
  func reportTamper(_ event: TamperEventPayload) async throws(PartnerError)
  /// PA-4 / ST-4 (build 8): replaces my whole module set on the server (`rpc/publish_module_states`, `p_modules`;
  /// `[]` deletes all), so the partner's P5 shows kind, on/off, level and lock end. Typed payloads only (D7).
  func publishModuleStates(_ states: [ModuleStatePayload]) async throws(PartnerError)
  /// R2-2 / ST-3 (ST-4): replaces my whole set of streak counts on the server (`rpc/publish_streak_counts`,
  /// `p_counts`; `[]` deletes all): per module kind + slot, current and best streak and the last closed day. Counts
  /// only (D7). The server refuses it (`UG_NO_PARTNER` → `.server`) unless I have an active partner of my own.
  func publishStreakCounts(_ snapshot: StreakCountSnapshot) async throws(PartnerError)

  // S8 / S9 (UR-1 … UR-5; build 6 WP-D)
  /// S8 Send: `createUnlockRequest` (POST /functions/v1/unlock-request, body `UnlockRequestCreate` =
  /// `UnlockRequestPayload`). Returns the created row (201 `request`). `429 rate_limited` → `.rateLimited(retryAt:)`.
  func createUnlockRequest(_ payload: UnlockRequestPayload) async throws(PartnerError)
    -> OutgoingUnlockRequest
  /// S9: re-reads one of my own requests from the backend (`listUnlockRequests`, GET /rest/v1/unlock_requests
  /// `?id=eq.<uuid>`), never from push content alone (UR-3). Unknown id → `.notFound`.
  func unlockRequest(_ id: UUID) async throws(PartnerError) -> OutgoingUnlockRequest
  /// S9-Waiting "Withdraw": cancels my own pending request (status → `cancelled`). Already answered or expired →
  /// `.requestClosed`.
  func withdrawUnlockRequest(_ id: UUID) async throws(PartnerError)
}

extension PartnerService {
  /// T2 "Delete account" with the Apple sheet (the normal path).
  @discardableResult
  func deleteAccount() async throws(PartnerError) -> AppleRevocation {
    try await deleteAccount(revokeApple: true)
  }
}
