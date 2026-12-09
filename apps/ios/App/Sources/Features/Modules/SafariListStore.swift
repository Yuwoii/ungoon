import Foundation
import Observation
import UngoonCore

/// M9 · "Safari list" section and its setup sheet (Step 7, note 09 §6.4, §3, §7.2). Reads `AppModel.safariBlocker`;
/// every decision comes from UngoonCore (status from `SafariBlockerTamperClassifier`, test reading from
/// `SafariBlockerTestResult`). The section is the same in every web module (one extension for everything).
///
/// Copy rules: honest about the limits (Safari only; the private-tab, profile and per-site switches cannot be seen,
/// owner decision 1, 2026-12-08); "Test now" shows Safari for about a second and runs only on a tap and once after
/// setup (owner decision 2); never a site, list entry or category in anything sent (D7).
@Observable
final class SafariListStore {
  /// The status row's action.
  enum Action: Equatable {
    /// Not set up: the setup sheet.
    case setUp
    /// Switched off in Settings: the same sheet ("Turn back on").
    case turnBackOn
    /// Not working: rebuild + reload, re-read.
    case tryAgain
  }

  /// Setup sheet: the line under the button after a tap.
  enum SettingsMessage: Equatable {
    case wait
    case unavailable
  }

  let app: AppModel
  var isSetupPresented = false {
    didSet {
      if isSetupPresented, !oldValue { settingsMessage = nil }
    }
  }
  private(set) var settingsMessage: SettingsMessage?
  private(set) var isOpeningSettings = false

  init(app: AppModel) { self.app = app }

  var safari: SafariBlockerController { app.safariBlocker }
  var status: SafariBlockerStatus { safari.status }

  // MARK: Status row

  /// "Safari list (~47,000 sites)"; without a manifest just "Safari list".
  var title: String {
    guard let summary = safari.listSummary else { return String(localized: "Safari list") }
    return String(localized: "Safari list (~\(summary.approximateCount) sites)")
  }

  /// Off · Not set up · On · Switched off in Settings · Not working (§6.4).
  var statusText: String {
    switch status {
    case .off: String(localized: "Off")
    case .notSetUp: String(localized: "Not set up")
    case .on: String(localized: "On")
    case .switchedOff: String(localized: "Switched off in Settings")
    case .notWorking: String(localized: "Not working")
    }
  }

  /// Red only for faults and the switch-off (§2.2), amber while not set up, none otherwise.
  var bannerKind: StatusBannerKind? {
    switch status {
    case .switchedOff, .notWorking: .error
    case .notSetUp: .warning
    case .off, .on: nil
    }
  }

  /// One line under the row.
  var statusDetail: String {
    switch status {
    case .off:
      String(localized: "Not in use: no filter and no own site is on.")
    case .notSetUp:
      String(
        localized:
          "Turn on Ungoon Web Blocker in Safari's settings to block the sites on this list in Safari."
      )
    case .on:
      String(localized: "Blocks the sites on this list and your own sites in Safari.")
    case .switchedOff:
      app.hasPartner
        ? String(
          localized:
            "The switch in Safari's settings is off, so the list does not block. Your partner was told."
        )
        : String(localized: "The switch in Safari's settings is off, so the list does not block.")
    case .notWorking(.stateCallFailed):
      String(localized: "\(AppBrand.name) can't check Safari's switch right now.")
    case .notWorking:
      String(localized: "The list could not be loaded into Safari.")
    }
  }

  var action: Action? {
    switch status {
    case .notSetUp: .setUp
    case .switchedOff: .turnBackOn
    case .notWorking: .tryAgain
    case .off, .on: nil
    }
  }

  var actionTitle: String? {
    switch action {
    case .setUp?: String(localized: "Set up")
    case .turnBackOn?: String(localized: "Turn back on")
    case .tryAgain?: String(localized: "Try again")
    case nil: nil
    }
  }

  /// §3 / §6.4: the limits, in one short block (owner decision 1).
  var limitsText: String {
    String(
      localized:
        "Works in Safari. Not in Chrome or other browsers, and not inside other apps. Safari lets you switch it off for one site, for private tabs or for one profile; \(AppBrand.name) can't see that."
    )
  }

  /// "List of 9 Dec 2026. Updates come with app updates." (like WB-3).
  var versionText: String? {
    guard let summary = safari.listSummary else { return nil }
    let day = summary.day(in: app.calendar).map { Fmt.day($0, app.calendar) } ?? summary.date
    return String(localized: "List of \(day). Updates come with app updates.")
  }

  // MARK: Test now (§6.4)

  /// Only while the switch reads on: the test can then tell whether the rules are really loaded (§9.1).
  var canTest: Bool { status == .on && !safari.isTesting }
  var isTesting: Bool { safari.isTesting }
  var testButtonTitle: String { String(localized: "Test now") }
  var testHint: String { String(localized: "Shows a Safari page for about a second.") }

  var testResultText: String? {
    if safari.isTesting { return String(localized: "Testing…") }
    switch safari.lastTest {
    case .blocking?: return String(localized: "Test passed: Safari blocked the test page.")
    case .notBlocking?:
      return String(
        localized: "Test failed: Safari opened the test page. Check that Ungoon Web Blocker is on.")
    case .backupOnly?:
      // Review H2: the fallback canary was blocked, the full list's was not; the controller already reloaded.
      return String(
        localized:
          "Test failed: Safari only has the backup rules, so no sites are blocked yet. The list was loaded again. Test again in a few seconds."
      )
    case .unknown?: return String(localized: "No result. Check your connection and try again.")
    case nil: return nil
    }
  }

  // MARK: Setup sheet

  var setupTitle: String { String(localized: "Turn on the Safari list") }
  var setupLines: [String] {
    [
      String(
        localized:
          "Safari blocks the sites on the list once you allow \(AppBrand.name)'s extension."),
      String(
        localized: "Turn on Allow Extension, and Allow in Private Browsing. Then come back here."),
    ]
  }
  var openSettingsTitle: String { String(localized: "Open Safari settings") }

  var settingsMessageText: String? {
    switch settingsMessage {
    case .wait?: String(localized: "Wait a few seconds, then try again.")
    case .unavailable?: String(localized: "Settings could not be opened. Try again in a moment.")
    case nil: nil
    }
  }

  // MARK: Intents

  func performAction() async {
    switch action {
    case .setUp?, .turnBackOn?: isSetupPresented = true
    case .tryAgain?: await safari.retry()
    case nil: break
    }
  }

  /// "Open Safari settings": a rate-limited call (§9.1) says "wait" instead of doing nothing. On success the sheet
  /// closes; the next foreground re-reads the switch and runs "Test now" once if it is on.
  func openSettings() async {
    guard !isOpeningSettings else { return }
    isOpeningSettings = true
    defer { isOpeningSettings = false }
    switch await safari.openSettings() {
    case .opened:
      settingsMessage = nil
      isSetupPresented = false
    case .wait:
      settingsMessage = .wait
    case .unavailable:
      settingsMessage = .unavailable
    }
  }

  func runTest() async { await safari.runTest() }
}
