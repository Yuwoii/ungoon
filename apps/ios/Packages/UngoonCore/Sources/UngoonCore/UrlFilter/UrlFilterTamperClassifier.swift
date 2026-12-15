import Foundation

/// App Group `urlfilter/meta.json` (plan 08 §6.1): what the app remembers about the URL filter between runs.
/// Device-only. Flags and one timestamp, never a site, key or category. It is never sent anywhere.
public struct UrlFilterMeta: Sendable, Hashable, Codable {
  public static let currentSchema = 1

  public var schema: Int
  /// Ungoon wants the filter on. Written **before** any change the app makes itself (plan 08 §6.1), through
  /// `expecting(_:)`, so Ungoon's own switch-off is never read as tamper.
  public var expectedEnabled: Bool
  /// The filter was seen switched on at least once: tells "switched off" from "not set up".
  public var everSeenOn: Bool
  /// A switch-off was reported to the partner and not yet restored (one open episode).
  public var switchedOffReported: Bool
  /// The first read in a row that found the filter `.starting`; nil when the last read was something else.
  public var startingSince: Date?

  public init(
    expectedEnabled: Bool = false, everSeenOn: Bool = false, switchedOffReported: Bool = false,
    startingSince: Date? = nil
  ) {
    self.schema = Self.currentSchema
    self.expectedEnabled = expectedEnabled
    self.everSeenOn = everSeenOn
    self.switchedOffReported = switchedOffReported
    self.startingSince = startingSince
  }

  /// A fresh install: nothing wanted, nothing seen.
  public static let initial = UrlFilterMeta()

  public init(from decoder: Decoder) throws {
    let box = try decoder.container(keyedBy: CodingKeys.self)
    schema = try box.decodeIfPresent(Int.self, forKey: .schema) ?? Self.currentSchema
    expectedEnabled = try box.decodeIfPresent(Bool.self, forKey: .expectedEnabled) ?? false
    everSeenOn = try box.decodeIfPresent(Bool.self, forKey: .everSeenOn) ?? false
    switchedOffReported =
      try box.decodeIfPresent(Bool.self, forKey: .switchedOffReported) ?? false
    startingSince = try box.decodeIfPresent(Date.self, forKey: .startingSince)
  }

  /// Ungoon's own change: the filter is wanted or no longer wanted. As for the Safari list (owner decisions
  /// 2026-12-09, ADR-0003 §5): when it is no longer wanted, an open switch-off episode ends quietly; when it is
  /// wanted again while the switch is still off, the next read tells the partner again.
  public func expecting(_ expected: Bool) -> UrlFilterMeta {
    guard expected != expectedEnabled else { return self }
    var copy = self
    copy.expectedEnabled = expected
    if !expected { copy.switchedOffReported = false }
    return copy
  }

  /// Stable bytes (sorted keys) for `urlfilter/meta.json`.
  public func encoded() throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    encoder.dateEncodingStrategy = .secondsSince1970
    return try encoder.encode(self)
  }

  /// Tolerant: a missing or unreadable file is `initial` (errs on the quiet side: no partner alert from a broken
  /// file). A store that must not overwrite a broken file uses `decodeIfValid` instead.
  public static func decode(_ data: Data?) -> UrlFilterMeta {
    guard let data else { return .initial }
    return decodeIfValid(data) ?? .initial
  }

  /// Strict: nil when the bytes are not a meta object, so the store can report the file as unreadable instead of
  /// saving an empty meta over it (which would forget an open switch-off episode).
  public static func decodeIfValid(_ data: Data) -> UrlFilterMeta? {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .secondsSince1970
    return try? decoder.decode(UrlFilterMeta.self, from: data)
  }
}

/// The service-wide status of Ungoon's filter server (plan 08 §6.3 `url_filter_service_status`, set by the monitor
/// or by hand; read from Supabase in slice U5). Not per user, not per device.
public enum UrlFilterServiceStatus: String, Sendable, Hashable, CaseIterable {
  case ok  // swiftlint:disable:this identifier_name
  case degraded
  case outage
}

/// What to do after one read of the URL filter state (plan 08 §6.2 with the owner answers of 2026-12-07). Neutral:
/// the app maps it to its own tamper report and notification types. It never carries a site, a key or a category.
public enum UrlFilterTamperDecision: Sendable, Hashable {
  /// Nothing to tell anyone.
  case nothing
  /// The filter was switched off while Ungoon wanted it on: tell the partner at once.
  case alertPartnerSwitchedOff
  /// Back on after a reported switch-off: quiet "restored".
  case notifyPartnerRestored
  /// Not working on this phone: shown to the user only, never a partner alert (owner answer 3).
  case showFaultToUser(UrlFilterFault)
  /// Not working while the server is known to have a problem: the user sees "Ungoon's website filter service has
  /// a problem, not your phone". The partner's quiet `web_filter_service_problem` notice is sent by the server for
  /// the whole service, never from this device.
  case showServiceProblemToUser

  /// True only for the two decisions that reach the partner.
  public var tellsPartner: Bool {
    switch self {
    case .alertPartnerSwitchedOff, .notifyPartnerRestored: true
    case .nothing, .showFaultToUser, .showServiceProblemToUser: false
    }
  }
}

/// The classifier's answer: the decision, the settled state for the UI and the heartbeat, and the meta to save.
public struct UrlFilterTamperResult: Sendable, Hashable {
  public var decision: UrlFilterTamperDecision
  /// The state after Ungoon's memory is applied: `.off` without an earlier "on" is `.notSetUp`; a start that
  /// lasted longer than `startingGrace` is `.fault(.serverNotReady)`.
  public var state: UrlFilterState
  /// Save this to `urlfilter/meta.json` before acting on the decision.
  public var meta: UrlFilterMeta

  public init(decision: UrlFilterTamperDecision, state: UrlFilterState, meta: UrlFilterMeta) {
    self.decision = decision
    self.state = state
    self.meta = meta
  }
}

/// Plan 08 §6.2 as amended by the owner on 2026-12-07 (§13 answer 3):
///
/// | Situation | Decision |
/// |---|---|
/// | Switched off (was on before) while wanted, Ungoon did not change it | `alertPartnerSwitchedOff`, once per episode |
/// | Configuration removed in Settings (was on before) while wanted | the same: `alertPartnerSwitchedOff`, once |
/// | Back on (starting, running or a fault that implies "on") after a reported switch-off | `notifyPartnerRestored` |
/// | Fault on this phone | `showFaultToUser`, never the partner |
/// | Fault while the service status is not `ok` | `showServiceProblemToUser` |
/// | Starting for longer than `startingGrace` | a fault (`serverNotReady`) |
/// | Never set up, or not wanted (Ungoon's own change) | `nothing`; an open episode ends quietly |
/// | The state could not be read (`stateUnavailable`) | `nothing`; the meta is kept as it was |
///
/// A configuration that is gone while the meta still says "wanted and seen on" was removed under Settings › VPN &
/// Device Management with Ungoon installed: deleting the app deletes the App Group container with the meta, so a
/// reinstall starts from a missing or initial meta, never an armed one. Ungoon's own `remove()` is preceded by
/// `expecting(false)`.
///
/// The neutral fallback (one "isn't running" rule if device test 5 shows that a Settings switch-off cannot be told
/// from a server outage or a reboot) is **not** built: it needs a new owner answer first (plan 08 §13 answer 3).
/// Run it on every foreground and in the heartbeat run.
public enum UrlFilterTamperClassifier {
  /// How long a start may take before it counts as a fault (engineering default, to be measured in the spike:
  /// plan 08 Q9 cold start, device test 7b). The fault is user-only, so a wrong guess never alarms the partner.
  public static let startingGrace: TimeInterval = 15 * 60

  public static func classify(
    state: UrlFilterState, meta: UrlFilterMeta, serviceStatus: UrlFilterServiceStatus = .ok,
    now: Date
  ) -> UrlFilterTamperResult {
    // Nothing is known about the switch: no decision, no meta change (not even the starting clock), so this read
    // can neither open nor close a switch-off episode. The heartbeat leaves its word out (`heartbeatState`).
    if case .fault(.stateUnavailable) = state {
      return UrlFilterTamperResult(decision: .nothing, state: state, meta: meta)
    }
    var meta = meta
    var settled = state
    if case .starting = state {
      let since = meta.startingSince ?? now
      meta.startingSince = since
      if now.timeIntervalSince(since) >= startingGrace { settled = .fault(.serverNotReady) }
    } else {
      meta.startingSince = nil
    }

    switch settled {
    case .notSetUp, .off:
      // `.off` without an earlier "on" is "not set up". A removed configuration stays `.notSetUp` (the row offers
      // setup again, `setEnabled` cannot bring it back) but opens an episode like a switch-off.
      if settled == .off, !meta.everSeenOn { settled = .notSetUp }
      guard meta.everSeenOn, meta.expectedEnabled, !meta.switchedOffReported else {
        return UrlFilterTamperResult(decision: .nothing, state: settled, meta: meta)
      }
      meta.switchedOffReported = true
      return UrlFilterTamperResult(decision: .alertPartnerSwitchedOff, state: settled, meta: meta)
    case .on, .starting, .fault:
      var decision = UrlFilterTamperDecision.nothing
      if settled.isSwitchOn == true {
        meta.everSeenOn = true
        if meta.switchedOffReported {
          meta.switchedOffReported = false
          decision = .notifyPartnerRestored
        }
      }
      if case .fault(let fault) = settled, meta.expectedEnabled, decision == .nothing {
        decision = serviceStatus == .ok ? .showFaultToUser(fault) : .showServiceProblemToUser
      }
      return UrlFilterTamperResult(decision: decision, state: settled, meta: meta)
    }
  }

  /// The one word the heartbeat may carry (`not_set_up`, `on`, `off`, `fault`), given the meta `classify`
  /// returned. "Off" only while a switch-off episode is open (switched off or configuration removed), so the server
  /// can never alert a partner for a filter that was never set up or that Ungoon itself turned off; "starting" is
  /// reported as "on" (switched on). nil = leave the field out: `stateUnavailable` says nothing about the switch, so
  /// it must not replace an open "off" on the server. Only a state: no site, key, category, dataset or server detail
  /// (D7).
  public static func heartbeatState(
    _ state: UrlFilterState, meta: UrlFilterMeta
  ) -> UrlFilterHeartbeatState? {
    switch state {
    case .notSetUp, .off: meta.switchedOffReported ? .off : .notSetUp
    case .on, .starting: .on
    case .fault(.stateUnavailable): nil
    case .fault: .fault
    }
  }
}

// The word `on` is two letters; the case keeps the wire word.
// swiftlint:disable identifier_name
/// The URL filter's health as the heartbeat will report it (plan 08 §6.3 `heartbeat.web_filter_state`, renamed
/// `url_filter_state` by plan 10 U5 so it cannot clash with the Safari blocker's `web_blocker_state`). Deliberately
/// **not** `Codable` and not yet in `HeartbeatPayload` or `OutboundPayloadKeys`: the wire field, the backend enum
/// migration and its `privacy-allowlist.json` entry ship together in slice U5. Same four words as
/// `WireWebBlockerState`.
public enum UrlFilterHeartbeatState: String, Sendable, Hashable, CaseIterable {
  case notSetUp = "not_set_up"
  case on
  case off
  case fault
}
// swiftlint:enable identifier_name

/// The one status row on M9, "Big list (Apple URL filter)" (plan 08 §4.5): Off · Waiting for setup · On · Switched
/// off in Settings · Not working · Service problem (not your phone), plus `unknown` (ADR-0004: the state could not
/// be read, so nothing is offered). Strings live in the String Catalog (slice U5).
public enum UrlFilterRowStatus: String, Sendable, Hashable, CaseIterable {
  /// Ungoon does not want the filter (no Porn or Gambling module blocking).
  case off
  case waitingForSetup
  case on  // swiftlint:disable:this identifier_name
  case switchedOff
  case notWorking
  case serviceProblem
  /// The state could not be read (`stateUnavailable`): nothing is known to be broken, so no button.
  case unknown

  /// - Parameters:
  ///   - state: the settled state (`UrlFilterTamperResult.state`).
  ///   - expectedEnabled: `UrlFilterMeta.expectedEnabled`.
  ///   - serviceStatus: the service-wide status, when known.
  public static func resolve(
    state: UrlFilterState, expectedEnabled: Bool, serviceStatus: UrlFilterServiceStatus = .ok
  ) -> UrlFilterRowStatus {
    guard expectedEnabled else { return .off }
    switch state {
    case .notSetUp: return .waitingForSetup
    case .off: return .switchedOff
    case .on, .starting: return .on
    case .fault(.stateUnavailable): return .unknown
    case .fault: return serviceStatus == .ok ? .notWorking : .serviceProblem
    }
  }

  /// The row's button; nil = none.
  public var action: UrlFilterRowAction? {
    switch self {
    case .off, .on, .serviceProblem, .unknown: nil
    case .waitingForSetup: .setUp
    case .switchedOff: .turnBackOn
    case .notWorking: .tryAgain
    }
  }
}

/// What the M9 row offers (plan 08 §4.5).
public enum UrlFilterRowAction: String, Sendable, Hashable, CaseIterable {
  /// The just-in-time setup sheet (never during onboarding).
  case setUp
  /// `setEnabled(true)` again (Apple may ask for consent again: device test 6).
  case turnBackOn
  /// Re-save the configuration (`install`).
  case tryAgain
}
