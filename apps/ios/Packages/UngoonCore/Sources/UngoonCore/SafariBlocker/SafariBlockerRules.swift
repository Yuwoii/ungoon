import Foundation

/// The rule file as built on the phone, with the counts the app may log (counts only, never a domain).
public struct SafariBlockerRuleSet: Sendable, Hashable {
  /// The JSON rule array for `SafariBlockerAdapter.apply`.
  public let data: Data
  /// Distinct domains in the rules (lists + own sites).
  public let domainCount: Int
  /// Rules in the file, the canary included.
  public let ruleCount: Int

  /// SHA-256 (hex) of `data`: equal fingerprints mean equal bytes, so no reload (`SafariBlockerSync.plan`).
  public var fingerprint: String { SafariBlockerRules.fingerprint(of: data) }
}

/// The user's own sites (WB-4) split over the two layers (plan 09 §6.4): all of them (up to 500) go into the
/// Safari list, the first 10 also stay in Screen Time, the hard layer that works in every browser.
public struct SafariBlockerOwnSites: Sendable, Hashable {
  /// The first `SafariBlockerRules.screenTimeOwnSiteCap` sites, in the order they were added.
  public let screenTime: [String]
  /// The first `SafariBlockerRules.ownSiteCap` sites, in the order they were added (includes `screenTime`).
  public let safari: [String]
  /// Valid, distinct sites beyond the Safari cap (not blocked anywhere).
  public let overflow: Int
  /// Entries that are not a valid domain.
  public let invalid: Int

  /// - Parameter sites: the own sites, oldest first. Each is normalised through `DomainValidator`; duplicates
  ///   keep their first position.
  public static func split(_ sites: [String]) -> SafariBlockerOwnSites {
    var seen = Set<String>()
    var valid: [String] = []
    var invalid = 0
    for site in sites {
      guard let domain = DomainValidator.normalise(site) else {
        invalid += 1
        continue
      }
      if seen.insert(domain).inserted { valid.append(domain) }
    }
    return SafariBlockerOwnSites(
      screenTime: Array(valid.prefix(SafariBlockerRules.screenTimeOwnSiteCap)),
      safari: Array(valid.prefix(SafariBlockerRules.ownSiteCap)),
      overflow: max(0, valid.count - SafariBlockerRules.ownSiteCap), invalid: invalid)
  }

  /// How many more own sites fit into the Safari list (0 = full).
  public static func sitesLeft(_ sites: [String]) -> Int {
    SafariBlockerRules.ownSiteCap - split(sites).safari.count
  }
}

/// Builds the content blocker rule file on the device (plan 09 §5.2, §5.3). Rule shape **A**: `if-domain` rules
/// of 5,000 `*domain` entries each (`*` = the domain and its subdomains) with `url-filter` ".*" and action `block`,
/// then the canary rule **last** (Safari compiles the file as a whole, so a blocked canary proves this file is
/// loaded). Shape B (one `url-filter` per domain) is the documented fallback and is not built (ADR-0003).
///
/// Two canaries with distinct neutral tokens: `canaryRule` is in every built file and never in the extension's
/// `fallback.json`; `fallbackCanaryRule` is the only rule of `fallback.json` and never in a built file. So "Test
/// now" tells the full rules from the fallback (`SafariBlockerProbe.isBackupOnly`).
///
/// Guarantees: only valid lowercase ASCII domains (Punycode for IDNs), sorted, distinct; at most `maxRules`
/// rules; the same input gives the same bytes (hand-written JSON, no dictionary order involved).
public enum SafariBlockerRules {
  /// Domains per `if-domain` rule (decided by the spike, plan 09 §5.3).
  public static let domainsPerRule = 5_000
  /// WebKit's cap per content blocker extension.
  public static let maxRules = 150_000
  /// Own sites in the Safari list (default decision, plan 09 §6.4).
  public static let ownSiteCap = 500
  /// Own sites that also stay in Screen Time (WB-4).
  public static let screenTimeOwnSiteCap = WebFilterPlanner.customDomainCap

  /// The neutral token of the "Test now" canary of the built rules. It does not name the app (owner decision 3,
  /// 2026-12-08): when the blocker is off, the request reaches the reserved host `example.com`.
  public static let canaryToken = "check-5b1d9e7a"
  /// The address the canary rule blocks.
  public static let canaryAddress = "https://example.com/?check-5b1d9e7a"
  /// The control address on the same host. It must load, or "Test now" is inconclusive.
  public static let controlAddress = "https://example.com/"
  public static let canaryURL = URL(string: canaryAddress)!
  public static let controlURL = URL(string: controlAddress)!

  /// The fixed last rule of every built rule file. Never in `fallback.json`.
  public static let canaryRule =
    #"{"trigger":{"url-filter":"^https?://example\\.com/.*check-5b1d9e7a"},"action":{"type":"block"}}"#

  /// A rule file with only the canary: what `build` returns when nothing is on.
  public static let canaryOnly = Data(("[" + canaryRule + "]").utf8)

  /// The neutral token of the extension's fallback canary (no app name, owner decision 3).
  public static let fallbackCanaryToken = "check-e3a07c42"
  /// "Test now", third load, only when `canaryAddress` loaded: blocked = Safari has only the fallback.
  public static let fallbackCanaryAddress = "https://example.com/?check-e3a07c42"
  public static let fallbackCanaryURL = URL(string: fallbackCanaryAddress)!
  /// The only rule of the extension's bundled `fallback.json`. Never in a built file.
  public static let fallbackCanaryRule =
    #"{"trigger":{"url-filter":"^https?://example\\.com/.*check-e3a07c42"},"action":{"type":"block"}}"#
  /// The extension's bundled fallback when the App Group file is missing (never an over-blocking default, never an
  /// empty file). Byte-equal to `Extensions/SafariBlocker/fallback.json` (`SafariBlockerBundleTests`).
  public static let fallbackOnly = Data(("[" + fallbackCanaryRule + "]").utf8)

  /// - Parameters:
  ///   - categories: the lists that are on (`SafariBlockerCategory.enabled(by:)`).
  ///   - ownSites: the user's own sites, oldest first; the first `ownSiteCap` valid ones are used.
  ///   - lists: the bundled lists.
  public static func build(
    categories: Set<SafariBlockerCategory>, ownSites: [String], lists: SafariBlockerLists
  ) -> Data {
    ruleSet(categories: categories, ownSites: ownSites, lists: lists).data
  }

  /// `build` plus the counts.
  public static func ruleSet(
    categories: Set<SafariBlockerCategory>, ownSites: [String], lists: SafariBlockerLists
  ) -> SafariBlockerRuleSet {
    var domains: [String] = []
    for category in SafariBlockerCategory.allCases where categories.contains(category) {
      domains.append(contentsOf: lists.domains(for: category))
    }
    domains.append(contentsOf: SafariBlockerOwnSites.split(ownSites).safari)
    return serialise(
      SafariBlockerLists.sortedDistinct(domains), domainsPerRule: domainsPerRule,
      maxRules: maxRules)
  }

  public static func fingerprint(of rules: Data) -> String { SafariBlockerDigest.sha256Hex(rules) }

  /// Writes the JSON. `domains` must be valid, sorted and distinct (they contain only `a-z 0-9 . -`, so nothing
  /// needs escaping). Domains beyond `(maxRules - 1) * domainsPerRule` are left out, which no real list reaches.
  static func serialise(
    _ domains: [String], domainsPerRule: Int, maxRules: Int
  ) -> SafariBlockerRuleSet {
    let capacity = max(0, maxRules - 1) * domainsPerRule
    let used = domains.prefix(capacity)
    let ruleStart = Array(#",{"trigger":{"url-filter":".*","if-domain":["#.utf8)
    let ruleEnd = Array(#"]},"action":{"type":"block"}}"#.utf8)
    let quote = UInt8(ascii: "\"")
    var bytes: [UInt8] = []
    bytes.reserveCapacity(canaryRule.utf8.count + used.count * 28 + 128)
    bytes.append(UInt8(ascii: "["))
    var ruleCount = 1
    for (index, domain) in used.enumerated() {
      let position = index % domainsPerRule
      if position == 0 {
        if index > 0 { bytes.append(contentsOf: ruleEnd) }
        // The first domain rule has no comma in front of it.
        bytes.append(contentsOf: index == 0 ? Array(ruleStart.dropFirst()) : ruleStart)
        ruleCount += 1
      } else {
        bytes.append(UInt8(ascii: ","))
      }
      bytes.append(quote)
      bytes.append(UInt8(ascii: "*"))
      bytes.append(contentsOf: domain.utf8)
      bytes.append(quote)
    }
    if !used.isEmpty {
      bytes.append(contentsOf: ruleEnd)
      bytes.append(UInt8(ascii: ","))
    }
    bytes.append(contentsOf: canaryRule.utf8)
    bytes.append(UInt8(ascii: "]"))
    return SafariBlockerRuleSet(data: Data(bytes), domainCount: used.count, ruleCount: ruleCount)
  }
}
