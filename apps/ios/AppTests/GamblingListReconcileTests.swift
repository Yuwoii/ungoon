import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Round 1 Step 4 review fix (WB-2, WB-3): an install whose `ungoon.web` plan was written with an older gambling list
/// (TestFlight 1 shipped an empty one) gets the new list on the next foreground, without any module edit. The
/// self-check cannot see this (the store still holds a policy), so `reconcileWebPlan` runs before it.
@MainActor
@Suite("Gambling list update reaches ungoon.web (reconcileWebPlan)")
struct GamblingListReconcileTests {
  static let list = (1...45).map { "casino\($0).example" }

  private static func app(_ modules: [Module], screenTime: FakeScreenTimeAdapter) async -> AppModel
  {
    var env = AppEnvironment.fake(screenTime: screenTime, partner: FakePartnerService())
    env.fakeScreenTime = nil
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = true
    snapshot.modules = modules
    let model = AppModel(environment: env, snapshot: snapshot)
    await model.refresh()
    return model
  }

  private static func module(_ slot: ModuleSlot, own: Set<String> = []) -> Module {
    var picks = FakeSelection()
    picks.apps = ["App 1"]
    var module = Module.withDefaults(slot)
    module.targets = ShieldTargetSet(opaque: picks.opaque, counts: picks.counts)
    module.webFilter.customDomains = own
    return module
  }

  @Test(
    "Porn + Gambling written with the empty build-1 list: the 40 domains arrive after refresh()")
  func emptyListInstallGetsTheList() async throws {
    let screenTime = FakeScreenTimeAdapter(status: .approved, gamblingDomains: [])
    let model = await Self.app(
      [Self.module(.porn), Self.module(.gambling)], screenTime: screenTime)
    #expect(await screenTime.webPlan == .auto(extraDomains: []))
    let appliesBefore = await screenTime.applyCount

    await screenTime.simulateGamblingListUpdate(domains: Self.list, version: 1)
    await model.refresh()

    let plan = await screenTime.webPlan
    #expect(plan.domains == Set(Self.list.prefix(WebFilterPlanner.gamblingDomainCap)))
    if case .auto = plan {} else { Issue.record("adult filter must stay on: \(plan)") }
    #expect(await screenTime.appliedGamblingListVersion == 1)
    // Only the shared web store was re-written: no per-slot shield was re-applied.
    #expect(await screenTime.applyCount == appliesBefore)
  }

  @Test("Gambling with own sites (.specific): own sites stay, the list is added")
  func ownSitesKept() async throws {
    let screenTime = FakeScreenTimeAdapter(status: .approved, gamblingDomains: [])
    let model = await Self.app(
      [Self.module(.gambling, own: ["mine.example"])], screenTime: screenTime)
    #expect(await screenTime.webPlan == .specific(domains: ["mine.example"]))

    await screenTime.simulateGamblingListUpdate(domains: Self.list, version: 2)
    await model.refresh()
    let domains = await screenTime.webPlan.domains
    #expect(domains.contains("mine.example"))
    #expect(domains.count == WebFilterPlanner.gamblingDomainCap + 1)
  }

  @Test("Same version, or no module using the list: nothing is re-written")
  func noRewriteWithoutReason() async throws {
    let screenTime = FakeScreenTimeAdapter(
      status: .approved, gamblingDomains: Self.list, gamblingListVersion: 1)
    let model = await Self.app([Self.module(.porn)], screenTime: screenTime)
    #expect(await screenTime.webPlan == .auto(extraDomains: []))
    await screenTime.simulateGamblingListUpdate(domains: Self.list, version: 2)
    await model.refresh()
    // Porn only: the list is not part of the plan, so the version change is irrelevant.
    #expect(await screenTime.webPlan == .auto(extraDomains: []))
    #expect(await screenTime.appliedGamblingListVersion == 1)
  }

  @Test("An unreadable bundled list (nil version) never replaces a working one")
  func unreadableListKeepsTheOldPlan() async throws {
    let screenTime = FakeScreenTimeAdapter(
      status: .approved, gamblingDomains: Self.list, gamblingListVersion: 1)
    let model = await Self.app([Self.module(.gambling)], screenTime: screenTime)
    let before = await screenTime.webPlan
    await screenTime.simulateGamblingListUpdate(domains: [], version: nil)
    await model.refresh()
    #expect(await screenTime.webPlan == before)
  }
}
