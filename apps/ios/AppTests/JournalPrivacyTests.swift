import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// D7 / PR-2 / PR-4 (app side of `PayloadPrivacyTests`): the S6 Commit reason is part of the private on-device
/// journal. It stays in the local snapshot only and never reaches an outbound payload or a backend call; the hand-off
/// target token never reaches either.
@MainActor
@Suite("Commit reason privacy (D7, PR-2)")
struct JournalPrivacyTests {
  static let reason = "PRIVATE-REASON quick round before dinner"
  static let token = Data([0xDE, 0xAD, 0xBE, 0xEF, 0x42])

  @Test("The reason is in the snapshot and in no outbound payload; the token is in neither")
  func reasonNeverLeavesTheDevice() async throws {
    let harness = await Harness.protected(paired: true)
    harness.model.startCommitWait(.gaming)
    harness.clock.advance(by: TimeInterval(RuleConstants.commitCooldownBaseSeconds))
    let store = CommitReasonStore(
      app: harness.model,
      handoff: ShieldHandoff(slot: .gaming, target: Self.token, at: harness.model.now))
    store.appear()
    store.reason = Self.reason
    await store.submit()
    #expect(harness.model.commitReasons.map(\.text) == [Self.reason])
    // A foreground afterwards sends the heartbeat (paired) and any tamper events.
    harness.clock.advance(by: 11 * 60)
    await harness.model.refresh()
    #expect(!harness.partner.sentHeartbeats.isEmpty)

    let encoder = OutboundPayloadKeys.encoder()
    let payloads =
      try harness.partner.sentHeartbeats.map { try encoder.encode($0) }
      + harness.partner.sentTamperEvents.map { try encoder.encode($0) }
      + harness.partner.sentUnlockRequests.map { try encoder.encode($0) }
    for data in payloads {
      let text = String(decoding: data, as: UTF8.self)
      #expect(!text.contains("PRIVATE-REASON"))
      #expect(!text.contains(Self.token.base64EncodedString()))
    }
    #expect(try outboundKeys(harness.partner).isSubset(of: OutboundPayloadKeys.allowlist))
    // The weakening requests the fake backend saw carry levels only.
    for request in harness.partner.sentWeakeningRequests {
      #expect(!String(describing: request).contains("PRIVATE-REASON"))
    }

    let snapshot = String(decoding: try JSONEncoder().encode(harness.model.snapshot), as: UTF8.self)
    #expect(snapshot.contains("PRIVATE-REASON"))
    #expect(!snapshot.contains(Self.token.base64EncodedString()))
  }

  @Test("The reason survives a relaunch from the stored snapshot")
  func reasonIsKeptLocally() async throws {
    let harness = await Harness.protected(paired: false)
    harness.model.startCommitWait(.gaming)
    harness.clock.advance(by: TimeInterval(RuleConstants.commitCooldownBaseSeconds))
    try await harness.model.openCommitSession(
      route: ShieldHandoff(slot: .gaming, at: harness.model.now), reason: Self.reason)
    let relaunched = Harness(snapshot: harness.model.snapshot)
    #expect(relaunched.model.commitReasons.map(\.text) == [Self.reason])
  }

  @Test("Deleting a module drops its Commit reasons from the snapshot (PR-4: no orphaned journal)")
  func deletingAModuleDropsItsReasons() async throws {
    let harness = await Harness.protected(paired: false)
    harness.model.startCommitWait(.gaming)
    harness.clock.advance(by: TimeInterval(RuleConstants.commitCooldownBaseSeconds))
    try await harness.model.openCommitSession(
      route: ShieldHandoff(slot: .gaming, at: harness.model.now), reason: Self.reason)
    #expect(harness.model.commitReasons.count == 1)
    await harness.model.deleteModule(.gaming)
    #expect(harness.model.commitReasons.isEmpty)
    let snapshot = String(decoding: try JSONEncoder().encode(harness.model.snapshot), as: UTF8.self)
    #expect(!snapshot.contains("PRIVATE-REASON"))
  }
}
