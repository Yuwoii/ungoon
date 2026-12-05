import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// D7 / PR-2 / PR-4 for Get help (Round 1 Step 3): urge outcomes, feelings, helpline taps and the help origin are
/// part of the private on-device journal. No outbound type carries them, and the X5 message stays today's
/// `SosCreate` body (sender and time only; `module_kind` is an opt-in that is off).
@MainActor
@Suite("Get help outbound privacy (D7, PR-2)")
struct OutboundPayloadPrivacyTests {
  /// Words that would mean an outbound key carries Get help's journal or context.
  static let journalWords = [
    "outcome", "feeling", "urge", "rating", "helpline", "origin", "help", "sos", "journal", "why",
    // Round 1 Step 6: why media (PR-2: no media, caption, thumbnail or derived count / flag leaves the device).
    "media", "photo", "video", "caption", "thumb",
  ]

  @Test(
    "No allowlisted outbound key can carry an outcome, a feeling, a helpline or the help origin")
  func allowlistHasNoJournalKeys() {
    for key in OutboundPayloadKeys.allowlist {
      for word in Self.journalWords {
        #expect(!key.lowercased().contains(word), "outbound key \(key) looks like \(word)")
      }
    }
    #expect(Set(PrivacyFacts.outboundFields) == OutboundPayloadKeys.allowlist)
  }

  @Test("A full Get help round sends nothing of it: no outcome, feeling, helpline id or origin")
  func helpRoundSendsNothingOfIt() async throws {
    let harness = await Harness.protected(paired: true)
    let model = harness.model
    // From a Gambling module's M7 gate: origin and module would both be identifying context.
    let store = GetHelpStore(app: model, context: HelpContext(origin: .weakeningGate(.gambling)))
    // Block 3's helplines load on the device only (no backend event on load or tap, SO-5).
    _ = store.makeHelplinesStore(data: try HelplineTests.repoFile())
    #expect(store.isGambling)
    store.startGuide()
    harness.clock.advance(by: 120)
    store.stop()
    store.setFeeling(.stronger)
    store.answer(outcome: .notThisTime)
    store.stillStrong()
    await store.ping()
    #expect(store.variantID == "X5-Sent")
    let shield = GetHelpStore(
      app: model,
      context: HelpContext(origin: .shield(ShieldHandoff(slot: .gambling, at: model.now))))
    shield.startGuide()
    shield.stop()
    shield.answer(outcome: .gotThrough)
    // A foreground afterwards sends the heartbeat and any tamper events.
    harness.clock.advance(by: 11 * 60)
    await model.refresh()
    #expect(!harness.partner.sentHeartbeats.isEmpty)
    #expect(model.urgeMonthSummary == UrgeMonthSummary(sessions: 2, answered: 2, gotThrough: 1))

    let encoder = OutboundPayloadKeys.encoder()
    let payloads =
      try harness.partner.sentHeartbeats.map { try encoder.encode($0) }
      + harness.partner.sentTamperEvents.map { try encoder.encode($0) }
      + harness.partner.sentUnlockRequests.map { try encoder.encode($0) }
    let values =
      UrgeOutcome.allCases.map(\.rawValue) + UrgeFeeling.allCases.map(\.rawValue)
      + HelplineTests.allIDs + ["weakeningGate", "shield", "home", "settings"]
    for data in payloads {
      let text = String(decoding: data, as: UTF8.self)
      for value in values {
        #expect(!text.contains("\"\(value)\""), "outbound payload carries \(value)")
      }
    }
    #expect(try outboundKeys(harness.partner).isSubset(of: OutboundPayloadKeys.allowlist))
    for request in harness.partner.sentWeakeningRequests {
      let text = String(describing: request)
      #expect(!text.contains("notThisTime") && !text.contains("stronger"))
    }

    // The journal is on the device: the local snapshot holds the answers.
    let snapshot = String(decoding: try JSONEncoder().encode(model.snapshot), as: UTF8.self)
    #expect(snapshot.contains("notThisTime"))
    #expect(snapshot.contains("stronger"))
  }

  @Test(
    "The X5 message is today's SosCreate: no argument, so the body stays `{}` (sender and time only)"
  )
  func pingBodyIsUnchanged() async throws {
    // `sendSOSPing()` keeps its name and takes nothing: no outcome, feeling, origin or module can be attached, so
    // the request body is `SosCreate` with its opt-in `module_kind` left out (api/openapi.yaml). This line stops
    // compiling if a parameter is ever added.
    let send: (any PartnerService) async throws(PartnerError) -> Void = {
      try await $0.sendSOSPing()
    }
    let harness = await Harness.protected(paired: true)
    try await send(harness.partner)
    // The fake backend records the time only.
    #expect(harness.partner.sosPings == [harness.model.now])
  }
}
