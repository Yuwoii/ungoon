import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Unpairing with something still in flight (PA-5, LV-11, LV-12), and what the former partner may still read.
@MainActor
@Suite("Unpair: open requests, pending changes, the former partner's view")
struct UnpairLeftoverTests {
  @Test("Unpairing clears the open 'Ask partner' request; a late approval applies nothing")
  func unpairClearsOpenRequest() async throws {
    let model = PreviewData.model(.protected)
    let fake = try #require(model.env.partner as? FakePartnerService)
    let gate = PreviewData.gateStore(model, slot: .porn, to: .commit)
    await gate.askPartner()
    let open = try #require(model.weakeningRequests[.porn])

    try await model.unpair()
    #expect(model.weakeningRequests.isEmpty)
    #expect(ModuleDetailStore(app: model, slot: .porn).requestTitle == nil)
    fake.weakeningAnswer = .approved
    #expect(try await fake.weakeningRequestStatus(open.id) == .withdrawn)
    await model.refresh()
    #expect(model.modules[.porn]?.level == .lockdown)
    // Without a partner the gate offers the 24 h wait only.
    #expect(
      PreviewData.gateStore(model, slot: .porn, to: .commit).phase
        == .lockdownChoice(
          canAsk: false,
          delayUntil: model.now.addingTimeInterval(RuleConstants.lockdownWeakeningDelaySeconds)))
  }

  @Test("The partner unpaired meanwhile: the open request is dropped on the next foreground")
  func partnerSideUnpair() async throws {
    let model = PreviewData.model(.protected)
    let fake = try #require(model.env.partner as? FakePartnerService)
    await PreviewData.gateStore(model, slot: .porn, to: .commit).askPartner()
    #expect(model.weakeningRequests[.porn] != nil)
    fake.partnerState = .none
    await model.refresh()
    #expect(!model.hasPartner)
    #expect(model.weakeningRequests.isEmpty)
  }

  @Test("Unpairing cancels a pending change that keeps Lockdown with no lock period; P8 says so")
  func unpairCancelsInvalidPendingChange() async throws {
    let model = PreviewData.model(.protected)
    let porn = try #require(model.modules[.porn])
    var looser = porn
    looser.nudge.openCap += 10
    #expect(
      model.gate(for: looser)
        == .partnerApprovalOrDelay(
          delayUntil: model.now.addingTimeInterval(RuleConstants.lockdownWeakeningDelaySeconds)))
    await model.schedulePendingChange(looser)
    #expect(model.pendingSlotsCancelledByUnpair == [.porn])

    let store = UnpairStore(app: model)
    #expect(store.pendingNotice == "Unpairing cancels the pending change to Porn.")
    await store.unpair()
    #expect(store.phase == .done)
    #expect(!model.hasPartner)
    #expect(model.pending.bySlot.isEmpty)
    #expect(ModuleDetailStore(app: model, slot: .porn).variant != .pendingChange)
    // P8-Done still names it.
    #expect(store.pendingNotice == "Unpairing cancels the pending change to Porn.")
    #expect(model.modules[.porn] == porn)

    // Nothing applies later either.
    (model.env.clock as? FixedClock)?.advance(by: 25 * 3600)
    await model.refresh()
    #expect(model.modules[.porn] == porn)
  }

  @Test("A pending change that lowers the level stays valid and keeps running after unpairing")
  func unpairKeepsValidPendingChange() async throws {
    let model = PreviewData.model(.protected)
    var lower = try #require(model.modules[.porn])
    lower.level = .commit
    await model.schedulePendingChange(lower)
    #expect(model.pendingSlotsCancelledByUnpair.isEmpty)
    let store = UnpairStore(app: model)
    #expect(store.pendingNotice == nil)
    await store.unpair()
    #expect(store.pendingNotice == nil)
    #expect(model.pending.bySlot[.porn]?.proposed == lower)

    (model.env.clock as? FixedClock)?.advance(by: 25 * 3600)
    await model.refresh()
    #expect(model.modules[.porn]?.level == .commit)
  }

  @Test("A failed unpair cancels nothing")
  func failedUnpairKeepsEverything() async throws {
    let model = PreviewData.model(.protected)
    let fake = try #require(model.env.partner as? FakePartnerService)
    var looser = try #require(model.modules[.porn])
    looser.nudge.openCap += 10
    await model.schedulePendingChange(looser)
    fake.isOffline = true
    let store = UnpairStore(app: model)
    await store.unpair()
    #expect(store.phase == .error)
    #expect(model.pending.bySlot[.porn] != nil)
    #expect(model.hasPartner)
  }

  @Test("After a friend unpaired: none of their alerts stay readable, only the Home card notice")
  func formerPartnerSeesOnlyTheUnpairedNotice() async throws {
    let model = PreviewData.model(.partnerFor)
    let fake = try #require(model.env.partner as? FakePartnerService)
    let friend = PreviewData.friendJo
    let weakened = PartnerAlert(
      id: UUID(), friendName: "Jo", kind: .weakened(slot: .porn, from: .lockdown, to: .commit),
      at: model.now.addingTimeInterval(-3600))
    let started = PartnerAlert(
      id: UUID(), friendName: "Jo",
      kind: .weakeningStarted(slot: .gambling, from: .lockdown, to: .nudge, appliesAt: model.now),
      at: model.now.addingTimeInterval(-7200))
    fake.alertFeed[friend.id] = [weakened, started]
    fake.simulateFriendUnpaired(friend.id)

    #expect(try await fake.alerts(friend: friend.id).isEmpty)
    let store = AlertsStore(app: model, friend: friend)
    await store.load()
    #expect(store.alerts.isEmpty)
    let notices = try await fake.listPartnerNotices()
    #expect(notices.map(\.counterpartName) == ["Jo"] && notices.first?.occurredAt == model.now)
  }

  @Test("Unpairing a mutual pairing clears the mutual flag on the reverse pairing")
  func unpairClearsMutualFlag() async throws {
    let model = PreviewData.model(.mutual)
    let fake = try #require(model.env.partner as? FakePartnerService)
    #expect(model.myPartner.partner?.isMutual == true)
    #expect(model.friends.map(\.isMutual) == [true])

    try await model.unpair()
    #expect(fake.friendList.map(\.isMutual) == [false])
    #expect(model.friends.map(\.isMutual) == [false])
    // I am still their partner.
    #expect(model.friends.count == 1)
  }

  @Test("A mutual friend unpairs: my own pairing with them is no longer marked mutual")
  func friendUnpairClearsMutualFlag() async throws {
    let model = PreviewData.model(.mutual)
    let fake = try #require(model.env.partner as? FakePartnerService)
    let friend = try #require(model.friends.first)
    fake.simulateFriendUnpaired(friend.id)
    await model.refreshPartner()
    #expect(model.friends.isEmpty)
    #expect(model.myPartner.partner != nil)
    #expect(model.myPartner.partner?.isMutual == false)
  }
}
