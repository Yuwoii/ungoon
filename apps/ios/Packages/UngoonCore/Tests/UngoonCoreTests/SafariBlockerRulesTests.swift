import Foundation
import Testing

@testable import UngoonCore

/// Note 09 §5.2 / §5.3 shape A rule builder, §10 tests.
@Suite("Step 7 §5 Safari blocker rule builder")
struct SafariBlockerRulesTests {
  let lists = SafariBlockerLists(
    porn: ["Porn-B.com", "porn-a.com", "www.porn-a.com", "cdn.porn-b.com", "not a domain"],
    gambling: ["bet.ch", "*.casino.ch", "bücher.de", "bet.ch."])

  func build(
    _ categories: Set<SafariBlockerCategory> = [.porn, .gambling], own: [String] = [],
    lists: SafariBlockerLists? = nil
  ) throws -> SafariBlockerRuleSet {
    try SafariBlockerRules.build(categories: categories, ownSites: own, lists: lists ?? self.lists)
  }

  func json(_ set: SafariBlockerRuleSet) throws -> [[String: Any]] {
    try #require(JSONSerialization.jsonObject(with: set.data) as? [[String: Any]])
  }

  func ifDomains(_ set: SafariBlockerRuleSet) throws -> [String] {
    try json(set).dropFirst().flatMap { rule in
      ((rule["trigger"] as? [String: Any])?["if-domain"] as? [String]) ?? []
    }
  }

  /// 0-padded synthetic domains, e.g. "d000123.example-list.com" (shuffled by a fixed permutation).
  static func syntheticDomains(_ count: Int) -> [String] {
    (0..<count).map { "d\(String(format: "%06d", ($0 * 7_919) % count)).list\($0 % 13).com" }
  }

  @Test func s52ByteStableForFixedInput() throws {
    let expected =
      #"[{"trigger":{"url-filter":"^https?://example\\.com/.*cb-7b1f3c"},"action":{"type":"block"}},"#
      + #"{"trigger":{"url-filter":".*","if-domain":["*bet.ch","*casino.ch","*mine.org","*porn-a.com","#
      + #""*porn-b.com","*xn--bcher-kva.de"]},"action":{"type":"block"}}]"#
    let set = try build(own: ["Mine.org", "sub.porn-a.com"])
    #expect(String(decoding: set.data, as: UTF8.self) == expected)
    // Same input in another order and as a Set → same bytes.
    let shuffled = SafariBlockerLists(
      porn: lists.porn.reversed(), gambling: lists.gambling.reversed())
    let again = try SafariBlockerRules.build(
      categories: [.gambling, .porn], ownSites: Set(["sub.porn-a.com", "Mine.org"]), lists: shuffled
    )
    #expect(again.data == set.data)
    #expect(set.ruleCount == 2)
    #expect(set.domainCount == 6)
    #expect(set.invalidEntries == 1)
  }

  @Test func s52CanaryFirstAndFallbackIsCanaryOnly() throws {
    let set = try build()
    let rules = try json(set)
    let canary = try #require(rules.first?["trigger"] as? [String: Any])
    #expect(canary["url-filter"] as? String == #"^https?://example\.com/.*cb-7b1f3c"#)
    #expect(SafariBlockerRules.fallbackJSON == "[" + SafariBlockerRules.canaryRuleJSON + "]")
    let fallback = try #require(
      JSONSerialization.jsonObject(with: SafariBlockerRules.fallbackRules) as? [[String: Any]])
    #expect(fallback.count == 1)
    // No category and no own site → exactly the fallback.
    let empty = try build([], own: [])
    #expect(empty.data == SafariBlockerRules.fallbackRules)
    #expect(!SafariBlockerRules.isNeeded(categories: [], ownSites: [String]()))
    #expect(SafariBlockerRules.isNeeded(categories: [], ownSites: ["a.ch"]))
  }

  @Test func s64CanaryTokenIsNeutral() {
    for text in [SafariBlockerRules.canaryURL, SafariBlockerRules.canaryRuleJSON] {
      #expect(!text.lowercased().contains("ungoon"))
    }
    #expect(SafariBlockerRules.canaryURL.hasPrefix("https://example.com/"))
  }

  @Test func s64ControlDomainIsNeverBlocked() throws {
    let set = try build([], own: ["example.com", "www.example.com", "a.example.com", "real.ch"])
    #expect(try ifDomains(set) == ["*real.ch"])
  }

  @Test func s51PunycodeLowercaseAndWildcard() throws {
    let domains = try ifDomains(try build())
    for domain in domains {
      #expect(domain.hasPrefix("*"))
      #expect(domain.utf8.allSatisfy { $0 < 0x80 })
      #expect(domain == domain.lowercased())
    }
    #expect(domains.contains("*xn--bcher-kva.de"))
    #expect(Punycode.encode("bücher") == "bcher-kva")
    #expect(Punycode.encode("münchen") == "mnchen-3ya")
    #expect(Punycode.toASCII("中国") == "xn--fiqs8s")
    #expect(Punycode.toASCII("BÜCHER。DE") == "xn--bcher-kva.de")
    #expect(SafariBlockerRules.normalise("  *.WWW.Example.org. ") == "example.org")
    #expect(SafariBlockerRules.normalise("www.ch") == "www.ch")
    #expect(SafariBlockerRules.normalise("http://x.com") == nil)
  }

  /// The ASCII byte path added to `DomainValidator.normalise` for the big lists answers exactly like the original
  /// Character path.
  @Test func asciiFastPathMatchesCharacterPath() {
    let samples = [
      "example.com", " Example.COM. ", "\texample.ch\r\n", "a.b", "a.1", "1.a", "-a.com", "a-.com",
      "a..com",
      ".com", "com", "", " ", ".", "a.com..", "UPPER-case.Org", "x.co_m", "a b.com", "http://x.com",
      "x.com/", String(repeating: "a", count: 63) + ".ch",
      String(repeating: "a", count: 64) + ".ch",
      String(repeating: "abcdefghi.", count: 25) + "com",
      String(repeating: "abcdefghi.", count: 26) + "com",
      "xn--bcher-kva.de", "123.456", "a.b-c", "a\r\nb.com", "a.b.\n",
    ]
    for sample in samples {
      #expect(
        DomainValidator.normaliseASCII(sample) == DomainValidator.normaliseCharacters(sample),
        "\(sample.debugDescription)")
    }
  }

  @Test func s52DedupeAndParentPruning() throws {
    let set = try build([.porn])
    // porn-a.com (+ www.), Porn-B.com, cdn.porn-b.com (covered by *porn-b.com).
    #expect(try ifDomains(set) == ["*porn-a.com", "*porn-b.com"])
  }

  @Test func s52CategoryOnOff() throws {
    #expect(
      try ifDomains(try build([.gambling])) == ["*bet.ch", "*casino.ch", "*xn--bcher-kva.de"])
    #expect(try ifDomains(try build([.porn])).count == 2)
    let filters = [WebFilterSetting(adultFilter: true), WebFilterSetting(gamblingList: true)]
    #expect(SafariBlockerCategory.enabled(by: filters) == [.porn, .gambling])
    #expect(SafariBlockerCategory.enabled(by: [.off]).isEmpty)
  }

  @Test func s64OwnSitesMergedAndCappedAt500() throws {
    let own = (0..<520).map { "own\(String(format: "%03d", $0)).ch" }
    let set = try build([], own: own.reversed())
    #expect(set.ownSiteCount == 500)
    #expect(set.ownSitesOverCap == 20)
    let domains = try ifDomains(set)
    #expect(domains.first == "*own000.ch")
    #expect(domains.last == "*own499.ch")
  }

  @Test func s53ShapeAChunksOf5000() throws {
    let domains = Self.syntheticDomains(12_345)
    let set = try build([.porn], lists: SafariBlockerLists(porn: domains))
    let rules = try json(set)
    #expect(rules.count == 1 + 3)
    #expect(set.ruleCount == rules.count)
    let sizes = rules.dropFirst().map {
      (($0["trigger"] as? [String: Any])?["if-domain"] as? [String])?.count ?? 0
    }
    #expect(sizes == [5_000, 5_000, 2_345])
    for rule in rules.dropFirst() {
      #expect((rule["trigger"] as? [String: Any])?["url-filter"] as? String == ".*")
      #expect((rule["action"] as? [String: Any])?["type"] as? String == "block")
    }
    let all = try ifDomains(set)
    #expect(all == all.sorted())
    #expect(set.ruleCount <= SafariBlockerRules.maxRules)
  }

  @Test(arguments: [47_000, 100_000])
  func s10BuildTimeMeasured(count: Int) throws {
    let porn = Self.syntheticDomains(count - 4_820)
    let gambling = Self.syntheticDomains(4_820).map { "g" + $0 }
    let lists = SafariBlockerLists(porn: porn, gambling: gambling)
    let own = (0..<500).map { "own\($0).ch" }
    let clock = ContinuousClock()
    var set: SafariBlockerRuleSet?
    let elapsed = try clock.measure {
      set = try SafariBlockerRules.build(
        categories: [.porn, .gambling], ownSites: own, lists: lists)
    }
    let built = try #require(set)
    let seconds =
      Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
    print(
      "SafariBlockerRules.build \(count) domains (+500 own): "
        + String(format: "%.3f s", seconds)
        + ", \(built.ruleCount) rules, \(built.data.count) bytes")
    #expect(built.domainCount == count + 500)
    #expect(built.ruleCount == 1 + (count + 500 + 4_999) / 5_000)
    #expect(seconds < 20, "generous bound for a debug build on the NUC")
  }
}
