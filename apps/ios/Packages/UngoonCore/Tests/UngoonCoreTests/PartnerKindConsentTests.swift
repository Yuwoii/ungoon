import Foundation
import Testing

@testable import UngoonCore

/// PA-8: the pure consent rules. Everything that is not an explicit yes for every kind is `overall`.
struct PartnerKindConsentTests {
  private let since = Date(timeIntervalSince1970: 1_780_000_000)

  private func agreed(_ kinds: Set<ModuleKind>) -> PartnerKindConsent {
    var consent = PartnerKindConsent()
    consent.agree(to: kinds)
    return consent
  }

  @Test func noRecordShowsNothing() {
    let consent = PartnerKindConsent()
    #expect(consent.view(for: []) == .overall)
    #expect(consent.view(for: [.gambling]) == .overall)
    #expect(consent.newKinds(for: [.gambling]).isEmpty)
    #expect(!consent.asksExistingPair, "nobody is asked without a partner")
  }

  @Test func yesCoversTheListedKindsOnly() {
    let consent = agreed([.gambling, .porn])
    #expect(consent.view(for: [.gambling, .porn]) == .perModule)
    #expect(consent.view(for: [.gambling]) == .perModule)
    #expect(consent.view(for: [.gambling, .gaming]) == .overall)
    #expect(consent.newKinds(for: [.gambling, .gaming]) == [.gaming])
  }

  @Test func yesWithoutModulesAsksBeforeTheFirstOne() {
    let consent = agreed([])
    #expect(consent.newKinds(for: [.porn]) == [.porn])
    #expect(consent.view(for: [.porn]) == .overall)
  }

  @Test func refusingHidesEveryKind() {
    var consent = agreed([.gambling])
    consent.refuse()
    #expect(consent.answer == .no)
    #expect(consent.view(for: [.gambling]) == .overall)
    #expect(consent.view(for: []) == .overall)
    #expect(consent.newKinds(for: [.gambling, .gaming]).isEmpty, "a no is not asked again")
  }

  @Test func newKindThenShow() {
    var consent = agreed([.gambling])
    consent.willSend([.gambling, .gaming])
    #expect(consent.unagreedSentKinds == [.gaming])
    consent.agreeAlso(to: [.gaming])
    #expect(consent.view(for: [.gambling, .gaming]) == .perModule)
    #expect(consent.unagreedSentKinds.isEmpty)
  }

  @Test func deletingAnUnansweredKindDoesNotReopenTheView() {
    var consent = agreed([.gambling])
    consent.willSend([.gaming])
    #expect(consent.view(for: [.gambling]) == .overall, "its requests and alerts are still on the server")
    #expect(consent.newKinds(for: [.gambling]) == [.gaming])
  }

  @Test func agreeAlsoNeedsAnEarlierYes() {
    var consent = PartnerKindConsent()
    consent.agreeAlso(to: [.gaming])
    #expect(consent.view(for: [.gaming]) == .overall)
    consent.refuse()
    consent.agreeAlso(to: [.gaming])
    #expect(consent.view(for: [.gaming]) == .overall)
  }

  @Test func yesNeverCoversAKindThatWasNotListed() {
    var consent = PartnerKindConsent()
    consent.refuse()
    consent.willSend([.porn])
    #expect(consent.earlierKinds(besides: [.gaming]) == [.porn], "P10-Ask has to name it")
    consent.agree(to: [.gaming])
    #expect(consent.agreedKinds == [.gaming])
    #expect(consent.unagreedSentKinds == [.porn])
    #expect(consent.view(for: [.gaming]) == .overall)
    #expect(consent.newKinds(for: [.gaming]) == [.porn])
    consent.agree(to: [.gaming, .porn])
    #expect(consent.view(for: [.gaming]) == .perModule)
  }

  @Test func yesToAnEmptyListCoversNothing() {
    var consent = PartnerKindConsent()
    consent.refuse()
    consent.willSend([.porn])
    consent.agree(to: [])
    #expect(consent.view(for: []) == .overall)
    #expect(consent.view(for: [.porn]) == .overall)
    #expect(consent.newKinds(for: []) == [.porn])
  }

  @Test func aSecondYesDropsWhatItDoesNotList() {
    var consent = agreed([.gambling])
    consent.agree(to: [.gaming])
    #expect(consent.view(for: [.gaming]) == .overall, "gambling rows may still be on the server")
    #expect(consent.earlierKinds(besides: [.gaming]) == [.gambling])
  }

  @Test func kindsFoundOnTheServerNeedAYesToo() {
    var consent = agreed([.gambling])
    consent.noteOnServer([.gambling])
    #expect(consent.view(for: [.gambling]) == .perModule)
    consent.noteOnServer([.gambling, .porn])
    #expect(consent.view(for: [.gambling]) == .overall)
    #expect(consent.newKinds(for: [.gambling]) == [.porn])
  }

  @Test func theAnswerBelongsToOnePairing() {
    var consent = agreed([.gambling])
    consent.pairingIsGone()
    #expect(consent.answer == .yes, "given while inviting: it waits for the pairing")
    consent.bind(to: since)
    consent.bind(to: since.addingTimeInterval(0.4))
    #expect(consent.view(for: [.gambling]) == .perModule)

    var other = consent
    other.bind(to: since.addingTimeInterval(3600))
    #expect(other.answer == nil)
    #expect(other.view(for: [.gambling]) == .overall)
    #expect(other.asksExistingPair)

    consent.pairingIsGone()
    #expect(consent == PartnerKindConsent())
  }

  @Test func existingPairIsAskedOnce() {
    var consent = PartnerKindConsent()
    consent.bind(to: since)
    #expect(consent.asksExistingPair)
    consent.markAskedWhilePaired()
    #expect(!consent.asksExistingPair)
    #expect(consent.view(for: [.gambling]) == .overall)
    consent.askAgainWhilePaired()
    #expect(consent.asksExistingPair)
    consent.refuse()
    #expect(!consent.asksExistingPair, "answered: never asked again")
  }

  @Test func storedViewIsUnknownWhileWriting() {
    var consent = agreed([.gambling])
    consent.didStore(.perModule)
    #expect(consent.storedView == .perModule)
    consent.willStoreView()
    #expect(consent.storedView == nil)
  }

  @Test func codingRoundTrip() throws {
    var consent = agreed([.gambling])
    consent.bind(to: since)
    consent.willSend([.custom])
    consent.didStore(.overall)
    let data = try JSONEncoder().encode(consent)
    #expect(try JSONDecoder().decode(PartnerKindConsent.self, from: data) == consent)
  }

  @Test(arguments: [
    #"{}"#, #"[]"#, #""yes""#, #"{"answer":"yes"}"#,
    #"{"answer":"maybe","agreedKinds":["porn"],"unagreedSentKinds":[],"wasAskedWhilePaired":true}"#,
    #"{"answer":"yes","agreedKinds":["unknown_kind"],"unagreedSentKinds":[],"wasAskedWhilePaired":true}"#,
  ])
  func anUnreadableRecordIsNoRecord(json: String) throws {
    let consent = try JSONDecoder().decode(PartnerKindConsent.self, from: Data(json.utf8))
    #expect(consent == PartnerKindConsent())
    #expect(consent.view(for: []) == .overall)
  }
}
