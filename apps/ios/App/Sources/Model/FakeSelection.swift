import Foundation
import UngoonCore

/// Phase 0 stand-in for SYS-Picker (wireframes §11): fake tokens "App A…F", three categories, two sites, and a
/// stepper that simulates a big pick so M3-NearCap / M3-OverCap can be seen in the Simulator. The opaque data is a
/// small JSON blob that only this fake reads.
nonisolated struct FakeSelection: Codable, Hashable, Sendable {
  var apps: Set<String> = []
  var categories: Set<String> = []
  var sites: Set<String> = []
  var extraApps = 0

  static let appNames = ["App A", "App B", "App C", "App D", "App E", "App F"]
  static let categoryNames = ["Category 1", "Category 2", "Category 3"]
  static let siteNames = ["site-a.example", "site-b.example"]

  init() {}

  init(opaque: Data) {
    self = (try? JSONDecoder().decode(FakeSelection.self, from: opaque)) ?? FakeSelection()
  }

  var opaque: Data { (try? JSONEncoder().encode(self)) ?? Data() }

  var counts: TargetCounts {
    TargetCounts(
      applications: apps.count + extraApps, categories: categories.count, webDomains: sites.count)
  }

  /// Items in `old` that are no longer picked.
  func removed(comparedTo old: FakeSelection) -> Int {
    old.apps.subtracting(apps).count + old.categories.subtracting(categories).count
      + old.sites.subtracting(sites).count + max(0, old.extraApps - extraApps)
  }
}
