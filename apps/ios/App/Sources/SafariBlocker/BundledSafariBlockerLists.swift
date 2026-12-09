import Foundation
import UngoonCore

// Step 7 (note 09 §5.1 step 7, §6.4): the Safari lists shipped in the app bundle (`App/Resources/blocker/`:
// porn.txt, gambling.txt, manifest.json). XcodeGen adds `App/Resources` as a group, so Xcode may copy them flat into
// the bundle root; they are looked up in `blocker/` first and at the root second. Foundation only (type-checks on
// Linux). The domains stay on the device; nothing here is ever logged or sent (D7).

/// What M9 shows about the shipped lists: "Safari list (~47,000 sites)", "List of 9 Dec 2026".
nonisolated struct SafariListSummary: Sendable, Hashable {
  /// ISO day the lists were built (`manifest.json` "date").
  var date: String
  var pornCount: Int
  var gamblingCount: Int

  var totalCount: Int { pornCount + gamblingCount }

  /// The total rounded to the nearest thousand ("~47,000"); below 1,000 the exact count.
  var approximateCount: Int {
    totalCount < 1000 ? totalCount : Int((Double(totalCount) / 1000).rounded()) * 1000
  }

  /// `date` as the start of that day in `calendar`; nil if it is not a real day.
  func day(in calendar: Calendar) -> Date? {
    let parts = date.split(separator: "-").compactMap { Int($0) }
    guard parts.count == 3 else { return nil }
    let components = DateComponents(year: parts[0], month: parts[1], day: parts[2])
    guard components.isValidDate(in: calendar) else { return nil }
    return calendar.date(from: components)
  }
}

/// Where the rule builder gets the lists from. The bundle in the app; injected in tests and previews.
nonisolated struct SafariListSource: Sendable {
  /// Reads the lists (about 0.7 MB of text): call off the main actor.
  var load: @Sendable () -> SafariBlockerLists
  var summary: SafariListSummary?

  /// No lists (tests): the builder then holds the canary and own sites only.
  static let empty = SafariListSource(load: { SafariBlockerLists() }, summary: nil)

  /// The app bundle's lists. The manifest is read once per process (small); the lists on every `load()`, so they are
  /// not kept in memory between builds.
  static let bundled = SafariListSource(
    load: { BundledSafariBlockerLists.lists() },
    summary: BundledSafariBlockerLists.summary())
}

nonisolated enum BundledSafariBlockerLists {
  static let subdirectory = "blocker"

  /// A resource from `blocker/`, or from the bundle root when Xcode copied the folder flat.
  static func url(_ name: String, _ ext: String, in bundle: Bundle = .main) -> URL? {
    bundle.url(forResource: name, withExtension: ext, subdirectory: subdirectory)
      ?? bundle.url(forResource: name, withExtension: ext)
  }

  /// Both lists; a missing file gives an empty list (the build still holds the canary, M9 shows the count from the
  /// manifest, the Mac check of the archive catches a missing resource).
  static func lists(in bundle: Bundle = .main) -> SafariBlockerLists {
    SafariBlockerLists(porn: list("porn", in: bundle), gambling: list("gambling", in: bundle))
  }

  private static func list(_ name: String, in bundle: Bundle) -> [String] {
    guard let url = url(name, "txt", in: bundle),
      let text = try? String(contentsOf: url, encoding: .utf8)
    else { return [] }
    return SafariBlockerLists.parseListFile(text)
  }

  /// The manifest's date and counts; nil when it is missing or does not decode.
  static func summary(in bundle: Bundle = .main) -> SafariListSummary? {
    guard let url = url("manifest", "json", in: bundle), let data = try? Data(contentsOf: url)
    else {
      return nil
    }
    return summary(manifest: data)
  }

  static func summary(manifest data: Data) -> SafariListSummary? {
    // nonisolated: a local type in an app target (default MainActor isolation) would get a MainActor-isolated
    // `Decodable` conformance (Swift 6.2), unusable from this nonisolated function.
    nonisolated struct Manifest: Decodable {
      nonisolated struct List: Decodable { var count: Int }
      var date: String
      var lists: [String: List]
    }
    guard let manifest = try? JSONDecoder().decode(Manifest.self, from: data),
      let porn = manifest.lists["porn"]?.count, let gambling = manifest.lists["gambling"]?.count
    else { return nil }
    return SafariListSummary(date: manifest.date, pornCount: porn, gamblingCount: gambling)
  }
}
