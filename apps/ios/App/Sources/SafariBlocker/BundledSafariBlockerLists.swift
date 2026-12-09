import Foundation
import UngoonCore

/// What M9 may show about the bundled website lists (plan 09 §6.4): version, date and sizes. The `sources` are the
/// addresses the lists were built from, **for display on this phone only**; nothing here is ever sent (D7).
nonisolated struct SafariBlockerListInfo: Sendable, Equatable {
  /// `manifest.json` version; 0 = no lists could be read.
  var version: Int
  /// ISO day the lists were built ("2026-12-09"); empty without lists.
  var date: String
  /// Sites per list, as read from the files.
  var counts: [SafariBlockerCategory: Int]
  var sources: [String]
  /// Packaging problems of the bundle (missing file, count or digest mismatch, wrong format). 0 in a good build.
  var issueCount: Int

  static let empty = SafariBlockerListInfo(
    version: 0, date: "", counts: [:], sources: [], issueCount: 0)

  /// All bundled sites (a site on both lists counts twice).
  var totalCount: Int { counts.values.reduce(0, +) }

  func count(for categories: Set<SafariBlockerCategory>) -> Int {
    categories.reduce(0) { $0 + (counts[$1] ?? 0) }
  }

  /// The build day as a date (UTC noon, so it shows as the same day in every time zone the app supports).
  var day: Date? {
    let parts = date.split(separator: "-").compactMap { Int($0) }
    guard parts.count == 3 else { return nil }
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC") ?? .gmt
    return utc.date(
      from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
  }
}

/// The lists in memory plus what the UI shows about them.
nonisolated struct SafariBlockerListBundle: Sendable, Equatable {
  var lists: SafariBlockerLists
  var info: SafariBlockerListInfo

  static let empty = SafariBlockerListBundle(lists: .empty, info: .empty)

  /// From list values (previews, tests).
  init(lists: SafariBlockerLists, sources: [String] = []) {
    self.lists = lists
    var counts: [SafariBlockerCategory: Int] = [:]
    for category in SafariBlockerCategory.allCases {
      counts[category] = lists.domains(for: category).count
    }
    info = SafariBlockerListInfo(
      version: lists.version, date: lists.date, counts: counts, sources: sources, issueCount: 0)
  }

  init(lists: SafariBlockerLists, info: SafariBlockerListInfo) {
    self.lists = lists
    self.info = info
  }

  /// From the raw bundle files (`files` keyed by file name). An unreadable manifest gives no lists: the rule file
  /// then holds the own sites and the canary only, and `info.version` is 0.
  static func decode(manifest: Data?, files: [String: Data]) -> SafariBlockerListBundle {
    guard let manifest, let decoded = try? SafariBlockerManifest.decode(manifest) else {
      var info = SafariBlockerListInfo.empty
      info.issueCount = 1
      return SafariBlockerListBundle(lists: .empty, info: info)
    }
    let lists = SafariBlockerLists.load(manifest: decoded, files: files)
    var bundle = SafariBlockerListBundle(lists: lists, sources: decoded.sources)
    bundle.info.issueCount = SafariBlockerLists.issues(manifest: decoded, files: files).count
    return bundle
  }
}

/// Where the coordinator gets the lists from: the app bundle on the device and in the Simulator, a fixed value in
/// previews and tests (the real lists hold about 46,000 sites and are loaded by their own test only).
protocol SafariBlockerListSource: Sendable {
  func load() async -> SafariBlockerListBundle
}

/// Previews and tests.
nonisolated struct FixedSafariBlockerLists: SafariBlockerListSource {
  var bundle: SafariBlockerListBundle

  init(_ bundle: SafariBlockerListBundle = .sample) { self.bundle = bundle }

  func load() async -> SafariBlockerListBundle { bundle }
}

nonisolated extension SafariBlockerListBundle {
  /// A small stand-in for the bundled lists: reserved example names only.
  static let sample = SafariBlockerListBundle(
    lists: SafariBlockerLists(
      version: 1, date: "2026-12-09",
      domains: [.gambling: sampleGambling, .porn: samplePorn]),
    sources: ["https://example.com/list-source"])

  private static let sampleGambling = ["casino.example", "bets.example", "slots.example"]
  private static let samplePorn = ["adult.example", "videos.example"]
}

/// Reads `blocker/manifest.json` and the list files it names from the app bundle (a folder reference in
/// project.yml, so the folder is kept). `LICENSES.md` in the same folder is not a list and is never read here.
/// Read and parsed once per process, off the main actor (about 46,000 lines).
nonisolated struct BundledSafariBlockerLists: SafariBlockerListSource {
  func load() async -> SafariBlockerListBundle { await Self.cache.value }

  private static let cache = Task<SafariBlockerListBundle, Never>.detached(priority: .utility) {
    read(folder: folder(in: .main))
  }

  /// The `blocker` folder inside `bundle`; nil when the resource is missing (target membership in project.yml).
  static func folder(in bundle: Bundle) -> URL? {
    bundle.url(forResource: SafariBlockerFiles.folder, withExtension: nil)
  }

  /// Reads the manifest and exactly the files it names. A missing folder or file is not an error here: the result
  /// carries `issueCount` and whatever could be read.
  static func read(folder: URL?) -> SafariBlockerListBundle {
    guard let folder,
      let manifest = try? Data(contentsOf: folder.appending(path: SafariBlockerFiles.manifestFile))
    else { return .decode(manifest: nil, files: [:]) }
    var files: [String: Data] = [:]
    if let decoded = try? SafariBlockerManifest.decode(manifest) {
      for name in decoded.fileNames {
        files[name] = try? Data(contentsOf: folder.appending(path: name))
      }
    }
    return .decode(manifest: manifest, files: files)
  }
}
