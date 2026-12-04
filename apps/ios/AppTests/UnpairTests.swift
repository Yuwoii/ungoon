import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// PA-5, owner decision 2026-12-04: unpairing is always allowed and immediate; the other person gets a
/// tamper-style alert (name and time only).
@MainActor
@Suite("Unpair (P8, P7-Unpaired, PA-5)")
struct UnpairTests {
  @Test("P7: an unpaired alert is a tamper-style row with the name and the time only")
  func unpairedAlert() async throws {
    let model = PreviewData.model(.partnerFor)
    let fake = try #require(model.env.partner as? FakePartnerService)
    fake.simulateFriendUnpaired(PreviewData.friendJo.id)

    let store = AlertsStore(app: model, friend: PreviewData.friendJo)
    await store.load()
    let alert = try #require(store.alerts.first)
    #expect(store.alerts.count == 1)
    #expect(alert.kind == .unpaired)
    #expect(alert.at == model.now)
    #expect(
      store.sentence(alert) == "Jo unpaired from you. You no longer see their modules or alerts.")
    // Same family as the other tamper alerts (revoked, silent).
    let revoked = PartnerAlert(id: UUID(), friendName: "Jo", kind: .revoked, at: model.now)
    #expect(store.symbol(alert) == store.symbol(revoked))
    #expect(store.offersMessage(alert))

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
    let id = try await fake.sendWeakeningRequest(slot: .porn, from: .lockdown, to: .commit)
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
}
