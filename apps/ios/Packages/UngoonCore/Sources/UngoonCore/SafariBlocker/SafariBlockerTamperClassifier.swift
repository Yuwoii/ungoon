import Foundation

/// What M9's "Safari list" row shows (note 09 §6.4): Off · Not set up · On · Switched off in Settings · Not working.
public enum SafariBlockerStatus: Sendable, Hashable {
  /// No category and no own site uses the Safari list (Ungoon does not want it on).
  case off
  /// Wanted, but never seen on: setup sheet.
  case notSetUp
  case on
  /// Was on, Safari's main switch is off now: repair button.
  case switchedOff
  /// State call / write / reload failed: "Try again". Never told to the partner.
  case notWorking(SafariBlockerFault)
}

/// What the partner hears (note 09 §7.2). There is no "service problem" signal in v1: the design has no Ungoon
/// service (lists ship with the app).
public enum SafariBlockerPartnerSignal: Sendable, Hashable {
  case none
  /// Told at once: tamper report `web_blocker_off` ("{name}'s Safari website list was switched off."). No site, no
  /// category.
  case switchedOff
  /// Quiet "restored" (reuses `protection_restored`); only after a `switchedOff` was signalled.
  case restored
}

/// What the classifier remembers between runs (App Group `blocker/meta.json`). Holds no domain and no category.
public struct SafariBlockerRecord: Sendable, Codable, Hashable {
  /// The last definite state seen while the blocker was wanted: `.notSetUp`, `.on` or `.off`, never `.fault`
  /// (a fault keeps the previous value).
  public var lastKnown: SafariBlockerState
  /// A `switchedOff` was signalled and no `restored` yet.
  public var partnerAlertOpen: Bool

  public init(lastKnown: SafariBlockerState = .notSetUp, partnerAlertOpen: Bool = false) {
    self.lastKnown = lastKnown
    self.partnerAlertOpen = partnerAlertOpen
  }

  /// Fresh install (also after delete + reinstall: the App Group is gone with the app).
  public static let initial = SafariBlockerRecord()
}

/// One classification.
public struct SafariBlockerVerdict: Sendable, Hashable {
  /// M9 row.
  public var status: SafariBlockerStatus
  /// Partner signal to send now (at most once per transition).
  public var partner: SafariBlockerPartnerSignal
  /// The value for `heartbeats.web_blocker_state` (§8). Never `.off` unless a switch-off of a blocker that was on
  /// while wanted was seen, so the server rule (`off` → open episode) agrees with the device.
  public var heartbeat: SafariBlockerState
  /// Store this for the next run.
  public var record: SafariBlockerRecord
}

/// Note 09 §7.2 truth table (owner rules 2026-12-07/08). Pure: no clock, no I/O.
///
/// | Situation | Status | Partner |
/// |---|---|---|
/// | Switched off in Settings (was on, Ungoon still wants it on) | switchedOff | switchedOff, once |
/// | Ungoon's own change (no category / own site wants it, `expectedEnabled` false) | off | none |
/// | Fault (state call error; write / reload error) | notWorking | none, record kept |
/// | Back on after "switched off" | on | restored, once |
/// | Never set up (never seen on while wanted) | notSetUp | none |
/// | Service problem | — (no service in v1) | — |
public enum SafariBlockerTamperClassifier {
  /// - Parameters:
  ///   - record: what the previous run stored (`.initial` on first launch).
  ///   - current: the adapter's state read, or `.fault(error.fault)` when this run's apply failed. `.notSetUp` from
  ///     an adapter counts as "switch off".
  ///   - expectedEnabled: whether Ungoon wants the blocker on (`SafariBlockerRules.isNeeded`); written by the app
  ///     before any change it makes itself (§7.3).
  public static func classify(
    record: SafariBlockerRecord, current: SafariBlockerState, expectedEnabled: Bool
  ) -> SafariBlockerVerdict {
    guard expectedEnabled else {
      // Ungoon's own change (a weakening through the gate, or never wanted): nothing to protect. The record
      // starts over, so a later switch-on is "not set up" until seen on. An already open partner alert stays
      // open on the server until a heartbeat says `on` (the weakening itself was reported through the gate).
      return SafariBlockerVerdict(
        status: .off, partner: .none, heartbeat: .notSetUp, record: .initial)
    }
    switch current {
    case .fault(let fault):
      return SafariBlockerVerdict(
        status: .notWorking(fault), partner: .none, heartbeat: current, record: record)
    case .on:
      return SafariBlockerVerdict(
        status: .on, partner: record.partnerAlertOpen ? .restored : .none, heartbeat: .on,
        record: SafariBlockerRecord(lastKnown: .on, partnerAlertOpen: false))
    case .off, .notSetUp:
      switch record.lastKnown {
      case .on:
        return SafariBlockerVerdict(
          status: .switchedOff, partner: .switchedOff, heartbeat: .off,
          record: SafariBlockerRecord(lastKnown: .off, partnerAlertOpen: true))
      case .off:
        return SafariBlockerVerdict(
          status: .switchedOff, partner: .none, heartbeat: .off, record: record)
      case .notSetUp, .fault:
        return SafariBlockerVerdict(
          status: .notSetUp, partner: .none, heartbeat: .notSetUp,
          record: SafariBlockerRecord(
            lastKnown: .notSetUp, partnerAlertOpen: record.partnerAlertOpen))
      }
    }
  }
}
