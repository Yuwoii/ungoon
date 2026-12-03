import Foundation
import Testing

@testable import UngoonCore

@Suite("TA-5 shield self-check, NFR-6 fake adapter")
struct SelfCheckAndAdapterTests {
  let modules = [TS.module(.social), TS.module(.gambling, lock: TS.lock(days: 7))]

  func expected(
    _ modules: [Module]? = nil, runtimes: [ModuleSlot: ModuleRuntime] = [:], now: Date = TS.now
  )
    -> [ModuleSlot: ExpectedShield]
  {
    ShieldSelfCheck.expectedShields(
      modules: modules ?? self.modules, runtimes: runtimes, now: now, calendar: TS.cal)
  }

  func applied(_ modules: [Module]) -> [ModuleSlot: AppliedShield] {
    Dictionary(
      uniqueKeysWithValues: modules.map {
        (
          $0.id,
          AppliedShield(
            slot: $0.id, counts: $0.targets.counts, webFilterApplied: $0.webFilter.isActive)
        )
      })
  }

  @Test func healthyWhenEverythingMatches() {
    let report = ShieldSelfCheck.check(
      expected: expected(), applied: applied(modules), authorization: .approved)
    #expect(report.isHealthy)
    #expect(report.discrepancyCount == 0)
  }

  @Test func detectsMissingUnexpectedAndMismatches() {
    var shields = applied(modules)
    shields.removeValue(forKey: .social)
    shields[.gambling]?.counts.applications = 1
    shields[.gambling]?.webFilterApplied = false
    shields[.porn] = AppliedShield(slot: .porn, counts: .zero, webFilterApplied: true)
    let report = ShieldSelfCheck.check(
      expected: expected(), applied: shields, authorization: .approved)
    #expect(
      report.discrepancies == [
        .missing(.social),
        .targetCountMismatch(
          .gambling, expected: TargetCounts(applications: 3, categories: 1),
          applied: TargetCounts(applications: 1, categories: 1)),
        .webFilterMismatch(.gambling, expected: true, applied: false),
        .unexpected(.porn),
      ])
    #expect(report.needsRepair)
  }

  @Test(arguments: [ScreenTimeAuthorization.denied, .notDetermined])
  func authorizationNotApprovedIsReported(status: ScreenTimeAuthorization) {
    let report = ShieldSelfCheck.check(expected: [:], applied: [:], authorization: status)
    #expect(report.discrepancies == [.authorizationNotApproved(status)])
    #expect(!report.needsRepair)
  }

  @Test func emptySelectionNeedsRepicking() {
    let empty = TS.module(.social, targets: .empty)
    let report = ShieldSelfCheck.check(
      expected: expected([empty]), applied: [:], authorization: .approved)
    #expect(report.discrepancies == [.emptySelection(.social)])
    // A Porn module with no tokens but the adult filter on is still protecting.
    let porn = TS.module(.porn, targets: .empty)
    let pornReport = ShieldSelfCheck.check(
      expected: expected([porn]), applied: applied([porn]), authorization: .approved)
    #expect(pornReport.isHealthy)
  }

  @Test func exemptionsAndSchedulesShapeExpectations() throws {
    let social = TS.module(.social)
    var socialRuntime = ModuleRuntime(module: social, now: TS.now, calendar: TS.cal)
    try socialRuntime.recordNudgeOpen(module: social, now: TS.now)
    let porn = TS.module(.porn, lock: TS.lock(days: 7))
    var pornRuntime = ModuleRuntime(module: porn, now: TS.now, calendar: TS.cal)
    try pornRuntime.receiveGrant(
      try UnlockGrant(slot: .porn, approvedAt: TS.now, minutes: 15), for: porn)
    try pornRuntime.applyGrant(module: porn, now: TS.now)
    let night = TS.module(
      .gaming,
      schedule: .windows([
        ScheduleWindow(weekdays: Weekday.everyDay, startMinute: 22 * 60, endMinute: 6 * 60)
      ]))
    var off = TS.module(.custom1)
    off.isEnabled = false
    let all = [social, porn, night, off]
    let runtimes: [ModuleSlot: ModuleRuntime] = [.social: socialRuntime, .porn: pornRuntime]
    #expect(expected(all, runtimes: runtimes).isEmpty)
    let later = expected(all, runtimes: runtimes, now: TS.date(2026, 12, 3, 23))
    #expect(Set(later.keys) == [.social, .porn, .gaming])
  }

  @Test func runRepairsSilentDrop() async {
    let adapter = FakeScreenTimeAdapter()
    for shield in expected().values { try? await adapter.applyShield(shield.request) }
    await adapter.simulateSilentDrop(.gambling)
    let (before, after) = await ShieldSelfCheck.run(
      adapter: adapter, modules: modules, runtimes: [:], now: TS.now, calendar: TS.cal)
    #expect(before.discrepancies == [.missing(.gambling)])
    #expect(after.isHealthy)
  }

  @Test func runClearsUnexpectedShield() async throws {
    let adapter = FakeScreenTimeAdapter()
    for shield in expected().values { try await adapter.applyShield(shield.request) }
    try await adapter.applyShield(
      ShieldRequest(slot: .porn, level: .lockdown, targets: TS.targets(), webFilter: .off))
    let (before, after) = await ShieldSelfCheck.run(
      adapter: adapter, modules: modules, runtimes: [:], now: TS.now, calendar: TS.cal)
    #expect(before.discrepancies == [.unexpected(.porn)])
    #expect(after.isHealthy)
  }

  @Test func runReportsFailedRepairAsNotProtected() async {
    let adapter = FakeScreenTimeAdapter()
    await adapter.setFailNextApply(true)
    let (before, after) = await ShieldSelfCheck.run(
      adapter: adapter, modules: [modules[0]], runtimes: [:], now: TS.now, calendar: TS.cal)
    #expect(before.discrepancies == [.missing(.social)])
    #expect(after.discrepancies == [.missing(.social)])
  }

  @Test func runAfterRevocationDoesNotTryToRepair() async {
    let adapter = FakeScreenTimeAdapter()
    for shield in expected().values { try? await adapter.applyShield(shield.request) }
    await adapter.simulateRevocation()
    let (before, after) = await ShieldSelfCheck.run(
      adapter: adapter, modules: modules, runtimes: [:], now: TS.now, calendar: TS.cal)
    #expect(before.discrepancies.first == .authorizationNotApproved(.denied))
    #expect(before == after)
    #expect(await adapter.applyCount == 2)
  }

  @Test func tokenRotationShowsAsCountMismatchAndIsRepaired() async throws {
    let adapter = FakeScreenTimeAdapter()
    for shield in expected().values { try await adapter.applyShield(shield.request) }
    await adapter.simulateTokenRotation(.social, counts: .zero)
    let (before, after) = await ShieldSelfCheck.run(
      adapter: adapter, modules: modules, runtimes: [:], now: TS.now, calendar: TS.cal)
    #expect(before.discrepancyCount == 1)
    #expect(after.isHealthy)
  }

  // MARK: Fake adapter

  @Test func fakeAuthorizationFlow() async throws {
    let adapter = FakeScreenTimeAdapter(status: .notDetermined, authorizationResponse: .denied)
    #expect(await adapter.authorizationStatus() == .notDetermined)
    #expect(try await adapter.requestAuthorization() == .denied)
    await adapter.setAuthorizationResponse(.approved)
    #expect(try await adapter.requestAuthorization() == .approved)
  }

  @Test func fakeRefusesWhenNotAuthorized() async {
    let adapter = FakeScreenTimeAdapter(status: .denied)
    await #expect(throws: ScreenTimeError.notAuthorized) {
      try await adapter.applyShield(
        ShieldRequest(slot: .social, level: .nudge, targets: TS.targets(), webFilter: .off))
    }
    await #expect(throws: ScreenTimeError.notAuthorized) {
      try await adapter.clearShield(for: .social)
    }
  }

  @Test(arguments: [50, 51])
  func fakeEnforcesTokenCap(apps: Int) async throws {
    let adapter = FakeScreenTimeAdapter()
    let request = ShieldRequest(
      slot: .social, level: .nudge, targets: TS.targets(apps: apps), webFilter: .off)
    if apps > TokenLimit.perType {
      await #expect(throws: ScreenTimeError.tokenLimitExceeded([.applications: 1])) {
        try await adapter.applyShield(request)
      }
      #expect(await adapter.appliedShields().isEmpty)
    } else {
      try await adapter.applyShield(request)
      #expect(await adapter.appliedShields()[.social]?.counts.applications == 50)
    }
  }

  @Test func fakeEnforcesWebFilterDomainCap() async {
    let adapter = FakeScreenTimeAdapter()
    let domains = Set((0...50).map { "site\($0).example" })
    await #expect(throws: ScreenTimeError.tooManyWebFilterDomains) {
      try await adapter.applyShield(
        ShieldRequest(
          slot: .porn, level: .lockdown, targets: .empty,
          webFilter: WebFilterSetting(customDomains: domains)))
    }
  }

  @Test func adapterIsUsableAsExistential() async throws {
    let adapter: any ScreenTimeAdapter = FakeScreenTimeAdapter()
    try await adapter.applyShield(
      ShieldRequest(slot: .gaming, level: .commit, targets: TS.targets(), webFilter: .off))
    try await adapter.clearShield(for: .gaming)
    #expect(await adapter.appliedShields().isEmpty)
  }
}
