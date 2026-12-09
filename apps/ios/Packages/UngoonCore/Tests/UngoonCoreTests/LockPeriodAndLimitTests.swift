import Foundation
import Testing

@testable import UngoonCore

@Suite("LV-8 lock periods")
struct LockPeriodTests {
  @Test(arguments: RuleConstants.lockPeriodPresetDays)
  func presetsAreValid(days: Int) throws {
    let lock = try LockPeriod.make(start: TS.now, days: days, calendar: TS.cal)
    #expect(lock.isActive(at: TS.now))
    #expect(!lock.isActive(at: lock.end))
  }

  @Test func exactlyOneDayIsMinimum() throws {
    let end = TS.date(2026, 12, 4, 10)
    _ = try LockPeriod.make(start: TS.now, end: end, calendar: TS.cal)
    #expect(throws: RuleError.lockPeriodTooShort) {
      try LockPeriod.make(start: TS.now, end: end - 1, calendar: TS.cal)
    }
    #expect(throws: RuleError.lockPeriodTooShort) {
      try LockPeriod.make(start: TS.now, days: 0, calendar: TS.cal)
    }
  }

  @Test func exactly365DaysIsMaximum() throws {
    _ = try LockPeriod.make(start: TS.now, days: 365, calendar: TS.cal)
    let max = TS.date(2027, 12, 3, 10)
    #expect(throws: RuleError.lockPeriodTooLong) {
      try LockPeriod.make(start: TS.now, end: max + 1, calendar: TS.cal)
    }
    #expect(throws: RuleError.lockPeriodTooLong) {
      try LockPeriod.make(start: TS.now, days: 366, calendar: TS.cal)
    }
  }

  @Test func oneCalendarDayAcrossSpringForwardIs23HoursAndValid() throws {
    let start = TS.date(2027, 3, 27, 12)
    let lock = try LockPeriod.make(start: start, days: 1, calendar: TS.cal)
    #expect(lock.end.timeIntervalSince(start) == TS.hours(23))
  }

  @Test func oneCalendarDayAcrossFallBackIs25Hours() throws {
    let start = TS.date(2027, 10, 30, 12)
    let lock = try LockPeriod.make(start: start, days: 1, calendar: TS.cal)
    #expect(lock.end.timeIntervalSince(start) == TS.hours(25))
    #expect(throws: RuleError.lockPeriodTooShort) {
      try LockPeriod.make(start: start, end: start + TS.hours(24), calendar: TS.cal)
    }
  }

  @Test func extendIsAllowed() throws {
    let lock = TS.lock(days: 7)
    let later = try lock.extended(
      to: lock.end + TS.hours(48), now: TS.now + TS.hours(1), calendar: TS.cal)
    #expect(later.end == lock.end + TS.hours(48))
    #expect(later.start == lock.start)
    #expect(try lock.extended(to: lock.end, now: TS.now, calendar: TS.cal) == lock)
  }

  @Test(arguments: [1.0, 3600.0, 518_400.0] as [Double])
  func shortenIsRejected(by seconds: Double) {
    let lock = TS.lock(days: 7)
    #expect(throws: RuleError.lockPeriodCannotBeShortened) {
      try lock.extended(to: lock.end - seconds, now: TS.now, calendar: TS.cal)
    }
  }

  @Test func extensionIsCappedAtOneYearFromNow() throws {
    let lock = TS.lock(days: 300)
    let later = TS.now + TS.hours(24 * 200)
    let cap = TS.cal.date(byAdding: .day, value: 365, to: later)!
    _ = try lock.extended(to: cap, now: later, calendar: TS.cal)
    #expect(throws: RuleError.lockPeriodTooLong) {
      try lock.extended(to: cap + 1, now: later, calendar: TS.cal)
    }
  }
}

@Suite("MO-3 token cap, WB-4/WB-5 web filter")
struct TokenLimitTests {
  @Test func capIsFiftyPerTypeWarningAtForty() {
    #expect(TokenLimit.perType == 50)
    #expect(TokenLimit.warningThreshold == 40)
  }

  @Test(arguments: [(39, "ok"), (40, "near"), (49, "near"), (50, "near"), (51, "over"), (0, "ok")])
  func boundaries(count: Int, expected: String) {
    for type in TokenType.allCases {
      var counts = TargetCounts.zero
      switch type {
      case .applications: counts.applications = count
      case .categories: counts.categories = count
      case .webDomains: counts.webDomains = count
      }
      let status = TokenLimit.status(for: counts)
      switch expected {
      case "ok": #expect(status == .ok)
      case "near": #expect(status == .nearLimit([type]))
      default: #expect(status == .overLimit([type: count - 50]))
      }
    }
  }

  @Test func overLimitWinsAndReportsExcessPerType() {
    let status = TokenLimit.status(
      for: TargetCounts(applications: 55, categories: 45, webDomains: 60))
    #expect(status == .overLimit([.applications: 5, .webDomains: 10]))
  }

  @Test func capIsPerTypeNotTotal() {
    #expect(
      TokenLimit.status(for: TargetCounts(applications: 30, categories: 30, webDomains: 30)) == .ok)
  }

  @Test(arguments: [
    ("example.com", "example.com"), ("  Example.COM. ", "example.com"),
    ("sub.bet-site.co.uk", "sub.bet-site.co.uk"),
    ("xn--bcher-kva.ch", "xn--bcher-kva.ch"),
  ])
  func validDomains(input: String, normalised: String) {
    #expect(DomainValidator.normalise(input) == normalised)
  }

  @Test(arguments: [
    "", "localhost", "https://example.com", "example.com/path", "example.com:8080", "-bad.com",
    "bad-.com",
    "a..com", "123.456", "exa mple.com", String(repeating: "a", count: 64) + ".com",
    String(repeating: "abcdefghi.", count: 26) + "com",
  ])
  func invalidDomains(input: String) {
    #expect(DomainValidator.normalise(input) == nil)
  }

  @Test func combinedFilterRemovesOnlyTheWeakenedModule() {
    let porn = WebFilterSetting.defaultSetting(for: .porn)
    var gambling = WebFilterSetting.defaultSetting(for: .gambling)
    gambling.customDomains = ["casino.example"]
    let both = WebFilterSetting.combined([porn, gambling])
    #expect(both.adultFilter && both.gamblingList && both.customDomains == ["casino.example"])
    let pornOnly = WebFilterSetting.combined([porn])
    #expect(pornOnly.adultFilter && !pornOnly.gamblingList && pornOnly.customDomains.isEmpty)
    let gamblingOnly = WebFilterSetting.combined([gambling])
    #expect(!gamblingOnly.adultFilter && gamblingOnly.gamblingList)
    #expect(!WebFilterSetting.combined([]).isActive)
  }
}

@Suite("PF-13 one web store: WebFilterPlanner")
struct WebFilterPlannerTests {
  @Test func pornOnUsesAutoWithGamblingAndCustomDomains() throws {
    var gambling = WebFilterSetting.defaultSetting(for: .gambling)
    gambling.customDomains = ["casino.example"]
    let plan = try WebFilterPlanner.plan(
      filters: [.defaultSetting(for: .porn), gambling], gamblingDomains: ["bet.example"])
    #expect(plan == .auto(extraDomains: ["bet.example", "casino.example"]))
  }

  @Test func onlyGamblingUsesSpecific() throws {
    let plan = try WebFilterPlanner.plan(
      filters: [.defaultSetting(for: .gambling), .off], gamblingDomains: ["bet.example"])
    #expect(plan == .specific(domains: ["bet.example"]))
  }

  @Test func nothingActiveIsOff() throws {
    #expect(try WebFilterPlanner.plan(filters: [.off], gamblingDomains: ["bet.example"]) == .off)
    // The list alone does nothing unless a module turns it on.
    #expect(try WebFilterPlanner.plan(filters: [], gamblingDomains: []) == .off)
  }

  @Test func gamblingListIsCappedAt40ByPriority() throws {
    let list = (0..<60).map { "bet\($0).example" } + ["bet0.example", "not a domain"]
    let capped = WebFilterPlanner.cappedGamblingDomains(list)
    #expect(capped.count == 40)
    #expect(capped.first == "bet0.example")
    #expect(capped.last == "bet39.example")
  }

  @Test func sharedCapHoldsAcrossModules() throws {
    var custom = WebFilterSetting()
    custom.customDomains = Set((0..<6).map { "a\($0).example" })
    var porn = WebFilterSetting.defaultSetting(for: .porn)
    porn.customDomains = Set((0..<4).map { "b\($0).example" })
    let list = (0..<100).map { "bet\($0).example" }
    var gambling = WebFilterSetting.defaultSetting(for: .gambling)
    let plan = try WebFilterPlanner.plan(filters: [custom, porn, gambling], gamblingDomains: list)
    #expect(plan.domains.count == TokenLimit.webFilterDomains)
    // Step 7: an 11th own site goes into the Safari list only; Screen Time keeps the first 10 (sorted).
    gambling.customDomains = ["c.example"]
    let eleven = try WebFilterPlanner.plan(filters: [custom, porn, gambling], gamblingDomains: list)
    #expect(eleven.domains.count == TokenLimit.webFilterDomains)
    #expect(!eleven.domains.contains("c.example"))
  }

  @Test func editCheckCountsDistinctDomainsAcrossModules() throws {
    var porn = Module.withDefaults(.porn)
    porn.webFilter.customDomains = Set((0..<500).map { "a\($0).example" })
    var gambling = Module.withDefaults(.gambling)
    gambling.webFilter.customDomains = ["a0.example"]
    try WebFilterPlanner.validateCustomDomains([porn, gambling])
    gambling.webFilter.customDomains = ["new.example"]
    #expect(throws: RuleError.tooManyWebFilterDomains) {
      try WebFilterPlanner.validateCustomDomains([porn, gambling])
    }
  }

  @Test(arguments: ModuleKind.allCases)
  func webBlockingKinds(kind: ModuleKind) {
    #expect(kind.supportsWebBlocking == [.porn, .gambling, .custom].contains(kind))
  }

  @Test func fakeKeepsTheWebPlanAcrossModules() async throws {
    let adapter = FakeScreenTimeAdapter(gamblingDomains: ["bet.example"])
    try await adapter.applyShield(
      ShieldRequest(
        slot: .porn, level: .lockdown, targets: .empty, webFilter: .defaultSetting(for: .porn)))
    try await adapter.applyShield(
      ShieldRequest(
        slot: .gambling, level: .lockdown, targets: .empty,
        webFilter: .defaultSetting(for: .gambling)))
    #expect(await adapter.webPlan == .auto(extraDomains: ["bet.example"]))
    try await adapter.clearShield(for: .porn)
    #expect(await adapter.webPlan == .specific(domains: ["bet.example"]))
    try await adapter.clearShield(for: .gambling)
    #expect(await adapter.webPlan == .off)
  }
}
