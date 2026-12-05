import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// One Simulator install: the files the Phase 0 fakes and the app keep, and a way to "relaunch" on them.
@MainActor
struct SimulatedInstall {
  let directory: URL
  let clock = FixedClock()

  init() throws { directory = try scratchDirectory() }

  struct Launch {
    let model: AppModel
    let fake: FakeScreenTimeAdapter
    let partner: FakePartnerService
  }

  /// A cold start: fresh objects, same files (what `AppEnvironment.live()` builds, with a fixed clock).
  func launch() -> Launch {
    let adapter = PersistingFakeScreenTimeAdapter(
      file: FakeStateFile(location: directory.appending(path: "screen-time.json")))
    let partner = FakePartnerService(
      sessionFile: FakeStateFile(location: directory.appending(path: "partner.json")))
    var env = AppEnvironment.fake(
      screenTime: adapter.fake, partner: partner,
      notifications: FakeNotificationPermissionClient(current: .allowed), clock: clock)
    env.screenTime = adapter
    env.storage = FileLocalStateStorage(url: directory.appending(path: "state.json"))
    return Launch(model: AppModel(environment: env), fake: adapter.fake, partner: partner)
  }

  /// The intro (FL-01, no Screen Time request), then protection from Home (FL-01b): approve, four standard
  /// modules, shields applied.
  func onboard(_ model: AppModel) async throws {
    OnboardingStore(app: model).finishIntro()
    #expect(await model.env.fakeScreenTime?.requestAuthorizationCallCount == 0)
    #expect(try await model.requestAuthorization() == .approved)
    model.setUpModules(PreviewData.standardModules(now: clock.now, calendar: clock.calendar))
    #expect(await model.applyShields().count == 4)
    await model.refresh()
    #expect(model.activeRepairNotice == nil)
  }
}

@MainActor
@Suite("Phase 0 fakes keep their state across a relaunch")
struct FakeRelaunchTests {
  @Test("First launch: Screen Time is not asked yet")
  func firstLaunch() async throws {
    let install = try SimulatedInstall()
    let first = install.launch()
    await first.model.launch()
    #expect(first.model.authorization == .notDetermined)
    #expect(!first.model.isTakeoverPresented)
  }

  @Test("After the intro a relaunch opens Home (M1-Start), still without a Screen Time request")
  func relaunchAfterIntro() async throws {
    let install = try SimulatedInstall()
    let first = install.launch()
    await first.model.launch()
    let intro = OnboardingStore(app: first.model)
    intro.next()
    intro.next()
    #expect(first.model.onboardingComplete)

    let second = install.launch()
    await second.model.launch()
    #expect(second.model.onboardingComplete)
    #expect(second.model.firstRunIntent == .cutBack)
    #expect(HomeStore(app: second.model).variant == .start)
    #expect(await second.fake.requestAuthorizationCallCount == 0)
    #expect(second.model.authorization == .notDetermined)
  }

  @Test("A cold start after onboarding is not a revocation: no T6, no streak reset, no repair")
  func relaunchKeepsAuthorisationAndShields() async throws {
    let install = try SimulatedInstall()
    let first = install.launch()
    try await install.onboard(first.model)
    #expect(await first.fake.appliedShields().count == 4)

    let second = install.launch()
    await second.model.launch()
    #expect(second.model.authorization == .approved)
    #expect(!second.model.isTakeoverPresented)
    #expect(second.model.activeRepairNotice == nil)
    #expect(second.model.repairsInCurrentMonth == 0)
    #expect(await second.fake.appliedShields().count == 4)
    for module in second.model.moduleList {
      #expect(second.model.protection(for: module) == .protected)
      #expect(!second.model.runtime(for: module.id).usage.authorizationRevoked)
    }
  }

  @Test("A revocation is still detected (T6, tamper report, ST-5) and survives a relaunch")
  func revocationSurvivesRelaunch() async throws {
    let install = try SimulatedInstall()
    let first = install.launch()
    try await install.onboard(first.model)
    first.partner.account = PreviewData.alex
    first.partner.partnerState = .paired(PreviewData.sam)
    await first.model.refresh()

    // T1 "Simulate: Screen Time revoked".
    await SettingsStore(app: first.model).simulateRevocation()
    #expect(first.model.isTakeoverPresented)
    #expect(first.model.takeoverPhase == .revoked)
    #expect(first.partner.sentTamperEvents.map(\.kind) == [.authRevoked])
    #expect(first.model.runtime(for: .gaming).usage.authorizationRevoked)

    let second = install.launch()
    await second.model.launch()
    #expect(second.model.authorization == .denied)
    #expect(await second.fake.appliedShields().isEmpty)
    #expect(second.model.runtime(for: .gaming).usage.authorizationRevoked)
    // Reported once, not again on the next launch.
    #expect(second.partner.sentTamperEvents.isEmpty)

    // T6 "Turn back on" → and that survives the next relaunch too.
    await second.model.restoreProtection()
    #expect(second.model.takeoverPhase == .restored)
    let third = install.launch()
    await third.model.launch()
    #expect(third.model.authorization == .approved)
    #expect(!third.model.isTakeoverPresented)
    #expect(await third.fake.appliedShields().count == 4)
  }

  @Test("A silently dropped shield stays dropped across a relaunch and is repaired there (TA-5)")
  func silentDropSurvivesRelaunch() async throws {
    let install = try SimulatedInstall()
    let first = install.launch()
    try await install.onboard(first.model)
    await first.fake.simulateSilentDrop(.gaming)
    // What the adapter is asked on the way to the background.
    _ = await first.model.env.screenTime.appliedShields()

    let second = install.launch()
    #expect(await second.model.env.screenTime.appliedShields()[.gaming] == nil)
    await second.model.launch()
    #expect(second.model.activeRepairNotice?.slots == [.gaming])
    #expect(await second.fake.appliedShields().count == 4)
  }

  @Test("O2-Fake Deny is remembered as denied, not as a revocation")
  func denialSurvivesRelaunch() async throws {
    let install = try SimulatedInstall()
    let first = install.launch()
    await first.fake.setAuthorizationResponse(.denied)
    #expect(try await first.model.requestAuthorization() == .denied)

    let second = install.launch()
    await second.model.launch()
    #expect(second.model.authorization == .denied)
    #expect(!second.model.isTakeoverPresented)
  }

  @Test("The fake account, a pending invite and a pairing survive a relaunch; sign-out does too")
  func partnerSessionSurvivesRelaunch() async throws {
    let install = try SimulatedInstall()
    let first = install.launch()
    _ = try await first.partner.setDisplayName("Robin")
    let invite = try await first.partner.createInvite()

    let second = install.launch()
    await second.model.launch()
    #expect(second.model.account?.displayName == "Robin")
    #expect(second.model.myPartner == .invitePending(invite))

    // T1 "Simulate: invite accepted".
    await SettingsStore(app: second.model).simulateInviteAccepted()
    let third = install.launch()
    await third.model.launch()
    #expect(third.model.partnerName == "Sam")

    await third.model.signOutAndForget()
    let fourth = install.launch()
    await fourth.model.launch()
    #expect(fourth.model.account == nil)
  }

  @Test("Previews and tests keep nothing on disk")
  func plainFakesDoNotPersist() async throws {
    let partner = FakePartnerService()
    _ = try await partner.setDisplayName("Robin")
    #expect(await FakePartnerService().currentAccount() == nil)
  }
}
