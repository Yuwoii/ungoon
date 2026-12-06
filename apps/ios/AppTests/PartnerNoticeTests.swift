import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// PA-5 · M1-UnpairedCard: contract schema `PartnerNotice` (`api/openapi.yaml`).
@Suite("PartnerNotice decoding (list_partner_notices)")
struct PartnerNoticeDecodingTests {
  private static let id = "6f1c2b9e-2d41-4d2a-9c8b-1a2b3c4d5e04"

  private static func body(
    kind: String = "partner_unpaired", name: String = "Sam",
    time: String = "2026-12-06T09:15:00.123456+00:00"
  ) -> Data {
    Data(
      """
      [{"id":"\(id)","kind":"\(kind)","counterpart_name":"\(name)","occurred_at":"\(time)"}]
      """.utf8)
  }

  @Test("A notice as PostgREST sends it: id, kind, counterpart_name, occurred_at")
  func decodesTheContractShape() throws {
    let notices = try PartnerNotice.decodeList(from: Self.body())
    let notice = try #require(notices.first)
    #expect(notices.count == 1)
    #expect(notice.id == UUID(uuidString: Self.id))
    #expect(notice.kind == .partnerUnpaired)
    #expect(notice.counterpartName == "Sam")
    // 2026-12-06T09:15:00Z, plus the fraction.
    let expected = Date(timeIntervalSince1970: 1_796_548_500)
    #expect(abs(notice.occurredAt.timeIntervalSince(expected) - 0.123456) < 0.001)
  }

  @Test("A timestamp without fractional seconds or with Z decodes too")
  func decodesPlainTimestamps() throws {
    let expected = Date(timeIntervalSince1970: 1_796_548_500)
    for text in ["2026-12-06T09:15:00Z", "2026-12-06T10:15:00+01:00", "2026-12-06T09:15:00.000Z"] {
      let notices = try PartnerNotice.decodeList(from: Self.body(time: text))
      #expect(notices.first?.occurredAt == expected)
    }
  }

  @Test("An empty list is no card")
  func emptyList() throws {
    #expect(try PartnerNotice.decodeList(from: Data("[]".utf8)).isEmpty)
  }

  @Test("A kind this build does not know is left out; the notices it knows stay")
  func unknownKindIsSkipped() throws {
    let data = Data(
      """
      [{"id":"6f1c2b9e-2d41-4d2a-9c8b-1a2b3c4d5e05","kind":"partner_left","counterpart_name":"Kim",
        "occurred_at":"2026-12-06T11:00:00Z"},
       {"id":"\(Self.id)","kind":"partner_unpaired","counterpart_name":"Sam",
        "occurred_at":"2026-12-06T09:15:00Z"}]
      """.utf8)
    #expect(try PartnerNotice.decodeList(from: data).map(\.counterpartName) == ["Sam"])
    #expect(try PartnerNotice.decodeList(from: Self.body(kind: "something_new")).isEmpty)
  }

  /// One valid row with a single field replaced or removed (`nil`).
  private static func row(_ key: String, _ value: String?) -> Data {
    var fields = ["id": id, "kind": "partner_unpaired", "counterpart_name": "Sam"]
    fields["occurred_at"] = "2026-12-06T09:15:00Z"
    fields[key] = value
    return (try? JSONSerialization.data(withJSONObject: [fields])) ?? Data()
  }

  @Test("Anything else that breaks the contract fails the list")
  func malformedListFails() throws {
    #expect(try PartnerNotice.decodeList(from: Self.row("id", Self.id)).count == 1)
    var broken = [Self.row("id", "x"), Self.row("id", nil), Self.row("kind", nil)]
    broken += [Self.row("counterpart_name", nil), Self.row("counterpart_name", "")]
    broken.append(Self.row("counterpart_name", String(repeating: "n", count: 31)))
    broken += [Self.row("counterpart_name", "Sam\nSam"), Self.row("occurred_at", "yesterday")]
    broken += [Self.row("occurred_at", nil), Data(#"{"id":"x"}"#.utf8), Data()]
    for data in broken {
      #expect(throws: (any Error).self) { try PartnerNotice.decodeList(from: data) }
    }
  }

  @Test("It encodes the contract's four keys and nothing else, and reads its own output")
  func encodesOnlyTheContractKeys() throws {
    let notice = PartnerNotice(
      id: UUID(), counterpartName: "Sam", occurredAt: Date(timeIntervalSince1970: 1_796_548_500))
    let data = try JSONEncoder().encode([notice])
    let rows = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
    #expect(Set(rows[0].keys) == ["id", "kind", "counterpart_name", "occurred_at"])
    #expect(rows[0]["kind"] as? String == "partner_unpaired")
    #expect(try PartnerNotice.decodeList(from: data) == [notice])
  }

  @Test("Newest first; equal times keep a stable order")
  func newestFirst() {
    let base = Date(timeIntervalSince1970: 1_796_548_500)
    let old = PartnerNotice(id: UUID(), counterpartName: "Jo", occurredAt: base - 3600)
    let new = PartnerNotice(id: UUID(), counterpartName: "Sam", occurredAt: base)
    #expect(PartnerNotice.newestFirst([old, new]).map(\.counterpartName) == ["Sam", "Jo"])
    let twin = PartnerNotice(id: UUID(), counterpartName: "Kim", occurredAt: base)
    #expect(PartnerNotice.newestFirst([twin, new]) == PartnerNotice.newestFirst([new, twin]))
  }
}

/// Who gets a notice (mirrors `end_partnership`): the person who did not unpair, never the caller.
@MainActor
@Suite("Partner notices: who gets one (fake backend)")
struct PartnerNoticeRecipientTests {
  @Test("My own unpair leaves me without a notice")
  func ownUnpairCreatesNoNotice() async throws {
    let harness = await Harness.protected()
    try await harness.model.unpair()
    #expect(try await harness.partner.listPartnerNotices().isEmpty)
    await harness.model.refresh()
    #expect(harness.model.unpairedNotice == nil)
    #expect(HomeStore(app: harness.model).unpairedCard == nil)
  }

  @Test("My partner unpairs: one notice with their name and the time")
  func partnerUnpairedCreatesNotice() async throws {
    let harness = await Harness.protected()
    harness.partner.simulatePartnerUnpaired()
    let notices = try await harness.partner.listPartnerNotices()
    #expect(notices.map(\.counterpartName) == ["Sam"])
    #expect(notices.first?.kind == .partnerUnpaired)
    #expect(notices.first?.occurredAt == harness.clock.now)
    #expect(try await harness.partner.myPartner() == .none)
    // Nothing happens without a pairing.
    harness.partner.simulatePartnerUnpaired()
    #expect(try await harness.partner.listPartnerNotices().count == 1)
  }

  @Test("A friend I am partner for unpairs: one notice, no P7 row")
  func friendUnpairedCreatesNotice() async throws {
    let model = PreviewData.model(.partnerFor)
    let fake = try #require(model.env.partner as? FakePartnerService)
    fake.simulateFriendUnpaired(PreviewData.friendJo.id)
    #expect(try await fake.listPartnerNotices().map(\.counterpartName) == ["Jo"])
    #expect(try await fake.alerts(friend: PreviewData.friendJo.id).isEmpty)
  }

  @Test("A mutual friend unpairs: a notice, and my own pairing with them is no longer mutual")
  func mutualFriendUnpairedCreatesNotice() async throws {
    let model = PreviewData.model(.mutual)
    let fake = try #require(model.env.partner as? FakePartnerService)
    let friend = try #require(model.friends.first)
    fake.simulateFriendUnpaired(friend.id)
    await model.refresh()
    #expect(model.unpairedNotice?.counterpartName == friend.displayName)
    #expect(model.myPartner.partner?.isMutual == false)
    // I unpair from them in turn: that is my own unpair, so no second notice.
    try await model.unpair()
    #expect(try await fake.listPartnerNotices().count == 1)
  }

  @Test("Dismissing is idempotent; any other id is not found; signed out gets nothing")
  func dismissRules() async throws {
    let harness = await Harness.protected()
    harness.partner.simulatePartnerUnpaired()
    let id = try #require(try await harness.partner.listPartnerNotices().first?.id)
    try await harness.partner.dismissPartnerNotice(id)
    let first = harness.partner.noticeRows.first?.dismissedAt
    harness.clock.advance(by: 60)
    try await harness.partner.dismissPartnerNotice(id)
    #expect(first != nil && harness.partner.noticeRows.first?.dismissedAt == first)
    #expect(try await harness.partner.listPartnerNotices().isEmpty)
    await #expect(throws: PartnerError.notFound) {
      try await harness.partner.dismissPartnerNotice(UUID())
    }
    await harness.partner.signOut()
    await #expect(throws: PartnerError.notSignedIn) {
      _ = try await harness.partner.listPartnerNotices()
    }
    await #expect(throws: PartnerError.notSignedIn) {
      try await harness.partner.dismissPartnerNotice(id)
    }
  }

  @Test("The server deletes a notice 30 days after it was created, dismissed or not")
  func retention() async throws {
    let harness = await Harness.protected()
    harness.partner.simulatePartnerUnpaired()
    let id = try #require(try await harness.partner.listPartnerNotices().first?.id)
    harness.clock.advance(by: FakePartnerService.noticeRetentionSeconds - 60)
    #expect(try await harness.partner.listPartnerNotices().count == 1)
    harness.clock.advance(by: 120)
    #expect(try await harness.partner.listPartnerNotices().isEmpty)
    await #expect(throws: PartnerError.notFound) {
      try await harness.partner.dismissPartnerNotice(id)
    }
  }
}

/// AppModel + HomeStore: load, one card at a time, "Got it", failures, relaunch, signed out.
@MainActor
@Suite("M1-UnpairedCard (PA-5, FL-09 step 11a)")
struct UnpairedCardTests {
  @Test("Home shows the card after the partner unpaired: name, date and time")
  func cardAfterPartnerUnpaired() async throws {
    let harness = await Harness.protected()
    let home = HomeStore(app: harness.model)
    #expect(home.unpairedCard == nil)

    // T1 "Simulate: partner unpaired".
    let settings = SettingsStore(app: harness.model)
    #expect(settings.canSimulatePartnerUnpaired)
    await settings.simulatePartnerUnpaired()

    let card = try #require(home.unpairedCard)
    let when = Fmt.dayTime(harness.clock.now, harness.clock.calendar)
    #expect(
      card.sentence
        == "Sam unpaired from you on \(when). You two no longer share levels, requests or alerts.")
    #expect(card.errorText == nil)
    #expect(!harness.model.hasPartner)
    #expect(home.partnerLine == "Partner: none yet")
    #expect(!settings.canSimulatePartnerUnpaired)
  }

  @Test("Home loading asks the server; the card is not kept on the device")
  func homeLoadFetches() async throws {
    let harness = await Harness.protected()
    harness.partner.simulatePartnerUnpaired()
    let home = HomeStore(app: harness.model)
    #expect(home.unpairedCard == nil)
    await home.load()
    #expect(home.unpairedCard?.id == harness.partner.noticeRows.first?.notice.id)
  }

  @Test("Got it: the card goes, the server has the dismissal, and a relaunch shows nothing")
  func gotItDismissesForGood() async throws {
    let install = try SimulatedInstall()
    let first = install.launch()
    _ = try await first.partner.setDisplayName("Alex")
    first.partner.simulateInviteAccepted(by: "Sam")
    await first.model.launch()
    first.partner.simulatePartnerUnpaired()

    // The notice survives a relaunch until it is dismissed.
    let second = install.launch()
    await second.model.launch()
    let home = HomeStore(app: second.model)
    #expect(home.unpairedCard != nil)
    await home.dismissUnpairedCard()
    #expect(home.unpairedCard == nil)
    #expect(second.partner.noticeRows.first?.dismissedAt == install.clock.now)

    let third = install.launch()
    await third.model.launch()
    #expect(HomeStore(app: third.model).unpairedCard == nil)
    #expect(try await third.partner.listPartnerNotices().isEmpty)
  }

  @Test("Several notices: the newest first, one card at a time")
  func oneCardAtATime() async throws {
    let harness = await Harness.protected()
    harness.partner.friendList = [PreviewData.friendJo]
    harness.partner.simulateFriendUnpaired(PreviewData.friendJo.id)
    harness.clock.advance(by: 3600)
    harness.partner.simulatePartnerUnpaired()
    await harness.model.refresh()

    let home = HomeStore(app: harness.model)
    #expect(harness.model.partnerNotices.map(\.counterpartName) == ["Sam", "Jo"])
    #expect(home.unpairedCard?.sentence.hasPrefix("Sam unpaired from you on ") == true)
    await home.dismissUnpairedCard()
    #expect(home.unpairedCard?.sentence.hasPrefix("Jo unpaired from you on ") == true)
    await home.dismissUnpairedCard()
    #expect(home.unpairedCard == nil)
    #expect(harness.partner.noticeRows.allSatisfy { $0.dismissedAt != nil })
  }

  @Test("Offline Got it: the card stays, says why, and goes once the dismissal reaches the server")
  func offlineDismissKeepsTheCard() async throws {
    let harness = await Harness.protected()
    harness.partner.simulatePartnerUnpaired()
    await harness.model.refresh()
    let home = HomeStore(app: harness.model)
    let id = try #require(home.unpairedCard?.id)

    harness.partner.isOffline = true
    await home.dismissUnpairedCard()
    #expect(home.unpairedCard?.id == id)
    #expect(home.unpairedCard?.errorText == "You're offline. Partner features need a connection.")
    #expect(harness.partner.noticeRows.first?.dismissedAt == nil)
    // Still offline at the next Home load: the card is not lost.
    await home.load()
    #expect(home.unpairedCard?.id == id)

    harness.partner.isOffline = false
    await home.dismissUnpairedCard()
    #expect(home.unpairedCard == nil)
    #expect(harness.model.noticeDismissError == nil)
    #expect(harness.partner.noticeRows.first?.dismissedAt != nil)
    await home.load()
    #expect(home.unpairedCard == nil)
  }

  @Test("A server error on Got it keeps the card as well")
  func serverErrorKeepsTheCard() async throws {
    let harness = await Harness.protected()
    harness.partner.simulatePartnerUnpaired()
    await harness.model.refresh()
    let home = HomeStore(app: harness.model)
    harness.partner.nextError = .server
    await home.dismissUnpairedCard()
    #expect(home.unpairedCard?.errorText == "That didn't work. Try again in a moment.")
    await home.dismissUnpairedCard()
    #expect(home.unpairedCard == nil)
  }

  @Test("Not found on Got it (deleted after 30 days) counts as dismissed")
  func notFoundCountsAsDismissed() async throws {
    let harness = await Harness.protected()
    harness.partner.simulatePartnerUnpaired()
    await harness.model.refresh()
    let home = HomeStore(app: harness.model)
    #expect(home.unpairedCard != nil)
    harness.clock.advance(by: FakePartnerService.noticeRetentionSeconds + 60)
    await home.dismissUnpairedCard()
    #expect(home.unpairedCard == nil)
    #expect(harness.model.noticeDismissError == nil)
  }

  @Test("An old notice simply stops showing at the next load")
  func oldNoticeStopsShowing() async throws {
    let harness = await Harness.protected()
    harness.partner.simulatePartnerUnpaired()
    await harness.model.refresh()
    #expect(harness.model.unpairedNotice != nil)
    harness.clock.advance(by: FakePartnerService.noticeRetentionSeconds + 60)
    await HomeStore(app: harness.model).load()
    #expect(harness.model.unpairedNotice == nil)
  }

  @Test("Signed out: no card, and nothing is asked of the server")
  func signedOutShowsNothing() async throws {
    let harness = await Harness.protected()
    harness.partner.simulatePartnerUnpaired()
    await harness.model.refresh()
    #expect(harness.model.unpairedNotice != nil)

    await harness.model.signOutAndForget()
    let home = HomeStore(app: harness.model)
    #expect(home.unpairedCard == nil)
    #expect(harness.model.partnerNotices.isEmpty)
    await home.load()
    #expect(home.unpairedCard == nil)

    // Never signed in at all.
    let solo = await Harness.protected(paired: false)
    await HomeStore(app: solo.model).load()
    #expect(HomeStore(app: solo.model).unpairedCard == nil)
  }

  @Test("The preview scenario shows the card and keeps it after Home loads")
  func previewScenario() async throws {
    let model = PreviewData.model(.unpairedCard)
    let home = HomeStore(app: model)
    #expect(home.unpairedCard?.id == PreviewData.samUnpairedNoticeID)
    await home.load()
    #expect(home.unpairedCard?.id == PreviewData.samUnpairedNoticeID)
    #expect(!model.hasPartner)
  }
}
