import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Step 7 (plan 09 §6.4, §7.2, §13 answer 1): the Safari list on M2 (row, just-in-time setup, other-browser tip),
/// own sites past the first 10 on M9, and the rule that no partner-facing text names a site or a category.
@MainActor
@Suite("Safari list on M2, own sites past 10, partner copy")
struct SafariListModuleTests {
  // MARK: M2 (Porn / Gambling module)

  @Test("M2: the Safari list row opens the setup sheet just in time, M9 once it is set up")
  func moduleRow() async {
    let screen = await SafariListScreen.make(modules: [
      SafariFixture.module(.porn), SafariFixture.module(.social),
    ])
    let model = screen.fixture.model
    let porn = ModuleDetailStore(
      app: model, slot: .porn, gamblingList: PreviewData.gamblingList())
    #expect(porn.showsSafariList)
    #expect(porn.safari.statusText == "Not set up")
    #expect(porn.safariListHint == "Opens the setup")
    porn.openSafariList()
    #expect(porn.safari.isSetupPresented)
    #expect(porn.webBlocking == nil)

    await screen.fixture.safari.setSwitchOnWhenSettingsOpen(true)
    await porn.safari.openSettings()
    porn.safari.isSetupPresented = false
    #expect(porn.safari.statusText == "On")
    #expect(porn.safariListHint == "Opens web blocking")
    porn.openSafariList()
    #expect(!porn.safari.isSetupPresented)
    #expect(porn.webBlocking != nil)

    // Social has no web filter: no row and no tip.
    let social = ModuleDetailStore(app: model, slot: .social)
    #expect(!social.showsSafariList)
    #expect(social.browserTip == nil)
  }

  @Test(
    "M2: the other-browser tip is on Porn and Gambling only, and its button opens the app picker",
    arguments: [ModuleSlot.porn, .gambling])
  func browserTip(slot: ModuleSlot) async {
    let screen = await SafariListScreen.make(modules: [SafariFixture.module(slot)])
    let store = ModuleDetailStore(
      app: screen.fixture.model, slot: slot, gamblingList: PreviewData.gamblingList())
    #expect(
      store.browserTip
        == "The Safari list doesn't work in Chrome or other browsers. "
        + "You can block those apps here.")
    // "Pick browsers" is the module's existing picker flow (M3).
    await store.openPicker()
    guard case .picker? = store.sheet else {
      Issue.record("expected the M3 picker, got \(String(describing: store.sheet))")
      return
    }
  }

  @Test("M2: a Custom module gets neither the row nor the tip")
  func customHasNoRow() async {
    let screen = await SafariListScreen.make(modules: [SafariFixture.module(.custom1)])
    let store = ModuleDetailStore(app: screen.fixture.model, slot: .custom1)
    #expect(!store.showsSafariList)
    #expect(store.browserTip == nil)
  }

  // MARK: Own sites past the first 10 (plan 09 §6.4)

  /// Porn at `level` with `count` own sites added one by one (the first 10 land in Screen Time).
  private static func ownSites(
    _ count: Int, level: Level = .commit, state: SafariBlockerState = .on
  ) async -> (screen: SafariListScreen, store: WebBlockingStore) {
    let screen = await SafariListScreen.make(
      modules: [SafariFixture.module(.porn, level: level)], state: state)
    for index in 1...count {
      _ = await screen.fixture.model.addOwnSite("site\(index).example", to: .porn)
    }
    await screen.fixture.model.safariBlocker.waitUntilIdle()
    let store = screen.fixture.webStore(.porn)
    await store.safari.load()
    return (screen, store)
  }

  @Test("The 11th own site is added, for Safari only, and the screen says which is which")
  func eleventhIsSafariOnly() async {
    let (screen, store) = await Self.ownSites(10)
    #expect(store.ownSitesCount == "10 of 500")
    #expect(store.canAdd)
    store.draft = "Eleventh.example"
    await store.addSite()
    await screen.fixture.model.safariBlocker.waitUntilIdle()
    #expect(store.addError == nil)
    #expect(store.draft.isEmpty)
    #expect(store.ownSites.count == 11)
    #expect(store.ownSites.last == "eleventh.example")
    #expect(store.ownSitesCount == "11 of 500")
    // The first 10 stay in Screen Time; the 11th is in the Safari rules only.
    #expect(store.coverage("site1.example") == "Every browser and app")
    #expect(store.coverage("site10.example") == "Every browser and app")
    #expect(store.coverage("eleventh.example") == "Safari only")
    #expect(screen.fixture.model.modules[.porn]?.webFilter.customDomains.count == 10)
    #expect(
      await screen.fixture.safari.loadedRules
        == SafariFixture.rules([.porn], ownSites: screen.fixture.model.ownSites(for: .porn)))
    #expect(
      store.ownSitesRule
        == "The first 10 sites you add are blocked by Screen Time in every browser and app, "
        + "and in Safari. Later ones are blocked in Safari only.")
    // The list is on, so there is nothing to warn about.
    #expect(store.safariOnlyWarning == nil)
    #expect(store.variant == .default)
  }

  @Test("Safari-only sites while the Safari list is not on: a plain warning")
  func safariOnlyWarning() async {
    let (_, store) = await Self.ownSites(11, state: .notSetUp)
    #expect(store.safari.status == .notSetUp)
    #expect(
      store.safariOnlyWarning
        == "The Safari list is not on, so sites marked “Safari only” are not blocked.")
    // With Screen Time sites only there is nothing Safari-only to warn about.
    let (_, ten) = await Self.ownSites(10, state: .notSetUp)
    #expect(ten.safariOnlyWarning == nil)
  }

  @Test("Removing a Safari-only site goes through the module's gate and tells the partner no site")
  func removeSafariOnlyThroughGate() async throws {
    let (screen, store) = await Self.ownSites(11)
    let sentBefore = screen.fixture.partner.sentTamperEvents.count
    await store.removeSite("site11.example")
    guard case .gate(let gate)? = store.sheet else {
      Issue.record("expected M7, got \(String(describing: store.sheet))")
      return
    }
    #expect(gate.variantID == "M7-Commit")
    #expect(gate.request.action == .removeSafariOnlySite("site11.example"))
    #expect(gate.request.summary == "Porn: remove one of your own sites")
    // Nothing changes before the gate is passed.
    #expect(store.ownSites.count == 11)

    #expect(await screen.fixture.passGate(of: store))
    #expect(store.ownSites.count == 10)
    #expect(!store.ownSites.contains("site11.example"))
    #expect(screen.fixture.model.modules[.porn]?.webFilter.customDomains.count == 10)
    #expect(
      await screen.fixture.safari.loadedRules
        == SafariFixture.rules([.porn], ownSites: screen.fixture.model.ownSites(for: .porn)))
    // TA-4: the module and the weakening code, never the site.
    let sent = screen.fixture.partner.sentTamperEvents.dropFirst(sentBefore)
    #expect(sent.count == 1)
    let wire = try #require(
      String(bytes: try JSONEncoder().encode(Array(sent)), encoding: .utf8))
    #expect(wire.contains("remove_custom_domain"))
    #expect(!wire.contains("site11"))
    #expect(!wire.contains(".example"))
  }

  @Test("A Screen Time site still takes the existing path (the module changes after the gate)")
  func removeScreenTimeSiteUnchanged() async {
    let (screen, store) = await Self.ownSites(11)
    await store.removeSite("site1.example")
    guard case .gate(let gate)? = store.sheet else {
      Issue.record("expected M7, got \(String(describing: store.sheet))")
      return
    }
    #expect(gate.request.action == .apply)
    #expect(await screen.fixture.passGate(of: store))
    // The oldest Safari-only site moved up into Screen Time.
    #expect(store.ownSites.count == 10)
    #expect(store.coverage("site11.example") == "Every browser and app")
  }

  @Test(
    "At Lockdown a Safari-only site opens the same gate as a Screen Time site: ask the partner or wait 24 h"
  )
  func lockdownSafariOnlyRemoval() async throws {
    // The waiting, the cancel and the apply are in `SafariOnlyRemovalLockdownTests`.
    let (_, store) = await Self.ownSites(11, level: .lockdown)
    await store.removeSite("site11.example")
    guard case .gate(let gate)? = store.sheet else {
      Issue.record("expected M7, got \(String(describing: store.sheet))")
      return
    }
    #expect(gate.variantID == "M7-LockdownChoice")
    #expect(gate.request.action == .removeSafariOnlySite("site11.example"))
    #expect(store.removeNotice == nil)
    #expect(store.ownSites.count == 11)
  }

  @Test("The cap is 500 across all modules; the full message names it")
  func fullAtFiveHundred() async {
    let store = PreviewData.webBlockingStore(.ownSitesFull)
    #expect(store.variant == .ownSitesFull)
    #expect(store.ownSitesCount == "500 of 500")
    #expect(!store.canAdd)
    #expect(store.addErrorText == "You can add 500 sites. Remove one first.")
    #expect(store.ownSites.filter { store.isInScreenTime($0) }.count == 10)
    store.draft = "one-more.example"
    await store.addSite()
    #expect(store.addError == .full)
    #expect(store.ownSites.count == 500)
  }

  // MARK: Partner copy (plan 09 §7.2, D7)

  /// Words that would give a site, a list or a category away.
  private static let forbidden = [
    "porn", "gambl", "casino", "adult", "glücksspiel", "glucksspiel", "erwachsen", "wett",
    ".example", ".com", ".ch", "http", "www.",
  ]

  private static func isClean(_ text: String) -> Bool {
    let lower = text.lowercased()
    return !forbidden.contains { lower.contains($0) }
  }

  @Test("The partner's texts name the main switch only: no site, no list, no category, EN and DE")
  func partnerTextsAreClean() async throws {
    // The push the partner's phone shows.
    let push = try GetHelpEverywhereTests.values("push.web_blocker_off")
    #expect(push.en == "%@'s Safari website list was switched off.")
    #expect(push.de == "Die Safari-Websiteliste von %@ wurde ausgeschaltet.")
    // The partner's in-app feed row (P7), built with every own site and list on the friend's side unknown here.
    let alerts = PreviewData.alertsStore(.webBlockerOff)
    let alert = try #require(alerts.alerts.first)
    let sentence = alerts.sentence(alert)
    #expect(sentence.hasPrefix("Jo's Safari website list was switched off."))
    #expect(sentence.contains("Safari only"))
    #expect(alerts.symbol(alert) == "exclamationmark.triangle.fill")
    #expect(alerts.offersMessage(alert))
    let feedKey =
      "%@'s Safari website list was switched off. It covers Safari only; switching it off for one "
      + "site, for private tabs or for one profile is not seen."
    let feed = try GetHelpEverywhereTests.values(feedKey)
    for text in [push.en, push.de, sentence, feed.en, feed.de] {
      #expect(Self.isClean(text), "partner text gives something away: \(text)")
    }
  }

  @Test("What the app tells the user about the partner names no site or category either")
  func userSidePartnerLinesAreClean() async throws {
    // Porn and Gambling on, 11 own sites, the list switched off behind the app's back.
    let (screen, store) = await Self.ownSites(11)
    await screen.fixture.safari.setSwitch(on: false)
    await screen.fixture.model.checkSafariBlocker()
    #expect(store.safari.status == .switchedOff)
    let lines = [store.safari.detail, store.safari.partnerText, store.safari.limitsText]
    for line in lines.compactMap({ $0 }) {
      #expect(Self.isClean(line), "gives something away: \(line)")
    }
    // What really left the phone: the kind and a time.
    #expect(screen.fixture.webBlockerOffReports.count == 1)
    let wire = try #require(
      String(
        bytes: try JSONEncoder().encode(screen.fixture.partner.sentTamperEvents), encoding: .utf8))
    #expect(wire.contains("web_blocker_off"))
    #expect(!wire.contains(".example"))
    #expect(!wire.lowercased().contains("porn"))
  }

  @Test("Every state of the row and the sheet uses words that name no site and no category")
  func rowTextsAreClean() async {
    var texts: [String] = []
    for state in PreviewData.SafariListState.allCases {
      let store = PreviewData.safariListStore(state)
      await store.load()
      texts += [
        store.title, store.statusText, store.detail, store.actionTitle, store.busyText,
        store.testResultTitle, store.testResultMessage, store.noticeText, store.limitsText,
        store.partnerText, store.listLine, store.setupTitle, store.setupSteps,
        store.setupStillOffTitle, store.setupStillOffMessage,
      ].compactMap { $0 }
      texts += store.setupLines
    }
    let phases: [SafariListStore.SetupPhase] = [
      .done(.working), .done(.rulesNotActive), .done(.inconclusive), .notWorking,
    ]
    for phase in phases {
      let store = PreviewData.safariSetupStore(phase)
      texts += [store.setupDoneTitle, store.setupDoneMessage].compactMap { $0 }
    }
    #expect(texts.count > 100)
    for text in Set(texts) {
      #expect(Self.isClean(text), "gives something away: \(text)")
    }
  }

  // MARK: String Catalog (NFR-9)

  @Test("Every Safari list string is in the catalog in English and German")
  func catalogHasGerman() throws {
    let keys = [
      "Safari list", "Safari list (1 site)", "Safari list (%@ sites)", "Not set up",
      "Switched off in Settings", "Not working", "Checking…", "Open Safari settings", "Test now",
      "It works.", "The list is not active.", "Could not check.", "Pick browsers", "Safari only",
      "Every browser and app", "Still off.", "The Safari list is on.",
      "Safari settings were just opened. Wait a few seconds, then tap again.",
      "Settings did not open. Go to Settings › Apps › Safari › Extensions › %@.",
      "List v%lld · %@. Updates come with app updates.",
      "In Settings, turn on “Allow Extension”, then “Allow in Private Browsing”. Then come back here.",
      "The Safari list doesn't work in Chrome or other browsers. You can block those apps here.",
    ]
    for key in keys {
      let value = try GetHelpEverywhereTests.values(key)
      #expect(!value.de.isEmpty, "no German for \(key)")
      #expect(!value.de.contains("ß"), "Swiss spelling: \(key)")
    }
    // The limits block in both languages keeps the one placeholder for the app's name.
    let limits = try GetHelpEverywhereTests.values(
      "Works in Safari. Not in Chrome or other browsers, and not inside other apps. Safari lets you "
        + "switch it off for one site, for private tabs or for one profile; %@ can't see that.")
    #expect(limits.en.components(separatedBy: "%@").count == 2)
    #expect(limits.de.components(separatedBy: "%@").count == 2)
    #expect(limits.de != limits.en)
  }
}
