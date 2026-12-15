import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Squads K4: `LiveSquadService` over `FakePartnerTransport` (request shape, answer mapping, error mapping) and the
/// D7 rule that a squad body carries only the squad control keys and the UngoonCore squad payload keys.
@MainActor
@Suite("Squads K4 · live service")
struct LiveSquadServiceTests {
  static let member = UUID(uuidString: "2f3e4d5c-6b7a-4980-a1b2-c3d4e5f60718")!

  static func make(signedIn: Bool = true) -> (LiveSquadService, FakePartnerTransport) {
    let transport = FakePartnerTransport(signedIn: signedIn)
    return (LiveSquadService(transport: transport, clock: { FixedClock.reference }), transport)
  }

  static let activeOverview = """
    {"state":"active","role":"owner","member_count":3,"streak_weeks":4,"best_streak_weeks":6,
     "last_complete_week":"2026-11-23","next_owner_id":"2f3e4d5c-6b7a-4980-a1b2-c3d4e5f60718",
     "members":[
      {"user_id":"5d0f7a52-8a3e-4f0e-b7a4-2a9c3e1d6b11","display_name":"Alex","role":"owner","is_me":true,
       "checked_in":true,"mood":"good","overall_current":12,"needs_encouragement":false},
      {"user_id":"2f3e4d5c-6b7a-4980-a1b2-c3d4e5f60718","display_name":"Jo","role":"member","is_me":false,
       "checked_in":true,"mood":"rough","overall_current":null,"needs_encouragement":true},
      {"user_id":"9c8b7a65-4321-4fed-8cba-0987654321fe","display_name":"Kim","role":"member","is_me":false,
       "checked_in":false,"mood":null,"overall_current":3,"needs_encouragement":false}]}
    """

  @Test("overview: rpc squad_overview {}; Active rows map; UG_NOT_FOUND = in no squad (nil)")
  func overview() async throws {
    let (service, transport) = Self.make()
    transport.answer("rpc:squad_overview", Self.activeOverview)
    let loaded = try #require(try await service.overview())
    #expect(transport.calls("rpc:squad_overview").first?.text == "{}")
    #expect(loaded.phase == .active)
    #expect(loaded.role == .owner)
    #expect(loaded.streakWeeks == 4 && loaded.bestStreakWeeks == 6)
    #expect(loaded.lastCompleteWeek == LocalDay(year: 2026, month: 11, day: 23))
    #expect(loaded.nextOwnerName == "Jo")
    #expect(loaded.members.count == 3)
    #expect(loaded.me?.displayName == "Alex")
    let jo = try #require(loaded.members.first { $0.id == Self.member })
    #expect(jo.mood == .rough && jo.needsEncouragement && jo.overallStreak == nil)

    transport.answer("rpc:squad_overview", 400, #"{"code":"P0001","message":"UG_NOT_FOUND"}"#)
    #expect(try await service.overview() == nil)
  }

  @Test("Forming: stats are null, names only")
  func forming() async throws {
    let (service, transport) = Self.make()
    transport.answer(
      "rpc:squad_overview",
      """
      {"state":"forming","role":"member","member_count":2,"streak_weeks":null,"best_streak_weeks":null,
       "members":[{"user_id":"5d0f7a52-8a3e-4f0e-b7a4-2a9c3e1d6b11","display_name":"Alex","role":"member",
       "is_me":true,"checked_in":null,"mood":null,"overall_current":null,"needs_encouragement":false}]}
      """)
    let loaded = try #require(try await service.overview())
    #expect(loaded.phase == .forming)
    #expect(loaded.streakWeeks == nil)
    #expect(loaded.membersNeededToActivate == 1)
    // A server without the two newer fields still decodes.
    #expect(loaded.lastCompleteWeek == nil && loaded.nextOwnerID == nil)
  }

  @Test("Signed out: no call, notSignedIn")
  func signedOut() async {
    let (service, transport) = Self.make(signedIn: false)
    await #expect(throws: SquadError.notSignedIn) { try await service.create() }
    #expect(transport.calls.isEmpty)
  }

  @Test("Actions go to functions/v1/squad with exactly the frozen bodies")
  func actionBodies() async throws {
    let (service, transport) = Self.make()
    transport.answer("invoke:squad", 201, #"{"squad_id":"7a1e2b3c-4d5e-4f60-8a71-92b3c4d5e6f7"}"#)
    try await service.create()
    transport.answer(
      "invoke:squad", 201, #"{"invite_code":"K7P2XQ9M","expires_at":"2026-12-05T13:02:00Z"}"#)
    let invite = try await service.createInvite()
    #expect(invite.code == "K7P2XQ9M")
    transport.answer("invoke:squad", #"{"ok":true}"#)
    try await service.join(code: "k7p2-xq9m")
    try await service.leave()
    try await service.remove(member: Self.member)
    try await service.block(member: Self.member)
    try await service.unblock(member: Self.member)
    let id = Self.member.uuidString.lowercased()
    #expect(
      transport.calls("invoke:squad").map(\.text) == [
        #"{"action":"create"}"#, #"{"action":"invite"}"#,
        #"{"action":"join","code":"K7P2XQ9M"}"#, #"{"action":"leave"}"#,
        #"{"action":"remove","user_id":"\#(id)"}"#, #"{"action":"block","user_id":"\#(id)"}"#,
        #"{"action":"unblock","user_id":"\#(id)"}"#,
      ])
  }

  @Test("Check-in, cheer, sharing: UngoonCore payloads; mood only with consent")
  func payloads() async throws {
    let (service, transport) = Self.make()
    let now = FixedClock.reference
    let zone = TimeZone(identifier: "Europe/Zurich")!
    transport.answer("invoke:squad", #"{"week_start":"2026-11-30","mood_shared":false}"#)
    let withheld = try SquadCheckInPayload(
      answer: .rough, sharesAnswer: false, now: now, timeZone: zone)
    #expect(try await service.checkIn(withheld) == false)
    transport.answer("invoke:squad", #"{"week_start":"2026-11-30","mood_shared":true}"#)
    let shared = try SquadCheckInPayload(answer: .rough, sharesAnswer: true, now: now, timeZone: zone)
    #expect(try await service.checkIn(shared) == true)
    transport.answer("invoke:squad", #"{"ok":true}"#)
    try await service.cheer(try SquadCheerPayload(to: Self.member, from: LiveFixture.me))
    transport.answer("invoke:squad", #"{"share_streak":false,"share_struggling_signal":true}"#)
    let sharing = try await service.setSharing(shareStreak: false, shareAnswer: nil)
    #expect(sharing == SquadSharing(shareStreak: false, shareAnswer: true))

    let bodies = transport.calls("invoke:squad").map(\.text)
    #expect(bodies[0] == #"{"action":"checkin","week_start":"2026-11-30"}"#)
    #expect(bodies[1] == #"{"action":"checkin","mood":"rough","week_start":"2026-11-30"}"#)
    #expect(bodies[2] == #"{"action":"cheer","user_id":"\#(Self.member.uuidString.lowercased())"}"#)
    #expect(bodies[3] == #"{"action":"set_sharing","share_streak":false}"#)
    // D7: nothing beyond the squad keys ever leaves in a squad body.
    let allowed = LiveWire.squadControlKeys.union(SquadPayloadKeys.allowlist).union(["mood", "week_start"])
    for call in transport.calls("invoke:squad") {
      #expect(Set(try #require(call.json).keys).isSubset(of: allowed))
    }
  }

  @Test("publishStats: rpc publish_squad_stats with p_current, p_best, p_as_of only")
  func publishStats() async throws {
    let (service, transport) = Self.make()
    transport.answer("rpc:publish_squad_stats", 204, "")
    let day = LocalDay(year: 2026, month: 12, day: 2)
    let payload = try SquadStatsPayload(
      summaries: [StreakSummary(current: 3, best: 9), StreakSummary(current: 5, best: 5)], day: day)
    try await service.publishStats(payload)
    let call = try #require(transport.calls("rpc:publish_squad_stats").first)
    #expect(Set(try #require(call.json).keys) == ["p_current", "p_best", "p_as_of"])
    #expect(call.json?["p_current"] as? Int == 5)
    #expect(call.json?["p_best"] as? Int == 9)
    #expect(call.json?["p_as_of"] as? String == "2026-12-02")
  }

  @Test("Error mapping: join codes, conflicts, limits, offline")
  func errors() async {
    let (service, transport) = Self.make()
    let cases: [(Int, String, SquadError)] = [
      (404, #"{"error":"invalid_code"}"#, .invalidCode),
      (409, #"{"error":"in_squad"}"#, .alreadyInSquad),
      (403, #"{"error":"unverified_account"}"#, .notSignedIn),
    ]
    for (status, body, expected) in cases {
      transport.answer("invoke:squad", status, body)
      await #expect(throws: expected) { try await service.join(code: "K7P2XQ9M") }
    }
    transport.answer("invoke:squad", 429, #"{"error":"rate_limited","retry_at":"2026-12-03T14:02:00Z"}"#)
    await #expect(throws: SquadError.rateLimited(retryAt: Date(timeIntervalSince1970: 1_796_306_520))) {
      try await service.join(code: "K7P2XQ9M")
    }
    transport.answer("invoke:squad", 409, #"{"error":"squad_full"}"#)
    await #expect(throws: SquadError.squadFull) { _ = try await service.createInvite() }
    transport.answer("invoke:squad", 409, #"{"error":"invite_limit"}"#)
    await #expect(throws: SquadError.inviteLimit) { _ = try await service.createInvite() }
    transport.answer("invoke:squad", 429, #"{"error":"daily_limit"}"#)
    await #expect(throws: SquadError.cheerLimit) {
      try await service.cheer(try SquadCheerPayload(to: Self.member, from: LiveFixture.me))
    }
    transport.answer("invoke:squad", 404, #"{"error":"not_found"}"#)
    await #expect(throws: SquadError.notInSquad) { try await service.leave() }
    transport.failNext = .offline
    await #expect(throws: SquadError.offline) { try await service.leave() }
    // A short code never reaches the server.
    let before = transport.calls.count
    await #expect(throws: SquadError.invalidCode) { try await service.join(code: "K7P2") }
    #expect(transport.calls.count == before)
  }

  @Test("lookUpInvite: one pairing lookup tells a partner code from a squad code")
  func lookup() async throws {
    let (service, transport) = Self.make()
    transport.answer(
      "invoke:pairing", #"{"kind":"squad","status":"ok","display_name":"Jo","expires_at":null}"#)
    #expect(try await service.lookUpInvite(code: "k7p2xq9m") == .squad(inviterName: "Jo"))
    transport.answer(
      "invoke:pairing", #"{"kind":"squad","status":"in_squad","display_name":"Jo","expires_at":null}"#)
    #expect(try await service.lookUpInvite(code: "K7P2XQ9M") == .squadWhileInSquad(inviterName: "Jo"))
    transport.answer(
      "invoke:pairing",
      #"{"kind":"partner","status":"ok","display_name":"Sam","expires_at":"2026-12-04T13:02:00Z"}"#)
    #expect(try await service.lookUpInvite(code: "K7P2XQ9M") == .partner(inviterName: "Sam"))
    #expect(
      transport.calls("invoke:pairing").first?.json?["code"] as? String == "K7P2XQ9M")
  }
}
