import Foundation
import Testing

@testable import UngoonCore

/// Plan 09 §6.4, §9.1: the Settings throttle, "Test now" and the M9 row.
@Suite("Safari blocker status (plan 09 §6.4, §9.1)")
struct SafariBlockerStatusTests {
  // MARK: Settings throttle (openExtensionsSettings needs >= 15 s between calls)

  @Test func settingsThrottle_allowsTheFirstOpen_thenNeeds15Seconds() {
    #expect(SafariBlockerSettingsThrottle.minimumInterval == 15)
    #expect(SafariBlockerSettingsThrottle.decision(lastOpenAt: nil, now: TS.now) == .open)
    let last = TS.now
    #expect(
      SafariBlockerSettingsThrottle.decision(lastOpenAt: last, now: last.addingTimeInterval(7))
        == .wait(seconds: 8))
    #expect(
      SafariBlockerSettingsThrottle.decision(lastOpenAt: last, now: last.addingTimeInterval(14.5))
        == .wait(seconds: 0.5))
    #expect(
      SafariBlockerSettingsThrottle.decision(lastOpenAt: last, now: last.addingTimeInterval(15))
        == .open)
    // A clock that went back cannot lock the button.
    #expect(
      SafariBlockerSettingsThrottle.decision(lastOpenAt: last, now: last.addingTimeInterval(-60))
        == .open)
  }

  @Test func settingsThrottle_readsTheMeta() {
    let meta = SafariBlockerMeta.initial.recordingSettingsOpen(at: TS.now)
    #expect(meta.lastSettingsOpenAt == TS.now)
    #expect(
      SafariBlockerSettingsThrottle.decision(meta: meta, now: TS.now.addingTimeInterval(1))
        == .wait(seconds: 14))
    #expect(SafariBlockerSettingsThrottle.decision(meta: .initial, now: TS.now) == .open)
  }

  // MARK: "Test now"

  @Test func testNow_canaryBlockedAndControlLoaded_isWorking() {
    #expect(SafariBlockerSelfTest.classify(canary: .blocked, control: .loaded) == .working)
  }

  @Test func testNow_canaryLoaded_meansTheRulesAreNotActive() {
    #expect(SafariBlockerSelfTest.classify(canary: .loaded, control: .loaded) == .rulesNotActive)
  }

  @Test(arguments: SafariBlockerProbeLoad.allCases)
  func testNow_controlFailed_isInconclusive(canary: SafariBlockerProbeLoad) {
    // Offline looks exactly like "blocked": without a control load nothing can be said.
    #expect(SafariBlockerSelfTest.classify(canary: canary, control: .blocked) == .inconclusive)
    #expect(SafariBlockerSelfTest.classify(canary: canary, control: .timedOut) == .inconclusive)
  }

  @Test func testNow_canaryTimedOut_isInconclusive() {
    // The hidden-view probe of the spike: every load timed out, on or off.
    #expect(SafariBlockerSelfTest.classify(canary: .timedOut, control: .loaded) == .inconclusive)
    #expect(SafariBlockerProbe(canary: .blocked, control: .loaded).result == .working)
  }

  @Test func testNow_fallbackCanaryIsLoadedOnlyWhenTheCanaryAndTheControlLoaded() {
    #expect(SafariBlockerSelfTest.needsFallbackLoad(canary: .loaded, control: .loaded))
    for canary in SafariBlockerProbeLoad.allCases {
      for control in SafariBlockerProbeLoad.allCases
      where !(canary == .loaded && control == .loaded) {
        #expect(!SafariBlockerSelfTest.needsFallbackLoad(canary: canary, control: control))
      }
    }
  }

  @Test func testNow_backupOnly_whenOnlyTheFallbackCanaryIsBlocked() {
    // Review H2: the full rules' canary opened, the fallback's canary was blocked.
    let backup = SafariBlockerProbe(canary: .loaded, control: .loaded, fallback: .blocked)
    #expect(backup.result == .rulesNotActive)
    #expect(backup.isBackupOnly)
    // Nothing loaded at all, or the fallback load gave no answer: not active, but not "backup only".
    #expect(!SafariBlockerProbe(canary: .loaded, control: .loaded, fallback: .loaded).isBackupOnly)
    #expect(
      !SafariBlockerProbe(canary: .loaded, control: .loaded, fallback: .timedOut).isBackupOnly)
    #expect(!SafariBlockerProbe(canary: .loaded, control: .loaded).isBackupOnly)
    // Full rules active: never "backup only", whatever a stray fallback load said.
    #expect(
      !SafariBlockerProbe(canary: .blocked, control: .loaded, fallback: .blocked).isBackupOnly)
    // Offline: inconclusive, never "backup only".
    #expect(
      !SafariBlockerProbe(canary: .blocked, control: .blocked, fallback: .blocked).isBackupOnly)
  }

  // MARK: M9 row

  @Test func row_isOffWhenUngoonDoesNotWantTheList_whateverSafariSays() {
    let states: [SafariBlockerState] = [.notSetUp, .on, .off, .fault(.reloadFailed)]
    for state in states {
      #expect(SafariBlockerRowStatus.resolve(state: state, expectedEnabled: false) == .off)
    }
  }

  @Test func row_followsTheStateWhenTheListIsWanted() {
    typealias Row = SafariBlockerRowStatus
    #expect(Row.resolve(state: .notSetUp, expectedEnabled: true) == .notSetUp)
    #expect(Row.resolve(state: .on, expectedEnabled: true) == .on)
    #expect(Row.resolve(state: .off, expectedEnabled: true) == .switchedOff)
    for fault in SafariBlockerFault.allCases {
      #expect(Row.resolve(state: .fault(fault), expectedEnabled: true) == .notWorking)
    }
    #expect(Row.allCases == [.off, .notSetUp, .on, .switchedOff, .notWorking])
  }

  @Test func row_reloadFaultOrFailedTest_isNotWorking_onlyWhileOn() {
    typealias Row = SafariBlockerRowStatus
    #expect(
      Row.resolve(state: .on, expectedEnabled: true, reloadFault: .reloadFailed) == .notWorking)
    #expect(
      Row.resolve(state: .on, expectedEnabled: true, lastTest: .rulesNotActive) == .notWorking)
    #expect(Row.resolve(state: .on, expectedEnabled: true, lastTest: .inconclusive) == .on)
    #expect(Row.resolve(state: .on, expectedEnabled: true, lastTest: .working) == .on)
    // The repair for these is the Settings switch, not "Try again".
    #expect(
      Row.resolve(state: .off, expectedEnabled: true, reloadFault: .reloadFailed) == .switchedOff)
    #expect(
      Row.resolve(state: .notSetUp, expectedEnabled: true, lastTest: .rulesNotActive) == .notSetUp)
  }

  @Test func row_actions() {
    #expect(SafariBlockerRowStatus.off.action == nil)
    #expect(SafariBlockerRowStatus.on.action == .testNow)
    #expect(SafariBlockerRowStatus.notSetUp.action == .setUp)
    #expect(SafariBlockerRowStatus.switchedOff.action == .openSettings)
    #expect(SafariBlockerRowStatus.notWorking.action == .tryAgain)
  }

  // MARK: Files

  @Test func fileNames_matchThePlan() {
    #expect(SafariBlockerFiles.extensionIdentifier == "ch.phish.ungoon.SafariBlocker")
    #expect(SafariBlockerFiles.folder == "blocker")
    #expect(SafariBlockerFiles.rulesFile == "rules.json")
    #expect(SafariBlockerFiles.rulesTempFile == "rules.json.tmp")
    #expect(SafariBlockerFiles.metaFile == "meta.json")
    #expect(SafariBlockerFiles.manifestFile == "manifest.json")
  }
}
