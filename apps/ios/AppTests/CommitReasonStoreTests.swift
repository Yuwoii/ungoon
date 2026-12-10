import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// S6 · Commit wait + reason (LV-4, LV-5, LV-6; Improvement Round 1 Step 1 slice D).
@MainActor
@Suite("S6 · Commit wait + reason")
struct CommitReasonStoreTests {
  static let token = Data([0x5E, 0x6F, 0x70])
  static let reason = "ranked match with Tim, then bed"

  /// X1-Shield-Commit has started the wait; S6 appeared.
  private static func started(_ harness: Harness) -> CommitReasonStore {
    harness.model.startCommitWait(.gaming)
    let store = CommitReasonStore(
      app: harness.model,
      handoff: ShieldHandoff(slot: .gaming, target: token, at: harness.model.now))
    store.appear()
    return store
  }

  private static var firstWait: TimeInterval {
    TimeInterval(RuleConstants.commitCooldownBaseSeconds)
  }

  @Test("Cooling: a live countdown and 'Ready at', persisted per slot")
  func cooling() async {
    let harness = await Harness.protected()
    let store = Self.started(harness)
    let now = harness.model.now
    #expect(store.variantID(at: now) == "S6-Cooling")
    #expect(store.remainingSeconds(at: now) == RuleConstants.commitCooldownBaseSeconds)
    #expect(store.readyAt(at: now) == now + Self.firstWait)
    #expect(
      store.readyAtText(at: now)
        == "Ready at \(Fmt.time(now + Self.firstWait, harness.model.calendar)).")
    #expect(!store.canSubmit(at: now))
    #expect(harness.model.snapshot.runtimes[.gaming]?.cooldown?.step == 0)
    harness.clock.advance(by: 10)
    #expect(store.remainingSeconds(at: harness.model.now) == 20)
  }

  @Test("Under 15 trimmed characters is refused (S6-TooShort)")
  func tooShortIsRefused() async {
    let harness = await Harness.protected()
    let store = Self.started(harness)
    harness.clock.advance(by: Self.firstWait)
    #expect(store.variantID(at: harness.model.now) == "S6-Entry")
    store.reason = "   bored with it   "  // 13 characters after trimming
    #expect(store.characterCount == 13)
    #expect(store.counterText == "13/15+")
    // Still typing: only the live counter, no error yet.
    #expect(!store.isTooShort)
    #expect(store.tooShortText == nil)
    #expect(store.variantID(at: harness.model.now) == "S6-Entry")
    // The field lost focus with 13 characters: S6-TooShort.
    store.reasonFieldLostFocus()
    #expect(store.isTooShort)
    #expect(store.variantID(at: harness.model.now) == "S6-TooShort")
    #expect(!store.canSubmit(at: harness.model.now))
    await store.submit()
    #expect(store.phase == .waiting)
    #expect(store.tooShortText == "A few more words: at least 15 characters (13 so far).")
    #expect(await harness.screenTime.openedSessions.isEmpty)
    #expect(harness.model.runtime(for: .gaming).usage.commitOpens == 0)
    #expect(harness.model.commitReasons.isEmpty)
    await #expect(throws: OpenSessionError.reasonTooShort) {
      try await harness.model.openCommitSession(
        route: ShieldHandoff(slot: .gaming, at: harness.model.now), reason: "too short")
    }
  }

  @Test("S6-TooShort never shows while typing: not on the first keystroke, and it hides on refocus")
  func tooShortWaitsForTheUser() async {
    let harness = await Harness.protected()
    let store = Self.started(harness)
    harness.clock.advance(by: Self.firstWait)
    store.reasonFieldFocused()
    store.reason = "b"
    #expect(!store.isTooShort)
    store.reason = "bored"
    #expect(!store.isTooShort)
    store.reasonFieldLostFocus()
    #expect(store.variantID(at: harness.model.now) == "S6-TooShort")
    #expect(store.tooShortText == "A few more words: at least 15 characters (5 so far).")
    // Back in the field to add words: the error goes until focus leaves again.
    store.reasonFieldFocused()
    #expect(!store.isTooShort)
    // Leaving an empty field shows nothing.
    store.reason = ""
    store.reasonFieldLostFocus()
    #expect(!store.isTooShort)
  }

  @Test("VoiceOver: whole minutes left while waiting, and one line when the wait is over")
  func waitAnnouncements() async {
    let harness = await Harness.protected()
    let store = Self.started(harness)
    #expect(store.wholeMinutesLeft(at: harness.model.now) == 1)
    #expect(
      store.minutesLeftAnnouncement(minutes: 2) == "\(Fmt.duration(seconds: 120)) left")
    harness.clock.advance(by: Self.firstWait)
    #expect(store.wholeMinutesLeft(at: harness.model.now) == 0)
    #expect(store.waitOverAnnouncement == "The wait is over. Write your reason.")
  }

  // MARK: Issue 11 §3: the reason is typed during the wait

  @Test("Typing during the wait: open stays off until the wait is over AND the reason is long")
  func openNeedsBothConditions() async {
    let harness = await Harness.protected()
    let store = Self.started(harness)
    // Wait running, nothing typed.
    #expect(store.variantID(at: harness.model.now) == "S6-Cooling")
    #expect(!store.canSubmit(at: harness.model.now))
    // Wait running, reason long enough: still off, with the hint.
    store.reason = Self.reason
    #expect(store.isReasonLongEnough)
    #expect(store.variantID(at: harness.model.now) == "S6-Cooling-Ready")
    #expect(!store.canSubmit(at: harness.model.now))
    #expect(store.openHint(at: harness.model.now) == "The button works when the wait is over.")
    harness.clock.advance(by: Self.firstWait - 1)
    #expect(!store.canSubmit(at: harness.model.now))
    // Wait over, reason too short: still off.
    harness.clock.advance(by: 1)
    store.reason = "bored"
    #expect(store.isWaitOver(at: harness.model.now))
    #expect(!store.canSubmit(at: harness.model.now))
    // Both: on.
    store.reason = Self.reason
    #expect(store.canSubmit(at: harness.model.now))
    #expect(store.openHint(at: harness.model.now) == nil)
    #expect(store.variantID(at: harness.model.now) == "S6-Entry")
    #expect(store.waitOverAnnouncement == "The wait is over. You can open it now.")
    await store.submit()
    #expect(await harness.screenTime.openedSessions.count == 1)
    #expect(harness.model.commitReasonDrafts.isEmpty)
  }

  @Test("S6-TooShort also shows during the wait, once the field is left")
  func tooShortDuringTheWait() async {
    let harness = await Harness.protected()
    let store = Self.started(harness)
    store.reason = "bored"
    #expect(!store.isTooShort)
    store.reasonFieldLostFocus()
    #expect(store.variantID(at: harness.model.now) == "S6-TooShort")
    #expect(store.tooShortText == "A few more words: at least 15 characters (5 so far).")
    #expect(!store.isWaitOver(at: harness.model.now))
  }

  @Test("Background and back within 10 min: the typed reason is still there")
  func reasonSurvivesBackground() async {
    let harness = await Harness.protected()
    let store = Self.started(harness)
    store.reason = "ranked match"
    harness.clock.advance(by: 10)
    store.sceneBecameInactive()
    #expect(harness.model.snapshot.commitReasonDrafts?[.gaming]?.text == "ranked match")
    harness.clock.advance(by: TimeInterval(RuleConstants.commitCooldownResumeWindowSeconds))
    store.sceneBecameActive()
    #expect(store.reason == "ranked match")
    #expect(store.remainingSeconds(at: harness.model.now) == 20)
  }

  @Test("Leaving S6 (Back) or a relaunch within 10 min: a new S6 gets the text back")
  func reasonSurvivesANewScreenAndARelaunch() async {
    let harness = await Harness.protected()
    let store = Self.started(harness)
    store.reason = "ranked match"
    store.sceneBecameInactive()
    harness.clock.advance(by: 60)
    let again = Self.started(harness)
    #expect(again.reason == "ranked match")
    again.sceneBecameInactive()
    let relaunched = Harness(snapshot: harness.model.snapshot)
    #expect(relaunched.model.commitReasonDrafts[.gaming]?.text == "ranked match")
  }

  @Test("Away for more than 10 min: the wait restarts and the typed reason is gone")
  func reasonIsDroppedWithTheWait() async {
    let harness = await Harness.protected()
    let store = Self.started(harness)
    store.reason = Self.reason
    store.sceneBecameInactive()
    harness.clock.advance(by: TimeInterval(RuleConstants.commitCooldownResumeWindowSeconds + 1))
    #expect(harness.model.commitReasonDraft(for: .gaming) == nil)
    store.sceneBecameActive()
    #expect(store.reason.isEmpty)
    #expect(harness.model.commitReasonDrafts.isEmpty)
    #expect(harness.model.snapshot.commitReasonDrafts == nil)
  }

  @Test("The typed reason stays on the device: no outbound payload carries it")
  func draftIsNeverSent() async throws {
    let harness = await Harness.protected()
    let store = Self.started(harness)
    store.reason = "PRIVATE-DRAFT text here"
    store.sceneBecameInactive()
    await harness.model.refresh()
    for request in harness.partner.sentWeakeningRequests {
      #expect(!String(describing: request).contains("PRIVATE-DRAFT"))
    }
    #expect(!String(describing: harness.partner).contains("PRIVATE-DRAFT"))
  }

  @Test("Submitting before the wait is over opens nothing")
  func submitBeforeTheWait() async {
    let harness = await Harness.protected()
    let store = Self.started(harness)
    store.reason = Self.reason
    await store.submit()
    #expect(await harness.screenTime.openedSessions.isEmpty)
    await #expect(throws: OpenSessionError.waitNotOver(remainingSeconds: 30)) {
      try await harness.model.openCommitSession(
        route: ShieldHandoff(slot: .gaming, at: harness.model.now), reason: Self.reason)
    }
  }

  @Test(
    "Submit opens for 10 min with the target token, counts the open and keeps the reason on the device"
  )
  func submitOpensForTenMinutes() async {
    let harness = await Harness.protected()
    let store = Self.started(harness)
    harness.clock.advance(by: Self.firstWait)
    store.reason = "  \(Self.reason)  "
    #expect(store.openButtonTitle == "Open for 10 min")
    await store.submit()
    let until = harness.model.now + TimeInterval(RuleConstants.commitSessionMaxMinutes * 60)
    #expect(store.phase == .done(OpenedSession(slot: .gaming, kind: .commit, until: until)))
    #expect(store.variantID(at: harness.model.now) == "S6-Done")
    let opened = await harness.screenTime.openedSessions
    #expect(opened.count == 1)
    #expect(opened.first?.until == until)
    #expect(opened.first?.kind == .commit)
    #expect(opened.first?.target == Self.token)
    let runtime = harness.model.runtime(for: .gaming)
    #expect(runtime.usage.commitOpens == 1)
    #expect(runtime.cooldown == nil)
    #expect(runtime.sessionUntil == until)
    #expect(harness.model.commitReasons.map(\.text) == [Self.reason])
    #expect(harness.model.commitReasons.first?.isExtension == false)
    #expect(store.reason.isEmpty)
    let time = Fmt.time(until, harness.model.calendar)
    #expect(store.doneText == "Open Gaming from your Home Screen. It stays open until \(time).")
    // The next wait of the day is one step longer (LV-4).
    let next = GetHelpStore(
      app: harness.model,
      context: HelpContext(origin: .shield(ShieldHandoff(slot: .gaming, at: until + 1))))
    harness.clock.now = until + 1
    // … and the 10 minutes came out of today's allowance (SC-3; Mac walk W-03: Home stayed at "30 of 30 min left").
    let left = RuleConstants.allowanceDefaultMinutes - RuleConstants.commitSessionMaxMinutes
    #expect(next.topCard == .commit(waitSeconds: 60, allowanceRemainingMinutes: left))
    #expect(
      harness.model.runtime(for: .gaming).usage.allowanceUsedMinutes
        == RuleConstants.commitSessionMaxMinutes)
  }

  @Test("Allowance used: the open is the 5-min extension (S6-AllowanceUsed)")
  func allowanceUsedGivesFiveMinutes() async {
    let harness = await Harness.protected()
    guard var gaming = harness.module(.gaming) else {
      Issue.record("Gaming is missing")
      return
    }
    gaming.commit.allowanceMinutes = 0
    harness.model.setUpModules([gaming])
    let store = Self.started(harness)
    #expect(store.isAllowanceUsed)
    #expect(store.openButtonTitle == "Open for 5 min")
    harness.clock.advance(by: Self.firstWait)
    store.reason = Self.reason
    await store.submit()
    let until = harness.model.now + TimeInterval(RuleConstants.commitExtensionMinutes * 60)
    #expect(
      store.phase
        == .done(OpenedSession(slot: .gaming, kind: .commit, until: until, isExtension: true)))
    #expect(store.variantID(at: harness.model.now) == "S6-AllowanceUsed")
    #expect(await harness.screenTime.openedSessions.first?.until == until)
    #expect(harness.model.runtime(for: .gaming).usage.commitExtensions == 1)
    #expect(store.doneNote == "Today's minutes were used, so today is not a clean day.")
    #expect(harness.model.commitReasons.first?.isExtension == true)
  }

  @Test("Going to the background pauses the count")
  func backgroundPauses() async {
    let harness = await Harness.protected()
    let store = Self.started(harness)
    harness.clock.advance(by: 10)
    store.sceneBecameInactive()
    harness.clock.advance(by: 4 * 60)
    #expect(store.remainingSeconds(at: harness.model.now) == 20)
    #expect(harness.model.snapshot.runtimes[.gaming]?.cooldown?.isRunning == false)
  }

  @Test("Back within 10 min: the wait continues")
  func backWithinTenMinutesContinues() async {
    let harness = await Harness.protected()
    let store = Self.started(harness)
    harness.clock.advance(by: 10)
    store.sceneBecameInactive()
    harness.clock.advance(by: TimeInterval(RuleConstants.commitCooldownResumeWindowSeconds))
    store.sceneBecameActive()
    #expect(store.remainingSeconds(at: harness.model.now) == 20)
    harness.clock.advance(by: 20)
    #expect(store.isWaitOver(at: harness.model.now))
  }

  @Test("Back after more than 10 min: the same step starts again")
  func backAfterTenMinutesRestarts() async {
    let harness = await Harness.protected()
    let store = Self.started(harness)
    harness.clock.advance(by: 10)
    store.sceneBecameInactive()
    harness.clock.advance(by: TimeInterval(RuleConstants.commitCooldownResumeWindowSeconds + 1))
    store.sceneBecameActive()
    #expect(
      store.remainingSeconds(at: harness.model.now) == RuleConstants.commitCooldownBaseSeconds)
    #expect(harness.model.runtime(for: .gaming).cooldown?.step == 0)
  }

  @Test("Start the wait on X1, close Get help, leave for the game: the wait does not count (LV-4)")
  func leavingFromX1DoesNotCount() async {
    let harness = await Harness.protected()
    let help = GetHelpStore(
      app: harness.model,
      context: HelpContext(origin: .shield(ShieldHandoff(slot: .gaming, at: harness.model.now))))
    harness.model.helpPresentation = help.context
    help.startCommitWait()
    harness.clock.advance(by: 10)
    // The X1 close button (S6 was never shown, so its own scene handler never ran).
    help.close()
    #expect(harness.model.runtime(for: .gaming).cooldown?.isRunning == false)
    harness.model.noteBackgrounded()
    // Back after 5 min, well past the 30 s step: the wait is not over.
    harness.clock.advance(by: 5 * 60)
    await harness.model.refresh()
    let reopened = GetHelpStore(
      app: harness.model,
      context: HelpContext(origin: .shield(ShieldHandoff(slot: .gaming, at: harness.model.now))))
    #expect(
      reopened.topCard
        == .commit(
          waitSeconds: RuleConstants.commitCooldownBaseSeconds - 10,
          allowanceRemainingMinutes: RuleConstants.allowanceDefaultMinutes))
    reopened.startCommitWait()
    let store = CommitReasonStore(
      app: harness.model, handoff: ShieldHandoff(slot: .gaming, at: harness.model.now))
    store.appear()
    #expect(store.remainingSeconds(at: harness.model.now) == 20)
    #expect(!store.isWaitOver(at: harness.model.now))
  }

  @Test("Backgrounding pauses every running wait, even with S6 gone; after 10 min it restarts")
  func backgroundPausesWithoutS6() async {
    let harness = await Harness.protected()
    harness.model.startCommitWait(.gaming)
    harness.clock.advance(by: 10)
    harness.model.noteBackgrounded()
    #expect(harness.model.snapshot.runtimes[.gaming]?.cooldown?.isRunning == false)
    harness.clock.advance(by: TimeInterval(RuleConstants.commitCooldownResumeWindowSeconds + 1))
    await harness.model.refresh()
    harness.model.resumeCommitWait(.gaming)
    let store = CommitReasonStore(
      app: harness.model, handoff: ShieldHandoff(slot: .gaming, at: harness.model.now))
    #expect(
      store.remainingSeconds(at: harness.model.now) == RuleConstants.commitCooldownBaseSeconds)
  }

  @Test("S6 leaving the screen (Back, or a newer hand-off) pauses the wait")
  func disappearingPauses() async {
    let harness = await Harness.protected()
    let store = Self.started(harness)
    harness.clock.advance(by: 10)
    store.sceneBecameInactive()  // `.onDisappear`
    harness.clock.advance(by: 60)
    #expect(store.remainingSeconds(at: harness.model.now) == 20)
  }
}
