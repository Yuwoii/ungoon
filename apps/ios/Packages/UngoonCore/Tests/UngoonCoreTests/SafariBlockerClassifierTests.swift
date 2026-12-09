import Foundation
import Testing

@testable import UngoonCore

/// Note 09 §7.2 truth table, one test per row (+ the §10 extras).
@Suite("Step 7 §7.2 Safari blocker tamper classifier")
struct SafariBlockerClassifierTests {
  let wasOn = SafariBlockerRecord(lastKnown: .on)
  let alerted = SafariBlockerRecord(lastKnown: .off, partnerAlertOpen: true)

  func classify(
    _ record: SafariBlockerRecord, _ current: SafariBlockerState, expected: Bool = true
  ) -> SafariBlockerVerdict {
    SafariBlockerTamperClassifier.classify(
      record: record, current: current, expectedEnabled: expected)
  }

  // Row 1: switched off in Settings (was on, Ungoon did not change it) → repair + partner told at once.
  @Test func t72Row1SwitchedOffInSettingsTellsPartnerOnce() {
    let first = classify(wasOn, .off)
    #expect(first.status == .switchedOff)
    #expect(first.partner == .switchedOff)
    #expect(first.heartbeat == .off)
    #expect(first.record == alerted)
    // The next run with the switch still off does not alert again.
    let second = classify(first.record, .off)
    #expect(second.status == .switchedOff)
    #expect(second.partner == SafariBlockerPartnerSignal.none)
    #expect(second.heartbeat == .off)
  }

  // Row 1 (Ungoon's own change): the category was turned off through the gate first, so a Settings switch-off
  // afterwards is not tamper.
  @Test func t72Row1UngoonsOwnChangeIsNoTamper() {
    let verdict = classify(wasOn, .off, expected: false)
    #expect(verdict.status == .off)
    #expect(verdict.partner == SafariBlockerPartnerSignal.none)
    #expect(verdict.heartbeat == .notSetUp)
    #expect(verdict.record == .initial)
    // Turning a category back on while the switch is off: "not set up", not "switched off".
    let again = classify(verdict.record, .off)
    #expect(again.status == .notSetUp)
    #expect(again.partner == SafariBlockerPartnerSignal.none)
  }

  // Row 2: fault (state call error) → "Not working", partner not told, never read as "off".
  @Test func t72Row2StateCallErrorIsFaultNotOff() {
    let verdict = classify(wasOn, .fault(.stateCallFailed))
    #expect(verdict.status == .notWorking(.stateCallFailed))
    #expect(verdict.partner == SafariBlockerPartnerSignal.none)
    #expect(verdict.heartbeat == .fault(.stateCallFailed))
    #expect(verdict.heartbeat.wireValue == "fault")
    #expect(verdict.record == wasOn)
  }

  // Row 2: rules not loading (reload error after the retry) → "Not working", partner not told.
  @Test func t72Row2ReloadFailureIsFaultWithoutAlert() {
    let verdict = classify(wasOn, .fault(.reloadFailed))
    #expect(verdict.status == .notWorking(.reloadFailed))
    #expect(verdict.partner == SafariBlockerPartnerSignal.none)
    #expect(verdict.record == wasOn)
  }

  // Row 3: service problem: not applicable in v1, so no input ever yields anything but none/switchedOff/restored.
  @Test func t72Row3NoServiceSignalInV1() {
    let states: [SafariBlockerState] =
      [.notSetUp, .on, .off] + SafariBlockerFault.allCases.map { .fault($0) }
    let records = [
      SafariBlockerRecord.initial, wasOn, alerted,
      SafariBlockerRecord(lastKnown: .notSetUp, partnerAlertOpen: true),
    ]
    for record in records {
      for state in states {
        for expected in [true, false] {
          let verdict = classify(record, state, expected: expected)
          if case .fault = state {
            #expect(verdict.partner == SafariBlockerPartnerSignal.none)
          }
          if verdict.partner == .switchedOff { #expect(verdict.heartbeat == .off) }
          if case .fault = verdict.record.lastKnown { Issue.record("fault stored as lastKnown") }
        }
      }
    }
  }

  // Row 4: back on after "switched off" → "On" + quiet restored, once.
  @Test func t72Row4BackOnAfterSwitchedOffRestoresQuietly() {
    let verdict = classify(alerted, .on)
    #expect(verdict.status == .on)
    #expect(verdict.partner == .restored)
    #expect(verdict.heartbeat == .on)
    #expect(verdict.record == wasOn)
    #expect(classify(verdict.record, .on).partner == SafariBlockerPartnerSignal.none)
  }

  // Row 4: a fault between switch-off and switch-on keeps the open alert, so the restore still goes out.
  @Test func t72Row4RestoreSurvivesFaultInBetween() {
    let fault = classify(alerted, .fault(.stateCallFailed))
    #expect(classify(fault.record, .on).partner == .restored)
  }

  // Row 5: never set up → "Not set up", partner not told (it was never on).
  @Test func t72Row5NeverSetUpIsNotTold() {
    for current in [SafariBlockerState.off, .notSetUp] {
      let verdict = classify(.initial, current)
      #expect(verdict.status == .notSetUp)
      #expect(verdict.partner == SafariBlockerPartnerSignal.none)
      #expect(verdict.heartbeat == .notSetUp)
    }
    // First time seen on: "On", nothing to restore.
    let on = classify(.initial, .on)
    #expect(on.status == .on)
    #expect(on.partner == SafariBlockerPartnerSignal.none)
    #expect(on.record == wasOn)
  }

  @Test func wireValuesMatchBackendEnum() {
    #expect(
      SafariBlockerStateKind.allCases.map(\.rawValue) == ["not_set_up", "on", "off", "fault"])
    #expect(SafariBlockerState.notSetUp.wireValue == "not_set_up")
    #expect(SafariBlockerState.on.wireValue == "on")
    #expect(SafariBlockerState.off.wireValue == "off")
    #expect(SafariBlockerState.fault(.writeFailed).wireValue == "fault")
  }

  @Test func recordRoundTripsThroughJSON() throws {
    let data = try JSONEncoder().encode(alerted)
    #expect(try JSONDecoder().decode(SafariBlockerRecord.self, from: data) == alerted)
  }
}
