import Foundation

/// The categories the Safari list covers (note 09 §2, §5.1): Porn = the careful list (~42k), Gambling = curated
/// Swiss + ESBK + Gespa (~4,820). Device-only: never Encodable for the network (D7).
public enum SafariBlockerCategory: String, Sendable, Hashable, CaseIterable, Comparable {
  case porn
  case gambling

  public static func < (lhs: Self, rhs: Self) -> Bool {
    allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
  }

  /// Which bundled lists the modules' web filters switch on (WB-1 adult filter → porn, WB-2 list → gambling,
  /// combined like WB-5).
  public static func enabled(by filters: [WebFilterSetting]) -> Set<SafariBlockerCategory> {
    let combined = WebFilterSetting.combined(filters)
    var result: Set<SafariBlockerCategory> = []
    if combined.adultFilter { result.insert(.porn) }
    if combined.gamblingList { result.insert(.gambling) }
    return result
  }
}

/// The bundled domain lists (`blocker/porn.txt`, `blocker/gambling.txt`, one domain per line, shipped with app
/// releases only, note 09 §5.1 step 7).
public struct SafariBlockerLists: Sendable, Hashable {
  public var porn: [String]
  public var gambling: [String]

  public init(porn: [String] = [], gambling: [String] = []) {
    self.porn = porn
    self.gambling = gambling
  }

  public func domains(for category: SafariBlockerCategory) -> [String] {
    switch category {
    case .porn: porn
    case .gambling: gambling
    }
  }

  /// One entry per line; blank lines and lines starting with `#` are skipped, surrounding spaces trimmed. Entries
  /// are not validated here (the builder does that).
  public static func parseListFile(_ text: String) -> [String] {
    text.split(whereSeparator: \.isNewline).compactMap { line in
      let entry = line.trimmingCharacters(in: .whitespaces)
      return entry.isEmpty || entry.hasPrefix("#") ? nil : entry
    }
  }
}

/// What `SafariBlockerRules.build` produced. Device-only (holds domains), never logged beyond the counts.
public struct SafariBlockerRuleSet: Sendable, Hashable {
  /// The rule JSON (`blocker/rules.json`), the built-rules canary as the last rule.
  public var data: Data
  /// Rules in `data` (canary included).
  public var ruleCount: Int
  /// Distinct domains in the grouped rules.
  public var domainCount: Int
  /// Own sites that made it in (≤ `SafariBlockerRules.ownSiteCap`).
  public var ownSiteCount: Int
  /// Valid own sites left out because of the cap.
  public var ownSitesOverCap: Int
  /// Entries (list or own) that were not a valid domain and were skipped.
  public var invalidEntries: Int
}

public enum SafariBlockerRulesError: Error, Sendable, Hashable {
  /// The output would exceed WebKit's 150,000 rules per extension (cannot happen with shape A below 750M
  /// domains; kept as a guarantee, note 09 §5.2).
  case tooManyRules(Int)
}

/// On-device rule builder, shape A (note 09 §5.2, §5.3; owner decision 2026-12-08).
///
/// Output: a JSON array of grouped `if-domain` rules of at most `domainsPerRule` domains each, every domain written as
/// `*domain` (domain and subdomains), then the built-rules canary as the LAST rule (review H2: Safari compiles the
/// file as a whole, so a blocked canary proves this file, not the extension's `fallback.json`, is loaded). Domains are
/// normalised (IDNA → Punycode, lowercase, `www.` and a leading `*.` stripped, `DomainValidator`), de-duplicated,
/// pruned when a parent domain is listed too, and sorted (byte order). Same input → same bytes, so "unchanged"
/// means "no reload" (`applyRules`).
public enum SafariBlockerRules {
  /// Shape A: domains per grouped rule (spike: 47k = 11 rules, 841 KB).
  public static let domainsPerRule = 5_000
  /// WebKit's hard cap per content-blocker extension (verified in source).
  public static let maxRules = 150_000
  /// Own sites in the Safari list (note 09 §6.4, default decision §13; the first 10 also stay in Screen Time).
  public static let ownSiteCap = 500

  /// "Test now" (§6.4): the sheet loads this URL; the built-rules canary (last rule of every built file) blocks it.
  /// A reserved domain with a neutral token: no app name, no user data (owner decision 3, 2026-12-08). The fallback
  /// has its own token (`fallbackCanaryURL`, review H2), so a blocked `canaryURL` means the full list is loaded.
  public static let canaryURL = "https://example.com/?cb-7b1f3c"
  /// "Test now" second step (review H2): only loaded when `canaryURL` opened. Blocked = Safari runs the extension's
  /// bundled `fallback.json` only (the App Group file was missing or unreadable when Safari asked).
  public static let fallbackCanaryURL = "https://example.com/?cb-fb-2e94d0"
  /// "Test now" control load: must open while the blocker is on. `example.com` is therefore never put in a
  /// grouped rule (`isReserved`).
  public static let controlURL = "https://example.com/"
  /// The built-rules canary (always the last rule of a built file). Never in `fallback.json`.
  public static let canaryRuleJSON =
    #"{"trigger":{"url-filter":"^https?://example\\.com/.*cb-7b1f3c"},"action":{"type":"block"}}"#
  /// The fallback canary (`fallbackCanaryURL`): the only rule of `fallback.json`, never in a built file.
  public static let fallbackCanaryRuleJSON =
    #"{"trigger":{"url-filter":"^https?://example\\.com/.*cb-fb-2e94d0"},"action":{"type":"block"}}"#
  /// The fallback-canary-only ruleset: the extension's bundled `fallback.json` when the App Group file is missing or
  /// unreadable (§6.2, §9.1). Never over-blocking, never empty. Byte-equal to `fallback.json` (test).
  public static let fallbackJSON = "[" + fallbackCanaryRuleJSON + "]"
  public static var fallbackRules: Data { Data(fallbackJSON.utf8) }

  private static let groupPrefix = Array(#"{"trigger":{"url-filter":".*","if-domain":["#.utf8)
  private static let groupSuffix = Array(#"]},"action":{"type":"block"}}"#.utf8)

  /// Whether the Safari blocker is wanted at all (`expectedEnabled` in the App Group meta, §7.3).
  public static func isNeeded(
    categories: Set<SafariBlockerCategory>, ownSites: some Collection<String>
  )
    -> Bool
  {
    !categories.isEmpty || !ownSites.isEmpty
  }

  /// Builds `blocker/rules.json`.
  /// - Parameters:
  ///   - categories: the enabled lists (`SafariBlockerCategory.enabled(by:)`).
  ///   - ownSites: the user's own sites (WB-4). Above `ownSiteCap` valid distinct ones, the first `ownSiteCap` in
  ///     sorted order are kept (deterministic for a `Set`); the UI keeps the user below the cap.
  ///   - lists: the bundled lists.
  public static func build(
    categories: Set<SafariBlockerCategory>, ownSites: some Collection<String>,
    lists: SafariBlockerLists
  ) throws(SafariBlockerRulesError) -> SafariBlockerRuleSet {
    var invalid = 0
    var domains = Set<String>()
    for category in categories.sorted() {
      for entry in lists.domains(for: category) {
        if let domain = normalise(entry) {
          if !isReserved(domain) { domains.insert(domain) }
        } else {
          invalid += 1
        }
      }
    }
    var own = Set<String>()
    for entry in ownSites {
      if let domain = normalise(entry) {
        if !isReserved(domain) { own.insert(domain) }
      } else {
        invalid += 1
      }
    }
    let keptOwn = own.sorted().prefix(ownSiteCap)
    domains.formUnion(keptOwn)

    let sorted = pruneCoveredSubdomains(domains).sorted()
    let groups = (sorted.count + domainsPerRule - 1) / domainsPerRule
    let ruleCount = 1 + groups
    guard ruleCount <= maxRules else { throw .tooManyRules(ruleCount) }

    var bytes: [UInt8] = []
    bytes.reserveCapacity(64 + sorted.reduce(0) { $0 + $1.utf8.count + 4 } + groups * 80)
    bytes.append(UInt8(ascii: "["))
    var start = 0
    while start < sorted.count {
      let end = min(start + domainsPerRule, sorted.count)
      bytes.append(contentsOf: groupPrefix)
      for index in start..<end {
        if index > start { bytes.append(UInt8(ascii: ",")) }
        bytes.append(UInt8(ascii: "\""))
        bytes.append(UInt8(ascii: "*"))
        bytes.append(contentsOf: sorted[index].utf8)
        bytes.append(UInt8(ascii: "\""))
      }
      bytes.append(contentsOf: groupSuffix)
      bytes.append(UInt8(ascii: ","))
      start = end
    }
    bytes.append(contentsOf: canaryRuleJSON.utf8)
    bytes.append(UInt8(ascii: "]"))
    return SafariBlockerRuleSet(
      data: Data(bytes), ruleCount: ruleCount, domainCount: sorted.count,
      ownSiteCount: keptOwn.count, ownSitesOverCap: own.count - keptOwn.count,
      invalidEntries: invalid)
  }

  /// One entry → the lowercase-ASCII domain WebKit accepts, or nil. Trims, drops a leading `*` / `*.` / `.`, a
  /// trailing dot and a leading `www.` (when a registrable part remains; `*domain` covers `www.` anyway), converts
  /// IDN labels to Punycode (`bücher.de` → `xn--bcher-kva.de`), then validates with `DomainValidator.normalise`
  /// (the same rule as WB-4 own sites).
  public static func normalise(_ entry: String) -> String? {
    var text = Substring(entry)
    while let first = text.first, first == "*" || first == "." || first.isWhitespace {
      text.removeFirst()
    }
    guard !text.isEmpty else { return nil }
    // Lists arrive as ASCII (Punycode already, WP2): skip the IDNA step for them.
    let ascii = text.utf8.allSatisfy { $0 < 0x80 } ? String(text) : Punycode.toASCII(String(text))
    guard let ascii, var domain = DomainValidator.normalise(ascii) else { return nil }
    if domain.hasPrefix("www."), domain.dropFirst(4).contains(".") { domain.removeFirst(4) }
    return domain
  }

  /// `example.com` and its subdomains carry the "Test now" control load and are never blocked by the list.
  static func isReserved(_ domain: String) -> Bool {
    domain == "example.com" || domain.hasSuffix(".example.com")
  }

  /// Drops `a.b.com` when `b.com` is in the set (`*b.com` already covers it).
  static func pruneCoveredSubdomains(_ domains: Set<String>) -> [String] {
    domains.filter { domain in
      let bytes = Array(domain.utf8)
      let dots = bytes.indices.filter { bytes[$0] == UInt8(ascii: ".") }
      // Every parent with at least two labels: after each dot but the last.
      for dot in dots.dropLast()
      where domains.contains(String(decoding: bytes[(dot + 1)...], as: UTF8.self)) {
        return false
      }
      return true
    }
  }
}
