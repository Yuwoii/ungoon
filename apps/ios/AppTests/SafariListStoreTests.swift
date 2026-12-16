import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Step 7, the Safari blocker screens (plan 09 §6.4, §7.2, §10): the M9 "Safari list" row in every state from the
/// fake content blocker, the setup sheet, the Settings rate limit, "Test now" and the M2 entry points. Everything
/// runs on `SafariFixture` (five reserved example sites, never the bundled 46,000).
@MainActor
@Suite("Safari list row, setup sheet and Test now (SafariListStore)")
struct SafariListStoreTests {
  // MARK: The row in every state

  @Test("Off: no list is wanted, so the row is plain and offers nothing")
  func rowOff() async {
    let screen = await SafariListScreen.make(modules: [SafariFixture.module(.social)])
    #expect(screen.store.status == .off)
    #expect(screen.store.title == "Safari list")
    #expect(screen.store.statusText == "Off")
    #expect(screen.store.actionTitle == nil)
    #expect(screen.store.detail == "Nothing is on the Safari list right now.")
  }

  @Test("Not set up: the real count in the title and \"Set up\"")
  func rowNotSetUp() async {
    let screen = await SafariListScreen.make()
    #expect(screen.store.status == .notSetUp)
    // The sample gambling list holds three sites: the count is what the rules really hold.
    #expect(screen.store.siteCount == 3)
    #expect(screen.store.title == "Safari list (3 sites)")
    #expect(screen.store.statusText == "Not set up")
    #expect(screen.store.actionTitle == "Set up")
    #expect(screen.store.isActionPrimary)
    // Nothing was ever on, so nobody was told.
    #expect(screen.fixture.webBlockerOffReports.isEmpty)
  }

  @Test("On: \"Test now\" is offered, and no test has run by itself")
  func rowOn() async {
    let screen = await SafariListScreen.make(state: .on)
    #expect(screen.store.status == .on)
    #expect(screen.store.statusText == "On")
    #expect(screen.store.actionTitle == "Test now")
    #expect(!screen.store.isActionPrimary)
    #expect(screen.store.testResultTitle == nil)
    // Never silently: launch, foreground and opening the screen run no test (owner decision 2, 2026-12-08).
    #expect(screen.probe.runCount == 0)
  }

  @Test("Switched off in Settings: repair button, and the user is told that the partner knows")
  func rowSwitchedOff() async {
    let screen = await SafariListScreen.make(state: .on)
    await screen.fixture.safari.setSwitch(on: false)
    await screen.fixture.model.checkSafariBlocker()
    #expect(screen.store.status == .switchedOff)
    #expect(screen.store.statusText == "Switched off in Settings")
    #expect(screen.store.actionTitle == "Open Safari settings")
    #expect(
      screen.store.detail
        == "The listed sites open in Safari again. Your partner was told that it is off.")
    #expect(screen.fixture.webBlockerOffReports.count == 1)

    // Without a partner nobody was told, and the row does not say so.
    let solo = await SafariListScreen.make(state: .on, paired: false)
    await solo.fixture.safari.setSwitch(on: false)
    await solo.fixture.model.checkSafariBlocker()
    #expect(solo.store.status == .switchedOff)
    #expect(solo.store.detail == "The listed sites open in Safari again.")
    #expect(solo.store.partnerText == nil)
  }

  @Test("Switched off → \"Open Safari settings\" → back on: the row reads On again, with no test")
  func repairFromSwitchedOff() async {
    let screen = await SafariListScreen.make(state: .on)
    await screen.fixture.safari.setSwitch(on: false)
    await screen.fixture.model.checkSafariBlocker()
    await screen.fixture.safari.setSwitchOnWhenSettingsOpen(true)
    await screen.store.act()
    #expect(screen.store.status == .on)
    #expect(!screen.store.isSetupPresented)
    // The one automatic test belongs to the setup sheet only.
    #expect(screen.probe.runCount == 0)
  }

  @Test("Not working: a reload that keeps failing shows \"Try again\"; the partner is not told")
  func rowNotWorking() async {
    let screen = await SafariListScreen.make(state: .on)
    await screen.fixture.safari.failNextApply(.reloadFailed, times: 2)
    await screen.fixture.model.retrySafariBlocker()
    #expect(screen.store.status == .notWorking)
    #expect(screen.store.statusText == "Not working")
    #expect(screen.store.actionTitle == "Try again")
    #expect(screen.store.detail == "Safari did not load the list, so it may block nothing.")
    #expect(screen.fixture.webBlockerOffReports.isEmpty)

    await screen.store.act()
    #expect(screen.store.status == .on)
    #expect(!screen.store.isBusy)
  }

  @Test(
    "Every preview state shows its row",
    arguments: [
      (PreviewData.SafariListState.checking, "Checking…", String?.none),
      (.off, "Off", nil),
      (.notSetUp, "Not set up", "Set up"),
      (.on, "On", "Test now"),
      (.switchedOff, "Switched off in Settings", "Open Safari settings"),
      (.notWorking, "Not working", "Try again"),
      (.testWorking, "On", "Test now"),
      (.testNotActive, "Not working", "Try again"),
      (.testInconclusive, "On", "Test now"),
      (.wait, "Not set up", "Set up"),
      (.settingsUnavailable, "Not set up", "Set up"),
    ])
  func previewStates(state: PreviewData.SafariListState, text: String, action: String?) async {
    let store = PreviewData.safariListStore(state)
    await store.load()
    #expect(store.statusText == text)
    #expect(store.actionTitle == action)
    // Porn and Gambling are on: 41,346 + 4,817 sites, shown rounded down ("~46,000" in a US locale; the digit
    // grouping follows the phone's region).
    #expect(store.siteCount == 46_163)
    let rounded = SafariListText.count(46_163)
    #expect(rounded.hasPrefix("~46") && rounded.hasSuffix("000"))
    #expect(store.title == (state == .off ? "Safari list" : "Safari list (\(rounded) sites)"))
    #expect(store.listLine.hasPrefix("List v1 · "))
    #expect(store.listLine.hasSuffix("Updates come with app updates."))
  }

  @Test("The count is rounded down to two leading digits, exact below 100")
  func roundedCount() {
    let english = Locale(identifier: "en_US")
    #expect(SafariListText.count(46_163, locale: english) == "~46,000")
    #expect(SafariListText.count(4_817, locale: english) == "~4,800")
    #expect(SafariListText.count(41_346, locale: english) == "~41,000")
    #expect(SafariListText.count(46_000, locale: english) == "46,000")
    #expect(SafariListText.count(101, locale: english) == "~100")
    #expect(SafariListText.count(100, locale: english) == "100")
    #expect(SafariListText.count(99, locale: english) == "99")
    #expect(SafariListText.count(5, locale: english) == "5")
    #expect(SafariListText.count(46_163, locale: Locale(identifier: "de_DE")) == "~46.000")
    // Never more than the list holds.
    for count in [1, 99, 100, 999, 1_000, 4_817, 46_163, 149_999] {
      #expect(SafariListText.roundedDown(count) <= count)
    }
  }

  @Test("The limits block is the plan's sentence, with the partner line only while paired")
  func limitsBlock() async {
    let screen = await SafariListScreen.make(state: .on)
    #expect(
      screen.store.limitsText
        == "Works in Safari. Not in Chrome or other browsers, and not inside other apps. "
        + "Safari lets you switch it off for one site, for private tabs or for one profile; "
        + "\(AppBrand.name) can't see that.")
    #expect(
      screen.store.partnerText
        == "Your partner is told only when the main switch in Settings is turned off. "
        + "Never which sites are listed.")
    #expect(screen.store.listLine.hasPrefix("List v1 · "))
  }

  // MARK: Setup sheet

  @Test("Set up → Open Safari settings → on: the list is loaded and checked once, in that order")
  func setupHappyPath() async {
    let screen = await SafariListScreen.make()
    await screen.store.act()
    #expect(screen.store.isSetupPresented)
    #expect(screen.store.setupPhase == .intro)
    #expect(screen.store.setupLines.count == 2)
    #expect(
      screen.store.setupSteps
        == "In Settings, turn on “Allow Extension”, then “Allow in Private Browsing”. "
        + "Then come back here.")

    await screen.fixture.safari.setSwitchOnWhenSettingsOpen(true)
    let appliesBefore = await screen.fixture.safari.applyCallCount
    await screen.store.openSettings()
    #expect(await screen.fixture.safari.openSettingsCallCount == 1)
    #expect(screen.store.setupPhase == .done(.working))
    #expect(screen.store.setupDoneTitle == "The Safari list is on.")
    #expect(screen.store.setupDoneMessage == "Checked: Safari blocked the test page.")
    #expect(!screen.store.setupCanRetry)
    // The forced reload ran before the check, so Safari held the list when it was tested.
    #expect(await screen.fixture.safari.applyCallCount > appliesBefore)
    #expect(await screen.fixture.safari.loadedRules == SafariFixture.rules([.gambling]))
    #expect(screen.probe.runCount == 1)
    #expect(screen.store.status == .on)

    // Closing the sheet ends the flow; nothing runs again.
    screen.store.isSetupPresented = false
    #expect(screen.store.setupPhase == .intro)
    await screen.store.returnedFromSettings()
    #expect(screen.probe.runCount == 1)
  }

  @Test("Back from Settings with the switch still off: \"Still off.\", then on at the next return")
  func setupStillOff() async {
    let screen = await SafariListScreen.make()
    screen.store.startSetup()
    await screen.store.openSettings()
    #expect(screen.store.setupPhase == .stillOff)
    #expect(screen.store.setupStillOffTitle == "Still off.")
    #expect(screen.probe.runCount == 0)

    await screen.fixture.safari.setSwitch(on: true)
    await screen.store.returnedFromSettings()
    #expect(screen.store.setupPhase == .done(.working))
    #expect(screen.probe.runCount == 1)
  }

  @Test("On a device the switch is read when the app comes back, not right after the tap")
  func setupLikeDevice() async {
    let screen = await SafariListScreen.make(likeDevice: true)
    screen.store.startSetup()
    // A return that no tap asked for reads nothing.
    let reads = await screen.fixture.safari.stateCallCount
    await screen.store.returnedFromSettings()
    #expect(await screen.fixture.safari.stateCallCount == reads)

    await screen.store.openSettings()
    #expect(screen.store.setupPhase == .intro)
    #expect(screen.probe.runCount == 0)

    await screen.fixture.safari.setSwitch(on: true)
    await screen.store.returnedFromSettings()
    #expect(screen.store.setupPhase == .done(.working))
    #expect(screen.probe.runCount == 1)
  }

  @Test("Check after setup: waits for Safari to load the list, then checks once (review L1)")
  func setupCheckWaitsForSafari() async {
    let screen = await SafariListScreen.make()
    screen.store.startSetup()
    await screen.fixture.safari.setSwitchOnWhenSettingsOpen(true)
    await screen.store.openSettings()
    #expect(screen.store.setupPhase == .done(.working))
    #expect(screen.probe.runCount == 1)
    #expect(screen.fixture.pacing.sleeps.contains(SafariListStore.setupTestDelay))
  }

  @Test(
    "Check after setup: the test page still opened → one more check after a pause, then the answer")
  func setupCheckRetriesOnce() async {
    let screen = await SafariListScreen.make()
    screen.store.startSetup()
    screen.probe.scripted = SafariBlockerProbe(canary: .loaded, control: .loaded)
    await screen.fixture.safari.setSwitchOnWhenSettingsOpen(true)
    let sleeps = screen.fixture.pacing.sleeps.count
    await screen.store.openSettings()
    #expect(screen.probe.runCount == 2, "one retry, never more")
    #expect(screen.store.setupPhase == .done(.rulesNotActive))
    #expect(
      screen.fixture.pacing.sleeps.dropFirst(sleeps).filter { $0 == SafariListStore.setupTestDelay }
        .count == 2)
  }

  @Test(
    "Back from Settings more than 10 minutes later: no check runs by itself, the heartbeat never waits for it"
  )
  func setupCheckExpires() async {
    let screen = await SafariListScreen.make(likeDevice: true)
    screen.store.startSetup()
    await screen.store.openSettings()
    await screen.fixture.safari.setSwitch(on: true)
    // The app's own foreground (heartbeat included) never runs the visible check.
    let heartbeats = screen.fixture.partner.sentHeartbeats.count
    await screen.fixture.model.refresh()
    #expect(screen.fixture.partner.sentHeartbeats.count == heartbeats + 1)
    #expect(screen.probe.runCount == 0)

    screen.fixture.pacing.advance(by: SafariListStore.setupTestWindow + 1)
    await screen.store.returnedFromSettings()
    #expect(screen.probe.runCount == 0, "the visible check never runs unprompted later")
    #expect(!screen.store.isSetupPresented)
    #expect(screen.store.status == .on)
    #expect(screen.store.actionTitle == "Test now")
    await screen.store.returnedFromSettings()
    #expect(screen.probe.runCount == 0)

    // Within the window it still runs.
    let fresh = await SafariListScreen.make(likeDevice: true)
    fresh.store.startSetup()
    await fresh.store.openSettings()
    await fresh.fixture.safari.setSwitch(on: true)
    fresh.fixture.pacing.advance(by: SafariListStore.setupTestWindow - 60)
    await fresh.store.returnedFromSettings()
    #expect(fresh.probe.runCount == 1)
    #expect(fresh.store.setupPhase == .done(.working))
  }

  @Test("Setup with a list that does not load: \"not working yet\" and \"Try again\" in the sheet")
  func setupNotWorking() async {
    let screen = await SafariListScreen.make()
    screen.store.startSetup()
    await screen.fixture.safari.setSwitchOnWhenSettingsOpen(true)
    await screen.fixture.safari.failNextApply(.reloadFailed, times: 2)
    await screen.store.openSettings()
    #expect(screen.store.setupPhase == .notWorking)
    #expect(screen.store.setupDoneTitle == "The Safari list is not working yet.")
    #expect(screen.store.setupCanRetry)
    #expect(screen.probe.runCount == 0)

    await screen.store.tryAgain()
    #expect(screen.store.setupPhase == .done(.working))
    #expect(screen.probe.runCount == 1)
  }

  @Test("Setup while offline: on, but the check gave no answer")
  func setupInconclusive() async {
    let screen = await SafariListScreen.make()
    screen.store.startSetup()
    screen.probe.isOnline = false
    await screen.fixture.safari.setSwitchOnWhenSettingsOpen(true)
    await screen.store.openSettings()
    #expect(screen.store.setupPhase == .done(.inconclusive))
    #expect(screen.store.setupDoneTitle == "The Safari list is on.")
    #expect(
      screen.store.setupDoneMessage
        == "The check gave no answer. You can run it later with “Test now”.")
    #expect(!screen.store.setupCanRetry)
  }

  @Test(
    "Every setup step has its preview",
    arguments: [
      SafariListStore.SetupPhase.intro, .stillOff, .checking, .done(.working),
      .done(.rulesNotActive), .done(.inconclusive), .notWorking,
    ])
  func setupPreviews(phase: SafariListStore.SetupPhase) {
    let store = PreviewData.safariSetupStore(phase)
    #expect(store.setupPhase == phase)
    #expect(!store.setupTitle.isEmpty)
    #expect(store.setupLines.first?.contains(SafariListText.count(46_163)) == true)
  }

  // MARK: Rate limit (plan 09 §9.1)

  @Test("A second tap within 15 s shows \"wait a few seconds\" and never calls the system")
  func rateLimitMessage() async {
    let screen = await SafariListScreen.make()
    screen.store.startSetup()
    await screen.store.openSettings()
    #expect(screen.store.notice == nil)
    #expect(await screen.fixture.safari.openSettingsCallCount == 1)

    screen.fixture.pacing.advance(by: 7)
    await screen.store.openSettings()
    #expect(screen.store.notice == .wait)
    #expect(
      screen.store.noticeText
        == "Safari settings were just opened. Wait a few seconds, then tap again.")
    #expect(await screen.fixture.safari.openSettingsCallCount == 1)

    // The button is never dead: after the wait it opens again and the line is gone.
    screen.fixture.pacing.advance(by: 9)
    await screen.store.openSettings()
    #expect(screen.store.notice == nil)
    #expect(await screen.fixture.safari.openSettingsCallCount == 2)
  }

  @Test("The system's own rate limit and a failed open are plain lines too")
  func settingsErrors() async {
    let screen = await SafariListScreen.make()
    await screen.fixture.safari.failNextOpenSettings(.settingsRateLimited)
    await screen.store.openSettings()
    #expect(screen.store.notice == .wait)

    screen.fixture.pacing.advance(by: 20)
    await screen.fixture.safari.failNextOpenSettings(.settingsUnavailable)
    await screen.store.openSettings()
    #expect(screen.store.notice == .settingsUnavailable)
    #expect(
      screen.store.noticeText
        == "Settings did not open. Go to Settings › Apps › Safari › Extensions › "
        + "Loggout Web Blocker.")
  }

  // MARK: "Test now"

  @Test("Test now, working: plain words, the row stays On, the switch is read again")
  func testNowWorking() async {
    let screen = await SafariListScreen.make(state: .on)
    let reads = await screen.fixture.safari.stateCallCount
    await screen.store.act()
    #expect(screen.probe.runCount == 1)
    #expect(screen.store.testResult == .working)
    #expect(screen.store.testResultTitle == "It works.")
    #expect(screen.store.testResultMessage == "Safari blocked the test page.")
    #expect(screen.store.testResultKind == .success)
    #expect(screen.store.status == .on)
    #expect(await screen.fixture.safari.stateCallCount == reads + 1)
    #expect(!screen.store.isBusy)
  }

  @Test("An old \"It works.\" is not shown once the list is switched off in Settings")
  func staleTestResultIsHidden() async {
    let screen = await SafariListScreen.make(state: .on)
    await screen.store.act()
    #expect(screen.store.testResultTitle == "It works.")
    await screen.fixture.safari.setSwitch(on: false)
    await screen.fixture.model.checkSafariBlocker()
    #expect(screen.store.status == .switchedOff)
    #expect(screen.store.testResult == nil)
    #expect(screen.store.testResultTitle == nil)
    #expect(screen.store.testResultMessage == nil)
  }

  @Test("Test now, rules not active: the row turns to Not working; Try again reloads and clears it")
  func testNowRulesNotActive() async {
    let screen = await SafariListScreen.make(state: .on)
    screen.probe.scripted = SafariBlockerProbe(canary: .loaded, control: .loaded)
    await screen.store.act()
    #expect(screen.store.testResult == .rulesNotActive)
    #expect(screen.store.testResultTitle == "The list is not active.")
    #expect(screen.store.testResultKind == .error)
    #expect(screen.store.status == .notWorking)
    #expect(screen.store.actionTitle == "Try again")
    // A fault is the user's to see; the partner is not told (plan 09 §7.2).
    #expect(screen.fixture.webBlockerOffReports.isEmpty)

    screen.probe.scripted = nil
    await screen.store.act()
    #expect(screen.store.testResult == nil)
    #expect(screen.store.status == .on)
  }

  @Test(
    "Test now sees only the extension's fallback (review H2): the list is reloaded once by itself")
  func testNowBackupOnlyReloads() async {
    let screen = await SafariListScreen.make(state: .on)
    let safari = screen.fixture.safari
    #expect(await safari.loadedRules == SafariFixture.rules([.gambling]))
    // Delete + reinstall: the switch stays on, Safari is left with the fallback.
    await safari.removeStoredRules()
    let applies = await safari.applyCallCount
    #expect(await safari.probe().isBackupOnly)
    await screen.store.testNow()
    #expect(screen.probe.runCount == 1)
    #expect(await safari.applyCallCount == applies + 1, "reloaded once")
    #expect(await safari.loadedRules == SafariFixture.rules([.gambling]))
    #expect(screen.store.status == .on)
    #expect(screen.fixture.webBlockerOffReports.isEmpty)
    await screen.store.testNow()
    #expect(screen.store.testResult == .working)
  }

  @Test("Test now offline: could not check, and the row does not change")
  func testNowInconclusive() async {
    let screen = await SafariListScreen.make(state: .on)
    screen.probe.isOnline = false
    await screen.store.testNow()
    #expect(screen.store.testResult == .inconclusive)
    #expect(screen.store.testResultTitle == "Could not check.")
    #expect(screen.store.testResultKind == .info)
    #expect(screen.store.status == .on)
  }
}
