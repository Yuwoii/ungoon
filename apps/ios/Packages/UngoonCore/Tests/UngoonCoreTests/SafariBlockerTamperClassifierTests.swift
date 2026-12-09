import Foundation
import Testing

@testable import UngoonCore

/// Plan 09 §7.2: the classifier truth table, one test per row, plus the rules the owner added on 2026-12-07/08
/// (Ungoon's own change, state-call error = fault, one alert per episode).
@Suite("Safari blocker tamper classifier (plan 09 §7.2)")
struct SafariBlockerTamperClassifierTests {
  typealias Classifier = SafariBlockerTamperClassifier

  /// The list is wanted, the switch was seen on while it was wanted, nothing is reported.
  static let armed = SafariBlockerMeta(
    expectedEnabled: true, everSeenOn: true, seenOnSinceExpected: true)
  /// `armed` after the partner was told about a switch-off.
  static let reported = SafariBlockerMeta(
    expectedEnabled: true, everSeenOn: true, seenOnSinceExpected: true, switchedOffReported: true)
  /// The list is wanted but the switch was never on.
  static let fresh = SafariBlockerMeta(expectedEnabled: true)

  // MARK: Row 1 — switched off in Settings (was on, Ungoon did not change it)

  @Test func row1_switchedOffInSettings_alertsPartnerAtOnce() {
    let result = Classifier.classify(state: .off, meta: Self.armed)
    #expect(result.decision == .alertPartnerSwitchedOff)
    #expect(result.decision.tellsPartner)
    #expect(result.state == .off)
    #expect(result.meta.switchedOffReported)
  }

  @Test func row1_switchedOff_isReportedOncePerEpisode() {
    let first = Classifier.classify(state: .off, meta: Self.armed)
    let second = Classifier.classify(state: .off, meta: first.meta)
    #expect(second.decision == .nothing)
    #expect(second.state == .off)
    #expect(second.meta == first.meta)
  }

  // MARK: Row 2 — fault (rules not loading, state call error)

  @Test(arguments: SafariBlockerFault.allCases)
  func row2_fault_isUserOnly_neverAPartnerAlert(fault: SafariBlockerFault) {
    for meta in [Self.armed, Self.reported, Self.fresh] {
      let result = Classifier.classify(state: .fault(fault), meta: meta)
      #expect(result.decision == .showFaultToUser(fault))
      #expect(!result.decision.tellsPartner)
      #expect(result.state == .fault(fault))
      // A fault opens no episode and closes none.
      #expect(result.meta == meta)
    }
  }

  @Test func row2_stateCallError_isAFault_notOff() {
    // The adapter maps a failed state call to a fault, even when the switch was on before.
    let state = SafariBlockerState.resolve(.unavailable, everSeenOn: true)
    #expect(state == .fault(.stateUnavailable))
    let result = Classifier.classify(state: state, meta: Self.armed)
    #expect(result.decision == .showFaultToUser(.stateUnavailable))
    #expect(!result.meta.switchedOffReported)
    #expect(
      Classifier.reportableState(result.state, meta: result.meta) == .fault(.stateUnavailable))
  }

  @Test func row2_faultWhileTheListIsNotWanted_showsNothing() {
    let meta = SafariBlockerMeta(expectedEnabled: false, everSeenOn: true)
    let result = Classifier.classify(state: .fault(.reloadFailed), meta: meta)
    #expect(result.decision == .nothing)
    #expect(result.meta == meta)
  }

  // Row 3 (service problem) has no decision in v1: the design has no Ungoon service (plan 09 §7.2).

  // MARK: Row 4 — back on after "switched off"

  @Test func row4_backOnAfterSwitchedOff_isRestored() {
    let result = Classifier.classify(state: .on, meta: Self.reported)
    #expect(result.decision == .notifyPartnerRestored)
    #expect(result.decision.tellsPartner)
    #expect(result.state == .on)
    #expect(!result.meta.switchedOffReported)
  }

  @Test func row4_onWithoutAnOpenEpisode_isNothing() {
    let result = Classifier.classify(state: .on, meta: Self.armed)
    #expect(result.decision == .nothing)
    #expect(result.meta == Self.armed)
  }

  @Test func row4_faultBetweenOffAndOn_keepsTheEpisodeOpenUntilOn() {
    let fault = Classifier.classify(state: .fault(.stateUnavailable), meta: Self.reported)
    #expect(fault.meta.switchedOffReported)
    let back = Classifier.classify(state: .on, meta: fault.meta)
    #expect(back.decision == .notifyPartnerRestored)
  }

  @Test func row4_secondSwitchOffAfterRestore_alertsAgain() {
    let restored = Classifier.classify(state: .on, meta: Self.reported)
    let again = Classifier.classify(state: .off, meta: restored.meta)
    #expect(again.decision == .alertPartnerSwitchedOff)
  }

  // MARK: Row 5 — never set up

  @Test func row5_neverSetUp_isNothing() {
    let result = Classifier.classify(state: .notSetUp, meta: Self.fresh)
    #expect(result.decision == .nothing)
    #expect(result.state == .notSetUp)
    #expect(result.meta == Self.fresh)
  }

  @Test func row5_offButNeverSeenOn_isNotSetUp_notSwitchedOff() {
    // A real adapter only reads "disabled"; without an earlier "on" that is "not set up".
    let result = Classifier.classify(state: .off, meta: Self.fresh)
    #expect(result.decision == .nothing)
    #expect(result.state == .notSetUp)
    #expect(!result.meta.switchedOffReported)
    #expect(SafariBlockerState.resolve(.disabled, everSeenOn: false) == .notSetUp)
    #expect(SafariBlockerState.resolve(.disabled, everSeenOn: true) == .off)
    #expect(SafariBlockerState.resolve(.enabled, everSeenOn: false) == .on)
  }

  @Test func row5_firstOn_recordsThatTheSwitchWasSeenOn() {
    let result = Classifier.classify(state: .on, meta: Self.fresh)
    #expect(result.decision == .nothing)
    #expect(result.meta.everSeenOn)
    #expect(result.meta.seenOnSinceExpected)
    // From now on a switch-off is a switch-off.
    #expect(
      Classifier.classify(state: .off, meta: result.meta).decision == .alertPartnerSwitchedOff)
  }

  // MARK: Ungoon's own change

  @Test func ownChange_ungoonTurnedTheListOff_isNothing() {
    // The user turned the last category off in the app (through the weakening gate); the app wrote
    // `expectedEnabled = false` first. The switch going off afterwards is no tamper.
    let meta = Self.armed.expecting(false)
    #expect(!meta.expectedEnabled)
    let result = Classifier.classify(state: .off, meta: meta)
    #expect(result.decision == .nothing)
    #expect(!result.meta.switchedOffReported)
  }

  @Test func row1b_listWantedAgainWhileTheSwitchIsOff_alertsThePartner() {
    // Owner decision 2026-12-09: switched off while Ungoon did not want the list, then a module that wants it is
    // turned on again: the switch was on before (setup done), so the partner is told at the next read.
    let unwanted = Self.armed.expecting(false)
    let wantedAgain = Classifier.classify(state: .off, meta: unwanted).meta.expecting(true)
    let result = Classifier.classify(state: .off, meta: wantedAgain)
    #expect(result.decision == .alertPartnerSwitchedOff)
    #expect(result.state == .off)
    #expect(result.meta.switchedOffReported)
    // Once per episode.
    #expect(Classifier.classify(state: .off, meta: result.meta).decision == .nothing)
  }

  @Test func row1b_switchOffNeedsNoOnSinceTheListBecameWanted() {
    // `seenOnSinceExpected` no longer arms the alert; `everSeenOn` does.
    let meta = SafariBlockerMeta(
      expectedEnabled: true, everSeenOn: true, seenOnSinceExpected: false)
    #expect(Classifier.classify(state: .off, meta: meta).decision == .alertPartnerSwitchedOff)
    // Never seen on (setup never completed): still "not set up", never an alert.
    #expect(Classifier.classify(state: .off, meta: Self.fresh).decision == .nothing)
  }

  @Test func row1b_faultWhenTheListIsWantedAgain_isUserOnly() {
    let wantedAgain = Self.armed.expecting(false).expecting(true)
    let result = Classifier.classify(state: .fault(.reloadFailed), meta: wantedAgain)
    #expect(result.decision == .showFaultToUser(.reloadFailed))
    #expect(!result.meta.switchedOffReported)
  }

  @Test func ownChange_listNoLongerWanted_endsAnOpenEpisodeQuietly() {
    #expect(Self.armed.expecting(true) == Self.armed)
    #expect(!Self.armed.expecting(false).seenOnSinceExpected)
    // Owner decision 2026-12-09 (Mac log question 5): the episode ends without a restore.
    let unwanted = Self.reported.expecting(false)
    #expect(!unwanted.switchedOffReported)
    #expect(Classifier.reportableState(.off, meta: unwanted) == .notSetUp)
    let back = Classifier.classify(state: .on, meta: unwanted)
    #expect(back.decision == .nothing)
    // "On" while the list is not wanted does not arm anything.
    #expect(!back.meta.seenOnSinceExpected)
  }

  // MARK: What the heartbeat may carry

  @Test func reportableState_isOffOnlyWhileAnEpisodeIsOpen() {
    #expect(Classifier.reportableState(.off, meta: Self.reported) == .off)
    // Ungoon's own change, never set up, not yet classified: never "off" (the server would alert the partner).
    #expect(Classifier.reportableState(.off, meta: Self.armed.expecting(false)) == .notSetUp)
    #expect(Classifier.reportableState(.off, meta: Self.fresh) == .notSetUp)
    #expect(Classifier.reportableState(.notSetUp, meta: Self.fresh) == .notSetUp)
    #expect(Classifier.reportableState(.on, meta: Self.armed) == .on)
    #expect(
      Classifier.reportableState(.fault(.reloadFailed), meta: Self.armed) == .fault(.reloadFailed))
  }

  @Test func reportableState_afterClassify_matchesTheDecision() {
    let result = Classifier.classify(state: .off, meta: Self.armed)
    #expect(Classifier.reportableState(result.state, meta: result.meta) == .off)
  }
}
