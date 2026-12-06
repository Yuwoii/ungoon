import Foundation
import Observation
import UngoonCore

/// S10 · Nudge pause (05 User Flows S10, FL-03; LV-2, LV-3). Pushed inside X1 from X1-Shield-Nudge.
///
/// A short breathing pause (the module's pause, default `RuleConstants.nudgePauseDefaultSeconds` = 8 s); "Open for
/// 10 min" stays disabled until it is over. Opening counts one open today and lifts the block for the hand-off's
/// target through the adapter (`AppModel.openNudgeSession`). Leaving before the end counts nothing; the next
/// attempt starts the pause again (a new store).
@Observable
final class NudgePauseStore {
  enum Phase: Equatable {
    /// S10-Breathing / S10-Ready: which one is decided by the clock (`isPauseOver`).
    case pausing
    /// The open is being lifted (button busy).
    case opening
    /// S10-Done.
    case done(OpenedSession)
    /// No opens left any more (another open used the last one meanwhile): back to X1.
    case capReached
  }

  let app: AppModel
  let handoff: ShieldHandoff
  /// When the pause ends (trusted time).
  let pauseEndsAt: Date
  private(set) var phase: Phase = .pausing
  /// "Couldn't open Social. Try again." after a failed lift (nothing was counted).
  private(set) var errorText: String?

  /// `phase` is for previews (S10-Done); a real store starts pausing.
  init(app: AppModel, handoff: ShieldHandoff, phase: Phase = .pausing) {
    self.app = app
    self.handoff = handoff
    self.phase = phase
    let module = handoff.slot.flatMap { app.modules[$0] }
    let seconds = module?.nudge.pauseSeconds ?? RuleConstants.nudgePauseDefaultSeconds
    pauseEndsAt = app.now.addingTimeInterval(TimeInterval(seconds))
  }

  // MARK: Derived

  var module: Module? { handoff.slot.flatMap { app.modules[$0] } }

  /// On this phone only; the module, never the app (D7, S10-Done).
  var moduleName: String { module.map(ModuleText.name) ?? String(localized: "This app") }

  var title: String { String(localized: "Open \(moduleName)") }

  var pauseSeconds: Int {
    module?.nudge.pauseSeconds ?? RuleConstants.nudgePauseDefaultSeconds
  }

  /// Whole seconds of the pause left at `date` (rounded up).
  func secondsLeft(at date: Date) -> Int {
    let left = pauseEndsAt.timeIntervalSince(date)
    return left <= 0 ? 0 : Int(left.rounded(.up))
  }

  func isPauseOver(at date: Date) -> Bool { date >= pauseEndsAt }

  /// LV-3: opens left today (the cap is always the module's, `RuleConstants` default).
  var opensRemaining: Int {
    guard let module else { return 0 }
    return max(0, module.nudge.openCap - app.runtime(for: module.id).usage.nudgeOpens)
  }

  /// "Open for 10 min" is enabled only once the pause is over, with an open left, and not while lifting.
  func canOpen(at date: Date) -> Bool {
    phase == .pausing && isPauseOver(at: date) && opensRemaining > 0
  }

  /// The 05 User Flows state ID.
  func variantID(at date: Date) -> String {
    switch phase {
    case .pausing, .opening: isPauseOver(at: date) ? "S10-Ready" : "S10-Breathing"
    case .done: "S10-Done"
    case .capReached: "X1-Shield-CapReached"
    }
  }

  var openButtonTitle: String {
    String(localized: "Open for \(RuleConstants.nudgeSessionMinutes) min")
  }

  /// VoiceOver: "Open for 10 minutes" (wireframes S10; "min" was read as an abbreviation).
  var openButtonAccessibilityLabel: String {
    String(localized: "Open for \(RuleConstants.nudgeSessionMinutes) minutes")
  }

  var opensLeftText: String { String(localized: "\(opensRemaining) opens left today") }

  /// VoiceOver, posted once when the pause ends (S10-Breathing → S10-Ready): the countdown's label is fixed, so
  /// without it a VoiceOver user would have to keep checking the dimmed button.
  var pauseOverAnnouncement: String {
    String(localized: "Still want it? That's fine. It's your call.")
  }

  /// S10-Done headline: "Social is open until 14:13."
  var doneTitle: String? {
    guard case .done(let session) = phase else { return nil }
    return String(
      localized: "\(moduleName) is open until \(Fmt.time(session.until, app.calendar)).")
  }

  /// S10-Done: "Open Social from your Home Screen. It stays open until 14:13." Names the module, never the app.
  var doneText: String? {
    guard case .done(let session) = phase else { return nil }
    return String(
      localized:
        "Open \(moduleName) from your Home Screen. It stays open until \(Fmt.time(session.until, app.calendar))."
    )
  }

  // MARK: Intents

  /// "Open for 10 min": refused (no-op) until the pause is over.
  func open() async {
    guard canOpen(at: app.now) else { return }
    phase = .opening
    errorText = nil
    do {
      let session = try await app.openNudgeSession(route: handoff)
      phase = .done(session)
    } catch {
      switch error {
      case .capReached:
        phase = .capReached
      case .notAvailable, .waitNotOver, .reasonTooShort, .liftFailed:
        phase = .pausing
        errorText = String(localized: "Couldn't open \(moduleName). Try again.")
      }
    }
  }

  /// "Close" on S10-Done, or "Not now": the whole Get help cover closes.
  func close() { app.closeHelp() }
}
