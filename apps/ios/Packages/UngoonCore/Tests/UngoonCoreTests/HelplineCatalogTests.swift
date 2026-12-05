import Foundation
import Testing

@testable import UngoonCore

/// SO-5 / PF-30 / Round 1 Step 3: the bundled helpline catalog v2, its strict validation and the context order.
@Suite("Helpline catalog v2 (SO-5)")
struct HelplineCatalogTests {
  /// `apps/ios/App/Resources/helplines.json`, read from the checkout.
  static func bundled() throws -> Data {
    let tests = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
    let ios = tests.deletingLastPathComponent()  // UngoonCoreTests
      .deletingLastPathComponent()  // Tests
      .deletingLastPathComponent()  // UngoonCore
      .deletingLastPathComponent()  // Packages
      .deletingLastPathComponent()  // ios
    return try Data(contentsOf: ios.appending(path: "App/Resources/helplines.json"))
  }

  static func root() throws -> [String: Any] {
    try #require(JSONSerialization.jsonObject(with: bundled()) as? [String: Any])
  }

  /// The bundled file with one edit to the root.
  static func edited(_ edit: (inout [String: Any]) throws -> Void) throws -> Data {
    var root = try root()
    try edit(&root)
    return try JSONSerialization.data(withJSONObject: root)
  }

  /// The bundled file with one edit to the helpline at `index`.
  static func editedLine(_ index: Int = 0, _ edit: @escaping (inout [String: Any]) -> Void) throws
    -> Data
  {
    try edited { root in
      var lines = try #require(root["helplines"] as? [[String: Any]])
      edit(&lines[index])
      root["helplines"] = lines
    }
  }

  static func error(_ data: Data) -> HelplineFile.Invalid? {
    do {
      _ = try HelplineFile.decode(data)
      return nil
    } catch {
      return error as? HelplineFile.Invalid
    }
  }

  // MARK: Bundled file

  @Test func decodesTheBundledV2() throws {
    let file = try HelplineFile.decode(Self.bundled())
    #expect(file.version == 2)
    #expect(file.checked == "2026-12-05")
    #expect(
      file.helplines.map(\.id) == [
        "sos-spielsucht", "dargebotene-hand-143", "pro-juventute-147", "safezone",
      ])
    let sos = try #require(file.helplines.first)
    #expect(sos.first(.phone)?.phone == "0800040080")
    #expect(sos.first(.phone)?.phoneDisplay == "0800 040 080")
    #expect(sos.first(.phone)?.link?.absoluteString == "tel:0800040080")
    #expect(sos.free && sos.anonymous)
    #expect(sos.channels(.web).compactMap(\.displayHost) == ["sos-spielsucht.ch", "sos-jeu.ch"])
  }

  @Test func dargeboteneHandIsNotLabelledFreeAndHasTheEnglishLine() throws {
    let file = try HelplineFile.decode(Self.bundled())
    let line = try #require(file.helplines.first { $0.id == "dargebotene-hand-143" })
    #expect(!line.free)  // BAKOM: up to CHF 0.20 per call
    #expect(line.anonymous)
    #expect(line.first(.phone)?.link?.absoluteString == "tel:143")
    let english = try #require(line.channels(.phone).last)
    #expect(english.phone == "0800143000")
    #expect(english.languages == ["en"])
    #expect(english.hours?.resolved(language: "en") == "6–11 pm")
    #expect(line.first(.chat)?.displayHost == "143.ch")
    #expect(line.first(.mail)?.link?.scheme == "https")
  }

  @Test func proJuventuteIsForYoungPeopleWithWhatsAppAndMail() throws {
    let file = try HelplineFile.decode(Self.bundled())
    let line = try #require(file.helplines.first { $0.id == "pro-juventute-147" })
    #expect(line.audienceNote?.resolved(language: "en") == "For young people")
    #expect(line.audienceNote?.resolved(language: "de-CH") == "Für junge Menschen")
    #expect(line.first(.whatsapp)?.link?.absoluteString == "https://wa.me/41800147000")
    #expect(line.first(.mail)?.link?.absoluteString == "mailto:beratung@147.ch")
    #expect(line.first(.mail)?.displayHost == nil)
    let safezone = try #require(file.helplines.last)
    #expect(safezone.hours.resolved(language: "en") == "Reply within 3 working days")
    #expect(safezone.channels.map(\.kind) == [.web])
  }

  @Test func emergencyIs144And112() throws {
    let file = try HelplineFile.decode(Self.bundled())
    #expect(file.emergencyChannels.compactMap(\.phone) == ["144", "112"])
    #expect(file.emergencyChannels.first?.label?.resolved(language: "en") == "Ambulance")
    #expect(HelplineFile.fallbackEmergency.channels.compactMap(\.phone) == ["144", "112"])
    #expect(file.emergency == HelplineFile.fallbackEmergency)
  }

  @Test func everyEntryHasAPurposeInEnglishAndGerman() throws {
    let file = try HelplineFile.decode(Self.bundled())
    for line in file.helplines {
      #expect(line.purpose.isComplete, "\(line.id)")
      #expect(!line.purpose.resolved(language: "en").isEmpty)
      #expect(line.purpose.resolved(language: "de") != line.purpose.resolved(language: "en"))
      // House style: Swiss spelling, no "ß".
      #expect(!line.purpose.resolved(language: "de").contains("ß"))
      #expect(line.hours.isComplete)
    }
  }

  @Test func everyModuleListsEveryLine() throws {
    let file = try HelplineFile.decode(Self.bundled())
    for kind in ModuleKind.allCases {
      #expect(Set(file.ordered(for: kind).map(\.id)) == Set(file.helplines.map(\.id)))
    }
    #expect(file.ordered(for: nil).count == file.helplines.count)
  }

  // MARK: Order

  @Test func gamblingPutsSOSSpielsuchtFirst() throws {
    let file = try HelplineFile.decode(Self.bundled())
    #expect(file.ordered(for: .gambling).first?.id == "sos-spielsucht")
    #expect(
      file.ordered(for: .gambling).map(\.id) == [
        "sos-spielsucht", "dargebotene-hand-143", "pro-juventute-147", "safezone",
      ])
  }

  @Test(arguments: [ModuleKind?.none, .social, .gaming, .porn, .custom])
  func everythingElsePuts143First(kind: ModuleKind?) throws {
    let file = try HelplineFile.decode(Self.bundled())
    #expect(
      file.ordered(for: kind).map(\.id) == [
        "dargebotene-hand-143", "sos-spielsucht", "pro-juventute-147", "safezone",
      ])
  }

  @Test func aLineNotListedForAModuleIsLeftOut() throws {
    let data = try Self.editedLine(3) { $0["modules"] = ["gambling"] }
    let file = try HelplineFile.decode(data)
    #expect(!file.ordered(for: .porn).map(\.id).contains("safezone"))
    #expect(file.ordered(for: .gambling).map(\.id).contains("safezone"))
    #expect(file.ordered(for: nil).map(\.id).contains("safezone"))
  }

  // MARK: Strict validation

  @Test func rejectsV1() throws {
    let v1 = """
      {"version":1,"checked":"2026-12-03","helplines":[{"id":"sos-spielsucht","name":"SOS Spielsucht",\
      "phone":"0800040080","phoneDisplay":"0800 040 080","allDay":true,"free":true,"anonymous":true,\
      "websites":[],"gamblingOnly":true}]}
      """
    #expect(throws: HelplineFile.Invalid.unsupportedVersion(1)) {
      try HelplineFile.decode(Data(v1.utf8))
    }
    #expect(Self.error(try Self.edited { $0["version"] = 3 }) == .unsupportedVersion(3))
  }

  @Test func rejectsALineWithoutChannels() throws {
    #expect(
      Self.error(try Self.editedLine { $0["channels"] = [Any]() }) == .noChannel("sos-spielsucht"))
  }

  @Test func rejectsNonHTTPSLinks() throws {
    for bad in [
      "http://www.sos-spielsucht.ch/", "javascript:alert(1)", "tel:0800040080", "https://",
    ] {
      let data = try Self.editedLine { $0["channels"] = [["kind": "web", "url": bad]] }
      #expect(Self.error(data) == .link("sos-spielsucht"), "\(bad)")
    }
    let whatsapp = try Self.editedLine(2) {
      $0["channels"] = [["kind": "whatsapp", "url": "whatsapp://send?phone=41800147000"]]
    }
    #expect(Self.error(whatsapp) == .link("pro-juventute-147"))
    let mailForm = try Self.editedLine(1) {
      $0["channels"] = [["kind": "mail", "url": "http://www.143.ch/"]]
    }
    #expect(Self.error(mailForm) == .link("dargebotene-hand-143"))
  }

  @Test func rejectsUndialableNumbersAndBadMail() throws {
    for (phone, display) in [
      ("0800 040 080", "0800 040 080"), ("0800CALL", "0800CALL"), ("08", "08"),
      ("0800040080", "0800 040 081"), ("1234567890123456", "1234567890123456"),
    ] {
      let data = try Self.editedLine {
        $0["channels"] = [["kind": "phone", "phone": phone, "phoneDisplay": display]]
      }
      #expect(Self.error(data) == .phone("sos-spielsucht"), "\(phone)")
    }
    for address in ["beratung147.ch", "a@b", "a b@147.ch", "a@@147.ch", "a@147.ch?cc=x"] {
      let data = try Self.editedLine(2) { $0["channels"] = [["kind": "mail", "address": address]] }
      #expect(Self.error(data) == .mail("pro-juventute-147"), "\(address)")
    }
  }

  @Test func rejectsDuplicateIDs() throws {
    let data = try Self.editedLine(1) { $0["id"] = "sos-spielsucht" }
    #expect(Self.error(data) == .duplicateID("sos-spielsucht"))
  }

  @Test func rejectsAMissingEmergency() throws {
    #expect(Self.error(try Self.edited { $0["emergency"] = nil }) == .missingEmergency)
    #expect(
      Self.error(try Self.edited { $0["emergency"] = ["channels": [Any]()] }) == .emergency)
    let web: [String: Any] = ["kind": "web", "url": "https://www.ch.ch/"]
    #expect(Self.error(try Self.edited { $0["emergency"] = ["channels": [web]] }) == .emergency)
    let unlabelled: [String: Any] = ["kind": "phone", "phone": "144", "phoneDisplay": "144"]
    #expect(
      Self.error(try Self.edited { $0["emergency"] = ["channels": [unlabelled]] }) == .emergency)
  }

  @Test func rejectsMissingTextsModulesAndLanguages() throws {
    #expect(
      Self.error(try Self.editedLine { $0["purpose"] = ["en": "Gambling"] })
        == .missingText("sos-spielsucht"))
    #expect(
      Self.error(try Self.editedLine { $0["purpose"] = ["en": "Gambling", "de": " "] })
        == .missingText("sos-spielsucht"))
    #expect(Self.error(try Self.editedLine { $0["name"] = "  " }) == .emptyName("sos-spielsucht"))
    #expect(
      Self.error(try Self.editedLine { $0["modules"] = [String]() }) == .noModules("sos-spielsucht")
    )
    #expect(
      Self.error(try Self.editedLine { $0["languages"] = [String]() })
        == .noLanguages("sos-spielsucht"))
    #expect(
      Self.error(try Self.editedLine { $0["languages"] = ["German"] })
        == .noLanguages("sos-spielsucht"))
    #expect(Self.error(try Self.edited { $0["helplines"] = [Any]() }) == .noHelplines)
    #expect(
      Self.error(try Self.edited { $0["checked"] = "5.12.2026" }) == .checkedDate("5.12.2026"))
    #expect(
      Self.error(try Self.edited { $0["checked"] = "2026-02-30" }) == .checkedDate("2026-02-30"))
  }

  @Test func everyContextNeedsExactlyOneFirstLine() throws {
    // Nobody first for gambling.
    #expect(
      Self.error(try Self.editedLine { $0["primaryFor"] = [String]() })
        == .primary(.module(.gambling)))
    // Two first lines for Home.
    #expect(
      Self.error(try Self.editedLine { $0["primaryFor"] = ["gambling", "home"] }) == .primary(.home)
    )
    // First for gambling but not listed there.
    #expect(
      Self.error(try Self.editedLine { $0["modules"] = ["social"] }) == .primary(.module(.gambling))
    )
    // An unknown context is a decoding error, not a silent skip.
    #expect(throws: DecodingError.self) {
      try HelplineFile.decode(try Self.editedLine { $0["primaryFor"] = ["casino"] })
    }
  }

  // MARK: Checked date (release gate, PF-30)

  @Test func checkedDateAgesInWholeDays() throws {
    let file = try HelplineFile.decode(Self.bundled())
    let cal = TS.cal
    #expect(file.daysSinceChecked(now: TS.date(2026, 12, 5, 23), calendar: cal) == 0)
    #expect(file.daysSinceChecked(now: TS.date(2027, 3, 5, 9), calendar: cal) == 90)
    #expect(!file.isStale(now: TS.date(2027, 3, 5, 9), calendar: cal))
    #expect(file.isStale(now: TS.date(2027, 3, 6, 9), calendar: cal))
    var broken = file
    broken.checked = "soon"
    #expect(broken.isStale(now: TS.now, calendar: cal))
  }

  @Test func localizedTextFallsBackToEnglish() {
    let text = LocalizedText(["en": "Ambulance", "de": "Sanität"])
    #expect(text.resolved(language: "de_CH") == "Sanität")
    #expect(text.resolved(language: "fr") == "Ambulance")
    #expect(text.resolved(language: nil) == "Ambulance")
    #expect(text.isComplete)
    #expect(!LocalizedText(["en": "Ambulance"]).isComplete)
  }
}
