import Foundation
import Testing

@testable import UngoonCore

/// Plan 08 §6.2 as amended by the owner on 2026-12-07 (§13 answer 3): switch-off → partner at once; fault → user
/// only; server problem → user sees "service problem", the partner's quiet notice comes from the server. Plus the
/// heartbeat word, the M9 row and the meta file.
@Suite("URL filter tamper classifier (plan 08 §6.2)")
struct UrlFilterTamperClassifierTests {
  typealias Classifier = UrlFilterTamperClassifier

  static let armed = UrlFilterMeta(expectedEnabled: true, everSeenOn: true)
  static let reported = UrlFilterMeta(
    expectedEnabled: true, everSeenOn: true, switchedOffReported: true)
  static let fresh = UrlFilterMeta(expectedEnabled: true)
  static let now = TS.now

  static func classify(
    _ state: UrlFilterState, _ meta: UrlFilterMeta, service: UrlFilterServiceStatus = .ok,
    at date: Date = now
  ) -> UrlFilterTamperResult {
    Classifier.classify(state: state, meta: meta, serviceStatus: service, now: date)
  }

  // MARK: Switched off

  @Test func switchedOff_alertsPartnerOncePerEpisode() {
    let first = Self.classify(.off, Self.armed)
    #expect(first.decision == .alertPartnerSwitchedOff)
    #expect(first.decision.tellsPartner)
    #expect(first.state == .off)
    #expect(first.meta.switchedOffReported)
    let second = Self.classify(.off, first.meta)
    #expect(second.decision == .nothing)
    #expect(second.meta == first.meta)
  }

  @Test func off_neverSeenOn_isNotSetUp_noAlert() {
    let result = Self.classify(.off, Self.fresh)
    #expect(result.decision == .nothing)
    #expect(result.state == .notSetUp)
  }

  @Test func off_notWanted_isUngoonsOwnChange_noAlert() {
    let meta = Self.armed.expecting(false)
    let result = Self.classify(.off, meta)
    #expect(result.decision == .nothing)
    #expect(result.state == .off)
    #expect(Classifier.heartbeatState(result.state, meta: result.meta) == .notSetUp)
  }

  @Test func notWantedAnyMore_endsAnOpenEpisodeQuietly() {
    let meta = Self.reported.expecting(false)
    #expect(!meta.switchedOffReported)
    let result = Self.classify(.off, meta)
    #expect(result.decision == .nothing)
    #expect(Classifier.heartbeatState(result.state, meta: result.meta) == .notSetUp)
  }

  @Test func wantedAgainWhileOff_alertsAgain() {
    let quiet = Self.reported.expecting(false)
    let result = Self.classify(.off, quiet.expecting(true))
    #expect(result.decision == .alertPartnerSwitchedOff)
  }

  @Test func appDeletedAndReinstalled_readsNotSetUp_noAlertFromTheDevice() {
    // Deleting the app deletes the App Group container, so a reinstall starts from a missing (initial) or fresh
    // meta; the 36 h heartbeat (TA-3) is the only signal.
    for meta in [UrlFilterMeta.initial, Self.fresh] {
      let result = Self.classify(.notSetUp, meta)
      #expect(result.decision == .nothing)
      #expect(result.state == .notSetUp)
      #expect(Classifier.heartbeatState(result.state, meta: result.meta) == .notSetUp)
    }
  }

  @Test func configurationRemovedInSettings_alertsOnce_likeASwitchOff() {
    // Armed meta + no configuration = removed under Settings › VPN & Device Management with Ungoon installed.
    let first = Self.classify(.notSetUp, Self.armed)
    #expect(first.decision == .alertPartnerSwitchedOff)
    #expect(first.state == .notSetUp)
    #expect(first.meta.switchedOffReported)
    #expect(Classifier.heartbeatState(first.state, meta: first.meta) == .off)
    #expect(UrlFilterRowStatus.resolve(state: first.state, expectedEnabled: true) == .waitingForSetup)
    let second = Self.classify(.notSetUp, first.meta)
    #expect(second.decision == .nothing)
    #expect(Classifier.heartbeatState(second.state, meta: second.meta) == .off)
    let setUpAgain = Self.classify(.on, second.meta)
    #expect(setUpAgain.decision == .notifyPartnerRestored)
  }

  @Test func configurationRemovedByUngoon_isNeverTamper() {
    let result = Self.classify(.notSetUp, Self.reported.expecting(false))
    #expect(result.decision == .nothing)
    #expect(Classifier.heartbeatState(result.state, meta: result.meta) == .notSetUp)
  }

  // MARK: Restored

  @Test(arguments: [UrlFilterState.on, .starting, .fault(.serverNotReady), .fault(.unknown)])
  func backOn_afterAReportedSwitchOff_notifiesRestored(state: UrlFilterState) {
    let result = Self.classify(state, Self.reported)
    #expect(result.decision == .notifyPartnerRestored)
    #expect(!result.meta.switchedOffReported)
  }

  @Test func unreadableState_neitherOpensNorClosesAnEpisode() {
    let starting = UrlFilterMeta(
      expectedEnabled: true, everSeenOn: true, switchedOffReported: true, startingSince: Self.now)
    for meta in [Self.reported, Self.armed, Self.fresh, starting] {
      let result = Self.classify(.fault(.stateUnavailable), meta)
      #expect(result.decision == .nothing)
      #expect(result.meta == meta)
      #expect(Classifier.heartbeatState(result.state, meta: result.meta) == nil)
      #expect(UrlFilterRowStatus.resolve(state: result.state, expectedEnabled: true) == .unknown)
    }
  }

  // MARK: Faults

  @Test(arguments: UrlFilterFault.allCases.filter { $0 != .stateUnavailable })
  func fault_isUserOnly(fault: UrlFilterFault) {
    for meta in [Self.armed, Self.fresh] {
      let result = Self.classify(.fault(fault), meta)
      #expect(result.decision == .showFaultToUser(fault))
      #expect(!result.decision.tellsPartner)
      #expect(result.state == .fault(fault))
    }
  }

  @Test(arguments: [UrlFilterServiceStatus.degraded, .outage])
  func fault_duringAServiceProblem_isAServiceProblem(service: UrlFilterServiceStatus) {
    let result = Self.classify(.fault(.serverNotReady), Self.armed, service: service)
    #expect(result.decision == .showServiceProblemToUser)
    #expect(!result.decision.tellsPartner)
  }

  @Test func fault_whenNotWanted_saysNothing() {
    let result = Self.classify(.fault(.unknown), UrlFilterMeta(everSeenOn: true))
    #expect(result.decision == .nothing)
  }

  // MARK: Starting

  @Test func starting_withinGrace_isOn_thenAFault() {
    let first = Self.classify(.starting, Self.armed)
    #expect(first.decision == .nothing)
    #expect(first.state == .starting)
    #expect(first.meta.startingSince == Self.now)
    let later = Self.classify(
      .starting, first.meta, at: Self.now.addingTimeInterval(Classifier.startingGrace - 1))
    #expect(later.state == .starting)
    #expect(later.meta.startingSince == Self.now)
    let stuck = Self.classify(
      .starting, later.meta, at: Self.now.addingTimeInterval(Classifier.startingGrace))
    #expect(stuck.state == .fault(.serverNotReady))
    #expect(stuck.decision == .showFaultToUser(.serverNotReady))
    let running = Self.classify(.on, stuck.meta)
    #expect(running.meta.startingSince == nil)
    #expect(running.decision == .nothing)
  }

  @Test func on_marksEverSeenOn() {
    let result = Self.classify(.on, Self.fresh)
    #expect(result.meta.everSeenOn)
    #expect(Self.classify(.off, result.meta).decision == .alertPartnerSwitchedOff)
  }

  // MARK: Heartbeat word (D7: a state only)

  @Test func heartbeatState_mapsEveryState() {
    #expect(Classifier.heartbeatState(.notSetUp, meta: Self.armed) == .notSetUp)
    #expect(Classifier.heartbeatState(.notSetUp, meta: Self.reported) == .off)
    #expect(Classifier.heartbeatState(.on, meta: Self.armed) == .on)
    #expect(Classifier.heartbeatState(.starting, meta: Self.armed) == .on)
    #expect(Classifier.heartbeatState(.off, meta: Self.armed) == .notSetUp)
    #expect(Classifier.heartbeatState(.off, meta: Self.reported) == .off)
    for fault in UrlFilterFault.allCases {
      let word = Classifier.heartbeatState(.fault(fault), meta: Self.reported)
      #expect(word == (fault == .stateUnavailable ? nil : .fault))
    }
  }

  @Test func heartbeatState_usesTheSameFourWordsAsTheSafariBlocker() {
    #expect(
      Set(UrlFilterHeartbeatState.allCases.map(\.rawValue))
        == Set(WireWebBlockerState.allCases.map(\.rawValue)))
  }

  @Test func heartbeatState_isNotYetAnOutboundKey() {
    // The wire field ships with its migration and allowlist entry in slice U5.
    #expect(!OutboundPayloadKeys.allowlist.contains { $0.contains("url_filter") })
  }

  // MARK: M9 row

  @Test func row_coversTheSixStatesOfThePlan_plusUnknown() {
    typealias Row = UrlFilterRowStatus
    #expect(Row.resolve(state: .on, expectedEnabled: false) == .off)
    #expect(Row.resolve(state: .notSetUp, expectedEnabled: true) == .waitingForSetup)
    #expect(Row.resolve(state: .on, expectedEnabled: true) == .on)
    #expect(Row.resolve(state: .starting, expectedEnabled: true) == .on)
    #expect(Row.resolve(state: .off, expectedEnabled: true) == .switchedOff)
    #expect(Row.resolve(state: .fault(.unknown), expectedEnabled: true) == .notWorking)
    #expect(
      Row.resolve(state: .fault(.serverNotReady), expectedEnabled: true, serviceStatus: .outage)
        == .serviceProblem)
    #expect(
      Row.resolve(state: .fault(.stateUnavailable), expectedEnabled: true, serviceStatus: .outage)
        == .unknown)
    #expect(Row.resolve(state: .fault(.stateUnavailable), expectedEnabled: false) == .off)
    #expect(Set(Row.allCases).count == 7)
    #expect(Row.unknown.action == nil)
    #expect(Row.waitingForSetup.action == .setUp)
    #expect(Row.switchedOff.action == .turnBackOn)
    #expect(Row.notWorking.action == .tryAgain)
    #expect(Row.serviceProblem.action == nil)
  }

  // MARK: Meta file

  @Test func meta_roundTripsAndIsTolerant() throws {
    let meta = UrlFilterMeta(
      expectedEnabled: true, everSeenOn: true, switchedOffReported: true, startingSince: Self.now)
    #expect(UrlFilterMeta.decode(try meta.encoded()) == meta)
    #expect(UrlFilterMeta.decode(nil) == .initial)
    #expect(UrlFilterMeta.decode(Data("not json".utf8)) == .initial)
    #expect(UrlFilterMeta.decode(Data("{}".utf8)) == .initial)
    #expect(UrlFilterMeta.decodeIfValid(try meta.encoded()) == meta)
    #expect(UrlFilterMeta.decodeIfValid(Data("not json".utf8)) == nil)
    #expect(UrlFilterMeta.decodeIfValid(Data([0xFF, 0x00, 0x13])) == nil)
    #expect(UrlFilterMeta.decodeIfValid(Data("[]".utf8)) == nil)
    #expect(UrlFilterMeta.decodeIfValid(Data(#"{"everSeenOn":"yes"}"#.utf8)) == nil)
    let keys = try JSONSerialization.jsonObject(with: meta.encoded()) as? [String: Any]
    #expect(
      Set((keys ?? [:]).keys)
        == ["schema", "expectedEnabled", "everSeenOn", "switchedOffReported", "startingSince"])
  }

  @Test func meta_expectingTheSameValue_changesNothing() {
    #expect(Self.reported.expecting(true) == Self.reported)
  }
}
