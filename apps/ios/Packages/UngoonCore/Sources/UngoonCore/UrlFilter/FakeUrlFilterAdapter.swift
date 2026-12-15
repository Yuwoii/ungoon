import Foundation

/// In-memory adapter for the Simulator, previews and tests (plan 08 §4.1, ADR-0004). It plays what the plan expects
/// from the device (all of it **UNVERIFIED** until the spike, slice U3): a start needs the server, so a filter that
/// starts during a service outage stays broken until the service is back and it starts again; a running filter
/// survives an outage until the next restart; a Settings switch-off reads as disabled; deleting the app removes the
/// configuration. Scriptable: consent denial, save failures, unreadable state, extension failure.
public actor FakeUrlFilterAdapter: UrlFilterAdapter {
  public private(set) var isConfigured: Bool
  public private(set) var isEnabled: Bool
  public private(set) var runState: UrlFilterRunState
  public private(set) var lastDisconnect: UrlFilterDisconnectReason?
  /// The last configuration `install` accepted.
  public private(set) var config: UrlFilterConfig?
  /// Our server (gateway, issuer, PIR) and Apple's relay answer.
  public private(set) var isServiceUp = true
  /// The control provider extension works.
  public private(set) var isExtensionHealthy = true
  public private(set) var statusCallCount = 0
  public private(set) var installCallCount = 0
  public private(set) var resetCacheCallCount = 0

  private var stateUnavailable = false
  private var denyConsentNext = false
  private var saveFailures = 0
  private var continuations: [UUID: AsyncStream<UrlFilterState>.Continuation] = [:]

  /// - Parameter state: the state to start in. `.starting` and `.fault` start configured and enabled.
  public init(state: UrlFilterState = .notSetUp) {
    isConfigured = state != .notSetUp
    isEnabled = state.isSwitchOn ?? true
    lastDisconnect = nil
    switch state {
    case .notSetUp:
      isEnabled = false
      runState = .invalid
    case .off: runState = .stopped
    case .on: runState = .running
    case .starting: runState = .starting
    case .fault(let fault):
      runState = .stopped
      switch fault {
      case .serverNotReady:
        isServiceUp = false
        lastDisconnect = .serverSetupIncomplete
      case .extensionFailed:
        isExtensionHealthy = false
        lastDisconnect = .extensionFailed
      case .invalidConfig: runState = .invalid
      case .stateUnavailable:
        stateUnavailable = true
        runState = .running
      case .unknown: lastDisconnect = .other
      }
    }
  }

  // MARK: Script

  /// The user switches the filter off (or on) in Settings, not through Ungoon.
  public func switchInSettings(on isOn: Bool) {
    guard isConfigured else { return }
    isEnabled = isOn
    if isOn { start() } else { stop(reason: nil) }
  }

  /// Our server or Apple's relay goes down / comes back. A running filter keeps running until it restarts.
  public func setServiceUp(_ isUp: Bool) { isServiceUp = isUp }

  /// The extension breaks (or works again) from the next start.
  public func setExtensionHealthy(_ isHealthy: Bool) { isExtensionHealthy = isHealthy }

  /// A phone restart (also an app or OS update, a configuration save): the filter starts from scratch.
  public func restart() {
    guard isConfigured, isEnabled else { return }
    start()
  }

  /// The system retries a start (the `serverSetupIncomplete` loop), for example after the service is back.
  public func retryStart() { restart() }

  /// The user deletes the configuration under Settings › VPN & Device Management while Ungoon stays installed:
  /// the configuration is gone like after `deleteApp`, but the app's meta survives (device test 5).
  public func removeInSettings() { deleteApp() }

  /// Delete + reinstall: the configuration is gone (no `stop` is ever reported, plan 08 §6.1).
  public func deleteApp() {
    isConfigured = false
    isEnabled = false
    runState = .invalid
    lastDisconnect = nil
    config = nil
    publish()
  }

  /// `status()` answers `.fault(.stateUnavailable)` while set (a failed `loadFromPreferences`, Q8).
  public func setStateUnavailable(_ value: Bool) { stateUnavailable = value }

  /// The next `install` / `setEnabled(true)` is declined by the user.
  public func denyNextConsent() { denyConsentNext = true }

  /// The next `times` saves (install, setEnabled, remove) fail.
  public func failNextSave(times: Int = 1) { saveFailures += max(0, times) }

  // MARK: UrlFilterAdapter

  public func status() async -> UrlFilterState {
    statusCallCount += 1
    return currentState
  }

  public func install(_ config: UrlFilterConfig) async throws(UrlFilterError) {
    installCallCount += 1
    try config.validate()
    try consumeSaveFailure()
    if denyConsentNext {
      denyConsentNext = false
      throw .consentDenied
    }
    self.config = config
    isConfigured = true
    isEnabled = true
    start()
  }

  public func setEnabled(_ isOn: Bool) async throws(UrlFilterError) {
    guard isConfigured else { throw .notConfigured }
    try consumeSaveFailure()
    if isOn, !isEnabled, denyConsentNext {
      denyConsentNext = false
      throw .consentDenied
    }
    isEnabled = isOn
    if isOn { start() } else { stop(reason: nil) }
  }

  public func remove() async throws(UrlFilterError) {
    try consumeSaveFailure()
    isConfigured = false
    isEnabled = false
    runState = .invalid
    lastDisconnect = nil
    config = nil
    publish()
  }

  public func resetCache() async throws(UrlFilterError) {
    guard isConfigured else { throw .notConfigured }
    resetCacheCallCount += 1
  }

  public func statusChanges() async -> AsyncStream<UrlFilterState> {
    let (stream, continuation) = AsyncStream.makeStream(of: UrlFilterState.self)
    let id = UUID()
    continuations[id] = continuation
    continuation.onTermination = { [weak self] _ in
      Task { await self?.dropContinuation(id) }
    }
    return stream
  }

  // MARK: Private

  private var currentState: UrlFilterState {
    if stateUnavailable { return .fault(.stateUnavailable) }
    return UrlFilterState.resolve(
      UrlFilterReading(
        isConfigured: isConfigured, isEnabled: isEnabled, runState: runState,
        lastDisconnect: lastDisconnect))
  }

  private func start() {
    if !isExtensionHealthy {
      stop(reason: .extensionFailed)
    } else if !isServiceUp {
      stop(reason: .serverSetupIncomplete)
    } else {
      runState = .running
      lastDisconnect = nil
      publish()
    }
  }

  private func stop(reason: UrlFilterDisconnectReason?) {
    runState = .stopped
    lastDisconnect = reason
    publish()
  }

  private func consumeSaveFailure() throws(UrlFilterError) {
    guard saveFailures > 0 else { return }
    saveFailures -= 1
    throw .saveFailed
  }

  private func publish() {
    let state = currentState
    for continuation in continuations.values { continuation.yield(state) }
  }

  private func dropContinuation(_ id: UUID) { continuations[id] = nil }
}
