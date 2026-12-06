import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// S10 · Nudge pause (LV-2, LV-3; Improvement Round 1 Step 1 slice D).
@MainActor
@Suite("S10 · Nudge pause")
struct NudgePauseStoreTests {
  static let token = Data([0xA1, 0xB2, 0xC3, 0xD4])

  private static func store(_ harness: Harness, target: Data? = token) -> NudgePauseStore {
    NudgePauseStore(
      app: harness.model,
      handoff: ShieldHandoff(slot: .social, target: target, at: harness.model.now))
  }

  @Test("'Open for 10 min' is disabled until the pause ends, and opening early does nothing")
  func disabledUntilThePauseEnds() async {
    let harness = await Harness.protected()
    let store = Self.store(harness)
    let opensBefore = harness.model.runtime(for: .social).usage.nudgeOpens
    #expect(store.pauseSeconds == RuleConstants.nudgePauseDefaultSeconds)
    #expect(store.variantID(at: harness.model.now) == "S10-Breathing")
    #expect(!store.canOpen(at: harness.model.now))
    await store.open()
    #expect(await harness.screenTime.openedSessions.isEmpty)
    #expect(harness.model.runtime(for: .social).usage.nudgeOpens == opensBefore)

    harness.clock.advance(by: TimeInterval(RuleConstants.nudgePauseDefaultSeconds - 1))
    #expect(!store.canOpen(at: harness.model.now))
    #expect(store.secondsLeft(at: harness.model.now) == 1)
    harness.clock.advance(by: 1)
    #expect(store.canOpen(at: harness.model.now))
    #expect(store.variantID(at: harness.model.now) == "S10-Ready")
    #expect(store.openButtonTitle == "Open for 10 min")
    #expect(store.opensLeftText == "\(RuleConstants.nudgeOpenCapDefault) opens left today")
  }

  @Test("Opening counts one open today, lifts for 10 min and names the module, not the app")
  func openCounts() async {
    let harness = await Harness.protected()
    let store = Self.store(harness)
    harness.clock.advance(by: TimeInterval(store.pauseSeconds))
    let before = harness.model.runtime(for: .social).usage.nudgeOpens
    await store.open()
    let runtime = harness.model.runtime(for: .social)
    #expect(runtime.usage.nudgeOpens == before + 1)
    let until = harness.model.now + TimeInterval(RuleConstants.nudgeSessionMinutes * 60)
    #expect(runtime.sessionUntil == until)
    #expect(store.phase == .done(OpenedSession(slot: .social, kind: .nudge, until: until)))
    #expect(store.variantID(at: harness.model.now) == "S10-Done")
    let time = Fmt.time(until, harness.model.calendar)
    #expect(store.doneText == "Open Social from your Home Screen. It stays open until \(time).")
    // Get help now shows "open until" for this module (X1-Shield-Open).
    let help = GetHelpStore(
      app: harness.model,
      context: HelpContext(origin: .shield(ShieldHandoff(slot: .social, at: harness.model.now))))
    #expect(help.topCard == .open(until: until))
    // The open survives a relaunch: it is in the snapshot (without the token).
    #expect(harness.model.snapshot.runtimes[.social]?.sessionUntil == until)
  }

  @Test("The session carries the hand-off's target token, and the token stays out of the snapshot")
  func sessionCarriesTheTarget() async throws {
    let harness = await Harness.protected()
    let store = Self.store(harness)
    harness.clock.advance(by: TimeInterval(store.pauseSeconds))
    await store.open()
    let opened = await harness.screenTime.openedSessions
    #expect(opened.count == 1)
    #expect(opened.first?.slot == .social)
    #expect(opened.first?.target == Self.token)
    #expect(opened.first?.kind == .nudge)
    #expect(await harness.screenTime.sessions[.social] != nil)
    let json = try JSONEncoder().encode(harness.model.snapshot)
    let text = String(decoding: json, as: UTF8.self)
    #expect(!text.contains(Self.token.base64EncodedString()))
  }

  @Test("A hand-off without a token lifts the whole module (target nil)")
  func noTokenLiftsTheModule() async {
    let harness = await Harness.protected()
    let store = Self.store(harness, target: nil)
    harness.clock.advance(by: TimeInterval(store.pauseSeconds))
    await store.open()
    #expect(await harness.screenTime.openedSessions.first?.target == nil)
    #expect(await harness.screenTime.appliedShields()[.social] == nil)
  }

  @Test("A failed lift counts nothing and offers a retry")
  func failedLiftCountsNothing() async {
    let harness = await Harness.protected()
    let store = Self.store(harness)
    harness.clock.advance(by: TimeInterval(store.pauseSeconds))
    let before = harness.model.runtime(for: .social).usage.nudgeOpens
    await harness.screenTime.simulateRevocation()
    await store.open()
    #expect(harness.model.runtime(for: .social).usage.nudgeOpens == before)
    #expect(harness.model.runtime(for: .social).sessionUntil != harness.model.now + 600)
    #expect(store.phase == .pausing)
    #expect(store.errorText == "Couldn't open Social. Try again.")
  }

  @Test("No opens left: no open, and the block screen subtitle says so")
  func capReached() async {
    let harness = await Harness.protected()
    let store = Self.store(harness)
    harness.model.debugUseAllNudgeOpensToday()
    harness.clock.advance(by: TimeInterval(store.pauseSeconds))
    #expect(store.opensRemaining == 0)
    #expect(!store.canOpen(at: harness.model.now))
    // Self-expiring: valid until the end of today (LV-3: the count resets at midnight).
    let dayEnd = harness.model.runtime(for: .social).dayEndsAt ?? .distantPast
    #expect(
      harness.model.env.fakeShieldSubtitles?.state(for: .social) == .capReached(until: dayEnd))
    await #expect(throws: OpenSessionError.capReached) {
      try await harness.model.openNudgeSession(
        route: ShieldHandoff(slot: .social, at: harness.model.now))
    }
    #expect(await harness.screenTime.openedSessions.isEmpty)
  }
}
