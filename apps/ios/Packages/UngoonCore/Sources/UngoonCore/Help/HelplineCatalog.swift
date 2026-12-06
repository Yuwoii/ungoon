import Foundation

// The bundled Swiss helpline catalog (`App/Resources/helplines.json`, v2) shown in X1 · Get help (SO-5, PF-30,
// Improvement Round 1 Step 3). Bundled, never fetched: no backend event, no analytics, opened from the device only
// (D7, PR-1). Decoding is strict: one bad entry rejects the whole file, so the app never dials or opens something
// half-valid (it falls back to the emergency line, `HelplineFile.fallbackEmergency`).

/// A short text in every shipped language (`HelplineFile.requiredLanguages`: EN + DE). The catalog carries its own
/// copy because the entries are data, not String Catalog keys.
public struct LocalizedText: Sendable, Hashable, Codable {
  /// Language code ("en", "de") → text.
  public var values: [String: String]

  public init(_ values: [String: String]) { self.values = values }

  public init(from decoder: any Decoder) throws {
    values = try decoder.singleValueContainer().decode([String: String].self)
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(values)
  }

  /// The text for `language` ("de", "de-CH", "de_CH" all give German); English when that language is missing.
  public func resolved(language: String?) -> String {
    if let language {
      let code = String(language.prefix { $0 != "-" && $0 != "_" }).lowercased()
      if let text = values[code], !Self.isBlank(text) { return text }
    }
    return values["en"] ?? values.values.sorted().first ?? ""
  }

  /// Every required language has a non-blank text.
  public var isComplete: Bool {
    HelplineFile.requiredLanguages.allSatisfy { values[$0].map { !Self.isBlank($0) } ?? false }
  }

  static func isBlank(_ text: String) -> Bool {
    text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
}

/// Where Get help was opened, for ordering the helplines: Home (and every other place without a module) or a module
/// kind. Coded as "home" or the module kind's raw value ("gambling").
public enum HelplineContext: Sendable, Hashable, Codable, CaseIterable {
  case home
  case module(ModuleKind)

  public static var allCases: [HelplineContext] { [.home] + ModuleKind.allCases.map(Self.module) }

  public init(_ kind: ModuleKind?) { self = kind.map(Self.module) ?? .home }

  public var rawValue: String {
    switch self {
    case .home: "home"
    case .module(let kind): kind.rawValue
    }
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    let raw = try container.decode(String.self)
    if raw == "home" {
      self = .home
    } else if let kind = ModuleKind(rawValue: raw) {
      self = .module(kind)
    } else {
      throw DecodingError.dataCorruptedError(
        in: container, debugDescription: "Unknown helpline context \(raw)")
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}

/// One way to reach a helpline: a number to call, a chat, WhatsApp, mail or a website.
public struct HelplineChannel: Sendable, Hashable, Codable, Identifiable {
  public enum Kind: String, Sendable, Hashable, Codable, CaseIterable {
    case phone, chat, whatsapp, mail, web
  }

  public var kind: Kind
  /// `.phone`: digits only ("0800040080"), what is dialled.
  public var phone: String?
  /// `.phone`: grouped for reading ("0800 040 080"); without spaces it must equal `phone`.
  public var phoneDisplay: String?
  /// `.chat`, `.whatsapp`, `.web` (and `.mail` when the operator uses a web form): an `https` link.
  public var url: URL?
  /// `.mail` with a plain address ("beratung@147.ch"), opened as `mailto:`.
  public var address: String?
  /// What the channel is, when the kind alone does not say it ("English line", "Ambulance").
  public var label: LocalizedText?
  /// When this channel differs from the helpline's hours ("6–11 pm").
  public var hours: LocalizedText?
  /// Languages of this channel when they differ from the helpline's (["en"] for the English line).
  public var languages: [String]?

  public init(
    kind: Kind, phone: String? = nil, phoneDisplay: String? = nil, url: URL? = nil,
    address: String? = nil, label: LocalizedText? = nil, hours: LocalizedText? = nil,
    languages: [String]? = nil
  ) {
    self.kind = kind
    self.phone = phone
    self.phoneDisplay = phoneDisplay
    self.url = url
    self.address = address
    self.label = label
    self.hours = hours
    self.languages = languages
  }

  public var id: String { "\(kind.rawValue):\(phone ?? address ?? url?.absoluteString ?? "")" }

  /// What the system opens: `tel:0800040080`, `mailto:beratung@147.ch` or the https link.
  public var link: URL? {
    switch kind {
    case .phone:
      phone.flatMap { HelplineFile.isDialable($0) ? URL(string: "tel:\($0)") : nil }
    case .mail:
      address.map { URL(string: "mailto:\($0)") } ?? url
    case .chat, .whatsapp, .web:
      url
    }
  }

  /// The site a link really leads to, without "www." ("143.ch", "wa.me"); nil for calls and mail addresses.
  public var displayHost: String? {
    guard let host = url?.host(), address == nil else { return nil }
    return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
  }
}

/// One helpline (SO-5). Every module lists every line (Step 3 decision 2); `primaryFor` decides which one is first.
public struct Helpline: Sendable, Hashable, Codable, Identifiable {
  public var id: String
  /// Proper name, the same in every language ("Die Dargebotene Hand").
  public var name: String
  /// One sentence saying what the line is for (Step 3 risk: general support lines must not look like crisis care
  /// by Ungoon).
  public var purpose: LocalizedText
  /// Who it is for, when not everyone ("For young people"; never an age, PF-30).
  public var audienceNote: LocalizedText?
  /// The module kinds that list this line.
  public var modules: [ModuleKind]
  /// The contexts where this line comes first (gambling → SOS Spielsucht; Home and other modules → 143).
  public var primaryFor: [HelplineContext]
  public var channels: [HelplineChannel]
  public var hours: LocalizedText
  /// Free of charge. Only where the operator (and BAKOM) says so: 143 may cost up to CHF 0.20 per call (CHF 0.70
  /// from a call box), so it is not free.
  public var free: Bool
  public var anonymous: Bool
  /// Language codes the line answers in ("de", "fr", "it", "en").
  public var languages: [String]

  public init(
    id: String, name: String, purpose: LocalizedText, audienceNote: LocalizedText? = nil,
    modules: [ModuleKind], primaryFor: [HelplineContext], channels: [HelplineChannel],
    hours: LocalizedText, free: Bool, anonymous: Bool, languages: [String]
  ) {
    self.id = id
    self.name = name
    self.purpose = purpose
    self.audienceNote = audienceNote
    self.modules = modules
    self.primaryFor = primaryFor
    self.channels = channels
    self.hours = hours
    self.free = free
    self.anonymous = anonymous
    self.languages = languages
  }

  /// The first channel of a kind (the main number for `.phone`).
  public func first(_ kind: HelplineChannel.Kind) -> HelplineChannel? {
    channels.first { $0.kind == kind }
  }

  public func channels(_ kind: HelplineChannel.Kind) -> [HelplineChannel] {
    channels.filter { $0.kind == kind }
  }

  /// Listed when Get help comes from `context` (Home lists every line).
  public func isListed(in context: HelplineContext) -> Bool {
    switch context {
    case .home: true
    case .module(let kind): modules.contains(kind)
    }
  }
}

/// The emergency footer ("In danger right now? Call 144 or 112"), kept apart from the helplines so it shows even
/// when they cannot.
public struct HelplineEmergency: Sendable, Hashable, Codable {
  /// Phone channels only, each with a label ("Ambulance").
  public var channels: [HelplineChannel]

  public init(channels: [HelplineChannel]) { self.channels = channels }
}

/// The bundled file, version 2.
public struct HelplineFile: Sendable, Hashable, Codable {
  public enum Invalid: Error, Equatable {
    case unsupportedVersion(Int)
    /// `checked` is not an ISO day ("2026-12-05").
    case checkedDate(String)
    case noHelplines
    case duplicateID(String)
    case emptyName(String)
    /// purpose, hours, audience note or a channel label lacks EN or DE.
    case missingText(String)
    case noModules(String)
    case noLanguages(String)
    case noChannel(String)
    case phone(String)
    /// A chat, WhatsApp, mail or web link that is not `https` (or has no host).
    case link(String)
    case mail(String)
    /// A context with no first line, more than one, or a first line that the context does not list.
    case primary(HelplineContext)
    case missingEmergency
    case emergency
  }

  public static let supportedVersion = 2
  public static let resourceName = "helplines"
  /// EN + DE (Round 1 Step 1 decision: friends beta in both).
  public static let requiredLanguages = ["en", "de"]
  /// Release gate (PF-30): the data must have been re-checked within this many days.
  public static let maxAgeDays = 90

  public var version: Int
  /// ISO day the entries were last checked against the operators' sites (PF-30).
  public var checked: String
  public var helplines: [Helpline]
  /// Optional only so that a file without it is rejected as `.missingEmergency`, not as a generic decoding error.
  public var emergency: HelplineEmergency?

  public init(version: Int, checked: String, helplines: [Helpline], emergency: HelplineEmergency?) {
    self.version = version
    self.checked = checked
    self.helplines = helplines
    self.emergency = emergency
  }

  private struct VersionProbe: Decodable { var version: Int }

  /// Decodes and validates. A file of another version (v1 included) is rejected as `.unsupportedVersion`.
  public static func decode(_ data: Data) throws -> HelplineFile {
    let probe = try JSONDecoder().decode(VersionProbe.self, from: data)
    guard probe.version == supportedVersion else { throw Invalid.unsupportedVersion(probe.version) }
    let file = try JSONDecoder().decode(HelplineFile.self, from: data)
    try file.validate()
    return file
  }

  /// The helplines for Get help opened from a module of `kind` (nil = Home, Settings or anywhere without a module):
  /// the context's first line, then the others in file order. Gambling puts SOS Spielsucht first, everything else
  /// 143 (Step 3 decision 2).
  public func ordered(for kind: ModuleKind?) -> [Helpline] {
    let context = HelplineContext(kind)
    let listed = helplines.filter { $0.isListed(in: context) }
    return listed.filter { $0.primaryFor.contains(context) }
      + listed.filter { !$0.primaryFor.contains(context) }
  }

  /// The emergency numbers; the built-in ones if the file has none (it is then also invalid).
  public var emergencyChannels: [HelplineChannel] {
    emergency?.channels ?? Self.fallbackEmergency.channels
  }

  /// Shown when the file is missing or invalid: the app then shows no helpline, only this (fails closed).
  /// 144 ambulance, 112 European emergency number (verified: ch.ch "Emergencies and danger", PF-30).
  public static let fallbackEmergency = HelplineEmergency(channels: [
    HelplineChannel(
      kind: .phone, phone: "144", phoneDisplay: "144",
      label: LocalizedText(["en": "Ambulance", "de": "Sanität"])),
    HelplineChannel(
      kind: .phone, phone: "112", phoneDisplay: "112",
      label: LocalizedText(["en": "Emergency number", "de": "Notruf"])),
  ])

  // MARK: Checked date

  /// The `checked` day at midnight in `calendar`; nil when it is not a real ISO day.
  public func checkedDay(in calendar: Calendar) -> Date? {
    Self.day(checked, in: calendar)
  }

  /// Whole days from `checked` to `now` (negative if `checked` is in the future).
  public func daysSinceChecked(now: Date, calendar: Calendar) -> Int? {
    guard let day = checkedDay(in: calendar) else { return nil }
    return calendar.dateComponents([.day], from: day, to: calendar.startOfDay(for: now)).day
  }

  /// Older than `maxAgeDays` (or unreadable): a release must not ship it (PF-30).
  public func isStale(now: Date, calendar: Calendar, maxAgeDays: Int = maxAgeDays) -> Bool {
    guard let days = daysSinceChecked(now: now, calendar: calendar) else { return true }
    return days > maxAgeDays
  }

  static func day(_ iso: String, in calendar: Calendar) -> Date? {
    let parts = iso.split(separator: "-", omittingEmptySubsequences: false)
    guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
      parts.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
      let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
    else { return nil }
    let components = DateComponents(year: year, month: month, day: day)
    guard let date = calendar.date(from: components) else { return nil }
    // Rejects 2026-02-30 (the calendar would roll it over to March).
    let back = calendar.dateComponents([.year, .month, .day], from: date)
    guard back.year == year, back.month == month, back.day == day else { return nil }
    return date
  }

  // MARK: Validation

  public func validate() throws {
    guard version == Self.supportedVersion else { throw Invalid.unsupportedVersion(version) }
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    guard Self.day(checked, in: utc) != nil else { throw Invalid.checkedDate(checked) }
    guard !helplines.isEmpty else { throw Invalid.noHelplines }
    var seen = Set<String>()
    for line in helplines {
      guard seen.insert(line.id).inserted else { throw Invalid.duplicateID(line.id) }
      try Self.validate(line)
    }
    for context in HelplineContext.allCases {
      let first = helplines.filter { $0.primaryFor.contains(context) }
      guard first.count == 1, first[0].isListed(in: context) else { throw Invalid.primary(context) }
    }
    guard let emergency else { throw Invalid.missingEmergency }
    guard !emergency.channels.isEmpty else { throw Invalid.emergency }
    for channel in emergency.channels {
      guard channel.kind == .phone, Self.isValidPhone(channel), channel.label?.isComplete == true
      else { throw Invalid.emergency }
    }
  }

  static func validate(_ line: Helpline) throws {
    guard !LocalizedText.isBlank(line.id), !LocalizedText.isBlank(line.name) else {
      throw Invalid.emptyName(line.id)
    }
    guard line.purpose.isComplete, line.hours.isComplete, line.audienceNote?.isComplete ?? true
    else { throw Invalid.missingText(line.id) }
    guard !line.modules.isEmpty else { throw Invalid.noModules(line.id) }
    guard !line.languages.isEmpty, line.languages.allSatisfy(isLanguageCode) else {
      throw Invalid.noLanguages(line.id)
    }
    guard !line.channels.isEmpty else { throw Invalid.noChannel(line.id) }
    for channel in line.channels {
      guard channel.label?.isComplete ?? true, channel.hours?.isComplete ?? true else {
        throw Invalid.missingText(line.id)
      }
      if let languages = channel.languages,
        languages.isEmpty || !languages.allSatisfy(isLanguageCode)
      {
        throw Invalid.noLanguages(line.id)
      }
      switch channel.kind {
      case .phone:
        guard isValidPhone(channel), channel.url == nil, channel.address == nil else {
          throw Invalid.phone(line.id)
        }
      case .mail:
        if let address = channel.address {
          guard isMailAddress(address), channel.url == nil else { throw Invalid.mail(line.id) }
        } else {
          guard isHTTPS(channel.url) else { throw Invalid.link(line.id) }
        }
      case .chat, .whatsapp, .web:
        guard isHTTPS(channel.url), channel.phone == nil, channel.address == nil else {
          throw Invalid.link(line.id)
        }
      }
    }
  }

  /// A dialable number whose display form is the same digits.
  static func isValidPhone(_ channel: HelplineChannel) -> Bool {
    guard let phone = channel.phone, let display = channel.phoneDisplay, isDialable(phone) else {
      return false
    }
    return display.filter { $0 != " " } == phone && channel.link != nil
  }

  /// 3 to 15 ASCII digits, nothing else.
  public static func isDialable(_ phone: String) -> Bool {
    (3...15).contains(phone.count) && phone.allSatisfy { $0.isASCII && $0.isNumber }
  }

  /// `https` with a host, nothing else (no `http`, `tel`, `javascript`, …).
  public static func isHTTPS(_ url: URL?) -> Bool {
    guard let url, url.scheme == "https", let host = url.host(), !host.isEmpty else { return false }
    return true
  }

  /// One "@", a dotted domain, ASCII letters, digits and `.-_+` only.
  static func isMailAddress(_ address: String) -> Bool {
    let parts = address.split(separator: "@", omittingEmptySubsequences: false)
    guard parts.count == 2, !parts[0].isEmpty, parts[1].contains("."),
      !parts[1].hasPrefix("."), !parts[1].hasSuffix(".")
    else { return false }
    let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_+")
    return parts.allSatisfy { $0.allSatisfy(allowed.contains) }
  }

  static func isLanguageCode(_ code: String) -> Bool {
    (2...3).contains(code.count) && code.allSatisfy { $0.isASCII && $0.isLowercase }
  }
}
