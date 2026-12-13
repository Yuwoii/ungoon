import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Issue 10 (build 4): right after a cold start the first Screen Time authorisation read can be `.notDetermined`
/// although access is on (PF-06). One such read must not restart streaks, tell the partner or raise T6; a real
/// switch-off still does all three (TA-1). The fake settles without waiting, so no test sleeps.
@MainActor
@Suite("Issue 10: an unsettled Screen Time answer is never a revocation (PF-06, TA-1)")
struct FalseRevocationTests {
  /// A cold start of a phone that is set up and was approved before: a fresh model on the stored state. The partner
  /// is paired on the backend but not loaded yet, as on every cold start.
  private static func coldStart(
    _ screenTime: FakeScreenTimeAdapter, knownOffSince revokedAt: Date? = nil
  ) -> Harness {
    let clock = FixedClock()
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = true
    snapshot.revokedAt = revokedAt
    snapshot.modules = PreviewData.standardModules(now: clock.now, calendar: clock.calendar)
    for module in snapshot.modules {
      snapshot.runtimes[module.id] = ModuleRuntime(
        module: module, now: clock.now, calendar: clock.calendar)
    }
    let harness = Harness(screenTime: screenTime, snapshot: snapshot)
    harness.partner.account = PreviewData.alex
    harness.partner.partnerState = .paired(PreviewData.sam)
    return harness
  }

  /// `Harness.protected()` with a runtime per module, as on a phone that set its modules up in the app (the
  /// streak restart is noted in the runtime).
  private static func protected() async -> Harness {
    let harness = await Harness.protected()
    harness.model.setUpModules(harness.model.moduleList)
    return harness
  }

  /// How many modules have today marked as "access was switched off" (ST-5: their streaks restart).
  private static func restartedStreaks(_ model: AppModel) -> Int {
    model.moduleList.count { model.runtime(for: $0.id).usage.authorizationRevoked }
  }

  // MARK: Acceptance criterion 1

  @Test("Cold start, .notDetermined first and then .approved: no T6, no streak restart, no report")
  func coldStartGlitchIsNotARevocation() async throws {
    let fake = FakeScreenTimeAdapter(status: .approved)
    await fake.simulateUnsettledReads([.notDetermined, .notDetermined])
    let harness = Self.coldStart(fake)
    // Before the first check: the last settled answer, so Home never shows M1-NoAccess while the status settles.
    #expect(harness.model.authorization == .approved)
    #expect(HomeStore(app: harness.model).variant != .noAccess)

    await harness.model.launch()

    #expect(!harness.model.isTakeoverPresented)
    #expect(harness.model.authorization == .approved)
    #expect(HomeStore(app: harness.model).variant != .noAccess)
    #expect(Self.restartedStreaks(harness.model) == 0)
    #expect(harness.partner.sentTamperEvents.isEmpty)
    // The heartbeat of this foreground carries the settled status (the server derives a revocation from it).
    let heartbeat = try #require(harness.partner.sentHeartbeats.last)
    #expect(heartbeat.authStatus == .approved)
    // Two re-reads, 300 ms apart on a phone, ended by the first `.approved`. Never a silent request (TA-1).
    #expect(await fake.settleWaits == [.milliseconds(300), .milliseconds(300)])
    #expect(await fake.requestAuthorizationCallCount == 0)
    #expect(await fake.appliedShields().count == 4)
  }

  @Test("The same glitch on a later foreground, partner loaded: no report, no streak restart")
  func foregroundGlitchIsNotARevocation() async {
    let harness = await Self.protected()
    await harness.screenTime.simulateUnsettledReads([.notDetermined])
    await harness.model.refresh()
    #expect(!harness.model.isTakeoverPresented)
    #expect(harness.model.authorization == .approved)
    #expect(Self.restartedStreaks(harness.model) == 0)
    #expect(harness.partner.sentTamperEvents.isEmpty)
    #expect(harness.partner.sentHeartbeats.allSatisfy { $0.authStatus == .approved })
  }

  // MARK: Acceptance criterion 2

  @Test("Still not approved after the settle window: T6, streak restart, report as before (TA-1)")
  func settledSwitchOffIsStillARevocation() async {
    let harness = await Self.protected()
    await harness.screenTime.simulateRevocation()
    await harness.model.refresh()
    #expect(harness.model.isTakeoverPresented)
    #expect(harness.model.takeoverPhase == .revoked)
    #expect(harness.model.authorization == .denied)
    #expect(HomeStore(app: harness.model).variant == .noAccess)
    #expect(Self.restartedStreaks(harness.model) == 4)
    #expect(harness.partner.sentTamperEvents.map(\.kind) == [.authRevoked])
    // Concluded only after the whole window (10 re-reads = 3 s on a phone), and without asking for access again.
    let waits = await harness.screenTime.settleWaits
    #expect(waits.count == 10)
    #expect(waits.reduce(Duration.zero, +) == .seconds(3))
    #expect(await harness.screenTime.requestAuthorizationCallCount == 0)
  }

  @Test(
    "Cold start with access really off: T6 and the streak restart after the whole window",
    arguments: [ScreenTimeAuthorization.notDetermined, .denied])
  func coldStartSwitchOffIsStillARevocation(status: ScreenTimeAuthorization) async {
    let fake = FakeScreenTimeAdapter(status: status)
    let harness = Self.coldStart(fake)
    await harness.model.launch()
    #expect(harness.model.isTakeoverPresented)
    #expect(harness.model.takeoverPhase == .revoked)
    #expect(harness.model.authorization == status)
    #expect(HomeStore(app: harness.model).variant == .noAccess)
    #expect(Self.restartedStreaks(harness.model) == 4)
    #expect(await fake.settleWaits.count == 10)
    #expect(await fake.requestAuthorizationCallCount == 0)
  }

  // MARK: Re-entrancy and the read sites

  @Test("Two overlapping checks (launch and the first .active) share one run and report once")
  func overlappingChecksConcludeOnce() async {
    let harness = await Self.protected()
    let runsBefore = await harness.screenTime.settledStatusCallCount
    await harness.screenTime.simulateRevocation()
    async let first: Void = harness.model.checkAuthorization()
    async let second: Void = harness.model.checkAuthorization()
    _ = await (first, second)
    #expect(await harness.screenTime.settledStatusCallCount == runsBefore + 1)
    #expect(harness.partner.sentTamperEvents.map(\.kind) == [.authRevoked])
    #expect(harness.model.isTakeoverPresented)
    // A later check runs again (the finished one is not reused) and does not report twice.
    await harness.model.checkAuthorization()
    #expect(harness.partner.sentTamperEvents.count == 1)
    #expect(Self.restartedStreaks(harness.model) == 4)
  }

  @Test("Two overlapping foregrounds during a glitch: still no T6 and no report")
  func overlappingForegroundsDuringAGlitch() async {
    let harness = await Self.protected()
    await harness.screenTime.simulateUnsettledReads([.notDetermined, .notDetermined])
    async let first: Void = harness.model.refresh()
    async let second: Void = harness.model.refresh()
    _ = await (first, second)
    #expect(!harness.model.isTakeoverPresented)
    #expect(Self.restartedStreaks(harness.model) == 0)
    #expect(harness.partner.sentTamperEvents.isEmpty)
  }

  @Test("A phone that never had access is read once: no settle window on every foreground")
  func neverApprovedDoesNotWait() async {
    let fake = FakeScreenTimeAdapter(status: .notDetermined)
    let harness = Harness(screenTime: fake)
    await harness.model.launch()
    await harness.model.refresh()
    #expect(await fake.settledStatusCallCount == 0)
    #expect(harness.model.authorization == .notDetermined)
    #expect(!harness.model.isTakeoverPresented)
  }

  @Test("After a concluded switch-off one read per foreground; approval in Settings is seen")
  func knownSwitchOffDoesNotWaitAgain() async {
    let harness = await Self.protected()
    let runsBefore = await harness.screenTime.settledStatusCallCount
    await harness.screenTime.simulateRevocation()
    await harness.model.refresh()
    await harness.model.refresh()
    #expect(await harness.screenTime.settledStatusCallCount == runsBefore + 1)
    #expect(harness.partner.sentTamperEvents.count == 1)

    await harness.screenTime.simulateApprovalInSettings()
    await harness.model.refresh()
    #expect(harness.model.authorization == .approved)
    // Access is expected again: the next switch-off is settled, reported and shown again.
    harness.model.dismissTakeover()
    await harness.screenTime.simulateRevocation()
    await harness.model.refresh()
    #expect(await harness.screenTime.settledStatusCallCount == runsBefore + 2)
    #expect(harness.partner.sentTamperEvents.count == 2)
    #expect(harness.model.isTakeoverPresented)
  }

  @Test("Cold start after a known switch-off, access back on in Settings: the glitch does not show M1-NoAccess")
  func coldStartAfterKnownSwitchOffSettlesOnce() async {
    let fake = FakeScreenTimeAdapter(status: .approved)
    await fake.simulateUnsettledReads([.notDetermined])
    let harness = Self.coldStart(fake, knownOffSince: FixedClock().now - 3600)
    await harness.model.launch()
    #expect(harness.model.authorization == .approved)
    #expect(HomeStore(app: harness.model).variant != .noAccess)
    #expect(await fake.settledStatusCallCount == 1)
    #expect(await fake.requestAuthorizationCallCount == 0)
  }

  @Test("Cold start after a known switch-off, still off: one settle run at launch, none later, no second report")
  func coldStartStillOffSettlesOnlyAtLaunch() async {
    let fake = FakeScreenTimeAdapter(status: .denied)
    let harness = Self.coldStart(fake, knownOffSince: FixedClock().now - 3600)
    await harness.model.launch()
    await harness.model.refresh()
    await harness.model.refresh()
    #expect(await fake.settledStatusCallCount == 1)
    #expect(harness.model.authorization == .denied)
    #expect(HomeStore(app: harness.model).variant == .noAccess)
    #expect(harness.partner.sentTamperEvents.isEmpty)
    #expect(Self.restartedStreaks(harness.model) == 0)
  }

  @Test("Background check-in: the heartbeat never carries an unsettled status")
  func backgroundCheckInUsesTheSettledStatus() async throws {
    let harness = await Self.protected()
    let before = harness.partner.sentHeartbeats.count
    await harness.screenTime.simulateUnsettledReads([.notDetermined])
    await harness.model.backgroundCheckIn()
    #expect(harness.partner.sentHeartbeats.count == before + 1)
    let heartbeat = try #require(harness.partner.sentHeartbeats.last)
    #expect(heartbeat.authStatus == .approved)
    #expect(harness.model.authorization == .approved)
    #expect(!harness.model.isTakeoverPresented)
  }

  @Test("Background check-in on a locked phone (snapshot unreadable): the settled status as well")
  func lockedBackgroundCheckInUsesTheSettledStatus() async throws {
    let context = HeartbeatContext(
      deviceID: UUID(), hasPartner: true, enabled: .enabled(in: []), shieldCounts: nil)
    let fake = FakeScreenTimeAdapter(status: .approved)
    await fake.simulateUnsettledReads([.notDetermined])
    let partner = FakePartnerService()
    partner.account = PreviewData.alex
    partner.partnerState = .paired(PreviewData.sam)
    var env = AppEnvironment.fake(screenTime: fake, partner: partner)
    env.storage = ScriptedStateStorage(answer: .unreadable, heartbeatContext: context)
    let model = AppModel(environment: env)
    #expect(model.isStoredStateUnreadable)
    await model.backgroundCheckIn()
    let heartbeat = try #require(partner.sentHeartbeats.last)
    #expect(heartbeat.authStatus == .approved)
  }
}
