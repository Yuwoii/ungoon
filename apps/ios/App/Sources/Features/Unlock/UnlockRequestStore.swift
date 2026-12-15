import Foundation
import Observation
import UngoonCore

/// S8 · Unlock request composer (06 Wireframes S8, FL-05 steps 4–6; UR-1, UR-4, UR-5, PR-1, PR-2). Pushed inside X1
/// from "Ask {partner} to open it" (X1-Shield-Lockdown-Paired, the Nudge cap card and the Commit "allowance used"
/// card, FL table row 8), and from S9-ApprovalStale "Ask again".
///
/// Duration 5 / 15 / 30 / 60 min (default 15), an optional preset reason, no free text (PR-2). Sending goes through
/// `AppModel.sendUnlockRequest` (limits from UngoonCore's `UnlockRequestPolicy`; the backend is authoritative). On
/// success the screen turns into S9 (`status`).
@Observable
final class UnlockRequestStore {
  enum Phase: Equatable {
    /// S8-Compose.
    case compose
    /// S8-Sending.
    case sending
    /// S8-LimitReached: 10 min between requests, or 6 in a rolling 24 h, with the next allowed time.
    case limitReached(UnlockRequestLimit)
    /// S8-Offline: "Requests aren't saved for later."
    case offline
    /// S8-Error.
    case error
    /// Sent: the screen shows S9 (`status`).
    case sent
  }

  let app: AppModel
  let slot: ModuleSlot
  var minutes = RuleConstants.unlockDefaultMinutes
  private(set) var reason: UnlockPresetReason?
  private(set) var phase: Phase
  /// S9 for the request just sent (non-nil once `phase == .sent`).
  private(set) var status: UnlockStatusStore?

  /// `phase` is for previews; a real store starts on S8-Compose, or on S8-LimitReached when the phone already knows
  /// that no request can be sent now.
  init(app: AppModel, slot: ModuleSlot, phase: Phase? = nil) {
    self.app = app
    self.slot = slot
    self.phase = phase ?? app.unlockRequestLimit.map(Phase.limitReached) ?? .compose
  }

  // MARK: Derived

  /// The 06 Wireframes state ID.
  var variantID: String {
    switch phase {
    case .compose: "S8-Compose"
    case .sending: "S8-Sending"
    case .limitReached: "S8-LimitReached"
    case .offline: "S8-Offline"
    case .error: "S8-Error"
    case .sent: status?.variantID ?? "S9-Waiting"
    }
  }

  var module: Module? { app.modules[slot] }

  /// On this phone only (MO-4: a Custom label may show here).
  var moduleName: String { module.map(ModuleText.name) ?? ModuleText.partnerFacingName(slot) }

  var partnerName: String { app.partnerName ?? String(localized: "your partner") }

  var title: String { String(localized: "Ask \(partnerName) to unlock") }

  var durationQuestion: String { String(localized: "\(moduleName), for how long?") }

  let durations = RuleConstants.unlockDurationsMinutes

  func durationLabel(_ value: Int) -> String { String(localized: "\(value) min") }

  /// VoiceOver: "15 minutes" ("min" is read as an abbreviation).
  func durationAccessibilityLabel(_ value: Int) -> String {
    String(localized: "\(value) minutes")
  }

  let reasons = UnlockPresetReason.allCases

  static func reasonTitle(_ reason: UnlockPresetReason) -> String {
    switch reason {
    case .work: String(localized: "Work")
    case .talkingToSomeone: String(localized: "Talking to someone")
    case .other: String(localized: "Other")
    }
  }

  func isSelected(_ value: UnlockPresetReason) -> Bool { reason == value }

  /// "What Sam sees" (wireframes S8-Compose), read in full by VoiceOver. The partner side never sees a Custom label
  /// (PA-4), so the module is named as the partner sees it; never an app (D7). Without my consent to show module
  /// kinds it is "a module" (PA-8 rule 11).
  var previewText: String {
    let me = app.account?.displayName ?? String(localized: "You")
    let what = ModuleText.partnerFacingName(app.showsKindsToPartner ? slot : nil)
    let sentence =
      reason.map {
        String(localized: "\(me) asks to unlock \(what) for \(minutes) min · \(Self.reasonTitle($0))")
      } ?? String(localized: "\(me) asks to unlock \(what) for \(minutes) min")
    return String(localized: "\(partnerName) sees: \(Fmt.quoted(sentence)).")
  }

  var previewNote: String { String(localized: "Never which app.") }

  var canSend: Bool { phase == .compose && durations.contains(minutes) }

  /// S8-LimitReached headline: "You can ask again at 14:12." or "That's 6 in 24 hours. You can ask again at 08:40
  /// tomorrow."
  var limitTitle: String? {
    guard case .limitReached(let limit) = phase else { return nil }
    let at = Self.retryText(limit.retryAt, now: app.now, calendar: app.calendar)
    switch limit {
    case .tooSoon:
      return String(localized: "You can ask again at \(at).")
    case .dailyLimit:
      return String(
        localized: "That's \(RuleConstants.unlockRequestsPerDay) in 24 hours. You can ask again at \(at).")
    }
  }

  /// S8-LimitReached second line (the gap rule only).
  var limitDetail: String? {
    guard case .limitReached(.tooSoon) = phase else { return nil }
    let gap = Int(RuleConstants.unlockRequestMinimumGapSeconds / 60)
    return String(localized: "(\(gap) min between unlock requests)")
  }

  /// "14:12", or "08:40 tomorrow" when the time is on the next day, or a date further out.
  static func retryText(_ date: Date, now: Date, calendar: Calendar) -> String {
    if calendar.isDate(date, inSameDayAs: now) { return Fmt.time(date, calendar) }
    if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
      calendar.isDate(date, inSameDayAs: tomorrow)
    {
      return String(localized: "\(Fmt.time(date, calendar)) tomorrow")
    }
    return Fmt.dayTime(date, calendar)
  }

  var offlineTitle: String {
    String(localized: "\(partnerName) can't be reached right now. You're offline.")
  }

  var offlineDetail: String {
    String(localized: "Requests aren't saved for later; an old one is no use.")
  }

  var errorTitle: String { String(localized: "That didn't send. Try again in a moment.") }

  /// S8-LimitReached / -Offline / -Error offer "Get help" (back to X1, FL-05 step 6, UR-5).
  var offersGetHelp: Bool {
    switch phase {
    case .limitReached, .offline, .error: true
    case .compose, .sending, .sent: false
    }
  }

  /// S8-Offline / -Error: "Try again" sends the same request again.
  var offersTryAgain: Bool { phase == .offline || phase == .error }

  /// The leading toolbar button: "Cancel" while composing or sending, "Close" on the error states.
  var dismissTitle: String {
    switch phase {
    case .compose, .sending: String(localized: "Cancel")
    case .limitReached, .offline, .error, .sent: String(localized: "Close")
    }
  }

  // MARK: Intents

  func toggleReason(_ value: UnlockPresetReason) {
    guard phase == .compose else { return }
    reason = reason == value ? nil : value
  }

  func selectMinutes(_ value: Int) {
    guard phase == .compose, durations.contains(value) else { return }
    minutes = value
  }

  /// "Send" (and "Try again" on S8-Offline / -Error). Nothing is queued when it fails (FL-05 step 6).
  func send() async {
    guard phase == .compose || phase == .offline || phase == .error else { return }
    phase = .sending
    do {
      let request = try await app.sendUnlockRequest(slot: slot, minutes: minutes, reason: reason)
      status = UnlockStatusStore(app: app, slot: request.slot)
      phase = .sent
    } catch {
      switch error {
      case .limitReached(let limit): phase = .limitReached(limit)
      case .offline: phase = .offline
      case .failed, .notAvailable: phase = .error
      }
    }
  }
}
