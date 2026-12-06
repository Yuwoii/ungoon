import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Round 1 Step 4, slice 4c: the store-side copy behind the SwiftUI views — the M3 picker header for Porn and
/// Gambling (05 User Flows M3, 06 Wireframes M3-Picking Porn variant), the M2-Locked targets line ("Gambling list
/// (40) · 2 apps"), M2 → M9 navigation and the T7 list line (WB-3). The views themselves need the Mac.
@MainActor
@Suite("Web blocking copy (M3 header, M2 lines, T7)")
struct WebBlockingCopyTests {

  // MARK: M3 picker header

  private static func picker(_ kind: ModuleKind?) -> TargetPickerStore {
    TargetPickerStore(
      moduleName: "Module", kind: kind,
      webFilter: kind.map { WebFilterSetting.defaultSetting(for: $0) } ?? .off,
      targets: ShieldTargetSet())
  }

  @Test("Porn: Apple's filter line, then the Websites-list line (spec text)")
  func pornHeader() {
    #expect(
      Self.picker(.porn).pickerHeader
        == "Pick apps here. Apple's filter already blocks most adult sites. "
        + "The Websites list comes from this phone, not from \(AppBrand.name). You can ignore it.")
  }

  @Test("Gambling: {{APP}}'s list line, then the Websites-list line (spec text)")
  func gamblingHeader() {
    #expect(
      Self.picker(.gambling).pickerHeader
        == "Pick apps here. \(AppBrand.name)'s list already blocks the main Swiss and foreign gambling sites; "
        + "add others in Web blocking. "
        + "The Websites list comes from this phone, not from \(AppBrand.name). You can ignore it.")
  }

  @Test(
    "Social, Gaming, Custom and an unknown kind keep Apple's picker without a header",
    arguments: [ModuleKind?.some(.social), .some(.gaming), .some(.custom), nil])
  func noHeader(kind: ModuleKind?) {
    #expect(Self.picker(kind).pickerHeader == nil)
  }

  @Test(
    "Filter switched off in M9: no 'already blocked' sentence, only the Websites-list line",
    arguments: [ModuleKind.porn, .gambling])
  func headerWithFilterOff(kind: ModuleKind) {
    let store = TargetPickerStore(
      moduleName: "Module", kind: kind, webFilter: .off, targets: ShieldTargetSet())
    #expect(
      store.pickerHeader
        == "The Websites list comes from this phone, not from \(AppBrand.name). You can ignore it.")
    // Only the other kind's filter on (e.g. own sites only) still does not make the claim true.
    let other = TargetPickerStore(
      moduleName: "Module", kind: kind,
      webFilter: WebFilterSetting(
        adultFilter: kind == .gambling, gamblingList: kind == .porn, customDomains: ["example.com"]),
      targets: ShieldTargetSet())
    #expect(other.pickerHeader?.contains("already blocks") == false)
  }

  @Test("Honest copy: neither header claims every site is blocked")
  func headerNeverClaimsFullCoverage() throws {
    let porn = try #require(Self.picker(.porn).pickerHeader)
    let gambling = try #require(Self.picker(.gambling).pickerHeader)
    #expect(porn.contains("most adult sites"))
    #expect(gambling.contains("the main Swiss and foreign gambling sites"))
    for header in [porn, gambling] {
      #expect(!header.contains("sites are already blocked"))
    }
  }

  // MARK: M9 filter switch (review fix: the label is read with "off" too)

  @Test("Porn filter off: neutral switch name, no 'blocked' claim anywhere on the row")
  func pornFilterOffCopy() async {
    var porn = Module.withDefaults(.porn)
    porn.webFilter.adultFilter = false
    let model = await Self.app([porn])
    let store = WebBlockingStore(app: model, slot: .porn, gamblingList: PreviewData.gamblingList())
    #expect(!store.isFilterOn)
    #expect(store.filterTitle == "Apple adult filter")
    #expect(store.filterDetail == "Off. Adult websites are not filtered.")
    #expect(!store.filterTitle.contains("blocked"))
    #expect(!store.filterDetail.contains("blocked"))
  }

  @Test("Porn filter on: the claim sits in the detail line, the switch keeps its neutral name")
  func pornFilterOnCopy() async {
    var porn = Module.withDefaults(.porn)
    porn.webFilter.adultFilter = true
    let model = await Self.app([porn])
    let store = WebBlockingStore(app: model, slot: .porn, gamblingList: PreviewData.gamblingList())
    #expect(store.isFilterOn)
    #expect(store.filterTitle == "Apple adult filter")
    #expect(store.filterDetail.hasPrefix("Adult websites: blocked by Apple's filter. "))
    #expect(
      store.filterDetail.hasSuffix("Catches most adult sites, not all. Add one it misses below."))
  }

  @Test("S4-Filter: the header never promises a block screen or Get help for websites")
  func headerPromisesNothing() throws {
    for kind in [ModuleKind.porn, .gambling] {
      let header = try #require(Self.picker(kind).pickerHeader)
      #expect(!header.contains("Get help"))
      #expect(!header.contains("block screen"))
    }
  }

  // MARK: M2 targets line

  private static func app(_ modules: [Module]) async -> AppModel {
    let screenTime = FakeScreenTimeAdapter(status: .approved)
    var env = AppEnvironment.fake(screenTime: screenTime, partner: FakePartnerService())
    env.fakeScreenTime = nil
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = true
    snapshot.modules = modules
    let model = AppModel(environment: env, snapshot: snapshot)
    await model.refresh()
    return model
  }

  private static func module(_ slot: ModuleSlot, apps: Int, gamblingList: Bool = false) -> Module {
    var module = Module.withDefaults(slot)
    module.targets = ShieldTargetSet(counts: TargetCounts(applications: apps))
    module.webFilter.gamblingList = gamblingList
    return module
  }

  @Test("M2-Locked: a Gambling module with its list on leads with 'Gambling list (40)'")
  func gamblingTargetsLine() async {
    let list = PreviewData.gamblingList(count: 40)
    let model = await Self.app([Self.module(.gambling, apps: 2, gamblingList: true)])
    let store = ModuleDetailStore(app: model, slot: .gambling, gamblingList: list)
    #expect(store.targetsLine.hasPrefix("Gambling list (40) · "))
    #expect(
      store.targetsLine
        == "Gambling list (40) · \(TargetText.counts(TargetCounts(applications: 2)))")
  }

  @Test("A capped list still says 40: the count is what the planner applies, not the file's size")
  func cappedListCount() async {
    let model = await Self.app([Self.module(.gambling, apps: 0, gamblingList: true)])
    let store = ModuleDetailStore(
      app: model, slot: .gambling, gamblingList: PreviewData.gamblingList(count: 62))
    #expect(store.targetsLine == "Gambling list (40)")
  }

  @Test("List off, or another kind: the plain counts line")
  func plainTargetsLine() async {
    let model = await Self.app([
      Self.module(.gambling, apps: 3), Self.module(.porn, apps: 1),
    ])
    let list = PreviewData.gamblingList()
    #expect(
      ModuleDetailStore(app: model, slot: .gambling, gamblingList: list).targetsLine
        == TargetText.counts(TargetCounts(applications: 3)))
    #expect(
      ModuleDetailStore(app: model, slot: .porn, gamblingList: list).targetsLine
        == TargetText.counts(TargetCounts(applications: 1)))
  }

  // MARK: M2 → M9

  @Test("'Web blocking ›' makes one M9 store per visit; Back clears it")
  func webBlockingNavigation() async {
    let model = await Self.app([Self.module(.porn, apps: 1)])
    let store = ModuleDetailStore(app: model, slot: .porn, gamblingList: PreviewData.gamblingList())
    #expect(store.webBlocking == nil)
    store.openWebBlocking()
    let first = store.webBlocking
    #expect(first?.slot == .porn)
    store.closeWebBlocking()
    #expect(store.webBlocking == nil)
    store.openWebBlocking()
    #expect(store.webBlocking !== first)
  }

  // MARK: T7

  @Test("T7: list version and checked date from the bundled header")
  func t7Line() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
    let line = PrivacyFacts.gamblingListLine(PreviewData.gamblingList(), calendar: calendar)
    #expect(line.hasPrefix("v1 · checked "))
    #expect(line != "v1 · checked 2026-12-05")
  }

  @Test("T7: an unreadable list says 'not available', never a stale version")
  func t7Unavailable() {
    let line = PrivacyFacts.gamblingListLine(BundledGamblingList.load(data: nil))
    #expect(line == "not available")
  }
}
