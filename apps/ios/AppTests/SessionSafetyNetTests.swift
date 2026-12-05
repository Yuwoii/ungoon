import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// G11 / FL-10: the block comes back by itself. The Monitor extension's re-shield is the main path; the app's
/// self-check on every foreground is the safety net (Improvement Round 1 Step 1 slice E, on the fake adapter).
@MainActor
@Suite("Session safety net (G11)")
struct SessionSafetyNetTests {
  private static func openSocial(_ harness: Harness) async throws -> OpenedSession {
    try await harness.model.openNudgeSession(
      route: ShieldHandoff(slot: .social, target: Data([7, 7, 7]), at: harness.model.now))
  }

  @Test("The foreground self-check ends an expired session and re-applies its block")
  func expiredSessionIsReapplied() async throws {
    let harness = await Harness.protected()
    let before = await harness.screenTime.appliedShields()[.social]
    #expect(before != nil)
    let session = try await Self.openSocial(harness)
    #expect(await harness.screenTime.appliedShields()[.social] != before)
    harness.clock.now = session.until + 60
    await harness.model.refresh()
    #expect(await harness.screenTime.endedSessions == [.social])
    #expect(await harness.screenTime.sessions[.social] == nil)
    #expect(await harness.screenTime.appliedShields()[.social] == before)
    #expect(harness.model.lastCheck?.after.isHealthy == true)
  }

  @Test("A live session is left alone by the self-check (not re-applied, not reported)")
  func liveSessionIsLeftAlone() async throws {
    let harness = await Harness.protected()
    // The harness's first foreground applied every shield (a repair); that notice is not about the session.
    harness.model.dismissRepairNotice()
    let session = try await Self.openSocial(harness)
    let lifted = await harness.screenTime.appliedShields()[.social]
    harness.clock.now = session.until - 60
    await harness.model.refresh()
    #expect(await harness.screenTime.endedSessions.isEmpty)
    #expect(await harness.screenTime.sessions[.social] != nil)
    #expect(await harness.screenTime.appliedShields()[.social] == lifted)
    #expect(harness.model.lastCheck?.after.isHealthy == true)
    #expect(harness.model.activeRepairNotice == nil)
  }

  @Test("endSession clears the session key")
  func endSessionClearsTheKey() async throws {
    let harness = await Harness.protected()
    _ = try await Self.openSocial(harness)
    #expect(await harness.screenTime.openSessions()[.social] != nil)
    await harness.screenTime.endSession(for: .social)
    #expect(await harness.screenTime.openSessions()[.social] == nil)
    // A second end is a no-op.
    await harness.screenTime.endSession(for: .social)
    #expect(await harness.screenTime.endedSessions == [.social])
  }

  /// Checks the **fake** adapter and AppModel's open / self-check path only. The real invariant (ShieldApplier,
  /// `openSession` and `endSession` never touch `ungoon.web`) is enforced at compile time: `ShieldApplier` reaches
  /// ManagedSettings only through `ShieldOnlyStore`, which has no `webContent` member (Extensions/Shared).
  @Test(
    "Fake adapter: opening and re-shielding leave its web plan unchanged (real invariant: ShieldOnlyStore)")
  func fakeReshieldLeavesTheWebPlan() async throws {
    let harness = await Harness.protected()
    let plan = await harness.screenTime.webPlan
    let porn = await harness.screenTime.appliedShields()[.porn]
    #expect(plan != .off)
    #expect(porn?.webFilterApplied == true)
    let session = try await Self.openSocial(harness)
    #expect(await harness.screenTime.webPlan == plan)
    harness.clock.now = session.until + 1
    await harness.model.refresh()
    #expect(await harness.screenTime.endedSessions == [.social])
    #expect(await harness.screenTime.webPlan == plan)
    #expect(await harness.screenTime.appliedShields()[.porn] == porn)
  }

  @Test(
    "Block-screen subtitles: locked until for Gambling, plain for the others, cap reached after the debug row"
  )
  func subtitlesAreWritten() async {
    let harness = await Harness.protected()
    let subtitles = harness.model.env.fakeShieldSubtitles
    guard let lock = harness.module(.gambling)?.lockPeriod else {
      Issue.record("Gambling has no lock period")
      return
    }
    #expect(subtitles?.state(for: .gambling) == .lockedUntil(lock.end))
    #expect(subtitles?.state(for: .social) == .plain)
    #expect(subtitles?.state(for: .gaming) == .plain)
    harness.model.debugUseAllNudgeOpensToday()
    let dayEnd = harness.model.runtime(for: .social).dayEndsAt ?? .distantPast
    #expect(subtitles?.state(for: .social) == .capReached(until: dayEnd))
    // A deleted module's key is removed.
    await harness.model.deleteModule(.gambling)
    #expect(subtitles?.state(for: .gambling) == .plain)
  }

  @Test("Editing another module during a live open leaves that open alone (not cleared, not ended)")
  func editDuringALiveOpenKeepsTheSession() async throws {
    let harness = await Harness.protected()
    let session = try await Self.openSocial(harness)
    let lifted = await harness.screenTime.appliedShields()[.social]
    #expect(lifted != nil)
    guard let gaming = harness.module(.gaming) else {
      Issue.record("Gaming is missing")
      return
    }
    // Any module edit re-applies every shield (`commit` → `applyShields`).
    await harness.model.commit(gaming)
    #expect(await harness.screenTime.sessions[.social]?.until == session.until)
    #expect(await harness.screenTime.endedSessions.isEmpty)
    #expect(await harness.screenTime.appliedShields()[.social] == lifted)
    // The one-module path (O6) leaves it alone too.
    #expect(await harness.model.applyShield(for: .social))
    #expect(await harness.screenTime.sessions[.social] != nil)
    #expect(await harness.screenTime.appliedShields()[.social] == lifted)
  }
}
