import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// WB-2: the app-side loader the real adapter uses (`FamilyControlsScreenTimeAdapter.GamblingList`). The list itself
/// and `GamblingListLoader`: UngoonCore `GamblingListTests`.
@Suite("Bundled gambling list (WB-2)")
struct BundledGamblingListTests {
  /// `apps/ios/App/Resources/gambling-domains.json`, read from the checkout (the Linux harness has no app bundle).
  static func repoFile() throws -> Data {
    let source = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
    let project = source.deletingLastPathComponent().deletingLastPathComponent()
    return try Data(contentsOf: project.appending(path: "App/Resources/gambling-domains.json"))
  }

  @Test func repoFileLoadsCompleteWithASummary() throws {
    let loaded = BundledGamblingList.load(data: try Self.repoFile())
    #expect(loaded.problem == nil)
    #expect(loaded.domains.count >= 40)
    #expect(loaded.domains.first == "7melons.ch")
    #expect(loaded.summary?.count == 40)
    #expect(loaded.summary?.checked == "2026-12-05")
  }

  @Test func missingFileGivesNoDomainsAndAProblem() {
    let loaded = BundledGamblingList.load(data: nil)
    #expect(loaded == .init(domains: [], summary: nil, problem: .missing))
  }

  @Test func brokenFileGivesNoDomainsAndAProblem() {
    let loaded = BundledGamblingList.load(data: Data("{\"version\":".utf8))
    #expect(loaded.domains.isEmpty)
    #expect(loaded.summary == nil)
    guard case .undecodable = loaded.problem else {
      Issue.record("expected .undecodable, got \(String(describing: loaded.problem))")
      return
    }
  }

  @Test func shortFileKeepsTheValidDomainsAndReportsIt() {
    let json = """
      {"version": 1, "checked": "2026-12-05", "sources": ["https://example.org"],
       "entries": [{"domain": "b.example", "priority": 2, "source": "gespa"},
                   {"domain": "a.example", "priority": 1, "source": "esbk"},
                   {"domain": "not valid", "priority": 3, "source": "manual"}]}
      """
    let loaded = BundledGamblingList.load(data: Data(json.utf8))
    #expect(loaded.domains == ["a.example", "b.example"])
    #expect(loaded.problem == .tooFew(2))
    #expect(loaded.summary == GamblingListSummary(version: 1, checked: "2026-12-05", count: 2))
    #expect(loaded.problem?.logDescription.contains("example") == false)  // log-safe: no domain
  }
}
