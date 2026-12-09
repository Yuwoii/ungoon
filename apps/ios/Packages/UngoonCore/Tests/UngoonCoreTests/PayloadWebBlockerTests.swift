import Foundation
import Testing

@testable import UngoonCore

/// Note 09 §7 / §8 (build 5) / D7: the Safari content blocker reaches the backend as ONE state word in the heartbeat
/// (`web_blocker_state`) and as the tamper kind `web_blocker_off`. Never a site, a list or a count.
@Suite("PR-1 web blocker state on the wire")
struct PayloadWebBlockerTests {
  typealias Shared = PayloadPrivacyTests

  @Test func exactShapes() throws {
    // The state adds exactly one key. `PayloadPrivacyTests.exactShapes` pins the body without it (unchanged).
    let (_, heartbeatWithState) = try Shared.json(
      try HeartbeatPayload(
        deviceID: Shared.device, sentAt: TS.date(2026, 12, 3, 9, tz: "UTC"),
        authStatus: .approved, shieldsExpected: 3, shieldsApplied: 3,
        enabled: LevelCounts(nudge: 1, commit: 2, lockdown: 1), appVersion: "1.0",
        webBlockerState: .off))
    #expect(
      heartbeatWithState
        == #"{"app_version":"1.0","auth_status":"approved","#
        + #""device_id":"0b7c1e1a-3f7d-4c2e-9a51-6f2d8e4b1c90","enabled_commit_count":2,"#
        + #""enabled_lockdown_count":1,"enabled_nudge_count":1,"sent_at":"2026-12-03T09:00:00Z","#
        + #""shields_applied_count":3,"shields_expected_count":3,"web_blocker_state":"off"}"#
    )
    let (_, blockerOff) = try Shared.json(
      TamperEventPayload.webBlockerOff(at: TS.date(2026, 12, 3, 9, tz: "UTC")))
    #expect(blockerOff == #"{"detected_at":"2026-12-03T09:00:00Z","kind":"web_blocker_off"}"#)
  }

  /// Note 09 §8 / D7: the Safari content blocker reaches the backend as one of four state words. No list, no
  /// site, no count; nil leaves the key out, so older expectations of the heartbeat body stay valid.
  @Test func webBlockerStateIsOneOfFourWordsAndNothingElse() throws {
    #expect(WireWebBlockerState.allCases.map(\.rawValue) == ["not_set_up", "on", "off", "fault"])
    func heartbeat(_ state: WireWebBlockerState?) throws -> HeartbeatPayload {
      try HeartbeatPayload.make(
        deviceID: Shared.device, enabled: LevelCounts(nudge: 1), authorization: .approved,
        selfCheck: nil, appVersion: "1.0.5 (5)", now: TS.now, webBlockerState: state)
    }
    let without = try #require(try Shared.json(try heartbeat(nil)).0 as? [String: Any])
    #expect(without["web_blocker_state"] == nil)
    for state in WireWebBlockerState.allCases {
      let payload = try heartbeat(state)
      let (object, text) = try Shared.json(payload)
      let dict = try #require(object as? [String: Any])
      #expect(dict["web_blocker_state"] as? String == state.rawValue)
      // The state is the ONLY difference to a heartbeat without it.
      #expect(Set(dict.keys) == Set(without.keys).union(["web_blocker_state"]))
      for (key, value) in dict where key != "web_blocker_state" {
        #expect("\(value)" == "\(without[key] ?? "")", "\(state): \(key) changed")
      }
      let again = try OutboundPayloadKeys.decoder().decode(
        HeartbeatPayload.self, from: Data(text.utf8))
      #expect(again == payload)
      #expect(again.webBlockerState == state)
    }
    // Anything that is not one of the four words fails to decode: the field cannot carry text.
    let base =
      #""device_id":"0b7c1e1a-3f7d-4c2e-9a51-6f2d8e4b1c90","sent_at":"2026-12-03T09:00:00Z","#
      + #""auth_status":"approved","shields_expected_count":0,"shields_applied_count":0,"#
      + #""app_version":"1.0""#
    for bad in [#""paused""#, #""On""#, #""""#, #""off: a list""#, "true", "1", #"["off"]"#] {
      #expect(throws: (any Error).self, "\(bad)") {
        try OutboundPayloadKeys.decoder().decode(
          HeartbeatPayload.self, from: Data("{\(base),\"web_blocker_state\":\(bad)}".utf8))
      }
    }
    // The tamper report for a switched-off blocker carries the kind and the time, nothing else.
    let report = try #require(
      try Shared.json(TamperEventPayload.webBlockerOff(at: TS.now)).0 as? [String: Any])
    #expect(Set(report.keys) == ["kind", "detected_at"])
    #expect(!TamperEventKind.webBlockerOff.isWeakening)
  }
}
