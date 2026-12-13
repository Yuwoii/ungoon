import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// X1 · Get help's block 0: the shield cards (X1-Shield-*, Improvement Round 1 Step 1 slice C) and, since Step 3,
/// the M7 "Lower the level" card and no card from Home, Settings or a module page.
@MainActor
@Suite("X1 · Get help context card")
struct GetHelpStoreTests {
  private static func store(_ harness: Harness, _ slot: ModuleSlot?) -> GetHelpStore {
    GetHelpStore(
      app: harness.model,
      context: HelpContext(origin: .shield(ShieldHandoff(slot: slot, at: harness.model.now))))
  }

  @Test("Nudge: 'Open Social after a pause' with the opens left today, leading to S10")
  func nudgeOpensLeft() {
    let model = PreviewData.model(.protected)
    let store = PreviewData.getHelpStore(.protected, slot: .social)
    let cap = model.modules[.social]?.nudge.openCap ?? 0
    let left = cap - model.runtime(for: .social).usage.nudgeOpens
    #expect(store.variantID == "X1-Shield-Nudge")
    #expect(
      store.topCard
        == .nudge(pauseSeconds: RuleConstants.nudgePauseDefaultSeconds, opensRemaining: left))
    #expect(left == RuleConstants.nudgeOpenCapDefault - 4)
    #expect(store.cardTitle == "Open Social after a pause")
    // Under the button, with a full stop (wireframes X1-Shield-Nudge; Mac walk W-19).
    #expect(store.cardDetail == nil)
    #expect(store.cardNote == "\(left) opens left today.")
    #expect(store.cardAction == .openAfterPause)
    #expect(store.isCardActionEnabled)
    store.performCardAction()
    #expect(store.destination != nil)
    #expect(store.destination == store.handoff.map(GetHelpStore.Destination.nudgePause))
  }

  @Test("Cap reached: no open action, resets at midnight; with a partner 'Ask Sam' instead (build 6, FL row 8)")
  func capHidesOpen() {
    let store = PreviewData.getHelpStore(.protected, slot: .social, capReached: true)
    #expect(store.variantID == "X1-Shield-CapReached")
    #expect(store.cardTitle == "No opens left today.")
    #expect(store.cardDetail == "It resets at midnight.")
    #expect(store.cardAction == .askPartner)
    #expect(store.cardActionTitle == "Ask Sam to open it")
    store.openAfterPause()
    #expect(store.destination == nil)
  }

  @Test("Commit: 'Wait 30 s …', and the card starts the wait and leads to S6")
  func commitStartsTheWait() async {
    let harness = await Harness.protected()
    let store = Self.store(harness, .gaming)
    #expect(store.variantID == "X1-Shield-Commit")
    #expect(harness.model.runtime(for: .gaming).cooldown == nil)
    // Issue 11 §3: the button names the real wait.
    #expect(
      store.cardActionTitle
        == "Start \(Fmt.duration(seconds: RuleConstants.commitCooldownBaseSeconds)) wait")
    // The title says plainly what the card does; the wait sentence is the detail (App Review note).
    #expect(store.cardTitle == "Open Gaming after a wait")
    #expect(store.cardDetail?.hasPrefix("Wait ") == true)
    #expect(
      store.cardDetail?.hasSuffix(" and write a reason. Then it opens for 10 min.") == true)
    store.performCardAction()
    let run = harness.model.runtime(for: .gaming).cooldown
    #expect(run?.isRunning == true)
    #expect(run?.duration == RuleConstants.commitCooldownBaseSeconds)
    if case .commitWait(let handoff) = store.destination {
      #expect(handoff.slot == .gaming)
    } else {
      Issue.record("Commit should lead to S6")
    }
  }

  @Test("Commit after the wait: the card asks for the sentence")
  func commitWaitOver() async {
    let harness = await Harness.protected()
    let store = Self.store(harness, .gaming)
    store.startCommitWait()
    harness.clock.now += TimeInterval(RuleConstants.commitCooldownBaseSeconds)
    #expect(
      store.topCard
        == .commit(waitSeconds: 0, allowanceRemainingMinutes: RuleConstants.allowanceDefaultMinutes)
    )
    #expect(store.cardActionTitle == "Write one sentence")
    #expect(store.cardTitle == "Open Gaming after a wait")
    #expect(store.cardDetail == "The wait is over. Write one sentence, then it opens for 10 min.")
  }

  @Test("Lockdown without a partner, during a lock period: 'Locked until …', no way to open")
  func lockdownSoloShowsDate() async throws {
    let harness = await Harness.protected(paired: false)
    let store = Self.store(harness, .gambling)
    let end = try #require(harness.module(.gambling)?.lockPeriod?.end)
    #expect(store.variantID == "X1-Shield-LockActive")
    #expect(store.cardTitle == "Gambling is locked")
    #expect(
      store.cardDetail
        == "Locked until \(Fmt.dayTime(end, harness.model.calendar)). There is no way to open it.")
    #expect(store.cardAction == nil)
  }

  @Test("Lockdown without a partner or lock period: locked, no way to open")
  func lockdownSoloNoPeriod() async {
    let harness = await Harness.protected(paired: false)
    let store = Self.store(harness, .porn)
    #expect(store.variantID == "X1-Shield-Lockdown-Solo")
    #expect(store.cardTitle == "Porn is locked")
    #expect(store.cardDetail == "No partner and no lock period.")
    // "Lower the level: 24 h wait" → M2 for Porn (FL-06), never an open.
    #expect(store.cardAction == .lowerLevel)
    #expect(store.cardActionTitle == "Lower the level: 24 h wait")
    #expect(store.isCardActionEnabled)
    store.performCardAction()
    #expect(store.destination == .module(.porn))
    #expect(harness.model.runtime(for: .porn).sessionUntil == nil)
  }

  @Test("Lockdown with a partner: 'Ask Sam to open it' is live and leads to S8 (build 6)")
  func lockdownPairedAsksPartner() async {
    let harness = await Harness.protected()
    let store = Self.store(harness, .porn)
    #expect(store.variantID == "X1-Shield-Lockdown-Paired")
    #expect(store.cardAction == .askPartner)
    #expect(store.cardActionTitle == "Ask Sam to open it")
    #expect(store.partnerName == "Sam")
    #expect(store.isCardActionEnabled)
    #expect(store.cardNote == nil)
    store.performCardAction()
    #expect(store.destination == .unlockRequest(.porn))
  }

  @Test("Not shielded right now: X1-Shield-Open, no action")
  func openState() {
    let store = PreviewData.getHelpStore(.socialOff, slot: .social)
    #expect(store.variantID == "X1-Shield-Open")
    #expect(store.cardTitle == "Social isn't blocked right now.")
    #expect(store.cardDetail == "Open it from your Home Screen.")
    #expect(store.cardAction == nil)
  }

  @Test(
    "A second target of the same module during a live open is not shown as open: it can open too")
  func secondTargetDuringALiveOpen() async throws {
    let harness = await Harness.protected()
    let instagram = Data([0x01, 0x10])
    let tiktok = Data([0x02, 0x20])
    // Instagram (Social, Nudge) is opened through S10.
    let opened = try await harness.model.openNudgeSession(
      route: ShieldHandoff(slot: .social, target: instagram, at: harness.model.now))
    let opensAfterFirst = harness.model.runtime(for: .social).usage.nudgeOpens
    harness.clock.advance(by: 180)
    // Instagram's own hand-off (e.g. Get help still on screen): it is open, no button.
    let same = GetHelpStore(
      app: harness.model,
      context: HelpContext(
        origin: .shield(ShieldHandoff(slot: .social, target: instagram, at: harness.model.now))))
    #expect(same.variantID == "X1-Shield-Open")
    #expect(same.cardAction == nil)
    // TikTok, also in Social, is still blocked: its Get help offers to open it too, until the same time.
    let store = GetHelpStore(
      app: harness.model,
      context: HelpContext(
        origin: .shield(ShieldHandoff(slot: .social, target: tiktok, at: harness.model.now))))
    let time = Fmt.time(opened.until, harness.model.calendar)
    #expect(store.variantID == "X1-Shield-OpenToo")
    #expect(store.cardTitle == "Social is open until \(time)")
    #expect(
      store.cardDetail == "This one is still blocked. You can open it too, until the same time.")
    #expect(store.cardAction == .openToo)
    #expect(store.cardActionTitle == "Open it too (until \(time))")
    #expect(store.isCardActionEnabled)
    await store.openToo()
    #expect(store.openTooErrorText == nil)
    let sessions = await harness.screenTime.openedSessions
    #expect(sessions.count == 2)
    #expect(sessions.map(\.target) == [instagram, tiktok])
    #expect(
      sessions.allSatisfy { $0.until == opened.until && $0.slot == .social && $0.kind == .nudge })
    // No second open is counted and the open's end does not move.
    #expect(harness.model.runtime(for: .social).usage.nudgeOpens == opensAfterFirst)
    #expect(harness.model.runtime(for: .social).sessionUntil == opened.until)
    // Now TikTok is open too: the card says so, with no button.
    #expect(store.variantID == "X1-Shield-Open")
    #expect(store.cardDetail == "Open it from your Home Screen.")
    #expect(store.cardAction == nil)
    // After the open ends, the card is the normal Nudge card again.
    harness.clock.now = opened.until
    #expect(store.variantID == "X1-Shield-Nudge")
  }

  @Test("Opening a second target fails cleanly when the lift fails (nothing counted)")
  func secondTargetLiftFails() async throws {
    let harness = await Harness.protected()
    try await harness.model.openNudgeSession(
      route: ShieldHandoff(slot: .social, target: Data([0x01]), at: harness.model.now))
    let store = GetHelpStore(
      app: harness.model,
      context: HelpContext(
        origin: .shield(ShieldHandoff(slot: .social, target: Data([0x02]), at: harness.model.now))))
    #expect(store.variantID == "X1-Shield-OpenToo")
    await harness.screenTime.simulateRevocation()
    await store.openToo()
    #expect(store.openTooErrorText == "Couldn't open Social. Try again.")
    #expect(await harness.screenTime.openedSessions.count == 1)
  }

  @Test("No slot: X1-Shield-Generic asks to re-pick the apps")
  func generic() async {
    let harness = await Harness.protected()
    let store = Self.store(harness, nil)
    #expect(store.variantID == "X1-Shield-Generic")
    #expect(store.cardTitle == "This block needs a refresh.")
    #expect(store.cardAction == .repick)
    #expect(store.cardActionTitle == "Re-pick its apps in \(AppBrand.name)")
    #expect(store.isCardActionEnabled)
    // The button closes Get help on Home's module list (M3 re-pick from there).
    harness.model.helpPresentation = store.context
    harness.model.selectedTab = .settings
    store.performCardAction()
    #expect(harness.model.helpPresentation == nil)
    #expect(harness.model.selectedTab == .home)
  }

  @Test("Gambling blocks get the gambling helplines; other blocks only the lines for everyone")
  func helplinesFollowTheModule() async {
    let harness = await Harness.protected()
    #expect(Self.store(harness, .gambling).isGambling)
    #expect(!Self.store(harness, .porn).isGambling)
    #expect(!Self.store(harness, nil).isGambling)
  }

  @Test("The urge row starts X2 in place, keeping the shield origin; close ends the cover")
  func urgeAndClose() async {
    let harness = await Harness.protected()
    let store = Self.store(harness, .gambling)
    harness.model.helpPresentation = store.context
    store.startGuide()
    #expect(store.phase == .guide)
    #expect(store.variantID == "X2-Running")
    #expect(store.isGambling)
    store.stop()
    store.skip()
    store.stillStrong()
    #expect(store.variantID == "X1-Shield-Lockdown-Paired")
    store.close()
    #expect(harness.model.helpPresentation == nil)
  }

  // MARK: Step 3: entries other than a block screen

  @Test(
    "Home, Settings and a module page show no context card",
    arguments: [HelpOrigin.home, .settings, .module(.gambling), .module(.social)])
  func noCardOutsideShieldAndGate(origin: HelpOrigin) async {
    let harness = await Harness.protected()
    let store = GetHelpStore(app: harness.model, context: HelpContext(origin: origin))
    #expect(store.contextCard == nil)
    #expect(store.topCard == nil)
    #expect(store.cardTitle == nil)
    #expect(store.cardDetail == nil)
    #expect(store.cardAction == nil)
    #expect(store.cardActionTitle == nil)
    #expect(store.cardNote == nil)
    store.performCardAction()
    #expect(store.destination == nil)
    #expect(store.variantID == "X1-Home-Paired")
  }

  @Test("Shield cards are unchanged: Nudge pause card and Commit wait card")
  func shieldCards() async {
    let harness = await Harness.protected()
    let nudge = Self.store(harness, .social)
    #expect(nudge.contextCard.map { if case .shield = $0 { true } else { false } } == true)
    #expect(nudge.cardAction == .openAfterPause)
    #expect(nudge.cardActionTitle == "Pause, then open")
    let commit = Self.store(harness, .gaming)
    #expect(commit.cardAction == .startCommitWait)
    #expect(commit.cardTitle == "Open Gaming after a wait")
  }

  @Test("M7 during a lock period: 'Lower the level' card with the date, no button")
  func weakeningGateLocked() async throws {
    let harness = await Harness.protected(paired: false)
    let end = try #require(harness.module(.gambling)?.lockPeriod?.end)
    let store = GetHelpStore(
      app: harness.model, context: HelpContext(origin: .weakeningGate(.gambling)))
    #expect(store.contextCard == .lowerLevel(.locked(until: end)))
    #expect(store.variantID == "X1-Home-Solo")
    #expect(store.cardTitle == "Lower Gambling's level")
    #expect(
      store.cardDetail
        == "Gambling is locked until \(Fmt.dayTime(end, harness.model.calendar)). No level changes until then."
    )
    #expect(store.cardAction == nil)
    #expect(store.cardActionTitle == nil)
  }

  @Test("M7 for Lockdown without a lock period, solo: 'Wait 24 h, then it changes' → M2, no Ask")
  func weakeningGateSolo() async {
    let harness = await Harness.protected(paired: false)
    let store = GetHelpStore(
      app: harness.model, context: HelpContext(origin: .weakeningGate(.porn)))
    #expect(store.contextCard == .lowerLevel(.waitOrAsk(canAsk: false)))
    #expect(store.cardTitle == "Lower Porn's level")
    #expect(store.cardDetail == "Lowering Porn takes a 24 h wait.")
    #expect(store.cardActionTitle == "Wait 24 h, then it changes")
    #expect(store.isCardActionEnabled)
    #expect(store.gateAskTitle == nil)
    #expect(store.cardNote == nil)
    store.performCardAction()
    #expect(store.destination == .module(.porn))
  }

  @Test("M7 for Lockdown with a partner: the wait works, and 'Ask Sam' is live (build 6)")
  func weakeningGatePaired() async {
    let harness = await Harness.protected()
    let store = GetHelpStore(
      app: harness.model, context: HelpContext(origin: .weakeningGate(.porn)))
    #expect(store.contextCard == .lowerLevel(.waitOrAsk(canAsk: true)))
    #expect(store.variantID == "X1-Home-Paired")
    #expect(store.cardAction == .lowerLevel)
    #expect(store.cardTitle == "Lower Porn's level")
    #expect(store.cardActionTitle == "Wait 24 h, then it changes")
    #expect(store.isCardActionEnabled)
    // Wireframes "X1 from M7 (block 0)": "Ask Sam" (no "later build" note any more). It closes Get help and
    // M7 sends the request.
    #expect(store.gateAskTitle == "Ask Sam")
    #expect(store.cardNote == nil)
    harness.model.openHelp(.weakeningGate(.porn))
    store.askPartnerFromGate()
    #expect(harness.model.helpPresentation == nil)
    #expect(harness.model.gateAskRequest == .porn)
  }

  @Test("M7 for Nudge or Commit: the gate's own path, reached from the module page")
  func weakeningGateNudgeCommit() async {
    let harness = await Harness.protected()
    let nudge = GetHelpStore(
      app: harness.model, context: HelpContext(origin: .weakeningGate(.social)))
    #expect(nudge.contextCard == .lowerLevel(.gate(.nudge)))
    #expect(nudge.cardDetail == "Lowering Social takes a short pause first.")
    #expect(nudge.cardActionTitle == "Lower the level")
    let commit = GetHelpStore(
      app: harness.model, context: HelpContext(origin: .weakeningGate(.gaming)))
    #expect(commit.contextCard == .lowerLevel(.gate(.commit)))
    #expect(commit.cardDetail == "Lowering Gaming takes a wait and one sentence.")
    commit.performCardAction()
    #expect(commit.destination == .module(.gaming))
  }

  @Test("M7 for a module that no longer exists: no card")
  func weakeningGateMissingModule() async {
    let harness = await Harness.protected()
    let store = GetHelpStore(
      app: harness.model, context: HelpContext(origin: .weakeningGate(.custom2)))
    #expect(store.contextCard == nil)
  }
}
