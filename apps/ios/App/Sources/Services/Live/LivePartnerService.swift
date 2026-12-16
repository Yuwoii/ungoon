import Foundation
import UngoonCore

/// Sign in with Apple as the live service needs it (`AppleSignInCoordinator` on the device, a fake in tests).
protocol AppleIDTokenProviding: AnyObject {
  /// Shows the system sheet and returns Apple's ID token, the raw nonce whose SHA-256 Apple saw, and Apple's
  /// one-time authorization code (P2 sign-in and T2 "Delete account").
  func requestCredential() async throws(TransportError) -> AppleIDCredential
}

/// What Sign in with Apple hands back. `givenName` is a prefill only (P2 asks for the display name).
nonisolated struct AppleIDCredential: Sendable, Hashable {
  var idToken: String
  var rawNonce: String
  var givenName: String?
  /// `ASAuthorizationAppleIDCredential.authorizationCode` (UTF-8): single use, valid 5 minutes. Only
  /// `deleteAccount` sends it (to `revoke-apple`); sign-in ignores it. Never logged or stored.
  var authorizationCode: String? = nil
}

/// Build 6: the real backend (Supabase, brief D8), contract `api/openapi.yaml`. Pure Foundation + UngoonCore: every
/// network call goes through `PartnerTransport`, so this file is type-checked and tested on Linux
/// (`LivePartnerServiceTests` with `FakePartnerTransport`).
///
/// Mapping (method → operation):
/// - account: `currentAccount` / `setDisplayName` / `setNotificationPrivacy` → `GET`/`POST`/`PATCH /rest/v1/profiles`;
///   `signInWithApple` → transport `signInWithApple` (native ID token); `exportData` → `rpc/export_my_data`;
///   `deleteAccount` → for an Apple account a fresh Sign in with Apple sheet and `functions/v1/revoke-apple`
///   (guideline 5.1.1(v)), then `pairing` `end` for every open pairing, then `rpc/delete_my_account` (migration
///   20261210000100), then sign-out.
/// - pairing: `createInvite` / `acceptInvite` / `cancelInvite` / `unpair` → `functions/v1/pairing`
///   (`create_invite` / `accept` / `end`); `myPartner` → `GET /rest/v1/partnerships` (+ the partner's profile);
///   `friends` → `rpc/partner_overview` (+ `partner_modules`, `partner_tamper_events` per friend);
///   `listPartnerNotices` / `dismissPartnerNotice` → the RPCs of the same name.
/// - partner side: `overview` → `partner_overview`, `partner_modules`, `unlock_request_counts` and the friend's
///   newest row of `rpc/partner_requests` (never the table: the RPC leaves the module out without consent, PA-8);
///   `incomingRequests` → the same RPC; `alerts` → `partner_tamper_events` (+ `last_sos_at`); `answer` →
///   `functions/v1/unlock-respond`.
/// - consent (PA-8): `setPartnerView` → `PATCH /rest/v1/profiles` (`partner_view`); `partnerSharing` →
///   `rpc/my_partner_sharing`.
/// - push (§8.3): `registerPushToken` / `deletePushToken` → `rpc/register_device_token` /
///   `rpc/unregister_device_token`.
/// - user side: `sendUnlockRequest` / `createUnlockRequest` / `sendWeakeningRequest` → `functions/v1/unlock-request`;
///   `unlockRequest` → `GET /rest/v1/unlock_requests`;
///   `weakeningRequestStatus` → `GET /rest/v1/unlock_requests`; `sendSOSPing` → `functions/v1/sos` (`{}`);
///   `sendHeartbeat` → `functions/v1/heartbeat`; `reportTamper` → `functions/v1/tamper-report`.
///
/// - `lookUpInvite` → `functions/v1/pairing` `lookup`; `withdrawUnlockRequest` / `withdrawWeakeningRequest` →
///   `rpc/withdraw_request`.
///
/// Contract gap (build 6): no email sign-in (Sign in with Apple only).
///
/// PRIVACY (brief D7): request bodies are UngoonCore payloads or `LiveWire` control bodies only.
final class LivePartnerService: PartnerService {
  private let transport: any PartnerTransport
  private let apple: any AppleIDTokenProviding
  private let clock: () -> Date

  private enum ProfileState: Equatable {
    case unknown
    case missing
    case present(String)
  }

  /// The signed-in user's `profiles` row, as far as this launch knows it.
  private var profile: ProfileState = .unknown
  private var profileOwner: UUID?
  /// Whether the signed-in session has an `apple` identity (`TransportSession.isAppleUser`). The one source for
  /// `Account.method` (T2's method line and the delete confirm sentence) and for the Apple sheet at "Delete
  /// account", so the two always agree. Kept by `requireSession()`, `currentAccount()` and `signInWithApple()`.
  private var sessionIsApple = false
  /// PR-5: the last discreet value the app asked for; written with the profile when it does not exist yet.
  private var discreetWanted: Bool?
  /// The invite this launch created: the server keeps only the code's hash, so a pending invite from an earlier
  /// launch cannot be shown again (P1 then offers a new one, which revokes the old).
  private var lastInvite: Invite?
  /// Inviter names from `lookup`, by normalised code: P4-Confirm's name, reused by `accept` (P4-AlreadyPaired and
  /// the new friend's row). Memory only.
  private var inviterNames: [String: String] = [:]
  /// S8 / S9: the newest unlock request this launch sent (`unlock-request` returns it).
  private(set) var lastUnlockRequestID: UUID?
  /// PA-7: the asker's name per incoming partner-back request (from `pending_partner_back`), for the
  /// `already_has_partner` message at Accept. Memory only.
  private var partnerBackNames: [UUID: String] = [:]

  init(
    transport: any PartnerTransport, apple: any AppleIDTokenProviding,
    clock: @escaping () -> Date = { Date() }
  ) {
    self.transport = transport
    self.apple = apple
    self.clock = clock
  }

  // MARK: Account (P2, T2)

  func currentAccount() async -> Account? {
    guard let session = await transport.session() else {
      forgetSession()
      return nil
    }
    sessionIsApple = session.isAppleUser
    if profileOwner != session.userID || profile == .unknown {
      try? await loadProfile(session.userID)
    }
    return account
  }

  func signInWithApple() async throws(PartnerError) -> Account {
    let credential: AppleIDCredential
    do {
      credential = try await apple.requestCredential()
    } catch {
      throw LiveErrorMapping.map(error)
    }
    let session: TransportSession
    do {
      session = try await transport.signInWithApple(
        idToken: credential.idToken, nonce: credential.rawNonce)
    } catch {
      throw LiveErrorMapping.map(error)
    }
    forgetSession()
    sessionIsApple = session.isAppleUser
    try await loadProfile(session.userID)
    // Apple sends the name only on the very first authorisation; it prefills P2 and is never sent anywhere.
    if profile == .missing {
      let given = credential.givenName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      let clipped = String(given.prefix(Account.displayNameLength.upperBound))
      signInNameSuggestion = clipped.isEmpty ? nil : clipped
    }
    return account ?? Account(displayName: "", method: accountMethod)
  }

  /// Build 6 is Sign in with Apple only (plan risk 2): Supabase's own mailer is for tests, and magic links need a
  /// domain Ungoon does not own. P2 hides the email path (`supportsEmailSignIn`).
  func sendMagicLink(to email: String) async throws(PartnerError) {
    throw .server
  }

  var supportsEmailSignIn: Bool { false }
  private(set) var signInNameSuggestion: String?

  func setDisplayName(_ name: String) async throws(PartnerError) -> Account {
    guard Account.displayNameLength.contains(name.count), !name.contains(where: \.isNewline) else {
      throw .server
    }
    let user = try await requireUser()
    if profile == .unknown { try await loadProfile(user) }
    if profile == .missing {
      let create = LiveWire.ProfileCreate(
        id: LiveWire.id(user), displayName: name, discreetNotifications: discreetWanted)
      let (status, data) = try await rest(.post, "profiles", [], body: create)
      if status != 409 { try check(status, data) }
      if status == 409 { try await patchProfile(user, LiveWire.ProfileUpdate(displayName: name)) }
    } else {
      try await patchProfile(user, LiveWire.ProfileUpdate(displayName: name))
    }
    profile = .present(name)
    signInNameSuggestion = nil
    return Account(displayName: name, method: accountMethod)
  }

  func setNotificationPrivacy(discreet: Bool) async throws(PartnerError) {
    let user = try await requireUser()
    discreetWanted = discreet
    if profile == .unknown { try await loadProfile(user) }
    // No profile yet (P2 name still open): the value goes into the profile when it is created.
    guard profile != .missing else { return }
    try await patchProfile(user, LiveWire.ProfileUpdate(discreetNotifications: discreet))
  }

  /// PA-8. Without a profile the server default (`overall`) holds already; kinds can only be opened on a real row.
  func setPartnerView(_ view: PartnerView) async throws(PartnerError) {
    let user = try await requireUser()
    if profile == .unknown { try await loadProfile(user) }
    guard profile != .missing else {
      if view == .overall { return }
      throw .server
    }
    try await patchProfile(user, LiveWire.ProfileUpdate(partnerView: view))
  }

  /// PA-8. No row = no profile yet: the server default, nothing sent.
  func partnerSharing() async throws(PartnerError) -> PartnerSharing {
    _ = try await requireUser()
    let rows: [LiveWire.SharingRow] = try await decode(rpc("my_partner_sharing", LiveWire.Empty()))
    guard let row = rows.first else { return PartnerSharing(view: .overall) }
    return PartnerSharing(
      view: row.partnerView, publishedKinds: Set(row.publishedKinds),
      earlierKinds: Set(row.earlierKinds))
  }

  func signOut() async {
    await transport.signOut()
    forgetSession()
  }

  /// §8.3 / ON-7: `rpc/register_device_token` (`p_device_id`, `p_apns_token`, `p_apns_env`; WP-A, migration
  /// 20261210000100). The server upserts this install's row; the token is the APNs address, never a Screen Time
  /// token.
  func registerPushToken(_ registration: DeviceTokenRegistration) async throws(PartnerError) {
    _ = try await requireUser()
    _ = try await rpc(
      "register_device_token",
      LiveWire.DeviceTokenParams(
        pDeviceId: LiveWire.id(registration.deviceID), pApnsToken: registration.apnsToken,
        pApnsEnv: registration.apnsEnv.rawValue))
  }

  /// §8.3: `rpc/unregister_device_token` (`p_device_id`); no row is not an error.
  func deletePushToken(deviceID: UUID) async throws(PartnerError) {
    _ = try await requireUser()
    _ = try await rpc(
      "unregister_device_token", LiveWire.DeviceIDParams(pDeviceId: LiveWire.id(deviceID)))
  }

  /// `rpc/claim_device {p_device_id}` (void): after every sign-in, so other accounts' rows for this install go.
  func claimDevice(deviceID: UUID) async throws(PartnerError) {
    _ = try await requireUser()
    _ = try await rpc("claim_device", LiveWire.DeviceIDParams(pDeviceId: LiveWire.id(deviceID)))
  }

  func exportData() async throws(PartnerError) -> Data {
    _ = try await requireUser()
    return try await rpc("export_my_data", LiveWire.Empty())
  }

  /// T2 "Delete account" (PR-4, `deleteMyAccount`). For an Apple account, first the Sign in with Apple sheet
  /// gives a fresh one-time code and `revoke-apple` revokes the app's Apple tokens (guideline 5.1.1(v)); closing
  /// the sheet throws `.cancelled` and nothing is sent or deleted. Any other revoke failure (no code, offline, an
  /// error answer, key not set yet) never blocks deletion: the result is `.notConfirmed`. Then every open pairing
  /// (active in either role, mutual = both rows, and a pending invite) is ended through `pairing` `end`, so the
  /// counterpart gets the "{name} left" push with the name; then `rpc/delete_my_account` (204, idempotent) deletes
  /// the account and every row; then this device signs out. A pairing that is already gone (`not_found`) is
  /// skipped.
  ///
  /// If a later step fails, the Apple authorization is already revoked while the user is still signed in to
  /// Ungoon (the Supabase session does not depend on Apple's token); "Try again" shows the sheet again and revokes
  /// again, which is harmless.
  ///
  /// `revokeApple: false` is the fallback after a closed sheet (PR-4: deletion is never blocked; iOS may report
  /// a phone with no Apple Account as `.cancelled`, not `.failed`): no sheet and no `revoke-apple`; an Apple
  /// account then reports `.notConfirmed`, so T2-Deleted shows the manual hint.
  @discardableResult
  func deleteAccount(revokeApple: Bool) async throws(PartnerError) -> AppleRevocation {
    // Signed-out check first: a signed-out user never sees the Apple sheet.
    let session = try await requireSession()
    var revocation = AppleRevocation.notNeeded
    if session.isAppleUser && !revokeApple {
      revocation = .notConfirmed
    } else if session.isAppleUser {
      do {
        let credential = try await apple.requestCredential()
        revocation = await revokeAppleAuthorization(credential.authorizationCode)
      } catch .cancelled {
        // The user backed out: nothing deleted, nothing sent.
        throw .cancelled
      } catch {
        // The sheet failed (e.g. no Apple Account on the phone): delete anyway (TN3194).
        revocation = .notConfirmed
      }
    }
    // RLS returns my own pairings as requester (any status) and active ones where I am the partner.
    let open: [LiveWire.IDRow] = try await decode(
      rest(.get, "partnerships", [item("select", "id"), item("status", "in.(pending,active)")]))
    for pairing in open {
      do {
        _ = try await invoke("pairing", LiveWire.Pairing.end(pairing.id), context: .pairing)
      } catch  where error == .notFound {
        continue
      }
    }
    _ = try await rpc("delete_my_account", LiveWire.Empty())
    await signOut()
    return revocation
  }

  /// `revoke-apple` with Apple's one-time code. Never throws and never blocks deletion: only a 200 with
  /// `revoked: true` counts as revoked.
  private func revokeAppleAuthorization(_ code: String?) async -> AppleRevocation {
    guard let code, !code.isEmpty,
      let body = try? encode(LiveWire.RevokeApple(authorizationCode: code))
    else { return .notConfirmed }
    let answer: (Int, Data)
    do {
      answer = try await transport.invoke(function: "revoke-apple", body: body)
    } catch {
      return .notConfirmed
    }
    guard answer.0 == 200,
      (try? LiveWire.decoder().decode(LiveWire.RevokeAppleResult.self, from: answer.1))?.revoked
        == true
    else { return .notConfirmed }
    return .revoked
  }

  // MARK: Pairing (P1, P3, P4, P8)

  func myPartner() async throws(PartnerError) -> MyPartnerState {
    let user = try await requireUser()
    let rows: [LiveWire.PartnershipRow] = try await decode(
      rest(
        .get, "partnerships",
        [
          item(
            "select",
            "id,requester_id,partner_id,status,mutual,created_at,accepted_at,invite_expires_at"),
          item("requester_id", "eq.\(LiveWire.id(user))"),
          item("status", "in.(pending,active)"),
          item("order", "created_at.desc"),
        ]))
    // Build 8 (PA-7): a pending row WITH `partner_id` is my partner-back request to someone I support, never my
    // own code invite (code invites have `partner_id` null).
    if let active = rows.first(where: { $0.status == "active" }), let partner = active.partnerId {
      let names = try await profiles([partner])
      return .paired(
        PartnerLink(
          displayName: names[partner] ?? "", since: active.acceptedAt ?? active.createdAt,
          isMutual: active.mutual))
    }
    if rows.contains(where: { $0.status == "pending" && $0.partnerId == nil }), let invite = lastInvite,
      invite.expiresAt > clock()
    {
      return .invitePending(invite)
    }
    return .none
  }

  func friends() async throws(PartnerError) -> [FriendSummary] {
    _ = try await requireUser()
    var result: [FriendSummary] = []
    for row in try await overviewRows() {
      let modules = try await moduleRows(row.userId)
      let events = try await tamperRows(row.userId)
      result.append(summary(row, modules: modules, events: events))
    }
    return result
  }

  func createInvite() async throws(PartnerError) -> Invite {
    _ = try await requireUser()
    let created: LiveWire.InviteCreated = try await decode(
      invoke("pairing", LiveWire.Pairing.createInvite, context: .pairing))
    let base = AppBrand.inviteLinkHost  // privacy-ok: own invite link
    let address = "https://" + base + "/i/" + created.inviteCode
    let link = URL(string: address) ?? URL(filePath: "/")  // privacy-ok: own invite link
    let invite = Invite(code: created.inviteCode, link: link, expiresAt: created.expiresAt)
    lastInvite = invite
    return invite
  }

  func cancelInvite() async throws(PartnerError) {
    for id in try await ownPartnershipIDs(status: "pending") {
      _ = try await invoke("pairing", LiveWire.Pairing.end(id), context: .pairing)
    }
    lastInvite = nil
  }

  /// P4 (`pairing` `lookup`): the inviter's display name for P4-Confirm, or the P4 state the code leads to. A
  /// failed lookup counts against the same failure budget as `accept` (404 `invalid_code`, 429 with `retry_at`).
  func lookUpInvite(code: String) async throws(PartnerError) -> String {
    let normalised = InviteCode.normalise(code)
    guard InviteCode.isComplete(normalised) else { throw .invalidCode }
    if let own = lastInvite, own.code == normalised, own.expiresAt > clock() { throw .ownInvite }
    _ = try await requireUser()
    let found: LiveWire.PairingLookup = try await decode(
      invoke("pairing", LiveWire.Pairing.lookup(normalised), context: .accept))
    inviterNames[normalised] = found.displayName
    switch found.status {
    case "ok": return found.displayName
    case "self_pairing": throw .ownInvite
    case "inviter_has_partner": throw .alreadyPaired(name: found.displayName)
    case "partner_limit": throw .partnerCap
    default: throw .server
    }
  }

  func acceptInvite(code: String) async throws(PartnerError) -> FriendSummary {
    _ = try await requireUser()
    let normalised = InviteCode.normalise(code)
    let name: String
    if let known = inviterNames[normalised] {
      name = known
    } else {
      name = try await lookUpInvite(code: normalised)
    }
    let accepted: LiveWire.Accepted = try await decode(
      invoke(
        "pairing", LiveWire.Pairing.accept(normalised), context: .accept, inviterName: name))
    inviterNames[normalised] = nil
    let row = try? await overviewRows().first { $0.partnershipId == accepted.partnershipId }
    guard let row else {
      return FriendSummary(
        id: accepted.partnershipId, displayName: name, isMutual: accepted.mutual, modulesOn: 0,
        openAlerts: 0)
    }
    return summary(row, modules: [], events: [])
  }

  func unpair() async throws(PartnerError) {
    for id in try await ownPartnershipIDs(status: "active") {
      _ = try await invoke("pairing", LiveWire.Pairing.end(id), context: .pairing)
    }
  }

  func stopSupporting(friend: UUID) async throws(PartnerError) {
    _ = try await requireUser()
    // Already ended (by them, or by an earlier try): nothing to do.
    guard let row = try await overviewRows().first(where: { $0.userId == friend }) else { return }
    _ = try await invoke("pairing", LiveWire.Pairing.end(row.partnershipId), context: .pairing)
  }

  func listPartnerNotices() async throws(PartnerError) -> [PartnerNotice] {
    _ = try await requireUser()
    let data = try await rpc("list_partner_notices", LiveWire.Empty())
    do {
      return PartnerNotice.newestFirst(try PartnerNotice.decodeList(from: data))
    } catch {
      throw .server
    }
  }

  func dismissPartnerNotice(_ id: UUID) async throws(PartnerError) {
    _ = try await requireUser()
    _ = try await rpc("dismiss_partner_notice", LiveWire.NoticeParams(pId: LiveWire.id(id)))
  }

  // MARK: Partner-back (PA-7) and the Requests list (UR-7)

  func pendingPartnerBack() async throws(PartnerError) -> [PartnerBackRequest] {
    _ = try await requireUser()
    let rows: [LiveWire.PartnerBackRow] = try await decode(
      rpc("pending_partner_back", LiveWire.Empty()))
    for row in rows where row.direction == .incoming { partnerBackNames[row.requestId] = row.displayName }
    return rows.map {
      PartnerBackRequest(
        id: $0.requestId, direction: $0.direction, displayName: $0.displayName,
        createdAt: $0.createdAt, expiresAt: $0.expiresAt)
    }
  }

  func requestPartnerBack(friend: UUID) async throws(PartnerError) -> PartnerBackRequest {
    _ = try await requireUser()
    guard let row = try await overviewRows().first(where: { $0.userId == friend }) else {
      throw .notFound
    }
    let created: LiveWire.PartnerBackCreated = try await decode(
      invoke("pairing", LiveWire.Pairing.requestBack(row.partnershipId), context: .requestBack))
    return PartnerBackRequest(
      id: created.requestId, direction: .outgoing, displayName: row.displayName,
      createdAt: clock(), expiresAt: created.expiresAt)
  }

  func respondPartnerBack(_ id: UUID, accept: Bool) async throws(PartnerError) {
    _ = try await requireUser()
    _ = try await invoke(
      "pairing", LiveWire.Pairing.respondBack(id, accept: accept), context: .respondBack,
      inviterName: partnerBackNames[id] ?? "")
    partnerBackNames[id] = nil
  }

  func cancelPartnerBack(_ id: UUID) async throws(PartnerError) {
    _ = try await requireUser()
    _ = try await invoke("pairing", LiveWire.Pairing.cancelBack(id), context: .respondBack)
  }

  func incomingRequests() async throws(PartnerError) -> [PartnerRequest] {
    _ = try await requireUser()
    let friends = try await overviewRows()
    guard !friends.isEmpty else { return [] }
    let overviews = Dictionary(
      friends.map { ($0.userId, $0) }, uniquingKeysWith: { first, _ in first })
    return try await partnerRequestRows().compactMap { row in
      row.requesterId.flatMap { overviews[$0] }.map { request(row, from: $0) }
    }
  }

  /// `rpc/partner_requests`: the open requests of the people I support, newest first, without the module while the
  /// requester does not share module kinds (PA-8).
  private func partnerRequestRows() async throws(PartnerError) -> [LiveWire.UnlockRequestRow] {
    let rows: [LiveWire.UnlockRequestRow] = try await decode(
      rpc("partner_requests", LiveWire.Empty()))
    let now = clock()
    return rows.filter { $0.status == "pending" && $0.expiresAt > now }
  }

  // MARK: Partner side (P5, P6, P7)

  func overview(friend: UUID) async throws(PartnerError) -> FriendOverview {
    _ = try await requireUser()
    guard let row = try await overviewRows().first(where: { $0.userId == friend }) else {
      throw .notFound
    }
    let modules = try await moduleRows(friend)
    let events = try await tamperRows(friend)
    let counts: [LiveWire.CountRow] = try await decode(
      rpc("unlock_request_counts", LiveWire.UserParams(pUser: LiveWire.id(friend))))
    let pending = try await partnerRequestRows().first { $0.requesterId == friend }
    let month = counts.filter { $0.windowDays == 30 }
    return FriendOverview(
      friend: summary(row, modules: modules, events: events),
      lastCheckIn: row.lastCheckInAt,
      thresholdHours: row.heartbeatThresholdHours,
      sharing: sharing(row, modules),
      openRequest: pending.map { request($0, from: row) },
      counts30Days: UnlockCounts(
        requests: month.reduce(0) { $0 + $1.requested },
        approvals: month.reduce(0) { $0 + $1.approved },
        denials: month.reduce(0) { $0 + $1.denied }),
      hardMoments30Days: row.sosCount30d ?? 0)
  }

  func answer(request: UUID, with answer: RequestAnswer) async throws(PartnerError) {
    let body: LiveWire.Respond =
      switch answer {
      case .approve(let minutes):
        LiveWire.Respond(
          requestId: LiveWire.id(request), decision: "approve", grantedMinutes: minutes)
      case .deny:
        LiveWire.Respond(requestId: LiveWire.id(request), decision: "deny")
      }
    _ = try await invoke("unlock-respond", body, context: .answer)
  }

  func alerts(friend: UUID) async throws(PartnerError) -> [PartnerAlert] {
    _ = try await requireUser()
    guard let row = try await overviewRows().first(where: { $0.userId == friend }) else {
      throw .notFound
    }
    let events = try await tamperRows(friend)
    var result = events.flatMap { Self.alerts(from: $0, name: row.displayName, row: row) }
    if let sos = row.lastSosAt {
      result.append(
        PartnerAlert(
          id: Self.derived(row.partnershipId, 0x50), friendName: row.displayName, kind: .sos,
          at: sos))
    }
    return result.sorted {
      $0.at == $1.at ? $0.id.uuidString < $1.id.uuidString : $0.at > $1.at
    }
  }

  // MARK: User side (M7, S8, X5, TA-1 … TA-4)

  func sendUnlockRequest(_ payload: UnlockRequestPayload) async throws(PartnerError) {
    _ = try await createUnlockRequest(payload)
  }

  func createUnlockRequest(_ payload: UnlockRequestPayload) async throws(PartnerError)
    -> OutgoingUnlockRequest
  {
    let created: LiveWire.UnlockCreated = try await decode(
      invoke("unlock-request", payload, context: .request))
    guard let request = Self.outgoing(created.request) else { throw .server }
    lastUnlockRequestID = request.id
    return request
  }

  func unlockRequest(_ id: UUID) async throws(PartnerError) -> OutgoingUnlockRequest {
    let rows: [LiveWire.UnlockRequestRow] = try await decode(
      rest(.get, "unlock_requests", [item("select", "*"), item("id", "eq.\(LiveWire.id(id))")]))
    guard let row = rows.first else { throw .notFound }
    guard let request = Self.outgoing(row) else { throw .server }
    return request
  }

  /// S9-Waiting "Withdraw" → `rpc/withdraw_request`. `UG_NOT_PENDING` → `.requestClosed`, `UG_NOT_FOUND` →
  /// `.notFound`.
  func withdrawUnlockRequest(_ id: UUID) async throws(PartnerError) {
    try await withdraw(id)
  }

  func sendWeakeningRequest(
    slot: ModuleSlot, from: Level, to: Level, change: WeakeningReason
  ) async throws(PartnerError) -> UUID {
    let payload: WeakeningRequestPayload
    do {
      payload = try WeakeningRequestPayload(
        slot: slot, level: from, change: change, levelTo: change == .lowerLevel ? to : nil)
    } catch {
      throw .server
    }
    let created: LiveWire.UnlockCreated = try await decode(
      invoke("unlock-request", payload, context: .request))
    return created.request.id
  }

  func weakeningRequestStatus(_ id: UUID) async throws(PartnerError) -> OutgoingRequestStatus {
    let rows: [LiveWire.StatusRow] = try await decode(
      rest(
        .get, "unlock_requests", [item("select", "id,status"), item("id", "eq.\(LiveWire.id(id))")])
    )
    guard let row = rows.first else { throw .requestClosed }
    switch row.status {
    case "pending": return .pending
    case "approved": return .approved
    case "denied": return .denied
    case "cancelled": return .withdrawn
    default: return .expired
    }
  }

  /// M2-RequestSent "Withdraw request" → `rpc/withdraw_request` (the same RPC as an unlock request).
  func withdrawWeakeningRequest(_ id: UUID) async throws(PartnerError) {
    try await withdraw(id)
  }

  private func withdraw(_ id: UUID) async throws(PartnerError) {
    _ = try await requireUser()
    let done: LiveWire.Withdrawn = try await decode(
      rpc("withdraw_request", LiveWire.WithdrawParams(pRequestId: LiveWire.id(id))))
    guard done.ok, done.id == id, done.status == "cancelled" else { throw .server }
    if lastUnlockRequestID == id { lastUnlockRequestID = nil }
  }

  func sendSOSPing() async throws(PartnerError) {
    _ = try await invoke("sos", LiveWire.Empty(), context: .sos)
  }

  func sendHeartbeat(_ payload: HeartbeatPayload) async throws(PartnerError) {
    _ = try await invoke("heartbeat", payload, context: .general)
  }

  func reportTamper(_ event: TamperEventPayload) async throws(PartnerError) {
    _ = try await invoke("tamper-report", event, context: .general)
  }

  /// PA-4 (build 8): `rpc/publish_module_states {p_modules}` → 204; replaces the whole set.
  func publishModuleStates(_ states: [ModuleStatePayload]) async throws(PartnerError) {
    _ = try await requireUser()
    _ = try await rpc("publish_module_states", LiveWire.ModuleStatesParams(pModules: states))
  }

  /// R2-2 / ST-3: `rpc/publish_streak_counts {p_counts}` → 204; replaces the whole set. The elements carry my own
  /// user id (`StreakCountUpsert`); the server checks it against the session and writes for `auth.uid()` only.
  func publishStreakCounts(_ snapshot: StreakCountSnapshot) async throws(PartnerError) {
    let userID = try await requireUser()
    let counts: [StreakCountPayload]
    do {
      counts = try snapshot.payloads(userID: userID)
    } catch {
      throw .server  // out-of-range counts: the server would refuse the whole call
    }
    _ = try await rpc("publish_streak_counts", LiveWire.StreakCountsParams(pCounts: counts))
  }

  // MARK: Mapping

  private var account: Account? {
    switch profile {
    case .present(let name): Account(displayName: name, method: accountMethod)
    // Signed in, P2 name still open (or the profile could not be read yet).
    case .missing, .unknown:
      profileOwner == nil ? nil : Account(displayName: "", method: accountMethod)
    }
  }

  /// The live build is Sign in with Apple only; a local email test account (no `apple` identity) shows `.email`.
  private var accountMethod: SignInMethod { sessionIsApple ? .apple : .email }

  private func summary(
    _ row: LiveWire.OverviewRow, modules: [LiveWire.ModuleRow], events: [LiveWire.TamperRow]
  ) -> FriendSummary {
    // An open episode (protection off, silent phone, Safari list off) is an alert until it ends.
    let episodes: Set<String> = ["auth_revoked", "heartbeat_missing", "web_blocker_off"]
    let open = events.filter { episodes.contains($0.kind) && $0.resolvedAt == nil }.count
    return FriendSummary(
      id: row.userId, displayName: row.displayName, isMutual: row.mutual,
      modulesOn: modules.reduce(0) { $0 + $1.modulesOn }, openAlerts: open)
  }

  private func sharing(_ row: LiveWire.OverviewRow, _ modules: [LiveWire.ModuleRow])
    -> FriendSharing
  {
    // PA-8: kinds only on an explicit `per_module`; anything else (missing, unknown) is the overall state.
    guard Self.sharesKinds(row) else {
      let total = modules.first
      return .overallOnly(
        isProtected: total?.enabled ?? false, modulesOn: total?.modulesOn ?? 0,
        bestStreak: total?.bestStreak ?? 0)
    }
    return .perModule(
      modules.compactMap { module in
        guard let slot = LiveWire.slot(kind: module.moduleKind, number: module.moduleSlot),
          let level = module.level
        else { return nil }  // a streak row of a deleted module
        return FriendModuleState(
          id: slot, isEnabled: module.enabled ?? false, level: level, lockedUntil: module.lockUntil,
          streak: StreakSummary(current: module.currentStreak ?? 0, best: module.bestStreak ?? 0))
      })
  }

  static func sharesKinds(_ friend: LiveWire.OverviewRow) -> Bool {
    friend.partnerView == PartnerView.perModule.rawValue
  }

  /// PA-8: a request without a module is never dropped; it is shown as "a module" (no level, no kind of change). A
  /// module this build does not know is treated the same way.
  private func request(_ row: LiveWire.UnlockRequestRow, from friend: LiveWire.OverviewRow)
    -> PartnerRequest
  {
    let slot =
      Self.sharesKinds(friend)
      ? LiveWire.slot(kind: row.moduleKind, number: row.moduleSlot) : nil
    let kind: PartnerRequestDetail
    if row.requestKind != "weakening" {
      kind = .unlock(minutes: row.requestedMinutes ?? 15, reason: row.reasonCode)
    } else if slot == nil {
      kind = .weakening(change: nil, from: nil, to: nil)
    } else {
      kind = .weakening(
        change: row.weakenChange.flatMap(WeakeningReason.init(wireCode:)), from: row.level,
        to: row.levelTo)
    }
    return PartnerRequest(
      id: row.id, requesterName: friend.displayName, slot: slot, kind: kind,
      sentAt: row.createdAt, expiresAt: row.expiresAt)
  }

  /// A row of my own unlock requests → the S8 / S9 model; nil for a weakening or an unknown module.
  static func outgoing(_ row: LiveWire.UnlockRequestRow) -> OutgoingUnlockRequest? {
    guard row.requestKind == "unlock", let minutes = row.requestedMinutes,
      let slot = LiveWire.slot(kind: row.moduleKind, number: row.moduleSlot),
      let status = UnlockRequestStatus(rawValue: row.status)
    else { return nil }
    return OutgoingUnlockRequest(
      id: row.id, slot: slot, requestedMinutes: minutes, reason: row.reasonCode,
      sentAt: row.createdAt,
      expiresAt: row.expiresAt, status: status, grantedMinutes: row.grantedMinutes,
      respondedAt: row.respondedAt)
  }

  /// One tamper row → P7 rows: the event, plus its end (`resolved_at`) for the episode kinds.
  static func alerts(
    from event: LiveWire.TamperRow, name: String, row: LiveWire.OverviewRow
  ) -> [PartnerAlert] {
    func alert(_ kind: PartnerAlertKind, _ at: Date, salt: UInt8 = 0) -> PartnerAlert {
      PartnerAlert(
        id: salt == 0 ? event.id : derived(event.id, salt), friendName: name, kind: kind, at: at)
    }
    func ended(_ kind: PartnerAlertKind) -> [PartnerAlert] {
      event.resolvedAt.map { [alert(kind, $0, salt: 0x01)] } ?? []
    }
    let slot =
      sharesKinds(row) ? LiveWire.slot(kind: event.moduleKind, number: event.moduleSlot) : nil
    switch event.kind {
    case "auth_revoked":
      return [alert(.revoked, event.detectedAt)] + ended(.restored)
    case "web_blocker_off":
      // PA-8: the Safari list hints at the kind. The server already sends `module_weakened` instead.
      guard sharesKinds(row) else { return [alert(.weakenedUndisclosed, event.detectedAt)] }
      return [alert(.webBlockerOff, event.detectedAt)] + ended(.restored)
    case "heartbeat_missing":
      return [alert(.silent(hours: row.heartbeatThresholdHours), event.detectedAt)]
        + ended(.backOnline)
    case "module_weakened", "weakening_started":
      let applies =
        event.effectiveAt
        ?? event.detectedAt.addingTimeInterval(RuleConstants.lockdownWeakeningDelaySeconds)
      // PA-8: without a module the alert still shows, as "a module".
      guard let slot else {
        return [
          alert(
            event.kind == "module_weakened"
              ? .weakenedUndisclosed : .weakeningStartedUndisclosed(appliesAt: applies),
            event.detectedAt)
        ]
      }
      // Only `lower_level` carries levels; every other kind is shown by its `weaken_change` alone (no made-up
      // levels).
      let change = event.weakenChange.flatMap(WeakeningReason.init(wireCode:))
      let pair = event.levelFrom.flatMap { from in event.levelTo.map { (from, $0) } }
      if event.kind == "module_weakened" {
        let kind: PartnerAlertKind =
          if case (let from, let to)? = pair {
            .weakened(slot: slot, from: from, to: to)
          } else {
            .weakenedChange(slot: slot, change: change)
          }
        return [alert(kind, event.detectedAt)]
      }
      let kind: PartnerAlertKind =
        if case (let from, let to)? = pair {
          .weakeningStarted(slot: slot, from: from, to: to, appliesAt: applies)
        } else {
          .weakeningStartedChange(slot: slot, change: change, appliesAt: applies)
        }
      return [alert(kind, event.detectedAt)]
    default:
      // weakening_cancelled, threshold_raised (dormant), selfcheck_mismatch (never sent to partners).
      return []
    }
  }

  /// A stable id for a row derived from another one (an episode's end, the last hard moment).
  static func derived(_ id: UUID, _ salt: UInt8) -> UUID {
    var bytes = id.uuid
    bytes.0 ^= salt
    bytes.15 ^= salt
    return UUID(uuid: bytes)
  }

  // MARK: Calls

  private func forgetSession() {
    profile = .unknown
    profileOwner = nil
    sessionIsApple = false
    lastInvite = nil
    inviterNames = [:]
    signInNameSuggestion = nil
    lastUnlockRequestID = nil
    partnerBackNames = [:]
  }

  private func requireUser() async throws(PartnerError) -> UUID {
    try await requireSession().userID
  }

  /// The signed-in session (one lookup), or `.notSignedIn`; keeps the profile bookkeeping in step.
  private func requireSession() async throws(PartnerError) -> TransportSession {
    guard let session = await transport.session() else {
      forgetSession()
      throw .notSignedIn
    }
    sessionIsApple = session.isAppleUser
    if profileOwner != session.userID {
      profile = .unknown
      profileOwner = session.userID
    }
    return session
  }

  private func loadProfile(_ user: UUID) async throws(PartnerError) {
    profileOwner = user
    let rows: [LiveWire.ProfileRow] = try await decode(
      rest(
        .get, "profiles",
        [item("select", "id,display_name"), item("id", "eq.\(LiveWire.id(user))")]))
    profile = rows.first.map { .present($0.displayName) } ?? .missing
  }

  private func patchProfile(_ user: UUID, _ update: LiveWire.ProfileUpdate)
    async throws(PartnerError)
  {
    let (status, data) = try await rest(
      .patch, "profiles", [item("id", "eq.\(LiveWire.id(user))")], body: update)
    try check(status, data)
  }

  /// Display names of counterparts (RLS shows own and active counterparts' profiles only).
  private func profiles(_ ids: [UUID]) async throws(PartnerError) -> [UUID: String] {
    let list = ids.map(LiveWire.id).joined(separator: ",")
    let rows: [LiveWire.ProfileRow] = try await decode(
      rest(.get, "profiles", [item("select", "id,display_name"), item("id", "in.(\(list))")]))
    return Dictionary(rows.map { ($0.id, $0.displayName) }, uniquingKeysWith: { first, _ in first })
  }

  private func ownPartnershipIDs(status: String) async throws(PartnerError) -> [UUID] {
    let user = try await requireUser()
    let rows: [LiveWire.IDRow] = try await decode(
      rest(
        .get, "partnerships",
        [
          item("select", "id"), item("requester_id", "eq.\(LiveWire.id(user))"),
          item("status", "eq.\(status)"),
        ]))
    return rows.map(\.id)
  }

  private func overviewRows() async throws(PartnerError) -> [LiveWire.OverviewRow] {
    try await decode(rpc("partner_overview", LiveWire.Empty()))
  }

  private func moduleRows(_ user: UUID) async throws(PartnerError) -> [LiveWire.ModuleRow] {
    try await decode(rpc("partner_modules", LiveWire.UserParams(pUser: LiveWire.id(user))))
  }

  private func tamperRows(_ user: UUID) async throws(PartnerError) -> [LiveWire.TamperRow] {
    try await decode(
      rpc("partner_tamper_events", LiveWire.UserParams(pUser: LiveWire.id(user), pLimit: 50)))
  }

  private func item(_ name: String, _ value: String) -> QueryParam {
    QueryParam(name: name, value: value)
  }

  private func encode(_ value: some Encodable) throws(PartnerError) -> Data {
    do {
      return try LiveWire.encoder().encode(value)
    } catch {
      throw .server
    }
  }

  private func decode<T: Decodable>(_ data: Data) throws(PartnerError) -> T {
    do {
      return try LiveWire.decoder().decode(T.self, from: data)
    } catch {
      throw .server
    }
  }

  private func check(
    _ status: Int, _ data: Data, context: LiveErrorMapping.Context = .general
  ) throws(PartnerError) {
    guard (200..<300).contains(status) else {
      throw LiveErrorMapping.map(status: status, body: data, now: clock(), context: context)
    }
  }

  /// An Edge Function call; returns the body of a 2xx answer.
  private func invoke(
    _ function: String, _ body: some Encodable, context: LiveErrorMapping.Context,
    inviterName: String = ""
  ) async throws(PartnerError) -> Data {
    let payload = try encode(body)
    let result: (Int, Data)
    do {
      result = try await transport.invoke(function: function, body: payload)
    } catch {
      throw LiveErrorMapping.map(error)
    }
    guard (200..<300).contains(result.0) else {
      throw LiveErrorMapping.map(
        status: result.0, body: result.1, now: clock(), context: context, inviterName: inviterName)
    }
    return result.1
  }

  /// A PostgREST RPC; returns the body of a 2xx answer.
  private func rpc(_ name: String, _ params: some Encodable) async throws(PartnerError) -> Data {
    let payload = try encode(params)
    let result: (Int, Data)
    do {
      result = try await transport.rpc(name, params: payload)
    } catch {
      throw LiveErrorMapping.map(error)
    }
    try check(result.0, result.1)
    return result.1
  }

  /// A PostgREST table read; returns the body of a 2xx answer.
  private func rest(
    _ method: TransportMethod, _ path: String, _ query: [QueryParam]
  ) async throws(PartnerError) -> Data {
    let (status, data) = try await rest(method, path, query, body: nil as LiveWire.Empty?)
    try check(status, data)
    return data
  }

  /// A PostgREST table call with any status (the caller decides).
  private func rest(
    _ method: TransportMethod, _ path: String, _ query: [QueryParam], body: (some Encodable)?,
    prefer: String? = nil
  ) async throws(PartnerError) -> (Int, Data) {
    let payload = try body.map { value throws(PartnerError) in try encode(value) }
    do {
      return try await transport.rest(
        method, path: path, query: query, body: payload, prefer: prefer)
    } catch {
      throw LiveErrorMapping.map(error)
    }
  }
}
