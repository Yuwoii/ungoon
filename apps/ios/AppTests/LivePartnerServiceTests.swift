import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Build 6 WP-B: `LivePartnerService` against `FakePartnerTransport`. One test per `PartnerService` method checks
/// the request shape (`api/openapi.yaml` operation, body, query) and the decoding of the recorded answer; the last
/// suite maps every documented error status.
@MainActor
@Suite("LivePartnerService (build 6, api/openapi.yaml)")
struct LivePartnerServiceTests {
  let transport: FakePartnerTransport
  let apple: FakeAppleSignIn
  let service: LivePartnerService

  init() {
    transport = FakePartnerTransport()
    apple = FakeAppleSignIn()
    service = LivePartnerService(transport: transport, apple: apple, clock: { LiveFixture.now })
  }

  private func keys(_ call: FakePartnerTransport.Call?) -> Set<String> {
    Set(call?.json?.keys.map { $0 } ?? [])
  }

  // MARK: Account

  @Test(
    "currentAccount: nil without a session; with one, the display name from GET /rest/v1/profiles")
  func currentAccount() async throws {
    let signedOut = LivePartnerService(
      transport: FakePartnerTransport(signedIn: false), apple: apple)
    #expect(await signedOut.currentAccount() == nil)

    try transport.answer("GET:profiles", fixture: "profile")
    #expect(await service.currentAccount() == Account(displayName: "Sam", method: .apple))
    let call = try #require(transport.calls("GET:profiles").first)
    #expect(call.param("id") == "eq.5d0f7a52-8a3e-4f0e-b7a4-2a9c3e1d6b11")
    #expect(call.param("select") == "id,display_name")
    // Cached for the launch: a second refresh does not read the profile again.
    _ = await service.currentAccount()
    #expect(transport.calls("GET:profiles").count == 1)
  }

  @Test(
    "signInWithApple: Apple's token and raw nonce go to the transport; no profile yet → empty name (P2 asks)"
  )
  func signInWithApple() async throws {
    transport.currentSession = nil
    transport.answer("GET:profiles", "[]")
    let account = try await service.signInWithApple()
    #expect(account == Account(displayName: "", method: .apple))
    #expect(transport.signIns.count == 1)
    #expect(transport.signIns.first?.idToken == "header.payload.signature")
    #expect(transport.signIns.first?.nonce == "raw-nonce")
    // First sign-in: Apple's given name prefills P2-DisplayName; it is never sent.
    #expect(service.signInNameSuggestion == "Sam")
    #expect(!transport.calls.contains { $0.text.contains("Sam") })
    #expect(!service.supportsEmailSignIn)
  }

  @Test(
    "signInWithApple: a returning user gets their profile name; a closed sheet is cancelled; no network fails"
  )
  func signInWithAppleOutcomes() async throws {
    try transport.answer("GET:profiles", fixture: "profile")
    #expect(try await service.signInWithApple().displayName == "Sam")
    // A returning user has a name: no prefill.
    #expect(service.signInNameSuggestion == nil)

    apple.result = .failure(.cancelled)
    await #expect(throws: PartnerError.cancelled) { try await service.signInWithApple() }
    #expect(transport.signIns.count == 1)
    apple.result = .success(AppleIDCredential(idToken: "t", rawNonce: "n"))
    transport.signInResult = .failure(.offline)
    await #expect(throws: PartnerError.offline) { try await service.signInWithApple() }
  }

  @Test("sendMagicLink: build 6 is Sign in with Apple only; nothing is sent")
  func sendMagicLink() async {
    await #expect(throws: PartnerError.server) { try await service.sendMagicLink(to: "a@b.ch") }
    #expect(transport.calls.isEmpty)
  }

  @Test(
    "setDisplayName: first time POST /rest/v1/profiles with id, name and the discreet flag (ON-5, PR-5)"
  )
  func setDisplayNameCreates() async throws {
    transport.answer("GET:profiles", "[]")
    transport.answer("POST:profiles", 201, "")
    try await service.setNotificationPrivacy(discreet: true)
    #expect(transport.calls("PATCH:profiles").isEmpty)
    let account = try await service.setDisplayName("Sam")
    #expect(account == Account(displayName: "Sam", method: .apple))
    let call = try #require(transport.calls("POST:profiles").first)
    #expect(call.json?["id"] as? String == "5d0f7a52-8a3e-4f0e-b7a4-2a9c3e1d6b11")
    #expect(call.json?["display_name"] as? String == "Sam")
    #expect(call.text.contains(#""discreet_notifications":true"#))
    #expect(keys(call) == ["id", "display_name", "discreet_notifications"])
  }

  @Test("setDisplayName: an existing profile is patched; an invalid name is refused on the device")
  func setDisplayNamePatches() async throws {
    try transport.answer("GET:profiles", fixture: "profile")
    transport.answer("PATCH:profiles", 204, "")
    _ = try await service.setDisplayName("Robin")
    let call = try #require(transport.calls("PATCH:profiles").first)
    #expect(call.param("id") == "eq.5d0f7a52-8a3e-4f0e-b7a4-2a9c3e1d6b11")
    #expect(call.json as? [String: String] == ["display_name": "Robin"])
    await #expect(throws: PartnerError.server) { try await service.setDisplayName("") }
    await #expect(throws: PartnerError.server) {
      try await service.setDisplayName(String(repeating: "x", count: 31))
    }
  }

  @Test("setDisplayName: a profile created meanwhile (409) is patched instead")
  func setDisplayNameRace() async throws {
    transport.answer("GET:profiles", "[]")
    transport.answer("POST:profiles", 409, #"{"code":"23505","message":"duplicate key"}"#)
    transport.answer("PATCH:profiles", 204, "")
    _ = try await service.setDisplayName("Sam")
    #expect(transport.calls("PATCH:profiles").count == 1)
  }

  @Test("setNotificationPrivacy: PATCH /rest/v1/profiles {discreet_notifications} (PR-5)")
  func setNotificationPrivacy() async throws {
    try transport.answer("GET:profiles", fixture: "profile")
    transport.answer("PATCH:profiles", 204, "")
    try await service.setNotificationPrivacy(discreet: false)
    let call = try #require(transport.calls("PATCH:profiles").first)
    #expect(call.text == #"{"discreet_notifications":false}"#)
  }

  @Test("signOut: ends the session; the account is gone")
  func signOut() async throws {
    try transport.answer("GET:profiles", fixture: "profile")
    _ = await service.currentAccount()
    await service.signOut()
    #expect(transport.signOuts == 1)
    #expect(await service.currentAccount() == nil)
  }

  @Test("exportData: rpc/export_my_data with {} returns the server's JSON as is (PR-4)")
  func exportData() async throws {
    transport.answer("rpc:export_my_data", #"{"profile":{"display_name":"Sam"}}"#)
    let data = try await service.exportData()
    #expect(String(decoding: data, as: UTF8.self) == #"{"profile":{"display_name":"Sam"}}"#)
    #expect(transport.calls("rpc:export_my_data").first?.body == Data("{}".utf8))
  }

  @Test(
    "deleteAccount: Apple sheet + revoke-apple, then pairing end for every open pairing, then rpc/delete_my_account, then sign-out (PR-4, 5.1.1(v))"
  )
  func deleteAccount() async throws {
    transport.answer("invoke:revoke-apple", #"{"revoked":true}"#)
    // A mutual pairing (both rows) and a pending invite: all three are ended first, so the partner gets the push.
    transport.answer(
      "GET:partnerships",
      #"[{"id":"7a1e2b3c-4d5e-4f60-8a71-92b3c4d5e6f7"},{"id":"3b2a1c0d-9e8f-4a7b-8c6d-5e4f3a2b1c0d"},{"id":"c3000000-0000-4000-8000-0000000000aa"}]"#
    )
    transport.answer("invoke:pairing", #"{"ok":true,"was_active":true}"#)
    transport.answer("invoke:pairing", 404, #"{"error":"not_found"}"#)  // ended meanwhile: skipped
    transport.answer("invoke:pairing", #"{"ok":true,"was_active":false}"#)
    transport.answer("rpc:delete_my_account", 204, "")
    let revocation = try await service.deleteAccount()
    #expect(revocation == .revoked)
    #expect(apple.requests == 1)
    #expect(
      transport.calls.map(\.route) == [
        "invoke:revoke-apple", "GET:partnerships", "invoke:pairing", "invoke:pairing",
        "invoke:pairing", "rpc:delete_my_account",
      ])
    #expect(
      transport.calls("invoke:revoke-apple").map(\.text) == [
        #"{"authorization_code":"apple-auth-code"}"#
      ])
    #expect(transport.calls("GET:partnerships").first?.param("status") == "in.(pending,active)")
    #expect(transport.calls("GET:partnerships").first?.param("requester_id") == nil)
    #expect(
      transport.calls("invoke:pairing").map(\.text) == [
        #"{"action":"end","partnership_id":"7a1e2b3c-4d5e-4f60-8a71-92b3c4d5e6f7"}"#,
        #"{"action":"end","partnership_id":"3b2a1c0d-9e8f-4a7b-8c6d-5e4f3a2b1c0d"}"#,
        #"{"action":"end","partnership_id":"c3000000-0000-4000-8000-0000000000aa"}"#,
      ])
    #expect(transport.calls("rpc:delete_my_account").first?.body == Data("{}".utf8))
    #expect(transport.signOuts == 1)
    #expect(transport.currentSession == nil)
  }

  @Test(
    "deleteAccount: no open pairing → straight to rpc/delete_my_account; a failed end stops before deleting"
  )
  func deleteAccountEdges() async throws {
    transport.answer("invoke:revoke-apple", #"{"revoked":true}"#)
    transport.answer("GET:partnerships", "[]")
    transport.answer("rpc:delete_my_account", 200, "")
    try await service.deleteAccount()
    #expect(
      transport.calls.map(\.route) == [
        "invoke:revoke-apple", "GET:partnerships", "rpc:delete_my_account",
      ])

    let offline = FakePartnerTransport()
    offline.answer("GET:partnerships", #"[{"id":"7a1e2b3c-4d5e-4f60-8a71-92b3c4d5e6f7"}]"#)
    offline.answer("invoke:pairing", 500, #"{"error":"internal"}"#)
    let service = LivePartnerService(transport: offline, apple: apple)
    await #expect(throws: PartnerError.server) { try await service.deleteAccount() }
    #expect(offline.calls("rpc:delete_my_account").isEmpty)
    #expect(offline.signOuts == 0)
  }

  @Test(
    "deleteAccount: closing the Apple sheet backs out: .cancelled, nothing sent, still signed in"
  )
  func deleteAccountSheetCancelled() async throws {
    apple.result = .failure(.cancelled)
    await #expect(throws: PartnerError.cancelled) { try await service.deleteAccount() }
    #expect(apple.requests == 1)
    #expect(transport.calls.isEmpty)
    #expect(transport.signOuts == 0)
    #expect(transport.currentSession != nil)
  }

  @Test(
    "deleteAccount: a failed Apple sheet or no code → no revoke-apple call, deleted anyway, .notConfirmed"
  )
  func deleteAccountSheetFailedOrNoCode() async throws {
    for result: Result<AppleIDCredential, TransportError> in [
      .failure(.failed), .failure(.offline),
      .success(AppleIDCredential(idToken: "h.p.s", rawNonce: "n", givenName: nil)),
      .success(
        AppleIDCredential(idToken: "h.p.s", rawNonce: "n", givenName: nil, authorizationCode: "")),
    ] {
      let transport = FakePartnerTransport()
      let apple = FakeAppleSignIn()
      apple.result = result
      let service = LivePartnerService(transport: transport, apple: apple)
      transport.answer("GET:partnerships", "[]")
      transport.answer("rpc:delete_my_account", 204, "")
      let revocation = try await service.deleteAccount()
      #expect(revocation == .notConfirmed)
      #expect(transport.calls.map(\.route) == ["GET:partnerships", "rpc:delete_my_account"])
      #expect(transport.signOuts == 1)
    }
  }

  @Test(
    "deleteAccount: revoke-apple 503 / 502 / 500 / 403 / odd 200 / offline never blocks deletion: .notConfirmed"
  )
  func deleteAccountRevokeFails() async throws {
    let answers: [(Int, String)?] = [
      (503, #"{"error":"not_configured"}"#), (502, #"{"error":"apple_unavailable"}"#),
      (502, #"{"error":"apple_rejected"}"#), (500, #"{"error":"internal"}"#),
      (403, #"{"error":"apple_account_mismatch"}"#), (200, "{}"), (200, #"{"revoked":false}"#),
      nil,  // offline: no answer at all
    ]
    for answer in answers {
      let transport = FakePartnerTransport()
      let service = LivePartnerService(transport: transport, apple: FakeAppleSignIn())
      if let answer {
        transport.answer("invoke:revoke-apple", answer.0, answer.1)
      } else {
        transport.failNext = .offline
      }
      transport.answer("GET:partnerships", "[]")
      transport.answer("rpc:delete_my_account", 204, "")
      let revocation = try await service.deleteAccount()
      #expect(revocation == .notConfirmed)
      #expect(
        transport.calls.map(\.route) == [
          "invoke:revoke-apple", "GET:partnerships", "rpc:delete_my_account",
        ])
      #expect(transport.signOuts == 1)
    }
  }

  @Test(
    "deleteAccount: not an Apple account (local email test) → no sheet, no revoke-apple, .notNeeded"
  )
  func deleteAccountNotApple() async throws {
    let transport = FakePartnerTransport(appleUser: false)
    let apple = FakeAppleSignIn()
    let service = LivePartnerService(transport: transport, apple: apple)
    transport.answer("GET:partnerships", "[]")
    transport.answer("rpc:delete_my_account", 204, "")
    let revocation = try await service.deleteAccount()
    #expect(revocation == .notNeeded)
    #expect(apple.requests == 0)
    #expect(transport.calls.map(\.route) == ["GET:partnerships", "rpc:delete_my_account"])
  }

  @Test(
    "deleteAccount(revokeApple: false): the fallback after a closed sheet → no sheet, no revoke-apple, .notConfirmed"
  )
  func deleteAccountSkipApple() async throws {
    transport.answer("GET:partnerships", "[]")
    transport.answer("rpc:delete_my_account", 204, "")
    let revocation = try await service.deleteAccount(revokeApple: false)
    #expect(revocation == .notConfirmed)
    #expect(apple.requests == 0)
    #expect(transport.calls.map(\.route) == ["GET:partnerships", "rpc:delete_my_account"])
    #expect(transport.signOuts == 1)

    // A local email test account has no Apple sign-in to remove: .notNeeded either way.
    let email = FakePartnerTransport(appleUser: false)
    email.answer("GET:partnerships", "[]")
    email.answer("rpc:delete_my_account", 204, "")
    let emailService = LivePartnerService(transport: email, apple: apple)
    #expect(try await emailService.deleteAccount(revokeApple: false) == .notNeeded)
    #expect(apple.requests == 0)
  }

  @Test(
    "Account.method follows the session: Apple identity → .apple, local email test account → .email"
  )
  func accountMethodFollowsSession() async throws {
    try transport.answer("GET:profiles", fixture: "profile")
    #expect(await service.currentAccount()?.method == .apple)

    let email = FakePartnerTransport(appleUser: false)
    try email.answer("GET:profiles", fixture: "profile")
    let emailService = LivePartnerService(transport: email, apple: apple)
    #expect(await emailService.currentAccount()?.method == .email)
    email.answer("PATCH:profiles", 204, "")
    #expect(try await emailService.setDisplayName("Alex").method == .email)
  }

  @Test("deleteAccount signed out: notSignedIn before any Apple sheet")
  func deleteAccountSignedOut() async throws {
    transport.currentSession = nil
    await #expect(throws: PartnerError.notSignedIn) { try await service.deleteAccount() }
    #expect(apple.requests == 0)
    #expect(transport.calls.isEmpty)
  }

  @Test("Signed out: account calls fail with notSignedIn and send nothing")
  func signedOutCalls() async {
    transport.currentSession = nil
    await #expect(throws: PartnerError.notSignedIn) { try await service.exportData() }
    await #expect(throws: PartnerError.notSignedIn) { try await service.myPartner() }
    #expect(transport.calls.isEmpty)
  }

  // MARK: Pairing

  @Test("myPartner: the active pairing from GET /rest/v1/partnerships + the partner's profile")
  func myPartnerPaired() async throws {
    try transport.answer("GET:partnerships", fixture: "partnerships-active")
    try transport.answer("GET:profiles", fixture: "partner-profile")
    let state = try await service.myPartner()
    #expect(
      state
        == .paired(
          PartnerLink(
            displayName: "Alex", since: LiveFixture.date("2026-12-08T10:05:00Z"), isMutual: true)))
    let call = try #require(transport.calls("GET:partnerships").first)
    #expect(call.param("requester_id") == "eq.5d0f7a52-8a3e-4f0e-b7a4-2a9c3e1d6b11")
    #expect(call.param("status") == "in.(pending,active)")
    #expect(
      transport.calls("GET:profiles").first?.param("id")
        == "in.(9c8b7a65-4321-4fed-8cba-0987654321fe)")
  }

  @Test("myPartner: nothing → none; a pending invite of this launch → invitePending")
  func myPartnerPending() async throws {
    transport.answer("GET:partnerships", "[]")
    #expect(try await service.myPartner() == MyPartnerState.none)

    try transport.answer("invoke:pairing", 201, fixture: "invite")
    let invite = try await service.createInvite()
    transport.answer(
      "GET:partnerships",
      #"[{"id":"7a1e2b3c-4d5e-4f60-8a71-92b3c4d5e6f7","requester_id":"5d0f7a52-8a3e-4f0e-b7a4-2a9c3e1d6b11","partner_id":null,"status":"pending","mutual":false,"created_at":"2026-12-10T09:00:00Z","accepted_at":null,"invite_expires_at":"2026-12-11T09:00:00Z"}]"#
    )
    #expect(try await service.myPartner() == .invitePending(invite))
  }

  @Test("friends: partner_overview + partner_modules + partner_tamper_events → P1 rows")
  func friends() async throws {
    try transport.answer("rpc:partner_overview", fixture: "overview")
    try transport.answer("rpc:partner_modules", fixture: "modules")
    try transport.answer("rpc:partner_tamper_events", fixture: "tamper")
    let friends = try await service.friends()
    #expect(
      friends == [
        FriendSummary(
          id: LiveFixture.friend, displayName: "Robin", isMutual: false, modulesOn: 2, openAlerts: 1
        )
      ])
    #expect(
      transport.calls("rpc:partner_modules").first?.json as? [String: String]
        == ["p_user": "2f3e4d5c-6b7a-4980-a1b2-c3d4e5f60718"])
    #expect(
      transport.calls("rpc:partner_tamper_events").first?.text
        == #"{"p_limit":50,"p_user":"2f3e4d5c-6b7a-4980-a1b2-c3d4e5f60718"}"#)
  }

  @Test("createInvite: pairing {action: create_invite} → code, 24 h expiry, link")
  func createInvite() async throws {
    try transport.answer("invoke:pairing", 201, fixture: "invite")
    let invite = try await service.createInvite()
    #expect(invite.code == "Q4ZK8M2T")
    #expect(invite.formattedCode == "Q4ZK-8M2T")
    #expect(
      abs(invite.expiresAt.timeIntervalSince(LiveFixture.date("2026-12-11T09:00:00Z")) - 0.5) < 0.01
    )
    #expect(invite.link.absoluteString.hasSuffix("/i/Q4ZK8M2T"))
    #expect(
      transport.calls("invoke:pairing").first?.json as? [String: String] == [
        "action": "create_invite"
      ])
  }

  @Test("cancelInvite: ends my pending pairing (pairing {action: end, partnership_id})")
  func cancelInvite() async throws {
    transport.answer("GET:partnerships", #"[{"id":"7a1e2b3c-4d5e-4f60-8a71-92b3c4d5e6f7"}]"#)
    transport.answer("invoke:pairing", #"{"ok":true,"was_active":false}"#)
    try await service.cancelInvite()
    #expect(transport.calls("GET:partnerships").first?.param("status") == "eq.pending")
    #expect(
      transport.calls("invoke:pairing").first?.json as? [String: String]
        == ["action": "end", "partnership_id": "7a1e2b3c-4d5e-4f60-8a71-92b3c4d5e6f7"])
  }

  @Test(
    "lookUpInvite: pairing {action: lookup, code} (normalised) → the inviter's name (P4-Confirm)")
  func lookUpInvite() async throws {
    await #expect(throws: PartnerError.invalidCode) { try await service.lookUpInvite(code: "K7P2") }
    #expect(transport.calls.isEmpty)
    try transport.answer("invoke:pairing", fixture: "lookup")
    #expect(try await service.lookUpInvite(code: "k7p2-xq9m") == "Alex")
    #expect(
      transport.calls("invoke:pairing").first?.json as? [String: String]
        == ["action": "lookup", "code": "K7P2XQ9M"])
  }

  @Test("lookUpInvite: own pending invite is caught on the device, without a call")
  func lookUpOwnInvite() async throws {
    try transport.answer("invoke:pairing", 201, fixture: "invite")
    _ = try await service.createInvite()
    await #expect(throws: PartnerError.ownInvite) {
      try await service.lookUpInvite(code: "Q4ZK-8M2T")
    }
    #expect(transport.calls("invoke:pairing").count == 1)
  }

  @Test(
    "lookUpInvite: status self_pairing / inviter_has_partner / partner_limit → P4 states, with the name"
  )
  func lookUpInviteStates() async throws {
    let cases: [(String, PartnerError)] = [
      ("self_pairing", .ownInvite),
      ("inviter_has_partner", .alreadyPaired(name: "Alex")),
      ("partner_limit", .partnerCap),
    ]
    for (status, expected) in cases {
      let transport = FakePartnerTransport()
      transport.answer(
        "invoke:pairing",
        #"{"status":"\#(status)","display_name":"Alex","expires_at":"2026-12-11T08:00:00Z"}"#)
      let service = LivePartnerService(
        transport: transport, apple: apple, clock: { LiveFixture.now })
      await #expect(throws: expected) { try await service.lookUpInvite(code: "K7P2XQ9M") }
    }
  }

  @Test(
    "lookUpInvite errors: invalid_code, unverified_account, profile_required, rate_limited retry_at"
  )
  func lookUpInviteErrors() async throws {
    let retryAt = LiveFixture.date("2026-12-10T09:20:00Z")
    let cases: [(Int, String, PartnerError)] = [
      (404, #"{"error":"invalid_code"}"#, .invalidCode),
      (403, #"{"error":"unverified_account"}"#, .notSignedIn),
      (409, #"{"error":"profile_required"}"#, .notSignedIn),
      (
        429, #"{"error":"rate_limited","retry_at":"2026-12-10T09:20:00Z"}"#,
        .rateLimited(retryAt: retryAt)
      ),
      // The global brake: no retry time from the server → the documented 1 h.
      (
        429, #"{"error":"rate_limited","retry_at":null}"#,
        .rateLimited(retryAt: LiveFixture.now.addingTimeInterval(3600))
      ),
    ]
    for (status, body, expected) in cases {
      let transport = FakePartnerTransport()
      transport.answer("invoke:pairing", status, body)
      let service = LivePartnerService(
        transport: transport, apple: apple, clock: { LiveFixture.now })
      await #expect(throws: expected) { try await service.lookUpInvite(code: "K7P2XQ9M") }
    }
  }

  @Test(
    "acceptInvite: looks the code up first (once), then pairing {action: accept, code} → the friend"
  )
  func acceptInvite() async throws {
    try transport.answer("invoke:pairing", fixture: "lookup")
    try transport.answer("invoke:pairing", fixture: "accepted")
    try transport.answer("rpc:partner_overview", fixture: "overview")
    let friend = try await service.acceptInvite(code: "k7p2-xq9m")
    #expect(friend.id == LiveFixture.friend)
    #expect(friend.displayName == "Robin")
    #expect(
      transport.calls("invoke:pairing").compactMap { $0.json as? [String: String] } == [
        ["action": "lookup", "code": "K7P2XQ9M"], ["action": "accept", "code": "K7P2XQ9M"],
      ])
  }

  @Test("acceptInvite after P4-Confirm: no second lookup; the looked-up name names the new friend")
  func acceptAfterLookup() async throws {
    try transport.answer("invoke:pairing", fixture: "lookup")
    _ = try await service.lookUpInvite(code: "K7P2-XQ9M")
    try transport.answer("invoke:pairing", fixture: "accepted")
    transport.answer("rpc:partner_overview", "[]")
    let friend = try await service.acceptInvite(code: "K7P2XQ9M")
    #expect(friend.displayName == "Alex")
    #expect(transport.calls("invoke:pairing").count == 2)
  }

  @Test(
    "acceptInvite errors: invalid_code, self_pairing, inviter_has_partner (looked-up name), partner_limit, rate_limited"
  )
  func acceptInviteErrors() async throws {
    let cases: [(Int, String, PartnerError)] = [
      (404, "invalid_code", .invalidCode),
      (409, "self_pairing", .ownInvite),
      (409, "inviter_has_partner", .alreadyPaired(name: "Alex")),
      (409, "partner_limit", .partnerCap),
      (403, "unverified_account", .notSignedIn),
      (429, "rate_limited", .rateLimited(retryAt: LiveFixture.now.addingTimeInterval(3600))),
    ]
    for (status, code, expected) in cases {
      let transport = FakePartnerTransport()
      try transport.answer("invoke:pairing", fixture: "lookup")
      transport.answer("invoke:pairing", status, #"{"error":"\#(code)"}"#)
      let service = LivePartnerService(
        transport: transport, apple: apple, clock: { LiveFixture.now })
      await #expect(throws: expected) { try await service.acceptInvite(code: "K7P2XQ9M") }
    }
  }

  @Test("unpair: ends my active pairing; nothing to end → no call (PA-5)")
  func unpair() async throws {
    transport.answer("GET:partnerships", "[]")
    try await service.unpair()
    #expect(transport.calls("invoke:pairing").isEmpty)

    transport.answer("GET:partnerships", #"[{"id":"7a1e2b3c-4d5e-4f60-8a71-92b3c4d5e6f7"}]"#)
    transport.answer("invoke:pairing", #"{"ok":true,"was_active":true}"#)
    try await service.unpair()
    #expect(transport.calls("GET:partnerships").last?.param("status") == "eq.active")
    #expect(transport.calls("invoke:pairing").first?.json?["action"] as? String == "end")
  }

  @Test("stopSupporting: ends the friend's pairing by its partnership id; no such friend → no call")
  func stopSupporting() async throws {
    try transport.answer("rpc:partner_overview", fixture: "overview")
    transport.answer("invoke:pairing", #"{"ok":true,"was_active":true}"#)
    try await service.stopSupporting(friend: UUID())
    #expect(transport.calls("invoke:pairing").isEmpty)
    try await service.stopSupporting(friend: LiveFixture.friend)
    let json = try #require(transport.calls("invoke:pairing").first?.json)
    #expect(json["action"] as? String == "end")
    #expect((json["partnership_id"] as? String)?.lowercased() == "3b2a1c0d-9e8f-4a7b-8c6d-5e4f3a2b1c0d")
  }

  @Test("A refused display name → nameNotAllowed (UG_NAME_NOT_ALLOWED)")
  func refusedName() {
    let body = Data(#"{"code":"P0001","message":"UG_NAME_NOT_ALLOWED"}"#.utf8)
    #expect(LiveErrorMapping.map(status: 400, body: body, now: LiveFixture.now, context: .general) == .nameNotAllowed)
  }

  @Test("listPartnerNotices: rpc/list_partner_notices {} → newest first")
  func listPartnerNotices() async throws {
    try transport.answer("rpc:list_partner_notices", fixture: "notices")
    let notices = try await service.listPartnerNotices()
    #expect(notices.map(\.counterpartName) == ["Kim", "Alex"])
    #expect(transport.calls("rpc:list_partner_notices").first?.body == Data("{}".utf8))
  }

  @Test("dismissPartnerNotice: {p_id}; UG_NOT_FOUND (400) → notFound")
  func dismissPartnerNotice() async throws {
    let id = UUID(uuidString: "6f1c2b9e-2d41-4d2a-9c8b-1a2b3c4d5e04")!
    transport.answer(
      "rpc:dismiss_partner_notice",
      #"{"ok":true,"id":"\#(id)","dismissed_at":"2026-12-10T09:00:00Z"}"#)
    try await service.dismissPartnerNotice(id)
    #expect(
      transport.calls("rpc:dismiss_partner_notice").first?.json as? [String: String]
        == ["p_id": "6f1c2b9e-2d41-4d2a-9c8b-1a2b3c4d5e04"])
    transport.answer(
      "rpc:dismiss_partner_notice", 400,
      #"{"code":"P0001","message":"UG_NOT_FOUND","details":null,"hint":null}"#)
    await #expect(throws: PartnerError.notFound) { try await service.dismissPartnerNotice(id) }
  }

  // MARK: Partner side

  /// The `unlock-pending` fixture, still open at `LiveFixture.now` (the phone leaves an expired request out).
  private func stillOpenRequest() throws -> String {
    try String(decoding: LiveFixture.data("unlock-pending"), as: UTF8.self)
      .replacingOccurrences(of: "2026-12-10T08:30:00", with: "2026-12-10T09:30:00")
  }

  @Test("an expired request that the server has not closed yet is left out (P5, P9)")
  func expiredRequestLeftOut() async throws {
    try transport.answer("rpc:partner_overview", fixture: "overview")
    try transport.answer("rpc:partner_requests", fixture: "unlock-pending")
    #expect(try await service.incomingRequests().isEmpty)
  }

  @Test("overview: check-in, 36 h, per-module rows, 30-day counts and the open request (P5)")
  func overview() async throws {
    try transport.answer("rpc:partner_overview", fixture: "overview")
    try transport.answer("rpc:partner_modules", fixture: "modules")
    try transport.answer("rpc:partner_tamper_events", fixture: "tamper")
    try transport.answer("rpc:unlock_request_counts", fixture: "counts")
    transport.answer("rpc:partner_requests", try stillOpenRequest())
    let overview = try await service.overview(friend: LiveFixture.friend)
    #expect(overview.friend.displayName == "Robin")
    #expect(overview.lastCheckIn == LiveFixture.date("2026-12-10T07:30:00.25Z"))
    #expect(overview.thresholdHours == 36)
    #expect(overview.counts30Days == UnlockCounts(requests: 6, approvals: 3, denials: 2))
    #expect(overview.hardMoments30Days == 2)
    guard case .perModule(let rows) = overview.sharing else {
      Issue.record("expected per-module sharing")
      return
    }
    // The porn row is a streak of a deleted module (no level): left out.
    #expect(rows.map(\.id) == [.gambling, .custom2, .social])
    #expect(rows.first?.level == .lockdown)
    #expect(rows.first?.lockedUntil == LiveFixture.date("2026-12-20T00:00:00Z"))
    #expect(rows.first?.streak == StreakSummary(current: 4, best: 9))
    #expect(rows.last?.isEnabled == false)
    let request = try #require(overview.openRequest)
    #expect(request.slot == .gambling)
    #expect(request.kind == .unlock(minutes: 15, reason: .talkingToSomeone))
    #expect(request.requesterName == "Robin")
    let pending = try #require(transport.calls("rpc:partner_requests").first)
    #expect(pending.text == "{}")
    #expect(transport.calls("GET:unlock_requests").isEmpty, "never the table (PA-8)")
  }

  @Test("overview: the overall view (PA-4, dormant) and a non-friend (notFound)")
  func overviewOverallAndUnknown() async throws {
    let overall = try String(decoding: LiveFixture.data("overview"), as: UTF8.self)
      .replacingOccurrences(of: "per_module", with: "overall")
    transport.answer("rpc:partner_overview", overall)
    transport.answer(
      "rpc:partner_modules",
      #"[{"module_kind":null,"module_slot":null,"enabled":true,"level":null,"lock_until":null,"current_streak":3,"best_streak":12,"streak_as_of":null,"updated_at":null,"modules_on":2}]"#
    )
    transport.answer("rpc:partner_tamper_events", "[]")
    transport.answer("rpc:unlock_request_counts", "[]")
    transport.answer("rpc:partner_requests", "[]")
    let overview = try await service.overview(friend: LiveFixture.friend)
    #expect(overview.sharing == .overallOnly(isProtected: true, modulesOn: 2, bestStreak: 12))
    #expect(overview.openRequest == nil)
    #expect(overview.hardMoments30Days == 2)
    await #expect(throws: PartnerError.notFound) { try await service.overview(friend: UUID()) }
  }

  @Test(
    "overview: a pending weakening carries its change kind; level_to only for lower_level (P6, no made-up level)"
  )
  func overviewWeakeningRequest() async throws {
    let pending = try stillOpenRequest()
      .replacingOccurrences(of: #""request_kind": "unlock""#, with: #""request_kind": "weakening""#)
      .replacingOccurrences(of: #""requested_minutes": 15"#, with: #""requested_minutes": null"#)
      .replacingOccurrences(of: #""reason_code": "talking""#, with: #""reason_code": null"#)
    let cases: [(String, String, PartnerRequestDetail)] = [
      (
        #""weaken_change": "remove_targets""#, #""level_to": null"#,
        .weakening(change: .removeTargets, from: .lockdown, to: nil)
      ),
      (
        #""weaken_change": "lower_level""#, #""level_to": "commit""#,
        .weakening(change: .lowerLevel, from: .lockdown, to: .commit)
      ),
      (
        #""weaken_change": null"#, #""level_to": null"#,
        .weakening(change: nil, from: .lockdown, to: nil)
      ),
    ]
    for (change, levelTo, expected) in cases {
      let transport = FakePartnerTransport()
      try transport.answer("rpc:partner_overview", fixture: "overview")
      try transport.answer("rpc:partner_modules", fixture: "modules")
      transport.answer("rpc:partner_tamper_events", "[]")
      transport.answer("rpc:unlock_request_counts", "[]")
      transport.answer(
        "rpc:partner_requests",
        pending.replacingOccurrences(of: #""weaken_change": null"#, with: change)
          .replacingOccurrences(of: #""level_to": null"#, with: levelTo))
      let service = LivePartnerService(
        transport: transport, apple: apple, clock: { LiveFixture.now })
      let overview = try await service.overview(friend: LiveFixture.friend)
      #expect(overview.openRequest?.kind == expected)
    }
  }

  @Test("P6-Weakening without a target level: the change kind in words, never a level or a target")
  func weakeningRequestSentence() {
    let model = PreviewData.model(.partnerFor)
    let withLevels = RequestDecisionStore(app: model, request: PreviewData.weakeningRequest)
    #expect(withLevels.variantID == "P6-Weakening")
    let store = RequestDecisionStore(app: model, request: PreviewData.weakeningKindRequest)
    #expect(store.variantID == "P6-Weakening")
    #expect(
      store.weakeningSentence(change: .removeTargets)
        == "Jo wants to make \(store.moduleName) less strict: remove blocked items.")
    #expect(
      store.weakeningSentence(change: nil) == "Jo wants to make \(store.moduleName) less strict.")
    for change in WeakeningReason.allCases {
      #expect(!RequestDecisionStore.requestChangeName(change).isEmpty)
    }
  }

  // MARK: PA-8 (consent to show module kinds)

  /// What the server sends about a friend who does not share module kinds.
  private func overallFriend(view: String = #""overall""#) throws {
    let row = try String(decoding: LiveFixture.data("overview"), as: UTF8.self)
      .replacingOccurrences(of: #""per_module""#, with: view)
    transport.answer("rpc:partner_overview", row)
    transport.answer(
      "rpc:partner_modules",
      #"[{"module_kind":null,"module_slot":null,"enabled":true,"level":null,"lock_until":null,"current_streak":3,"best_streak":12,"streak_as_of":null,"updated_at":null,"modules_on":2}]"#
    )
    transport.answer("rpc:unlock_request_counts", "[]")
  }

  @Test("no consent: open requests arrive without a module and are still shown (P5, P9)")
  func requestsWithoutModule() async throws {
    try overallFriend()
    transport.answer("rpc:partner_tamper_events", "[]")
    transport.answer(
      "rpc:partner_requests",
      #"""
      [{"id":"c3000000-0000-4000-8000-000000000011","requester_id":"2f3e4d5c-6b7a-4980-a1b2-c3d4e5f60718","request_kind":"weakening","module_kind":null,"module_slot":null,"level":null,"requested_minutes":null,"weaken_change":null,"level_to":null,"reason_code":null,"status":"pending","created_at":"2026-12-10T08:05:00+00:00","expires_at":"2026-12-11T08:05:00+00:00"},
       {"id":"c3000000-0000-4000-8000-000000000012","requester_id":"2f3e4d5c-6b7a-4980-a1b2-c3d4e5f60718","request_kind":"unlock","module_kind":null,"module_slot":null,"level":null,"requested_minutes":15,"weaken_change":null,"level_to":null,"reason_code":"work","status":"pending","created_at":"2026-12-10T08:00:00+00:00","expires_at":"2026-12-11T08:30:00+00:00"}]
      """#)
    let requests = try await service.incomingRequests()
    #expect(requests.map(\.slot) == [nil, nil])
    #expect(
      requests.map(\.kind) == [
        .weakening(change: nil, from: nil, to: nil), .unlock(minutes: 15, reason: .work),
      ])
    #expect(requests.allSatisfy { $0.requesterName == "Robin" })
    let overview = try await service.overview(friend: LiveFixture.friend)
    #expect(overview.openRequest?.id == requests.first?.id)
  }

  @Test("a partner_view that is not per_module (missing, unknown) never shows kinds, whatever the rows carry")
  func unknownViewFailsClosed() async throws {
    for view in ["null", #""everything""#, #""overall""#] {
      let transport = FakePartnerTransport()
      let service = LivePartnerService(
        transport: transport, apple: apple, clock: { LiveFixture.now })
      let row = try String(decoding: LiveFixture.data("overview"), as: UTF8.self)
        .replacingOccurrences(of: #""per_module""#, with: view)
      transport.answer("rpc:partner_overview", row)
      try transport.answer("rpc:partner_modules", fixture: "modules")
      try transport.answer("rpc:partner_tamper_events", fixture: "tamper")
      try transport.answer("rpc:unlock_request_counts", fixture: "counts")
      transport.answer("rpc:partner_requests", try stillOpenRequest())
      let overview = try await service.overview(friend: LiveFixture.friend)
      guard case .overallOnly = overview.sharing else {
        Issue.record("\(view) showed modules")
        continue
      }
      #expect(overview.openRequest != nil)
      #expect(overview.openRequest?.slot == nil)
      let kinds = try await service.alerts(friend: LiveFixture.friend).map(\.kind)
      #expect(kinds.contains(.weakenedUndisclosed))
      for kind in kinds {
        switch kind {
        case .weakened, .weakenedChange, .weakeningStarted, .weakeningStartedChange, .webBlockerOff:
          Issue.record("\(view): \(kind) names a module")
        default: break
        }
      }
    }
  }

  @Test("no consent: a weakening without a module stays in P7 as a module, with the time it applies")
  func alertsWithoutModule() async throws {
    try overallFriend()
    transport.answer(
      "rpc:partner_tamper_events",
      #"""
      [{"id":"a2000000-0000-4000-8000-000000000001","kind":"weakening_started","module_kind":null,"module_slot":null,"weaken_change":null,"level_from":null,"level_to":null,"effective_at":"2026-12-10T10:00:00Z","detected_at":"2026-12-09T10:00:00Z","received_at":"2026-12-09T10:00:00Z","resolved_at":null},
       {"id":"a2000000-0000-4000-8000-000000000002","kind":"module_weakened","module_kind":null,"module_slot":null,"weaken_change":null,"level_from":null,"level_to":null,"effective_at":null,"detected_at":"2026-12-09T09:00:00Z","received_at":"2026-12-09T09:00:00Z","resolved_at":"2026-12-09T09:30:00Z"}]
      """#)
    let alerts = try await service.alerts(friend: LiveFixture.friend)
    #expect(
      alerts.map(\.kind) == [
        .sos, .weakeningStartedUndisclosed(appliesAt: LiveFixture.date("2026-12-10T10:00:00Z")),
        .weakenedUndisclosed,
      ])
  }

  @Test("setPartnerView: PATCH /rest/v1/profiles {partner_view}; a server error is thrown")
  func setPartnerView() async throws {
    transport.answer("GET:profiles", #"[{"id":"\#(LiveFixture.me)","display_name":"Sam"}]"#)
    transport.answer("PATCH:profiles", 204, "")
    transport.answer("PATCH:profiles", 204, "")
    transport.answer("PATCH:profiles", 500, #"{"message":"x"}"#)
    try await service.setPartnerView(.perModule)
    try await service.setPartnerView(.overall)
    #expect(
      transport.calls("PATCH:profiles").map(\.text) == [
        #"{"partner_view":"per_module"}"#, #"{"partner_view":"overall"}"#,
      ])
    #expect(transport.calls("PATCH:profiles").first?.param("id") == "eq.\(LiveWire.id(LiveFixture.me))")
    await #expect(throws: PartnerError.server) { try await service.setPartnerView(.perModule) }
  }

  @Test("partnerSharing: rpc/my_partner_sharing with an empty body; no row = overall, nothing sent")
  func partnerSharing() async throws {
    transport.answer(
      "rpc:my_partner_sharing",
      #"[{"partner_view":"per_module","published_kinds":["gambling"],"earlier_kinds":["gambling","porn"]}]"#)
    transport.answer("rpc:my_partner_sharing", "[]")
    #expect(
      try await service.partnerSharing()
        == PartnerSharing(
          view: .perModule, publishedKinds: [.gambling], earlierKinds: [.gambling, .porn]))
    #expect(try await service.partnerSharing() == PartnerSharing(view: .overall))
    #expect(transport.calls("rpc:my_partner_sharing").map(\.text) == ["{}", "{}"])
  }

  @Test("setPartnerView without a profile row: overall holds by default, per_module is an error")
  func setPartnerViewWithoutProfile() async throws {
    transport.answer("GET:profiles", "[]")
    try await service.setPartnerView(.overall)
    await #expect(throws: PartnerError.server) { try await service.setPartnerView(.perModule) }
    #expect(transport.calls("PATCH:profiles").isEmpty)
  }

  @Test("answer: unlock-respond {request_id, decision, granted_minutes}")
  func answer() async throws {
    let id = UUID(uuidString: "c3000000-0000-4000-8000-000000000001")!
    transport.answer("invoke:unlock-respond", #"{"request":{},"push":{"targets":1,"sent":1}}"#)
    try await service.answer(request: id, with: .approve(minutes: 30))
    try await service.answer(request: id, with: .approve(minutes: nil))
    try await service.answer(request: id, with: .deny)
    let idKey = #""request_id":"c3000000-0000-4000-8000-000000000001""#
    #expect(
      transport.calls("invoke:unlock-respond").map(\.text) == [
        #"{"decision":"approve","granted_minutes":30,"# + idKey + "}",
        #"{"decision":"approve","# + idKey + "}",
        #"{"decision":"deny","# + idKey + "}",
      ])
  }

  @Test("answer errors: not_pending, expired and not_found all mean the request is closed (P6)")
  func answerErrors() async throws {
    for (status, code) in [(409, "not_pending"), (410, "expired"), (404, "not_found")] {
      let transport = FakePartnerTransport()
      transport.answer("invoke:unlock-respond", status, #"{"error":"\#(code)"}"#)
      let service = LivePartnerService(transport: transport, apple: apple)
      await #expect(throws: PartnerError.requestClosed) {
        try await service.answer(request: UUID(), with: .deny)
      }
    }
  }

  @Test("alerts: tamper rows + episode ends + the last hard moment (P7), newest first")
  func alerts() async throws {
    try transport.answer("rpc:partner_overview", fixture: "overview")
    try transport.answer("rpc:partner_tamper_events", fixture: "tamper")
    let alerts = try await service.alerts(friend: LiveFixture.friend)
    #expect(
      alerts.map(\.kind) == [
        .sos,  // 12-10 06:00
        .revoked,  // 12-10 05:00 (still open)
        .backOnline,  // 12-09 09:00
        .silent(hours: 36),  // 12-09 05:00
        .weakened(slot: .gambling, from: .lockdown, to: .commit),  // 12-08 12:00
        // No levels for remove_targets: shown by the change kind only, never with made-up levels.
        .weakeningStartedChange(
          slot: .custom2, change: .removeTargets,
          appliesAt: LiveFixture.date("2026-12-09T12:00:00Z")),  // 12-08 12:00
        .restored,  // 12-07 13:00
        .webBlockerOff,  // 12-07 12:00
      ])
    #expect(alerts.allSatisfy { $0.friendName == "Robin" })
    #expect(Set(alerts.map(\.id)).count == alerts.count)
  }

  @Test("alerts: module_weakened without levels → the change kind; no kind at all → no detail")
  func weakenedWithoutLevels() async throws {
    try transport.answer("rpc:partner_overview", fixture: "overview")
    transport.answer(
      "rpc:partner_tamper_events",
      #"""
      [{"id":"a2000000-0000-4000-8000-000000000001","kind":"module_weakened","module_kind":"social","module_slot":0,"weaken_change":"raise_open_cap","level_from":null,"level_to":null,"effective_at":null,"hours_from":null,"hours_to":null,"detected_at":"2026-12-09T10:00:00Z","received_at":"2026-12-09T10:00:00Z","resolved_at":null},
       {"id":"a2000000-0000-4000-8000-000000000002","kind":"module_weakened","module_kind":"porn","module_slot":0,"weaken_change":null,"level_from":"lockdown","level_to":null,"effective_at":null,"hours_from":null,"hours_to":null,"detected_at":"2026-12-09T09:00:00Z","received_at":"2026-12-09T09:00:00Z","resolved_at":null}]
      """#)
    let alerts = try await service.alerts(friend: LiveFixture.friend)
    #expect(
      alerts.map(\.kind) == [
        .sos,
        .weakenedChange(slot: .social, change: .raiseOpenCap),
        .weakenedChange(slot: .porn, change: nil),
      ])
  }

  // MARK: User side

  @Test(
    "sendUnlockRequest / createUnlockRequest: unlock-request with the UnlockRequestCreate body → the row (S8)"
  )
  func createUnlockRequest() async throws {
    try transport.answer("invoke:unlock-request", 201, fixture: "unlock-created")
    let payload = try UnlockRequestPayload(
      slot: .custom2, level: .lockdown, requestedMinutes: 15, reason: .talkingToSomeone)
    let request = try await service.createUnlockRequest(payload)
    #expect(request.id == UUID(uuidString: "c3000000-0000-4000-8000-000000000002"))
    #expect(request.slot == .custom2)
    #expect(request.requestedMinutes == 15)
    #expect(request.status == .pending)
    #expect(request.expiresAt == LiveFixture.date("2026-12-10T09:30:00Z"))
    #expect(service.lastUnlockRequestID == request.id)
    let sent = try #require(transport.calls("invoke:unlock-request").first?.body)
    #expect(sent == (try OutboundPayloadKeys.encoder().encode(payload)))

    try await service.sendUnlockRequest(payload)
    #expect(transport.calls("invoke:unlock-request").count == 2)
  }

  @Test(
    "unlockRequest: GET /rest/v1/unlock_requests?id=eq.<id> → status, granted minutes, answer time (S9)"
  )
  func unlockRequest() async throws {
    try transport.answer("GET:unlock_requests", fixture: "unlock-approved")
    let id = UUID(uuidString: "c3000000-0000-4000-8000-000000000002")!
    let request = try await service.unlockRequest(id)
    #expect(request.status == .approved)
    #expect(request.approvedMinutes == 30)
    #expect(request.respondedAt == LiveFixture.date("2026-12-10T09:04:00Z"))
    #expect(transport.calls("GET:unlock_requests").first?.param("id") == "eq.\(LiveWire.id(id))")
    transport.answer("GET:unlock_requests", "[]")
    await #expect(throws: PartnerError.notFound) { try await service.unlockRequest(id) }
  }

  @Test("withdraw: rpc/withdraw_request {p_request_id} for unlock and weakening requests")
  func withdraw() async throws {
    let id = UUID(uuidString: "c3000000-0000-4000-8000-000000000002")!
    transport.answer(
      "rpc:withdraw_request",
      #"{"ok":true,"id":"c3000000-0000-4000-8000-000000000002","request_kind":"unlock","status":"cancelled","partner_push_withdrawn":false}"#
    )
    try await service.withdrawUnlockRequest(id)
    try await service.withdrawWeakeningRequest(id)
    #expect(
      transport.calls("rpc:withdraw_request").map(\.text)
        == Array(repeating: #"{"p_request_id":"c3000000-0000-4000-8000-000000000002"}"#, count: 2))
  }

  @Test(
    "withdraw errors: UG_NOT_PENDING → requestClosed, UG_NOT_FOUND → notFound, UG_AUTH_REQUIRED")
  func withdrawErrors() async throws {
    let cases: [(String, PartnerError)] = [
      ("UG_NOT_PENDING", .requestClosed), ("UG_NOT_FOUND", .notFound),
      ("UG_AUTH_REQUIRED", .notSignedIn),
    ]
    for (message, expected) in cases {
      let transport = FakePartnerTransport()
      transport.answer(
        "rpc:withdraw_request", 400,
        #"{"code":"P0001","message":"\#(message)","details":null,"hint":null}"#)
      let service = LivePartnerService(transport: transport, apple: apple)
      await #expect(throws: expected) { try await service.withdrawUnlockRequest(UUID()) }
      await #expect(throws: expected) { try await service.withdrawWeakeningRequest(UUID()) }
    }
  }

  @Test(
    "sendWeakeningRequest: request_kind weakening, the change KIND, level_to only for lower_level (LV-11)"
  )
  func sendWeakeningRequest() async throws {
    try transport.answer("invoke:unlock-request", 201, fixture: "weakening-created")
    let id = try await service.sendWeakeningRequest(
      slot: .gambling, from: .lockdown, to: .commit, change: .lowerLevel)
    #expect(id == UUID(uuidString: "c3000000-0000-4000-8000-000000000003"))
    _ = try await service.sendWeakeningRequest(
      slot: .porn, from: .lockdown, to: .lockdown, change: .removeTargets)
    let bodies = transport.calls("invoke:unlock-request").compactMap(\.json)
    #expect(bodies[0]["request_kind"] as? String == "weakening")
    #expect(bodies[0]["weaken_change"] as? String == "lower_level")
    #expect(bodies[0]["level_to"] as? String == "commit")
    #expect(bodies[1]["weaken_change"] as? String == "remove_targets")
    #expect(bodies[1]["level_to"] == nil)
  }

  @Test("weakeningRequestStatus: status → M7 state; cancelled → withdrawn; gone → requestClosed")
  func weakeningRequestStatus() async throws {
    let id = UUID()
    for (raw, expected) in [
      ("pending", OutgoingRequestStatus.pending), ("approved", .approved), ("denied", .denied),
      ("expired", .expired), ("cancelled", .withdrawn),
    ] {
      let transport = FakePartnerTransport()
      transport.answer("GET:unlock_requests", #"[{"id":"\#(id)","status":"\#(raw)"}]"#)
      let service = LivePartnerService(transport: transport, apple: apple)
      #expect(try await service.weakeningRequestStatus(id) == expected)
    }
    transport.answer("GET:unlock_requests", "[]")
    await #expect(throws: PartnerError.requestClosed) {
      try await service.weakeningRequestStatus(id)
    }
  }

  @Test("sendSOSPing: sos with {} (SosCreate, module_kind left out); 429 → retry in 10 min (X5)")
  func sendSOSPing() async throws {
    transport.answer(
      "invoke:sos", 201,
      #"{"ok":true,"sos_id":"c3000000-0000-4000-8000-000000000009","push":{"targets":1,"sent":1}}"#)
    try await service.sendSOSPing()
    #expect(transport.calls("invoke:sos").first?.body == Data("{}".utf8))
    transport.answer("invoke:sos", 429, #"{"error":"rate_limited"}"#)
    await #expect(
      throws: PartnerError.rateLimited(retryAt: LiveFixture.now.addingTimeInterval(600))
    ) {
      try await service.sendSOSPing()
    }
  }

  @Test("sendHeartbeat: heartbeat with exactly the HeartbeatPayload encoding (TA-2)")
  func sendHeartbeat() async throws {
    transport.answer("invoke:heartbeat", #"{"ok":true,"notifications":[]}"#)
    let payload = try HeartbeatPayload(
      deviceID: UUID(), sentAt: LiveFixture.now, authStatus: .approved, shieldsExpected: 3,
      shieldsApplied: 3, enabled: LevelCounts(nudge: 1, commit: 1, lockdown: 1),
      appVersion: "1.0.6 (6)",
      webBlockerState: .on)
    try await service.sendHeartbeat(payload)
    #expect(
      transport.calls("invoke:heartbeat").first?.body
        == (try OutboundPayloadKeys.encoder().encode(payload)))
  }

  @Test("reportTamper: tamper-report with exactly the TamperEventPayload encoding (TA-1, TA-4)")
  func reportTamper() async throws {
    transport.answer(
      "invoke:tamper-report", 201,
      #"{"ok":true,"event_id":"c3000000-0000-4000-8000-000000000008","partner_notified":true,"pushed":1}"#
    )
    let event = TamperEventPayload.authRevoked(at: LiveFixture.now)
    try await service.reportTamper(event)
    #expect(
      transport.calls("invoke:tamper-report").first?.body
        == (try OutboundPayloadKeys.encoder().encode(event)))
  }

  @Test(
    "registerPushToken / deletePushToken: rpc/register_device_token and rpc/unregister_device_token (§8.3)"
  )
  func pushTokens() async throws {
    transport.answer("rpc:claim_device", 204, "")
    let install = UUID(uuidString: "d1000000-0000-4000-8000-000000000001")!
    try await service.claimDevice(deviceID: install)
    #expect(
      transport.calls("rpc:claim_device").map(\.text) == [
        #"{"p_device_id":"d1000000-0000-4000-8000-000000000001"}"#
      ])
    transport.answer("rpc:register_device_token", 204, "")
    transport.answer("rpc:unregister_device_token", 204, "")
    let device = UUID()
    let registration = try #require(
      DeviceTokenRegistration(
        deviceID: device, token: Data(repeating: 0xAB, count: 32), env: .production))
    try await service.registerPushToken(registration)
    let register = try #require(transport.calls("rpc:register_device_token").first)
    #expect(
      register.text
        == #"{"p_apns_env":"production","p_apns_token":""#
        + String(repeating: "ab", count: 32) + #"","p_device_id":""# + LiveWire.id(device) + #""}"#)
    try await service.deletePushToken(deviceID: device)
    #expect(
      transport.calls("rpc:unregister_device_token").first?.text
        == #"{"p_device_id":""# + LiveWire.id(device) + #""}"#)
    #expect(transport.calls.allSatisfy { !$0.route.contains("device_tokens") })
  }
}

/// Every documented error status → `PartnerError` (wireframes §2.1: the UI shows words, never codes).
@MainActor
@Suite("LivePartnerService error mapping")
struct LivePartnerErrorMappingTests {
  private func map(_ status: Int, _ body: String, _ context: LiveErrorMapping.Context = .general)
    -> PartnerError
  {
    LiveErrorMapping.map(
      status: status, body: Data(body.utf8), now: LiveFixture.now, context: context)
  }

  @Test("401 / 403 / 409 profile_required → notSignedIn")
  func signedOut() {
    #expect(map(401, #"{"error":"auth_required"}"#) == .notSignedIn)
    #expect(map(403, #"{"error":"unverified_account"}"#, .accept) == .notSignedIn)
    #expect(map(409, #"{"error":"profile_required"}"#) == .notSignedIn)
  }

  @Test("429: too_soon 10 min, daily_limit 24 h, the code brake 1 h, the hard-moment gap 10 min")
  func rateLimits() {
    let now = LiveFixture.now
    #expect(map(429, #"{"error":"too_soon"}"#, .request) == .rateLimited(retryAt: now + 600))
    #expect(map(429, #"{"error":"daily_limit"}"#, .request) == .rateLimited(retryAt: now + 86_400))
    #expect(map(429, #"{"error":"rate_limited"}"#, .accept) == .rateLimited(retryAt: now + 3600))
    #expect(map(429, #"{"error":"rate_limited"}"#, .sos) == .rateLimited(retryAt: now + 600))
    // A server `retry_at` (pairing lookup) wins over the client's estimate.
    #expect(
      map(429, #"{"error":"rate_limited","retry_at":"2026-12-10T09:20:00Z"}"#, .accept)
        == .rateLimited(retryAt: LiveFixture.date("2026-12-10T09:20:00Z")))
  }

  @Test(
    "404 by context; 410 → requestClosed; 400 → server unless UG_NOT_FOUND; 5xx / no body → server")
  func others() {
    #expect(map(404, #"{"error":"not_found"}"#) == .notFound)
    #expect(map(404, #"{"error":"invalid_code"}"#, .accept) == .invalidCode)
    #expect(map(404, #"{"error":"not_found"}"#, .answer) == .requestClosed)
    #expect(map(410, #"{"error":"expired"}"#, .answer) == .requestClosed)
    #expect(map(409, #"{"error":"no_partner"}"#, .request) == .server)
    #expect(map(409, #"{"error":"already_has_partner"}"#, .pairing) == .server)
    #expect(map(400, #"{"error":"invalid_input","field":"code"}"#) == .server)
    #expect(map(400, #"{"message":"UG_NOT_FOUND","code":"P0001"}"#) == .notFound)
    #expect(map(500, #"{"error":"internal"}"#) == .server)
    #expect(map(502, "<html>") == .server)
  }

  @Test("No answer: offline, notSignedIn, cancelled stay; failed → server")
  func transportErrors() async {
    #expect(LiveErrorMapping.map(TransportError.offline) == .offline)
    #expect(LiveErrorMapping.map(TransportError.notSignedIn) == .notSignedIn)
    #expect(LiveErrorMapping.map(TransportError.cancelled) == .cancelled)
    #expect(LiveErrorMapping.map(TransportError.failed) == .server)
    let transport = FakePartnerTransport()
    transport.failNext = .offline
    let service = LivePartnerService(transport: transport, apple: FakeAppleSignIn())
    await #expect(throws: PartnerError.offline) { try await service.sendSOSPing() }
  }
}

/// Build 6: the Info.plist config of the live backend.
@Suite("LiveBackendConfig (UngoonSupabaseURL / UngoonSupabaseAnonKey)")
struct LiveBackendConfigTests {
  /// A JWT-shaped anon key (`{"role":"anon"}`), not a real one.
  static let anonJWT = "eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoiYW5vbiJ9.c2ln"
  /// `{"role":"service_role"}`.
  static let serviceJWT = "eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoic2VydmljZV9yb2xlIn0.c2ln"

  private func config(_ project: String, _ key: String) -> LiveBackendConfig? {
    LiveBackendConfig(info: [
      LiveBackendConfig.projectKey: project, LiveBackendConfig.anonKeyKey: key,
    ])
  }

  @Test("An https project and an anon / publishable key are accepted")
  func accepts() {
    #expect(config("https://example.supabase.co", Self.anonJWT)?.anonKey == Self.anonJWT)
    #expect(config("https://example.supabase.co", "sb_publishable_abc") != nil)
  }

  @Test(
    "Missing, unexpanded, plain-http or secret values are refused (never ship a service-role key)")
  func refuses() {
    #expect(LiveBackendConfig(info: [:]) == nil)
    #expect(config("https://example.supabase.co", "") == nil)
    #expect(config("$(UNGOON_SUPABASE_URL)", Self.anonJWT) == nil)
    #expect(config("http://example.supabase.co", Self.anonJWT) == nil)
    #expect(config("https://example.supabase.co", "$(UNGOON_SUPABASE_ANON_KEY)") == nil)
    #expect(config("https://example.supabase.co", Self.serviceJWT) == nil)
    #expect(config("https://example.supabase.co", "sb_secret_abc") == nil)
  }
}
