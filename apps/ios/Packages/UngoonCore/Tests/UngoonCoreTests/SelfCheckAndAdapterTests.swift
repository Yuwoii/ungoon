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

  /// A shield left on after its schedule window ended is cleared, and the module is not expected again on the next
  /// check: nothing is put back, so nothing may be announced as "was missing and is back on".
  @Test func leftoverShieldOutsideTheScheduleWindowIsClearedNotRestored() async throws {
    let night = TS.module(
      .gambling,
      schedule: .windows([
        ScheduleWindow(weekdays: Weekday.everyDay, startMinute: 2 * 60, endMinute: 4 * 60)
      ]))
    let adapter = FakeScreenTimeAdapter()
    try await adapter.applyShield(
      ShieldRequest(
        slot: .gambling, level: night.level, targets: night.targets, webFilter: night.webFilter))
    let evening = TS.date(2026, 12, 3, 18)
    let (before, after) = await ShieldSelfCheck.run(
      adapter: adapter, modules: [night], runtimes: [:], now: evening, calendar: TS.cal)
    #expect(before.discrepancies == [.unexpected(.gambling)])
    #expect(before.discrepancies.allSatisfy { $0.isRepairable && !$0.restoresProtection })
    #expect(after.isHealthy)
    #expect(await adapter.appliedShields().isEmpty)
    // The next launch finds nothing to do.
    let again = await ShieldSelfCheck.run(
      adapter: adapter, modules: [night], runtimes: [:], now: evening, calendar: TS.cal)
    #expect(again.before.isHealthy)
    // Inside the window the shield is expected, and putting it back is a repair.
    let inside = await ShieldSelfCheck.run(
      adapter: adapter, modules: [night], runtimes: [:], now: TS.date(2026, 12, 4, 3),
      calendar: TS.cal)
    #expect(inside.before.discrepancies == [.missing(.gambling)])
    #expect(inside.before.discrepancies.allSatisfy { $0.restoresProtection })
    #expect(inside.after.isHealthy)
  }

  @Test func restoresProtectionOnlyWhenAShieldComesBack() {
    let counts = TargetCounts()
    #expect(ShieldDiscrepancy.missing(.social).restoresProtection)
    let mismatch = ShieldDiscrepancy.targetCountMismatch(.social, expected: counts, applied: counts)
    #expect(mismatch.restoresProtection)
    let filterOff = ShieldDiscrepancy.webFilterMismatch(.social, expected: true, applied: false)
    #expect(filterOff.restoresProtection)
    let filterLeft = ShieldDiscrepancy.webFilterMismatch(.social, expected: false, applied: true)
    #expect(!filterLeft.restoresProtection)
    #expect(!ShieldDiscrepancy.unexpected(.social).restoresProtection)
    #expect(!ShieldDiscrepancy.emptySelection(.social).restoresProtection)
    #expect(!ShieldDiscrepancy.authorizationNotApproved(.denied).restoresProtection)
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
    #expect(await adapter.requestAuthorizationCallCount == 2)
  }

  @Test func fakeAuthorizationRequestCanThrowOnce() async throws {
    let adapter = FakeScreenTimeAdapter(status: .notDetermined, authorizationResponse: .approved)
    await adapter.setFailNextAuthorizationRequest(.notAuthorized)
    await #expect(throws: ScreenTimeError.notAuthorized) {
      try await adapter.requestAuthorization()
    }
    #expect(await adapter.authorizationStatus() == .notDetermined)
    #expect(try await adapter.requestAuthorization() == .approved)
    #expect(await adapter.requestAuthorizationCallCount == 2)
  }

  @Test func fakeApprovalInSettingsChangesStatusWithoutARequest() async {
    let adapter = FakeScreenTimeAdapter(status: .denied)
    await adapter.simulateApprovalInSettings()
    #expect(await adapter.authorizationStatus() == .approved)
    #expect(await adapter.requestAuthorizationCallCount == 0)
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
  // MARK: Opens (Improvement Round 1 Step 1, G11)

  static func request(_ module: Module) -> ShieldRequest {
    ShieldRequest(
      slot: module.id, level: module.level, targets: module.targets, webFilter: module.webFilter)
  }

  func session(
    _ slot: ModuleSlot, target: Data? = nil, until: Date = TS.now + TS.minutes(10),
    kind: SessionKind = .nudge
  ) -> SessionRequest {
    SessionRequest(slot: slot, target: target, until: until, kind: kind)
  }

  @Test func fakeRecordsAndEndsSessions() async throws {
    let adapter = FakeScreenTimeAdapter()
    let social = TS.module(.social, targets: TS.targets(apps: 3, categories: 1))
    try await adapter.applyShield(Self.request(social))
    let request = session(.social, target: Data([9, 9]))
    try await adapter.openSession(request)
    #expect(await adapter.openSessions() == [.social: request])
    #expect(await adapter.openedSessions == [request])
    // One token lifted, the rest of the module stays shielded.
    #expect(
      await adapter.appliedShields()[.social]?.counts
        == TargetCounts(applications: 2, categories: 1))
    await adapter.endSession(for: .social)
    #expect(await adapter.openSessions().isEmpty)
    #expect(await adapter.endedSessions == [.social])
    #expect(await adapter.appliedShields()[.social]?.counts == social.targets.counts)
    // Ending again is a no-op.
    await adapter.endSession(for: .social)
    #expect(await adapter.endedSessions == [.social])
  }

  @Test func sessionWithoutTargetLiftsTheWholeModuleStore() async throws {
    let adapter = FakeScreenTimeAdapter()
    let gaming = TS.module(.gaming)
    try await adapter.applyShield(Self.request(gaming))
    try await adapter.openSession(session(.gaming, kind: .commit))
    #expect(await adapter.appliedShields()[.gaming] == nil)
    await adapter.endSession(for: .gaming)
    #expect(await adapter.appliedShields()[.gaming]?.counts == gaming.targets.counts)
  }

  @Test func openingAndEndingNeverTouchTheWebStore() async throws {
    let adapter = FakeScreenTimeAdapter(gamblingDomains: ["casino.example", "bet.example"])
    var porn = TS.module(.porn)
    porn.webFilter = WebFilterSetting(adultFilter: true)
    var gambling = TS.module(.gambling)
    gambling.webFilter = WebFilterSetting(gamblingList: true, customDomains: ["own.example"])
    try await adapter.applyShield(Self.request(porn))
    try await adapter.applyShield(Self.request(gambling))
    let plan = await adapter.webPlan
    #expect(plan == .auto(extraDomains: ["casino.example", "bet.example", "own.example"]))
    try await adapter.openSession(session(.gambling))
    #expect(await adapter.webPlan == plan)
    #expect(await adapter.appliedShields()[.gambling]?.webFilterApplied == true)
    await adapter.endSession(for: .gambling)
    #expect(await adapter.webPlan == plan)
    // The self-check re-shield path leaves it unchanged as well.
    try await adapter.openSession(session(.porn, until: TS.now - 1))
    _ = await ShieldSelfCheck.run(
      adapter: adapter, modules: [porn, gambling], runtimes: [:], now: TS.now, calendar: TS.cal)
    #expect(await adapter.webPlan == plan)
  }

  @Test func fakeRefusesToOpenWhenNotAuthorized() async {
    let adapter = FakeScreenTimeAdapter(status: .denied)
    await #expect(throws: ScreenTimeError.notAuthorized) {
      try await adapter.openSession(self.session(.social))
    }
    #expect(await adapter.openSessions().isEmpty)
  }

  @Test func selfCheckReappliesAnExpiredSession() async throws {
    let adapter = FakeScreenTimeAdapter()
    for shield in expected().values { try await adapter.applyShield(shield.request) }
    try await adapter.openSession(session(.social, until: TS.now - TS.minutes(1)))
    #expect(
      await adapter.appliedShields()[.social]?.counts
        != TargetCounts(applications: 3, categories: 1))
    let (before, after) = await ShieldSelfCheck.run(
      adapter: adapter, modules: modules, runtimes: [:], now: TS.now, calendar: TS.cal)
    #expect(await adapter.endedSessions == [.social])
    #expect(await adapter.openSessions().isEmpty)
    #expect(before.isHealthy)
    #expect(after.isHealthy)
    #expect(
      await adapter.appliedShields()[.social]?.counts
        == TargetCounts(applications: 3, categories: 1))
  }

  @Test func selfCheckLeavesALiveSessionAlone() async throws {
    let adapter = FakeScreenTimeAdapter()
    for shield in expected().values { try await adapter.applyShield(shield.request) }
    try await adapter.openSession(session(.social))
    let applyCount = await adapter.applyCount
    let (before, after) = await ShieldSelfCheck.run(
      adapter: adapter, modules: modules, runtimes: [:], now: TS.now, calendar: TS.cal)
    #expect(before.isHealthy)
    #expect(after.isHealthy)
    #expect(await adapter.applyCount == applyCount)
    #expect(await adapter.openSessions()[.social] != nil)
    #expect(await adapter.endedSessions.isEmpty)
  }

  @Test func expiredAndLiveSessionsSplitAtUntil() {
    let sessions: [ModuleSlot: SessionRequest] = [
      .social: session(.social, until: TS.now),
      .gaming: session(.gaming, until: TS.now + 1),
      .porn: session(.porn, until: TS.now - 60),
    ]
    #expect(ShieldSelfCheck.expiredSessions(sessions, now: TS.now) == [.social, .porn])
    #expect(ShieldSelfCheck.liveSessions(sessions, now: TS.now) == [.gaming])
  }

  // MARK: Re-shield schedule (G11)

  @Test func reshieldScheduleStartsAtUntilAndLastsFifteenMinutes() {
    let until = TS.now + TS.minutes(10) + 0.25
    let schedule = session(.custom1, until: until).reshieldSchedule
    #expect(schedule.name == "ungoon.reshield.custom_1")
    #expect(schedule.slot == .custom1)
    #expect(schedule.start == TS.now + TS.minutes(10) + 1)  // rounded up: never early
    #expect(schedule.start >= until)
    #expect(schedule.duration == 15 * 60)
    let short = ReshieldSchedule(for: session(.social), minimumSeconds: 60)
    #expect(short.duration == 15 * 60)
    let long = ReshieldSchedule(for: session(.social), minimumSeconds: 3600)
    #expect(long.duration == 3600)
  }

  @Test func reshieldNamesRoundTrip() {
    for slot in ModuleSlot.allCases {
      #expect(ReshieldSchedule.slot(fromName: ReshieldSchedule.name(for: slot)) == slot)
    }
    #expect(ReshieldSchedule.slot(fromName: "ungoon.schedule.social") == nil)
    #expect(ReshieldSchedule.slot(fromName: "ungoon.reshield.nope") == nil)
  }

  @Test func reshieldComponentsAreWholeSeconds() {
    let schedule = session(.social, until: TS.date(2026, 12, 3, 23, 55, 30)).reshieldSchedule
    let (start, end) = schedule.components(in: TS.cal)
    #expect(
      start == DateComponents(year: 2026, month: 12, day: 3, hour: 23, minute: 55, second: 30))
    #expect(end == DateComponents(year: 2026, month: 12, day: 4, hour: 0, minute: 10, second: 30))
  }

  @Test func appGroupKeys() {
    #expect(ShieldAppGroupKeys.handoffs == "shield.handoffs")
    #expect(ShieldAppGroupKeys.session(.custom2) == "shield.session.custom_2")
    #expect(ShieldAppGroupKeys.subtitleState(.gambling) == "shield.subtitleState.gambling")
  }

  @Test func sessionAndSubtitleStateRoundTrip() throws {
    let request = session(.gaming, target: Data([1, 2, 3]), kind: .commit)
    let back = try JSONDecoder().decode(
      SessionRequest.self, from: try JSONEncoder().encode(request))
    #expect(back == request)
    for state in [
      ShieldSubtitleState.plain, .capReached(until: TS.now), .allowanceUsed(until: TS.now),
      .lockedUntil(TS.now), .requestPending(sentAt: TS.now),
    ] {
      let decoded = try JSONDecoder().decode(
        ShieldSubtitleState.self, from: try JSONEncoder().encode(state))
      #expect(decoded == state)
    }
  }
}
