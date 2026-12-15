import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// D7 / PR-2 / PR-4 for Get help (Round 1 Step 3): urge outcomes, feelings, helpline taps and the help origin are
/// part of the private on-device journal. No outbound type carries them, and the X5 message stays today's
/// `SosCreate` body (sender and time only; `module_kind` is an opt-in that is off).
@MainActor
@Suite("Get help outbound privacy (D7, PR-2)")
struct OutboundPayloadPrivacyTests {
  /// Words that would mean an outbound key carries Get help's journal or context.
  static let journalWords = [
    "outcome", "feeling", "urge", "rating", "helpline", "origin", "help", "sos", "journal", "why",
    // Round 1 Step 6: why media (PR-2: no media, caption, thumbnail or derived count / flag leaves the device).
    "media", "photo", "video", "caption", "thumb",
  ]

  @Test(
    "No allowlisted outbound key can carry an outcome, a feeling, a helpline or the help origin")
  func allowlistHasNoJournalKeys() {
    for key in OutboundPayloadKeys.allowlist {
      for word in Self.journalWords {
        #expect(!key.lowercased().contains(word), "outbound key \(key) looks like \(word)")
      }
    }
    #expect(Set(PrivacyFacts.outboundFields) == OutboundPayloadKeys.allowlist)
  }

  @Test("A full Get help round sends nothing of it: no outcome, feeling, helpline id or origin")
  func helpRoundSendsNothingOfIt() async throws {
    let harness = await Harness.protected(paired: true)
    let model = harness.model
    // From a Gambling module's M7 gate: origin and module would both be identifying context.
    let store = GetHelpStore(app: model, context: HelpContext(origin: .weakeningGate(.gambling)))
    // Block 3's helplines load on the device only (no backend event on load or tap, SO-5).
    _ = store.makeHelplinesStore(data: try HelplineTests.repoFile())
    #expect(store.isGambling)
    store.startGuide()
    harness.clock.advance(by: 120)
    store.stop()
    store.setFeeling(.stronger)
    store.answer(outcome: .notThisTime)
    store.stillStrong()
    await store.ping()
    #expect(store.variantID == "X5-Sent")
    let shield = GetHelpStore(
      app: model,
      context: HelpContext(origin: .shield(ShieldHandoff(slot: .gambling, at: model.now))))
    shield.startGuide()
    shield.stop()
    shield.answer(outcome: .gotThrough)
    // A foreground afterwards sends the heartbeat and any tamper events.
    harness.clock.advance(by: 11 * 60)
    await model.refresh()
    #expect(!harness.partner.sentHeartbeats.isEmpty)
    #expect(model.urgeMonthSummary == UrgeMonthSummary(sessions: 2, answered: 2, gotThrough: 1))

    let encoder = OutboundPayloadKeys.encoder()
    let payloads =
      try harness.partner.sentHeartbeats.map { try encoder.encode($0) }
      + harness.partner.sentTamperEvents.map { try encoder.encode($0) }
      + harness.partner.sentUnlockRequests.map { try encoder.encode($0) }
    let values =
      UrgeOutcome.allCases.map(\.rawValue) + UrgeFeeling.allCases.map(\.rawValue)
      + HelplineTests.allIDs + ["weakeningGate", "shield", "home", "settings"]
    for data in payloads {
      let text = String(decoding: data, as: UTF8.self)
      for value in values {
        #expect(!text.contains("\"\(value)\""), "outbound payload carries \(value)")
      }
    }
    #expect(try outboundKeys(harness.partner).isSubset(of: OutboundPayloadKeys.allowlist))
    for request in harness.partner.sentWeakeningRequests {
      let text = String(describing: request)
      #expect(!text.contains("notThisTime") && !text.contains("stronger"))
    }

    // The journal is on the device: the local snapshot holds the answers.
    let snapshot = String(decoding: try JSONEncoder().encode(model.snapshot), as: UTF8.self)
    #expect(snapshot.contains("notThisTime"))
    #expect(snapshot.contains("stronger"))
  }

  @Test(
    "The X5 message is today's SosCreate: no argument, so the body stays `{}` (sender and time only)"
  )
  func pingBodyIsUnchanged() async throws {
    // `sendSOSPing()` keeps its name and takes nothing: no outcome, feeling, origin or module can be attached, so
    // the request body is `SosCreate` with its opt-in `module_kind` left out (api/openapi.yaml). This line stops
    // compiling if a parameter is ever added.
    let send: (any PartnerService) async throws(PartnerError) -> Void = {
      try await $0.sendSOSPing()
    }
    let harness = await Harness.protected(paired: true)
    try await send(harness.partner)
    // The fake backend records the time only.
    #expect(harness.partner.sosPings == [harness.model.now])
  }

  /// Build 6 (WP-B): every request the live service can send, against the contract's allowlists. A body key is an
  /// UngoonCore payload key (`OutboundPayloadKeys.allowlist`) or a control key (`LiveWire.controlKeys`); query
  /// parameters are PostgREST select / filter / order only; the only free text is the display name, the invite
  /// code and Apple's one-time code for `revoke-apple`; nothing names an app, site, domain, token or journal entry.
  @Test(
    "Live service (build 6): every request body and query is allowlisted and carries no identity")
  func liveRequestsStayInsideTheContract() async throws {
    let transport = FakePartnerTransport()
    let service = LivePartnerService(
      transport: transport, apple: FakeAppleSignIn(), clock: { LiveFixture.now })
    transport.answer("GET:profiles", "[]")
    transport.answer("POST:profiles", 201, "")
    transport.answer("PATCH:profiles", 204, "")
    try transport.answer("invoke:pairing", 201, fixture: "invite")
    try transport.answer("rpc:partner_overview", fixture: "overview")
    try transport.answer("rpc:partner_modules", fixture: "modules")
    try transport.answer("rpc:partner_tamper_events", fixture: "tamper")
    try transport.answer("rpc:unlock_request_counts", fixture: "counts")
    try transport.answer("GET:unlock_requests", fixture: "unlock-pending")
    try transport.answer("rpc:partner_requests", fixture: "unlock-pending")
    transport.answer("GET:partnerships", #"[{"id":"7a1e2b3c-4d5e-4f60-8a71-92b3c4d5e6f7"}]"#)
    try transport.answer("invoke:unlock-request", 201, fixture: "unlock-created")
    transport.answer("invoke:unlock-respond", "{}")
    transport.answer("invoke:sos", 201, "{}")
    transport.answer("invoke:heartbeat", "{}")
    transport.answer("invoke:tamper-report", 201, "{}")
    transport.answer("rpc:list_partner_notices", "[]")
    transport.answer("rpc:dismiss_partner_notice", "{}")
    transport.answer("rpc:export_my_data", "{}")
    transport.answer("rpc:delete_my_account", 204, "")
    transport.answer("invoke:revoke-apple", #"{"revoked":true}"#)
    transport.answer("rpc:register_device_token", 204, "")
    transport.answer("rpc:unregister_device_token", 204, "")
    transport.answer("rpc:claim_device", 204, "")
    transport.answer(
      "rpc:withdraw_request",
      #"{"ok":true,"id":"c3000000-0000-4000-8000-000000000002","request_kind":"unlock","status":"cancelled","partner_push_withdrawn":true}"#
    )

    try await service.setNotificationPrivacy(discreet: true)
    _ = try await service.setDisplayName("Sam")
    try await service.setPartnerView(.perModule)
    transport.answer("rpc:my_partner_sharing", "[]")
    _ = try await service.partnerSharing()
    _ = try await service.incomingRequests()
    _ = try await service.createInvite()
    _ = try? await service.lookUpInvite(code: "K7P2-XQ9M")
    _ = try? await service.acceptInvite(code: "K7P2-XQ9M")
    _ = try await service.friends()
    _ = try await service.overview(friend: LiveFixture.friend)
    _ = try await service.alerts(friend: LiveFixture.friend)
    try await service.answer(request: UUID(), with: .approve(minutes: 30))
    _ = try await service.createUnlockRequest(
      UnlockRequestPayload(slot: .custom1, level: .lockdown, requestedMinutes: 15, reason: .work))
    _ = try? await service.sendWeakeningRequest(
      slot: .gambling, from: .lockdown, to: .commit, change: .lowerLevel)
    _ = try? await service.sendWeakeningRequest(
      slot: .porn, from: .lockdown, to: .lockdown, change: .removeCustomDomain)
    _ = try await service.weakeningRequestStatus(UUID())
    try? await service.withdrawUnlockRequest(UUID())
    try? await service.withdrawWeakeningRequest(UUID())
    try await service.sendSOSPing()
    try await service.sendHeartbeat(
      HeartbeatPayload(
        deviceID: UUID(), sentAt: LiveFixture.now, authStatus: .approved, shieldsExpected: 2,
        shieldsApplied: 2, enabled: LevelCounts(lockdown: 2), appVersion: "1.0.6 (6)",
        webBlockerState: .off))
    try await service.reportTamper(
      TamperEventPayload.weakening(
        .weakeningStarted, change: .removeTargets, slot: .custom1,
        effectiveAt: LiveFixture.now.addingTimeInterval(86_400), at: LiveFixture.now))
    _ = try await service.listPartnerNotices()
    try await service.dismissPartnerNotice(UUID())
    try await service.registerPushToken(
      try #require(
        DeviceTokenRegistration(
          deviceID: UUID(), token: Data(repeating: 1, count: 32), env: .sandbox)))
    try await service.deletePushToken(deviceID: UUID())
    try await service.claimDevice(deviceID: UUID())
    _ = try await service.exportData()
    try await service.deleteAccount()

    let allowedKeys = OutboundPayloadKeys.allowlist.union(LiveWire.controlKeys)
    let allowedParams: Set<String> = [
      "select", "id", "requester_id", "status", "order", "limit",
    ]
    let identityWords =
      [
        "bundle", "app_name", "domain", "url", "host", "site", "browser", "category", "selection",
        "activity", "screenshot", "label",
      ] + Self.journalWords.filter { $0 != "sos" }
    let bodies = transport.calls.compactMap(\.json)
    #expect(bodies.count >= 20)
    #expect(transport.calls("rpc:claim_device").first?.json?.keys.sorted() == ["p_device_id"])
    // Guideline 5.1.1(v): `revoke-apple` carries Apple's one-time code and nothing else.
    #expect(transport.calls("invoke:revoke-apple").count == 1)
    #expect(
      transport.calls("invoke:revoke-apple").first?.json?.keys.sorted() == ["authorization_code"])
    for body in bodies {
      // Every key at every depth (nested objects such as `module`, and arrays of objects).
      for key in Self.allKeys(body) {
        #expect(allowedKeys.contains(key), "live body key \(key) is not in the contract allowlists")
      }
      // The only free text: the display name, the invite code and Apple's one-time code (exactly the fake's).
      for (key, value) in body where key == "display_name" || key == "code" {
        #expect(["Sam", "K7P2XQ9M"].contains(value as? String), "unexpected free text in \(key)")
      }
      if let code = body["authorization_code"] {
        #expect(code as? String == "apple-auth-code", "unexpected text in authorization_code")
      }
    }
    for call in transport.calls {
      for param in call.query {
        #expect(allowedParams.contains(param.name), "live query parameter \(param.name)")
      }
      let text = (call.text + call.query.map(\.value).joined()).lowercased()
      for word in identityWords where text.contains("\"\(word)") || text.contains("\(word)\":") {
        Issue.record("live request \(call.route) carries \(word)")
      }
    }
    // A Custom module never leaves as its label; the weakening KIND is a code word, never the removed domain.
    #expect(!transport.calls.contains { $0.text.contains("custom_1") })
  }

  /// Every object key in a decoded JSON value, at any depth.
  static func allKeys(_ value: Any) -> [String] {
    if let object = value as? [String: Any] {
      return object.keys.map { $0 } + object.values.flatMap { allKeys($0) }
    }
    if let array = value as? [Any] { return array.flatMap { allKeys($0) } }
    return []
  }
}
