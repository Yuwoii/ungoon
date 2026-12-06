import Foundation

// WB-2 / WB-3: the curated gambling list bundled as `App/Resources/gambling-domains.json` (Improvement Round 1,
// Step 4, decision 2 = (A): licensed Swiss online casinos → Swisslos / Loterie Romande → the largest foreign brands
// on the ESBK / Gespa blocklists). Bundled, never fetched; the domain strings stay on the device and end up only in
// the `ungoon.web` ManagedSettings store (PF-13, PR-2, D7). Built and re-checked with `scripts/gambling-list/`.

/// The decoded `gambling-domains.json`.
public struct GamblingListResource: Sendable, Hashable, Codable {
  /// Where an entry comes from (`source` in the JSON).
  public enum Source: String, Sendable, Hashable, Codable, CaseIterable {
    /// On the ESBK page of licensed Swiss online casinos (legal, so Swiss ISPs never block it).
    case licensedCH
    /// Swisslos / Loterie Romande lottery or betting, checked on the operator's own site.
    case lotteryCH
    /// ESBK blocklist of unlicensed online casinos (Art. 86 BGS).
    case esbk
    /// Gespa blocklist of unlicensed lotteries and betting.
    case gespa
    /// Added by hand.
    case manual
  }

  public struct Entry: Sendable, Hashable, Codable {
    /// A bare domain ("mycasino.ch"); normalised through `DomainValidator` when used.
    public var domain: String
    /// 1 = applied first. Ties keep file order.
    public var priority: Int
    public var source: Source
    public var note: String?

    public init(domain: String, priority: Int, source: Source, note: String? = nil) {
      self.domain = domain
      self.priority = priority
      self.source = source
      self.note = note
    }
  }

  /// List version, shown on M9 ("List v1"); bumped on every change.
  public var version: Int
  /// ISO day the entries were last re-checked ("2026-12-05"), shown on M9 (WB-3).
  public var checked: String
  /// The pages the entries were checked against.
  public var sources: [String]
  public var entries: [Entry]

  public init(version: Int, checked: String, sources: [String], entries: [Entry]) {
    self.version = version
    self.checked = checked
    self.sources = sources
    self.entries = entries
  }

  /// The valid, distinct, normalised domains, highest priority first (all of them; `WebFilterPlanner` caps at 40).
  public var orderedDomains: [String] { GamblingListLoader.orderedDomains(self) }
}

/// Decodes and orders the bundled gambling list. The app reads the file from its bundle; this type only sees `Data`.
public enum GamblingListLoader {
  /// `gambling-domains.json` in the app bundle.
  public static let resourceName = "gambling-domains"
  /// The list must fill the planner's whole gambling share (WB-2: 40). Fewer is a packaging bug: Debug asserts,
  /// Release logs and continues with what is valid.
  public static let minimumDomainCount = WebFilterPlanner.gamblingDomainCap

  public enum Invalid: Error, Equatable {
    /// `version` is below 1.
    case version(Int)
    /// `checked` is not a real ISO day.
    case checkedDate(String)
    /// The header names no source.
    case noSources
    /// No entries at all.
    case noEntries
  }

  /// Strict on the header (version, date, sources) and the JSON shape; an entry whose domain fails
  /// `DomainValidator` is not an error here, it is skipped by `orderedDomains`.
  public static func decode(_ data: Data) throws -> GamblingListResource {
    let resource = try JSONDecoder().decode(GamblingListResource.self, from: data)
    guard resource.version >= 1 else { throw Invalid.version(resource.version) }
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC") ?? .current
    guard HelplineFile.day(resource.checked, in: utc) != nil else {
      throw Invalid.checkedDate(resource.checked)
    }
    guard !resource.sources.isEmpty else { throw Invalid.noSources }
    guard !resource.entries.isEmpty else { throw Invalid.noEntries }
    return resource
  }

  /// Sorted by priority (stable: ties keep file order), normalised through `DomainValidator`, invalid and duplicate
  /// domains dropped.
  public static func orderedDomains(_ resource: GamblingListResource) -> [String] {
    let sorted = resource.entries.enumerated().sorted {
      ($0.element.priority, $0.offset) < ($1.element.priority, $1.offset)
    }
    var seen = Set<String>()
    return sorted.compactMap { item in
      guard let domain = DomainValidator.normalise(item.element.domain),
        seen.insert(domain).inserted
      else { return nil }
      return domain
    }
  }
}
