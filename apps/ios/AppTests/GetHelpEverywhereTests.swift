import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Round 1 Step 3D: one GetHelpButton everywhere (SO-1), X1's "Remember why" and block 3's HelplineRow buttons
/// (SO-5), and the String Catalog without "SOS" (SO-1 (c)).
@MainActor
@Suite("Get help everywhere (SO-1, SO-5)")
struct GetHelpEverywhereTests {
  // MARK: GetHelpButton styles

  @Test("Home: prominent on every variant except the supporter Home, which draws it as a link")
  func homeStyles() {
    #expect(HomeStore(app: PreviewData.model(.protected)).getHelpStyle == .prominent)
    #expect(HomeStore(app: PreviewData.model(.soloSocial)).getHelpStyle == .prominent)
    #expect(HomeStore(app: PreviewData.model(.supporter)).getHelpStyle == .link)
  }

  @Test(
    "M7: a link in every state, prominent on M7-Denied, none while closing; opens X1 from the gate")
  func gateStyles() {
    let model = PreviewData.model(.protected)
    let store = PreviewData.gateStore(model, slot: .porn, to: .commit)
    let link: [WeakeningGateStore.Phase] = [
      .nudge(readyAt: model.now), .commit(readyAt: model.now),
      .lockdownChoice(canAsk: true, delayUntil: model.now), .lockActive(until: model.now),
      .sent(requestID: UUID(), at: model.now), .expired, .scheduled(replaced: false),
      .rejected("x"),
    ]
    for phase in link {
      store.phase = phase
      #expect(store.getHelpStyle == .link)
    }
    store.phase = .denied
    #expect(store.getHelpStyle == .prominent)
    store.phase = .done
    #expect(store.getHelpStyle == nil)
    store.openHelp()
    #expect(model.helpPresentation?.origin == .weakeningGate(.porn))
  }

  @Test("M2 and Settings open the same X1")
  func otherEntries() {
    let model = PreviewData.model(.protected)
    ModuleDetailStore(app: model, slot: .gambling).openHelp()
    #expect(model.helpPresentation?.origin == .module(.gambling))
    SettingsStore(app: model).openHelp()
    #expect(model.helpPresentation?.origin == .settings)
  }

  // MARK: Block 2 "Remember why"

  @Test(
    "Remember why: the module's note from its own entry, else the general note's first line; nil when empty"
  )
  func whyPreview() {
    let filled = PreviewData.model(.whyFilled)
    #expect(
      GetHelpStore(app: filled, context: HelpContext(origin: .home)).whyPreview
        == "I lost 600 francs in March. I want to save for the flat instead.")
    #expect(
      GetHelpStore(app: filled, context: HelpContext(origin: .module(.gambling))).whyPreview
        == "Every bet is a week of rent.")
    #expect(
      GetHelpStore(app: filled, context: HelpContext(origin: .weakeningGate(.social))).whyPreview
        == "I lost 600 francs in March. I want to save for the flat instead.")
    let empty = PreviewData.model(.protected)
    empty.setWhy("")
    #expect(GetHelpStore(app: empty, context: HelpContext(origin: .home)).whyPreview == nil)
    empty.setWhy("\n  \nFirst real line\nsecond")
    #expect(
      GetHelpStore(app: empty, context: HelpContext(origin: .home)).whyPreview == "First real line")
  }

  // MARK: HelplineRow

  private static func store(
    _ links: FakeExternalLinkClient = FakeExternalLinkClient(), module: ModuleKind? = nil
  ) throws -> HelplinesStore {
    try HelplineTests.store(links, module: module)
  }

  private static func line(_ store: HelplinesStore, _ id: String) throws -> Helpline {
    try #require(store.helplines.first { $0.id == id })
  }

  @Test(
    "Buttons: Call / Chat / WhatsApp / Write per line, websites only where nothing else lets you write"
  )
  func buttons() throws {
    let store = try Self.store()
    let titles = { (id: String) in try store.buttons(for: Self.line(store, id)).map(\.title) }
    #expect(
      try titles("sos-spielsucht") == ["Call", "Website (German)", "Website (French)"])
    #expect(
      try titles("dargebotene-hand-143") == [
        "Call", "Call English line (6–11 pm)", "Chat", "Write",
      ])
    #expect(try titles("pro-juventute-147") == ["Call", "WhatsApp", "Write"])
    #expect(try titles("safezone") == ["Write"])
  }

  @Test("Button labels for VoiceOver name the line (and the number for calls)")
  func buttonLabels() throws {
    let store = try Self.store()
    let sos = try store.buttons(for: Self.line(store, "sos-spielsucht"))
    #expect(sos[0].accessibilityLabel == "Call SOS Spielsucht, 0800 040 080")
    #expect(sos[1].accessibilityLabel == "Website (German), opens sos-spielsucht.ch")
    let hand = try store.buttons(for: Self.line(store, "dargebotene-hand-143"))
    #expect(hand[1].accessibilityLabel == "Call English line (6–11 pm), 0800 143 000")
    #expect(hand[2].accessibilityLabel == "Chat with Die Dargebotene Hand")
    let youth = try store.buttons(for: Self.line(store, "pro-juventute-147"))
    #expect(youth[1].accessibilityLabel == "Pro Juventute 147 on WhatsApp, Daily 7:30 am–10 pm")
    #expect(youth[2].accessibilityLabel == "Write to Pro Juventute 147")
    let safe = try store.buttons(for: Self.line(store, "safezone"))
    #expect(safe[0].accessibilityLabel == "Write to SafeZone.ch, opens safezone.ch")
  }

  @Test("German button titles come from the catalog's own texts")
  func germanButtons() throws {
    let store = HelplinesStore(
      links: FakeExternalLinkClient(), module: nil, data: try HelplineTests.repoFile(),
      language: "de")
    let sos = try store.buttons(for: Self.line(store, "sos-spielsucht"))
    #expect(sos.map(\.title).dropFirst() == ["Website (Deutsch)", "Website (Französisch)"])
  }

  @Test("Every tap opens only tel:, mailto: or https on the device, in button order")
  func taps() async throws {
    let links = FakeExternalLinkClient()
    let store = try Self.store(links)
    var expected: [String] = []
    for line in store.helplines {
      for button in store.buttons(for: line) {
        await store.tap(button, of: line)
        expected.append(try #require(button.channel.link).absoluteString)
      }
    }
    let opened = links.opened.map(\.absoluteString)
    #expect(opened == expected)
    #expect(opened.contains("tel:0800040080"))
    #expect(opened.contains("tel:0800143000"))
    #expect(opened.contains("mailto:beratung@147.ch"))
    #expect(
      opened.allSatisfy {
        $0.hasPrefix("tel:") || $0.hasPrefix("mailto:") || $0.hasPrefix("https://")
      })
    #expect(store.notice == nil)
  }

  @Test("A failed tap shows its notice under that line; an emergency one in the footer")
  func noticePlacement() async throws {
    let store = try Self.store(FakeExternalLinkClient(failingSchemes: ["tel"]))
    let hand = try Self.line(store, "dargebotene-hand-143")
    let english = try #require(
      store.buttons(for: hand).first { $0.title.hasPrefix("Call English") })
    await store.tap(english, of: hand)
    #expect(store.notice == .cannotCallNumber(english.channel))
    #expect(store.noticeMessage == "Dial 0800 143 000 from a phone.")
    #expect(store.noticeBelongs(to: hand))
    #expect(!store.isEmergencyNotice)
    let sos = try Self.line(store, "sos-spielsucht")
    #expect(!store.noticeBelongs(to: sos))
    await store.callEmergency(store.emergency[0])
    #expect(store.isEmergencyNotice)
    #expect(!store.helplines.contains { store.noticeBelongs(to: $0) })
  }

  // MARK: String Catalog

  /// `App/Resources/Localizable.xcstrings`, read from the checkout.
  static func catalog() throws -> [String: Any] {
    let source = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
    let project = source.deletingLastPathComponent().deletingLastPathComponent()
    let data = try Data(contentsOf: project.appending(path: "App/Resources/Localizable.xcstrings"))
    let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    return try #require(root["strings"] as? [String: Any])
  }

  /// Every visible text of one entry: the key and each localisation's value.
  static func texts(_ key: String, _ entry: Any) -> [String] {
    var texts = [key]
    let localizations = (entry as? [String: Any])?["localizations"] as? [String: Any] ?? [:]
    for case let localization as [String: Any] in localizations.values {
      if let unit = localization["stringUnit"] as? [String: Any],
        let value = unit["value"] as? String
      {
        texts.append(value)
      }
    }
    return texts
  }

  @Test("No user-facing catalog string says \"SOS\", except the helpline name \"SOS Spielsucht\"")
  func noSOS() throws {
    var offenders: [String] = []
    for (key, entry) in try Self.catalog() {
      for text in Self.texts(key, entry)
      where text.replacingOccurrences(of: "SOS Spielsucht", with: "").contains("SOS") {
        offenders.append(text)
      }
    }
    #expect(offenders.isEmpty, "catalog strings with SOS: \(offenders)")
  }

  @Test(
    "The partner's push reads \"hard moment\" in English and German for every push.sos.* key",
    arguments: ["none", "discreet", "social", "gaming", "gambling", "porn", "custom"])
  func pushTexts(suffix: String) throws {
    let entry = try #require(Self.catalog()["push.sos.\(suffix)"] as? [String: Any])
    let localizations = try #require(entry["localizations"] as? [String: Any])
    let en = try #require(
      ((localizations["en"] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"]
        as? String)
    let de = try #require(
      ((localizations["de"] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"]
        as? String)
    #expect(en.contains("hard moment"))
    #expect(de.contains("hat es gerade schwer"))
    #expect(en.contains("%@") && de.contains("%@"))
    #expect(!de.contains("ß"))
  }

  /// The English and German values of one catalog key (the plain `stringUnit` value).
  static func values(_ key: String) throws -> (en: String, de: String) {
    let entry = try #require(catalog()[key] as? [String: Any], "missing key \(key)")
    let localizations = try #require(entry["localizations"] as? [String: Any])
    func value(_ language: String) throws -> String {
      try #require(
        ((localizations[language] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"]
          as? String, "no \(language) for \(key)")
    }
    return (try value("en"), try value("de"))
  }

  @Test("SO-4: the push title is \"Hard moment\" in English and German, never \"SOS\"")
  func pushTitle() throws {
    let title = try Self.values("push.sos.title")
    #expect(title.en == "Hard moment")
    #expect(!title.de.isEmpty && !title.de.contains("SOS") && !title.de.contains("ß"))
  }

  @Test("P7-SOS: the partner's feed row is in English and German, worded like push.sos.none")
  func partnerFeedTranslated() throws {
    let row = try Self.values("%@ is having a hard moment.")
    let push = try Self.values("push.sos.none")
    #expect(row.en == push.en)
    #expect(row.de == push.de)
    #expect(try Self.catalog()["%@ is having a hard moment and could use a message."] == nil)
  }

  @Test("X3-Saved: English says \"1 of 1 urge\" (plural on the second number)")
  func urgesPlural() throws {
    let entry = try #require(
      Self.catalog()["You got through %lld of %lld urges this month."] as? [String: Any])
    let localizations = try #require(entry["localizations"] as? [String: Any])
    let en = try #require(localizations["en"] as? [String: Any])
    let value = try #require((en["stringUnit"] as? [String: Any])?["value"] as? String)
    #expect(value == "You got through %1$lld of %#@arg2@ this month.")
    let arg2 = try #require(
      (en["substitutions"] as? [String: Any])?["arg2"] as? [String: Any])
    #expect(arg2["argNum"] as? Int == 2)
    let plural = try #require(
      (arg2["variations"] as? [String: Any])?["plural"] as? [String: Any])
    let one = (plural["one"] as? [String: Any])?["stringUnit"] as? [String: Any]
    let other = (plural["other"] as? [String: Any])?["stringUnit"] as? [String: Any]
    #expect(one?["value"] as? String == "%arg urge")
    #expect(other?["value"] as? String == "%arg urges")
  }

  @Test("The new Get help strings are in English and German (Swiss spelling: no ß)")
  func newStringsTranslated() throws {
    let catalog = try Self.catalog()
    let keys = [
      "Get help", "Tools for a strong urge, your partner and helplines.",
      "A strong urge feels urgent, but it rises and falls. Pick one thing below. You can close this any time.",
      "%@ isn't a crisis service. In danger right now? In Switzerland, call 144 or 112. Elsewhere, call your local emergency number.",
      "Get through the urge · 10 min", "Remember why", "Reach someone", "Did you get through it?",
      "Only you see this.", "Urge still strong? Get help", "Call", "Chat", "WhatsApp", "Write",
      "Lower %@'s level", "Wait 24 h, then it changes", "Ask %@",
      "Updating the app usually fixes this.",
    ]
    for key in keys {
      let entry = try #require(catalog[key] as? [String: Any], "missing key \(key)")
      let localizations = try #require(entry["localizations"] as? [String: Any])
      #expect(localizations["de"] != nil, "no German for \(key)")
      #expect(!Self.texts(key, entry).contains { $0.contains("ß") }, "ß in \(key)")
    }
  }
}
