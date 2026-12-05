import Foundation
import Testing

@testable import UngoonCore

/// WB-2 / WB-3 (Improvement Round 1, Step 4, decision 2 = (A)): the bundled gambling list and its loader.
@Suite("Gambling list (WB-2)")
struct GamblingListTests {
  /// `apps/ios/App/Resources/gambling-domains.json`, read from the checkout.
  static func bundled() throws -> Data {
    let tests = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
    let ios = tests.deletingLastPathComponent()  // UngoonCoreTests
      .deletingLastPathComponent()  // Tests
      .deletingLastPathComponent()  // UngoonCore
      .deletingLastPathComponent()  // Packages
      .deletingLastPathComponent()  // ios
    return try Data(contentsOf: ios.appending(path: "App/Resources/gambling-domains.json"))
  }

  /// The bundled file with one edit to the root.
  static func edited(_ edit: (inout [String: Any]) throws -> Void) throws -> Data {
    var root = try #require(JSONSerialization.jsonObject(with: bundled()) as? [String: Any])
    try edit(&root)
    return try JSONSerialization.data(withJSONObject: root)
  }

  static func entry(
    _ domain: String, _ priority: Int, _ source: GamblingListResource.Source = .manual
  )
    -> GamblingListResource.Entry
  {
    GamblingListResource.Entry(domain: domain, priority: priority, source: source)
  }

  // MARK: Bundled file

  @Test func bundledListDecodesWithAHeader() throws {
    let list = try GamblingListLoader.decode(Self.bundled())
    #expect(list.version >= 1)
    #expect(list.checked == "2026-12-05")
    #expect(!list.sources.isEmpty)
    #expect(list.sources.allSatisfy { URL(string: $0)?.scheme == "https" })
  }

  @Test func bundledListHasAtLeast40ValidUniqueDomains() throws {
    let list = try GamblingListLoader.decode(Self.bundled())
    let domains = list.orderedDomains
    #expect(domains.count >= GamblingListLoader.minimumDomainCount)
    #expect(GamblingListLoader.minimumDomainCount == 40)
    #expect(Set(domains).count == domains.count)
    // No entry is silently dropped: the raw strings are unique and already normalised.
    let raw = list.entries.map(\.domain)
    #expect(Set(raw).count == raw.count)
    #expect(Set(list.entries.map(\.priority)).count == list.entries.count)
  }

  @Test func everyBundledDomainPassesDomainValidator() throws {
    let list = try GamblingListLoader.decode(Self.bundled())
    for entry in list.entries {
      #expect(DomainValidator.normalise(entry.domain) == entry.domain, "\(entry.domain)")
      // Bare domains only until PF-13 device check 1 settles www./m. (no doubled entries).
      #expect(!entry.domain.hasPrefix("www.") && !entry.domain.hasPrefix("m."), "\(entry.domain)")
    }
  }

  @Test func licensedSwissRankFirstThenSwissLotteries() throws {
    let list = try GamblingListLoader.decode(Self.bundled())
    let ordered = list.entries.sorted { $0.priority < $1.priority }.map(\.source)
    let licensed = ordered.prefix { $0 == .licensedCH }
    #expect(licensed.count == 10)
    let lottery = ordered.dropFirst(licensed.count).prefix { $0 == .lotteryCH }
    #expect(!lottery.isEmpty)
    let rest = ordered.dropFirst(licensed.count + lottery.count)
    #expect(rest.allSatisfy { $0 != .licensedCH && $0 != .lotteryCH })
    // The ten licensed Swiss online casinos from PRD WB-2 (ESBK page, re-checked 2026-12-05).
    let licensedDomains = Set(
      list.entries.filter { $0.source == .licensedCH }.map(\.domain))
    #expect(
      licensedDomains == [
        "7melons.ch", "online.swisscasinos.ch", "admiral.ch", "casineo.ch", "casino777.ch",
        "jackpots.ch", "mycasino.ch", "pasino.ch", "starvegas.ch", "swiss4win.ch",
      ])
  }

  @Test func plannerAppliesTheWholeBundledList() throws {
    let list = try GamblingListLoader.decode(Self.bundled())
    let plan = try WebFilterPlanner.plan(
      filters: [.defaultSetting(for: .gambling)], gamblingDomains: list.orderedDomains)
    #expect(plan.domains.count == WebFilterPlanner.gamblingDomainCap)
    #expect(plan.domains.contains("mycasino.ch"))
    let summary = WebFilterPlanner.gamblingListSummary(list)
    #expect(summary == GamblingListSummary(version: list.version, checked: "2026-12-05", count: 40))
  }

  // MARK: Loader rules

  @Test func orderedDomainsSortsByPriorityNormalisesAndDropsInvalidAndDuplicates() {
    let list = GamblingListResource(
      version: 1, checked: "2026-12-05", sources: ["https://example.org"],
      entries: [
        Self.entry("third.example", 3),
        Self.entry(" First.Example. ", 1),
        Self.entry("not a domain", 2),
        Self.entry("first.example", 4),
        Self.entry("tie-a.example", 5),
        Self.entry("tie-b.example", 5),
      ])
    #expect(
      GamblingListLoader.orderedDomains(list) == [
        "first.example", "third.example", "tie-a.example", "tie-b.example",
      ])
  }

  @Test func summaryCountsOnlyAppliedDomains() {
    let entries =
      (1...45).map { Self.entry("bet\($0).example", $0) } + [Self.entry("bad domain", 46)]
    let list = GamblingListResource(
      version: 3, checked: "2026-12-05", sources: ["https://example.org"], entries: entries)
    #expect(WebFilterPlanner.gamblingListSummary(list).count == 40)
    let short = GamblingListResource(
      version: 3, checked: "2026-12-05", sources: ["https://example.org"],
      entries: Array(entries.prefix(5)) + [Self.entry("bad domain", 9)])
    #expect(WebFilterPlanner.gamblingListSummary(short).count == 5)
  }

  @Test func malformedJSONThrows() {
    #expect(throws: (any Error).self) {
      try GamblingListLoader.decode(Data("{\"version\": 1,".utf8))
    }
    #expect(throws: (any Error).self) { try GamblingListLoader.decode(Data("[]".utf8)) }
  }

  @Test func unknownSourceThrows() throws {
    let data = try Self.edited { root in
      var entries = try #require(root["entries"] as? [[String: Any]])
      entries[0]["source"] = "casinoBlog"
      root["entries"] = entries
    }
    #expect(throws: DecodingError.self) { try GamblingListLoader.decode(data) }
  }

  @Test func headerIsValidated() throws {
    #expect(throws: GamblingListLoader.Invalid.version(0)) {
      try GamblingListLoader.decode(Self.edited { $0["version"] = 0 })
    }
    #expect(throws: GamblingListLoader.Invalid.checkedDate("2026-02-30")) {
      try GamblingListLoader.decode(Self.edited { $0["checked"] = "2026-02-30" })
    }
    #expect(throws: GamblingListLoader.Invalid.noSources) {
      try GamblingListLoader.decode(Self.edited { $0["sources"] = [String]() })
    }
    #expect(throws: GamblingListLoader.Invalid.noEntries) {
      try GamblingListLoader.decode(Self.edited { $0["entries"] = [[String: Any]]() })
    }
    #expect(throws: DecodingError.self) {
      try GamblingListLoader.decode(Self.edited { $0["checked"] = nil })
    }
  }

  @Test func noteIsOptional() throws {
    let json = """
      {"version": 1, "checked": "2026-12-05", "sources": ["https://example.org"],
       "entries": [{"domain": "bet.example", "priority": 1, "source": "gespa"}]}
      """
    let list = try GamblingListLoader.decode(Data(json.utf8))
    #expect(
      list.entries == [
        GamblingListResource.Entry(domain: "bet.example", priority: 1, source: .gespa)
      ])
  }
}

@Suite("PF-13 filter budget")
struct WebFilterBudgetTests {
  @Test func capsSumToFilterBudget() {
    #expect(WebFilterPlanner.capsFillFilterBudget)
    #expect(
      WebFilterPlanner.gamblingDomainCap + WebFilterPlanner.customDomainCap
        == WebFilterPlanner.filterDomainCap)
    #expect(WebFilterPlanner.filterDomainCap == 50)
    #expect(WebFilterPlanner.filterDomainCap == TokenLimit.webFilterDomains)
  }
}
