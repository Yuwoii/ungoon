import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Round 1 Step 4, slice 4b: M9 · Web blocking (WB-1 … WB-5, LV-9, LV-10, MO-3), the M2 "Web blocking" labels and
/// the first Porn / Gambling apply. Everything runs on the fake adapter, whose `webPlan` mirrors what the real
/// adapter writes to the `ungoon.web` store.
@MainActor
@Suite("M9 Web blocking (WebBlockingStore)")
struct WebBlockingStoreTests {

  // MARK: Fixtures

  static let list = (1...45).map { "casino\($0).example" }

  /// Onboarded, with `modules`; the fake adapter knows the 45-domain list (the planner keeps 40).
  private static func app(
    status: ScreenTimeAuthorization = .approved, everApproved: Bool = true,
    modules: [Module], paired: Bool = false
  ) async -> (model: AppModel, screenTime: FakeScreenTimeAdapter, partner: FakePartnerService) {
    let screenTime = FakeScreenTimeAdapter(status: status, gamblingDomains: list)
    let partner = FakePartnerService()
    if paired {
      partner.account = PreviewData.alex
      partner.partnerState = .paired(PreviewData.sam)
    }
    var env = AppEnvironment.fake(screenTime: screenTime, partner: partner)
    env.fakeScreenTime = nil
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = everApproved
    snapshot.modules = modules
    let model = AppModel(environment: env, snapshot: snapshot)
    await model.refresh()
    return (model, screenTime, partner)
  }

  /// A module at Commit (its own gate, no partner needed) with fake picks and `own` sites.
  private static func module(_ slot: ModuleSlot, own: Set<String> = [], level: Level = .commit)
    -> Module
  {
    var picks = FakeSelection()
    picks.apps = ["App 1"]
    var module = Module.withDefaults(slot)
    module.level = level
    module.targets = ShieldTargetSet(opaque: picks.opaque, counts: picks.counts)
    module.webFilter.customDomains = own
    if slot.kind == .custom { module.customLabel = "Shopping" }
    return module
  }

  private static func store(_ model: AppModel, _ slot: ModuleSlot) -> WebBlockingStore {
    WebBlockingStore(app: model, slot: slot, gamblingList: PreviewData.gamblingList(count: 40))
  }

  private func settle(_ condition: () -> Bool) async {
    for _ in 0..<500 where !condition() { await Task.yield() }
  }

  // MARK: Footer copy (Step 5 slice 5.4, PRD PR-2: own sites are in the normal iPhone backup)

  @Test("M9 footer says sites are never sent to {{APP}}, not that they stay on this phone")
  func footerSaysNeverSent() async {
    let (model, _, _) = await Self.app(modules: [Self.module(.porn)])
    let store = Self.store(model, .porn)
    #expect(store.footer == "Sites are never sent to \(AppBrand.name).")
    #expect(!store.footer.contains("this phone"))
  }

  // MARK: Adding (a strengthening, applied at once)

  @Test("Adding a valid site applies it through the adapter at once")
  func addValidSiteApplies() async {
    let (model, screenTime, _) = await Self.app(modules: [Self.module(.porn)])
    #expect(await screenTime.webPlan == .auto(extraDomains: []))
    let store = Self.store(model, .porn)
    #expect(store.variantID == "M9-Default-Porn")
    store.draft = "  Missed-Site.Example. "
    await store.addSite()
    #expect(model.modules[.porn]?.webFilter.customDomains == ["missed-site.example"])
    #expect(await screenTime.webPlan == .auto(extraDomains: ["missed-site.example"]))
    #expect(store.addError == nil)
    #expect(store.draft.isEmpty)
    #expect(store.sheet == nil)
    #expect(store.ownSitesCount == "1 of 500")
  }

  @Test(
    "An invalid site shows the inline error and the suggestion; 'Use example.com' fills the field")
  func invalidSiteShowsSuggestion() async {
    let (model, screenTime, _) = await Self.app(modules: [Self.module(.gambling)])
    let store = Self.store(model, .gambling)
    let before = await screenTime.webPlan
    store.draft = "https://example.com/poker"
    await store.addSite()
    #expect(store.variant == .invalidDomain)
    #expect(store.addError == .invalid(suggestion: "example.com"))
    #expect(store.addErrorText == "Use just the site, like example.com (no https, no /…)")
    #expect(store.suggestionButtonTitle == "Use example.com")
    #expect(model.modules[.gambling]?.webFilter.customDomains.isEmpty == true)
    #expect(await screenTime.webPlan == before)

    store.useSuggestion()
    #expect(store.draft == "example.com")
    #expect(store.addError == nil)
    await store.addSite()
    #expect(model.modules[.gambling]?.webFilter.customDomains == ["example.com"])
  }

  @Test("IP addresses and localhost get only the error, no suggestion")
  func noSuggestionForIPs() async {
    let (model, _, _) = await Self.app(modules: [Self.module(.porn)])
    let store = Self.store(model, .porn)
    for input in ["192.168.1.10", "http://localhost:3000"] {
      store.draft = input
      await store.addSite()
      #expect(store.addError == .invalid(suggestion: nil))
      #expect(store.suggestionButtonTitle == nil)
    }
  }

  @Test(
    "The 501st own site (across all modules) is refused: 'You can add 500 sites. Remove one first.' (Step 7)")
  func fiveHundredFirstShowsFull() async {
    let porn = Self.module(.porn, own: Set((1...300).map { "p\($0).example" }))
    let gambling = Self.module(.gambling, own: Set((1...200).map { "g\($0).example" }))
    let (model, _, _) = await Self.app(modules: [porn, gambling])
    let store = Self.store(model, .gambling)
    #expect(store.variant == .ownSitesFull)
    #expect(!store.canAdd)
    #expect(store.ownSitesCount == "500 of 500")
    #expect(store.addErrorText == "You can add 500 sites. Remove one first.")
    // A module that holds none of them says where they are (Mac walk W-07).
    let full = Self.module(.gambling, own: Set((1...500).map { "g\($0).example" }))
    let (other, _, _) = await Self.app(modules: [Self.module(.porn, own: []), full])
    #expect(
      Self.store(other, .porn).addErrorText
        == "You can add 500 sites across all modules. Remove one in Gambling first.")
    store.draft = "five-hundred-first.example"
    await store.addSite()
    #expect(store.addError == .full)
    #expect(store.variant == .ownSitesFull)
    #expect(model.modules[.gambling]?.webFilter.customDomains.count == 200)
    // A site already on another module's list is not a new one: it still fits.
    store.draft = "p1.example"
    await store.addSite()
    #expect(model.modules[.gambling]?.webFilter.customDomains.contains("p1.example") == true)
  }

  @Test("H1: an 11th site that sorts first goes to Safari only and never pushes one of the first 10 out")
  func H1_addKeepsTheFirstTenInScreenTime() async {
    let first = (0..<10).map { "zz\($0).example" }
    let (model, _, _) = await Self.app(modules: [Self.module(.porn, own: Set(first))])
    let store = Self.store(model, .porn)
    store.draft = "aaa.example"
    await store.addSite()
    let web = model.modules[.porn]?.webFilter
    #expect(web?.customDomains.contains("aaa.example") == true)
    #expect(web?.screenTimeSites == Set(first))
    #expect(
      store.ownSitesScreenTimeNote
        == "The first 10 sites you add also block in other browsers and apps. The others block in Safari only."
    )
  }

  @Test("Adding a site the module already has changes nothing")
  func duplicateIsNoChange() async {
    let (model, screenTime, _) = await Self.app(modules: [Self.module(.porn, own: ["a.example"])])
    let store = Self.store(model, .porn)
    let applies = await screenTime.applyCount
    store.draft = "A.example"
    await store.addSite()
    #expect(store.addError == .duplicate)
    #expect(await screenTime.applyCount == applies)
  }

  // MARK: Weakening (M7)

  @Test("Removing an own site routes to the M7 gate (.removeCustomDomain); nothing changes yet")
  func removeRoutesToGate() async throws {
    let (model, screenTime, _) = await Self.app(modules: [Self.module(.porn, own: ["a.example"])])
    let store = Self.store(model, .porn)
    let plan = await screenTime.webPlan
    await store.removeSite("a.example")
    guard case .gate(let gate)? = store.sheet else {
      Issue.record("expected M7, got \(String(describing: store.sheet))")
      return
    }
    #expect(gate.variantID == "M7-Commit")
    #expect(
      ModuleEditClassifier.classify(from: gate.request.current, to: gate.request.proposed)
        .weakenings == [.removeCustomDomain])
    #expect(gate.request.summary == "Porn: remove one of your own sites")
    #expect(model.modules[.porn]?.webFilter.customDomains == ["a.example"])
    #expect(await screenTime.webPlan == plan)
  }

  @Test(
    "Turning the gambling list off routes to the M7 gate (.webFilterOff); turning it on applies at once"
  )
  func listOffRoutesToGate() async {
    let (model, screenTime, _) = await Self.app(modules: [Self.module(.gambling)])
    let store = Self.store(model, .gambling)
    #expect(store.isFilterOn)
    await store.setFilter(false)
    guard case .gate(let gate)? = store.sheet else {
      Issue.record("expected M7, got \(String(describing: store.sheet))")
      return
    }
    #expect(
      ModuleEditClassifier.classify(from: gate.request.current, to: gate.request.proposed)
        .weakenings == [.webFilterOff])
    #expect(gate.request.summary == "Gambling: web filter off")
    #expect(model.modules[.gambling]?.webFilter.gamblingList == true)
    #expect(await screenTime.webPlan == .specific(domains: Set(Self.list.prefix(40))))

    // From off (as after a passed gate), on is a strengthening: no gate.
    var off = Self.module(.gambling)
    off.webFilter.gamblingList = false
    let (offModel, offScreenTime, _) = await Self.app(modules: [off])
    let offStore = Self.store(offModel, .gambling)
    await offStore.setFilter(true)
    #expect(offStore.sheet == nil)
    #expect(offModel.modules[.gambling]?.webFilter.gamblingList == true)
    #expect(await offScreenTime.webPlan == .specific(domains: Set(Self.list.prefix(40))))
  }

  @Test(
    "WB-5: with Porn and Gambling on, the gated adult-filter-off leaves the gambling list applied")
  func weakeningOneLeavesTheOther() async {
    let (model, screenTime, _) = await Self.app(modules: [
      Self.module(.porn), Self.module(.gambling),
    ])
    #expect(await screenTime.webPlan == .auto(extraDomains: Set(Self.list.prefix(40))))
    let store = Self.store(model, .porn)
    await store.setFilter(false)
    guard case .gate(let gate)? = store.sheet else {
      Issue.record("expected M7")
      return
    }
    gate.start()
    (model.env.clock as? FixedClock)?.advance(by: 3600)
    gate.reason = "I set this up twice by mistake"
    await gate.confirm()
    #expect(gate.phase == .done)
    #expect(model.modules[.porn]?.webFilter.adultFilter == false)
    #expect(await screenTime.webPlan == .specific(domains: Set(Self.list.prefix(40))))
  }

  @Test("D7: a removed site's name never reaches the partner or the backend")
  func removedSiteNeverLeaves() async throws {
    let (model, _, partner) = await Self.app(
      modules: [Self.module(.porn, own: ["secret-site.example"])], paired: true)
    let store = Self.store(model, .porn)
    await store.removeSite("secret-site.example")
    guard case .gate(let gate)? = store.sheet else {
      Issue.record("expected M7")
      return
    }
    gate.start()
    (model.env.clock as? FixedClock)?.advance(by: 3600)
    gate.reason = "Not a problem site for me any more"
    await gate.confirm()
    #expect(model.modules[.porn]?.webFilter.customDomains.isEmpty == true)
    #expect(!partner.sentTamperEvents.isEmpty)
    let encoder = OutboundPayloadKeys.encoder()
    let sent =
      try partner.sentHeartbeats.map { try encoder.encode($0) }
      + partner.sentTamperEvents.map { try encoder.encode($0) }
    for data in sent {
      #expect(!String(decoding: data, as: UTF8.self).contains("secret-site"))
    }
    #expect(try outboundKeys(partner).isSubset(of: OutboundPayloadKeys.allowlist))
  }

  // MARK: No access

  @Test("No access after a revoke: M9-NoAccess, 'Turn back on' opens T6")
  func noAccessRevokedOpensT6() async {
    let (model, _, _) = await Self.app(
      status: .denied, everApproved: true, modules: [Self.module(.porn)])
    let store = Self.store(model, .porn)
    #expect(store.variant == .noAccess)
    #expect(store.accessRoute == .turnBackOn)
    #expect(store.noAccessButtonTitle == "Turn back on")
    #expect(!store.canAdd)
    store.draft = "a.example"
    await store.addSite()
    #expect(model.modules[.porn]?.webFilter.customDomains.isEmpty == true)
    model.dismissTakeover()
    await store.resolveAccess()
    #expect(model.isTakeoverPresented)
    #expect(store.sheet == nil)
  }

  @Test("No access, never approved: M9-NoAccess, 'Allow…' opens the FL-01b gate (O2-PreAlert)")
  func noAccessNeverOpensJustInTimeGate() async {
    let (model, screenTime, _) = await Self.app(
      status: .notDetermined, everApproved: false, modules: [Self.module(.gambling)])
    let store = Self.store(model, .gambling)
    #expect(store.variant == .noAccess)
    #expect(store.accessRoute == .allowAccess)
    #expect(store.noAccessMessage == "Blocking sites needs Screen Time access.")
    let task = Task { await store.resolveAccess() }
    await settle { store.gate.phase == .preAlert }
    #expect(store.gate.variantID == "O2-PreAlert")
    if case .access? = store.sheet {} else { Issue.record("expected the gate's sheet") }
    #expect(!model.isTakeoverPresented)
    await store.gate.continueTapped()
    await task.value
    #expect(await screenTime.requestAuthorizationCallCount == 1)
    #expect(store.sheet == nil)
    #expect(store.variant == .default)
  }

  // MARK: Gambling list states

  @Test("M9-Default (Gambling) shows count, version and date; M9-ListCapped says 'Top 40'")
  func gamblingListLines() async {
    let (model, _, _) = await Self.app(modules: [Self.module(.gambling)])
    let store = Self.store(model, .gambling)
    #expect(store.variantID == "M9-Default-Gambling")
    #expect(store.filterTitle == "Swiss gambling sites + top foreign casinos")
    #expect(store.filterDetail.hasPrefix("40 sites · List v1 · checked "))
    #expect(store.filterDetail.hasSuffix("Updates come with app updates."))
    #expect(store.listCappedTitle == nil)

    let capped = WebBlockingStore(
      app: model, slot: .gambling, gamblingList: PreviewData.gamblingList(count: 62))
    #expect(capped.variant == .listCapped)
    #expect(capped.listCappedTitle == "Top 40")
    #expect(
      capped.listCappedNote == "iOS lets an app block 50 sites by name. 10 are kept for your own.")

    // A list that could not be read (packaging bug) still gets an honest line, no invented version.
    let missing = WebBlockingStore(
      app: model, slot: .gambling,
      gamblingList: BundledGamblingList.Loaded(domains: [], summary: nil, problem: .missing))
    #expect(missing.filterDetail == "Updates come with app updates.")
  }

  @Test("Porn variant: the honest adult-filter line; Custom: own sites only")
  func pornAndCustomVariants() async {
    let (model, _, _) = await Self.app(modules: [Self.module(.porn), Self.module(.custom1)])
    let porn = Self.store(model, .porn)
    #expect(porn.filterTitle == "Apple adult filter")
    #expect(porn.filterDetail.hasPrefix("Adult websites: blocked by Apple's filter. "))
    #expect(
      porn.filterDetail.hasSuffix("Catches most adult sites, not all. Add one it misses below."))
    let custom = Self.store(model, .custom1)
    #expect(custom.variantID == "M9-Default-Custom")
    #expect(!custom.showsFilterToggle)
    await custom.setFilter(true)
    #expect(model.modules[.custom1]?.webFilter == .off)
  }

  @Test(
    "Preview states",
    arguments: [
      (PreviewData.WebBlockingState.defaultPorn, "M9-Default-Porn"),
      (.defaultGambling, "M9-Default-Gambling"),
      (.defaultCustom, "M9-Default-Custom"),
      (.listCapped, "M9-ListCapped"),
      (.invalidDomain, "M9-InvalidDomain"),
      (.ownSitesFull, "M9-OwnSitesFull"),
      (.noAccessRevoked, "M9-NoAccess"),
      (.noAccessNever, "M9-NoAccess"),
    ])
  func previewStates(state: PreviewData.WebBlockingState, expected: String) {
    #expect(PreviewData.webBlockingStore(state).variantID == expected)
  }

  // MARK: M2 labels

  @Test("M2 'Web blocking' labels")
  func moduleDetailLabels() async {
    let list = PreviewData.gamblingList(count: 40)
    let (model, _, _) = await Self.app(modules: [
      Self.module(.porn), Self.module(.gambling, own: ["a.example", "b.example"]),
      Self.module(.custom1), Self.module(.custom2, own: ["c.example"]),
    ])
    func line(_ slot: ModuleSlot) -> String {
      ModuleDetailStore(app: model, slot: slot, gamblingList: list).webLine
    }
    #expect(line(.porn) == "Apple adult filter")
    #expect(line(.gambling) == "Swiss + top foreign gambling sites (40) · 2 of your own sites")
    #expect(line(.custom1) == "Add sites")
    #expect(line(.custom2) == "1 of your own sites")
    let detail = ModuleDetailStore(app: model, slot: .gambling, gamblingList: list)
    detail.openWebBlocking()
    #expect(detail.webBlocking?.slot == .gambling)
    let social = ModuleDetailStore(app: model, slot: .social, gamblingList: list)
    social.openWebBlocking()
    #expect(social.webBlocking == nil)
  }

  // MARK: First apply (Step 2's add-module flow)

  @Test(
    "The add-module flow applies WebFilterSetting.defaultSetting on the first Porn / Gambling apply",
    arguments: [ModuleSlot.porn, .gambling])
  func firstApplyUsesDefaultWebFilter(slot: ModuleSlot) async throws {
    let (model, screenTime, _) = await Self.app(modules: [], paired: true)
    let home = HomeStore(app: model)
    home.addModule()
    home.flow.choose(slot)
    await home.flow.levelChosen(home.flow.levelStore?.proposed ?? .withDefaults(slot))
    #expect(home.flow.screen == .picker)
    var picks = FakeSelection()
    picks.apps = ["App 1"]
    await home.flow.picked(PickerSelection(opaque: picks.opaque, counts: picks.counts))
    let saved = try #require(model.modules[slot])
    #expect(saved.webFilter == WebFilterSetting.defaultSetting(for: slot.kind))
    #expect(await screenTime.applied[slot]?.webFilterApplied == true)
    let expected: WebFilterPlan =
      slot == .porn
      ? .auto(extraDomains: []) : .specific(domains: Set(Self.list.prefix(40)))
    #expect(await screenTime.webPlan == expected)
  }
}

/// Round 1 shared conventions, "Applying shields": `ShieldApplier` (and so `openSession` / `endSession` / the Monitor
/// re-shield) must never touch the shared `ungoon.web` store. ManagedSettings does not exist on Linux and the
/// Simulator build has no ShieldApplier, so the real invariant is a compile-time one (`ShieldOnlyStore` has no
/// `webContent` member); this guards that design in source, next to the fake-adapter test in SessionSafetyNetTests.
@Suite("ShieldApplier never touches the web store (source guard)")
struct ShieldApplierWebStoreGuardTests {
  @Test("ShieldApplier's code names no webContent, no ungoon.web, no web store")
  func shieldApplierNeverNamesTheWebStore() throws {
    let tests = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
      .deletingLastPathComponent()
    let file = tests.deletingLastPathComponent().appending(
      path: "Extensions/Shared/ShieldApplier.swift")
    let source = try String(contentsOf: file, encoding: .utf8)
    let code = source.split(separator: "\n", omittingEmptySubsequences: false)
      .map { line -> Substring in
        guard let comment = line.range(of: "//") else { return line }
        return line[..<comment.lowerBound]
      }
      .joined(separator: "\n")
    #expect(code.contains("struct ShieldOnlyStore"))
    for needle in [
      "webContent", "ungoon.web", "webStoreName", "blockedByFilter", "WebFilterLedger",
    ] {
      #expect(!code.contains(needle), "ShieldApplier code mentions \(needle)")
    }
  }
}
