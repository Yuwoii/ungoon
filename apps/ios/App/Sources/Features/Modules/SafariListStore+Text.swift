import Foundation
import UngoonCore

// The Safari list's words (plan 09 §3, §6.4, §7.2). Every sentence is about the list as a whole: none names a
// site, a list or a category, so the same words are safe next to partner texts (D7).
extension SafariListStore {
  /// "Safari list (~46,000 sites)"; plain "Safari list" while the list holds nothing.
  var title: String {
    let count = siteCount
    if count == 1 { return String(localized: "Safari list (1 site)") }
    guard count > 0, status != .off else { return String(localized: "Safari list") }
    return String(localized: "Safari list (\(SafariListText.count(count)) sites)")
  }

  /// Off · Not set up · On · Switched off in Settings · Not working.
  var statusText: String {
    switch status {
    case .off?: String(localized: "Off")
    case .notSetUp?: String(localized: "Not set up")
    case .on?: String(localized: "On")
    case .switchedOff?: String(localized: "Switched off in Settings")
    case .notWorking?: String(localized: "Not working")
    case nil: String(localized: "Checking…")
    }
  }

  /// Amber for "you need to do something", red only for the fault (wireframes §2.2).
  var statusTone: StatusTone {
    switch status {
    case .on?: .ok
    case .notSetUp?, .switchedOff?: .warn
    case .notWorking?: .fault
    case .off?, nil: .neutral
    }
  }

  var statusSymbol: String {
    switch status {
    case .on?: "checkmark.circle.fill"
    case .notSetUp?, .switchedOff?: "exclamationmark.triangle.fill"
    case .notWorking?: "xmark.octagon.fill"
    case .off?, nil: "minus.circle"
    }
  }

  /// One sentence under the row: what the state means for the user.
  var detail: String? {
    switch status {
    case .off?:
      String(localized: "Nothing is on the Safari list right now.")
    case .notSetUp?:
      String(
        localized: "Safari needs you to switch the list on once. Until then it blocks nothing.")
    case .on?:
      String(localized: "Safari refuses the listed sites and shows its own error page.")
    case .switchedOff?:
      switchedOffDetail
    case .notWorking?:
      String(localized: "Safari did not load the list, so it may block nothing.")
    case nil:
      nil
    }
  }

  /// The partner sentence only when the partner really was told: a switch that went off while nothing was on the
  /// list is never reported (`SafariBlockerCoordinator.isSwitchOffReported`).
  private var switchedOffDetail: String {
    guard app.hasPartner, blocker.isSwitchOffReported else {
      return String(localized: "The listed sites open in Safari again.")
    }
    return String(
      localized: "The listed sites open in Safari again. Your partner was told that it is off.")
  }

  /// The row's one button: Set up / Open Safari settings / Try again / Test now.
  var actionTitle: String? {
    switch action {
    case .setUp?: String(localized: "Set up")
    case .openSettings?: SafariListText.openSettings
    case .tryAgain?: String(localized: "Try again")
    case .testNow?: String(localized: "Test now")
    case nil: nil
    }
  }

  /// WB-7 (build 8): M9's Safari section always has "Open Safari extension settings", in every state (also "On"),
  /// through the same paced path as the setup (`openSettings()`). Not repeated when it already is the row's button
  /// ("Switched off in Settings"). Too soon after the last call, the `.wait` line says to try again in a few seconds.
  var extensionSettingsTitle: String? {
    action == .openSettings ? nil : String(localized: "Open Safari extension settings")
  }

  /// "Set up" and the repair are the next step; "Try again" and "Test now" are offers.
  var isActionPrimary: Bool { action == .setUp || action == .openSettings }

  var isBusy: Bool { isRetrying || isTesting }

  /// While a tap runs: what the app is doing. The test line says that Safari will show (it is never silent).
  var busyText: String? {
    if isTesting { return SafariListText.checking }
    if isRetrying || blocker.isSyncing { return String(localized: "Loading the list into Safari…") }
    return nil
  }

  // MARK: Test result

  /// The last "Test now" of this app run, in plain words; nil when none ran (or new rules were loaded since).
  /// It is shown only while it still agrees with the row: an old "It works." under "Switched off in Settings" or
  /// "Not working" would contradict it.
  var testResult: SafariBlockerTestResult? {
    switch (status, blocker.lastTest) {
    case (.on?, let result?): result
    case (.notWorking?, .rulesNotActive?): .rulesNotActive
    default: nil
    }
  }

  var testResultKind: StatusBannerKind {
    switch testResult {
    case .working?: .success
    case .rulesNotActive?: .error
    case .inconclusive?, nil: .info
    }
  }

  var testResultTitle: String? {
    switch testResult {
    case .working?: String(localized: "It works.")
    case .rulesNotActive?: String(localized: "The list is not active.")
    case .inconclusive?: String(localized: "Could not check.")
    case nil: nil
    }
  }

  var testResultMessage: String? {
    switch testResult {
    case .working?: String(localized: "Safari blocked the test page.")
    case .rulesNotActive?:
      String(localized: "Safari opened the test page. Tap “Try again” to load the list again.")
    case .inconclusive?:
      String(localized: "The test page gave no answer. Check your connection and test again.")
    case nil: nil
    }
  }

  // MARK: Notice

  var noticeText: String? {
    switch notice {
    case .wait?:
      String(localized: "Safari settings were just opened. Wait a few seconds, then tap again.")
    case .settingsUnavailable?:
      String(
        localized:
          """
          Settings did not open. Go to Settings › Apps › Safari › Extensions › \
          \(SafariListText.extensionName).
          """
      )
    case nil: nil
    }
  }

  // MARK: Limits (plan 09 §3, §6.4)

  /// The limits block, word for word from the plan.
  var limitsText: String {
    String(
      localized:
        """
        Works in Safari. Not in Chrome or other browsers, and not inside other apps. Safari lets you switch it \
        off for one site, for private tabs or for one profile; \(AppBrand.name) can't see that.
        """
    )
  }

  /// What the partner hears, so nobody expects more (plan 09 §7.2). nil without a partner.
  var partnerText: String? {
    guard app.hasPartner else { return nil }
    return String(
      localized:
        """
        Your partner is told only when the main switch in Settings is turned off. Never which sites are \
        listed.
        """
    )
  }

  /// "List v1 · 9 Dec 2026. Updates come with app updates." (like WB-3); the plain update line when the bundled
  /// lists could not be read (no invented version).
  var listLine: String {
    let updates = String(localized: "Updates come with app updates.")
    guard let info = blocker.listInfo, info.version > 0 else { return updates }
    let date = info.day.map { Fmt.day($0, app.calendar) } ?? info.date
    return String(localized: "List v\(info.version) · \(date). Updates come with app updates.")
  }

  // MARK: Setup sheet

  var setupTitle: String { String(localized: "Block listed sites in Safari") }

  /// The sheet's two lines.
  var setupLines: [String] {
    let count = siteCount
    let first =
      count > 1
      ? String(
        localized:
          """
          \(AppBrand.name) gives Safari a list of \(SafariListText.count(count)) sites. Safari then \
          refuses to open them.
          """
      )
      : String(
        localized:
          "\(AppBrand.name) gives Safari a list of sites. Safari then refuses to open them.")
    // Own sites are part of the list and are in the normal iPhone backup (brief D7): "never sent", never "stays on
    // this phone".
    let second = String(
      localized:
        """
        The list is never sent to \(AppBrand.name). \(AppBrand.name) never learns which sites you visit.
        """)
    return [first, second]
  }

  /// Under the button: what to do in Settings.
  var setupSteps: String {
    String(
      localized:
        "In Settings, turn on “Allow Extension”, then “Allow in Private Browsing”. Then come back here."
    )
  }

  var setupStillOffTitle: String { String(localized: "Still off.") }
  var setupStillOffMessage: String {
    String(localized: "Turn on “Allow Extension” in Settings, then come back here.")
  }

  var setupDoneKind: StatusBannerKind {
    switch setupPhase {
    case .done(.working): .success
    case .done(.rulesNotActive), .notWorking: .error
    case .done(.inconclusive), .intro, .stillOff, .checking: .info
    }
  }

  var setupDoneTitle: String {
    switch setupPhase {
    case .done(.rulesNotActive), .notWorking:
      String(localized: "The Safari list is not working yet.")
    default: String(localized: "The Safari list is on.")
    }
  }

  var setupDoneMessage: String? {
    switch setupPhase {
    case .done(.working): String(localized: "Checked: Safari blocked the test page.")
    case .done(.rulesNotActive):
      String(localized: "Safari opened the test page. Tap “Try again” to load the list again.")
    case .done(.inconclusive):
      String(
        localized: "The check gave no answer. You can run it later with “Test now”.")
    case .notWorking: String(localized: "Safari did not load the list, so it may block nothing.")
    case .intro, .stillOff, .checking: nil
    }
  }

  /// The setup can be repeated from the result step when the list did not load.
  var setupCanRetry: Bool {
    switch setupPhase {
    case .done(.rulesNotActive), .notWorking: true
    default: false
    }
  }
}

/// Words shared by the Safari list's row, sheet and module tip.
enum SafariListText {
  /// The name Safari's Extensions settings show (`CFBundleDisplayName` of the extension, project.screentime.yml).
  static let extensionName = "Loggout Web Blocker"

  static var openSettings: String { String(localized: "Open Safari settings") }

  /// Shown while "Test now" runs: the Safari sheet is announced, never a surprise.
  static var checking: String {
    String(localized: "Checking that Safari uses the list. Safari opens for a moment.")
  }

  /// The real count, rounded down to two leading digits with "~" ("~46,000", "~4,800"); exact below 100. Rounded
  /// down so the row never claims more sites than the list holds.
  static func count(_ count: Int, locale: Locale = .current) -> String {
    let rounded = roundedDown(count)
    let number = rounded.formatted(.number.locale(locale))
    return rounded == count ? number : "~\(number)"
  }

  static func roundedDown(_ count: Int) -> Int {
    guard count >= 100 else { return max(0, count) }
    var unit = 1
    while count / unit >= 100 { unit *= 10 }
    return count / unit * unit
  }
}
