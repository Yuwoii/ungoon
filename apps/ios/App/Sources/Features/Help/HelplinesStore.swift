import Foundation
import Observation
import UngoonCore

// The catalog model (`HelplineFile` v2, `Helpline`, `HelplineChannel`) lives in UngoonCore
// (`Help/HelplineCatalog.swift`, Round 1 Step 3); this file only loads it and drives the helpline rows.

extension HelplineFile {
  /// The file shipped in the app bundle; nil when it is missing.
  static func bundledData(in bundle: Bundle = .main) -> Data? {
    guard let url = bundle.url(forResource: resourceName, withExtension: "json") else { return nil }
    return try? Data(contentsOf: url)
  }

  /// The bundled file, read and validated **once** per launch. GetHelpView is rebuilt whenever its parent's body
  /// re-evaluates; without this cache every rebuild would read and strictly decode the JSON again on the main actor.
  /// nil when the file is missing or invalid (the store then fails closed).
  static let bundled: HelplineFile? = bundledData().flatMap { try? HelplineFile.decode($0) }
}

extension Helpline {
  /// The main number ("0800 040 080").
  var phoneDisplay: String { first(.phone)?.phoneDisplay ?? "" }
  /// `tel:0800040080`.
  var callURL: URL? { first(.phone)?.link }
  /// The website channels.
  var websites: [HelplineChannel] { channels(.web) }
}

/// One button in a `HelplineRow` (X1 block 3): Call, Chat, WhatsApp, Write or a website. Opening it uses only the
/// device (`tel:`, `mailto:` or an https link through `ExternalLinkClient`); nothing is sent or logged (PF-30, D7).
nonisolated struct HelplineButton: Identifiable, Hashable, Sendable {
  let channel: HelplineChannel
  /// "Call", "Chat", "WhatsApp", "Write", "Website (German)".
  let title: String
  /// What VoiceOver reads ("Call SOS Spielsucht, 0800 040 080"; the view spells the number digit by digit).
  let accessibilityLabel: String
  var id: String { channel.id }
}

/// The helplines in X1 · Get help, block 3 "Reach someone" (SO-5; X6 retired in Round 1 Step 3): every listed line for every module, ordered by where help was opened
/// (`HelplineFile.ordered(for:)`: Gambling → SOS Spielsucht first, everything else → 143 first), plus the emergency
/// line. Bundled data, opened from this device only: no backend event, no analytics, nothing logged (PF-30, PR-1,
/// brief D7).
@Observable
final class HelplinesStore {
  enum State: Equatable {
    case loaded(HelplineFile)
    /// The bundled file is missing or damaged: no helpline is shown rather than a wrong one, only the emergency
    /// line and "Helplines couldn't load." (fails closed).
    case unavailable
  }

  enum Notice: Equatable {
    /// This device cannot place calls (iPad, iPod, the Simulator): show the number to dial elsewhere.
    case cannotCall(Helpline)
    /// Same for another number: an emergency number, or a helpline's second line (143's English line).
    case cannotCallNumber(HelplineChannel)
    case cannotOpen(HelplineChannel)
  }

  let state: State
  /// The module kind Get help was opened for; nil = Home, Settings or a block without a module.
  let module: ModuleKind?
  /// Language for the catalog's own texts (purpose, hours, labels): "en" or "de".
  let language: String?
  private(set) var notice: Notice?
  private let links: any ExternalLinkClient

  /// From raw JSON (tests, previews): decoded and validated here.
  convenience init(
    links: any ExternalLinkClient, module: ModuleKind? = nil,
    data: Data? = HelplineFile.bundledData(), notice: Notice? = nil,
    language: String? = Locale.current.language.languageCode?.identifier
  ) {
    self.init(
      links: links, module: module, file: data.flatMap { try? HelplineFile.decode($0) },
      notice: notice, language: language)
  }

  /// From an already decoded file (`HelplineFile.bundled`); nil = unavailable (fails closed).
  init(
    links: any ExternalLinkClient, module: ModuleKind? = nil, file: HelplineFile?,
    notice: Notice? = nil,
    language: String? = Locale.current.language.languageCode?.identifier
  ) {
    self.links = links
    self.notice = notice
    self.module = module
    self.language = language
    if let file, !file.ordered(for: module).isEmpty {
      state = .loaded(file)
    } else {
      state = .unavailable
    }
  }

  /// Block 3's state (X6 is retired: its content is X1's "Reach someone" block).
  var variantID: String {
    switch (state, notice) {
    case (.unavailable, _): "X1-Helplines-Unavailable"
    case (.loaded, .cannotCall), (.loaded, .cannotCallNumber): "X1-Helplines-CannotCall"
    case (.loaded, .cannotOpen): "X1-Helplines-CannotOpen"
    case (.loaded, nil): "X1-Helplines-Default"
    }
  }

  /// In context order; empty when the file couldn't load.
  var helplines: [Helpline] {
    if case .loaded(let file) = state { return file.ordered(for: module) }
    return []
  }

  /// Always shown, also when the helplines couldn't load (144, 112).
  var emergency: [HelplineChannel] {
    if case .loaded(let file) = state { return file.emergencyChannels }
    return HelplineFile.fallbackEmergency.channels
  }

  // MARK: Copy

  /// "For gambling problems: talk to someone who knows them."
  func purpose(_ line: Helpline) -> String { line.purpose.resolved(language: language) }

  /// "For young people"; nil for lines meant for everyone.
  func audienceNote(_ line: Helpline) -> String? { line.audienceNote?.resolved(language: language) }

  /// "24 h · free · anonymous".
  func availabilityLine(_ line: Helpline) -> String {
    availabilityParts(line).joined(separator: " · ")
  }

  /// VoiceOver: "24 h, free, anonymous".
  func availabilityAccessibilityLabel(_ line: Helpline) -> String {
    availabilityParts(line).joined(separator: ", ")
  }

  private func availabilityParts(_ line: Helpline) -> [String] {
    var parts = [line.hours.resolved(language: language)]
    if line.free { parts.append(String(localized: "free")) }
    if line.anonymous { parts.append(String(localized: "anonymous")) }
    return parts
  }

  /// "Call 0800 040 080".
  func callTitle(_ line: Helpline) -> String { String(localized: "Call \(line.phoneDisplay)") }

  /// "Call 144 (Ambulance)".
  func emergencyCallTitle(_ channel: HelplineChannel) -> String {
    let number = channel.phoneDisplay ?? ""
    guard let label = channel.label?.resolved(language: language) else {
      return String(localized: "Call \(number)")
    }
    return String(localized: "Call \(number) (\(label))")
  }

  /// "sos-spielsucht.ch": the site the link really leads to.
  func websiteTitle(_ site: HelplineChannel) -> String { site.displayHost ?? "" }

  /// VoiceOver for a website button: its visible title first, then where it leads: "Website (German), opens
  /// sos-spielsucht.ch" (WCAG 2.5.3: the label contains the visible text, so Voice Control finds it).
  func websiteAccessibilityLabel(_ site: HelplineChannel) -> String {
    let title = site.label?.resolved(language: language) ?? String(localized: "Website")
    return String(localized: "\(title), opens \(site.displayHost ?? "")")
  }

  /// A line's heading shows its main number after the name, unless there is none or the name already ends in it
  /// ("Pro Juventute 147" was "Pro Juventute 147 · 147").
  func showsNumberInTitle(_ line: Helpline) -> Bool {
    !line.phoneDisplay.isEmpty && !line.name.hasSuffix(" \(line.phoneDisplay)")
  }

  /// "SOS Spielsucht · 0800 040 080", "Pro Juventute 147", "SafeZone.ch".
  func title(_ line: Helpline) -> String {
    showsNumberInTitle(line) ? "\(line.name) · \(line.phoneDisplay)" : line.name
  }

  /// X1-Helplines-Unavailable (fails closed: the emergency footer stays).
  var unavailableTitle: String { String(localized: "Helplines couldn't load.") }
  var unavailableMessage: String {
    // The emergency footer right below already says "In danger right now? Call 144 or 112." (not twice).
    String(localized: "Updating the app usually fixes this.")
  }

  var noticeTitle: String? {
    switch notice {
    case .cannotCall, .cannotCallNumber: String(localized: "This device can't place calls.")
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
    case .cannotCallNumber(let channel):
      String(localized: "Dial \(channel.phoneDisplay ?? "") from a phone.")
    case .cannotOpen(let site):
      String(localized: "Type \(site.displayHost ?? "") into your browser.")
    case nil: nil
    }
  }

  // MARK: HelplineRow

  /// The row's buttons, in this order: Call (the main number), other numbers (143's English line), Chat, WhatsApp,
  /// Write (mail). Websites only for a line without chat, WhatsApp or mail (SOS Spielsucht: one per language);
  /// a line reached only through its website (SafeZone.ch) gets "Write".
  func buttons(for line: Helpline) -> [HelplineButton] {
    let hasWriting =
      !line.channels(.chat).isEmpty || !line.channels(.whatsapp).isEmpty
      || !line.channels(.mail).isEmpty
    let mainPhone = line.first(.phone)
    var result: [HelplineButton] = []
    for channel in line.channels(.phone) {
      result.append(phoneButton(channel, of: line, isMain: channel == mainPhone))
    }
    for channel in line.channels(.chat) {
      result.append(
        HelplineButton(
          channel: channel, title: String(localized: "Chat"),
          accessibilityLabel: String(localized: "Chat with \(line.name)")))
    }
    for channel in line.channels(.whatsapp) {
      let hours = channel.hours?.resolved(language: language)
      result.append(
        HelplineButton(
          channel: channel, title: String(localized: "WhatsApp"),
          accessibilityLabel: hours.map { String(localized: "\(line.name) on WhatsApp, \($0)") }
            ?? String(localized: "\(line.name) on WhatsApp")))
    }
    for channel in line.channels(.mail) {
      result.append(
        HelplineButton(
          channel: channel, title: String(localized: "Write"),
          accessibilityLabel: String(localized: "Write to \(line.name)")))
    }
    if !hasWriting {
      for channel in line.channels(.web) {
        result.append(webButton(channel, of: line, writes: mainPhone == nil))
      }
    }
    return result
  }

  private func phoneButton(_ channel: HelplineChannel, of line: Helpline, isMain: Bool)
    -> HelplineButton
  {
    let number = channel.phoneDisplay ?? ""
    guard !isMain, let label = channel.label?.resolved(language: language) else {
      return HelplineButton(
        channel: channel, title: String(localized: "Call"),
        accessibilityLabel: showsNumberInTitle(line)
          ? String(localized: "Call \(line.name), \(number)")
          : String(localized: "Call \(line.name)"))
    }
    let title =
      channel.hours.map { String(localized: "Call \(label) (\($0.resolved(language: language)))") }
      ?? String(localized: "Call \(label)")
    return HelplineButton(
      channel: channel, title: title,
      accessibilityLabel: String(localized: "\(title), \(number)"))
  }

  private func webButton(_ channel: HelplineChannel, of line: Helpline, writes: Bool)
    -> HelplineButton
  {
    let host = channel.displayHost ?? ""
    if writes {
      return HelplineButton(
        channel: channel, title: String(localized: "Write"),
        accessibilityLabel: String(localized: "Write to \(line.name), opens \(host)"))
    }
    return HelplineButton(
      channel: channel,
      title: channel.label?.resolved(language: language) ?? String(localized: "Website"),
      accessibilityLabel: websiteAccessibilityLabel(channel))
  }

  /// Whether the current notice is about this line (shown under its row); otherwise it belongs to the emergency
  /// footer.
  func noticeBelongs(to line: Helpline) -> Bool {
    switch notice {
    case .cannotCall(let other): other.id == line.id
    case .cannotCallNumber(let channel), .cannotOpen(let channel): line.channels.contains(channel)
    case nil: false
    }
  }

  /// The notice is about an emergency number (shown in the footer).
  var isEmergencyNotice: Bool {
    guard notice != nil else { return false }
    return !helplines.contains { noticeBelongs(to: $0) }
  }

  // MARK: Intents

  /// A HelplineRow button: the main number dials like `call(_:)`, other numbers like the emergency ones, everything
  /// else opens its link.
  func tap(_ button: HelplineButton, of line: Helpline) async {
    if button.channel.kind == .phone {
      if button.channel == line.first(.phone) {
        await call(line)
      } else {
        await callNumber(button.channel)
      }
    } else {
      await open(button.channel)
    }
  }

  func call(_ line: Helpline) async {
    notice = nil
    guard let link = line.callURL, await links.open(link) else {
      notice = .cannotCall(line)
      return
    }
  }

  /// An emergency number (144, 112) or a helpline's second number.
  func callNumber(_ channel: HelplineChannel) async {
    notice = nil
    guard channel.kind == .phone, let link = channel.link, await links.open(link) else {
      notice = .cannotCallNumber(channel)
      return
    }
  }

  func callEmergency(_ channel: HelplineChannel) async { await callNumber(channel) }

  /// A website, chat, WhatsApp or mail link.
  func open(_ channel: HelplineChannel) async {
    notice = nil
    guard let link = channel.link, await links.open(link) else {
      notice = .cannotOpen(channel)
      return
    }
  }
}
