import Foundation
import Testing

@testable import UngoonCore

// Improvement Round 1, Step 4 (slice 4b): the website-blocking rules behind M9 (WB-1, WB-4, WB-5, LV-10, MO-3).

@Suite("WB-4 DomainValidator.suggestion (M9-InvalidDomain)")
struct DomainSuggestionTests {
  @Test(arguments: [
    ("https://example.com/poker", "example.com"),
    ("www.example.com/x", "example.com"),
    ("http://www.example.com", "example.com"),
    ("HTTPS://Example.COM:443/a?b=c#d", "example.com"),
    ("example.com:8080", "example.com"),
    ("example.com?ref=1", "example.com"),
    ("//cdn.example.com/x", "cdn.example.com"),
    ("https://user:pw@bet.example.ch/login", "bet.example.ch"),
    ("  m.casino.example/live  ", "m.casino.example"),
    ("example.com.", "example.com"),
    ("example.com", "example.com"),
    // "www." is only dropped when a real domain is left.
    ("www.com", "www.com"),
  ])
  func suggests(input: String, expected: String) {
    #expect(DomainValidator.suggestion(for: input) == expected)
  }

  @Test(arguments: [
    "", "   ", "localhost", "http://localhost:3000/x", "192.168.1.10", "https://192.168.1.10/admin",
    "http://[::1]:8080/", "[2001:db8::1]", "https://", "poker", "exa mple.com/x", "https://-bad.com",
  ])
  func rejects(input: String) {
    #expect(DomainValidator.suggestion(for: input) == nil)
  }

  @Test func refusesInputsOver253Characters() {
    let host = "example.com"
    let longPath = "https://" + host + "/" + String(repeating: "a", count: 253)
    #expect(DomainValidator.suggestion(for: longPath) == nil)
    let fits = "https://" + host + "/" + String(repeating: "a", count: 200)
    #expect(fits.count <= 253)
    #expect(DomainValidator.suggestion(for: fits) == host)
  }

  @Test func everySuggestionIsAValidDomain() {
    for input in ["https://Bet-Site.co.uk/x", "www.xn--bcher-kva.ch/", "a.b.c.example:1"] {
      let suggestion = DomainValidator.suggestion(for: input)
      #expect(suggestion != nil)
      #expect(suggestion.flatMap(DomainValidator.normalise) == suggestion)
    }
  }
}

@Suite("PF-13 / WB-2 / MO-3 web filter planner: the 50-entry budget")
struct WebFilterPlannerBudgetTests {
  static let list = (0..<60).map { "bet\($0).example" }
  static let own = (0..<10).map { "own\($0).example" }

  @Test func capsSumTo50() {
    #expect(WebFilterPlanner.gamblingDomainCap == 40)
    #expect(WebFilterPlanner.customDomainCap == 10)
    #expect(WebFilterPlanner.gamblingDomainCap + WebFilterPlanner.customDomainCap == 50)
    #expect(WebFilterPlanner.capsFillFilterBudget)
  }

  @Test func pornGamblingAndTenOwnSitesStayWithin50() throws {
    var porn = WebFilterSetting.defaultSetting(for: .porn)
    porn.customDomains = Set(Self.own.prefix(6))
    var gambling = WebFilterSetting.defaultSetting(for: .gambling)
    gambling.customDomains = Set(Self.own.suffix(4))
    let plan = try WebFilterPlanner.plan(filters: [porn, gambling], gamblingDomains: Self.list)
    guard case .auto(let extra) = plan else {
      Issue.record("Porn on must use Apple's adult filter, got \(plan)")
      return
    }
    #expect(extra.count == 50)
    #expect(extra.count <= WebFilterPlanner.filterDomainCap)
    #expect(extra.isSuperset(of: Self.own))
  }

  @Test func gamblingOnlyIsSpecificWithTheListOf40() throws {
    let plan = try WebFilterPlanner.plan(
      filters: [.defaultSetting(for: .gambling)], gamblingDomains: Self.list)
    #expect(plan == .specific(domains: Set(Self.list.prefix(40))))
  }

  @Test func pornOnlyIsAutoWithNoExtras() throws {
    #expect(
      try WebFilterPlanner.plan(filters: [.defaultSetting(for: .porn)], gamblingDomains: Self.list)
        == .auto(extraDomains: []))
    // Own sites are the only extras the Porn filter carries.
    var porn = WebFilterSetting.defaultSetting(for: .porn)
    porn.customDomains = ["missed.example"]
    #expect(
      try WebFilterPlanner.plan(filters: [porn], gamblingDomains: Self.list)
        == .auto(extraDomains: ["missed.example"]))
  }

  @Test func ownSiteAlreadyOnTheListCountsOnce() throws {
    var gambling = WebFilterSetting.defaultSetting(for: .gambling)
    gambling.customDomains = Set(["bet0.example"] + Self.own.prefix(9))
    let plan = try WebFilterPlanner.plan(filters: [gambling], gamblingDomains: Self.list)
    #expect(plan.domains.count == 49)
    #expect(plan.domains.contains("bet0.example"))
  }

  /// Step 7 (note 09 §6.4, §13; review H1): the 11th own site is kept (Safari list) but only the first 10 ADDED go
  /// into Screen Time, whatever their alphabetical order; above 500 the edit is refused.
  @Test func eleventhOwnSiteStaysOutOfScreenTime() throws {
    var custom = WebFilterSetting()
    custom.customDomains = Set(Self.own)
    custom.customDomains.insert("eleventh.example")
    let plan = try WebFilterPlanner.plan(filters: [custom], gamblingDomains: [])
    #expect(plan.domains.count == WebFilterPlanner.customDomainCap)
    #expect(plan.domains.contains("own9.example"))  // added before "eleventh", although it sorts after it
    #expect(!plan.domains.contains("eleventh.example"))
    #expect(WebFilterPlanner.screenTimeOwnSites(custom) == plan.domains)
    var module = Module.withDefaults(.custom1)
    module.webFilter = custom
    try module.validate()
  }

  @Test func ownSitesAboveTheSafariCapThrow() throws {
    #expect(WebFilterPlanner.ownSiteCap == 500)
    var custom = WebFilterSetting()
    custom.customDomains = Set((0..<500).map { "site\($0).example" })
    _ = try WebFilterPlanner.plan(filters: [custom], gamblingDomains: [])
    custom.customDomains.insert("one-more.example")
    #expect(throws: RuleError.tooManyWebFilterDomains) {
      try WebFilterPlanner.plan(filters: [custom], gamblingDomains: [])
    }
    // The module-level check refuses the same edit before it is ever applied.
    var module = Module.withDefaults(.custom1)
    module.webFilter = custom
    #expect(throws: RuleError.tooManyWebFilterDomains) { try module.validate() }
  }

  @Test func ownSitesAreCountedAcrossModules() {
    var porn = Module.withDefaults(.porn)
    porn.webFilter.customDomains = Set(Self.own.prefix(7))
    var gambling = Module.withDefaults(.gambling)
    gambling.webFilter.customDomains = ["own0.example", "x.example"]
    #expect(WebFilterPlanner.customDomains(in: [porn, gambling]).count == 8)
    #expect(WebFilterPlanner.customDomainsLeft(in: [porn, gambling]) == 492)
    gambling.webFilter.customDomains.formUnion(["y.example", "z.example"])
    #expect(WebFilterPlanner.customDomainsLeft(in: [porn, gambling]) == 490)
  }

  /// MO-3: picker web tokens live in `shield.webDomains` (≤ 50 of their own), never in the 50 filter entries.
  @Test func pickerWebTokensNeverCountAgainstTheFilterBudget() throws {
    var gambling = Module.withDefaults(.gambling)
    gambling.targets = TS.targets(apps: 2, categories: 0, web: 50)
    gambling.webFilter.customDomains = Set(Self.own)
    try gambling.validate()
    try WebFilterPlanner.validateCustomDomains([gambling])
    #expect(WebFilterPlanner.customDomainsLeft(in: [gambling]) == 490)
    let plan = try WebFilterPlanner.plan(filters: [gambling.webFilter], gamblingDomains: Self.list)
    #expect(plan.domains.count == 50)
    #expect(TokenLimit.status(for: gambling.targets.counts) == .nearLimit([.webDomains]))
  }
}

/// Review H1 (LV-10, WB-5): the 10 own sites that also block in Screen Time are pinned in add order. A later site
/// never pushes one of them out (that would be a silent weakening committed as a strengthening); a new site only takes
/// a free slot; taking a site out of the 10 is a gated weakening.
@Suite("H1 Screen Time own sites keep add order")
struct ScreenTimeOwnSitePinTests {
  static let early = (0..<10).map { "zz\($0).example" }

  static func custom(_ slot: ModuleSlot = .custom1, _ own: [String]) -> Module {
    var module = TS.module(slot, level: .commit)
    for domain in own {
      module = WebFilterPlanner.addingOwnSite(domain, to: module, others: [])
    }
    return module
  }

  @Test func H1_addingASiteThatSortsFirstNeverDisplacesAPinnedSite() throws {
    let before = Self.custom(.custom1, Self.early)
    let after = WebFilterPlanner.addingOwnSite("aaa.example", to: before, others: [])
    let plan = try WebFilterPlanner.plan(filters: [after.webFilter], gamblingDomains: [])
    #expect(plan.domains == Set(Self.early))
    #expect(!plan.domains.contains("aaa.example"))
    #expect(after.webFilter.customDomains.contains("aaa.example"))  // still in the Safari list
    let change = ModuleEditClassifier.classify(from: before, to: after)
    #expect(change.weakenings.isEmpty)
    #expect(change.strengthens)
  }

  @Test func H1_theSharedCapCountsPinsOfEveryModuleOnOrOff() {
    var porn = TS.module(.porn, level: .commit)
    for domain in Self.early.prefix(6) {
      porn = WebFilterPlanner.addingOwnSite(domain, to: porn, others: [])
    }
    porn.isEnabled = false
    var gambling = TS.module(.gambling, level: .commit)
    for domain in Self.early.suffix(4) {
      gambling = WebFilterPlanner.addingOwnSite(domain, to: gambling, others: [porn])
    }
    #expect(gambling.webFilter.screenTimeSites == Set(Self.early.suffix(4)))
    // All 10 slots are used (porn is off but keeps its slots), so a new site is Safari only.
    let full = WebFilterPlanner.addingOwnSite("aaa.example", to: gambling, others: [porn])
    #expect(full.webFilter.customDomains.contains("aaa.example"))
    #expect(!full.webFilter.screenTimeSites.contains("aaa.example"))
    // A site already pinned in another module shares that slot.
    let shared = WebFilterPlanner.addingOwnSite("zz0.example", to: gambling, others: [porn])
    #expect(shared.webFilter.screenTimeSites.contains("zz0.example"))
    #expect(WebFilterPlanner.screenTimeOwnSites(in: [porn, shared]).count == 10)
  }

  @Test func H1_removingAPinnedSiteFreesItsSlotForTheNextAddedSite() throws {
    var module = Self.custom(.custom1, Self.early)
    module = WebFilterPlanner.addingOwnSite("late1.example", to: module, others: [])
    let before = module
    module.webFilter.customDomains.remove("zz3.example")
    let removal = ModuleEditClassifier.classify(from: before, to: module)
    #expect(removal.weakenings == [.removeCustomDomain])
    #expect(module.webFilter.screenTimeSites.count == 9)
    // The slot goes to the next site added, not to the older Safari-only one.
    module = WebFilterPlanner.addingOwnSite("late2.example", to: module, others: [])
    #expect(module.webFilter.screenTimeSites.contains("late2.example"))
    #expect(!module.webFilter.screenTimeSites.contains("late1.example"))
    try module.validate()
  }

  @Test func H1_unpinningASiteThatStaysIsAWeakening() {
    let before = Self.custom(.custom1, ["a.example", "b.example"])
    var after = before
    after.webFilter.unpinScreenTimeSite("a.example")
    let change = ModuleEditClassifier.classify(from: before, to: after)
    #expect(change.weakenings == [.removeCustomDomain])
    #expect(!change.strengthens)
  }

  @Test func H1_oldDataWithoutPinsGetsTheAToZFallbackOnceThenKeepsIt() throws {
    let legacy = #"{"adultFilter":false,"gamblingList":false,"customDomains":["#
      + (Self.early + ["aaa.example"]).map { "\"\($0)\"" }.joined(separator: ",") + "]}"
    var setting = try JSONDecoder().decode(WebFilterSetting.self, from: Data(legacy.utf8))
    let fallback = Set((Self.early + ["aaa.example"]).sorted().prefix(10))
    #expect(setting.screenTimeSites == fallback)
    #expect(!setting.screenTimeSites.contains("zz9.example"))
    // Stored with pins from now on: a later site that sorts first does not change them.
    let stored = try JSONDecoder().decode(
      WebFilterSetting.self, from: try JSONEncoder().encode(setting))
    #expect(stored == setting)
    setting.customDomains.insert("a.example")
    #expect(setting.screenTimeSites == fallback)
  }

  @Test func H1_pinsAreASubsetAndAtMostTenOrValidateRefuses() throws {
    var module = TS.module(.custom1, level: .commit)
    module.webFilter = WebFilterSetting(
      customDomains: ["a.example"], screenTimeSites: ["a.example", "gone.example"])
    #expect(module.webFilter.screenTimeSites == ["a.example"])
    let eleven = (0..<11).map { "s\($0).example" }
    module.webFilter = WebFilterSetting(customDomains: Set(eleven), screenTimeSites: Set(eleven))
    #expect(throws: RuleError.tooManyWebFilterDomains) { try module.validate() }
    // Defence in depth: the plan still never holds more than 10 own sites.
    let plan = try WebFilterPlanner.plan(filters: [module.webFilter], gamblingDomains: [])
    #expect(plan.domains.count == WebFilterPlanner.customDomainCap)
  }
}

@Suite("LV-10 / WB-5 web-blocking edits in the change policy")
struct WebChangePolicyTests {
  static func gambling(_ own: Set<String> = []) -> Module {
    var module = TS.module(.gambling, level: .commit)
    module.webFilter.customDomains = own
    return module
  }

  @Test func removingAnOwnSiteIsAWeakening() {
    let before = Self.gambling(["a.example", "b.example"])
    let after = Self.gambling(["a.example"])
    let result = ModuleEditClassifier.classify(from: before, to: after)
    #expect(result.weakenings == [.removeCustomDomain])
    #expect(!result.strengthens)
  }

  @Test func addingAnOwnSiteIsAStrengtheningOnly() {
    let before = Self.gambling(["a.example"])
    let after = Self.gambling(["a.example", "b.example"])
    let result = ModuleEditClassifier.classify(from: before, to: after)
    #expect(!result.isWeakening)
    #expect(result.strengthens)
    #expect(
      ChangePolicy.gate(
        from: before, to: after, hasPartner: false, runtime: nil, now: TS.now, calendar: TS.cal)
        == .applyNow)
  }

  @Test func swappingAnOwnSiteStillGatesTheRemoval() {
    let result = ModuleEditClassifier.classify(
      from: Self.gambling(["a.example"]), to: Self.gambling(["b.example"]))
    #expect(result.weakenings == [.removeCustomDomain])
    #expect(result.strengthens)
  }

  @Test func listOffIsFilterOff() {
    let before = Self.gambling()
    var after = before
    after.webFilter.gamblingList = false
    #expect(ModuleEditClassifier.classify(from: before, to: after).weakenings == [.webFilterOff])
  }

  @Test func adultFilterOffIsFilterOff() {
    let before = TS.module(.porn, level: .commit)
    var after = before
    after.webFilter.adultFilter = false
    #expect(ModuleEditClassifier.classify(from: before, to: after).weakenings == [.webFilterOff])
  }

  @Test func adultFilterOnIsAStrengthening() {
    var before = TS.module(.porn, level: .commit)
    before.webFilter.adultFilter = false
    var after = before
    after.webFilter.adultFilter = true
    let result = ModuleEditClassifier.classify(from: before, to: after)
    #expect(!result.isWeakening)
    #expect(result.strengthens)
    var listBack = Self.gambling()
    listBack.webFilter.gamblingList = false
    var listOn = listBack
    listOn.webFilter.gamblingList = true
    #expect(ModuleEditClassifier.classify(from: listBack, to: listOn).strengthens)
  }

  @Test func webWeakeningsFollowTheCurrentLevelsGate() {
    let before = Self.gambling(["a.example"])
    let after = Self.gambling()
    if case .commitCooldown = ChangePolicy.gate(
      from: before, to: after, hasPartner: false, runtime: nil, now: TS.now, calendar: TS.cal)
    {
    } else {
      Issue.record("removing an own site at Commit must run the Commit gate")
    }
    var lockdown = TS.module(.porn, level: .lockdown)
    lockdown.webFilter.customDomains = ["a.example"]
    var off = lockdown
    off.webFilter.adultFilter = false
    if case .partnerApprovalOrDelay = ChangePolicy.gate(
      from: lockdown, to: off, hasPartner: true, runtime: nil, now: TS.now, calendar: TS.cal)
    {
    } else {
      Issue.record("turning the adult filter off at Lockdown must ask the partner or wait 24 h")
    }
  }

  /// WB-5: Porn and Gambling both on; weakening one module removes only what it contributed.
  @Test func weakeningOneFilterLeavesTheOther() async throws {
    let list = (0..<45).map { "bet\($0).example" }
    let adapter = FakeScreenTimeAdapter(gamblingDomains: list)
    var porn = TS.module(.porn, level: .commit)
    porn.webFilter = WebFilterSetting(adultFilter: true, customDomains: ["adult.example"])
    var gambling = TS.module(.gambling, level: .commit)
    gambling.webFilter = WebFilterSetting(gamblingList: true, customDomains: ["own.example"])
    for module in [porn, gambling] {
      try await adapter.applyShield(
        ShieldRequest(
          slot: module.id, level: module.level, targets: module.targets,
          webFilter: module.webFilter))
    }
    let both = Set(list.prefix(40)).union(["adult.example", "own.example"])
    #expect(await adapter.webPlan == .auto(extraDomains: both))

    // Porn's adult filter off: the gambling list and Gambling's own site stay, now as `.specific`; Porn's own
    // site stays too (only the filter was turned off).
    porn.webFilter.adultFilter = false
    try await adapter.applyShield(
      ShieldRequest(
        slot: .porn, level: porn.level, targets: porn.targets, webFilter: porn.webFilter))
    #expect(
      await adapter.webPlan
        == .specific(domains: Set(list.prefix(40)).union(["adult.example", "own.example"])))

    // Gambling's list off instead (Porn back on): Apple's filter stays, the list goes.
    porn.webFilter.adultFilter = true
    gambling.webFilter.gamblingList = false
    for module in [porn, gambling] {
      try await adapter.applyShield(
        ShieldRequest(
          slot: module.id, level: module.level, targets: module.targets,
          webFilter: module.webFilter))
    }
    #expect(await adapter.webPlan == .auto(extraDomains: ["adult.example", "own.example"]))
  }
}
