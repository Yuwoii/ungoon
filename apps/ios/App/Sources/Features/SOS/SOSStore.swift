import Foundation
import Observation
import UngoonCore

/// X1–X3, X5 SOS flow (SO-1 … SO-5). Works offline; only the ping (X5) needs the network. Nothing typed or rated
/// here leaves the phone (PR-2): the ping carries sender and time only (SO-4).
@Observable
final class SOSStore {
  enum Phase: Equatable {
    /// X1.
    case hub
    /// X2 (Running / Resumed / Done follow the model's timer).
    case timer
    /// X3-Ask.
    case checkOut
    /// X3-Saved.
    case saved
    /// X5.
    case ping(PingResult)
  }

  let app: AppModel
  let context: SOSContext
  var phase: Phase
  var isPinging = false

  init(app: AppModel, context: SOSContext = SOSContext(), phase: Phase? = nil) {
    self.app = app
    self.context = context
    // X2-Resumed: an urge timer that was running when SOS closed picks up where it is.
    self.phase = phase ?? (app.sosTimerStart != nil ? .timer : .hub)
  }

  var variantID: String {
    switch phase {
    case .hub:
      if context.fromGambling { return "X1-Gambling" }
      return app.hasPartner ? "X1-Paired" : "X1-Solo"
    case .timer:
      if secondsRemaining(at: app.now) == 0 { return "X2-Done" }
      return app.sosTimerResumed ? "X2-Resumed" : "X2-Running"
    case .checkOut: return "X3-Ask"
    case .saved: return "X3-Saved"
    case .ping(let result):
      switch result {
      case .sent: return "X5-Sent"
      case .queued, .failed: return "X5-Queued"
      case .throttled: return "X5-Throttled"
      }
    }
  }

  // MARK: X1

  var showsHelplines: Bool { context.fromGambling }
  var canPing: Bool { app.hasPartner }
  var partnerName: String { app.partnerName ?? String(localized: "your partner") }

  /// "Ping Sam".
  var pingTitle: String { String(localized: "Ping \(partnerName)") }

  /// X1-Solo "Add a partner to ping someone ›": close SOS, open the Partner tab.
  func addPartner() {
    app.selectedTab = .partner
    close()
  }

  func close() { app.sosPresentation = nil }

  // MARK: X2

  func startTimer() {
    app.startUrgeTimer()
    phase = .timer
  }

  /// X2 on screen: starts the urge timer if none is running (an X2-Resumed timer keeps its start).
  func timerAppeared() {
    if app.sosTimerStart == nil { app.startUrgeTimer() }
  }

  func secondsRemaining(at date: Date) -> Int { app.urgeSecondsRemaining(at: date) }

  /// One prompt per 2 minutes (wireframes X2).
  func prompt(at date: Date) -> String {
    let elapsed = AppModel.urgeTimerSeconds - secondsRemaining(at: date)
    let index = min(Self.promptCount - 1, max(0, elapsed / 120))
    return Self.prompt(index)
  }

  static let promptCount = 5

  static func prompt(_ index: Int) -> String {
    switch index {
    case 0: String(localized: "Urges peak and pass, like a wave. Notice where you feel it.")
    case 1: String(localized: "You don't have to act on it. Just watch it for a moment.")
    case 2: String(localized: "Breathe out slowly. Longer out than in.")
    case 3: String(localized: "It's already a little weaker than when you started.")
    default: String(localized: "Almost there. You're doing the hard part right now.")
    }
  }

  /// VoiceOver hears the minutes only, so the countdown is announced at most once a minute.
  func accessibilityRemaining(at date: Date) -> String {
    let minutes = (secondsRemaining(at: date) + 59) / 60
    return String(localized: "\(minutes) minutes left")
  }

  /// "End early" and X2-Done "Continue" both lead to the check-out (X3).
  func finishTimer() {
    app.endUrgeTimer()
    phase = .checkOut
  }

  // MARK: X3

  static let ratings = 1...5

  func rate(_ value: Int?) {
    app.saveUrge(rating: value)
    phase = .saved
  }

  /// "That's 4 urges ridden out this month."
  var savedLine: String {
    String(localized: "Saved. That's \(app.urgesThisMonth) urges ridden out this month.")
  }

  func ratingLabel(_ value: Int) -> String {
    switch value {
    case 1: String(localized: "1, urge gone")
    case 2: String(localized: "2, much weaker")
    case 3: String(localized: "3, still there")
    case 4: String(localized: "4, strong")
    default: String(localized: "5, still very strong")
    }
  }

  // MARK: X5

  func ping() async {
    isPinging = true
    defer { isPinging = false }
    phase = .ping(await app.pingPartner())
  }

  var pingMessage: String {
    guard case .ping(let result) = phase else { return "" }
    let ownName = app.account?.displayName ?? String(localized: "You")
    switch result {
    case .sent:
      return String(localized: "\(partnerName) got a ping: “\(ownName) is having a hard moment.”")
    case .queued:
      return String(
        localized:
          "You're offline. The ping goes out when you're back online (within 1 h, or it's dropped)."
      )
    case .failed:
      return String(localized: "The ping didn't go out. Try again in a moment.")
    case .throttled(let retryAt):
      let last = retryAt.addingTimeInterval(-FakePartnerService.pingGapSeconds)
      return String(
        localized:
          """
          You pinged \(partnerName) at \(Fmt.time(last, app.calendar)). You can ping again at \
          \(Fmt.time(retryAt, app.calendar)).
          """
      )
    }
  }
}

/// X4 My why (SO-3, PR-2): the general note plus one note per module, 1,000 characters each, never uploaded.
@Observable
final class WhyStore {
  enum Target: Hashable {
    case general
    case module(ModuleSlot)
  }

  enum Variant: String {
    case empty = "X4-Empty"
    case view = "X4-View"
    case edit = "X4-Edit"
  }

  let app: AppModel
  var editing: Target?
  var draft = ""

  init(app: AppModel, editing: Target? = nil) {
    self.app = app
    if let editing { begin(editing) }
  }

  var variant: Variant {
    if editing != nil { return .edit }
    return app.whyNote.isEmpty && app.moduleWhy.isEmpty ? .empty : .view
  }

  /// Per-module notes in slot order, named on this phone only (MO-4).
  var moduleNotes: [ModuleNote] {
    app.moduleWhy.keys.sorted().compactMap { slot in
      guard let text = app.moduleWhy[slot] else { return nil }
      let name = app.modules[slot].map(ModuleText.name) ?? ModuleText.partnerFacingName(slot)
      return ModuleNote(slot: slot, name: name, text: text)
    }
  }

  struct ModuleNote: Identifiable, Hashable {
    let slot: ModuleSlot
    let name: String
    let text: String
    var id: ModuleSlot { slot }
  }

  /// Modules that could get a note but have none yet.
  var modulesWithoutNote: [Module] { app.moduleList.filter { app.moduleWhy[$0.id] == nil } }

  var count: Int { draft.count }
  var isTooLong: Bool { draft.count > AppModel.whyLimit }

  var editTitle: String {
    switch editing {
    case .module(let slot):
      let name = app.modules[slot].map(ModuleText.name) ?? ModuleText.partnerFacingName(slot)
      return String(localized: "Why: \(name)")
    default:
      return String(localized: "Your why")
    }
  }

  func begin(_ target: Target) {
    editing = target
    switch target {
    case .general: draft = app.whyNote
    case .module(let slot): draft = app.moduleWhy[slot] ?? ""
    }
  }

  func cancel() {
    editing = nil
    draft = ""
  }

  func save() {
    guard let target = editing, !isTooLong else { return }
    switch target {
    case .general: app.setWhy(draft)
    case .module(let slot): app.setModuleWhy(draft, for: slot)
    }
    cancel()
  }
}

/// X6 helplines (SO-5). **Placeholders:** names only until the numbers and links are verified before release
/// (wireframes X6: "No numbers are invented here"). Bundled data, no network.
nonisolated struct Helpline: Identifiable, Hashable, Sendable {
  var id: String { name }
  var name: String
  var note: String
  /// Nil until verified: the Call / Website buttons stay hidden.
  var phone: String?
  var website: URL?

  static var bundled: [Helpline] {
    [
      Helpline(
        name: "SOS-Spielsucht", note: String(localized: "Free, anonymous."), phone: nil,
        website: nil)
    ]
  }
}
