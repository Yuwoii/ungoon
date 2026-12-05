import Foundation
import Observation

/// One helpline from the bundled `helplines.json` (SO-5, PF-30). Re-check the number and links before each release.
nonisolated struct Helpline: Identifiable, Hashable, Sendable, Decodable {
  nonisolated struct Website: Identifiable, Hashable, Sendable, Decodable {
    /// What the button shows ("sos-spielsucht.ch").
    var host: String
    var url: URL
    /// Language code of the site ("de", "fr").
    var language: String
    /// The language in its own words ("Deutsch", "Français").
    var languageName: String

    var id: URL { url }
  }

  var id: String
  var name: String
  /// Digits only ("0800040080"): what is dialled.
  var phone: String
  /// Grouped for reading ("0800 040 080").
  var phoneDisplay: String
  var allDay: Bool
  var free: Bool
  var anonymous: Bool
  var websites: [Website]
  /// Shown only when the help comes from a Gambling block or the Gambling SOS context (SOS Spielsucht). Missing =
  /// shown for every module (Die Dargebotene Hand 143: anyone, about anything).
  var gamblingOnly: Bool?

  var isGamblingOnly: Bool { gamblingOnly ?? false }

  /// `tel:0800040080`.
  var callURL: URL? { URL(string: "tel:\(phone)") }
}

/// The bundled file. Decoding is strict: one bad entry rejects the whole file, so the app never dials or opens
/// something half-valid.
nonisolated struct HelplineFile: Sendable, Decodable {
  enum Invalid: Error, Equatable {
    case unsupportedVersion(Int)
    case noHelplines
    case duplicateID(String)
    case emptyName(String)
    case phone(String)
    case website(String)
  }

  static let supportedVersion = 1
  static let resourceName = "helplines"

  var version: Int
  /// ISO day the data was last checked against the sources (PF-30).
  var checked: String
  var helplines: [Helpline]

  static func decode(_ data: Data) throws -> HelplineFile {
    let file = try JSONDecoder().decode(HelplineFile.self, from: data)
    try file.validate()
    return file
  }

  /// The file shipped in the app bundle; nil when it is missing.
  static func bundledData(in bundle: Bundle = .main) -> Data? {
    guard let url = bundle.url(forResource: resourceName, withExtension: "json") else { return nil }
    return try? Data(contentsOf: url)
  }

  func validate() throws {
    guard version == Self.supportedVersion else { throw Invalid.unsupportedVersion(version) }
    guard !helplines.isEmpty else { throw Invalid.noHelplines }
    var seen = Set<String>()
    for line in helplines {
      guard seen.insert(line.id).inserted else { throw Invalid.duplicateID(line.id) }
      guard !line.name.trimmingCharacters(in: .whitespaces).isEmpty else {
        throw Invalid.emptyName(line.id)
      }
      guard Self.isDialable(line.phone), line.callURL != nil,
        line.phoneDisplay.filter({ $0 != " " }) == line.phone
      else { throw Invalid.phone(line.id) }
      for site in line.websites {
        guard Self.isValid(site) else { throw Invalid.website(site.host) }
      }
    }
  }

  /// 3 to 15 ASCII digits, nothing else.
  static func isDialable(_ phone: String) -> Bool {
    (3...15).contains(phone.count) && phone.allSatisfy { $0.isASCII && $0.isNumber }
  }

  /// `https` only, and the name on the button is the site the link really leads to.
  static func isValid(_ site: Helpline.Website) -> Bool {
    guard site.url.scheme == "https", let host = site.url.host(), !site.host.isEmpty,
      !site.language.isEmpty, !site.languageName.isEmpty
    else { return false }
    return host == site.host || host.hasSuffix("." + site.host)
  }
}

/// X6 helplines (SO-5): the gambling line in the Gambling context, 143 for everyone. Bundled data, opened from this device only: no backend event, no analytics,
/// nothing logged (PF-30, PR-1, brief D7).
@Observable
final class HelplinesStore {
  enum State: Equatable {
    case loaded([Helpline])
    /// The bundled file is missing or damaged. No number is shown rather than a wrong one.
    case unavailable
  }

  enum Notice: Equatable {
    /// This device cannot place calls (iPad, iPod, the Simulator): show the number to dial elsewhere.
    case cannotCall(Helpline)
    case cannotOpen(Helpline.Website)
  }

  let state: State
  /// Gambling context: the gambling lines (SOS Spielsucht) and the Spielsperre note are shown. Elsewhere only the
  /// lines for everyone (143), so someone blocked from Porn, Social or Gaming is never offered only a gambling line.
  let isGambling: Bool
  private(set) var notice: Notice?
  private let links: any ExternalLinkClient

  init(
    links: any ExternalLinkClient, fromGambling: Bool = true,
    data: Data? = HelplineFile.bundledData(), notice: Notice? = nil
  ) {
    self.links = links
    self.notice = notice
    self.isGambling = fromGambling
    if let data, let file = try? HelplineFile.decode(data) {
      let lines = file.helplines.filter { fromGambling || !$0.isGamblingOnly }
      state = lines.isEmpty ? .unavailable : .loaded(lines)
    } else {
      state = .unavailable
    }
  }

  var variantID: String {
    switch (state, notice) {
    case (.unavailable, _): "X6-Unavailable"
    case (.loaded, .cannotCall): "X6-CannotCall"
    case (.loaded, .cannotOpen): "X6-CannotOpen"
    case (.loaded, nil): "X6-Default"
    }
  }

  var helplines: [Helpline] {
    if case .loaded(let lines) = state { return lines }
    return []
  }

  // MARK: Copy

  /// "24 h · free · anonymous".
  func availabilityLine(_ line: Helpline) -> String {
    var parts: [String] = []
    if line.allDay { parts.append(String(localized: "24 h")) }
    if line.free { parts.append(String(localized: "free")) }
    if line.anonymous { parts.append(String(localized: "anonymous")) }
    return parts.joined(separator: " · ")
  }

  /// VoiceOver: "24 hours a day, free, anonymous".
  func availabilityAccessibilityLabel(_ line: Helpline) -> String {
    var parts: [String] = []
    if line.allDay { parts.append(String(localized: "24 hours a day")) }
    if line.free { parts.append(String(localized: "free")) }
    if line.anonymous { parts.append(String(localized: "anonymous")) }
    return parts.joined(separator: ", ")
  }

  /// "Call 0800 040 080".
  func callTitle(_ line: Helpline) -> String { String(localized: "Call \(line.phoneDisplay)") }

  /// "sos-spielsucht.ch (Deutsch)": the language in its own words, so it is found whatever the app language.
  func websiteTitle(_ site: Helpline.Website) -> String { "\(site.host) (\(site.languageName))" }

  /// VoiceOver: "Open sos-spielsucht.ch, German" (the language named in the user's language).
  func websiteAccessibilityLabel(_ site: Helpline.Website, locale: Locale = .current) -> String {
    let language = locale.localizedString(forLanguageCode: site.language) ?? site.languageName
    return String(localized: "Open \(site.host), \(language)")
  }

  var noticeTitle: String? {
    switch notice {
    case .cannotCall: String(localized: "This device can't place calls.")
    case .cannotOpen: String(localized: "The website didn't open.")
    case nil: nil
    }
  }

  var noticeMessage: String? {
    switch notice {
    case .cannotCall(let line):
      line.free
        ? String(localized: "Dial \(line.phoneDisplay) from a phone. The call is free.")
        : String(localized: "Dial \(line.phoneDisplay) from a phone.")
    case .cannotOpen(let site):
      String(localized: "Type \(site.host) into your browser.")
    case nil: nil
    }
  }

  // MARK: Intents

  func call(_ line: Helpline) async {
    notice = nil
    guard let link = line.callURL, await links.open(link) else {
      notice = .cannotCall(line)
      return
    }
  }

  func open(_ site: Helpline.Website) async {
    notice = nil
    if await !links.open(site.url) { notice = .cannotOpen(site) }
  }
}
