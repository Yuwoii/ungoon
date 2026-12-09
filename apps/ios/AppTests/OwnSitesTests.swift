import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Step 7 (plan 09 §6.4): up to 500 own sites in the order they were added. All of them go into the Safari list;
/// the first 10 stay in Screen Time (`WebFilterSetting.customDomains`) exactly as before. Existing users' sites
/// are migrated from their modules.
@MainActor
@Suite("Own sites: ordered list, migration, Screen Time share")
struct OwnSitesTests {
  typealias Fixture = SafariFixture

  private static func sites(_ range: ClosedRange<Int>) -> [String] {
    range.map { "site\($0).example" }
  }

  // MARK: The list itself

  @Test(
    "Append keeps the order, refuses repeats in one module, anything not normalised, and the 501st site"
  )
  func listBasics() {
    var list = OwnSiteList()
    let first = list.append("b.example", to: .porn)
    let second = list.append("a.example", to: .porn)
    let shared = list.append("b.example", to: .gambling)
    #expect(first && second)
    #expect(shared, "the same site may belong to two modules")
    let repeated = list.append("b.example", to: .porn)
    let upperCase = list.append("B.example", to: .porn)
    let address = list.append("https://c.example/x", to: .porn)
    #expect(!repeated && !upperCase && !address)
    #expect(list.sites(for: .porn) == ["b.example", "a.example"])
    #expect(list.allDomains == ["b.example", "a.example"])
    #expect(list.domains(in: [.gambling]) == ["b.example"])
    #expect(list.sitesLeft == SafariBlockerRules.ownSiteCap - 2)

    var full = OwnSiteList(
      entries: (1...SafariBlockerRules.ownSiteCap).map {
        OwnSiteEntry(domain: "site\($0).example", slot: .porn)
      })
    #expect(full.sitesLeft == 0)
    let overflow = full.append("one-more.example", to: .porn)
    let counted = full.append("site1.example", to: .gambling)
    #expect(!overflow)
    #expect(counted, "a site that is already counted still fits")
  }

  @Test("Screen Time share: nothing is ever taken out, free places go to the oldest sites")
  func screenTimeShare() {
    var list = OwnSiteList()
    for site in Self.sites(1...12) { list.append(site, to: .porn) }
    list.append("other.example", to: .gambling)
    let first = list.screenTimeShare(current: [.porn: [], .gambling: []])
    #expect(first[.porn] == Set(Self.sites(1...10)))
    #expect(first[.gambling] == [])
    // What is in stays in, even when it is not among the first 10 by order.
    let sticky = list.screenTimeShare(current: [.porn: ["site12.example"], .gambling: []])
    #expect(sticky[.porn] == Set(Self.sites(1...9) + ["site12.example"]))
    // A module that no longer exists gets nothing.
    #expect(list.screenTimeShare(current: [.gambling: []]) == [.gambling: ["other.example"]])
  }

  @Test("The list is stored as a plain array and survives a snapshot round trip")
  func codableRoundTrip() throws {
    var snapshot = DeviceSnapshot()
    snapshot.ownSites = OwnSiteList(entries: [OwnSiteEntry(domain: "a.example", slot: .custom2)])
    let data = try JSONEncoder().encode(snapshot)
    #expect(try JSONDecoder().decode(DeviceSnapshot.self, from: data) == snapshot)
    // A snapshot from before Step 7 has no such key and still decodes.
    let old = try JSONEncoder().encode(DeviceSnapshot())
    #expect(try #require(String(bytes: old, encoding: .utf8)).contains("ownSites") == false)
    #expect(try JSONDecoder().decode(DeviceSnapshot.self, from: old).ownSites == nil)
  }

  // MARK: Migration

  @Test(
    "Migration: a snapshot without the list keeps every own site, in Screen Time and in the Safari rules"
  )
  func migrationKeepsExistingSites() async throws {
    let porn = Fixture.module(.porn, own: ["b.example", "a.example"])
    let custom = Fixture.module(.custom1, own: ["c.example"])
    let fixture = await Fixture.launched(modules: [porn, custom])
    let model = fixture.model
    #expect(model.ownSites(for: .porn) == ["a.example", "b.example"])
    #expect(model.ownSites(for: .custom1) == ["c.example"])
    #expect(model.ownSiteCount == 3)
    // Screen Time is exactly what it was: the modules are untouched and the plan holds the three sites.
    #expect(model.modules[.porn] == porn)
    #expect(model.modules[.custom1] == custom)
    #expect(
      await fixture.screenTime.webPlan
        == .auto(extraDomains: ["a.example", "b.example", "c.example"]))
    // The new layer has them too.
    let all = ["a.example", "b.example", "c.example"]
    #expect(await fixture.safari.storedRules == Fixture.rules([.porn], ownSites: all))
    // And the migrated list is saved, so the order is fixed from now on.
    let saved = try #require(model.env.storage as? InMemoryLocalStateStorage)
    #expect(saved.snapshot?.ownSites?.allDomains == all)
    let stored: DeviceSnapshot = try #require(saved.snapshot)
    let relaunched = AppModel(environment: .fake(), snapshot: stored)
    #expect(relaunched.ownSites == model.ownSites)
    #expect(relaunched.modules == model.modules)
  }

  @Test("The existing M9 add path still works and gets its entry in the list")
  func existingAddPathFeedsTheList() async {
    let fixture = await Fixture.launched(modules: [Fixture.module(.custom1)])
    let store = fixture.webStore(.custom1)
    store.draft = "Shop.Example"
    await store.addSite()
    #expect(store.addError == nil)
    #expect(fixture.model.modules[.custom1]?.webFilter.customDomains == ["shop.example"])
    #expect(fixture.model.ownSites(for: .custom1) == ["shop.example"])
    #expect(fixture.model.isOwnSiteInScreenTime("shop.example", slot: .custom1))
  }

  // MARK: More than 10

  /// One Custom module with 12 own sites added one by one.
  private static func twelve() async -> Fixture {
    let fixture = await Fixture.launched(modules: [Fixture.module(.custom1)])
    for site in sites(1...12) { _ = await fixture.model.addOwnSite(site, to: .custom1) }
    await fixture.model.safariBlocker.waitUntilIdle()
    return fixture
  }

  @Test("Sites 1 to 10 go to Screen Time as before, 11 and 12 into the Safari list only")
  func beyondTenIsSafariOnly() async {
    let fixture = await Fixture.launched(modules: [Fixture.module(.custom1)])
    let model = fixture.model
    for (index, site) in Self.sites(1...12).enumerated() {
      let result = await model.addOwnSite(site, to: .custom1)
      #expect(result == .added(inScreenTime: index < 10))
    }
    await model.safariBlocker.waitUntilIdle()
    #expect(model.ownSites(for: .custom1) == Self.sites(1...12))
    #expect(model.modules[.custom1]?.webFilter.customDomains == Set(Self.sites(1...10)))
    #expect(await fixture.screenTime.webPlan == .specific(domains: Set(Self.sites(1...10))))
    #expect(
      await fixture.safari.storedRules == Fixture.rules([], ownSites: Self.sites(1...12)))
    #expect(model.isOwnSiteInScreenTime("site10.example", slot: .custom1))
    #expect(!model.isOwnSiteInScreenTime("site11.example", slot: .custom1))
    #expect(model.ownSitesLeft == SafariBlockerRules.ownSiteCap - 12)
    // The old cap check of M9 still says "full" for Screen Time.
    #expect(WebFilterPlanner.customDomainsLeft(in: model.moduleList) == 0)
  }

  @Test("Add: not a site, a repeat, an unknown module")
  func addRefusals() async {
    let fixture = await Fixture.launched(modules: [Fixture.module(.custom1)])
    let model = fixture.model
    #expect(
      await model.addOwnSite("https://shop.example/x", to: .custom1)
        == .invalid(suggestion: "shop.example"))
    #expect(await model.addOwnSite("shop.example", to: .custom1) == .added(inScreenTime: true))
    #expect(await model.addOwnSite("SHOP.example.", to: .custom1) == .duplicate)
    #expect(await model.addOwnSite("shop.example", to: .custom2) == .noModule)
  }

  @Test("Removing a Screen Time site (after its gate) moves the oldest Safari-only site up")
  func removalPromotesTheNext() async throws {
    let fixture = await Self.twelve()
    let model = fixture.model
    guard
      case .screenTime(let proposed, let gate)? = model.ownSiteRemoval(
        "site3.example", from: .custom1)
    else {
      Issue.record("expected the Screen Time path")
      return
    }
    guard case .commitCooldown = gate else {
      Issue.record("expected the module's Commit gate, got \(gate)")
      return
    }
    // What M7 does once the gate is passed.
    await model.commit(proposed)
    await model.safariBlocker.waitUntilIdle()
    let left = Self.sites(1...12).filter { $0 != "site3.example" }
    #expect(model.ownSites(for: .custom1) == left)
    #expect(model.modules[.custom1]?.webFilter.customDomains == Set(left.prefix(10)))
    #expect(model.isOwnSiteInScreenTime("site11.example", slot: .custom1))
    #expect(await fixture.screenTime.webPlan == .specific(domains: Set(left.prefix(10))))
    #expect(await fixture.safari.storedRules == Fixture.rules([], ownSites: left))
  }

  @Test(
    "Removing a Safari-only site is the same weakening: gated, reported without the site, rules rebuilt"
  )
  func safariOnlyRemovalIsGatedAndReported() async throws {
    let fixture = await Self.twelve()
    let model = fixture.model
    let module = try #require(model.modules[.custom1])
    guard
      case .safariOnly(let holding, let proposed, let gate)? = model.ownSiteRemoval(
        "site12.example", from: .custom1)
    else {
      Issue.record("expected the Safari-only path")
      return
    }
    #expect(proposed == module, "the module itself does not change")
    #expect(
      ModuleEditClassifier.classify(from: holding, to: proposed).weakenings
        == [.removeCustomDomain])
    #expect(
      gate == model.gate(for: Self.without(module, "site1.example")),
      "the same gate as any own site")

    let reports = fixture.partner.sentTamperEvents.count
    #expect(await model.removeSafariOnlyOwnSite("site12.example", from: .custom1))
    await model.safariBlocker.waitUntilIdle()
    #expect(model.ownSites(for: .custom1) == Self.sites(1...11))
    #expect(model.modules[.custom1] == module)
    #expect(await fixture.safari.storedRules == Fixture.rules([], ownSites: Self.sites(1...11)))
    #expect(fixture.partner.sentTamperEvents.count == reports + 1)
    let event = try #require(fixture.partner.sentTamperEvents.last)
    #expect(event.kind == .moduleWeakened)
    #expect(event.weakenChange == .removeCustomDomain)
    let json = try #require(
      String(bytes: try OutboundPayloadKeys.encoder().encode(event), encoding: .utf8))
    #expect(!json.contains("site12"))
    // A Screen Time site cannot be removed this way, and a site the module does not have is nothing.
    #expect(await model.removeSafariOnlyOwnSite("site1.example", from: .custom1) == false)
    #expect(model.ownSiteRemoval("nope.example", from: .custom1) == nil)
  }

  private static func without(_ module: Module, _ domain: String) -> Module {
    var copy = module
    copy.webFilter.customDomains.remove(domain)
    return copy
  }

  @Test(
    "A place freed in one module can go to another module's site; that module's 24 h change is kept"
  )
  func promotionAcrossModulesKeepsThePendingChange() async throws {
    let fixture = await Fixture.launched(
      modules: [Fixture.module(.custom1), Fixture.module(.custom2)])
    let model = fixture.model
    for site in Self.sites(1...10) { _ = await model.addOwnSite(site, to: .custom1) }
    #expect(await model.addOwnSite("late.example", to: .custom2) == .added(inScreenTime: false))
    // Custom 2 has a 24 h weakening under way.
    var weaker = try #require(model.modules[.custom2])
    weaker.commit.allowanceMinutes += RuleConstants.allowanceStepMinutes
    await model.schedulePendingChange(weaker)
    #expect(model.pending.bySlot[.custom2] != nil)

    await model.commit(Self.without(try #require(model.modules[.custom1]), "site1.example"))
    #expect(model.modules[.custom2]?.webFilter.customDomains == ["late.example"])
    let change = try #require(model.pending.bySlot[.custom2], "not dropped as stale")
    #expect(change.base == model.modules[.custom2])
    #expect(change.proposed.webFilter.customDomains == ["late.example"])
    #expect(change.proposed.commit.allowanceMinutes == weaker.commit.allowanceMinutes)
    #expect(
      await fixture.screenTime.webPlan
        == .specific(domains: Set(Self.sites(2...10) + ["late.example"])))
  }

  @Test(
    "A deleted module takes its own sites with it; a module that is off keeps them but blocks nothing"
  )
  func deleteAndDisable() async throws {
    let first = Fixture.module(.custom1, own: ["a.example"])
    let second = Fixture.module(.custom2, own: ["b.example"])
    let fixture = await Fixture.launched(modules: [first, second])
    let model = fixture.model
    var off = try #require(model.modules[.custom2])
    off.isEnabled = false
    await model.commit(off)
    await model.safariBlocker.waitUntilIdle()
    #expect(model.ownSites(for: .custom2) == ["b.example"])
    #expect(await fixture.safari.storedRules == Fixture.rules([], ownSites: ["a.example"]))

    await model.deleteModule(.custom1)
    await model.safariBlocker.waitUntilIdle()
    #expect(model.ownSites(for: .custom1).isEmpty)
    #expect(model.ownSiteCount == 1)
    #expect(await fixture.safari.storedRules == SafariBlockerRules.canaryOnly)
    #expect(model.safariBlocker.expectedEnabled == false)
  }
}
