import Foundation

/// The Public Suffix List in memory (plan 08 §5 step 3 "PSL guard"; §14 "multi-label public suffixes in the domain
/// walk"). Parsed from the `public_suffix_list.dat` format; the app gets a snapshot from the bundle (written by
/// `scripts/url-filter/build-dataset.py` from the PSL commit pinned in `scripts/safari-blocker/sources.json`), so
/// there is **no network fetch at runtime**. Same algorithm as `PublicSuffixList` in
/// `scripts/safari-blocker/pipeline.py`: the longest matching rule wins, an exception rule wins over everything, the
/// implicit rule `*` makes an unknown last label a suffix of one label.
public struct PublicSuffixList: Sendable, Hashable {
  /// Plain rules (`co.uk`), ASCII.
  public let rules: Set<String>
  /// Wildcard rules without the `*.` (`*.ck` → `ck`).
  public let wildcards: Set<String>
  /// Exception rules without the `!` (`!www.ck` → `www.ck`).
  public let exceptions: Set<String>
  /// Last labels of the ICANN section: the real top-level domains.
  public let icannTLDs: Set<String>

  /// Parses the `.dat` text. Comments (`//`) and blank lines are skipped, the first whitespace-separated token of a
  /// line is the rule, Unicode rules are stored as Punycode. Rules that cannot be encoded are skipped and counted.
  /// The ICANN part is between `===BEGIN ICANN DOMAINS===` and `===END ICANN DOMAINS===`; a text without those
  /// markers counts as ICANN throughout.
  public init(text: String) {
    var rules = Set<String>()
    var wildcards = Set<String>()
    var exceptions = Set<String>()
    var tlds = Set<String>()
    let hasMarkers = text.contains("===BEGIN ICANN DOMAINS===")
    var icann = !hasMarkers
    var skipped = 0
    for raw in text.split(whereSeparator: \.isNewline) {
      let line = raw.trimmingCharacters(in: .whitespaces)
      if line.contains("===BEGIN ICANN DOMAINS===") { icann = true }
      if line.contains("===END ICANN DOMAINS===") { icann = false }
      if line.isEmpty || line.hasPrefix("//") { continue }
      guard let token = line.split(whereSeparator: \.isWhitespace).first else { continue }
      var rule = String(token).lowercased()
      var kind = 0  // 0 plain, 1 wildcard, 2 exception
      if rule.hasPrefix("!") {
        rule.removeFirst()
        kind = 2
      } else if rule.hasPrefix("*.") {
        rule.removeFirst(2)
        kind = 1
      }
      guard let ascii = Self.encodeRule(rule) else {
        skipped += 1
        continue
      }
      switch kind {
      case 1: wildcards.insert(ascii)
      case 2: exceptions.insert(ascii)
      default: rules.insert(ascii)
      }
      if icann, let tld = ascii.split(separator: ".").last { tlds.insert(String(tld)) }
    }
    self.rules = rules
    self.wildcards = wildcards
    self.exceptions = exceptions
    self.icannTLDs = tlds
    self.skippedRules = skipped
  }

  /// Rules that could not be encoded (a count; 0 for the real list).
  public let skippedRules: Int

  /// Number of labels of the public suffix of `labels` (a canonical host split at the dots).
  public func suffixLabelCount(_ labels: [Substring]) -> Int {
    var best = 1
    for index in labels.indices {
      let candidate = labels[index...].joined(separator: ".")
      if exceptions.contains(candidate) { return labels.count - index - 1 }
      let parent = labels[(index + 1)...].joined(separator: ".")
      if rules.contains(candidate) || (!parent.isEmpty && wildcards.contains(parent)) {
        best = max(best, labels.count - index)
      }
    }
    return best
  }

  /// The public suffix of a canonical host (`a.example.co.uk` → `co.uk`).
  public func publicSuffix(of host: String) -> String {
    let labels = host.split(separator: ".", omittingEmptySubsequences: false)
    let count = min(suffixLabelCount(labels), labels.count)
    return labels.suffix(count).joined(separator: ".")
  }

  /// eTLD+1 of a canonical host (`a.example.co.uk` → `example.co.uk`); nil when the host is itself a suffix.
  public func registrableDomain(of host: String) -> String? {
    let labels = host.split(separator: ".", omittingEmptySubsequences: false)
    let count = suffixLabelCount(labels)
    guard labels.count > count else { return nil }
    return labels.suffix(count + 1).joined(separator: ".")
  }

  public func isPublicSuffix(_ host: String) -> Bool {
    let labels = host.split(separator: ".", omittingEmptySubsequences: false)
    return suffixLabelCount(labels) >= labels.count
  }

  /// One rule's labels to ASCII. A wildcard inside a rule (other than the leading `*.`) is not supported by the
  /// list format and is skipped.
  static func encodeRule(_ rule: String) -> String? {
    guard !rule.isEmpty, !rule.contains("*") else { return nil }
    var labels: [String] = []
    for label in rule.split(separator: ".", omittingEmptySubsequences: false) {
      var text = String(label)
      if !text.unicodeScalars.allSatisfy(\.isASCII) {
        text = text.precomposedStringWithCompatibilityMapping.lowercased()
      }
      guard case .success(let ascii) = UrlFilterHost.canonicalLabel(text) else { return nil }
      labels.append(ascii)
    }
    return labels.joined(separator: ".")
  }
}
