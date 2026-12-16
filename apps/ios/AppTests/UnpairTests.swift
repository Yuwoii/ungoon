import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// PA-5, owner decision 2026-12-04: unpairing is always allowed and immediate; the other person gets a
/// tamper-style alert (name and time only).
@MainActor
@Suite("Unpair (P8, P7-Unpaired, PA-5)")
struct UnpairTests {
  @Test("P7-Unpaired: tamper-style sentence (the push), name and time, no feed row, no Message")
  func unpairedAlert() async throws {
    let model = PreviewData.model(.partnerFor)
    let fake = try #require(model.env.partner as? FakePartnerService)
    fake.simulateFriendUnpaired(PreviewData.friendJo.id)

    // Owner decision 2026-12-04: the in-app content is the Home card (M1-UnpairedCard), not a P7 row.
    let store = AlertsStore(app: model, friend: PreviewData.friendJo)
    await store.load()
    #expect(store.alerts.isEmpty)
    #expect(try await fake.listPartnerNotices().map(\.counterpartName) == ["Jo"])

    let alert = PartnerAlert(id: UUID(), friendName: "Jo", kind: .unpaired, at: model.now)
    #expect(
      store.sentence(alert) == "Jo unpaired from you. You no longer see their modules or alerts.")
    // Same family as the other tamper alerts (revoked, silent).
    let revoked = PartnerAlert(id: UUID(), friendName: "Jo", kind: .revoked, at: model.now)
    #expect(store.symbol(alert) == store.symbol(revoked))
    // The pairing has ended: nobody to message.
    #expect(!store.offersMessage(alert))
    #expect(store.offersMessage(revoked))

    // PA-5: the pairing is gone at once on the partner's side as well.
    await model.refreshPartner()
    #expect(!model.friends.contains { $0.id == PreviewData.friendJo.id })
    await #expect(throws: PartnerError.server) {
      _ = try await fake.overview(friend: PreviewData.friendJo.id)
    }
  }

  @Test("P8: unpairing is immediate at Lockdown too; the screen only says what stays")
  func unpairAtLockdown() async throws {
    let model = PreviewData.model(.protected)
    let fake = try #require(model.env.partner as? FakePartnerService)
    let store = UnpairStore(app: model)
    #expect(store.variantID == "P8-Lockdown")
    #expect(store.phase == .confirm)
    // Gambling has an active lock period, so only Porn is named.
    #expect(store.lockdownNotice == "Porn stays at Lockdown.")

    await store.unpair()
    #expect(store.phase == .done)
    #expect(store.variantID == "P8-Done")
    #expect(!model.hasPartner)
    #expect(try await fake.myPartner() == .none)

    // The other person is told: a tamper-style alert with the name and the time, nothing else.
    #expect(
      fake.alertsToFormerPartner.map(\.kind) == [.unpaired]
        && fake.alertsToFormerPartner.first?.friendName == "Alex"
        && fake.alertsToFormerPartner.first?.at == model.now)
    // Unpairing is not reported as a weakening (no LV-11 handling).
    #expect(fake.sentTamperEvents.isEmpty)
    #expect(fake.sentWeakeningRequests.isEmpty)
    #expect(model.pending.bySlot.isEmpty)

    // LV-12 afterwards: Porn still blocks and is not easier to leave than before.
    let porn = try #require(model.modules[.porn])
    #expect(porn.level == .lockdown && porn.isEnabled)
    #expect(store.lockdownNotice == "Porn stays at Lockdown.")
    var lower = porn
    lower.level = .commit
    #expect(
      model.gate(for: lower)
        == .delayOnly(
          delayUntil: model.now.addingTimeInterval(RuleConstants.lockdownWeakeningDelaySeconds)))
    var edited = porn
    edited.nudge.pauseSeconds += 1
    #expect(model.gate(for: edited) == .rejected(.lockdownWithoutPartnerNeedsLockPeriod))
  }

  @Test("P8: without a Lockdown module the same confirm, no notice")
  func unpairWithoutLockdown() async {
    let model = PreviewData.model(.pairedNoLockdown)
    let store = UnpairStore(app: model)
    #expect(store.variantID == "P8-Immediate")
    #expect(store.lockdownNotice == nil)
    await store.unpair()
    #expect(store.phase == .done)
    #expect(!model.hasPartner)
  }

  @Test("P8: a failed unpair keeps the pairing and can be retried")
  func unpairFailure() async throws {
    let model = PreviewData.model(.protected)
    let fake = try #require(model.env.partner as? FakePartnerService)
    fake.isOffline = true
    let store = UnpairStore(app: model)
    await store.unpair()
    #expect(store.phase == .error)
    #expect(store.variantID == "P8-Lockdown")
    #expect(model.hasPartner)
    #expect(fake.alertsToFormerPartner.isEmpty)
    fake.isOffline = false
    await store.unpair()
    #expect(store.phase == .done)
    #expect(fake.alertsToFormerPartner.count == 1)
  }

  @Test("PA-5: unpairing cancels a weakening request the partner has not answered")
  func unpairCancelsOpenWeakeningRequest() async throws {
    let model = PreviewData.model(.protected)
    let fake = try #require(model.env.partner as? FakePartnerService)
    let id = try await fake.sendWeakeningRequest(
      slot: .porn, from: .lockdown, to: .commit, change: .lowerLevel)
    try await model.unpair()
    // A late "approve" from the former partner must not apply anything.
    fake.weakeningAnswer = .approved
    #expect(try await fake.weakeningRequestStatus(id) == .withdrawn)
  }

  @Test("An older state file with a scheduled unpair still loads")
  func oldSnapshotWithScheduledUnpair() throws {
    let data = try JSONEncoder().encode(DeviceSnapshot())
    var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    object["pendingUnpairAt"] = 786_000_000.0
    let old = try JSONSerialization.data(withJSONObject: object)
    #expect(try JSONDecoder().decode(DeviceSnapshot.self, from: old) == DeviceSnapshot())
  }

  @Test("P5: I can stop being a friend's partner; the friend is told, my lists forget them (App Review 1.2)")
  func stopSupporting() async throws {
    let model = PreviewData.model(.partnerFor)
    let fake = try #require(model.env.partner as? FakePartnerService)
    await model.refreshPartner()
    let friend = try #require(model.friends.first { $0.id == PreviewData.friendJo.id })
    let store = FriendOverviewStore(app: model, friend: friend)
    #expect(store.stopTitle == "Stop being Jo's partner")
    store.stopTapped()
    #expect(store.isConfirmingStop && !store.didStop)

    await store.stop()
    #expect(store.didStop && store.stopError == nil)
    #expect(!model.friends.contains { $0.id == friend.id })
    #expect(try await fake.friends().contains { $0.id == friend.id } == false)
    #expect(fake.alertsToFormerPartner.map(\.kind) == [.unpaired])
  }

  @Test("P5 Report: opaque id only; when Mail cannot open, the address is shown")
  func reportFriend() async throws {
    let store = FriendOverviewStore(app: PreviewData.model(.partnerFor), friend: PreviewData.friendJo)
    let url = try #require(store.reportURL)
    #expect(url.scheme == "mailto")
    #expect(!url.absoluteString.contains("Jo&") && url.absoluteString.contains(PreviewData.friendJo.id.uuidString))
    #expect(SquadReport.failedText == "Couldn't open Mail. Write to support@loggout.com.")
  }
}
