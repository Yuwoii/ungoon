import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Issue 08: the T1 DEBUG rows queue a shield "Get help" hand-off (G2) into the fake inbox; Step 1 slice B routes
/// every one of them to X1 · Get help (`AppModel.helpPresentation`).
@MainActor
@Suite("G2 simulated shield hand-offs (T1 DEBUG rows)")
struct ShieldHandoffSimulationTests {
  /// Onboarded and approved with only the given standard modules (slot order decides "first enabled").
  private static func harness(only slots: Set<ModuleSlot>) async -> Harness {
    let clock = FixedClock()
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = true
    snapshot.modules = PreviewData.standardModules(now: clock.now, calendar: clock.calendar)
      .filter { slots.contains($0.id) }
    let harness = Harness(snapshot: snapshot)
    await harness.model.refresh()
    return harness
  }

  @Test(
    "Every level's Get help opens X1 · Get help for that module (X1-Shield-*)",
    arguments: [
      (Level.lockdown, ModuleSlot.gambling, "X1-Shield-Lockdown-Paired"),
      (.commit, .gaming, "X1-Shield-Commit"),
      (.nudge, .social, "X1-Shield-Nudge"),
    ])
  func everyLevelOpensGetHelp(level: Level, slot: ModuleSlot, variant: String) async throws {
    let harness = await Harness.protected()
    harness.model.selectedTab = .settings
    let store = SettingsStore(app: harness.model)
    #expect(store.canSimulateShieldHandoff)
    await store.simulateShieldHandoff(level: level)
    let context = try #require(harness.model.helpPresentation)
    #expect(context.handoff?.slot == slot)
    #expect(GetHelpStore(app: harness.model, context: context).variantID == variant)
    // One cover over whatever tab was showing: the tab is not switched.
    #expect(harness.model.selectedTab == .settings)
    #expect(harness.handoffs.queued.isEmpty)
  }

  @Test("Get help targets the first enabled module when no level is given")
  func firstEnabledModule() async {
    let harness = await Self.harness(only: [.gambling, .porn])
    await SettingsStore(app: harness.model).simulateShieldHandoff()
    #expect(harness.model.helpPresentation?.handoff?.slot == .gambling)
  }

  @Test("The Gambling row targets Gambling even when another module sorts first")
  func gamblingHelpRow() async {
    let harness = await Harness.protected()
    let store = SettingsStore(app: harness.model)
    #expect(store.canSimulateGamblingHelp)
    await store.simulateShieldHandoff(fromGambling: true)
    #expect(harness.model.helpPresentation?.handoff?.slot == .gambling)
  }

  @Test("The Gambling row does nothing without a Gambling module")
  func gamblingHelpNeedsGambling() async {
    let harness = await Self.harness(only: [.social, .gaming])
    let store = SettingsStore(app: harness.model)
    #expect(!store.canSimulateGamblingHelp)
    await store.simulateShieldHandoff(fromGambling: true)
    #expect(harness.model.helpPresentation == nil)
    #expect(harness.handoffs.queued.isEmpty)
  }

  @Test("The same row twice presents twice")
  func sameRowTwice() async {
    let harness = await Harness.protected()
    let store = SettingsStore(app: harness.model)
    await store.simulateShieldHandoff(level: .nudge)
    let first = harness.model.helpPresentation?.id
    await store.simulateShieldHandoff(level: .nudge)
    let second = harness.model.helpPresentation?.id
    #expect(first != nil)
    #expect(second != nil)
    #expect(first != second)
  }

  @Test("A hand-off without a slot (PF-09) opens X1-Shield-Generic")
  func nilSlotOpensGeneric() async throws {
    let harness = await Harness.protected()
    harness.handoffs.queued = [ShieldHandoff(slot: nil, at: harness.model.now)]
    await harness.model.refresh()
    let context = try #require(harness.model.helpPresentation)
    #expect(GetHelpStore(app: harness.model, context: context).variantID == "X1-Shield-Generic")
  }

  @Test("A simulated hand-off has the shield origin, with the module's slot (Step 3 routing)")
  func shieldOrigin() async throws {
    let harness = await Harness.protected()
    await SettingsStore(app: harness.model).simulateShieldHandoff(level: .commit)
    let context = try #require(harness.model.helpPresentation)
    let handoff = try #require(context.handoff)
    #expect(context.origin == .shield(handoff))
    #expect(context.origin.slot == .gaming)
    #expect(context.id == handoff.id)
    let store = GetHelpStore(app: harness.model, context: context)
    #expect(store.helplineModule == .gaming)
  }

  @Test("A nil-slot hand-off gets the generic card and the Home helpline order")
  func nilSlotGenericCard() async throws {
    let harness = await Harness.protected()
    harness.handoffs.queued = [ShieldHandoff(slot: nil, at: harness.model.now)]
    await harness.model.refresh()
    let store = GetHelpStore(
      app: harness.model, context: try #require(harness.model.helpPresentation))
    #expect(store.contextCard == .shield(.generic))
    #expect(store.cardAction == .repick)
    #expect(store.helplineModule == nil)
  }

  @Test("The same module handed off twice, over Get help from Home, presents twice")
  func sameModuleTwiceOverHome() async {
    let harness = await Harness.protected()
    harness.model.openHelp(.home)
    let home = harness.model.helpPresentation?.id
    let store = SettingsStore(app: harness.model)
    await store.simulateShieldHandoff(level: .nudge)
    let first = harness.model.helpPresentation
    await store.simulateShieldHandoff(level: .nudge)
    let second = harness.model.helpPresentation
    #expect(first?.handoff?.slot == .social)
    #expect(second?.handoff?.slot == .social)
    #expect(Set([home, first?.id, second?.id].compactMap { $0 }).count == 3)
  }

  @Test("T1 'Get help' opens the root cover with the Settings origin")
  func settingsGetHelp() async {
    let harness = await Harness.protected()
    SettingsStore(app: harness.model).openHelp()
    #expect(harness.model.helpPresentation?.origin == .settings)
    // T6 presents its own X1 (covers can't stack on the root), also with the Settings origin.
    let takeover = TakeoverStore(app: harness.model)
    takeover.openHelp()
    #expect(takeover.helpContext?.origin == .settings)
  }

  @Test("Routes before any network call while the fake backend hangs")
  func routesWhileBackendHangs() async {
    let harness = await Harness.protected()
    harness.partner.holdsCalls = true
    let store = SettingsStore(app: harness.model)
    let refresh = Task { await store.simulateShieldHandoff(level: .commit) }
    await harness.partner.waitUntilHeld()
    #expect(harness.model.helpPresentation?.handoff?.slot == .gaming)
    harness.partner.releaseHeldCalls()
    await refresh.value
  }

  @Test("No enabled module: nothing is queued or routed")
  func noModules() async {
    let harness = Harness()
    await SettingsStore(app: harness.model).simulateShieldHandoff()
    #expect(harness.handoffs.queued.isEmpty)
    #expect(harness.model.helpPresentation == nil)
  }

  @Test("Build-1 install left mid-onboarding: it is on Home now, so the route is not held")
  func build1MidOnboardingRoutesAtOnce() async {
    let clock = FixedClock()
    var snapshot = DeviceSnapshot()
    snapshot.everApproved = true
    snapshot.modules = PreviewData.standardModules(now: clock.now, calendar: clock.calendar)
    let harness = Harness(snapshot: snapshot)
    #expect(harness.model.onboardingComplete)
    await SettingsStore(app: harness.model).simulateShieldHandoff(level: .nudge)
    #expect(harness.model.helpPresentation?.handoff?.slot == .social)
  }

  @Test("Stale: a hand-off is routed just under 10 min old and ignored from 10 min on")
  func staleCutOff() async {
    let justFresh = await Harness.protected()
    justFresh.handoffs.queued = [
      ShieldHandoff(slot: .gaming, at: justFresh.model.now - (ShieldHandoff.staleAfterSeconds - 1))
    ]
    await justFresh.model.refresh()
    #expect(justFresh.model.helpPresentation?.handoff?.slot == .gaming)

    let stale = await Harness.protected()
    let cutOff = stale.model.now - 10 * 60
    stale.handoffs.queued.append(ShieldHandoff(slot: .gambling, at: cutOff))
    stale.handoffs.queued.append(ShieldHandoff(slot: .gaming, at: cutOff))
    await stale.model.refresh()
    #expect(stale.model.helpPresentation == nil)
    #expect(stale.handoffs.queued.isEmpty)
  }

  @Test("A simulated hand-off left unread for 10 min is dropped by the next refresh")
  func simulatedGoesStale() async {
    let harness = await Harness.protected()
    harness.handoffs.queued = [ShieldHandoff(slot: .social, at: harness.model.now)]
    harness.clock.now += ShieldHandoff.staleAfterSeconds
    await harness.model.refresh()
    #expect(harness.model.helpPresentation == nil)
    #expect(harness.handoffs.queued.isEmpty)
  }

  @Test("A legacy (v1) record without an id decodes and routes")
  func legacyRecord() async throws {
    let harness = await Harness.protected()
    let at = harness.model.now.timeIntervalSinceReferenceDate
    let json = #"[{"slot":"social","kind":"nudgePause","at":\#(at)}]"#
    let records = ShieldHandoffRecord.decodeQueue(Data(json.utf8))
    #expect(records.count == 1)
    harness.handoffs.queued = records.map(ShieldHandoff.init(record:))
    await harness.model.refresh()
    let context = try #require(harness.model.helpPresentation)
    #expect(context.id == records.first?.id)
    #expect(GetHelpStore(app: harness.model, context: context).variantID == "X1-Shield-Nudge")
  }

  @Test("Hand-off v2: id, optional slot, one kind, device-only target, time (D7)")
  func recordShape() {
    let handoff = ShieldHandoff(slot: .gambling, at: FixedClock.reference)
    let labels = Mirror(reflecting: handoff).children.compactMap(\.label)
    #expect(labels == ["id", "slot", "kind", "target", "at"])
    #expect(handoff.kind == .getHelp)
    #expect(handoff.target == nil)
    #expect(ShieldHandoff(slot: .gambling, at: FixedClock.reference).id != handoff.id)
  }
}
