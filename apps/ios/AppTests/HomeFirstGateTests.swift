import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Round 1 Step 2, slice 2B-home-gate: Home variants, the just-in-time Screen Time gate (FL-01b, ON-6) and the
/// add-module flow (kind → level → gate → M3 → apply + self-check).
@MainActor
@Suite("Home first + just-in-time Screen Time (FL-01b)")
struct HomeFirstGateTests {

  // MARK: Fixtures

  /// Onboarded, no modules. `fakeBuild: false` behaves like a Screen Time build (no O2-Fake sheet).
  private static func app(
    status: ScreenTimeAuthorization, response: ScreenTimeAuthorization = .approved,
    everApproved: Bool = false, modules: [Module] = [], awaiting: Set<ModuleSlot>? = nil,
    paired: Bool = false, fakeBuild: Bool = true
  ) -> (model: AppModel, screenTime: FakeScreenTimeAdapter, partner: FakePartnerService) {
    let screenTime = FakeScreenTimeAdapter(status: status, authorizationResponse: response)
    let partner = FakePartnerService()
    if paired {
      partner.account = PreviewData.alex
      partner.partnerState = .paired(PreviewData.sam)
    }
    var env = AppEnvironment.fake(screenTime: screenTime, partner: partner)
    if !fakeBuild { env.fakeScreenTime = nil }
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = everApproved
    snapshot.modules = modules
    snapshot.awaitingAccessSlots = awaiting
    let model = AppModel(environment: env, snapshot: snapshot)
    return (model, screenTime, partner)
  }

  /// Lets queued main-actor work and actor hops run until `condition` holds (bounded).
  private func settle(_ condition: () -> Bool) async {
    for _ in 0..<500 where !condition() { await Task.yield() }
  }

  // MARK: Home variants

  @Test("M1-Start: no modules, supporting nobody, Screen Time never asked")
  func startVariant() async {
    let (model, _, _) = Self.app(status: .notDetermined)
    await model.refresh()
    let home = HomeStore(app: model)
    #expect(home.variant == .start)
    #expect(!home.showsModules)
    #expect(model.isTakeoverPresented == false)
  }

  @Test("M1-Supporter: no modules, partner for someone; friend rows and open requests from P5 data")
  func supporterVariant() async {
    let home = HomeStore(app: PreviewData.model(.supporter))
    #expect(home.variant == .supporter)
    #expect(home.getHelpStyle == .compact)
    await home.load()
    #expect(home.supporterRows.map(\.friend.displayName) == ["Jo", "Kim"])
    #expect(home.supporterRows.first?.lastCheckInText != nil)
    // TA-3: the alert is described, never the phone's timing; with no module on there is no alert (3a).
    #expect(home.supporterRows[0].thresholdText == "You're alerted if there's no check-in for 36 h")
    #expect(home.supporterRows[1].thresholdText == "Kim hasn't turned on any modules yet.")
    #expect(home.openRequests.count == 1)
  }

  @Test("M1-NeedsAccess (amber): a module is saved, Screen Time never approved")
  func needsAccessVariant() async {
    var gambling = Module.withDefaults(.gambling)
    gambling.isEnabled = false
    let (model, _, _) = Self.app(status: .notDetermined, modules: [gambling])
    await model.refresh()
    #expect(HomeStore(app: model).variant == .needsAccess)
    #expect(model.isTakeoverPresented == false)
  }

  @Test("M1-NoAccess (red) only after a revoke; never-approved denial is start or needs access")
  func noAccessOnlyAfterRevoke() async {
    let (never, _, _) = Self.app(status: .denied)
    await never.refresh()
    #expect(HomeStore(app: never).variant == .start)

    let (neverWithModule, _, _) = Self.app(
      status: .denied, modules: [Module.withDefaults(.social)])
    await neverWithModule.refresh()
    #expect(HomeStore(app: neverWithModule).variant == .needsAccess)

    let (revoked, _, _) = Self.app(status: .denied, everApproved: true)
    await revoked.refresh()
    #expect(HomeStore(app: revoked).variant == .noAccess)
  }

  @Test("'+' and Get help show on every variant")
  func addButtonAlwaysVisible() {
    let scenarios: [PreviewData.Scenario] = [
      .start, .supporter, .needsAccess, .revokedStart, .protected, .repaired, .notProtected,
      .needsRepick, .noAccess,
    ]
    var seen = Set<HomeStore.Variant>()
    for scenario in scenarios {
      let home = HomeStore(app: PreviewData.model(scenario))
      seen.insert(home.variant)
      #expect(home.showsAddButton)
    }
    #expect(seen == Set(HomeStore.Variant.allCases))
  }

  @Test("isSupportingSomeone follows the friend list")
  func supportingSomeone() {
    #expect(PreviewData.model(.supporter).isSupportingSomeone)
    #expect(!PreviewData.model(.start).isSupportingSomeone)
  }

  // MARK: Gate

  @Test("Approved: the gate is invisible and the flow goes straight to M3")
  func approvedSkipsPreAlert() async {
    let (model, screenTime, _) = Self.app(status: .approved, everApproved: true)
    await model.refresh()
    let home = HomeStore(app: model)
    #expect(await home.gate.requestJustInTime() == .approved)
    home.addModule()
    #expect(home.flow.screen == .kind)
    home.flow.choose(.social)
    let level = home.flow.levelStore
    #expect(level?.outcome == .setUp)
    await home.flow.levelChosen(level?.proposed ?? .withDefaults(.social))
    #expect(home.flow.screen == .picker)
    #expect(home.gate.preAlertCount == 0)
    #expect(await screenTime.requestAuthorizationCallCount == 0)
    #expect(model.modules[.social] == nil)
  }

  @Test("The pre-alert has exactly one action, and only it asks Apple")
  func preAlertHasOneAction() async {
    let (model, screenTime, _) = Self.app(status: .notDetermined, fakeBuild: false)
    let gate = ScreenTimeAccessGate(app: model)
    #expect(gate.preAlertActions.count == 1)
    let task = Task { await gate.requestJustInTime(moduleName: "Gambling") }
    await settle { gate.phase == .preAlert }
    #expect(gate.variantID == "O2-PreAlert")
    #expect(gate.preAlertTitle.contains("Gambling"))
    #expect(await screenTime.requestAuthorizationCallCount == 0)
    await gate.continueTapped()
    #expect(await task.value == .approved)
    #expect(await screenTime.requestAuthorizationCallCount == 1)
    #expect(model.everApprovedScreenTime)
  }

  @Test("Swiping the pre-alert away returns .cancelled and asks nothing")
  func swipeCancels() async {
    let (model, screenTime, _) = Self.app(status: .notDetermined)
    let gate = ScreenTimeAccessGate(app: model)
    let task = Task { await gate.requestJustInTime() }
    await settle { gate.phase == .preAlert }
    gate.sheetDismissed()
    #expect(await task.value == .cancelled)
    #expect(gate.phase == .idle)
    #expect(await screenTime.requestAuthorizationCallCount == 0)
  }

  @Test("Swipe on the flow's gate sheet: back to Home, nothing saved")
  func flowSwipeSavesNothing() async {
    let (model, _, _) = Self.app(status: .notDetermined)
    let home = HomeStore(app: model)
    home.addModule()
    home.flow.choose(.gaming)
    let proposed = home.flow.levelStore?.proposed ?? .withDefaults(.gaming)
    let task = Task { await home.flow.levelChosen(proposed) }
    await settle { home.gate.phase == .preAlert }
    #expect(home.flow.screen == .access)
    home.flow.screen = nil
    await task.value
    #expect(model.modules.isEmpty)
    #expect(home.flow.screen == nil)
    #expect(home.variant == .start)
  }

  @Test(
    "Denied (fake build, O2-Fake 'Deny'): O3-Denied, then the module is saved disabled as needs access"
  )
  func deniedSavesDisabled() async {
    let (model, _, _) = Self.app(status: .notDetermined, response: .denied)
    let home = HomeStore(app: model)
    home.addModule()
    home.flow.choose(.gambling)
    // Lockdown without a partner: lower to Commit to get past M4-NeedsLockPeriod.
    let task = Task { await home.flow.lowerToCommit() }
    await settle { home.gate.phase == .preAlert }
    await home.gate.continueTapped()
    #expect(home.gate.variantID == "O2-Fake")
    await home.gate.authorization.fakeAnswer(.deny)
    #expect(home.gate.variantID == "O3-Denied")
    // Saved the moment O3-Denied shows (the app may be ended while the user is in Settings).
    #expect(home.gate.phase == .denied)
    #expect(model.modules[.gambling]?.isEnabled == false)
    home.gate.backFromDenied()
    await task.value
    #expect(model.modules[.gambling]?.isEnabled == false)
    #expect(model.modules[.gambling]?.level == .commit)
    #expect(home.flow.screen == nil)
    #expect(home.variant == .needsAccess)
    #expect(!model.everApprovedScreenTime)
  }

  @Test("'Don't Allow' that leaves .notDetermined counts as denied (never branch on .denied alone)")
  func notDeterminedAfterPromptIsDenied() async {
    let (model, screenTime, _) = Self.app(
      status: .notDetermined, response: .notDetermined, fakeBuild: false)
    let gate = ScreenTimeAccessGate(app: model)
    let task = Task { await gate.requestJustInTime() }
    await settle { gate.phase == .preAlert }
    await gate.continueTapped()
    #expect(gate.variantID == "O3-Denied")
    #expect(await screenTime.requestAuthorizationCallCount == 1)
    gate.backFromDenied()
    #expect(await task.value == .denied)
  }

  @Test("Error: O2-Error with 'Back to Home'; nothing saved")
  func errorShowsO2Error() async {
    let (model, screenTime, _) = Self.app(status: .notDetermined, fakeBuild: false)
    await screenTime.setFailNextAuthorizationRequest(.notAuthorized)
    let home = HomeStore(app: model)
    home.addModule()
    home.flow.choose(.social)
    let proposed = home.flow.levelStore?.proposed ?? .withDefaults(.social)
    let task = Task { await home.flow.levelChosen(proposed) }
    await settle { home.gate.phase == .preAlert }
    await home.gate.continueTapped()
    #expect(home.gate.variantID == "O2-Error")
    #expect(home.gate.authorization.phase == .error(.restricted))
    home.gate.backFromError()
    await task.value
    #expect(model.modules.isEmpty)
    #expect(home.flow.screen == nil)
  }

  // MARK: Add-module flow

  @Test("Nothing is saved before targets; Done saves it on, applies it and runs the self-check")
  func savedOnlyAfterTargets() async throws {
    let (model, screenTime, _) = Self.app(status: .approved, everApproved: true)
    await model.refresh()
    let home = HomeStore(app: model)
    home.addModule()
    home.flow.choose(.social)
    await home.flow.levelChosen(home.flow.levelStore?.proposed ?? .withDefaults(.social))
    #expect(home.flow.screen == .picker)
    #expect(model.modules[.social] == nil)

    // Cancel in the picker: still nothing.
    home.flow.pickerCancelled()
    #expect(model.modules[.social] == nil)

    home.addModule()
    home.flow.choose(.social)
    await home.flow.levelChosen(home.flow.levelStore?.proposed ?? .withDefaults(.social))
    var picks = FakeSelection()
    picks.apps = ["App 1", "App 2"]
    await home.flow.picked(PickerSelection(opaque: picks.opaque, counts: picks.counts))
    let saved = try #require(model.modules[.social])
    #expect(saved.isEnabled)
    #expect(saved.targets.counts == picks.counts)
    #expect(home.flow.applyStore?.phase == .protected)
    #expect(await screenTime.applied[.social] != nil)
    #expect(model.lastCheck != nil)
    #expect(home.variant == .protected)
  }

  @Test("Lockdown without a partner offers exactly three choices")
  func lockdownSoloThreeChoices() {
    let (model, _, _) = Self.app(status: .approved, everApproved: true)
    let home = HomeStore(app: model)
    home.addModule()
    home.flow.choose(.gambling)
    let level = home.flow.levelStore
    #expect(level?.variant == .needsLockPeriod)
    #expect(level?.lockPeriodChoices == [.addPartnerFirst, .setLockPeriod, .lowerToCommit])
  }

  @Test("With a partner, Lockdown needs no lock period: the choices are skipped")
  func lockdownWithPartnerSkipsChoices() async {
    let (model, _, _) = Self.app(status: .approved, everApproved: true, paired: true)
    await model.refresh()
    #expect(model.hasPartner)
    let home = HomeStore(app: model)
    home.addModule()
    home.flow.choose(.gambling)
    #expect(home.flow.levelStore?.outcome == .setUp)
    #expect(home.flow.levelStore?.lockPeriodChoices.isEmpty == true)
  }

  @Test("'Add a partner first' saves nothing and opens the Partner tab")
  func addPartnerFirst() {
    let (model, _, _) = Self.app(status: .approved, everApproved: true)
    let home = HomeStore(app: model)
    home.addModule()
    home.flow.choose(.porn)
    home.flow.addPartnerFirst()
    #expect(model.modules.isEmpty)
    #expect(model.selectedTab == .partner)
    #expect(home.flow.screen == nil)
  }

  @Test("'Set a lock period' locks the draft only: M3 next, still nothing saved")
  func setLockPeriodDraft() async throws {
    let (model, _, _) = Self.app(status: .approved, everApproved: true)
    await model.refresh()
    let home = HomeStore(app: model)
    home.addModule()
    home.flow.choose(.gambling)
    home.flow.setLockPeriod()
    #expect(home.flow.screen == .lockPeriod)
    let lock = try #require(home.flow.lockStore)
    #expect(lock.isDraft)
    lock.choice = .days(7)
    #expect(await lock.lock())
    #expect(home.flow.screen == .picker)
    #expect(model.modules.isEmpty)
    #expect(home.flow.draft?.lockPeriod != nil)
    await home.flow.picked(PickerSelection())
    #expect(model.modules[.gambling]?.hasActiveLockPeriod(at: model.now) == true)
  }

  @Test("FirstProtectionApplyStore writes through the adapter only")
  func applyStoreUsesAdapter() async {
    let (model, screenTime, _) = Self.app(status: .approved, everApproved: true)
    await model.refresh()
    var picks = FakeSelection()
    picks.apps = ["App 1"]
    var module = Module.withDefaults(.gaming)
    module.targets = ShieldTargetSet(opaque: picks.opaque, counts: picks.counts)
    let before = await screenTime.applyCount
    let store = FirstProtectionApplyStore(app: model, module: module)
    #expect(store.variantID == "O6-Applying")
    await store.run()
    #expect(await screenTime.applyCount > before)
    #expect(await screenTime.applied[.gaming]?.counts == picks.counts)
    #expect(store.phase == .protected)
    #expect(store.variantID == "O6-Protected")
  }

  @Test(
    "FirstProtectionApplyStore refuses Lockdown without a partner or lock period; nothing saved")
  func applyStoreRefusesLV12() async {
    let (model, screenTime, _) = Self.app(status: .approved, everApproved: true)
    let store = FirstProtectionApplyStore(app: model, module: .withDefaults(.gambling))
    await store.run()
    if case .rejected = store.phase {} else { Issue.record("expected a rejection") }
    #expect(model.modules.isEmpty)
    #expect(await screenTime.applyCount == 0)
  }

  @Test("'Allow…' on M1-NeedsAccess resumes the waiting module in M3 once approved")
  func allowResumesWaitingModule() async {
    var social = Module.withDefaults(.social)
    social.isEnabled = false
    let (model, _, _) = Self.app(status: .notDetermined, modules: [social], awaiting: [.social])
    let home = HomeStore(app: model)
    #expect(home.variant == .needsAccess)
    let task = Task { await home.allowAccess() }
    await settle { home.gate.phase == .preAlert }
    await home.gate.continueTapped()
    await home.gate.authorization.fakeAnswer(.approve)
    await task.value
    #expect(home.flow.screen == .picker)
    #expect(home.flow.draft?.id == .social)
    var picks = FakeSelection()
    picks.apps = ["App 3"]
    await home.flow.picked(PickerSelection(opaque: picks.opaque, counts: picks.counts))
    #expect(home.flow.applyStore?.phase == .protected)
    #expect(model.modules[.social]?.isEnabled == true)
    #expect(home.variant == .protected)
    #expect(model.awaitingAccess.isEmpty, "set up: no longer waiting")
    #expect(model.snapshot.awaitingAccessSlots == nil)
  }

  @Test(
    "A build-1 module that is off with nothing picked is not 'waiting': no O3-Resume, 'Allow…' opens no picker"
  )
  func build1DisabledEmptyModuleIsNotWaiting() async {
    // Build 1's AddModuleStore saved a Lockdown module without a partner off, with no picks (LV-12).
    var gambling = Module.withDefaults(.gambling)
    gambling.level = .lockdown
    gambling.isEnabled = false
    let (model, _, _) = Self.app(status: .approved, everApproved: true, modules: [gambling])
    await model.refresh()
    let home = HomeStore(app: model)
    #expect(model.awaitingAccess.isEmpty)
    #expect(home.flow.waitingModule == nil)
    #expect(home.resumeModule == nil)

    let (neverApproved, _, _) = Self.app(status: .notDetermined, modules: [gambling])
    let allowHome = HomeStore(app: neverApproved)
    #expect(allowHome.variant == .needsAccess)
    let task = Task { await allowHome.allowAccess() }
    await settle { allowHome.gate.phase == .preAlert }
    await allowHome.gate.continueTapped()
    await allowHome.gate.authorization.fakeAnswer(.approve)
    await task.value
    #expect(allowHome.flow.screen == nil, "no waiting module: the picker is not opened for it")
    #expect(allowHome.resumeModule == nil)
  }

  @Test("A waiting module that is deleted stops waiting")
  func deletedWaitingModuleStopsWaiting() async {
    var social = Module.withDefaults(.social)
    social.isEnabled = false
    let (model, _, _) = Self.app(
      status: .approved, everApproved: true, modules: [social], awaiting: [.social])
    await model.refresh()
    #expect(HomeStore(app: model).resumeModule?.id == .social)
    await model.deleteModule(.social)
    #expect(model.awaitingAccess.isEmpty)
    #expect(HomeStore(app: model).resumeModule == nil)
  }

  @Test(
    "Access allowed in Settings after 'Back to Home': Home offers O3-Resume, then M3 for the waiting module"
  )
  func resumeOfferAfterSettings() async {
    var social = Module.withDefaults(.social)
    social.isEnabled = false
    let (model, screenTime, _) = Self.app(status: .denied, modules: [social], awaiting: [.social])
    await model.refresh()
    let home = HomeStore(app: model)
    #expect(home.variant == .needsAccess)
    #expect(home.resumeModule == nil)
    await screenTime.simulateApprovalInSettings()
    await model.refresh()
    #expect(home.resumeModule?.id == .social)
    #expect(home.resumeModuleName == "Social")
    await home.resumeWaitingModule()
    #expect(home.gate.preAlertCount == 0, "access is on: no pre-alert")
    #expect(home.flow.screen == .picker)
    #expect(home.resumeModule == nil, "no offer while the flow is open")
    var picks = FakeSelection()
    picks.apps = ["App 2"]
    await home.flow.picked(PickerSelection(opaque: picks.opaque, counts: picks.counts))
    #expect(model.modules[.social]?.isEnabled == true)
    home.flow.finish()
    #expect(home.resumeModule == nil)
  }

  // MARK: Persisted state

  @Test("everApprovedScreenTime is set by the first approval and persisted")
  func everApprovedPersisted() async throws {
    let (model, _, _) = Self.app(status: .notDetermined)
    #expect(!model.everApprovedScreenTime)
    _ = try await model.requestAuthorization()
    #expect(model.everApprovedScreenTime)
    #expect(model.snapshot.everApproved)
  }

  @Test("firstRunIntent is stored with onboarding and survives a relaunch")
  func firstRunIntentRoundTrip() throws {
    let (model, _, _) = Self.app(status: .notDetermined)
    #expect(model.firstRunIntent == .unknown)
    model.completeOnboarding(intent: .cutBack)
    let data = try JSONEncoder().encode(model.snapshot)
    let decoded = try JSONDecoder().decode(DeviceSnapshot.self, from: data)
    #expect(decoded.firstRunIntent == .cutBack)
    let relaunched = AppModel(environment: AppEnvironment.fake(), snapshot: decoded)
    #expect(relaunched.firstRunIntent == .cutBack)
  }

  @Test("An old snapshot (no firstRunIntent) decodes; unknown values read as .unknown")
  func oldSnapshotDecodes() throws {
    var old = DeviceSnapshot()
    old.onboardingComplete = true
    old.everApproved = true
    var object = try #require(
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
    object["firstRunIntent"] = nil
    let decoded = try JSONDecoder().decode(
      DeviceSnapshot.self, from: try JSONSerialization.data(withJSONObject: object))
    #expect(decoded.firstRunIntent == nil)
    let model = AppModel(environment: AppEnvironment.fake(), snapshot: decoded)
    #expect(model.firstRunIntent == .unknown)
    #expect(model.everApprovedScreenTime)

    object["firstRunIntent"] = "somethingFromANewerBuild"
    let newer = try JSONDecoder().decode(
      DeviceSnapshot.self, from: try JSONSerialization.data(withJSONObject: object))
    #expect(newer.firstRunIntent == .unknown)
  }
}
