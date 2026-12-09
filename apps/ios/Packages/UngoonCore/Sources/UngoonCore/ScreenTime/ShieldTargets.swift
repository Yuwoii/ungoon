import Foundation

/// How many targets of each Screen Time token type a selection holds. Counts only, never identity (MO-2, PR-1).
public struct TargetCounts: Sendable, Codable, Hashable {
  public var applications: Int
  public var categories: Int
  public var webDomains: Int

  public init(applications: Int = 0, categories: Int = 0, webDomains: Int = 0) {
    self.applications = applications
    self.categories = categories
    self.webDomains = webDomains
  }

  public static let zero = TargetCounts()
  public var total: Int { applications + categories + webDomains }
  public var isEmpty: Bool { total == 0 }

  /// `true` when no type has fewer targets than in `other` (a pure addition is possible).
  public func isAtLeast(_ other: TargetCounts) -> Bool {
    applications >= other.applications && categories >= other.categories
      && webDomains >= other.webDomains
  }
}

/// Opaque handle to one module's Screen Time selection (NFR-6, ADR-0001).
///
/// `opaque` is whatever the real adapter needs to find the on-device `FamilyActivitySelection` (an encoded blob or
/// an App Group key). UngoonCore never interprets it, and it must never appear in an outbound payload (D7). The
/// fake adapter uses arbitrary bytes.
public struct ShieldTargetSet: Sendable, Codable, Hashable {
  public var opaque: Data
  public var counts: TargetCounts

  public init(opaque: Data = Data(), counts: TargetCounts = .zero) {
    self.opaque = opaque
    self.counts = counts
  }

  public static let empty = ShieldTargetSet()
}

/// The Screen Time token type a limit applies to.
public enum TokenType: String, Sendable, Codable, Hashable, CaseIterable {
  case applications, categories, webDomains
}

/// Result of checking a selection against Apple's per-type token cap (MO-3).
public enum TokenLimitStatus: Sendable, Equatable {
  case ok
  /// At or above the warning threshold in these types; suggest categories instead of single apps.
  case nearLimit([TokenType])
  /// Over the cap: the selection must not be saved; `excess` = how many items to remove per type.
  case overLimit([TokenType: Int])
}

/// Apple's shield token cap (MO-3).
///
/// Source: `research/platform-facts.md` PF-07 (**verified**, documented): `ShieldSettings.applications`,
/// `.webDomains`, `.applicationCategories` each take **at most 50 tokens per type**. Whether the cap is shared
/// across named stores is unverified, so UngoonCore assumes it is global. PF-13: string-built web domains for
/// `webContent.blockedByFilter` are also capped at 50.
public enum TokenLimit {
  /// PF-07: 50 tokens per type.
  public static let perType = 50
  /// MO-3: warn from 40 tokens per type (**Proposed**).
  public static let warningThreshold = 40
  /// PF-13: at most 50 string domains in the web content filter (curated + custom).
  public static let webFilterDomains = 50

  /// MO-3: check counts against the cap. Boundaries: 39 ok, 40 near, 50 near, 51 over.
  public static func status(for counts: TargetCounts) -> TokenLimitStatus {
    let byType: [(TokenType, Int)] = [
      (.applications, counts.applications), (.categories, counts.categories),
      (.webDomains, counts.webDomains),
    ]
    var over: [TokenType: Int] = [:]
    var near: [TokenType] = []
    for (type, count) in byType {
      if count > perType {
        over[type] = count - perType
      } else if count >= warningThreshold {
        near.append(type)
      }
    }
    if !over.isEmpty { return .overLimit(over) }
    if !near.isEmpty { return .nearLimit(near) }
    return .ok
  }
}

/// Per-module web filter (WB-1, WB-2, WB-4, WB-5). Device-only: the domain strings never leave the phone (PR-2).
public struct WebFilterSetting: Sendable, Hashable {
  /// WB-1: Apple's adult filter (Porn module).
  public var adultFilter: Bool
  /// WB-2: the shipped curated gambling list (Gambling module).
  public var gamblingList: Bool
  /// WB-4: user-added domains (validated by `DomainValidator`), on device only.
  ///
  /// Step 7 (note 09 §6.4, §13; review H1): changing this keeps `screenTimeSites` in step. A removed site leaves its
  /// Screen Time slot; added sites take a free slot of THIS setting (A to Z within one assignment) while it holds
  /// fewer than `WebFilterPlanner.customDomainCap`. The shared cap across modules is applied by
  /// `WebFilterPlanner.addingOwnSite(_:to:others:)`, the path the M9 "Add" button uses.
  public var customDomains: Set<String> {
    didSet { syncScreenTimeSites(previous: oldValue) }
  }
  /// Step 7 (review H1): the own sites that also block in Screen Time (`ungoon.web`, every browser and app), pinned
  /// when they were added and never displaced by a later site: a new site only takes a free slot, and taking a site
  /// out of here (while it stays in `customDomains`) is a weakening (`ModuleEditClassifier`, LV-10/WB-5). Always a
  /// subset of `customDomains`; at most `WebFilterPlanner.customDomainCap` (`Module.validate`).
  public private(set) var screenTimeSites: Set<String>

  /// - Parameter screenTimeSites: the pinned Screen Time sites; nil = the deterministic fallback for data without
  ///   pins: the first `customDomainCap` of `customDomains` A to Z (byte order). Kept to `customDomains`.
  public init(
    adultFilter: Bool = false, gamblingList: Bool = false, customDomains: Set<String> = [],
    screenTimeSites: Set<String>? = nil
  ) {
    self.adultFilter = adultFilter
    self.gamblingList = gamblingList
    self.customDomains = customDomains
    self.screenTimeSites =
      screenTimeSites?.intersection(customDomains) ?? Self.fallbackPins(customDomains)
  }

  public static let off = WebFilterSetting()
  public var isActive: Bool { adultFilter || gamblingList || !customDomains.isEmpty }

  /// Default per kind (WB-1, WB-2): Porn → adult filter, Gambling → curated list.
  public static func defaultSetting(for kind: ModuleKind) -> WebFilterSetting {
    switch kind {
    case .porn: WebFilterSetting(adultFilter: true)
    case .gambling: WebFilterSetting(gamblingList: true)
    default: .off
    }
  }

  /// WB-5: the combined device filter is the union of every enabled module's filter; weakening one module only
  /// removes what that module contributed. `screenTimeSites` is the union of the pins (may exceed the cap only with
  /// data that bypassed the edit path; `WebFilterPlanner.plan` caps it).
  public static func combined(_ settings: [WebFilterSetting]) -> WebFilterSetting {
    var adult = false
    var gambling = false
    var domains = Set<String>()
    var pinned = Set<String>()
    for item in settings {
      adult = adult || item.adultFilter
      gambling = gambling || item.gamblingList
      domains.formUnion(item.customDomains)
      pinned.formUnion(item.screenTimeSites)
    }
    return WebFilterSetting(
      adultFilter: adult, gamblingList: gambling, customDomains: domains, screenTimeSites: pinned)
  }

  /// Takes `domain` out of the Screen Time pins while it stays an own site (Safari only). Used by
  /// `WebFilterPlanner.addingOwnSite` when the shared cap is full; anywhere else it is a weakening.
  public mutating func unpinScreenTimeSite(_ domain: String) {
    screenTimeSites.remove(domain)
  }

  /// Pins `domain` for Screen Time when it is an own site (a strengthening).
  public mutating func pinScreenTimeSite(_ domain: String) {
    guard customDomains.contains(domain) else { return }
    screenTimeSites.insert(domain)
  }

  /// Data stored before the pins existed (and `init` without pins): A to Z once; stored with pins from then on.
  static func fallbackPins(_ domains: Set<String>) -> Set<String> {
    let cap = WebFilterPlanner.customDomainCap
    guard domains.count > cap else { return domains }
    return Set(domains.sorted().prefix(cap))
  }

  private mutating func syncScreenTimeSites(previous: Set<String>) {
    screenTimeSites.formIntersection(customDomains)
    let cap = WebFilterPlanner.customDomainCap
    for domain in customDomains.subtracting(previous).sorted() where screenTimeSites.count < cap {
      screenTimeSites.insert(domain)
    }
  }
}

extension WebFilterSetting: Codable {
  private enum CodingKeys: String, CodingKey {
    case adultFilter, gamblingList, customDomains, screenTimeSites
  }

  /// Backward compatible: data written before review H1 has no `screenTimeSites` and gets the A-to-Z fallback once.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.init(
      adultFilter: try container.decode(Bool.self, forKey: .adultFilter),
      gamblingList: try container.decode(Bool.self, forKey: .gamblingList),
      customDomains: try container.decode(Set<String>.self, forKey: .customDomains),
      screenTimeSites: try container.decodeIfPresent(Set<String>.self, forKey: .screenTimeSites))
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(adultFilter, forKey: .adultFilter)
    try container.encode(gamblingList, forKey: .gamblingList)
    try container.encode(customDomains, forKey: .customDomains)
    try container.encode(screenTimeSites, forKey: .screenTimeSites)
  }
}

/// WB-4: validation of a user-typed domain (registrable host only, no scheme/path/port, ≤ 253 characters).
public enum DomainValidator {
  /// Returns the normalised (lower-cased, trailing dot removed) domain, or nil when invalid.
  public static func normalise(_ input: String) -> String? {
    // Step 7: the Safari rule builder runs this on ~47k–100k list entries, so plain ASCII takes a byte path with the
    // same rules (`asciiFastPathMatchesCharacterPath` test). Anything else keeps the Character path below.
    if input.utf8.allSatisfy({ $0 < 0x80 }) { return normaliseASCII(input) }
    return normaliseCharacters(input)
  }

  /// The original Character-based `normalise` (any input; non-ASCII ends up rejected unless lowercasing maps it to
  /// ASCII).
  static func normaliseCharacters(_ input: String) -> String? {
    var text = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if text.hasSuffix(".") { text.removeLast() }
    guard !text.isEmpty, text.count <= 253 else { return nil }
    let labels = text.split(separator: ".", omittingEmptySubsequences: false)
    guard labels.count >= 2 else { return nil }
    let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-")
    for label in labels {
      guard (1...63).contains(label.count), label.allSatisfy({ allowed.contains($0) }),
        label.first != "-", label.last != "-"
      else { return nil }
    }
    guard let tld = labels.last, tld.contains(where: { $0.isLetter }) else { return nil }
    return text
  }

  /// `normalise` for an all-ASCII input, on bytes. Same rules: trim ASCII whitespace/newlines, lowercase, drop one
  /// trailing dot, ≤ 253 characters, ≥ 2 labels of 1–63 of `a-z0-9-` not starting or ending with "-", a TLD with
  /// a letter.
  static func normaliseASCII(_ input: String) -> String? {
    var bytes = Array(input.utf8)
    let isSpace: (UInt8) -> Bool = { $0 == 0x20 || (0x09...0x0D).contains($0) }
    while let last = bytes.last, isSpace(last) { bytes.removeLast() }
    let leading = bytes.prefix(while: isSpace).count
    if leading > 0 { bytes.removeFirst(leading) }
    for index in bytes.indices where (0x41...0x5A).contains(bytes[index]) { bytes[index] |= 0x20 }
    if bytes.last == UInt8(ascii: ".") { bytes.removeLast() }
    guard !bytes.isEmpty, bytes.count <= 253 else { return nil }
    var labels = 0
    var labelStart = 0
    var tldHasLetter = false
    for index in 0...bytes.count {
      guard index == bytes.count || bytes[index] == UInt8(ascii: ".") else { continue }
      let label = bytes[labelStart..<index]
      guard (1...63).contains(label.count), label.first != UInt8(ascii: "-"),
        label.last != UInt8(ascii: "-")
      else { return nil }
      tldHasLetter = false
      for byte in label {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"): tldHasLetter = true
        case UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "-"): break
        default: return nil
        }
      }
      labels += 1
      labelStart = index + 1
    }
    guard labels >= 2, tldHasLetter else { return nil }
    return String(decoding: bytes, as: UTF8.self)
  }

  /// M9-InvalidDomain "Use example.com" (WB-4): the bare site a user most likely meant when they pasted a link.
  /// Strips the scheme ("https://"), user info, path, query, fragment, port and a leading "www.", then normalises.
  /// `https://example.com/poker` and `www.example.com/x` → `example.com`. Returns nil when no valid domain can be read
  /// from the text: IP addresses (v4 and v6), `localhost`, single labels, and any input over 253 characters (the
  /// longest valid domain name; a longer paste is refused rather than guessed at). Device-only, like every domain.
  public static func suggestion(for input: String) -> String? {
    var text = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !text.isEmpty, text.count <= 253 else { return nil }
    if let scheme = text.range(of: "://") {
      text = String(text[scheme.upperBound...])
    } else if text.hasPrefix("//") {
      text.removeFirst(2)
    }
    if let end = text.firstIndex(where: { "/?#\\".contains($0) }) {
      text = String(text[..<end])
    }
    if let at = text.lastIndex(of: "@") {
      text = String(text[text.index(after: at)...])
    }
    // An IPv6 literal ("[::1]:8080") is never a site name.
    guard !text.contains("["), !text.contains("]") else { return nil }
    if let colon = text.firstIndex(of: ":") {
      text = String(text[..<colon])
    }
    if text.hasSuffix(".") { text.removeLast() }
    if text.hasPrefix("www."), text.dropFirst(4).contains(".") {
      text.removeFirst(4)
    }
    return normalise(text)
  }
}
