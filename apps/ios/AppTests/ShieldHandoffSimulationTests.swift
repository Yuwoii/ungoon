import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Issue 08: the T1 DEBUG rows queue a shield button hand-off (S5) into the fake inbox.
@MainActor
@Suite("S5 simulated shield hand-offs (T1 DEBUG rows)")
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

  @Test("Help targets the first enabled module: X1 when that is not Gambling")
  func helpOpensSOS() async {
    let harness = await Harness.protected()
    let store = SettingsStore(app: harness.model)
    #expect(store.canSimulateShieldHandoff)
    await store.simulateShieldHandoff(kind: .help)
    #expect(harness.model.sosPresentation?.fromGambling == false)
    #expect(harness.model.handoffSlot == nil)
    #expect(harness.handoffs.queued.isEmpty)
  }

  @Test("Help opens X1-Gambling when the first enabled module is Gambling")
  func helpFromFirstGamblingModule() async {
    let harness = await Self.harness(only: [.gambling, .porn])
    await SettingsStore(app: harness.model).simulateShieldHandoff(kind: .help)
    #expect(harness.model.sosPresentation?.fromGambling == true)
  }

  @Test("The Gambling Help row targets Gambling even when another module sorts first")
  func gamblingHelpRow() async {
    let harness = await Harness.protected()
    let store = SettingsStore(app: harness.model)
    #expect(store.canSimulateGamblingHelp)
    await store.simulateShieldHandoff(kind: .help, fromGambling: true)
    #expect(harness.model.sosPresentation?.fromGambling == true)
    #expect(harness.model.handoffSlot == nil)
  }

  @Test("The Gambling Help row does nothing without a Gambling module")
  func gamblingHelpNeedsGambling() async {
    let harness = await Self.harness(only: [.social, .gaming])
    let store = SettingsStore(app: harness.model)
    #expect(!store.canSimulateGamblingHelp)
    await store.simulateShieldHandoff(kind: .help, fromGambling: true)
    #expect(harness.model.sosPresentation == nil)
    #expect(harness.handoffs.queued.isEmpty)
  }

  @Test(
    "Commit reason and Nudge pause open the first enabled module's M2 on Home",
    arguments: [ShieldHandoff.Kind.commitReason, .nudgePause])
  func reasonAndPauseOpenModule(kind: ShieldHandoff.Kind) async {
    let harness = await Self.harness(only: [.gaming, .gambling])
    harness.model.selectedTab = .settings
    await SettingsStore(app: harness.model).simulateShieldHandoff(kind: kind)
    #expect(harness.model.selectedTab == .home)
    #expect(harness.model.handoffSlot == .gaming)
    #expect(HomeStore(app: harness.model).handoffDetail?.slot == .gaming)
    #expect(harness.model.sosPresentation == nil)
    #expect(harness.handoffs.queued.isEmpty)
  }

  @Test("No enabled module: nothing is queued or routed")
  func noModules() async {
    let harness = Harness()
    await SettingsStore(app: harness.model).simulateShieldHandoff(kind: .help)
    #expect(harness.handoffs.queued.isEmpty)
    #expect(harness.model.sosPresentation == nil)
    #expect(harness.model.handoffSlot == nil)
  }

  @Test("S5-Stale: a hand-off is routed just under 10 min old and ignored from 10 min on")
  func staleCutOff() async {
    let justFresh = await Harness.protected()
    justFresh.handoffs.queued = [
      ShieldHandoff(
        slot: .gaming, kind: .commitReason,
        at: justFresh.model.now - (ShieldHandoff.staleAfterSeconds - 1))
    ]
    await justFresh.model.refresh()
    #expect(justFresh.model.handoffSlot == .gaming)

    let stale = await Harness.protected()
    let cutOff = stale.model.now - 10 * 60
    stale.handoffs.queued.append(ShieldHandoff(slot: .gambling, kind: .help, at: cutOff))
    stale.handoffs.queued.append(ShieldHandoff(slot: .gaming, kind: .commitReason, at: cutOff))
    await stale.model.refresh()
    #expect(stale.model.handoffSlot == nil)
    #expect(stale.model.sosPresentation == nil)
    #expect(stale.handoffs.queued.isEmpty)
  }

  @Test("A simulated hand-off left unread for 10 min is dropped by the next refresh")
  func simulatedGoesStale() async {
    let harness = await Harness.protected()
    harness.handoffs.queued = [
      ShieldHandoff(slot: .social, kind: .nudgePause, at: harness.model.now)
    ]
    harness.clock.now += ShieldHandoff.staleAfterSeconds
    await harness.model.refresh()
    #expect(harness.model.handoffSlot == nil)
    #expect(harness.handoffs.queued.isEmpty)
  }

  @Test("The hand-off carries slot, kind and time only (D7)")
  func carriesNoIdentity() {
    let handoff = ShieldHandoff(slot: .gambling, kind: .help, at: FixedClock.reference)
    let labels = Mirror(reflecting: handoff).children.compactMap(\.label)
    #expect(labels == ["slot", "kind", "at"])
  }
}
