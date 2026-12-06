import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// X6 / X1 helplines (SO-5, PF-30): the store that loads the UngoonCore catalog (`HelplineFile` v2), orders it by
/// context, fails closed and opens links from the device only. Catalog validation itself: UngoonCore
/// `HelplineCatalogTests`.
@MainActor
@Suite("Helplines store (SO-5)")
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
    _ links: FakeExternalLinkClient = FakeExternalLinkClient(), module: ModuleKind? = .gambling,
    data: Data? = nil
  ) throws -> HelplinesStore {
    HelplinesStore(links: links, module: module, data: try data ?? repoFile(), language: "en")
  }

  static let allIDs = ["sos-spielsucht", "dargebotene-hand-143", "pro-juventute-147", "safezone"]

  #if canImport(Darwin)
    @Test("helplines.json ships in the app bundle and is the checked-in file")
    func bundled() throws {
      let data = try #require(HelplineFile.bundledData())
      #expect(data == (try Self.repoFile()))
      #expect(HelplinesStore(links: FakeExternalLinkClient()).variantID == "X1-Helplines-Default")
    }
  #endif

  @Test("Gambling puts SOS Spielsucht first; every line is listed")
  func gamblingOrder() throws {
    let store = try Self.store(module: .gambling)
    #expect(store.variantID == "X1-Helplines-Default")
    #expect(store.helplines.map(\.id) == Self.allIDs)
  }

  @Test(
    "Home and every other module put 143 first and still list SOS Spielsucht (#13)",
    arguments: [ModuleKind?.none, .social, .gaming, .porn, .custom])
  func otherOrder(module: ModuleKind?) throws {
    let store = try Self.store(module: module)
    #expect(store.helplines.first?.id == "dargebotene-hand-143")
    #expect(Set(store.helplines.map(\.id)) == Set(Self.allIDs))
  }

  @Test("The emergency numbers are always there: 144 and 112")
  func emergency() throws {
    let store = try Self.store(module: nil)
    #expect(store.emergency.compactMap(\.phone) == ["144", "112"])
    #expect(store.emergencyCallTitle(store.emergency[0]) == "Call 144 (Ambulance)")
    #expect(store.emergencyCallTitle(store.emergency[1]) == "Call 112 (Emergency number)")
  }

  @Test(
    "Missing, damaged or v1 file: no helpline, only the emergency line and \"Helplines couldn't load.\""
  )
  func unavailable() throws {
    let links = FakeExternalLinkClient()
    let missing = HelplinesStore(links: links, data: nil)
    #expect(missing.state == .unavailable)
    #expect(missing.variantID == "X1-Helplines-Unavailable")
    #expect(missing.helplines.isEmpty)
    #expect(missing.emergency.compactMap(\.phone) == ["144", "112"])
    #expect(missing.unavailableTitle == "Helplines couldn't load.")
    // The emergency footer carries "144 or 112"; the banner does not repeat it.
    #expect(missing.unavailableMessage == "Updating the app usually fixes this.")
    #expect(!missing.unavailableMessage.contains("144"))
    #expect(
      HelplinesStore(links: links, data: Data("{ \"version\": 2,".utf8)).state == .unavailable)
    #expect(HelplinesStore(links: links, data: Data()).state == .unavailable)
    let invalid = try Self.edited { $0["channels"] = [[String: Any]]() }
    #expect(HelplinesStore(links: links, data: invalid).state == .unavailable)
    let v1 = Data(#"{"version":1,"checked":"2026-12-03","helplines":[]}"#.utf8)
    #expect(HelplinesStore(links: links, data: v1).state == .unavailable)
    #expect(links.opened.isEmpty)
  }

  @Test("Copy: purpose, hours · free · anonymous, call title; 143 is not called free")
  func copy() throws {
    let store = try Self.store()
    let sos = try #require(store.helplines.first)
    #expect(store.purpose(sos) == "For gambling problems: talk to someone who knows them.")
    #expect(store.availabilityLine(sos) == "24 h · free · anonymous")
    #expect(store.availabilityAccessibilityLabel(sos) == "24 h, free, anonymous")
    #expect(store.callTitle(sos) == "Call 0800 040 080")
    #expect(store.audienceNote(sos) == nil)
    #expect(store.websiteTitle(sos.websites[0]) == "sos-spielsucht.ch")
    #expect(store.websiteTitle(sos.websites[1]) == "sos-jeu.ch")
    // The visible title comes first (Mac walk W-07: the label was "Open sos-spielsucht.ch, German").
    #expect(
      store.websiteAccessibilityLabel(sos.websites[0])
        == "Website (German), opens sos-spielsucht.ch")
    #expect(store.title(sos) == "SOS Spielsucht · 0800 040 080")
    let hand = try #require(store.helplines.first { $0.id == "dargebotene-hand-143" })
    #expect(store.availabilityLine(hand) == "Day and night · anonymous")
    let youth = try #require(store.helplines.first { $0.id == "pro-juventute-147" })
    #expect(store.audienceNote(youth) == "For young people")
    // The name already ends in the number (Mac walk W-08: "Pro Juventute 147 · 147").
    #expect(store.title(youth) == "Pro Juventute 147")
    #expect(store.buttons(for: youth).first?.accessibilityLabel == "Call Pro Juventute 147")
    #expect(store.noticeTitle == nil && store.noticeMessage == nil)
    // German comes from the catalog itself.
    let german = HelplinesStore(
      links: FakeExternalLinkClient(), module: nil, data: try Self.repoFile(), language: "de")
    #expect(german.availabilityLine(hand).hasPrefix("Tag und Nacht"))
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
    #expect(
      opened == ["tel:0800040080", "https://www.sos-spielsucht.ch/de/", "https://www.sos-jeu.ch/"])
    #expect(store.notice == nil)
  }

  @Test("WhatsApp, mail and emergency open their own links")
  func otherChannels() async throws {
    let links = FakeExternalLinkClient()
    let store = try Self.store(links, module: nil)
    let youth = try #require(store.helplines.first { $0.id == "pro-juventute-147" })
    await store.open(try #require(youth.first(.whatsapp)))
    await store.open(try #require(youth.first(.mail)))
    await store.callEmergency(store.emergency[0])
    #expect(
      links.opened.map(\.absoluteString) == [
        "https://wa.me/41800147000", "mailto:beratung@147.ch", "tel:144",
      ])
  }

  @Test("A device that can't call (iPad, Simulator) shows the number to dial instead")
  func cannotCall() async throws {
    let links = FakeExternalLinkClient(failingSchemes: ["tel"])
    let store = try Self.store(links)
    let line = try #require(store.helplines.first)
    await store.call(line)
    #expect(store.notice == .cannotCall(line))
    #expect(store.variantID == "X1-Helplines-CannotCall")
    #expect(store.noticeTitle == "This device can't place calls.")
    #expect(store.noticeMessage == "Dial 0800 040 080 from a phone. The call is free.")
    // A line that is not free never says "The call is free."
    let hand = try #require(store.helplines.first { $0.id == "dargebotene-hand-143" })
    await store.call(hand)
    #expect(store.noticeMessage == "Dial 143 from a phone.")
    await store.callEmergency(store.emergency[1])
    #expect(store.notice == .cannotCallNumber(store.emergency[1]))
    #expect(store.noticeMessage == "Dial 112 from a phone.")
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
    #expect(store.variantID == "X1-Helplines-CannotOpen")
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
    await store.callEmergency(store.emergency[0])
    #expect(links.opened.count == 3)
    #expect(harness.partner.sentHeartbeats.count == before)
    #expect(harness.partner.sentTamperEvents.isEmpty)
    #expect(harness.partner.sentUnlockRequests.isEmpty)
    #expect(harness.partner.sentWeakeningRequests.isEmpty)
  }
}
