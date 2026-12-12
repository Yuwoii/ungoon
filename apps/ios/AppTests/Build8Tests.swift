import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Build 8: module states for P5 (PA-4), no false "weakened" on adding apps, foreground pushes (UR-3), weakening
/// requests in the history (UR-4), Settings sign-in → P3, P3-Error, P8-Lockdown, WB-7, P9 (UR-7) and partner-back
/// (PA-7).
@MainActor
@Suite("Build 8")
struct Build8Tests {
  // MARK: Item 1 · publish module states

  @Test("Pairing publishes the module states once; an unchanged set is not sent again")
  func publishOnPairing() async {
    let harness = await Harness.protected()
    #expect(harness.partner.publishedModuleStates.count == 1)
    let sent = harness.partner.publishedModuleStates.last ?? []
    #expect(sent == ModuleStatePayload.list(from: harness.model.moduleList, now: harness.model.now))
    await harness.model.refresh()
    #expect(harness.partner.publishedModuleStates.count == 1)
  }

  @Test("Unpaired: nothing is published")
  func noPublishUnpaired() async {
    let harness = await Harness.protected(paired: false)
    #expect(harness.partner.publishedModuleStates.isEmpty)
  }

  @Test("A commit publishes the changed set; a failed publish is retried by the next heartbeat")
  func publishOnCommitAndRetry() async throws {
    let harness = await Harness.protected()
    var social = try #require(harness.module(.social))
    social.level = .commit
    harness.partner.nextError = .offline
    await harness.model.commit(social)
    #expect(harness.partner.publishedModuleStates.count == 1)
    await harness.model.refresh()
    #expect(harness.partner.publishedModuleStates.count == 2)
    let last = try #require(harness.partner.publishedModuleStates.last)
    #expect(last.contains { $0.module == WireModule(.social) && $0.level == .commit })
  }

  // MARK: Item 2 · no false "weakened"

  private func picks(_ apps: [String]) -> ShieldTargetSet {
    var selection = FakeSelection()
    selection.apps = Set(apps)
    return ShieldTargetSet(opaque: selection.opaque, counts: selection.counts)
  }

  @Test("Adding apps (nothing removed) is not reported as weakened")
  func addOnlyNoTamper() async throws {
    let harness = await Harness.protected()
    var social = try #require(harness.module(.social))
    social.targets = picks(["App A"])
    await harness.model.commit(social, targetsRemoved: 0)
    let before = harness.partner.sentTamperEvents.count
    social.targets = picks(["App A", "App B", "App C"])
    await harness.model.commit(social, targetsRemoved: 0)
    #expect(harness.partner.sentTamperEvents.count == before)
  }

  @Test("Removing picks is reported as remove_targets")
  func removalReported() async throws {
    let harness = await Harness.protected()
    var social = try #require(harness.module(.social))
    social.targets = picks(["App A", "App B"])
    await harness.model.commit(social, targetsRemoved: 0)
    social.targets = picks(["App A"])
    await harness.model.commit(social, targetsRemoved: 1)
    let event = try #require(harness.partner.sentTamperEvents.last)
    #expect(event.weakenChange == .removeTargets)
  }

  // MARK: Item 3 · foreground push

  @Test("A foreground unlock push re-reads S9 at once; S9 polls every 5 s")
  func foregroundUnlockPush() async throws {
    let harness = await Harness.protected()
    let composer = UnlockRequestStore(app: harness.model, slot: .porn)
    await composer.send()
    let request = try #require(harness.model.unlockRequests[.porn])
    harness.partner.unlocks.answer = .deny
    await harness.model.handleForegroundPush(PushPayload(type: "unlock_denied", requestID: request.id))
    #expect(harness.model.unlockRequests[.porn]?.status == .denied)
    #expect(UnlockStatusStore.pollSeconds == 5)
  }

  @Test("A foreground partner-back push refreshes P9; the tab badge counts it")
  func foregroundPartnerBackPush() async {
    let harness = await Harness.protected()
    harness.partner.simulatePartnerBackRequested(by: "Sam")
    #expect(harness.model.requestsToAnswerCount == 0)
    await harness.model.handleForegroundPush(PushPayload(type: "partner_back_requested"))
    #expect(harness.model.requestsToAnswerCount == 1)
    #expect(PushPayload(type: "partner_back_requested").destination == .requests)
  }

  // MARK: Item 4 · UR-4

  @Test("A weakening request is in the history as .weakening and never shows the 10-min gap")
  func weakeningInHistory() async throws {
    let model = PreviewData.model(.protected)
    let gate = PreviewData.gateStore(model, slot: .porn, to: .commit)
    await gate.askPartner()
    #expect(gate.variantID == "M7-Sent")
    let record = try #require(model.unlockHistory.last)
    #expect(record.kind == .weakening)
    #expect(model.weakeningRequestLimit == nil)
    #expect(model.unlockRequestLimit == nil)
  }

  // MARK: Items 5 and 6

  @Test("Settings › Account: sign-in continues to P3; with a partner it just closes")
  func signInContinuesToInvite() async {
    let harness = await Harness.protected(paired: false)
    let store = AccountStore(app: harness.model)
    // P2 itself is a SwiftUI sheet: its result (an account with a name) is what the fake backend now returns.
    harness.partner.account = PreviewData.alex
    await harness.model.refresh()
    store.signInToPair()
    #expect(store.sheet == .signIn)
    store.signInFinished()
    #expect(store.sheet == .invite)

    let paired = await Harness.protected()
    let other = AccountStore(app: paired.model)
    other.signInToPair()
    other.signInFinished()
    #expect(other.sheet == nil)
  }

  @Test("P3-Error is not P3-Offline")
  func inviteErrorVsOffline() async {
    let harness = await Harness.protected(paired: false)
    let offline = InviteStore(app: harness.model, phase: .offline, createsOnAppear: false)
    #expect(offline.variantID == "P3-Offline")
    #expect(offline.errorTitle == "You're offline. Invites need a connection.")
    let failed = InviteStore(app: harness.model, phase: .error, createsOnAppear: false)
    #expect(failed.variantID == "P3-Error")
    #expect(failed.errorTitle == "Couldn't make an invite. Try again in a moment.")
  }

  @Test("Transport: only connection codes are 'offline'")
  func transportMapping() {
    #expect(TransportError.from(urlErrorCode: .notConnectedToInternet) == .offline)
    #expect(TransportError.from(urlErrorCode: .timedOut) == .offline)
    #expect(TransportError.from(urlErrorCode: .badServerResponse) == .failed)
  }

  // MARK: Item 7 · WB-7

  @Test("WB-7: turning Porn on opens the Safari setup; M9 always offers the extension settings")
  func safariSetupAfterTurnOn() async {
    let screen = await SafariListScreen.make(modules: [
      SafariFixture.module(.porn, enabled: false), SafariFixture.module(.social),
    ])
    let porn = ModuleDetailStore(
      app: screen.fixture.model, slot: .porn, gamblingList: PreviewData.gamblingList())
    await porn.turnOn()
    if screen.fixture.model.modules[.porn]?.isEnabled == true {
      #expect(porn.safari.isSetupPresented)
    }
    #expect(screen.store.extensionSettingsTitle == "Open Safari extension settings")
  }

  @Test("WB-7: the add-module flow hands Porn to M2 with the setup offered")
  func offerAfterAddModule() async {
    let screen = await SafariListScreen.make(modules: [SafariFixture.module(.social)])
    let model = screen.fixture.model
    model.offerSafariSetup(on: .porn)
    #expect(model.homePath == [.module(.porn)])
    await model.commit(SafariFixture.module(.porn))
    let porn = ModuleDetailStore(app: model, slot: .porn, gamblingList: PreviewData.gamblingList())
    await porn.takeSafariSetupOffer()
    #expect(porn.safari.isSetupPresented)
    #expect(model.safariSetupOfferSlot == nil)
  }

  // MARK: Item 8 · P9

  @Test("P9 variants: list, partner-back, empty, offline")
  func requestsVariants() {
    #expect(PreviewData.requestsStore(.list).variant == .list)
    #expect(PreviewData.requestsStore(.partnerBack).variant == .partnerBack)
    let empty = PreviewData.requestsStore(.empty)
    #expect(empty.variant == .empty)
    #expect(empty.emptyText.hasPrefix("Nothing waiting."))
    #expect(PreviewData.requestsStore(.offline).variant == .offline)
    let list = PreviewData.requestsStore(.list)
    #expect(list.app.requestsToAnswerCount == 2)
    #expect(list.title(PreviewData.unlockRequest) == "Jo · Gaming · 15 min")
  }

  @Test("P9: Accept makes the asker my mutual partner; the request leaves the list")
  func acceptPartnerBack() async throws {
    let harness = await Harness.protected()
    let request = harness.partner.simulatePartnerBackRequested(by: "Sam")
    let store = RequestsStore(app: harness.model)
    await store.refresh()
    #expect(store.variant == .partnerBack)
    await store.answer(request, accept: true)
    #expect(store.errorText == nil)
    #expect(harness.model.partnerBackRequests.isEmpty)
    #expect(harness.partner.partnerBackAnswers.last?.accept == true)
  }

  // MARK: Item 9 · PA-7 (B's side)

  private func supporter() async -> Harness {
    let harness = Harness()
    harness.partner.account = PreviewData.alex
    harness.partner.friendList = [PreviewData.friendJo]
    await harness.model.refresh()
    return harness
  }

  @Test("P1-AskedBack: ask, wait, cancel; asking again is offered")
  func askAndCancel() async throws {
    let harness = await supporter()
    let hub = PartnerHubStore(app: harness.model)
    let jo = try #require(hub.partnerBackFriends.first)
    #expect(hub.askBackTitle(jo) == "Ask Jo to be my partner too")
    await hub.askBack(jo)
    #expect(hub.askBackError == nil)
    #expect(hub.askedBackLine?.hasPrefix("You asked Jo to be your partner too · ") == true)
    #expect(hub.partnerBackFriends.isEmpty)
    await hub.cancelAskBack()
    #expect(harness.model.outgoingPartnerBack == nil)
    #expect(hub.partnerBackFriends.count == 1)
  }

  @Test("P1-AskedBack: a declined request says so without a reason")
  func declined() async throws {
    let harness = await supporter()
    let jo = try #require(harness.model.friends.first)
    try await harness.model.askPartnerBack(jo)
    harness.partner.partnerBackRows.removeAll()
    await harness.model.refreshRequests()
    let hub = PartnerHubStore(app: harness.model)
    #expect(hub.askedBackEndedText == "Jo said no for now. You can ask again later.")
  }

  @Test("Partner-back errors have their own words")
  func partnerBackErrors() {
    let body = Data(#"{"error":"already_mutual"}"#.utf8)
    #expect(
      LiveErrorMapping.map(status: 409, body: body, now: Date(), context: .requestBack)
        == .alreadyMutual)
    let own = Data(#"{"error":"already_has_partner"}"#.utf8)
    #expect(
      LiveErrorMapping.map(status: 409, body: own, now: Date(), context: .requestBack)
        == .ownPartnerExists)
    #expect(
      PartnerErrorText.message(.alreadyMutual, calendar: .current)
        == "You already look out for each other.")
  }
}
