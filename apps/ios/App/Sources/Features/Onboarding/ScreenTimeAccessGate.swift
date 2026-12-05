import Foundation
import Observation
import UngoonCore

/// FL-01b · the just-in-time Screen Time gate (ON-1, ON-2, ON-3). Every action that needs Screen Time ("Protect your
/// first app", "+", "Choose apps and sites", "Turn on", "Allow…") asks here first. When access is approved the gate
/// is invisible. Otherwise the host shows `ScreenTimeAccessGateView` as a sheet while `requestJustInTime` waits:
/// `O2-PreAlert` (one button, "Continue") → Apple's prompt through the adapter (`AuthorizationStore`, O2-Requesting /
/// O2-Fake / O2-Error) → `O3-Denied` when the answer is not "approved".
///
/// The adapter is the one injected at the root (`app.env.screenTime`); the request goes through
/// `AppModel.requestAuthorization`, which records `everApprovedScreenTime`. Never branches on `.denied` alone:
/// anything but `.approved` after the prompt counts as denied.
///
/// Presentation contract: the host sets its sheet to the gate only when `needsPrompt` is true, and keeps it up until
/// `requestJustInTime` has returned; then it swaps to its next sheet (or closes) in one step. A swipe on the sheet
/// must call `sheetDismissed()`.
@Observable
final class ScreenTimeAccessGate {
  enum Outcome: Equatable, Sendable {
    case approved, denied, error, cancelled
  }

  enum Phase: Equatable {
    /// Nothing to show (not asking, or the answer is in).
    case idle
    /// O2-PreAlert.
    case preAlert
    /// Apple's prompt and its result (`authorization.phase`: O2-Requesting, O2-Fake, O2-Error).
    case authorizing
    /// O3-Denied, as a sheet over Home.
    case denied
    /// O3-Resume: access was turned on in Settings while O3-Denied was up (seen on return to the foreground, ON-3);
    /// "Continue with {Module}" continues the module that was waiting, "Not now" leaves it waiting (M1-NeedsAccess).
    case resumed
  }

  let app: AppModel
  private(set) var phase: Phase = .idle
  /// O2 logic, reused (not duplicated): a fresh store per request.
  private(set) var authorization: AuthorizationStore
  /// The module the user is setting up ("To block Gambling, …"); nil when there is none (generic line).
  private(set) var moduleName: String?
  /// How often O2-PreAlert was shown (tests: an approved user never sees it).
  private(set) var preAlertCount = 0
  @ObservationIgnored private var continuation: CheckedContinuation<Outcome, Never>?
  /// Called once when O3-Denied first appears for the current request, so the host can save the user's choice at
  /// once (FL-01b step 6b: the module is kept as "needs access" even if iOS ends the app while it sits in Settings).
  @ObservationIgnored private var onDenied: (() -> Void)?

  init(app: AppModel) {
    self.app = app
    authorization = AuthorizationStore(app: app)
  }

  /// True when asking would show UI (Screen Time is not approved right now).
  var needsPrompt: Bool { app.authorization != .approved }

  /// True while a request waits for the user.
  var isAsking: Bool { continuation != nil }

  var variantID: String {
    switch phase {
    case .idle: "none"
    case .preAlert: "O2-PreAlert"
    case .authorizing: authorization.variantID
    case .denied: "O3-Denied"
    case .resumed: "O3-Resume"
    }
  }

  /// Apple's prompt is on screen: the sheet must not be swiped away under it.
  var blocksDismiss: Bool { phase == .authorizing && authorization.phase == .requesting }

  // MARK: Request

  /// Already approved → `.approved` at once, no UI. Otherwise O2-PreAlert, and the answer once the user is done:
  /// `.approved`, `.denied` (after O3-Denied's "Back to Home"), `.error` (after O2-Error's "Back to Home") or
  /// `.cancelled` (pre-alert swiped away). A second call while one is waiting returns `.cancelled`.
  /// `onDenied` runs when O3-Denied first appears (not again after "Try again").
  func requestJustInTime(
    moduleName: String? = nil, onDenied: (() -> Void)? = nil
  ) async -> Outcome {
    if app.authorization == .approved { return .approved }
    guard continuation == nil else { return .cancelled }
    self.moduleName = moduleName
    self.onDenied = onDenied
    let store = AuthorizationStore(app: app)
    store.onSettled = { [weak self] status in self?.authorizationSettled(status) }
    authorization = store
    phase = .preAlert
    preAlertCount += 1
    return await withCheckedContinuation { continuation = $0 }
  }

  // MARK: Intents

  /// O2-PreAlert "Continue", the only button: only this calls Apple's prompt (ON-1).
  func continueTapped() async {
    guard phase == .preAlert, continuation != nil else { return }
    phase = .authorizing
    await authorization.start()
  }

  /// O3-Denied "Try again". Whether Apple shows its prompt again after "Don't Allow" is UNVERIFIED (Step 2 device
  /// check 4); if it does not, the answer is "not approved" again and O3 comes back with the Settings path.
  func tryAgain() async {
    guard phase == .denied, continuation != nil else { return }
    phase = .authorizing
    await authorization.start()
  }

  /// O3-Denied "Back to Home".
  func backFromDenied() { finish(.denied) }

  /// Back in the foreground while O3-Denied is up (the user may have allowed access in Settings, ON-3): reads the
  /// status again and shows O3-Resume when it is approved now.
  func recheckAccess() async {
    guard phase == .denied, continuation != nil else { return }
    await app.checkAuthorization()
    if phase == .denied, continuation != nil, app.authorization == .approved { phase = .resumed }
  }

  /// O3-Resume "Continue with {Module}": the waiting module continues (to M3), as after an approval.
  func resumeSetup() {
    guard phase == .resumed else { return }
    finish(.approved)
  }

  /// O3-Resume "Not now": back to Home with the module still waiting (saved disabled when O3-Denied appeared).
  func notNow() {
    guard phase == .resumed else { return }
    finish(.denied)
  }

  /// O2-Error "Back to Home".
  func backFromError() { finish(.error) }

  /// The sheet went away without a button (swipe). Pre-alert → `.cancelled`, nothing saved (FL-01b step 4).
  func sheetDismissed() {
    guard continuation != nil else { return }
    switch phase {
    case .idle, .preAlert:
      finish(.cancelled)
    case .denied:
      finish(.denied)
    case .resumed:
      // Access is on now, but the user left: same as "Not now", the module keeps waiting (never lose the choice).
      finish(.denied)
    case .authorizing:
      if case .error = authorization.phase { finish(.error) } else { finish(.cancelled) }
    }
  }

  private func authorizationSettled(_ status: ScreenTimeAuthorization) {
    guard continuation != nil, phase == .authorizing else { return }
    if status == .approved {
      finish(.approved)
    } else {
      phase = .denied
      let denied = onDenied
      onDenied = nil
      denied?()
    }
  }

  private func finish(_ outcome: Outcome) {
    phase = .idle
    onDenied = nil
    let pending = continuation
    continuation = nil
    pending?.resume(returning: outcome)
  }

  // MARK: O2-PreAlert copy (wireframes O2-PreAlert)

  var preAlertTitle: String {
    if let moduleName {
      return String(
        localized: "To block \(moduleName), Apple asks you to allow Screen Time access.")
    }
    return String(localized: "To block apps and sites, Apple asks you to allow Screen Time access.")
  }

  var preAlertHonesty: String {
    String(
      localized:
        """
        You can switch it off in Settings at any time. \(AppBrand.name) can't stop that. If you have a \
        partner, they'll be told.
        """
    )
  }

  var preAlertNext: String { String(localized: "Next, Apple asks for Face ID or your passcode.") }

  /// HIG Privacy: "Include only one button", titled like "Continue". The view draws exactly these.
  var preAlertActions: [String] { [String(localized: "Continue")] }

  // MARK: O3-Resume copy (wireframes O3-Resume)

  var resumeTitle: String { String(localized: "Screen Time access is on.") }

  var resumeBody: String {
    if let moduleName {
      return String(
        localized: "You turned it on in Settings. Let's pick what \(moduleName) blocks.")
    }
    return String(localized: "You turned it on in Settings. Let's pick what to block.")
  }

  var resumeContinueTitle: String {
    if let moduleName { return String(localized: "Continue with \(moduleName)") }
    return String(localized: "Continue")
  }
}
