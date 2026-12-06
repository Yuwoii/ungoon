import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// SO-2 / PR-4 (Round 1 Step 3, slice 3C): the urge record's on-device format. Old snapshots with the 1–5 `rating`
/// keep decoding (upgraded users must not lose state); new records never write it.
@MainActor
@Suite("Urge record persistence (SO-2, PR-4)")
struct UrgeRecordPersistenceTests {
  /// A snapshot as build 1 wrote it: one urge record with the old 1–5 rating.
  static func legacySnapshotData(rating: Any = 4) throws -> Data {
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.urgeRecords = [UrgeRecord(endedAt: FixedClock.reference - 3600)]
    var root = try #require(
      JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot)) as? [String: Any])
    var records = try #require(root["urgeRecords"] as? [[String: Any]])
    records[0]["rating"] = rating
    root["urgeRecords"] = records
    return try JSONSerialization.data(withJSONObject: root)
  }

  /// The JSON objects of the snapshot's urge records.
  static func encodedRecords(_ snapshot: DeviceSnapshot) throws -> [[String: Any]] {
    let root = try #require(
      JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot)) as? [String: Any])
    return try #require(root["urgeRecords"] as? [[String: Any]])
  }

  @Test("An old snapshot with a 1–5 rating decodes; the record counts as a session only")
  func legacyRatingDecodes() throws {
    let snapshot = try JSONDecoder().decode(
      DeviceSnapshot.self, from: Self.legacySnapshotData())
    #expect(snapshot.onboardingComplete)
    let record = try #require(snapshot.urgeRecords.first)
    #expect(record.endedAt == FixedClock.reference - 3600)
    #expect(record.outcome == nil)
    #expect(record.feeling == nil)

    let model = Harness(snapshot: snapshot).model
    #expect(model.urgesThisMonth == 1)
    #expect(model.urgeMonthSummary == UrgeMonthSummary(sessions: 1, answered: 0, gotThrough: 0))
  }

  @Test("A damaged legacy rating still fails like any other damaged field")
  func damagedLegacyRatingFails() throws {
    let data = try Self.legacySnapshotData(rating: "four")
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode(DeviceSnapshot.self, from: data)
    }
  }

  @Test("Outcome and feeling round-trip; a skipped record keeps neither")
  func roundTrip() throws {
    var snapshot = DeviceSnapshot()
    snapshot.urgeRecords = [
      UrgeRecord(endedAt: FixedClock.reference - 60, outcome: .gotThrough, feeling: .weaker),
      UrgeRecord(endedAt: FixedClock.reference - 30, outcome: .notThisTime, feeling: .stronger),
      UrgeRecord(endedAt: FixedClock.reference - 20, outcome: .notThisTime),
      UrgeRecord(endedAt: FixedClock.reference - 10),
    ]
    let decoded = try JSONDecoder().decode(
      DeviceSnapshot.self, from: JSONEncoder().encode(snapshot))
    #expect(decoded == snapshot)
    #expect(decoded.urgeRecords.map(\.outcome) == [.gotThrough, .notThisTime, .notThisTime, nil])
    #expect(decoded.urgeRecords.map(\.feeling) == [.weaker, .stronger, nil, nil])
  }

  @Test("New records never write `rating`, and an upgraded record drops it on the next save")
  func ratingIsNeverWritten() throws {
    let model = Harness(
      snapshot: try JSONDecoder().decode(
        DeviceSnapshot.self, from: Self.legacySnapshotData())
    ).model
    model.saveUrge(outcome: .gotThrough, feeling: .same)
    model.saveUrge(outcome: nil, feeling: nil)
    let records = try Self.encodedRecords(model.snapshot)
    #expect(records.count == 3)
    for record in records {
      #expect(record["rating"] == nil)
      #expect(Set(record.keys).isSubset(of: ["endedAt", "outcome", "feeling"]))
    }
    #expect(records[1]["outcome"] as? String == "gotThrough")
    #expect(records[1]["feeling"] as? String == "same")
    // Skipped: no outcome or feeling keys at all.
    #expect(Set(records[2].keys) == ["endedAt"])
  }

  @Test("Outcomes survive a relaunch from the stored snapshot")
  func relaunch() async {
    let harness = await Harness.protected(paired: false)
    harness.model.saveUrge(outcome: .notThisTime, feeling: .stronger)
    let relaunched = Harness(snapshot: harness.model.snapshot).model
    #expect(relaunched.urgeRecords.last?.outcome == .notThisTime)
    #expect(relaunched.urgeRecords.last?.feeling == .stronger)
    #expect(
      relaunched.urgeMonthSummary == UrgeMonthSummary(sessions: 1, answered: 1, gotThrough: 0))
  }
}

/// X2 / X3 on `GetHelpStore` (SO-2, wireframes X2 / X3): "Stop" still asks, no shame copy, "Urge still strong? Get
/// help" returns to X1, and the month summary counts.
@MainActor
@Suite("Urge guide and outcome (X2, X3)")
struct UrgeOutcomeStoreTests {
  private static func home(_ model: AppModel) -> GetHelpStore {
    GetHelpStore(app: model, context: HelpContext(origin: .home))
  }

  @Test("Stop (or the close button) part-way still asks the outcome; the timer ends")
  func stopStillAsks() {
    let model = PreviewData.model(.protected)
    let store = Self.home(model)
    store.startGuide()
    (model.env.clock as? FixedClock)?.advance(by: 60)
    #expect(store.variantID == "X2-Running")
    store.stop()
    #expect(store.phase == .outcome)
    #expect(store.variantID == "X3-Ask")
    #expect(model.sosTimerStart == nil)
    #expect(model.urgeRecords.isEmpty)  // nothing saved until answered or skipped
    // …but the session is pending on the device, so a kill on X3-Ask does not lose it.
    #expect(model.urgeOutcomePendingSince == model.now)
    #expect(model.snapshot.urgeOutcomePendingSince == model.now)
  }

  @Test("Killed on X3-Ask: the relaunch asks again (from Home), and the answer keeps the time the guide ended")
  func killOnAskReasksAfterRelaunch() async {
    let harness = await Harness.protected(paired: false)
    let store = Self.home(harness.model)
    store.startGuide()
    harness.clock.advance(by: 120)
    store.stop()
    let endedAt = harness.model.now

    let relaunched = Harness(snapshot: harness.model.snapshot)
    relaunched.clock.advance(by: 120 + 300)  // five minutes after the stop
    let model = relaunched.model
    #expect(model.hasFreshUrgeOutcomePending)
    // A block screen's entry still starts on its card.
    let shield = GetHelpStore(
      app: model,
      context: HelpContext(origin: .shield(ShieldHandoff(slot: .social, at: model.now))))
    #expect(shield.phase == .hub)
    let again = Self.home(model)
    #expect(again.variantID == "X3-Ask")
    again.answer(outcome: .gotThrough)
    #expect(model.urgeRecords == [UrgeRecord(endedAt: endedAt, outcome: .gotThrough)])
    #expect(model.urgeOutcomePendingSince == nil)
    #expect(model.snapshot.urgeOutcomePendingSince == nil)
  }

  @Test("A stale unanswered X3-Ask counts as a skipped session; X1 opens")
  func staleAskCountsAsSkipped() async {
    let harness = await Harness.protected(paired: false)
    let store = Self.home(harness.model)
    store.startGuide()
    store.stop()
    let endedAt = harness.model.now

    let relaunched = Harness(snapshot: harness.model.snapshot)
    relaunched.clock.advance(by: TimeInterval(AppModel.urgeTimerResumeGraceSeconds + 60))
    let model = relaunched.model
    #expect(Self.home(model).phase == .hub)
    await model.refresh()
    #expect(model.urgeRecords == [UrgeRecord(endedAt: endedAt)])
    #expect(model.urgeOutcomePendingSince == nil)
    #expect(model.urgeMonthSummary == UrgeMonthSummary(sessions: 1, answered: 0, gotThrough: 0))
  }

  @Test("A new guide while the last one is unanswered keeps the old one as a skipped session")
  func newGuideSettlesPendingAsk() {
    let model = PreviewData.model(.protected)
    let first = Self.home(model)
    first.startGuide()
    first.stop()
    let endedAt = model.now
    // Closed some other way (no answer); a later X1 from a block screen starts a new guide.
    let second = GetHelpStore(
      app: model,
      context: HelpContext(origin: .shield(ShieldHandoff(slot: .social, at: model.now))))
    (model.env.clock as? FixedClock)?.advance(by: 30)
    second.startGuide()
    #expect(model.urgeRecords == [UrgeRecord(endedAt: endedAt)])
    #expect(model.urgeOutcomePendingSince == nil)
    second.stop()
    second.answer(outcome: .notThisTime)
    #expect(model.urgeRecords.count == 2)
    #expect(model.urgeMonthSummary == UrgeMonthSummary(sessions: 2, answered: 1, gotThrough: 0))
  }

  @Test("Back after more than 70 min with X1 still open: the guide is not frozen at 10:00 and saves nothing stale")
  func staleTimerUnderOpenGuide() async {
    // Root cover (helpPresentation set): the foreground keeps the timer, so X2 shows X2-Done, not a frozen 10:00.
    let harness = await Harness.protected(paired: false)
    let model = harness.model
    model.openHelp(.home)
    let store = Self.home(model)
    store.startGuide()
    harness.clock.advance(by: 4300)  // past the timer plus the grace period
    await model.refresh()
    #expect(model.sosTimerStart != nil)
    #expect(store.variantID == "X2-Done")

    // T6's own cover (no helpPresentation): the foreground drops the stale timer, and X1 follows the model.
    let other = await Harness.protected(paired: false)
    let t6 = Self.home(other.model)
    t6.startGuide()
    other.clock.advance(by: 4300)
    await other.model.refresh()
    #expect(other.model.sosTimerStart == nil)
    t6.urgeStateChanged()  // GetHelpView's onChange(of: sosTimerStart)
    #expect(t6.phase == .hub)
    #expect(t6.variantID != "X2-Running")
    #expect(other.model.urgeRecords.isEmpty)
    #expect(other.model.urgeOutcomePendingSince == nil)
  }

  @Test("The model settling a stale X3-Ask under an open screen sends it back to X1 (no second record)")
  func settledAskReturnsToHub() async {
    let harness = await Harness.protected(paired: false)
    let store = Self.home(harness.model)
    store.startGuide()
    store.stop()
    harness.clock.advance(by: TimeInterval(AppModel.urgeTimerResumeGraceSeconds + 60))
    await harness.model.refresh()  // no root cover: settled as skipped
    #expect(harness.model.urgeRecords.count == 1)
    store.urgeStateChanged()
    #expect(store.phase == .hub)
    store.answer(outcome: .gotThrough)  // not on X3-Ask any more: ignored
    #expect(harness.model.urgeRecords.count == 1)
  }

  @Test("X2-Done 'Continue' asks the same question")
  func doneAsks() {
    let model = PreviewData.model(.sosDone)
    let store = Self.home(model)
    #expect(store.variantID == "X2-Done")
    store.finishGuide()
    #expect(store.variantID == "X3-Ask")
  }

  @Test("'Not this time' saves, with a kind line and no shame copy")
  func notThisTime() {
    let model = PreviewData.model(.soloSocial)
    let store = Self.home(model)
    store.startGuide()
    store.stop()
    store.answer(outcome: .notThisTime)
    #expect(store.phase == .saved)
    #expect(model.urgeRecords.last?.outcome == .notThisTime)
    #expect(store.savedComfort == "That's okay. Noticing it is a start.")
    // The String Catalog plural gives "1 urge" on iOS; the Linux harness has no catalog and keeps "urges".
    #expect(store.savedLine.hasPrefix("You got through 0 of 1 urge"))
    let shown = [store.savedComfort ?? "", store.savedLine].joined(separator: " ").lowercased()
    for word in ["fail", "relapse", "gave in", "lost", "weak", "should", "bad", "shame", "only"] {
      #expect(!shown.contains(word), "shame copy: \(word)")
    }
  }

  @Test("'Yes, I did' has no comfort line; the feeling is optional and toggles")
  func gotThroughWithFeeling() {
    let model = PreviewData.model(.protected)
    let store = Self.home(model)
    store.startGuide()
    store.stop()
    store.setFeeling(.stronger)
    #expect(store.feeling == .stronger)
    store.setFeeling(.stronger)
    #expect(store.feeling == nil)
    store.setFeeling(.same)
    store.answer(outcome: .gotThrough)
    #expect(
      model.urgeRecords.last == UrgeRecord(endedAt: model.now, outcome: .gotThrough, feeling: .same)
    )
    #expect(store.savedComfort == nil)
    #expect(store.feeling == nil)
  }

  @Test("Skip saves a session without outcome or feeling (even one picked first)")
  func skip() {
    let model = PreviewData.model(.protected)
    let store = Self.home(model)
    store.startGuide()
    store.stop()
    store.setFeeling(.weaker)
    store.skip()
    #expect(store.phase == .saved)
    #expect(model.urgeRecords.last == UrgeRecord(endedAt: model.now))
    #expect(model.urgesThisMonth == 1)
    #expect(!model.urgeMonthSummary.hasAnswers)
    #expect(store.savedComfort == nil)
    // "1 time" from the catalog's plural on Apple platforms; the Linux stand-in returns the key text.
    #expect(store.savedLine.hasPrefix("Saved. You used the guide 1 time"))
  }

  @Test("Answers only count in X3-Ask (a second tap after saving does not save twice)")
  func answerOnlyOnce() {
    let model = PreviewData.model(.protected)
    let store = Self.home(model)
    store.answer(outcome: .gotThrough)  // on X1: ignored
    #expect(model.urgeRecords.isEmpty)
    store.startGuide()
    store.stop()
    store.answer(outcome: .gotThrough)
    store.answer(outcome: .notThisTime)
    store.skip()
    #expect(model.urgeRecords.count == 1)
  }

  @Test("'Urge still strong? Get help' returns to X1, the block's card included")
  func stillStrongReturnsToHub() async {
    let home = Self.home(PreviewData.model(.protected))
    home.startGuide()
    home.stop()
    home.answer(outcome: .notThisTime)
    home.stillStrong()
    #expect(home.phase == .hub)
    #expect(home.variantID == "X1-Home-Paired")
    #expect(home.savedComfort == nil)

    let harness = await Harness.protected()
    let shield = GetHelpStore(
      app: harness.model,
      context: HelpContext(
        origin: .shield(ShieldHandoff(slot: .porn, at: harness.model.now))))
    let card = shield.variantID
    shield.startGuide()
    shield.stop()
    shield.skip()
    shield.stillStrong()
    #expect(shield.variantID == card)
    #expect(shield.contextCard != nil)
  }

  @Test("The month summary counts answered sessions this month; skips and older months don't")
  func monthSummary() {
    // urgesSaved: 2 got through, 1 not this time, 1 skipped (all this month).
    let model = PreviewData.model(.urgesSaved)
    #expect(model.urgeMonthSummary == UrgeMonthSummary(sessions: 4, answered: 3, gotThrough: 2))
    let store = Self.home(model)
    store.startGuide()
    store.stop()
    store.answer(outcome: .gotThrough)
    #expect(store.savedLine == "You got through 3 of 4 urges this month.")
    #expect(model.urgesThisMonth == 5)  // ST-3 session count: every session, answered or not

    // A month later the old answers no longer count.
    (model.env.clock as? FixedClock)?.advance(by: 40 * 24 * 3600)
    #expect(model.urgeMonthSummary == UrgeMonthSummary(sessions: 0, answered: 0, gotThrough: 0))
    #expect(model.urgesThisMonth == 0)
  }

  @Test("Guide prompts promise nothing (App Review 1.4.1)")
  func promptsPromiseNothing() {
    #expect(GetHelpStore.prompt(0) == "Urges usually rise and fall. Notice where you feel it.")
    for index in 0..<GetHelpStore.promptCount {
      let prompt = GetHelpStore.prompt(index).lowercased()
      for phrase in ["weaker", "peak", "pass", "will", "science", "guarantee", "gone"] {
        #expect(!prompt.contains(phrase), "prompt \(index) promises: \(phrase)")
      }
    }
    // Still 10 minutes (an assumption, see AppModel.urgeTimerSeconds), one prompt per 2 minutes.
    #expect(AppModel.urgeTimerSeconds == 600)
  }

  @Test("X5: 'Message Sam' with the disclosure; the result offers Back to help")
  func message() async {
    let harness = await Harness.protected()
    let store = GetHelpStore(app: harness.model, context: HelpContext(origin: .home))
    #expect(store.messageTitle == "Message Sam")
    #expect(store.messageDisclosure == "Sam gets: “Alex is having a hard moment.” Nothing else.")
    await store.ping()
    #expect(store.variantID == "X5-Sent")
    #expect(store.pingMessage == "Sam got: “Alex is having a hard moment.”")
    #expect(harness.partner.sosPings.count == 1)
    store.backToHub()
    #expect(store.variantID == "X1-Home-Paired")
    await store.ping()
    #expect(store.variantID == "X5-Throttled")
    #expect(store.pingMessage.hasPrefix("You messaged Sam at "))
  }

  @Test("P7-SOS: the partner's feed shows exactly the words X1's disclosure promises, nothing else")
  func partnerFeedMatchesDisclosure() async {
    let harness = await Harness.protected()
    let store = GetHelpStore(app: harness.model, context: HelpContext(origin: .home))
    let alerts = AlertsStore(app: harness.model, friend: PreviewData.friendJo)
    let alert = PartnerAlert(id: UUID(), friendName: "Alex", kind: .sos, at: harness.model.now)
    let p7 = alerts.sentence(alert)
    #expect(p7 == "Alex is having a hard moment.")
    #expect(store.messageDisclosure == "Sam gets: “\(p7)” Nothing else.")
  }
}
