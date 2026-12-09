import Foundation
import Testing
import UngoonCore

@testable import Ungoon

// Step 7 (plan 09 §6.4): a place among the first 10 own sites is freed while the removal of a Safari-only site
// waits. The oldest site that is not yet in Screen Time moves up; the waiting removal is kept either way.
extension SafariOnlyRemovalLockdownTests {
  // MARK: A freed Screen Time place while it waits

  /// Custom 1 (Commit) holds the 10 Screen Time sites; Porn (Lockdown) holds `own`, all for Safari only.
  static func twoModules(pornSites own: [String]) async -> Fixture {
    let custom = Fixture.module(.custom1, own: Set(sites(1...10)))
    let porn = Fixture.module(.porn, level: .lockdown)
    let entries =
      sites(1...10).map { OwnSiteEntry(domain: $0, slot: .custom1) }
      + own.map { OwnSiteEntry(domain: $0, slot: .porn) }
    let fixture = await Fixture.launched(
      modules: [custom, porn], safari: FakeSafariBlockerAdapter(state: .on),
      ownSites: OwnSiteList(entries: entries))
    await fixture.model.safariBlocker.waitUntilIdle()
    return fixture
  }

  static func freeOnePlace(_ model: AppModel) async throws {
    var custom = try #require(model.modules[.custom1])
    custom.webFilter.customDomains.remove("site1.example")
    await model.commit(custom)
  }

  @Test("The waiting site moves up into Screen Time: the removal is kept and takes it out there")
  func promotedSiteIsStillRemoved() async throws {
    let fixture = await Self.twoModules(pornSites: [Self.late])
    let model = fixture.model
    let (_, gate) = try await Self.openGate(fixture)
    await gate.waitInstead()
    try await Self.freeOnePlace(model)
    #expect(model.modules[.porn]?.webFilter.customDomains == [Self.late], "moved up")
    let change = try #require(model.pending.bySlot[.porn], "not dropped as stale")
    #expect(change.base == model.modules[.porn])
    #expect(change.proposed.webFilter.customDomains.isEmpty)

    Self.advance(fixture, by: Self.day)
    await model.refresh()
    #expect(model.pending.bySlot[.porn] == nil)
    #expect(model.ownSites(for: .porn).isEmpty)
    #expect(model.modules[.porn]?.webFilter.customDomains.isEmpty == true)
    #expect(
      await fixture.safari.loadedRules == Fixture.rules([.porn], ownSites: Self.sites(2...10)))
    try Self.expectNoSite(fixture.partner)
  }

  @Test("An older site of the module moves up instead: it stays, the waiting one is still removed")
  func anotherPromotedSiteStays() async throws {
    let fixture = await Self.twoModules(pornSites: ["older.example", Self.late])
    let model = fixture.model
    let (_, gate) = try await Self.openGate(fixture)
    await gate.waitInstead()
    try await Self.freeOnePlace(model)
    #expect(model.modules[.porn]?.webFilter.customDomains == ["older.example"])
    #expect(model.pending.bySlot[.porn] != nil, "not dropped as stale")

    Self.advance(fixture, by: Self.day)
    await model.refresh()
    #expect(model.pending.bySlot[.porn] == nil)
    #expect(model.ownSites(for: .porn) == ["older.example"])
    #expect(model.modules[.porn]?.webFilter.customDomains == ["older.example"])
  }
}
