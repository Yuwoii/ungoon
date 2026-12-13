import Foundation
import Observation
import UngoonCore

/// S6 · Commit wait + reason (05 User Flows S6, FL-04; LV-4, LV-5, LV-6, PR-2, PR-4). Pushed inside X1 from
/// X1-Shield-Commit, which has started (or resumed) the wait.
///
/// The wait is the module's `CooldownRun` (step from `CommitCooldown.cooldown(forOpenIndex:)`), persisted per slot
/// in the local state. It counts **only while Ungoon is in front**: the view reports scene changes
/// (`sceneBecameInactive` / `sceneBecameActive`); back within 10 min the wait continues, after more than 10 min it
/// restarts at the same step.
///
/// Issue 11 §3: the reason field is there and editable **while the wait runs**. "Open for 10 min" is enabled only
/// when the wait has ended **and** the reason has at least 15 trimmed characters
/// (`ModuleRuntime.canCompleteCommitOpen`); it opens the target for 10 min, or for the 5-min extension once today's
/// allowance is used (S6-AllowanceUsed). What was typed is kept as long as the wait is: leaving and coming back
/// within 10 min brings the text back (`AppModel.commitReasonDraft`), after that both start again.
///
/// The reason is part of the private on-device journal: it stays in the local snapshot only (D7, PR-2).
@Observable
final class CommitReasonStore {
  enum Phase: Equatable {
    /// S6-Cooling / S6-Cooling-Ready / S6-Entry / S6-TooShort: which one is decided by the wait and the typed text.
    case waiting
    /// The open is being lifted (button busy).
    case opening
    /// S6-Done / S6-AllowanceUsed.
    case done(OpenedSession)
  }

  let app: AppModel
  let handoff: ShieldHandoff
  private(set) var phase: Phase = .waiting
  var reason = ""
  /// Set when a submit was refused for being too short (S6-TooShort stays until the text is long enough).
  private(set) var submitRefused = false
  /// The field lost focus after something was typed. S6-TooShort is shown only then (or after a refused submit),
  /// never while typing: the live counter is the in-progress signal (no-shaming; a VoiceOver announcement on the
  /// first keystroke would interrupt typing).
  private(set) var fieldLeft = false
  /// "Couldn't open Gaming. Try again." after a failed lift (nothing was counted).
  private(set) var errorText: String?
  @ObservationIgnored private var didAppear = false
  /// The typed text was handed to `AppModel` when S6 left the front; it is taken back on return.
  @ObservationIgnored private var isDraftParked = false

  /// `phase` and `reason` are for previews (S6-Done, S6-Entry); a real store starts waiting with an empty field.
  init(app: AppModel, handoff: ShieldHandoff, phase: Phase = .waiting, reason: String = "") {
    self.app = app
    self.handoff = handoff
    self.phase = phase
    self.reason = reason
  }

  // MARK: Derived

  var slot: ModuleSlot? { handoff.slot }
  var module: Module? { slot.flatMap { app.modules[$0] } }

  /// On this phone only (MO-4: a Custom label may show here); the module, never the app.
  var moduleName: String { module.map(ModuleText.name) ?? String(localized: "This app") }

  /// The running wait for today's next open, if it is for the current step.
  var run: CooldownRun? {
    guard let slot else { return nil }
    let runtime = app.runtime(for: slot)
    guard let run = runtime.cooldown, run.step == runtime.usage.commitOpens else { return nil }
    return run
  }

  /// Whole seconds of the wait left at `date`. No run yet = the full step (the wait starts on appear).
  func remainingSeconds(at date: Date) -> Int {
    if let run { return run.remainingSeconds(at: date) }
    guard let module else { return 0 }
    return CommitCooldown.cooldown(
      forOpenIndex: app.runtime(for: module.id).usage.commitOpens, settings: module.commit)
  }

  func isWaitOver(at date: Date) -> Bool { run != nil && remainingSeconds(at: date) == 0 }

  /// S6-Cooling for VoiceOver: whole minutes left, rounded up (announced when it changes, at most once a minute).
  func wholeMinutesLeft(at date: Date) -> Int { (remainingSeconds(at: date) + 59) / 60 }

  /// S6-Cooling "Ready at 14:03": if Ungoon stays in front from `date` on.
  func readyAt(at date: Date) -> Date {
    run?.readyAt(ifInFrontFrom: date)
      ?? date.addingTimeInterval(TimeInterval(remainingSeconds(at: date)))
  }

  /// LV-5: the live character count (trimmed).
  var characterCount: Int { reason.trimmingCharacters(in: .whitespacesAndNewlines).count }

  var minimumCharacters: Int { RuleConstants.commitReasonMinimumCharacters }

  var isReasonLongEnough: Bool { ModuleRuntime.isValidReason(reason) }

  /// S6-TooShort: under 15 trimmed characters after a refused submit, or after the field lost focus with 1–14
  /// characters. Never while the user is still typing.
  var isTooShort: Bool {
    !isReasonLongEnough && (submitRefused || (fieldLeft && characterCount > 0))
  }

  /// LV-6: the next open is the 5-min extension (today's allowance is used).
  var isAllowanceUsed: Bool {
    guard let module else { return false }
    return app.runtime(for: module.id).allowanceRemainingMinutes(module: module) == 0
  }

  /// How long the next open lasts: `min(allowance left, 10)` or the 5-min extension.
  var openMinutes: Int {
    guard let module else { return RuleConstants.commitSessionMaxMinutes }
    let left = app.runtime(for: module.id).allowanceRemainingMinutes(module: module)
    return left > 0
      ? min(left, RuleConstants.commitSessionMaxMinutes) : RuleConstants.commitExtensionMinutes
  }

  /// The submit button is enabled only when the wait is over **and** the reason is long enough (issue 11 §3; the
  /// rule is `ModuleRuntime.canCompleteCommitOpen`).
  func canSubmit(at date: Date) -> Bool {
    guard phase == .waiting, let slot else { return false }
    return app.runtime(for: slot).canCompleteCommitOpen(reason: reason, now: date)
  }

  /// The 05 User Flows state ID. While the wait runs: S6-Cooling, S6-Cooling-Ready once the reason is long enough
  /// (only the wait is missing), S6-TooShort when the too-short note shows (during the wait or after it).
  func variantID(at date: Date) -> String {
    switch phase {
    case .waiting, .opening:
      if isTooShort { return "S6-TooShort" }
      if !isWaitOver(at: date) { return isReasonLongEnough ? "S6-Cooling-Ready" : "S6-Cooling" }
      return "S6-Entry"
    case .done(let session):
      return session.isExtension ? "S6-AllowanceUsed" : "S6-Done"
    }
  }

  // MARK: Copy

  var title: String { String(localized: "Open \(moduleName)") }

  var openButtonTitle: String { String(localized: "Open for \(openMinutes) min") }

  /// VoiceOver: "Open for 10 minutes" ("min" was read as an abbreviation).
  var openButtonAccessibilityLabel: String { String(localized: "Open for \(openMinutes) minutes") }

  /// "29/15+" next to the field.
  var counterText: String { "\(characterCount)/\(minimumCharacters)+" }

  /// VoiceOver: "8 of 15 characters".
  var counterAccessibilityText: String {
    String(localized: "\(characterCount) of \(minimumCharacters) characters")
  }

  /// S6-TooShort: "A few more words: at least 15 characters (5 so far)."
  var tooShortText: String? {
    guard isTooShort else { return nil }
    return String(
      localized:
        "A few more words: at least \(minimumCharacters) characters (\(characterCount) so far).")
  }

  /// VoiceOver label of the S6-Cooling countdown: the time the screen shows, in words ("27 sec", "1 min, 5 sec").
  /// It read "1 min" for a visible 00:27 (rounded up to whole minutes).
  func countdownAccessibilityText(secondsLeft: Int) -> String { Fmt.duration(seconds: secondsLeft) }

  /// VoiceOver, S6-Cooling: "1 min left", posted when the whole minutes change (wireframes S6: at most once a minute).
  func minutesLeftAnnouncement(minutes: Int) -> String {
    String(localized: "\(Fmt.duration(seconds: minutes * 60)) left")
  }

  /// VoiceOver, posted once when the wait ends (S6-Cooling → S6-Entry). With the reason already written during the
  /// wait, it says that the button works now.
  var waitOverAnnouncement: String {
    isReasonLongEnough
      ? String(localized: "The wait is over. You can open it now.")
      : String(localized: "The wait is over. Write your reason.")
  }

  /// S6-Cooling, under the button: why it is still off although the reason is long enough.
  func openHint(at date: Date) -> String? {
    guard phase == .waiting, !isWaitOver(at: date), isReasonLongEnough else { return nil }
    return String(localized: "The button works when the wait is over.")
  }

  func readyAtText(at date: Date) -> String {
    String(localized: "Ready at \(Fmt.time(readyAt(at: date), app.calendar)).")
  }

  /// S6-Done / S6-AllowanceUsed headline.
  var doneTitle: String? {
    guard case .done(let session) = phase else { return nil }
    let time = Fmt.time(session.until, app.calendar)
    return session.isExtension
      ? String(localized: "\(RuleConstants.commitExtensionMinutes) more minutes, until \(time).")
      : String(localized: "\(moduleName) is open until \(time).")
  }

  /// S6-Done: "Open Gaming from your Home Screen. It stays open until 14:15." Names the module, never the app.
  var doneText: String? {
    guard case .done(let session) = phase else { return nil }
    return String(
      localized:
        "Open \(moduleName) from your Home Screen. It stays open until \(Fmt.time(session.until, app.calendar))."
    )
  }

  /// S6-AllowanceUsed: the extra line about the day.
  var doneNote: String? {
    guard case .done(let session) = phase, session.isExtension else { return nil }
    return String(localized: "Today's minutes were used, so today is not a clean day.")
  }

  // MARK: Intents

  /// S6 appeared (`.task`): resumes the wait of this slot, or starts it if X1 did not (same step, LV-4). Never
  /// from `init`: a store may be built while a view body runs.
  func appear() {
    guard !didAppear, let slot else { return }
    didAppear = true
    // Stale text (away for more than 10 min, step used, new day) is dropped by the resume; what is left is this
    // wait's draft.
    app.resumeCommitWait(slot)
    if reason.isEmpty, let draft = app.commitReasonDraft(for: slot) { reason = draft }
  }

  /// Ungoon went to the background (or another app is in front), or S6 left the screen: the wait stops counting,
  /// and the typed text is kept with it (on this device only).
  func sceneBecameInactive() {
    guard let slot, phase != .opening else { return }
    if case .done = phase { return }
    if didAppear {
      app.saveCommitReasonDraft(reason, for: slot)
      isDraftParked = true
    }
    app.pauseCommitWait(slot)
  }

  /// The reason field got focus: S6-TooShort hides while the user types again.
  func reasonFieldFocused() { fieldLeft = false }

  /// The reason field lost focus: with 1–14 characters, S6-TooShort shows now.
  func reasonFieldLostFocus() { fieldLeft = characterCount > 0 }

  /// The Return key in the (multi-line) reason field means "done typing", not a new line: the line break is taken
  /// out again and the caller ends editing (true). Without it the keyboard could not be dismissed and S6-TooShort
  /// never showed (Mac walk W-04). Pasted text keeps its words: every line break becomes a space.
  func takeReturnKey() -> Bool {
    guard reason.contains(where: \.isNewline) else { return false }
    let endsTyping = reason.last?.isNewline == true
    reason = reason.split(whereSeparator: \.isNewline).joined(separator: " ")
    return endsTyping
  }

  /// Ungoon is in front again: within 10 min the wait continues and the typed text is still there; after that the
  /// wait restarts at the same step with an empty field.
  func sceneBecameActive() {
    guard let slot, didAppear else { return }
    if case .done = phase { return }
    app.resumeCommitWait(slot)
    guard isDraftParked else { return }
    isDraftParked = false
    let kept = app.commitReasonDraft(for: slot) ?? ""
    if kept != reason {
      reason = kept
      submitRefused = false
      fieldLeft = false
    }
  }

  /// "Open for 10 min". Too short → S6-TooShort and nothing happens; wait not over → nothing happens.
  func submit() async {
    guard phase == .waiting, isWaitOver(at: app.now) else { return }
    guard isReasonLongEnough else {
      submitRefused = true
      return
    }
    phase = .opening
    errorText = nil
    do {
      let session = try await app.openCommitSession(route: handoff, reason: reason)
      reason = ""
      phase = .done(session)
    } catch {
      phase = .waiting
      switch error {
      case .reasonTooShort:
        submitRefused = true
      case .waitNotOver:
        break
      case .notAvailable, .capReached, .liftFailed:
        errorText = String(localized: "Couldn't open \(moduleName). Try again.")
      }
    }
  }

  /// "Close" on S6-Done: the whole Get help cover closes.
  func close() { app.closeHelp() }
}
