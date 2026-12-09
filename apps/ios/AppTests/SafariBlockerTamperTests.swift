import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Step 7 (plan 09 §7.2, §7.3, §8): what the partner side hears about the Safari list. Switched off in Settings →
/// exactly one `web_blocker_off` report and the heartbeat says "off"; a fault → nothing for the partner; the
/// heartbeat carries one state word in the foreground and in both background paths. No site, list or category
/// in any payload (D7).
@MainActor
@Suite("Safari blocker: switched off, fault, heartbeat")
struct SafariBlockerTamperTests {
  typealias Fixture = SafariFixture

  /// Porn on, extension on, paired, first foreground done.
  private static func protected() async -> Fixture {
    await Fixture.launched(
      modules: [Fixture.module(.porn, own: ["secret-site.example"])],
      safari: FakeSafariBlockerAdapter(state: .on))
  }

  @Test("On: the heartbeat says on, nobody is told anything")
  func onIsQuiet() async {
    let fixture = await Self.protected()
    #expect(fixture.lastHeartbeatState == .on)
    #expect(fixture.webBlockerOffReports.isEmpty)
    #expect(fixture.model.safariBlocker.rowStatus == .on)
    #expect(fixture.model.safariBlocker.meta?.seenOnSinceExpected == true)
  }

  @Test(
    "Switched off in Settings: exactly one tamper report, and the heartbeat says off on every run")
  func switchedOffIsReportedOnce() async {
    let fixture = await Self.protected()
    await fixture.safari.setSwitch(on: false)
    await fixture.model.refresh()
    #expect(fixture.webBlockerOffReports.count == 1)
    #expect(fixture.webBlockerOffReports.first == .webBlockerOff(at: fixture.model.now))
    #expect(fixture.lastHeartbeatState == .off)
    #expect(fixture.model.safariBlocker.rowStatus == .switchedOff)
    #expect(fixture.meta.meta?.switchedOffReported == true, "saved before the report went out")

    await fixture.model.refresh()
    await fixture.model.backgroundCheckIn()
    #expect(fixture.webBlockerOffReports.count == 1, "one open episode, one report")
    #expect(fixture.lastHeartbeatState == .off)
  }

  @Test("Back on: the heartbeat says on (the server sends the quiet restore), no second report")
  func restoredGoesThroughTheHeartbeat() async {
    let fixture = await Self.protected()
    await fixture.safari.setSwitch(on: false)
    await fixture.model.refresh()
    let heartbeats = fixture.partner.sentHeartbeats.count

    // The app comes back from Settings: the state is read again outside a foreground refresh.
    await fixture.safari.setSwitch(on: true)
    #expect(await fixture.model.checkSafariBlocker() == .notifyPartnerRestored)
    #expect(fixture.partner.sentHeartbeats.count == heartbeats + 1)
    #expect(fixture.lastHeartbeatState == .on)
    #expect(fixture.webBlockerOffReports.count == 1)
    #expect(fixture.meta.meta?.switchedOffReported == false)
    #expect(fixture.model.safariBlocker.rowStatus == .on)

    // A later switch-off is a new episode.
    await fixture.safari.setSwitch(on: false)
    await fixture.model.refresh()
    #expect(fixture.webBlockerOffReports.count == 2)
  }

  @Test(
    "A fault (state call fails) never reaches the partner: no tamper report, heartbeat fault, row Not working"
  )
  func faultIsNeverReported() async {
    let fixture = await Self.protected()
    let reports = fixture.partner.sentTamperEvents.count
    await fixture.safari.setFault(.stateUnavailable)
    await fixture.model.refresh()
    await fixture.model.backgroundCheckIn()
    #expect(fixture.partner.sentTamperEvents.count == reports)
    #expect(fixture.lastHeartbeatState == .fault)
    #expect(fixture.model.safariBlocker.state == .fault(.stateUnavailable))
    #expect(fixture.model.safariBlocker.rowStatus == .notWorking)
    #expect(fixture.meta.meta?.switchedOffReported == false)

    // A fault says nothing about the switch: when the call works again and the switch is on, nothing was "restored".
    await fixture.safari.setFault(nil)
    #expect(await fixture.model.checkSafariBlocker() == .nothing)
    #expect(fixture.partner.sentTamperEvents.count == reports)
  }

  @Test("Review M1: a standing reload fault never hides a real switch-off")
  func reloadFaultDoesNotHideASwitchOff() async {
    let fixture = await Self.protected()
    await fixture.safari.failNextApply(.reloadFailed, times: 2)
    await fixture.model.retrySafariBlocker()
    #expect(fixture.model.safariBlocker.reloadFault == .reloadFailed)
    #expect(fixture.model.safariBlocker.rowStatus == .notWorking)
    #expect(fixture.webBlockerOffReports.isEmpty)
    // The fault is still standing when the switch goes off.
    await fixture.safari.failNextApply(.reloadFailed, times: 2)
    await fixture.safari.setSwitch(on: false)
    await fixture.model.refresh()
    #expect(fixture.webBlockerOffReports.count == 1)
    #expect(fixture.lastHeartbeatState == .off)
    #expect(fixture.model.safariBlocker.rowStatus == .switchedOff)
  }

  @Test("Never set up: not told, the heartbeat says not_set_up")
  func neverSetUpIsQuiet() async {
    let fixture = await Fixture.launched(modules: [Fixture.module(.porn)])
    #expect(fixture.webBlockerOffReports.isEmpty)
    #expect(fixture.lastHeartbeatState == .notSetUp)
    #expect(fixture.model.safariBlocker.rowStatus == .notSetUp)
  }

  @Test(
    "Ungoon's own change (the filter was turned off through its gate), then the switch goes off: not told"
  )
  func ownChangeIsNotASwitchOff() async throws {
    let fixture = await Self.protected()
    var proposed = try #require(fixture.model.modules[.porn])
    proposed.webFilter.adultFilter = false
    proposed.webFilter.customDomains = []
    await fixture.model.commit(proposed)
    await fixture.model.safariBlocker.waitUntilIdle()
    #expect(fixture.model.safariBlocker.expectedEnabled == false)

    await fixture.safari.setSwitch(on: false)
    await fixture.model.refresh()
    #expect(fixture.webBlockerOffReports.isEmpty)
    #expect(
      fixture.lastHeartbeatState == .notSetUp, "\"off\" is only reported while an episode is open")
    #expect(fixture.model.safariBlocker.rowStatus == .off)
  }

  @Test("Without a partner nothing is sent at all")
  func unpairedSendsNothing() async {
    let fixture = await Fixture.launched(
      modules: [Fixture.module(.porn)], paired: false,
      safari: FakeSafariBlockerAdapter(state: .on))
    await fixture.safari.setSwitch(on: false)
    await fixture.model.refresh()
    #expect(fixture.partner.sentTamperEvents.isEmpty)
    #expect(fixture.partner.sentHeartbeats.isEmpty)
    #expect(fixture.model.safariBlocker.rowStatus == .switchedOff)
  }

  @Test("Background check-in: the switch is read and reported, the rules are not rebuilt")
  func backgroundRunReadsTheSwitch() async {
    let fixture = await Self.protected()
    let applied = await fixture.safari.applyCallCount
    await fixture.safari.setSwitch(on: false)
    await fixture.model.backgroundCheckIn()
    #expect(fixture.webBlockerOffReports.count == 1)
    #expect(fixture.lastHeartbeatState == .off)
    #expect(await fixture.safari.applyCallCount == applied)
  }

  @Test(
    "Background check-in on a locked phone: state from the meta file, snapshot untouched, heartbeat carries it"
  )
  func lockedBackgroundRunCarriesTheState() async throws {
    let first = await Self.protected()
    let memory = try #require(first.model.env.storage as? InMemoryLocalStateStorage)
    let context = try #require(memory.heartbeatContext)
    let storedMeta = try #require(first.meta.meta)

    // A new process on a locked phone: the snapshot is unreadable, the heartbeat context and the meta file are not.
    let storage = ScriptedStateStorage(answer: .unreadable, heartbeatContext: context)
    let safari = FakeSafariBlockerAdapter(state: .off)
    let locked = Fixture.stored(
      modules: [], safari: safari, meta: InMemorySafariBlockerMetaStore(meta: storedMeta),
      storage: storage)
    #expect(locked.model.isStoredStateUnreadable)
    await locked.model.backgroundCheckIn()
    #expect(locked.partner.sentHeartbeats.count == 1)
    #expect(locked.lastHeartbeatState == .off)
    #expect(locked.webBlockerOffReports.count == 1)
    #expect(locked.meta.meta?.switchedOffReported == true)
    #expect(await safari.applyCallCount == 0, "no rules are built from a state that cannot be read")
    #expect(storage.saved.isEmpty)
  }

  @Test(
    "D7: the heartbeat adds one state word, the report carries a time only; no site, list or category"
  )
  func payloadsCarryNoIdentity() async throws {
    let fixture = await Self.protected()
    await fixture.safari.setSwitch(on: false)
    await fixture.model.refresh()
    #expect(try outboundKeys(fixture.partner).isSubset(of: OutboundPayloadKeys.allowlist))
    let encoder = OutboundPayloadKeys.encoder()
    let report = try #require(fixture.webBlockerOffReports.first)
    let reportJSON = try #require(
      try JSONSerialization.jsonObject(with: encoder.encode(report)) as? [String: Any])
    #expect(Set(reportJSON.keys) == ["kind", "detected_at"])
    #expect(reportJSON["kind"] as? String == "web_blocker_off")
    for heartbeat in fixture.partner.sentHeartbeats {
      let text = try #require(String(bytes: try encoder.encode(heartbeat), encoding: .utf8))
      for word in ["secret-site", "example", "adult", "porn", "gambling", "casino", "blocker/"] {
        #expect(!text.contains(word), "heartbeat contains \(word)")
      }
    }
    let states = Set(fixture.partner.sentHeartbeats.compactMap(\.webBlockerState))
    #expect(states == [.on, .off])
  }
}
