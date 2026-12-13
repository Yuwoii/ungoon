import Foundation

/// The two bundled lists of the Safari blocker (plan 09 §5.1). Device-only and deliberately not `Codable`: a
/// category must never end up in a payload (D7).
public enum SafariBlockerCategory: String, Sendable, Hashable, CaseIterable {
  case gambling
  case porn

  /// The categories the modules' web filters switch on (plan 09 §5.2): Porn's adult filter → `porn`, Gambling's
  /// curated list → `gambling`. Pass the filters of the modules that are blocking right now, like
  /// `WebFilterPlanner.plan`.
  public static func enabled(by filters: [WebFilterSetting]) -> Set<SafariBlockerCategory> {
    let combined = WebFilterSetting.combined(filters)
    var categories = Set<SafariBlockerCategory>()
    if combined.adultFilter { categories.insert(.porn) }
    if combined.gamblingList { categories.insert(.gambling) }
    return categories
  }
}

public enum SafariBlockerListError: Error, Sendable, Equatable {
  /// `manifest.json` is not JSON of the fixed shape.
  case unreadableManifest
  /// `version` is below 1.
  case invalidVersion
  /// `date` is not a real ISO day.
  case invalidDate
  /// A category has no entry, or its file name is not a plain file name.
  case missingList
}

/// `apps/ios/App/Resources/blocker/manifest.json`, written by the list pipeline (plan 09 §5.1 step 7):
///
///     {"version": 1, "date": "2026-12-09",
///      "lists": {"gambling": {"file": "gambling.txt", "count": 4820, "sha256": "…"}, "porn": {…}},
///      "sources": ["…"]}
///
/// Decode-only: it is read from the app bundle and never sent anywhere.
public struct SafariBlockerManifest: Sendable, Hashable, Decodable {
  public struct Entry: Sendable, Hashable, Decodable {
    /// File name next to the manifest.
    public var file: String
    /// Lines (= domains) in the file.
    public var count: Int
    /// Lowercase hex SHA-256 of the file bytes.
    public var sha256: String
  }

  /// List version, shown on M9; bumped by the pipeline on every change.
  public var version: Int
  /// ISO day the lists were built.
  public var date: String
  /// Keyed by `SafariBlockerCategory.rawValue`.
  public var lists: [String: Entry]
  public var sources: [String]

  public func entry(for category: SafariBlockerCategory) -> Entry? { lists[category.rawValue] }

  /// The list files to read from the bundle folder, in category order.
  public var fileNames: [String] {
    SafariBlockerCategory.allCases.compactMap { entry(for: $0)?.file }
  }

  /// Strict: a manifest the app cannot trust is an error, not an empty list.
  public static func decode(_ data: Data) throws(SafariBlockerListError) -> SafariBlockerManifest {
    guard let manifest = try? JSONDecoder().decode(SafariBlockerManifest.self, from: data) else {
      throw .unreadableManifest
    }
    guard manifest.version >= 1 else { throw .invalidVersion }
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC") ?? .current
    guard HelplineFile.day(manifest.date, in: utc) != nil else { throw .invalidDate }
    for category in SafariBlockerCategory.allCases {
      guard let entry = manifest.entry(for: category), !entry.file.isEmpty,
        !entry.file.contains("/"), !entry.file.hasPrefix(".")
      else { throw .missingList }
    }
    return manifest
  }
}

/// One parsed list file: valid, lowercase ASCII, sorted bytewise, distinct.
public struct SafariBlockerParsedList: Sendable, Hashable {
  public let domains: [String]
  /// Lines that were not a valid domain (dropped). A count, never the lines.
  public let skipped: Int
}

/// A packaging problem of the bundled lists. For tests, `verify.sh` and a Debug assertion; Release keeps
/// blocking with what is readable.
public enum SafariBlockerListIssue: Sendable, Hashable {
  case missingFile(SafariBlockerCategory)
  case countMismatch(SafariBlockerCategory, expected: Int, found: Int)
  case digestMismatch(SafariBlockerCategory)
  /// The file is not in the fixed format (lowercase ASCII, sorted bytewise, LF-terminated, no blank lines).
  case notCanonical(SafariBlockerCategory)
}

/// The bundled domain lists in memory. Every stored domain is valid, lowercase ASCII (Punycode for IDNs), and
/// each list is sorted and distinct, by construction: WebKit rejects a rule file with anything else.
public struct SafariBlockerLists: Sendable, Hashable {
  /// `manifest.json` version; 0 = no lists.
  public let version: Int
  /// ISO day from the manifest.
  public let date: String
  private let domains: [SafariBlockerCategory: [String]]

  /// From arbitrary strings: each is normalised through `DomainValidator`, invalid ones are dropped.
  public init(version: Int, date: String, domains: [SafariBlockerCategory: [String]]) {
    self.version = version
    self.date = date
    self.domains = domains.mapValues { Self.canonical($0) }
  }

  /// From parsed files.
  public init(
    version: Int, date: String, parsed: [SafariBlockerCategory: SafariBlockerParsedList]
  ) {
    self.version = version
    self.date = date
    self.domains = parsed.mapValues(\.domains)
  }

  public static let empty = SafariBlockerLists(version: 0, date: "", parsed: [:])

  public func domains(for category: SafariBlockerCategory) -> [String] { domains[category] ?? [] }

  /// The sum of the lists' sizes (a site on two lists counts twice; `SafariBlockerRuleSet.domainCount` is the
  /// exact number in the rules).
  public func count(for categories: Set<SafariBlockerCategory>) -> Int {
    categories.reduce(0) { $0 + domains(for: $1).count }
  }

  /// The lists the manifest names, from the bundle files (`files` is keyed by file name). Tolerant: a missing
  /// file is an empty list. `issues(manifest:files:)` tells what is wrong with the package.
  public static func load(
    manifest: SafariBlockerManifest, files: [String: Data]
  ) -> SafariBlockerLists {
    var parsed: [SafariBlockerCategory: SafariBlockerParsedList] = [:]
    for category in SafariBlockerCategory.allCases {
      guard let entry = manifest.entry(for: category), let data = files[entry.file] else {
        continue
      }
      parsed[category] = parse(data)
    }
    return SafariBlockerLists(version: manifest.version, date: manifest.date, parsed: parsed)
  }

  /// Checks the files against the manifest (count, SHA-256) and against the fixed file format.
  public static func issues(
    manifest: SafariBlockerManifest, files: [String: Data]
  ) -> [SafariBlockerListIssue] {
    var issues: [SafariBlockerListIssue] = []
    for category in SafariBlockerCategory.allCases {
      guard let entry = manifest.entry(for: category), let data = files[entry.file] else {
        issues.append(.missingFile(category))
        continue
      }
      let found = parse(data).domains
      if found.count != entry.count {
        issues.append(.countMismatch(category, expected: entry.count, found: found.count))
      }
      if SafariBlockerDigest.sha256Hex(data) != entry.sha256.lowercased() {
        issues.append(.digestMismatch(category))
      }
      let canonical = found.isEmpty ? Data() : Data((found.joined(separator: "\n") + "\n").utf8)
      if canonical != data { issues.append(.notCanonical(category)) }
    }
    return issues
  }

  /// Tolerant line parser for `porn.txt` / `gambling.txt` (one domain per line). Blank lines, `#` comments, CR,
  /// surrounding spaces, upper case, a trailing dot, duplicates and a wrong order are repaired; a line that is
  /// not a valid ASCII domain is dropped and counted.
  ///
  /// A file in the fixed format takes the byte check `DomainValidator.isNormalised` only; every other line goes
  /// through `DomainValidator.normalise`, the one normaliser of the package.
  public static func parse(_ data: Data) -> SafariBlockerParsedList {
    var domains: [String] = []
    var skipped = 0
    domains.reserveCapacity(data.count / 12)
    data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
      let bytes = raw.bindMemory(to: UInt8.self)
      var start = 0
      while start < bytes.count {
        var end = start
        while end < bytes.count, bytes[end] != 0x0A { end += 1 }
        let line = UnsafeBufferPointer(rebasing: bytes[start..<end])
        start = end + 1
        if line.isEmpty { continue }
        // Not valid UTF-8 is not a domain either.
        guard let text = String(validating: line, as: UTF8.self) else {
          skipped += 1
          continue
        }
        if DomainValidator.isNormalised(line) {
          domains.append(text)
          continue
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
        if let domain = DomainValidator.normalise(trimmed) {
          domains.append(domain)
        } else {
          skipped += 1
        }
      }
    }
    return SafariBlockerParsedList(domains: sortedDistinct(domains), skipped: skipped)
  }

  /// Normalised, sorted, distinct; invalid entries dropped.
  static func canonical(_ entries: [String]) -> [String] {
    sortedDistinct(entries.compactMap { DomainValidator.normalise($0) })
  }

  /// Sorted bytewise (the strings are ASCII) without duplicates. A list that is already in order is returned
  /// as it is, which is the normal case for the bundled files.
  static func sortedDistinct(_ domains: [String]) -> [String] {
    if isStrictlyAscending(domains) { return domains }
    var result = domains.sorted()
    var kept = 0
    for index in result.indices where kept == 0 || result[index] != result[kept - 1] {
      result.swapAt(kept, index)
      kept += 1
    }
    result.removeSubrange(kept...)
    return result
  }

  static func isStrictlyAscending(_ domains: [String]) -> Bool {
    var index = 1
    while index < domains.count {
      guard domains[index - 1] < domains[index] else { return false }
      index += 1
    }
    return true
  }
}

extension DomainValidator {
  /// True when `bytes` already are a normalised domain: exactly the inputs `normalise` returns unchanged
  /// (lowercase ASCII letters, digits and hyphens in 2 or more labels of 1...63, no hyphen at a label's edge,
  /// a letter in the last label, at most 253 bytes). A fast path for whole list files; it adds no rule of its
  /// own (`SafariBlockerListsTests.fastCheck_agreesWithDomainValidator`).
  static func isNormalised(_ bytes: UnsafeBufferPointer<UInt8>) -> Bool {
    guard !bytes.isEmpty, bytes.count <= 253 else { return false }
    let dot: UInt8 = 0x2E
    let hyphen: UInt8 = 0x2D
    var dots = 0
    var labelLength = 0
    var labelHasLetter = false
    var previous = dot
    for byte in bytes {
      switch byte {
      case dot:
        guard labelLength > 0, previous != hyphen else { return false }
        dots += 1
        labelLength = 0
        labelHasLetter = false
      case hyphen:
        guard labelLength > 0 else { return false }
        labelLength += 1
      case 0x61...0x7A:
        labelLength += 1
        labelHasLetter = true
      case 0x30...0x39:
        labelLength += 1
      default:
        return false
      }
      guard labelLength <= 63 else { return false }
      previous = byte
    }
    return dots >= 1 && labelLength > 0 && previous != hyphen && labelHasLetter
  }
}
