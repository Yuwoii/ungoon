import Foundation
import Observation
import UngoonCore

// P10 · Show module kinds (PA-8): the consent screens and the T7 switch. The rules are in UngoonCore
// (`PartnerKindConsent`) and `AppModel+PartnerConsent`; these stores hold the words and what a tap does.

/// P10-Ask.
@Observable
final class ModuleKindsAskStore {
  enum Context: Equatable {
    /// "Invite partner", before P3: no name is known yet.
    case invite
    /// "Ask {name} to be my partner too", before the request goes out.
    case askBack(name: String)
    /// Once after the update, for people who were paired before.
    case afterUpdate
    /// The T7 switch turned on.
    case settings
  }

  /// One module the partner would see, as they would see it (never a Custom label), or a kind without a module on
  /// this phone that earlier requests and alerts still name.
  enum Row: Identifiable, Hashable {
    case module(ModuleSlot, Level)
    case earlier(ModuleKind)

    var id: Self { self }

    var kind: ModuleKind {
      switch self {
      case .module(let slot, _): slot.kind
      case .earlier(let kind): kind
      }
    }

    var name: String {
      switch self {
      case .module(let slot, _): ModuleText.partnerFacingName(slot)
      case .earlier(let kind):
        String(localized: "\(ModuleText.kindName(kind)) (earlier requests and alerts)")
      }
    }

    /// nil: no module, so no level.
    var level: Level? {
      if case .module(_, let level) = self { level } else { nil }
    }
  }

  let app: AppModel
  let context: Context
  /// Everything that would be shown, as listed when the sheet opened: every module, on or off, and (already paired)
  /// the kinds of earlier requests and alerts. The yes covers exactly these.
  let rows: [Row]
  private(set) var isSaving = false
  private(set) var errorText: String?
  /// Set once the sheet may close. Invite and ask-back go on from there.
  private(set) var isAnswered = false

  init(app: AppModel, context: Context) {
    self.app = app
    self.context = context
    let modules = app.moduleList.map { Row.module($0.id, $0.level) }
    // A new partner reads nothing from before the pairing.
    let earlier: Set<ModuleKind> =
      switch context {
      case .invite, .askBack: []
      case .afterUpdate, .settings: app.partnerConsent.earlierKinds(besides: app.moduleKinds)
      }
    rows = modules + ModuleKind.allCases.filter(earlier.contains).map(Row.earlier)
  }

  let variantID = "P10-Ask"

  /// nil while nobody is known (inviting).
  var partnerName: String? {
    switch context {
    case .invite: nil
    case .askBack(let name): name
    case .afterUpdate, .settings: app.partnerName ?? String(localized: "your partner")
    }
  }

  /// The answer must be on the server before the invite or the request goes out.
  var storesFirst: Bool {
    switch context {
    case .invite, .askBack: true
    case .afterUpdate, .settings: false
    }
  }

  // MARK: Words (06 Wireframes P10-Ask)

  var title: String {
    guard let partnerName else { return String(localized: "Show your module kinds to your partner?") }
    return String(localized: "Show your module kinds to \(partnerName)?")
  }

  var updateLine: String? {
    guard context == .afterUpdate, let partnerName else { return nil }
    return String(
      localized:
        "New: \(partnerName) sees your module kinds only if you agree. Right now \(partnerName) sees only an overall state."
    )
  }

  var listLead: String {
    guard let partnerName else { return String(localized: "Your partner would see:") }
    return String(localized: "\(partnerName) would see:")
  }

  var emptyListText: String {
    String(localized: "No modules yet. We'll ask again before the first one is shown.")
  }

  /// "Sam would see: Gambling, Lockdown. Porn, Commit." (one VoiceOver element).
  var spokenList: String {
    let items = rows.map { row in
      row.level.map { "\(row.name), \(ModuleText.levelName($0))." } ?? "\(row.name)."
    }
    return ([listLead] + items).joined(separator: " ")
  }

  var meaning: String {
    String(
      localized:
        "A module's kind can show what you're working on. You can stop this any time in Settings › Privacy."
    )
  }

  var withoutIt: String {
    guard let partnerName else {
      return String(
        localized:
          "Without it, your partner sees only an overall state. Alerts and requests still get through. Our server stores the kinds either way."
      )
    }
    return String(
      localized:
        "Without it, \(partnerName) sees only an overall state. Alerts and requests still get through. Our server stores the kinds either way."
    )
  }

  /// Already paired: the yes also opens what was sent before (rule 3).
  var pastLine: String? {
    switch context {
    case .invite, .askBack: nil
    case .afterUpdate, .settings:
      String(localized: "This also covers requests and alerts since you paired.")
    }
  }

  // MARK: Intents

  func appeared() {
    if !storesFirst { app.partnerConsentAsked() }
  }

  /// "Show module kinds".
  func show() async { await answer(show: Set(rows.map(\.kind))) }

  /// "Don't show kinds".
  func dontShow() async { await answer(show: nil) }

  private func answer(show listed: Set<ModuleKind>?) async {
    guard !isSaving, !isAnswered else { return }
    guard storesFirst else {
      app.answerWhilePaired { if let listed { $0.agree(to: listed) } else { $0.refuse() } }
      isAnswered = true
      return
    }
    isSaving = true
    defer { isSaving = false }
    do throws(PartnerError) {
      try await app.answerBeforePairing(show: listed)
      errorText = nil
      isAnswered = true
    } catch {
      errorText = String(localized: "Couldn't save it. Try again.")
    }
  }
}

/// P10-NewKind: a module of a kind the yes does not cover. It protects already; only showing it waits.
@Observable
final class NewModuleKindStore {
  let app: AppModel
  let kinds: [ModuleKind]
  private(set) var isAnswered = false

  init(app: AppModel, kinds: [ModuleKind]) {
    self.app = app
    self.kinds = kinds
  }

  let variantID = "P10-NewKind"

  private var partnerName: String { app.partnerName ?? String(localized: "your partner") }

  /// "“Gaming” and “Porn”": the three Custom modules are one kind, and their names never show.
  var kindNames: String {
    kinds.map { Fmt.quoted(ModuleText.kindName($0)) }.formatted(.list(type: .and))
  }

  var title: String { String(localized: "Show \(kindNames) to \(partnerName) too?") }

  /// Kinds of deleted modules, which only earlier requests and alerts still name.
  private var isOnlyEarlier: Bool { app.moduleKinds.isDisjoint(with: kinds) }

  var message: String {
    if isOnlyEarlier {
      return String(
        localized:
          "Earlier requests and alerts name this kind. If you agree, \(partnerName) sees it there, never apps or sites."
      )
    }
    return String(
      localized:
        "You added a new kind of module. If you agree, \(partnerName) sees its kind and level, never apps or sites."
    )
  }

  var stopMeaning: String {
    String(localized: "“Stop showing kinds” hides the kinds of all your modules.")
  }

  /// "Show".
  func show() { answer { $0.agreeAlso(to: Set(self.kinds)) } }

  /// "Stop showing kinds".
  func stop() { answer { $0.refuse() } }

  private func answer(_ change: (inout PartnerKindConsent) -> Void) {
    guard !isAnswered else { return }
    isAnswered = true
    app.answerWhilePaired(change)
  }
}

/// T7 "Show module kinds to {partner}", only while I have a partner of my own.
@Observable
final class ModuleKindsSwitchStore {
  let app: AppModel
  /// P10-Ask, opened by turning the switch on.
  var isAsking = false

  init(app: AppModel) { self.app = app }

  var isVisible: Bool { app.hasPartner }
  private var partnerName: String { app.partnerName ?? String(localized: "your partner") }

  var title: String { String(localized: "Show module kinds to \(partnerName)") }

  var footer: String {
    String(
      localized:
        "Off: \(partnerName) sees only an overall state. Alerts and requests still get through. Our server stores the kinds either way.")
  }

  /// Off works at once on this phone, but the server may still answer with kinds until it has it (rule 10).
  var unsavedText: String? {
    guard app.isKindRefusalUnsaved else { return nil }
    return String(
      localized:
        "Not saved yet. Until you're online, \(partnerName) may still see your module kinds.")
  }

  /// On only once the yes is stored. Turning it on asks first; turning it off needs no confirmation.
  var isOn: Bool {
    get { app.showsKindsToPartner }
    set {
      if newValue {
        isAsking = true
      } else {
        app.answerWhilePaired { $0.refuse() }
      }
    }
  }
}
