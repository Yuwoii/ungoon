import Foundation
import Testing

@testable import UngoonCore

/// Plan 09 §5.2 / §5.3 / §10: the on-device rule builder (shape A).
@Suite("Safari blocker rules (plan 09 §5.2, §5.3)")
struct SafariBlockerRulesTests {
  static let gambling = ["casino.example", "bet.example", "xn--bcher-kva.example"]
  static let porn = ["adult.example", "bet.example"]
  static let lists = SafariBlockerLists(
    version: 3, date: "2026-12-09", domains: [.gambling: gambling, .porn: porn])

  static let canary =
    #"{"trigger":{"url-filter":"^https?://example\\.com/.*check-5b1d9e7a"},"action":{"type":"block"}}"#

  static func text(_ data: Data) -> String { String(bytes: data, encoding: .utf8) ?? "" }

  /// The decoded rule array (`[[String: Any]]`).
  static func decoded(_ data: Data) throws -> [[String: Any]] {
    try #require(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
  }

  /// Every `if-domain` entry of every rule, in file order.
  static func ifDomains(_ data: Data) throws -> [String] {
    try decoded(data).flatMap { rule -> [String] in
      let trigger = rule["trigger"] as? [String: Any]
      return trigger?["if-domain"] as? [String] ?? []
    }
  }

  /// `*<name>.example` for each name.
  static func starred(_ names: String...) -> [String] { names.map { "*\($0).example" } }

  /// `number` with leading zeros (plain Swift, so it reads the same on Linux).
  static func padded(_ number: Int, width: Int) -> String {
    let digits = String(number)
    return String(repeating: "0", count: max(0, width - digits.count)) + digits
  }

  /// `count` distinct, valid, sorted domains: `site0000000.example`, `site0000001.example`, …
  static func synthetic(_ count: Int) -> [String] {
    (0..<count).map { "site\(padded($0, width: 7)).example" }
  }

  static func pornOnly(_ domains: [String]) -> SafariBlockerLists {
    SafariBlockerLists(version: 1, date: "2026-12-09", domains: [.porn: domains])
  }

  // MARK: Golden bytes

  @Test func build_goldenBytes_forAFixedInput() {
    let data = SafariBlockerRules.build(
      categories: [.gambling, .porn], ownSites: ["Own.Example", "adult.example"],
      lists: Self.lists)
    let expected =
      #"[{"trigger":{"url-filter":".*","if-domain":["*adult.example","*bet.example","#
      + #""*casino.example","*own.example","*xn--bcher-kva.example"]},"action":{"type":"block"}},"#
      + Self.canary + "]"
    #expect(Self.text(data) == expected)
  }

  @Test func build_sameInput_givesTheSameBytes_whateverTheInputOrder() {
    let first = SafariBlockerRules.build(
      categories: [.porn, .gambling], ownSites: ["b.example", "a.example"], lists: Self.lists)
    let reordered = SafariBlockerLists(
      version: 3, date: "2026-12-09",
      domains: [.porn: Array(Self.porn.reversed()), .gambling: Array(Self.gambling.reversed())])
    let second = SafariBlockerRules.build(
      categories: [.gambling, .porn], ownSites: ["a.example", "b.example", "A.example"],
      lists: reordered)
    #expect(first == second)
    #expect(SafariBlockerRules.fingerprint(of: first) == SafariBlockerRules.fingerprint(of: second))
  }

  @Test func build_goldenFingerprint_for12345Domains() {
    // Three `if-domain` rules (5,000 + 5,000 + 2,345), then the canary. The digest was computed independently
    // (Python, hashlib) from the same input. A changed digest means the bytes changed and every phone reloads
    // its rules after the update: change it on purpose only.
    let set = SafariBlockerRules.ruleSet(
      categories: [.porn], ownSites: [], lists: Self.pornOnly(Self.synthetic(12_345)))
    #expect(set.ruleCount == 4)
    #expect(set.domainCount == 12_345)
    #expect(
      set.fingerprint == "7de5164d9006b9f83c9e1e42e09b4f17aaec52a8de54a6862018a00514568f94")
  }

  // MARK: Shape

  @Test func build_canaryRuleIsLast_andIsTheOnlyRuleWithoutIfDomain() throws {
    // Review H2: last, so a blocked canary proves the whole built file is compiled.
    let data = SafariBlockerRules.build(categories: [.gambling], ownSites: [], lists: Self.lists)
    #expect(Self.text(data).hasSuffix("," + SafariBlockerRules.canaryRule + "]"))
    #expect(SafariBlockerRules.canaryRule == Self.canary)
    let rules = try Self.decoded(data)
    let last = try #require(rules.last?["trigger"] as? [String: Any])
    #expect(last["url-filter"] as? String == #"^https?://example\.com/.*check-5b1d9e7a"#)
    #expect(last["if-domain"] == nil)
    for rule in rules.dropLast() {
      let trigger = try #require(rule["trigger"] as? [String: Any])
      #expect(trigger["url-filter"] as? String == ".*")
      #expect(trigger["if-domain"] is [String])
    }
    for rule in rules {
      #expect((rule["action"] as? [String: String]) == ["type": "block"])
    }
  }

  @Test func canary_isNeutral_andTheControlAddressIsNotBlockedByIt() {
    let canary = SafariBlockerRules.canaryAddress
    #expect(canary == "https://example.com/?check-5b1d9e7a")
    #expect(SafariBlockerRules.controlAddress == "https://example.com/")
    #expect(SafariBlockerRules.canaryURL.absoluteString == canary)
    #expect(SafariBlockerRules.controlURL.absoluteString == SafariBlockerRules.controlAddress)
    #expect(SafariBlockerRules.canaryURL.host == "example.com")
    // Owner decision 3 (2026-12-08): the token never names the app.
    for word in ["ungoon", "goon", "phish"] {
      #expect(!canary.lowercased().contains(word))
      #expect(!SafariBlockerRules.canaryRule.lowercased().contains(word))
    }
    #expect(canary.contains(SafariBlockerRules.canaryToken))
    #expect(SafariBlockerRules.canaryRule.contains(SafariBlockerRules.canaryToken))
    #expect(!SafariBlockerRules.controlAddress.contains(SafariBlockerRules.canaryToken))
  }

  @Test func canaryOnly_isAValidRuleArrayWithOnlyTheCanary() throws {
    let rules = try Self.decoded(SafariBlockerRules.canaryOnly)
    #expect(rules.count == 1)
    #expect(Self.text(SafariBlockerRules.canaryOnly) == "[" + Self.canary + "]")
    // Nothing switched on = only the built-rules canary (never the extension's fallback bytes).
    let empty = SafariBlockerRules.build(categories: [], ownSites: [], lists: Self.lists)
    #expect(empty == SafariBlockerRules.canaryOnly)
    #expect(empty != SafariBlockerRules.fallbackOnly)
  }

  @Test func fallback_hasItsOwnNeutralCanary_neverInABuiltFile() throws {
    // Review H2: "Test now" must tell the full rules from the extension's fallback.
    #expect(SafariBlockerRules.fallbackCanaryToken != SafariBlockerRules.canaryToken)
    #expect(!SafariBlockerRules.canaryToken.contains(SafariBlockerRules.fallbackCanaryToken))
    #expect(!SafariBlockerRules.fallbackCanaryToken.contains(SafariBlockerRules.canaryToken))
    #expect(SafariBlockerRules.fallbackCanaryAddress == "https://example.com/?check-e3a07c42")
    #expect(
      SafariBlockerRules.fallbackCanaryURL.absoluteString
        == SafariBlockerRules.fallbackCanaryAddress)
    #expect(SafariBlockerRules.fallbackCanaryURL.host == "example.com")
    for word in ["ungoon", "goon", "phish"] {
      #expect(!SafariBlockerRules.fallbackCanaryAddress.lowercased().contains(word))
      #expect(!SafariBlockerRules.fallbackCanaryRule.lowercased().contains(word))
    }
    let rules = try Self.decoded(SafariBlockerRules.fallbackOnly)
    #expect(rules.count == 1)
    #expect(
      Self.text(SafariBlockerRules.fallbackOnly) == "[" + SafariBlockerRules.fallbackCanaryRule
        + "]")
    #expect(SafariBlockerRules.fallbackCanaryRule.contains(SafariBlockerRules.fallbackCanaryToken))
    #expect(!SafariBlockerRules.fallbackCanaryRule.contains(SafariBlockerRules.canaryToken))
    #expect(!SafariBlockerRules.controlAddress.contains(SafariBlockerRules.fallbackCanaryToken))
    let built = SafariBlockerRules.build(
      categories: [.gambling, .porn], ownSites: ["own.example"], lists: Self.lists)
    #expect(!Self.text(built).contains(SafariBlockerRules.fallbackCanaryToken))
    #expect(Self.text(built).contains(SafariBlockerRules.canaryToken))
  }

  @Test func build_everyDomainHasTheStarPrefix_isSorted_andUnique() throws {
    let data = SafariBlockerRules.build(
      categories: [.gambling, .porn], ownSites: ["bet.example", "zzz.example"], lists: Self.lists)
    let entries = try Self.ifDomains(data)
    #expect(entries.allSatisfy { $0.hasPrefix("*") && !$0.dropFirst().contains("*") })
    #expect(entries == entries.sorted())
    #expect(Set(entries).count == entries.count)
    // `bet.example` is on both lists and an own site: one entry.
    #expect(entries.filter { $0 == "*bet.example" }.count == 1)
    #expect(entries.count == 5)
  }

  @Test func build_onlyLowercaseASCII_reachesTheRules() throws {
    // WebKit rejects the whole file on one non-lowercase-ASCII domain (JSONDomainNotLowerCaseASCII).
    var dirty = ["UPPER.Example", "bücher.example", "xn--bcher-kva.example", "has space.example"]
    dirty += ["quote\".example", "back\\slash.example", "-bad.example", "nodot"]
    dirty += ["trailing.example.", " padded.example "]
    let data = SafariBlockerRules.build(
      categories: [.porn], ownSites: ["Ünï.example", "MIXED.example"], lists: Self.pornOnly(dirty))
    let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-.*".utf8)
    for entry in try Self.ifDomains(data) {
      #expect(entry.utf8.allSatisfy { allowed.contains($0) }, "\(entry)")
    }
    let expected = Self.starred("mixed", "padded", "trailing", "upper", "xn--bcher-kva")
    #expect(try Self.ifDomains(data) == expected)
    #expect(data.allSatisfy { $0 < 0x80 })
  }

  @Test func build_categoryOnOff_addsOnlyThatList() throws {
    let none = SafariBlockerRules.ruleSet(categories: [], ownSites: [], lists: Self.lists)
    #expect(none.domainCount == 0)
    #expect(none.ruleCount == 1)
    let gambling = SafariBlockerRules.build(
      categories: [.gambling], ownSites: [], lists: Self.lists)
    #expect(try Self.ifDomains(gambling) == Self.starred("bet", "casino", "xn--bcher-kva"))
    let porn = SafariBlockerRules.build(categories: [.porn], ownSites: [], lists: Self.lists)
    #expect(try Self.ifDomains(porn) == Self.starred("adult", "bet"))
    // Own sites are in even when no category is on.
    let own = SafariBlockerRules.build(
      categories: [], ownSites: ["mine.example"], lists: Self.lists)
    #expect(try Self.ifDomains(own) == Self.starred("mine"))
  }

  @Test func categories_followTheModuleWebFilters() {
    let porn = WebFilterSetting(adultFilter: true)
    let gambling = WebFilterSetting(gamblingList: true)
    let custom = WebFilterSetting(customDomains: ["a.example"])
    #expect(SafariBlockerCategory.enabled(by: []).isEmpty)
    #expect(SafariBlockerCategory.enabled(by: [.off, custom]).isEmpty)
    #expect(SafariBlockerCategory.enabled(by: [porn]) == [.porn])
    #expect(SafariBlockerCategory.enabled(by: [gambling, custom]) == [.gambling])
    #expect(SafariBlockerCategory.enabled(by: [porn, gambling]) == [.gambling, .porn])
  }

  @Test func build_chunksOf5000DomainsPerRule() throws {
    #expect(SafariBlockerRules.domainsPerRule == 5_000)
    let set = SafariBlockerRules.ruleSet(
      categories: [.porn], ownSites: [], lists: Self.pornOnly(Self.synthetic(10_001)))
    let rules = try Self.decoded(set.data)
    #expect(rules.count == 4)
    #expect(set.ruleCount == 4)
    let sizes = rules.dropLast().map { rule in
      ((rule["trigger"] as? [String: Any])?["if-domain"] as? [String])?.count ?? 0
    }
    #expect(sizes == [5_000, 5_000, 1])
    #expect(try Self.ifDomains(set.data) == Self.synthetic(10_001).map { "*" + $0 })
  }

  @Test func build_ruleCountNeverExceedsTheWebKitCap() throws {
    #expect(SafariBlockerRules.maxRules == 150_000)
    // The cap with small numbers: 3 rules of 2 domains = 2 domain rules + canary = 4 domains at most.
    let set = SafariBlockerRules.serialise(Self.synthetic(9), domainsPerRule: 2, maxRules: 3)
    #expect(set.ruleCount == 3)
    #expect(set.domainCount == 4)
    #expect(try Self.decoded(set.data).count == 3)
    #expect(try Self.ifDomains(set.data) == Self.synthetic(4).map { "*" + $0 })
    // Real sizes stay far below it: 100,000 domains are 21 rules.
    let big = SafariBlockerRules.ruleSet(
      categories: [.porn], ownSites: [], lists: Self.pornOnly(Self.synthetic(100_000)))
    #expect(big.ruleCount == 21)
    #expect(big.ruleCount <= SafariBlockerRules.maxRules)
  }

  // MARK: Own sites

  @Test func ownSites_first10StayInScreenTime_first500GoToSafari() {
    #expect(SafariBlockerRules.ownSiteCap == 500)
    #expect(SafariBlockerRules.screenTimeOwnSiteCap == WebFilterPlanner.customDomainCap)
    #expect(SafariBlockerRules.screenTimeOwnSiteCap == 10)
    let sites = (0..<520).map { "own\($0).example" }
    let split = SafariBlockerOwnSites.split(sites)
    #expect(split.screenTime == Array(sites.prefix(10)))
    #expect(split.safari == Array(sites.prefix(500)))
    #expect(split.overflow == 20)
    #expect(split.invalid == 0)
    #expect(SafariBlockerOwnSites.sitesLeft(sites) == 0)
    #expect(SafariBlockerOwnSites.sitesLeft(Array(sites.prefix(3))) == 497)
  }

  @Test func ownSites_areNormalised_deduplicatedInOrder_invalidOnesCounted() {
    var sites = ["B.example", "a.example", "b.example.", "not a domain"]
    sites += ["bücher.example", " c.example "]
    let split = SafariBlockerOwnSites.split(sites)
    #expect(split.safari == ["b.example", "a.example", "c.example"])
    #expect(split.screenTime == ["b.example", "a.example", "c.example"])
    #expect(split.invalid == 2)
    #expect(split.overflow == 0)
  }

  @Test func build_ownSitesAreMerged_andCappedAt500() throws {
    let sites = (0..<520).map { "own\(Self.padded($0, width: 3)).example" }
    let data = SafariBlockerRules.build(categories: [.porn], ownSites: sites, lists: Self.lists)
    let entries = try Self.ifDomains(data)
    #expect(entries.count == 502)
    #expect(entries.contains("*own499.example"))
    #expect(!entries.contains("*own500.example"))
    #expect(entries.contains("*adult.example"))
    #expect(entries == entries.sorted())
  }

  @Test func ruleSet_countsMatchTheBytes() throws {
    let set = SafariBlockerRules.ruleSet(
      categories: [.gambling, .porn], ownSites: ["own.example"], lists: Self.lists)
    #expect(set.domainCount == 5)
    #expect(set.ruleCount == 2)
    #expect(try Self.ifDomains(set.data).count == set.domainCount)
    #expect(set.fingerprint == SafariBlockerRules.fingerprint(of: set.data))
    #expect(set.fingerprint.count == 64)
  }
}
