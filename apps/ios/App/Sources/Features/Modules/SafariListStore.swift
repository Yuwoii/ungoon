import Foundation
import Observation
import UngoonCore

/// The "Safari list" row (M9, and the short row on M2), its setup sheet and "Test now" (plan 09 §6.4, §7.2).
///
/// The store decides nothing: the row's state and button come from UngoonCore's `SafariBlockerRowStatus` through
/// `AppModel.safariBlocker`, the 15 s Settings throttle from `SafariBlockerSettingsThrottle`, the test result from
/// `SafariBlockerSelfTest`. This class turns them into words and runs the taps in order.
///
/// Honest copy (plan 09 §3, owner decision 1 of 2026-12-08): the list is a Safari-only layer; Safari's switches for
/// one site, private tabs and a profile are not seen. The partner is told only about the main switch.
/// Privacy (D7): nothing here names a site or a list. The counts are shown on this phone only.
@Observable
final class SafariListStore {
  /// A plain line after a tap that could not do its job (never a dead button, plan 09 §9.1).
  enum Notice: Equatable {
    /// "Open Safari settings" was tapped again within 15 s.
    case wait
    /// Settings did not open: the manual path is shown.
    case settingsUnavailable
  }

  /// The setup sheet's step.
  enum SetupPhase: Equatable {
    /// Two lines and "Open Safari settings".
    case intro
    /// Back from Settings, the switch is still off.
    case stillOff
    /// The switch is on: the list is loaded, then checked once in the visible Safari sheet.
    case checking
    /// Set up; the one check after setup gave this result.
    case done(SafariBlockerTestResult)
    /// The switch is on but Safari did not take the list.
    case notWorking
  }

  let app: AppModel
  /// The setup sheet. Closing it ends the setup flow; what Safari reads stays as it is.
  var isSetupPresented = false {
    didSet { if !isSetupPresented, oldValue { endSetup() } }
  }
  private(set) var setupPhase: SetupPhase = .intro
  private(set) var notice: Notice?
  /// "Try again" is rebuilding and reloading the list.
  private(set) var isRetrying = false
  /// "Test now" is running (Safari's sheet is on screen on the device).
  private(set) var isTesting = false
  /// "Open Safari settings" was tapped and the app has not read the switch since.
  @ObservationIgnored private var isAwaitingSettings = false
  /// When "Open Safari settings" last opened Settings (`SafariBlockerPacing` time).
  @ObservationIgnored private var settingsOpenedAt: Date?

  /// Review L1: a return from Settings later than this after the tap no longer runs the check after setup. The
  /// visible check never runs unprompted later (owner decision); "Test now" stays on the row.
  static let setupTestWindow: TimeInterval = 10 * 60
  /// Review L1: Safari loads the rules a few seconds after the switch goes on. Waited before the check after setup,
  /// and before its one retry when the canary still opened.
  static let setupTestDelay: TimeInterval = 4

  init(app: AppModel) {
    self.app = app
  }

  var blocker: SafariBlockerCoordinator { app.safariBlocker }

  // MARK: Row

  /// nil until the switch was read once.
  var status: SafariBlockerRowStatus? { blocker.rowStatus }
  var action: SafariBlockerRowAction? { status?.action }

  /// Sites in the Safari rules right now: the exact number of the last build, or the sizes of the lists that are
  /// on plus the own sites while nothing was built yet.
  var siteCount: Int {
    if let summary = blocker.ruleSummary { return summary.domainCount }
    let inputs = app.safariBlockerInputs
    return (blocker.listInfo?.count(for: inputs.categories) ?? 0) + inputs.ownSites.count
  }

  // MARK: Intents

  /// Reads the list's version and, when the switch was never read in this app run, the switch.
  func load() async {
    await blocker.loadListInfo()
    if blocker.state == nil { await app.checkSafariBlocker() }
  }

  /// The row's button.
  func act() async {
    guard let action, !isBusy else { return }
    switch action {
    case .setUp: startSetup()
    case .openSettings: await openSettings()
    case .tryAgain: await tryAgain()
    case .testNow: await testNow()
    }
  }

  /// "Set up": the sheet, just in time (never during onboarding).
  func startSetup() {
    notice = nil
    setupPhase = .intro
    isSetupPresented = true
  }

  /// "Open Safari settings" (setup and repair). Too soon after the last call, or Settings did not open: a plain
  /// line, and the button stays usable.
  func openSettings() async {
    switch await blocker.openSettings() {
    case .opened:
      notice = nil
      isAwaitingSettings = true
      settingsOpenedAt = app.env.safari.pacing.now
      // On fakes (Simulator, previews, tests) the switch flips at once and the app never leaves the screen, so the
      // return from Settings is played here. On the device `returnedFromSettings()` runs when the app is back.
      if app.env.safari.fake != nil { await settle() }
    case .wait:
      notice = .wait
    case .unavailable:
      notice = .settingsUnavailable
    }
  }

  /// The app is on screen again (`scenePhase == .active`): read the switch if the user was sent to Settings.
  func returnedFromSettings() async {
    guard isAwaitingSettings else { return }
    await settle()
  }

  /// "Try again": rebuild and reload, then read the switch (`AppModel.retrySafariBlocker`). In the setup sheet it
  /// repeats the load and the one check.
  func tryAgain() async {
    guard !isBusy else { return }
    if isSetupPresented, setupCanRetry {
      await finishSetup()
      return
    }
    isRetrying = true
    defer { isRetrying = false }
    notice = nil
    await app.retrySafariBlocker()
  }

  /// "Test now": only ever from the user's tap (here) or once right after setup (`finishSetup`).
  func testNow() async {
    guard !isBusy else { return }
    notice = nil
    _ = await runTest()
  }

  // MARK: Helpers

  private func settle() async {
    await app.checkSafariBlocker()
    guard isSetupPresented else {
      isAwaitingSettings = false
      return
    }
    switch blocker.state {
    case .on? where isSetupTestExpired:
      // Back long after the tap: set up, but the visible check does not run by itself any more (review L1). The
      // sheet closes; the row shows the state and offers "Test now".
      isAwaitingSettings = false
      isSetupPresented = false
    case .on?:
      await finishSetup()
    case .notSetUp?, .off?:
      // Still waiting: the user may go back to Settings by hand.
      setupPhase = .stillOff
    case .fault?, nil:
      isAwaitingSettings = false
      setupPhase = .notWorking
    }
  }

  /// The switch is on. Safari pulls the rule file by itself a few seconds later (plan 09 §9.1); the forced reload
  /// makes sure it has the list before the check, so a slow pull does not read as "not active".
  private func finishSetup() async {
    isAwaitingSettings = false
    setupPhase = .checking
    await app.retrySafariBlocker()
    guard blocker.state == .on, blocker.reloadFault == nil else {
      setupPhase = .notWorking
      return
    }
    // Review L1: give Safari the few seconds it takes to load the list, and check once more if the test page still
    // opened (Safari may still have been loading).
    let pacing = app.env.safari.pacing
    await pacing.sleep(seconds: Self.setupTestDelay)
    var result = await runTest()
    if result == .rulesNotActive {
      await pacing.sleep(seconds: Self.setupTestDelay)
      result = await runTest()
    }
    setupPhase = .done(result)
  }

  /// The check after setup is only run within `setupTestWindow` of the tap on "Open Safari settings".
  private var isSetupTestExpired: Bool {
    guard let settingsOpenedAt else { return true }
    let elapsed = app.env.safari.pacing.now.timeIntervalSince(settingsOpenedAt)
    return elapsed < 0 || elapsed > Self.setupTestWindow
  }

  /// The loads, the result into the store, then one more read of the switch (`checkSafariBlocker`). When only the
  /// extension's fallback is active (review H2), the rules are reloaded once ("Try again" without the tap).
  private func runTest() async -> SafariBlockerTestResult {
    isTesting = true
    defer { isTesting = false }
    let probe = await app.env.safari.probe.run()
    let result = blocker.recordTest(probe)
    if probe.isBackupOnly {
      await app.retrySafariBlocker()
    } else {
      await app.checkSafariBlocker()
    }
    return result
  }

  private func endSetup() {
    isAwaitingSettings = false
    settingsOpenedAt = nil
    setupPhase = .intro
    notice = nil
  }
}

#if DEBUG
  extension SafariListStore {
    /// Previews: a setup step, a notice or a running tap without any adapter call.
    func debugSeed(
      setupPhase: SetupPhase = .intro, notice: Notice? = nil, isTesting: Bool = false
    ) {
      self.setupPhase = setupPhase
      self.notice = notice
      self.isTesting = isTesting
    }
  }
#endif
