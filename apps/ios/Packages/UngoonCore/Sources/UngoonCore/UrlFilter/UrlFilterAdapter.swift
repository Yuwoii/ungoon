import Foundation

// Lane U (plan 08 §4.1, plan 10 U1, ADR-0004 draft): the big website list through Apple's URL filter
// (`NEURLFilterManager`). Everything in this folder is pure Swift: no NetworkExtension, no file I/O, no clock. Sites,
// keys and categories stay on the device (D7); only `UrlFilterHeartbeatState` may ever be mapped to a backend enum,
// and that wiring (with its migration and allowlist entry) is slice U5, not this one.

/// Why the URL filter is not working (plan 08 §6.2). Ungoon-level reasons, never an Apple error type. A fault is
/// shown to the user only; it never alerts the partner (owner answer 3, 2026-12-07).
public enum UrlFilterFault: String, Sendable, Hashable, CaseIterable {
  /// The filter is on but could not start because our server (gateway, issuer, PIR) or Apple's relay did not
  /// answer: the `serverSetupIncomplete` loop of the developer reports (plan 08 §12; UNVERIFIED as Apple behaviour).
  /// Also what a start that never finishes turns into (`UrlFilterTamperClassifier.startingGrace`).
  case serverNotReady
  /// The control-provider extension failed or was not found (`extensionNotFound`, plan 08 §4.2).
  case extensionFailed
  /// The system rejected the saved configuration.
  case invalidConfig
  /// Reading the configuration failed (for example `loadFromPreferences` in a background launch, Q8): nothing is
  /// known about the switch.
  case stateUnavailable
  /// Any other not-running state while the switch reads on.
  case unknown

  /// Whether this fault still tells that the user's switch is on. Only `stateUnavailable` says nothing about it:
  /// it can neither open nor close a switch-off episode.
  public var impliesSwitchOn: Bool { self != .stateUnavailable }
}

/// What Ungoon knows about the URL filter (plan 08 §4.1). Heartbeat words: `not_set_up`, `on`, `off`, `fault`
/// (`UrlFilterHeartbeatState`); `starting` exists on the device only.
public enum UrlFilterState: Sendable, Hashable {
  /// No configuration is installed (never set up, removed by Ungoon, or the app was deleted and reinstalled).
  case notSetUp
  /// The configuration exists and is enabled; the system is still starting it (fetching the prefilter, getting
  /// tokens, loading the PIR parameters).
  case starting
  /// Enabled and running.
  case on  // swiftlint:disable:this identifier_name
  /// The configuration exists but is disabled (switched off in Settings, or by Ungoon itself; the meta tells).
  case off
  /// Enabled but not running, or the state could not be read.
  case fault(UrlFilterFault)

  /// The system has the filter switched on (also while it is starting or broken). nil = unknown.
  public var isSwitchOn: Bool? {
    switch self {
    case .notSetUp, .off: false
    case .starting, .on: true
    case .fault(let fault): fault.impliesSwitchOn ? true : nil
    }
  }
}

/// The system's run state of the filter, mirrored without the Apple type (`NEURLFilterManager.Status`; the case
/// list is taken from Apple's API page, its exact spelling is **UNVERIFIED** until slice U3).
public enum UrlFilterRunState: String, Sendable, Hashable, CaseIterable {
  case invalid
  case stopped
  case starting
  case running
  case stopping
}

/// Why the system last stopped the filter, as far as Ungoon cares (`lastDisconnectError`, which may be stale, plan
/// 08 §4.1). The mapping from Apple's error codes lives in the real adapter (slice U5) and is **UNVERIFIED** until
/// the spike's device test 5 recorded it.
public enum UrlFilterDisconnectReason: String, Sendable, Hashable, CaseIterable {
  case serverSetupIncomplete
  case extensionNotFound
  case extensionFailed
  case invalidConfiguration
  case other
}

/// One raw read of the system state (`loadFromPreferences` + `isEnabled` + `status` + `lastDisconnectError`),
/// before Ungoon's own memory is applied. Apple-free, so the mapping is tested on Linux.
public struct UrlFilterReading: Sendable, Hashable {
  /// `loadFromPreferences` failed: nothing is known.
  public var loadFailed: Bool
  /// A configuration of this app is installed.
  public var isConfigured: Bool
  public var isEnabled: Bool
  public var runState: UrlFilterRunState
  public var lastDisconnect: UrlFilterDisconnectReason?

  public init(
    loadFailed: Bool = false, isConfigured: Bool, isEnabled: Bool,
    runState: UrlFilterRunState, lastDisconnect: UrlFilterDisconnectReason? = nil
  ) {
    self.loadFailed = loadFailed
    self.isConfigured = isConfigured
    self.isEnabled = isEnabled
    self.runState = runState
    self.lastDisconnect = lastDisconnect
  }

  public static let unavailable = UrlFilterReading(
    loadFailed: true, isConfigured: false, isEnabled: false, runState: .invalid)
}

extension UrlFilterState {
  /// Plan 08 §6.2: `isEnabled == false` is "off" (switched off, or Ungoon's own change; the classifier tells
  /// them apart with the meta); `status` not running while `isEnabled == true` is a fault. A failed read is a
  /// fault, never "off": only a real "disabled" answer may lead to a partner alert. Whether a Settings switch-off
  /// really reads as `isEnabled == false` is **UNVERIFIED** (device test 5, hard gate for slice U5).
  public static func resolve(_ reading: UrlFilterReading) -> UrlFilterState {
    if reading.loadFailed { return .fault(.stateUnavailable) }
    guard reading.isConfigured else { return .notSetUp }
    guard reading.isEnabled else { return .off }
    switch reading.runState {
    case .running: return .on
    case .starting: return .starting
    case .invalid: return .fault(.invalidConfig)
    case .stopped, .stopping:
      switch reading.lastDisconnect {
      case .serverSetupIncomplete: return .fault(.serverNotReady)
      case .extensionNotFound, .extensionFailed: return .fault(.extensionFailed)
      case .invalidConfiguration: return .fault(.invalidConfig)
      case .other, nil: return .fault(.unknown)
      }
    }
  }
}

/// Errors the adapter can report. No Apple types cross the seam (ADR-0004).
public enum UrlFilterError: Error, Sendable, Equatable, CaseIterable {
  /// `install`: the configuration failed `UrlFilterConfig.validate` or the system rejected it.
  case invalidConfig
  /// `install` / `setEnabled(true)`: the user declined Apple's consent (allow, passcode, Settings).
  case consentDenied
  /// `install` / `setEnabled` / `remove`: `saveToPreferences` / `removeFromPreferences` failed.
  case saveFailed
  /// `setEnabled` / `resetCache`: there is no configuration to change.
  case notConfigured
  /// `resetCache`: the system call failed.
  case resetFailed
}

/// What `install` hands the system (plan 08 §4.1 steps 2–4). Hosts only: no path, no port, no trailing slash
/// (iOS 26.4+ rule; the same hosts as the app's `NSPIRConfiguration`, enforced from iOS 27.3). There is no report
/// endpoint on purpose: Ungoon never sets `reportEndpoint` / `reportFormat` / `reportInterval` (plan 08 §4.1,
/// §7 item 6).
public struct UrlFilterConfig: Sendable, Hashable {
  /// Bundle identifier of the control provider extension (`UrlFilterFiles.extensionIdentifier`).
  public var controlProviderBundleIdentifier: String
  /// `https://pir.<domain>`.
  public var pirServerHost: String
  /// `https://issuer.<domain>`.
  public var privacyPassIssuerHost: String
  /// The shared app-wide bearer token (option B, plan 08 §3.5): public by design, never a per-user value.
  public var authenticationToken: String
  /// `shouldFailClosed` (scope disputed, device test 7).
  public var failClosed: Bool
  /// `prefilterFetchInterval` in seconds, always set explicitly (the docs disagree on the default).
  public var prefilterFetchInterval: TimeInterval

  /// Plan 08 §4.1: 45 min.
  public static let defaultPrefilterFetchInterval: TimeInterval = 2700

  public init(
    pirServerHost: String, privacyPassIssuerHost: String, authenticationToken: String,
    controlProviderBundleIdentifier: String = UrlFilterFiles.extensionIdentifier,
    failClosed: Bool = true,
    prefilterFetchInterval: TimeInterval = UrlFilterConfig.defaultPrefilterFetchInterval
  ) {
    self.pirServerHost = pirServerHost
    self.privacyPassIssuerHost = privacyPassIssuerHost
    self.authenticationToken = authenticationToken
    self.controlProviderBundleIdentifier = controlProviderBundleIdentifier
    self.failClosed = failClosed
    self.prefilterFetchInterval = prefilterFetchInterval
  }

  /// Checks the shape before anything reaches the system: two `https://host` values (no path, query, port, user
  /// info or trailing slash, no IP literal), a non-empty token, the extension identifier, a positive interval.
  /// Development builds that point at an `http://<ip>:<port>` staging server are a spike question (Q2) and are
  /// not accepted here.
  public func validate() throws(UrlFilterError) {
    guard Self.isHostOnlyHTTPS(pirServerHost), Self.isHostOnlyHTTPS(privacyPassIssuerHost),
      !authenticationToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      controlProviderBundleIdentifier == UrlFilterFiles.extensionIdentifier,
      prefilterFetchInterval > 0
    else { throw .invalidConfig }
  }

  /// `https://` + a canonical domain (`UrlFilterHost.canonical` returns it unchanged), nothing else.
  static func isHostOnlyHTTPS(_ value: String) -> Bool {
    let prefix = "https://"
    guard value.hasPrefix(prefix) else { return false }
    let host = String(value.dropFirst(prefix.count))
    guard case .success(let canonical) = UrlFilterHost.canonical(host) else { return false }
    return canonical == host
  }
}

/// The only way UngoonCore and the app touch Apple's URL filter (plan 08 §4.1, ADR-0004).
///
/// The real adapter (`NEURLFilterAdapter`, slice U5) lives in the app target behind `#if UNGOON_URL_FILTER`, in a
/// separate device spec (`project.urlfilter.yml`), never in `project.yml` or `project.screentime.yml` before Apple
/// has onboarded the server. `FakeUrlFilterAdapter` serves the Simulator, previews and tests. Implementations never
/// see, log or upload a URL, a key or a category (D7): the system's extension decides, the app only reads states.
public protocol UrlFilterAdapter: Sendable {
  /// One read of the system state (`UrlFilterState.resolve`). A failed read is `.fault(.stateUnavailable)`.
  func status() async -> UrlFilterState
  /// Validates and saves the configuration and switches the filter on (Apple's consent flow: allow, passcode,
  /// Settings). "Configuration unchanged" counts as success.
  func install(_ config: UrlFilterConfig) async throws(UrlFilterError)
  /// Ungoon's own switch. Write `UrlFilterMeta.expecting(_:)` **before** calling it.
  func setEnabled(_ isOn: Bool) async throws(UrlFilterError)
  /// Removes the configuration (exit plan, kill flag: plan 08 §3.8).
  func remove() async throws(UrlFilterError)
  /// `resetPIRCache()` after a category was weakened or the dataset version changed (plan 08 §4.5). Never in the
  /// same moment as Supabase traffic (no-join rule, §7 item 4): the caller delays it.
  func resetCache() async throws(UrlFilterError)
  /// State changes pushed by the system (`handleStatusChange`). The stream may stay silent: callers still read
  /// `status()` on every foreground and in the heartbeat run.
  func statusChanges() async -> AsyncStream<UrlFilterState>
}

/// Names shared by the app, the extension and the list pipeline (plan 08 §3.1, §4.2, §4.3).
public enum UrlFilterFiles {
  /// Bundle identifier of the control provider extension (plan 08 §4.3; App ID registration is owner action O3).
  public static let extensionIdentifier = "ch.phish.ungoon.URLFilter"
  /// The PIR use case name (plan 08 §3.1). On the never-change list after onboarding (§3.3).
  public static let pirUseCase = "ch.phish.ungoon.url.filtering"
  /// Folder inside the App Group container.
  public static let folder = "urlfilter"
  /// App Group: `UrlFilterMeta`.
  public static let metaFile = "meta.json"
}
