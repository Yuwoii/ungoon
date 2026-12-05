import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// X6 helplines (SO-5, PF-30): the bundled file, its validation and the store's intents.
@MainActor
@Suite("X6 helplines (SO-5)")
struct HelplineTests {
  /// `apps/ios/App/Resources/helplines.json`, read from the checkout (also where the app bundle has no copy:
  /// the Linux type-check harness).
  static func repoFile() throws -> Data {
    let source = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
    let project = source.deletingLastPathComponent().deletingLastPathComponent()
    return try Data(contentsOf: project.appending(path: "App/Resources/helplines.json"))
  }

  /// The repo file with one edit applied to the first helpline.
  static func edited(_ edit: (inout [String: Any]) -> Void) throws -> Data {
    var root = try #require(
      JSONSerialization.jsonObject(with: repoFile()) as? [String: Any])
    var lines = try #require(root["helplines"] as? [[String: Any]])
    edit(&lines[0])
    root["helplines"] = lines
    return try JSONSerialization.data(withJSONObject: root)
  }

  static func store(
    _ links: FakeExternalLinkClient = FakeExternalLinkClient(), data: Data? = nil
  ) throws -> HelplinesStore {
    HelplinesStore(links: links, data: try data ?? repoFile())
  }

  #if canImport(Darwin)
    @Test("helplines.json ships in the app bundle and is the checked-in file")
    func bundled() throws {
      let data = try #require(HelplineFile.bundledData())
      #expect(data == (try Self.repoFile()))
      #expect(HelplinesStore(links: FakeExternalLinkClient()).variantID == "X6-Default")
    }
  #endif

  @Test("The file parses: SOS Spielsucht, 0800 040 080, two https sites")
  func parses() throws {
    let file = try HelplineFile.decode(Self.repoFile())
    #expect(file.version == HelplineFile.supportedVersion)
    #expect(file.checked == "2026-12-03")
    #expect(file.helplines.map(\.id) == ["sos-spielsucht", "dargebotene-hand-143"])
    let line = try #require(file.helplines.first)
    #expect(line.isGamblingOnly)
    #expect(line.name == "SOS Spielsucht")
    #expect(line.phone == "0800040080")
    #expect(line.phoneDisplay == "0800 040 080")
    #expect(line.callURL?.absoluteString == "tel:0800040080")
    #expect(line.allDay && line.free && line.anonymous)
    #expect(line.websites.map(\.host) == ["sos-spielsucht.ch", "sos-jeu.ch"])
    #expect(line.websites.map(\.language) == ["de", "fr"])
    #expect(line.websites.map(\.languageName) == ["Deutsch", "Français"])
    for site in line.websites {
      #expect(site.url.scheme == "https")
      #expect(HelplineFile.isValid(site))
    }
  }

  @Test("143 is for everyone: 24 h and anonymous, not promised free (connection fees may apply)")
  func dargeboteneHand() throws {
    let file = try HelplineFile.decode(Self.repoFile())
    let line = try #require(file.helplines.last)
    #expect(line.name == "Die Dargebotene Hand")
    #expect(line.callURL?.absoluteString == "tel:143")
    #expect(!line.isGamblingOnly)
    #expect(line.allDay && line.anonymous && !line.free)
    #expect(line.websites.map(\.url.absoluteString) == ["https://www.143.ch/de/"])
  }

  @Test("Outside Gambling only the lines for everyone show, and no Spielsperre note")
  func notGambling() throws {
    let store = HelplinesStore(
      links: FakeExternalLinkClient(), fromGambling: false, data: try Self.repoFile())
    #expect(store.helplines.map(\.id) == ["dargebotene-hand-143"])
    #expect(!store.isGambling)
    let gambling = try Self.store()
    #expect(gambling.helplines.map(\.id) == ["sos-spielsucht", "dargebotene-hand-143"])
    #expect(gambling.isGambling)
    // A line that is not free never says "The call is free."
    let notFree = HelplinesStore(
      links: FakeExternalLinkClient(), fromGambling: false, data: try Self.repoFile(),
      notice: store.helplines.first.map { .cannotCall($0) })
    #expect(notFree.noticeMessage == "Dial 143 from a phone.")
  }

  @Test("Numbers: digits only, 3 to 15 of them")
  func dialable() {
    #expect(HelplineFile.isDialable("0800040080"))
    #expect(HelplineFile.isDialable("143"))
    #expect(!HelplineFile.isDialable("0800 040 080"))
    #expect(!HelplineFile.isDialable("0800-040080"))
    #expect(!HelplineFile.isDialable("08"))
    #expect(!HelplineFile.isDialable("0800040080;ext=1"))
    #expect(!HelplineFile.isDialable("1234567890123456"))
    #expect(!HelplineFile.isDialable("٠٨٠٠٠٤٠٠٨٠"))
  }

  @Test("One bad entry rejects the whole file")
  func strict() throws {
    func error(_ edit: (inout [String: Any]) -> Void) -> HelplineFile.Invalid? {
      do {
        _ = try HelplineFile.decode(Self.edited(edit))
        return nil
      } catch {
        return error as? HelplineFile.Invalid
      }
    }
    #expect(error { $0["phone"] = "0800 CALL" } == .phone("sos-spielsucht"))
    #expect(error { $0["phoneDisplay"] = "0800 040 081" } == .phone("sos-spielsucht"))
    #expect(error { $0["name"] = "  " } == .emptyName("sos-spielsucht"))
    var site: [String: Any] = ["host": "sos-spielsucht.ch", "language": "de"]
    site["languageName"] = "Deutsch"
    site["url"] = "http://www.sos-spielsucht.ch/"
    #expect(error { $0["websites"] = [site] } == .website("sos-spielsucht.ch"))
    var elsewhere = site
    elsewhere["url"] = "https://example.com/sos-spielsucht.ch"
    #expect(error { $0["websites"] = [elsewhere] } == .website("sos-spielsucht.ch"))
    var lookalike = site
    lookalike["url"] = "https://notsos-spielsucht.ch/"
    #expect(error { $0["websites"] = [lookalike] } == .website("sos-spielsucht.ch"))

    var root = try #require(
      JSONSerialization.jsonObject(with: Self.repoFile()) as? [String: Any])
    let lines = try #require(root["helplines"] as? [[String: Any]])
    root["helplines"] = lines + lines
    #expect(throws: HelplineFile.Invalid.duplicateID("sos-spielsucht")) {
      try HelplineFile.decode(JSONSerialization.data(withJSONObject: root))
    }
    root["helplines"] = [[String: Any]]()
    #expect(throws: HelplineFile.Invalid.noHelplines) {
      try HelplineFile.decode(JSONSerialization.data(withJSONObject: root))
    }
    root["helplines"] = lines
    root["version"] = 2
    #expect(throws: HelplineFile.Invalid.unsupportedVersion(2)) {
      try HelplineFile.decode(JSONSerialization.data(withJSONObject: root))
    }
  }

  @Test("Missing or damaged file: no number is shown, nothing can be dialled")
  func unavailable() throws {
    let links = FakeExternalLinkClient()
    let missing = HelplinesStore(links: links, data: nil)
    #expect(missing.state == .unavailable)
    #expect(missing.variantID == "X6-Unavailable")
    #expect(missing.helplines.isEmpty)
    let cutOff = Data("{ \"version\": 1,".utf8)
    #expect(HelplinesStore(links: links, data: cutOff).state == .unavailable)
    #expect(HelplinesStore(links: links, data: Data()).state == .unavailable)
    let invalid = try Self.edited { $0["phone"] = "tel:0800040080" }
    #expect(HelplinesStore(links: links, data: invalid).state == .unavailable)
    #expect(links.opened.isEmpty)
  }

  @Test("Copy: wireframe X6 titles and VoiceOver labels")
  func copy() throws {
    let store = try Self.store()
    #expect(store.variantID == "X6-Default")
    let line = try #require(store.helplines.first)
    #expect(store.availabilityLine(line) == "24 h · free · anonymous")
    #expect(store.availabilityAccessibilityLabel(line) == "24 hours a day, free, anonymous")
    #expect(store.callTitle(line) == "Call 0800 040 080")
    #expect(store.websiteTitle(line.websites[0]) == "sos-spielsucht.ch (Deutsch)")
    #expect(store.websiteTitle(line.websites[1]) == "sos-jeu.ch (Français)")
    let english = Locale(identifier: "en")
    #expect(
      store.websiteAccessibilityLabel(line.websites[0], locale: english)
        == "Open sos-spielsucht.ch, German")
    #expect(
      store.websiteAccessibilityLabel(line.websites[1], locale: english)
        == "Open sos-jeu.ch, French")
    #expect(store.noticeTitle == nil && store.noticeMessage == nil)
  }

  @Test("Call dials tel:0800040080 through the link client; links open their https page")
  func opens() async throws {
    let links = FakeExternalLinkClient()
    let store = try Self.store(links)
    let line = try #require(store.helplines.first)
    await store.call(line)
    await store.open(line.websites[0])
    await store.open(line.websites[1])
    let opened = links.opened.map(\.absoluteString)
    #expect(opened.first == "tel:0800040080")
    #expect(opened.dropFirst() == ["https://www.sos-spielsucht.ch/de/", "https://sos-jeu.ch/"])
    #expect(store.notice == nil)
  }

  @Test("A device that can't call (iPad, Simulator) shows the number to dial instead")
  func cannotCall() async throws {
    let links = FakeExternalLinkClient(failingSchemes: ["tel"])
    let store = try Self.store(links)
    let line = try #require(store.helplines.first)
    await store.call(line)
    #expect(store.notice == .cannotCall(line))
    #expect(store.variantID == "X6-CannotCall")
    #expect(store.noticeTitle == "This device can't place calls.")
    #expect(store.noticeMessage == "Dial 0800 040 080 from a phone. The call is free.")
    // A link that opens clears the notice.
    await store.open(line.websites[0])
    #expect(store.notice == nil)
    #expect(links.opened.map(\.absoluteString) == ["https://www.sos-spielsucht.ch/de/"])
  }

  @Test("A link that doesn't open names the site to type in")
  func cannotOpen() async throws {
    let store = try Self.store(FakeExternalLinkClient(failingSchemes: ["https"]))
    let site = try #require(store.helplines.first?.websites.last)
    await store.open(site)
    #expect(store.notice == .cannotOpen(site))
    #expect(store.variantID == "X6-CannotOpen")
    #expect(store.noticeMessage == "Type sos-jeu.ch into your browser.")
  }

  @Test("Device only: calling and opening links sends nothing to the backend (D7, PR-1)")
  func deviceOnly() async throws {
    let harness = await Harness.protected()
    let before = harness.partner.sentHeartbeats.count
    let links = FakeExternalLinkClient()
    let store = try Self.store(links)
    let line = try #require(store.helplines.first)
    await store.call(line)
    await store.open(line.websites[0])
    #expect(links.opened.count == 2)
    #expect(harness.partner.sentHeartbeats.count == before)
    #expect(harness.partner.sentTamperEvents.isEmpty)
    #expect(harness.partner.sentUnlockRequests.isEmpty)
    #expect(harness.partner.sentWeakeningRequests.isEmpty)
  }
}
