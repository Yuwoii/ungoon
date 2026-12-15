import Foundation

/// The lists of the URL filter (plan 08 §5 step 2). Device-only and deliberately not `Codable`: a category must
/// never end up in a payload (D7). Same two lists as the Safari blocker (plan 10 U2: one source snapshot).
public enum UrlFilterCategory: String, Sendable, Hashable, CaseIterable {
  case gambling
  case porn

  public init(_ category: SafariBlockerCategory) {
    switch category {
    case .gambling: self = .gambling
    case .porn: self = .porn
    }
  }
}

/// Key rules for the URL filter's dataset (plan 08 §5 step 3, §5 step 6, §14) and the device-side domain walk.
///
/// A key is a canonical host: lowercase ASCII (Punycode), no trailing dot, no leading `www.` (kept only when the
/// rest would be a public suffix), never a public suffix, a TLD from the ICANN list. The system's default parser
/// walks a URL's parent domains, so a key covers its subdomains (verified for the walk, plan 08 §4.1; whether the
/// walk stops at multi-label suffixes such as `co.uk` is **undocumented**, §14, and `www.`-prefixed keys never
/// matching is **inferred / UNVERIFIED**). Exactly the rules of `normalise()` in
/// `scripts/safari-blocker/pipeline.py`, so both layers ship one list (shared vectors in
/// `scripts/url-filter/testdata/host-vectors.tsv`).
public enum UrlFilterKeys {
  /// Canary keys (plan 08 §5 step 6): in every dataset forever, written literally (host + path, which is why
  /// they are not canonical hosts). Apple's validation is expected to query one of them; which form it uses is
  /// **UNVERIFIED**, so both ship. Must equal `scripts/url-filter/canary.txt`.
  public static let canaries = ["apple.com/url-filter-test", "www.apple.com/url-filter-test"]

  /// One list entry → its key, or why it cannot be one.
  public static func key(
    forListEntry entry: String, psl: PublicSuffixList
  ) -> Result<String, UrlFilterHostRejection> {
    let host: String
    switch UrlFilterHost.canonical(entry) {
    case .success(let value): host = value
    case .failure(let reason): return .failure(reason)
    }
    var labels = host.split(separator: ".")
    guard let tld = labels.last, isTLDShaped(tld) else { return .failure(.invalid) }
    guard psl.icannTLDs.contains(String(tld)) else { return .failure(.unknownTld) }
    if labels.count > 2, labels[0] == "www",
      !psl.isPublicSuffix(labels.dropFirst().joined(separator: "."))
    {
      labels.removeFirst()
    }
    let key = labels.joined(separator: ".")
    guard !psl.isPublicSuffix(key) else { return .failure(.publicSuffix) }
    return .success(key)
  }

  /// The pipeline's TLD shape: 2…63 letters, or `xn--` plus 1…59 letters, digits or hyphens.
  static func isTLDShaped(_ tld: Substring) -> Bool {
    if tld.hasPrefix("xn--") {
      return (5...63).contains(tld.count)
    }
    return (2...63).contains(tld.count)
      && tld.unicodeScalars.allSatisfy { (0x61...0x7A).contains($0.value) }
  }

  /// The domain walk for one link or host: the canonical host first, then each parent down to and including its
  /// registrable domain (eTLD+1), never a public suffix. `https://m.bet365.co.uk/x` → `m.bet365.co.uk`,
  /// `bet365.co.uk`. Empty when the link has no usable host. Device-only (D7).
  public static func lookupCandidates(forLink link: String, psl: PublicSuffixList) -> [String] {
    guard let part = UrlFilterHost.hostPart(of: link),
      case .success(let host) = UrlFilterHost.canonical(part)
    else { return [] }
    let labels = host.split(separator: ".")
    let suffixCount = psl.suffixLabelCount(labels)
    guard labels.count > suffixCount else { return [] }
    return (0..<(labels.count - suffixCount)).map { labels[$0...].joined(separator: ".") }
  }

  /// Keys whose parent is also a key (`jeux.loro.ch` next to `loro.ch`); the parent covers them (plan 08 §5 step 3
  /// "drop keys whose parent is listed").
  public static func coveredKeys(in keys: Set<String>) -> Set<String> {
    keys.filter { key in
      var rest = Substring(key)
      while let dot = rest.firstIndex(of: ".") {
        rest = rest[rest.index(after: dot)...]
        if keys.contains(String(rest)) { return true }
      }
      return false
    }
  }
}

/// A device-side check against keys held in memory: which list, if any, would cover a link. For tests, the setup
/// sheet's explanations and own-site overlap hints; the system's extension does the real filtering and never asks
/// the app. Device-only (D7): it never logs or returns a link.
public struct UrlFilterMatcher: Sendable {
  private let keys: [UrlFilterCategory: Set<String>]
  private let psl: PublicSuffixList

  public init(keys: [UrlFilterCategory: Set<String>], psl: PublicSuffixList) {
    self.keys = keys
    self.psl = psl
  }

  /// The categories whose keys cover the link, in `UrlFilterCategory.allCases` order.
  public func categories(forLink link: String) -> [UrlFilterCategory] {
    let candidates = UrlFilterKeys.lookupCandidates(forLink: link, psl: psl)
    return UrlFilterCategory.allCases.filter { category in
      guard let set = keys[category] else { return false }
      return candidates.contains(where: set.contains)
    }
  }
}
