import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Round 1 Step 2, slice 2B-onboarding: the first run is O1 (two pages) → Home (FL-01, decision 1 = B), with no
/// Screen Time request (ON-1); O7 has one button; build-1 installs stuck in the old funnel land on Home.
@MainActor
@Suite("First run: two intro pages, then Home (FL-01)")
struct FirstRunTests {

  /// A fresh install: nothing stored, Screen Time not asked, notifications undetermined.
  private static func fresh(
    notifications: FakeNotificationPermissionClient = FakeNotificationPermissionClient()
  ) -> (model: AppModel, screenTime: FakeScreenTimeAdapter) {
    let screenTime = FakeScreenTimeAdapter(status: .notDetermined)
    let env = AppEnvironment.fake(screenTime: screenTime, notifications: notifications)
    return (AppModel(environment: env, snapshot: DeviceSnapshot()), screenTime)
  }

  /// Lets queued main-actor work and actor hops run until `condition` holds (bounded).
  private func settle(_ condition: () -> Bool) async {
    for _ in 0..<500 where !condition() { await Task.yield() }
  }

  // MARK: O1

  @Test("O1 has two pages; 'Next' then 'Continue' ends on Home")
  func twoIntroPages() async {
    let (model, _) = Self.fresh()
    await model.launch()
    let store = OnboardingStore(app: model)
    #expect(OnboardingStore.pageCount == 2)
    #expect(store.step == .explainer(page: 0))
    #expect(store.variantID == "O1-Page1")
    #expect(!store.isLastPage)

    store.next()
    #expect(store.step == .explainer(page: 1))
    #expect(store.variantID == "O1-Page2")
    #expect(store.isLastPage)
    #expect(!model.onboardingComplete, "page 2 is still the intro")

    store.next()
    #expect(model.onboardingComplete)
    #expect(model.firstRunIntent == .cutBack)
    #expect(model.selectedTab == .home)
  }

  @Test("Every exit (finish, skip, supporter entry) sets onboardingComplete and firstRunIntent")
  func everyExitCompletes() {
    let cases: [(OnboardingStore.Exit, FirstRunIntent)] = [
      (.finished, .cutBack), (.skipped, .skipped), (.supporter, .support),
    ]
    for (exit, intent) in cases {
      let (model, _) = Self.fresh()
      model.selectedTab = .settings
      OnboardingStore(app: model).finishIntro(exit)
      #expect(model.onboardingComplete)
      #expect(model.firstRunIntent == intent)
      #expect(model.selectedTab == .home)
      #expect(model.snapshot.onboardingComplete)
      #expect(model.snapshot.firstRunIntent == intent)
    }
  }

  @Test("'Skip' on page 1 goes straight to Home (no honesty page to land on any more)")
  func skipEndsTheIntro() {
    let (model, _) = Self.fresh()
    let store = OnboardingStore(app: model)
    store.skip()
    #expect(model.onboardingComplete)
    #expect(model.firstRunIntent == .skipped)
  }

  @Test("ON-1: the first run makes no Screen Time request and lands on M1-Start")
  func noAuthorizationRequestOnFirstRun() async {
    let (model, screenTime) = Self.fresh()
    await model.launch()
    let store = OnboardingStore(app: model)
    store.next()
    store.next()
    await model.refresh()
    #expect(await screenTime.requestAuthorizationCallCount == 0)
    #expect(model.authorization == .notDetermined)
    #expect(!model.everApprovedScreenTime)
    #expect(!model.isTakeoverPresented)
    #expect(model.prePrompt == nil, "no notification ask on the first run either")
    #expect(HomeStore(app: model).variant == .start)
  }

  // MARK: O7

  @Test("O7 has exactly one action, 'Continue', for every trigger; it asks for notifications")
  func prePromptHasOneAction() async {
    let notifications = FakeNotificationPermissionClient(current: .notDetermined)
    let (model, _) = Self.fresh(notifications: notifications)
    for trigger in PrePromptTrigger.allCases {
      let store = PrePromptStore(trigger: trigger, app: model)
      #expect(store.actions == ["Continue"], "\(trigger)")
      #expect(!store.title.isEmpty)
      #expect(!store.message.isEmpty)
    }
    await PrePromptStore(trigger: .pairing, app: model).continueTapped()
    #expect(notifications.requestCount == 1)
  }

  @Test("O7-Partner on the supporter path shares the once-only record with O7-Partner")
  func supporterSharesPartnerRecord() async {
    let (model, _) = Self.fresh()
    await model.refreshNotifications()
    model.offerPrePrompt(.supporter)
    #expect(model.prePrompt == .supporter)
    #expect(PrePromptTrigger.supporter.variantID == "O7-Partner")
    #expect(model.snapshot.shownPrePrompts == ["partner"])
    model.prePrompt = nil
    model.offerPrePrompt(.partner)
    #expect(model.prePrompt == nil, "asked once per reason (ON-7)")
  }

  // MARK: Build 1 → Round 1

  /// A build-1 snapshot as JSON: `onboardingComplete` false plus the progress the old funnel had saved.
  private static func build1Snapshot(
    _ edit: (inout [String: Any]) -> Void
  ) throws -> DeviceSnapshot {
    var object = try #require(
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(DeviceSnapshot()))
        as? [String: Any])
    object["onboardingComplete"] = false
    object["firstRunIntent"] = nil
    edit(&object)
    return try JSONDecoder().decode(
      DeviceSnapshot.self, from: try JSONSerialization.data(withJSONObject: object))
  }

  @Test("A build-1 snapshot stuck mid-onboarding decodes and lands on Home")
  func build1MidOnboardingMigrates() async throws {
    let clock = FixedClock()
    let modules = try JSONSerialization.jsonObject(
      with: JSONEncoder().encode(
        PreviewData.standardModules(now: clock.now, calendar: clock.calendar)))
    // Closed on O6 in build 1: approved, modules saved, O7-ShieldHandoff already recorded as shown.
    let snapshot = try Self.build1Snapshot { object in
      object["everApproved"] = true
      object["modules"] = modules
      object["shownPrePrompts"] = ["shieldHandoff", "pairing"]
    }
    #expect(!snapshot.onboardingComplete)
    let model = AppModel(environment: AppEnvironment.fake(clock: clock), snapshot: snapshot)
    #expect(model.onboardingComplete)
    #expect(model.firstRunIntent == .unknown)
    #expect(model.moduleList.count == 4)
    #expect(model.snapshot.onboardingComplete, "saved as finished from now on")
    // The retired trigger is dropped; the known one is still remembered.
    #expect(model.snapshot.shownPrePrompts == ["pairing"])
  }

  @Test(
    "Build 1 after O2 only (approved, nothing else) or after 'Don't Allow' with modules also lands on Home"
  )
  func build1EarlierStepsMigrate() throws {
    let approvedOnly = try Self.build1Snapshot { $0["everApproved"] = true }
    #expect(AppModel(environment: AppEnvironment.fake(), snapshot: approvedOnly).onboardingComplete)

    let clock = FixedClock()
    var off = Module.withDefaults(.social)
    off.isEnabled = false
    let modules = try JSONSerialization.jsonObject(with: JSONEncoder().encode([off]))
    let deniedWithModules = try Self.build1Snapshot { $0["modules"] = modules }
    let model = AppModel(
      environment: AppEnvironment.fake(clock: clock), snapshot: deniedWithModules)
    #expect(model.onboardingComplete)

    let whyOnly = try Self.build1Snapshot { $0["whyNote"] = "Evenings back." }
    #expect(AppModel(environment: AppEnvironment.fake(), snapshot: whyOnly).onboardingComplete)
  }

  @Test("A snapshot with no progress (closed on O1) still shows the intro")
  func noProgressKeepsTheIntro() throws {
    let snapshot = try Self.build1Snapshot { _ in }
    #expect(!AppModel(environment: AppEnvironment.fake(), snapshot: snapshot).onboardingComplete)
    #expect(!AppModel.leftBuild1OnboardingMidway(snapshot))
  }

  // MARK: O3-Resume

  @Test(
    "O3-Resume: access turned on in Settings while O3-Denied is up continues the waiting module in M3"
  )
  func resumeAfterSettings() async {
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    let screenTime = FakeScreenTimeAdapter(status: .notDetermined, authorizationResponse: .denied)
    let model = AppModel(
      environment: AppEnvironment.fake(screenTime: screenTime), snapshot: snapshot)
    let home = HomeStore(app: model)
    home.addModule()
    home.flow.choose(.social)
    let proposed = home.flow.levelStore?.proposed ?? .withDefaults(.social)
    let task = Task { await home.flow.levelChosen(proposed) }
    await settle { home.gate.phase == .preAlert }
    await home.gate.continueTapped()
    await home.gate.authorization.fakeAnswer(.deny)
    #expect(home.gate.variantID == "O3-Denied")
    #expect(model.modules[.social]?.isEnabled == false, "saved as needs access as soon as O3 shows")

    // Still denied on return: O3-Denied stays.
    await home.gate.recheckAccess()
    #expect(home.gate.variantID == "O3-Denied")

    await screenTime.simulateApprovalInSettings()
    await home.gate.recheckAccess()
    #expect(home.gate.variantID == "O3-Resume")
    #expect(model.everApprovedScreenTime)
    #expect(home.gate.resumeContinueTitle == "Continue with Social")
    #expect(home.gate.resumeBody.contains("Social"))
    home.gate.resumeSetup()
    await task.value
    #expect(home.flow.screen == .picker)
    #expect(home.flow.draft?.id == .social)
    #expect(model.modules[.social]?.isEnabled == false, "still waiting until targets are picked")
    var picks = FakeSelection()
    picks.apps = ["App 1"]
    await home.flow.picked(PickerSelection(opaque: picks.opaque, counts: picks.counts))
    #expect(model.modules[.social]?.isEnabled == true)
  }

  @Test(
    "O3-Resume 'Not now' or swipe: back to Home, the module stays saved disabled and Home offers to continue"
  )
  func resumeNotNowKeepsModule() async {
    for swipe in [false, true] {
      var snapshot = DeviceSnapshot()
      snapshot.onboardingComplete = true
      let screenTime = FakeScreenTimeAdapter(status: .notDetermined, authorizationResponse: .denied)
      let model = AppModel(
        environment: AppEnvironment.fake(screenTime: screenTime), snapshot: snapshot)
      let home = HomeStore(app: model)
      home.addModule()
      home.flow.choose(.social)
      let proposed = home.flow.levelStore?.proposed ?? .withDefaults(.social)
      let task = Task { await home.flow.levelChosen(proposed) }
      await settle { home.gate.phase == .preAlert }
      await home.gate.continueTapped()
      await home.gate.authorization.fakeAnswer(.deny)
      await screenTime.simulateApprovalInSettings()
      await home.gate.recheckAccess()
      #expect(home.gate.phase == .resumed)
      if swipe { home.flow.screen = nil } else { home.gate.notNow() }
      await task.value
      #expect(home.flow.screen == nil)
      #expect(model.modules[.social]?.isEnabled == false)
      #expect(home.resumeModule?.id == .social)
    }
  }
}
