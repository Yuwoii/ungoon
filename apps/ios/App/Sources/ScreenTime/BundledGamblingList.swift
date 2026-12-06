import Foundation
import UngoonCore

// WB-2 / WB-3: reads `gambling-domains.json` from the app bundle and turns it into the priority-ordered domain list
// for `WebFilterPlanner`. Kept free of FamilyControls (and of `os`) so it type-checks and is tested on Linux; the real
// adapter (`FamilyControlsScreenTimeAdapter.GamblingList`) adds the logging and the Debug assertion. The domains stay
// on the device (PF-13, PR-2, D7).

/// The bundled curated gambling list, decoded by UngoonCore's `GamblingListLoader`.
nonisolated enum BundledGamblingList {
  /// What could go wrong with the shipped file. The descriptions are log-safe (no domain, no user data).
  nonisolated enum Problem: Error, Equatable, Sendable {
    /// The resource is not in the bundle (target membership in project.yml / project.screentime.yml).
    case missing
    /// JSON shape or header invalid; carries the decoder's description.
    case undecodable(String)
    /// Fewer valid distinct domains than the planner's gambling share (40).
    case tooFew(Int)

    var logDescription: String {
      switch self {
      case .missing: "gambling-domains.json missing from the bundle"
      case .undecodable(let reason): "gambling-domains.json invalid: \(reason)"
      case .tooFew(let count):
        "gambling-domains.json has \(count) valid domains, needs \(GamblingListLoader.minimumDomainCount)"
      }
    }
  }

  nonisolated struct Loaded: Sendable, Equatable {
    /// Valid, distinct, normalised domains, highest priority first. Empty when the file is missing or invalid.
    let domains: [String]
    /// Version, checked date and applied count for M9 / T7; nil when the file could not be decoded.
    let summary: GamblingListSummary?
    /// nil when the list is complete.
    let problem: Problem?
  }

  /// The raw file from `bundle`; nil when it is missing.
  static func bundledData(in bundle: Bundle = .main) -> Data? {
    guard let url = bundle.url(forResource: GamblingListLoader.resourceName, withExtension: "json")
    else { return nil }
    return try? Data(contentsOf: url)
  }

  /// Decodes `data`. Never throws: a broken file gives no domains, a short one gives what is valid, and both report a
  /// `problem` (the caller asserts in Debug and logs in Release).
  static func load(data: Data?) -> Loaded {
    guard let data else { return Loaded(domains: [], summary: nil, problem: .missing) }
    let resource: GamblingListResource
    do {
      resource = try GamblingListLoader.decode(data)
    } catch {
      return Loaded(domains: [], summary: nil, problem: .undecodable(String(describing: error)))
    }
    let domains = resource.orderedDomains
    let problem: Problem? =
      domains.count < GamblingListLoader.minimumDomainCount ? .tooFew(domains.count) : nil
    return Loaded(
      domains: domains, summary: WebFilterPlanner.gamblingListSummary(resource), problem: problem)
  }
}

extension BundledGamblingList {
  /// The app bundle's list, read and decoded once per process on first use (a `static let` initialiser runs exactly
  /// once and is thread-safe). M9 and M2 read its `summary`; the real adapter keeps its own copy with logging.
  nonisolated static let bundled: Loaded = load(data: bundledData())
}
