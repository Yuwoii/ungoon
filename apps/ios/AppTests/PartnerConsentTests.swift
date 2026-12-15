import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// PA-8: my partner sees module kinds only after an explicit yes. The app side: when `partner_view` is written, what
/// may be uploaded before and after, the P10 sheets and the T7 switch.
@MainActor
@Suite("Consent to show module kinds (PA-8, P10, T7)")
struct PartnerConsentTests {
  /// Signed in, one Gambling module, no partner.
  private func solo(_ slots: [ModuleSlot] = [.gambling]) async -> Harness {
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = true
    snapshot.modules = slots.map {
      var module = Module.withDefaults($0)
      module.isEnabled = true
      return module
    }
    let harness = Harness(snapshot: snapshot)
    harness.partner.account = PreviewData.alex
    await harness.model.refresh()
    return harness
  }

  private func pair(_ harness: Harness) async {
    harness.partner.partnerState = .paired(
      PartnerLink(displayName: "Sam", since: harness.clock.now, isMutual: false))
    await harness.model.refresh()
  }

  /// Asked while inviting, said yes, then paired.
  private func consented(_ slots: [ModuleSlot] = [.gambling]) async -> Harness {
    let harness = await solo(slots)
    await ModuleKindsAskStore(app: harness.model, context: .invite).show()
    await pair(harness)
    return harness
  }

  private func add(_ slot: ModuleSlot, to harness: Harness) async {
    var module = Module.withDefaults(slot)
    module.isEnabled = true
    await harness.model.commit(module, targetsRemoved: 0)
  }

  private func gamblingWeakened(_ model: AppModel) throws -> TamperEventPayload {
    try .weakening(
      .moduleWeakened, change: .lowerLevel, slot: .gambling, levels: (from: .lockdown, to: .commit),
      at: model.now)
  }

  /// The promise: whatever was sent while the server showed kinds is covered by the yes.
  private func expectNoLeak(_ harness: Harness, agreed: Set<ModuleKind>) {
    for sent in harness.partner.kindsSent where sent.view == .perModule {
      #expect(sent.kinds.isSubset(of: agreed), "sent \(sent.kinds) while the partner could read kinds")
    }
  }

  // MARK: Inviting

  @Test("yes while inviting: stored before the invite, bound to the pairing, kinds are shown")
  func yesWhileInviting() async {
    let harness = await solo()
    let hub = PartnerHubStore(app: harness.model)
    hub.invite()
    #expect(hub.sheet == .askKinds)
    let ask = ModuleKindsAskStore(app: harness.model, context: .invite)
    #expect(ask.rows == [.module(.gambling, .lockdown)])
    #expect(ask.partnerName == nil)
    await ask.show()
    #expect(ask.isAnswered)
    #expect(harness.partner.partnerView == .perModule)
    #expect(harness.partner.partnerState == .none, "the answer comes first, the invite after it")
    await hub.kindsAnswered()
    #expect(hub.sheet == .invite)
    await pair(harness)
    #expect(harness.model.showsKindsToPartner)
    #expect(harness.model.partnerConsent.pairedSince != nil)
    #expect(harness.partner.publishedModuleStates.last?.map(\.module.kind) == [.gambling])
    #expect(harness.model.partnerConsentPrompt == nil, "answered: not asked again")
    expectNoLeak(harness, agreed: [.gambling])
  }

  @Test("no while inviting: pairing goes on, the partner sees the overall state")
  func noWhileInviting() async {
    let harness = await solo()
    let ask = ModuleKindsAskStore(app: harness.model, context: .invite)
    await ask.dontShow()
    #expect(ask.isAnswered)
    await pair(harness)
    #expect(harness.partner.partnerView == .overall)
    #expect(!harness.model.showsKindsToPartner)
    #expect(!harness.partner.publishedModuleStates.isEmpty, "the states still go to my own rows")
    #expect(harness.partner.partnerViewWrites.allSatisfy { $0 == .overall })
    #expect(harness.model.partnerConsentPrompt == nil)
    expectNoLeak(harness, agreed: [])
  }

  @Test("inviting offline: the sheet stays with the error, nothing is kept, no invite")
  func invitingOffline() async {
    let harness = await solo()
    let hub = PartnerHubStore(app: harness.model)
    hub.invite()
    harness.partner.isOffline = true
    let ask = ModuleKindsAskStore(app: harness.model, context: .invite)
    await ask.show()
    #expect(!ask.isAnswered)
    #expect(ask.errorText == "Couldn't save it. Try again.")
    #expect(harness.model.partnerConsent.answer == nil)
    #expect(hub.sheet == .askKinds)
    harness.partner.isOffline = false
    await ask.show()
    #expect(ask.isAnswered)
    #expect(ask.errorText == nil)
    #expect(harness.partner.partnerView == .perModule)
  }

  @Test("swiped away while inviting: no answer, no invite, the next tap asks again")
  func swipedAwayWhileInviting() async {
    let harness = await solo()
    let hub = PartnerHubStore(app: harness.model)
    hub.invite()
    hub.sheet = nil
    hub.sheetDismissed()
    #expect(harness.model.partnerConsent == PartnerKindConsent())
    #expect(harness.model.myPartner == .none)
    hub.invite()
    #expect(hub.sheet == .askKinds)
  }

  @Test("partner-back: asked with the name first, then the request goes out on either answer")
  func askBack() async throws {
    let harness = await solo()
    harness.partner.friendList = [PreviewData.friendJo]
    await harness.model.refresh()
    let hub = PartnerHubStore(app: harness.model)
    let jo = try #require(hub.partnerBackFriends.first)
    hub.askBackTapped(jo)
    #expect(hub.sheet == .askKindsBack)
    #expect(harness.model.outgoingPartnerBack == nil)
    let ask = ModuleKindsAskStore(app: harness.model, context: .askBack(name: jo.displayName))
    #expect(ask.title == "Show your module kinds to Jo?")
    await ask.dontShow()
    await hub.kindsAnswered()
    #expect(hub.sheet == nil)
    #expect(harness.model.outgoingPartnerBack?.displayName == "Jo")
    #expect(harness.partner.partnerView == .overall)
  }

  // MARK: Paired before the update

  @Test("existing pair: overall is written before any upload, and P10-Ask comes once")
  func existingPair() async {
    let harness = await Harness.protected(paired: true)
    #expect(harness.partner.partnerViewWrites.first == .overall)
    #expect(harness.partner.kindsSent.allSatisfy { $0.view == .overall })
    #expect(!harness.partner.kindsSent.isEmpty)
    #expect(harness.model.partnerConsentPrompt == .existingPair)
    // It appears, then it is swiped away.
    let ask = ModuleKindsAskStore(app: harness.model, context: .afterUpdate)
    #expect(ask.updateLine != nil)
    #expect(ask.pastLine != nil)
    ask.appeared()
    harness.model.partnerConsentPrompt = nil
    await harness.model.refresh()
    #expect(harness.model.partnerConsentPrompt == nil)
    #expect(harness.partner.partnerView == .overall)
    #expect(!harness.model.showsKindsToPartner)
  }

  @Test("a server still at per_module (reinstall, new phone) is closed before anything is uploaded")
  func noRecordClosesTheServer() async throws {
    let harness = await solo()
    try await harness.partner.setPartnerView(.perModule)
    await pair(harness)
    #expect(harness.partner.partnerView == .overall)
    expectNoLeak(harness, agreed: [])
  }

  @Test("existing pair says yes: stored, kinds are shown")
  func existingPairAgrees() async {
    let harness = await Harness.protected(paired: true)
    await ModuleKindsAskStore(app: harness.model, context: .afterUpdate).show()
    await harness.model.partnerConsentSave?.value
    #expect(harness.partner.partnerView == .perModule)
    #expect(harness.model.showsKindsToPartner)
  }

  // MARK: A new kind

  @Test("new kind: overall first, then the upload, then the question; Show opens the view again")
  func newKindShown() async {
    let harness = await consented()
    let model = harness.model
    await add(.gaming, to: harness)
    #expect(harness.partner.partnerView == .overall)
    #expect(harness.partner.kindsSent.last == .init(kinds: [.gambling, .gaming], view: .overall))
    #expect(!model.showsKindsToPartner)
    model.offerPartnerConsent()
    #expect(model.partnerConsentPrompt == .newKinds([.gaming]))
    let sheet = NewModuleKindStore(app: model, kinds: [.gaming])
    #expect(sheet.title == "Show “Gaming” to Sam too?")
    sheet.show()
    await model.partnerConsentSave?.value
    #expect(harness.partner.partnerView == .perModule)
    #expect(model.showsKindsToPartner)
    expectNoLeak(harness, agreed: [.gambling, .gaming])
  }

  @Test("new kind refused: no kind of any module is shown")
  func newKindRefused() async {
    let harness = await consented()
    await add(.gaming, to: harness)
    NewModuleKindStore(app: harness.model, kinds: [.gaming]).stop()
    await harness.model.partnerConsentSave?.value
    #expect(harness.partner.partnerView == .overall)
    #expect(harness.model.partnerConsent.answer == .no)
    harness.model.offerPartnerConsent()
    #expect(harness.model.partnerConsentPrompt == nil)
  }

  @Test("new kind unanswered: the sheet waits for the add-module sheet and comes back at the next app open")
  func newKindUnanswered() async {
    let harness = await consented()
    let model = harness.model
    model.isAddModuleFlowOpen = true
    await add(.porn, to: harness)
    model.offerPartnerConsent()
    #expect(model.partnerConsentPrompt == nil)
    model.isAddModuleFlowOpen = false
    model.offerPartnerConsent()
    #expect(model.partnerConsentPrompt == .newKinds([.porn]))
    // The app is closed without an answer and opened again.
    let next = Harness(snapshot: model.snapshot)
    next.partner.account = PreviewData.alex
    next.partner.partnerState = harness.partner.partnerState
    await next.model.refresh()
    #expect(next.model.partnerConsentPrompt == .newKinds([.porn]))
    #expect(next.partner.partnerView == .overall)
    expectNoLeak(next, agreed: [.gambling])
  }

  @Test("new kind while overall cannot be written: nothing of it is uploaded, the shield is on")
  func newKindNotCleared() async throws {
    let harness = await consented()
    let model = harness.model
    let before = harness.partner.kindsSent
    harness.partner.partnerViewError = .server
    await add(.gaming, to: harness)
    #expect(model.modules[.gaming]?.isEnabled == true, "consent never delays blocking")
    #expect(harness.partner.kindsSent == before)
    await #expect(throws: UnlockSendError.failed) {
      try await model.sendUnlockRequest(slot: .gaming, minutes: 15, reason: nil)
    }
    let gaming = try #require(model.modules[.gaming])
    var weaker = gaming
    weaker.level = .nudge
    await #expect(throws: PartnerError.server) {
      try await model.askPartner(current: gaming, proposed: weaker)
    }
    #expect(harness.partner.kindsSent == before)
    // Agreed kinds wait as well: a late `overall` may not undo what the server was told last.
    harness.partner.partnerViewError = nil
    await model.refresh()
    #expect(harness.partner.partnerView == .overall)
    #expect(harness.partner.kindsSent.last?.kinds == [.gambling, .gaming])
    expectNoLeak(harness, agreed: [.gambling])
  }

  @Test("another Custom module is the same kind: not asked again")
  func secondCustom() async {
    let harness = await consented([.custom1])
    await add(.custom2, to: harness)
    harness.model.offerPartnerConsent()
    #expect(harness.model.partnerConsentPrompt == nil)
    #expect(harness.partner.partnerView == .perModule)
  }

  // MARK: Withdrawing (T7)

  @Test("T7 off: overall at once, no confirmation; on asks P10-Ask again")
  func withdraw() async {
    let harness = await consented()
    let toggle = ModuleKindsSwitchStore(app: harness.model)
    #expect(toggle.isVisible)
    #expect(toggle.isOn)
    toggle.isOn = false
    #expect(!toggle.isOn)
    await harness.model.partnerConsentSave?.value
    #expect(harness.partner.partnerView == .overall)
    #expect(toggle.unsavedText == nil)
    toggle.isOn = true
    #expect(toggle.isAsking)
    #expect(!toggle.isOn, "on only once the yes is stored")
    #expect(harness.partner.partnerView == .overall)
    await ModuleKindsAskStore(app: harness.model, context: .settings).show()
    await harness.model.partnerConsentSave?.value
    #expect(toggle.isOn)
  }

  @Test("T7 off while offline: not saved yet, nothing is uploaded, stored at the next refresh")
  func withdrawOffline() async {
    let harness = await consented()
    let toggle = ModuleKindsSwitchStore(app: harness.model)
    harness.partner.partnerViewError = .offline
    toggle.isOn = false
    await harness.model.partnerConsentSave?.value
    #expect(!toggle.isOn)
    #expect(toggle.unsavedText != nil)
    let sent = harness.partner.kindsSent
    var changed = harness.model.modules[.gambling]!
    changed.isEnabled = false
    await harness.model.commit(changed, targetsRemoved: 0)
    #expect(harness.partner.kindsSent == sent, "the server may still show kinds")
    harness.partner.partnerViewError = nil
    await harness.model.refresh()
    #expect(harness.partner.partnerView == .overall)
    #expect(toggle.unsavedText == nil)
    #expect(harness.partner.kindsSent.last?.view == .overall)
  }

  @Test("a yes while offline shows nothing until it is stored")
  func yesOfflineWhilePaired() async {
    let harness = await Harness.protected(paired: true)
    harness.partner.partnerViewError = .offline
    await ModuleKindsAskStore(app: harness.model, context: .settings).show()
    await harness.model.partnerConsentSave?.value
    let toggle = ModuleKindsSwitchStore(app: harness.model)
    #expect(!toggle.isOn)
    #expect(harness.partner.partnerView == .overall)
    harness.partner.partnerViewError = nil
    await harness.model.refresh()
    #expect(toggle.isOn)
    #expect(harness.partner.partnerView == .perModule)
  }

  @Test("a withdrawal survives a restart before it was stored")
  func withdrawalSurvivesRestart() async {
    let harness = await consented()
    harness.partner.partnerViewError = .offline
    ModuleKindsSwitchStore(app: harness.model).isOn = false
    await harness.model.partnerConsentSave?.value
    let next = Harness(snapshot: harness.model.snapshot)
    next.partner.account = PreviewData.alex
    next.partner.partnerState = harness.partner.partnerState
    try? await next.partner.setPartnerView(.perModule)  // what the server still has
    await next.model.refresh()
    #expect(next.partner.partnerView == .overall)
    expectNoLeak(next, agreed: [])
  }

  @Test("a stored yes is not written again at launch, so a withdrawal on another phone stays")
  func yesIsNotRepeated() async {
    let harness = await consented()
    let next = Harness(snapshot: harness.model.snapshot)
    next.partner.account = PreviewData.alex
    next.partner.partnerState = harness.partner.partnerState
    await next.model.refresh()
    #expect(next.partner.partnerViewWrites.isEmpty)
    #expect(next.partner.partnerView == .overall)
  }

  // MARK: Kinds of earlier requests and alerts (rule 3)

  @Test("a kind of a deleted module is named on P10-Ask, and only the named kinds are agreed to")
  func earlierKindsAreNamed() async {
    let harness = await solo()
    harness.partner.earlierKinds = [.porn]  // sent by an older build or before a reinstall
    await pair(harness)
    let model = harness.model
    #expect(model.partnerConsentPrompt == .existingPair)
    let ask = ModuleKindsAskStore(app: model, context: .afterUpdate)
    #expect(ask.rows == [.module(.gambling, .lockdown), .earlier(.porn)])
    #expect(
      ask.spokenList
        == "Sam would see: Gambling, Lockdown. Porn (earlier requests and alerts).")
    await ask.show()
    await model.partnerConsentSave?.value
    #expect(model.partnerConsent.agreedKinds == [.gambling, .porn])
    #expect(harness.partner.partnerView == .perModule)
  }

  @Test("a kind that reached the server after the sheet opened keeps the view at overall and is asked about")
  func kindTheSheetDidNotName() async {
    let harness = await Harness.protected(paired: true)
    let model = harness.model
    model.partnerConsentPrompt = nil
    let ask = ModuleKindsAskStore(app: model, context: .settings)
    let listed = Set(ask.rows.map(\.kind))
    #expect(!listed.contains(.custom))
    harness.partner.earlierKinds.insert(.custom)
    await ask.show()
    await model.partnerConsentSave?.value
    #expect(!harness.partner.partnerViewWrites.contains(.perModule))
    #expect(harness.partner.partnerView == .overall)
    #expect(model.partnerConsentPrompt == .newKinds([.custom]))
    let sheet = NewModuleKindStore(app: model, kinds: [.custom])
    #expect(sheet.message.hasPrefix("Earlier requests and alerts name this kind."))
    sheet.show()
    await model.partnerConsentSave?.value
    #expect(harness.partner.partnerView == .perModule)
  }

  @Test("no is asked about again with every kind named: the kinds sent meanwhile are on the list")
  func yesAfterNo() async {
    let harness = await consented()
    let model = harness.model
    ModuleKindsSwitchStore(app: model).isOn = false
    await model.partnerConsentSave?.value
    await add(.porn, to: harness)
    var gone = model.modules[.porn]!
    gone.isEnabled = false
    await model.commit(gone, targetsRemoved: 0)
    harness.partner.earlierKinds.insert(.gaming)
    await model.refresh()
    let ask = ModuleKindsAskStore(app: model, context: .settings)
    #expect(Set(ask.rows.map(\.kind)) == [.gambling, .porn, .gaming])
  }

  @Test("a new invite starts from its own sheet: nothing of an earlier answer is carried over")
  func inviteStartsOver() async {
    let harness = await solo()
    await ModuleKindsAskStore(app: harness.model, context: .invite).show()
    await add(.porn, to: harness)
    let ask = ModuleKindsAskStore(app: harness.model, context: .invite)
    #expect(Set(ask.rows.map(\.kind)) == [.gambling, .porn])
    await ask.show()
    #expect(harness.model.partnerConsent.agreedKinds == [.gambling, .porn])
    #expect(harness.model.partnerConsent.unagreedSentKinds.isEmpty)
  }

  // MARK: Two phones

  @Test("withdrawn on my other phone: T7 shows off here too, and the yes is not written again")
  func withdrawnElsewhere() async throws {
    let harness = await consented()
    let model = harness.model
    try await harness.partner.setPartnerView(.overall)
    let writes = harness.partner.partnerViewWrites.count
    await model.refresh()
    #expect(!ModuleKindsSwitchStore(app: model).isOn)
    #expect(model.partnerConsent.answer == .no)
    #expect(harness.partner.partnerViewWrites.count == writes)
    #expect(model.partnerConsentPrompt == nil)
  }

  @Test("opened on my other phone while this one said no: closed at the next refresh")
  func openedElsewhere() async throws {
    let harness = await consented()
    ModuleKindsSwitchStore(app: harness.model).isOn = false
    await harness.model.partnerConsentSave?.value
    try await harness.partner.setPartnerView(.perModule)
    await harness.model.refresh()
    #expect(harness.partner.partnerView == .overall)
  }

  // MARK: A withdrawal while an older write runs

  @Test("off while the yes is still on its way: overall follows, whether the yes fails or not")
  func withdrawDuringWrite() async {
    for failure in [PartnerError?.none, .offline] {
      let harness = await Harness.protected(paired: true)
      let model = harness.model
      harness.partner.holdsNextPartnerView = true
      await ModuleKindsAskStore(app: model, context: .settings).show()
      let yes = model.partnerConsentSave
      await harness.partner.waitUntilPartnerViewHeld()
      ModuleKindsSwitchStore(app: model).isOn = false
      let no = model.partnerConsentSave
      harness.partner.releasePartnerView(failingWith: failure)
      await yes?.value
      await no?.value
      #expect(harness.partner.partnerView == .overall, "yes failed: \(String(describing: failure))")
      #expect(harness.partner.partnerViewWrites.suffix(2) == [.perModule, .overall])
      #expect(ModuleKindsSwitchStore(app: model).unsavedText == nil)
    }
  }

  @Test("an unsaved no is tried again by itself")
  func refusalIsRetried() async {
    let harness = await consented()
    harness.model.partnerViewRetryDelays = [.milliseconds(200)]
    harness.partner.partnerViewError = .server
    ModuleKindsSwitchStore(app: harness.model).isOn = false
    let save = harness.model.partnerConsentSave
    while !harness.model.isKindRefusalUnsaved || harness.model.partnerViewWrite != nil {
      await Task.yield()
    }
    harness.partner.partnerViewError = nil
    await save?.value
    #expect(harness.partner.partnerView == .overall)
    #expect(!harness.model.isKindRefusalUnsaved)
  }

  // MARK: Alerts

  @Test("a weakening alert the server cannot hide yet is kept, over a restart too, and sent once it can")
  func heldAlert() async throws {
    let harness = await consented()
    let model = harness.model
    harness.partner.partnerViewError = .server
    ModuleKindsSwitchStore(app: model).isOn = false
    await model.partnerConsentSave?.value
    let event = try gamblingWeakened(model)
    let sent = harness.partner.sentTamperEvents.count
    await model.report(event)
    #expect(harness.partner.sentTamperEvents.count == sent)
    #expect(model.heldTamperEvents == [event])
    await model.report(.authRevoked(at: model.now))
    #expect(harness.partner.sentTamperEvents.last?.kind == .authRevoked, "never waits")

    let next = Harness(snapshot: model.snapshot)
    next.partner.account = PreviewData.alex
    next.partner.partnerState = harness.partner.partnerState
    await next.model.refresh()
    #expect(next.partner.sentTamperEvents == [event])
    #expect(next.model.heldTamperEvents.isEmpty)
    #expect(next.partner.kindsSent.allSatisfy { $0.view == .overall })
  }

  @Test("held alerts end with the pairing")
  func heldAlertsEndWithThePairing() async throws {
    let harness = await consented()
    harness.partner.partnerViewError = .server
    ModuleKindsSwitchStore(app: harness.model).isOn = false
    await harness.model.partnerConsentSave?.value
    await harness.model.report(try gamblingWeakened(harness.model))
    #expect(harness.model.heldTamperEvents.count == 1)
    try await harness.model.unpair()
    #expect(harness.model.heldTamperEvents.isEmpty)
  }

  @Test("the Safari list: not told while my partner might read it without consent, then by the heartbeat")
  func safariStateWaits() async {
    let fixture = await SafariFixture.launched(
      modules: [SafariFixture.module(.porn, own: ["secret-site.example"])],
      safari: FakeSafariBlockerAdapter(state: .on))
    fixture.model.partnerViewRetryDelays = []
    await ModuleKindsAskStore(app: fixture.model, context: .settings).show()
    await fixture.model.partnerConsentSave?.value
    #expect(fixture.partner.partnerView == .perModule)
    fixture.partner.partnerViewError = .server
    ModuleKindsSwitchStore(app: fixture.model).isOn = false
    await fixture.model.partnerConsentSave?.value
    await fixture.safari.setSwitch(on: false)
    let heartbeats = fixture.partner.sentHeartbeats.count
    await fixture.model.refresh()
    #expect(fixture.webBlockerOffReports.isEmpty)
    #expect(fixture.partner.sentHeartbeats.count > heartbeats, "the heartbeat itself never waits")
    #expect(fixture.lastHeartbeatState == nil)
    fixture.partner.partnerViewError = nil
    await fixture.model.refresh()
    #expect(fixture.partner.partnerView == .overall)
    #expect(fixture.lastHeartbeatState == .off)
  }

  @Test("the heartbeat file says when the answer is not saved, and nothing about kinds")
  func heartbeatFile() async {
    let harness = await consented()
    #expect(harness.model.heartbeatContext.isPartnerViewUnsaved == nil)
    harness.partner.partnerViewError = .offline
    ModuleKindsSwitchStore(app: harness.model).isOn = false
    await harness.model.partnerConsentSave?.value
    #expect(harness.model.heartbeatContext.isPartnerViewUnsaved == true)
  }

  // MARK: Over the whole app

  @Test("Get help while P10 is on screen: the question goes first, help comes, the question returns")
  func helpComesFirst() async {
    let harness = await consented()
    let model = harness.model
    await add(.gaming, to: harness)
    model.offerPartnerConsent()
    model.partnerConsentPromptAppeared()
    model.openHelp(.home)
    #expect(model.partnerConsentPrompt == nil)
    #expect(model.helpPresentation == nil, "UIKit would drop a cover over the closing sheet")
    model.partnerConsentPromptDismissed()
    #expect(model.helpPresentation != nil)
    #expect(model.partnerConsentPrompt == nil)
    model.closeHelp()
    model.offerPartnerConsent()  // the cover's onDismiss
    #expect(model.partnerConsentPrompt == .newKinds([.gaming]))
  }

  @Test("Get help first: P10 waits until the cover has closed")
  func questionWaitsForHelp() async {
    let harness = await consented()
    let model = harness.model
    await add(.gaming, to: harness)
    model.openHelp(.home)
    #expect(model.helpPresentation != nil)
    model.offerPartnerConsent()
    #expect(model.partnerConsentPrompt == nil)
    model.closeHelp()
    model.offerPartnerConsent()
    #expect(model.partnerConsentPrompt == .newKinds([.gaming]))
  }

  @Test("protection off while P10-Ask is on screen: T6 comes, and the interrupted question is asked again")
  func takeoverComesFirst() async {
    let harness = await Harness.protected(paired: true)
    let model = harness.model
    #expect(model.partnerConsentPrompt == .existingPair)
    model.partnerConsentPromptAppeared()
    ModuleKindsAskStore(app: model, context: .afterUpdate).appeared()
    model.presentTakeover()
    #expect(!model.isTakeoverPresented)
    model.partnerConsentPromptDismissed()
    #expect(model.isTakeoverPresented)
    #expect(model.partnerConsentPrompt == nil)
    model.isTakeoverPresented = false
    model.offerPartnerConsent()
    #expect(model.partnerConsentPrompt == .existingPair)
  }

  @Test("P10 waits while any other sheet is up; a prompt that never reached the screen is offered again")
  func waitsForOtherSheets() async throws {
    let harness = await consented()
    let model = harness.model
    await add(.gaming, to: harness)
    let (outer, inner) = (UUID(), UUID())
    model.sheetOpened(outer)
    model.sheetOpened(inner)
    model.offerPartnerConsent()
    #expect(model.partnerConsentPrompt == nil)
    model.sheetClosed(inner)
    model.offerPartnerConsent()
    #expect(model.partnerConsentPrompt == nil)
    model.sheetClosed(outer)
    model.offerPartnerConsent()
    #expect(model.partnerConsentPrompt == .newKinds([.gaming]))
    // Never appeared, and another sheet is up now: not left hanging.
    model.sheetOpened(outer)
    await model.refresh()
    #expect(model.partnerConsentPrompt == nil)
  }

  // MARK: The pairing ends

  @Test("unpairing, the partner leaving, or signing out ends the consent; the next partner is asked about")
  func consentEndsWithThePairing() async throws {
    let mine = await consented()
    try await mine.model.unpair()
    #expect(mine.model.partnerConsent == PartnerKindConsent())

    let theirs = await consented()
    theirs.partner.simulatePartnerUnpaired()
    await theirs.model.refresh()
    #expect(theirs.model.partnerConsent == PartnerKindConsent())
    #expect(theirs.partner.partnerView == .overall)

    let out = await consented()
    await out.model.signOutAndForget()
    #expect(out.model.partnerConsent == PartnerKindConsent())

    let swapped = await consented()
    swapped.clock.now += 3600
    swapped.partner.partnerState = .paired(
      PartnerLink(displayName: "Kim", since: swapped.clock.now, isMutual: false))
    await swapped.model.refresh()
    #expect(swapped.model.partnerConsent.answer == nil)
    #expect(swapped.partner.partnerView == .overall)
    #expect(swapped.model.partnerConsentPrompt == .existingPair)
  }

  // MARK: What my own screens say (rule 11)

  @Test("S8, P1 and the Custom hint name a kind only with consent")
  func ownScreens() async {
    let harness = await solo([.custom1])
    await ModuleKindsAskStore(app: harness.model, context: .invite).dontShow()
    await pair(harness)
    let request = UnlockRequestStore(app: harness.model, slot: .custom1)
    let hub = PartnerHubStore(app: harness.model)
    let flow = HomeStore(app: harness.model).flow
    #expect(request.previewText == "Sam sees: “Alex asks to unlock a module for 15 min”.")
    #expect(hub.partnerSeesLine == "Sees: only an overall state")
    #expect(!flow.customNameNote.contains("Your partner sees"))
    await ModuleKindsAskStore(app: harness.model, context: .settings).show()
    await harness.model.partnerConsentSave?.value
    #expect(request.previewText.contains("Custom 1"))
    #expect(hub.partnerSeesLine == "Sees: levels, streaks, states")
    #expect(flow.customNameNote.contains("Custom 2"))
  }

  @Test("P10-Ask: every module is listed, on or off; no module has its own line; one VoiceOver phrase")
  func askWords() async {
    let empty = await solo([])
    let none = ModuleKindsAskStore(app: empty.model, context: .invite)
    #expect(none.rows.isEmpty)
    #expect(none.title == "Show your module kinds to your partner?")
    #expect(none.pastLine == nil)
    let harness = await solo([.gambling, .porn])
    let ask = ModuleKindsAskStore(app: harness.model, context: .askBack(name: "Sam"))
    #expect(ask.spokenList == "Sam would see: Gambling, Lockdown. Porn, Lockdown.")
  }

  // MARK: The partner's side

  @Test("P5, P6, P7, P9: a friend without consent is never left out, and only a module is named")
  func partnerSide() {
    let model = PreviewData.model(.partnerFor)
    let now = model.now
    func request(_ kind: PartnerRequestDetail) -> PartnerRequest {
      PartnerRequest(
        id: UUID(), requesterName: "Jo", slot: nil, kind: kind, sentAt: now,
        expiresAt: now.addingTimeInterval(1800))
    }
    let unlock = request(.unlock(minutes: 15, reason: .work))
    let weakening = request(.weakening(change: nil, from: nil, to: nil))
    #expect(PartnerRequestText.line(unlock) == "Request: a module, 15 min")
    #expect(PartnerRequestText.line(weakening) == "Request: make a module less strict")
    let p6 = RequestDecisionStore(app: model, request: unlock)
    #expect(p6.undisclosedSentence == "Jo asks to unlock a module for 15 min · Work")
    #expect(
      p6.undisclosedNote == "Jo doesn't share which module. Message them if you're unsure.")
    #expect(
      RequestDecisionStore(app: model, request: weakening).undisclosedSentence
        == "Jo asks to make a module less strict.")
    #expect(
      RequestDecisionStore(app: model, request: PreviewData.weakeningRequest).undisclosedSentence
        == nil)
    let p9 = RequestsStore(app: model)
    #expect(p9.title(unlock) == "Jo · a module · 15 min")
    #expect(p9.title(weakening) == "Jo · a module")
    let p7 = AlertsStore(app: model, friend: PreviewData.friendJo)
    func sentence(_ kind: PartnerAlertKind) -> String {
      p7.sentence(PartnerAlert(id: UUID(), friendName: "Jo", kind: kind, at: now))
    }
    #expect(sentence(.weakenedUndisclosed) == "Jo made a module less strict.")
    #expect(
      sentence(.weakeningStartedUndisclosed(appliesAt: now)).hasPrefix(
        "Jo started a 24 h change to a module. Applies "))
  }

  // MARK: O7-Squad

  @Test("O7-Squad: offered once after create, when the sheet has closed; a partner pre-prompt does not use it up")
  func squadPrePrompt() async {
    let harness = Harness(notifications: FakeNotificationPermissionClient(current: .notDetermined))
    let model = harness.model
    harness.partner.account = PreviewData.alex
    await model.refresh()
    model.offerPrePrompt(.pairing)
    model.prePrompt = nil
    let store = SquadStore(app: model)
    store.sheet = .start
    #expect(await store.create())
    #expect(model.prePrompt == nil, "K2 is still up")
    store.sheet = nil
    store.sheetDismissed()
    #expect(model.prePrompt == .squad)
    let words = PrePromptStore(trigger: .squad, app: model)
    #expect(words.variantID == "O7-Squad")
    #expect(words.title == "Stay in touch with your squad")
    // Swiped away, left, started again: not offered a second time.
    model.prePrompt = nil
    #expect(await store.leave())
    #expect(await store.create())
    #expect(model.prePrompt == nil)
    #expect(Harness(snapshot: model.snapshot).model.shownPrePrompts.contains(.squad))
  }

  @Test("O7-Squad: never when already allowed or denied, or when it failed")
  func squadPrePromptConditions() async {
    for (permission, fails, expected) in [
      (NotificationPermission.notDetermined, false, PrePromptTrigger?.some(.squad)),
      (.notDetermined, true, nil), (.allowed, false, nil), (.denied, false, nil),
    ] {
      let harness = Harness(notifications: FakeNotificationPermissionClient(current: permission))
      harness.partner.account = PreviewData.alex
      await harness.model.refresh()
      let store = SquadStore(app: harness.model)
      if fails { harness.squad.nextError = .offline }
      #expect(await store.create() == !fails)
      #expect(harness.model.prePrompt == expected, "\(permission), fails: \(fails)")
    }
  }

  @Test("O7-Squad: after a real join, once the sheet has closed")
  func squadPrePromptAfterJoin() async {
    let harness = Harness(notifications: FakeNotificationPermissionClient(current: .notDetermined))
    harness.partner.account = PreviewData.alex
    harness.squad.knownSquadInvites["ABCD2345"] = [
      FakeSquadService.Member(
        id: UUID(), name: "Jo", role: .owner, joinedWeek: LocalDay(year: 2026, month: 11, day: 23))
    ]
    await harness.model.refresh()
    let store = SquadStore(app: harness.model)
    store.sheet = .join
    let join = SquadJoinStore(squad: store)
    join.paste(["abcd-2345"])
    await join.continueTapped()
    #expect(join.phase == .confirm(inviter: "Jo"))
    await join.join()
    #expect(harness.model.prePrompt == nil, "the join sheet is still up")
    store.sheet = nil
    store.sheetDismissed()
    #expect(harness.model.prePrompt == .squad)
  }
}
