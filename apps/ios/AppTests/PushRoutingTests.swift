import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Build 6 WP-C: a tapped push opens the right screen, routed by the payload's `type` / `request_id` only
/// (backend `functions/_shared/push.ts` `buildPayload`).
@MainActor
@Suite("Push tap routing")
struct PushRoutingTests {
  static let requestID = UUID(uuidString: "3C2A1B0D-1111-4222-8333-944455566677") ?? UUID()

  static func userInfo(_ type: String, request: UUID? = requestID) -> [AnyHashable: Any] {
    var data: [String: Any] = ["type": type]
    if let request { data["request_id"] = request.uuidString.lowercased() }
    return [
      "aps": ["alert": ["loc-key": "push.\(type).gaming", "loc-args": ["Sam"]]], "ungoon": data,
    ]
  }

  @Test("Payload parsing: type and ids from `ungoon`; anything else is not an Ungoon push")
  func parsing() throws {
    let payload = try #require(PushPayload(userInfo: Self.userInfo("unlock_requested")))
    #expect(payload.type == "unlock_requested")
    #expect(payload.requestID == Self.requestID)
    #expect(payload.eventID == nil)
    #expect(PushPayload(userInfo: [:]) == nil)
    #expect(PushPayload(userInfo: ["aps": ["alert": "x"]]) == nil)
    #expect(PushPayload(userInfo: ["ungoon": ["type": ""]]) == nil)
    #expect(PushPayload(userInfo: ["ungoon": ["request_id": "x"]]) == nil)
    // A malformed id is dropped, the type still routes.
    let bad = try #require(
      PushPayload(userInfo: ["ungoon": ["type": "unlock_denied", "request_id": "nope"]]))
    #expect(bad.requestID == nil)
    #expect(bad.destination == .home)
  }

  @Test(
    "Destinations: partner's request → P6, my unlock answer → S9, tamper kinds and hard moment → P7"
  )
  func destinations() {
    let id = Self.requestID
    for type in ["unlock_requested", "weakening_requested"] {
      #expect(PushPayload(type: type, requestID: id).destination == .answerRequest(id))
    }
    for type in ["unlock_approved", "unlock_denied", "unlock_expired"] {
      #expect(PushPayload(type: type, requestID: id).destination == .unlockStatus(id))
    }
    for type in ["weakening_approved", "weakening_denied", "weakening_expired"] {
      #expect(PushPayload(type: type, requestID: id).destination == .weakeningAnswer(id))
    }
    for type in [
      "auth_revoked", "web_blocker_off", "heartbeat_missing", "back_online", "protection_restored",
      "module_weakened", "weakening_started", "weakening_cancelled", "threshold_raised", "sos",
    ] {
      #expect(PushPayload(type: type).destination == .alerts, "\(type)")
    }
    #expect(PushPayload(type: "partner_paired").destination == .partnerTab)
    #expect(PushPayload(type: "partner_unpaired").destination == .home)
    #expect(PushPayload(type: "something_new").destination == .home)
    #expect(PushPayload(type: "unlock_requested").destination == .home)
  }

  static func supporter(friends: [FriendSummary]) async -> Harness {
    let harness = await Harness.protected(paired: false)
    harness.partner.account = PreviewData.alex
    harness.partner.friendList = friends
    await harness.model.refreshPartner()
    return harness
  }

  @Test("unlock_requested → Home presents P6 with the friend's open request")
  func openRequestTap() async throws {
    let harness = await Self.supporter(friends: [PreviewData.friendJo])
    let request = PartnerRequest(
      id: Self.requestID, requesterName: "Jo", slot: .gaming,
      kind: .unlock(minutes: 15, reason: nil), sentAt: harness.clock.now,
      expiresAt: harness.clock.now + 1800)
    harness.partner.overviews[PreviewData.friendJo.id] = FriendOverview(
      friend: PreviewData.friendJo, lastCheckIn: harness.clock.now, thresholdHours: 36,
      sharing: .perModule([]), openRequest: request, counts30Days: UnlockCounts(),
      hardMoments30Days: 0)
    harness.model.selectedTab = .settings
    await harness.model.openPush(
      try #require(PushPayload(userInfo: Self.userInfo("unlock_requested"))))
    #expect(harness.model.selectedTab == .home)
    #expect(harness.model.pushedRequest == request)

    let home = HomeStore(app: harness.model)
    home.takePushedRequest()
    #expect(home.openRequest == request)
    #expect(harness.model.pushedRequest == nil)
  }

  @Test("unlock_requested for a request that is already closed → Home, no sheet")
  func closedRequestTap() async {
    let harness = await Self.supporter(friends: [PreviewData.friendJo])
    await harness.model.openPush(PushPayload(type: "unlock_requested", requestID: Self.requestID))
    #expect(harness.model.selectedTab == .home)
    #expect(harness.model.pushedRequest == nil)
  }

  @Test("unlock_approved / denied / expired → S9 for that request")
  func unlockAnswerTap() async {
    let harness = await Harness.protected()
    for type in ["unlock_approved", "unlock_denied", "unlock_expired"] {
      harness.model.selectedTab = .partner
      await harness.model.openPush(PushPayload(type: type, requestID: Self.requestID))
      #expect(harness.model.selectedTab == .home)
      #expect(harness.model.homePath == [.unlockStatus(requestID: Self.requestID)])
    }
  }

  @Test("Tamper push with one friend → that friend's P7; with several → P1")
  func tamperTap() async {
    let one = await Self.supporter(friends: [PreviewData.friendJo])
    await one.model.openPush(PushPayload(type: "heartbeat_missing"))
    #expect(one.model.selectedTab == .home)
    #expect(one.model.homePath == [.alerts(PreviewData.friendJo)])

    let two = await Self.supporter(friends: [PreviewData.friendJo, PreviewData.kim])
    two.model.homePath = [.why]
    await two.model.openPush(PushPayload(type: "auth_revoked"))
    #expect(two.model.selectedTab == .partner)
    #expect(two.model.homePath.isEmpty)
  }

  @Test("Before the first run is finished a tap opens nothing")
  func ignoredBeforeOnboarding() async {
    let harness = Harness()
    harness.model.selectedTab = .settings
    await harness.model.openPush(PushPayload(type: "unlock_denied", requestID: Self.requestID))
    #expect(harness.model.selectedTab == .settings)
    #expect(harness.model.homePath.isEmpty)
  }
}
