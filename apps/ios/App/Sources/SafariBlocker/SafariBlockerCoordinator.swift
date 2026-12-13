import Foundation
import Observation
import UngoonCore

/// What the Safari list is built from (plan 09 §5.2): the lists the enabled modules switch on and their own sites,
/// oldest first (all day, owner decision 2026-12-09). Device-only (D7).
nonisolated struct SafariBlockerInputs: Sendable, Equatable {
  var categories: Set<SafariBlockerCategory> = []
  var ownSites: [String] = []

  static let none = SafariBlockerInputs()

  /// Ungoon wants the list on (`SafariBlockerSync.expectedEnabled`).
  var expectedEnabled: Bool {
    SafariBlockerSync.expectedEnabled(categories: categories, ownSites: ownSites)
  }
}

/// Counts of the rule file last built (counts only, never a site).
nonisolated struct SafariBlockerRuleSummary: Sendable, Equatable {
  /// Distinct sites in the rules (lists + own sites).
  var domainCount: Int
  /// Rules in the file, the canary included.
  var ruleCount: Int
}

/// What a tap on "Open Safari settings" led to (plan 09 §9.1).
nonisolated enum SafariBlockerSettingsOutcome: Sendable, Equatable {
  case opened
  /// Too soon after the last call: show "wait a few seconds" instead of a dead button.
  case wait(seconds: TimeInterval)
  /// Settings could not be opened (not in the foreground, or a build without the extension).
  case unavailable
}

/// The Safari content blocker's one store (plan 09 §6.1, §7; ADR-0003): it runs the call order UngoonCore's types
/// were written for and holds what the M9 row, the setup sheet and "Test now" show. Every rule is UngoonCore's
/// (`SafariBlockerSync`, `SafariBlockerReloadGate`, `SafariBlockerTamperClassifier`, `SafariBlockerRowStatus`,
/// `SafariBlockerSettingsThrottle`); this class only orders the calls and keeps `blocker/meta.json` in step.
///
/// It never talks to the partner: `detect()` returns the decision and `AppModel` acts on it (tamper report,
/// heartbeat). A fault never leaves this object as anything but a state for the user.
///
/// The meta is never held across an `await`: every change is applied to the current value and saved at once, so a
/// state read that runs while a reload is in flight cannot be overwritten by the reload's result.
@Observable
final class SafariBlockerCoordinator {
  @ObservationIgnored private let adapter: any SafariBlockerAdapter
  @ObservationIgnored private let metaStore: any SafariBlockerMetaStore
  @ObservationIgnored private let listSource: any SafariBlockerListSource
  @ObservationIgnored private let pacing: any SafariBlockerPacing
  @ObservationIgnored private let backgroundTime: any BackgroundTimeClient

  /// `blocker/meta.json`; nil until it could be read (a locked phone before the first unlock, or no App Group).
  private(set) var meta: SafariBlockerMeta?
  /// The meta was read from the file, or a sync wrote what Ungoon wants into it. False while `meta` is only the
  /// `.initial` stand-in for a missing file (review M2).
  @ObservationIgnored private(set) var isMetaKnown = false
  /// The settled state of the last read (`SafariBlockerTamperResult.state`); nil before the first read.
  private(set) var state: SafariBlockerState?
  /// The last reload gave up after its retry (`SafariBlockerReloadGate.fault`); nil after a reload that worked.
  private(set) var reloadFault: SafariBlockerFault?
  /// Rules are being built or loaded.
  private(set) var isSyncing = false
  /// The last "Test now" result of this app run; cleared when new rules were loaded.
  private(set) var lastTest: SafariBlockerTestResult?
  /// Version, date and sizes of the bundled lists; nil until they were read (the first sync or `loadListInfo`).
  private(set) var listInfo: SafariBlockerListInfo?
  /// Counts of the rule file last built; nil before the first sync.
  private(set) var ruleSummary: SafariBlockerRuleSummary?
  /// Why the last reload ran (a reason, never a site); nil when no reload ran in this app run.
  private(set) var lastReloadReason: SafariBlockerReloadReason?

  /// How long one read of Safari's switch may take (`detect`). On the device the call answered at once in every
  /// test; in a system-launched background task it was never observed (plan 09 §11 test 9).
  static let defaultStateReadTimeout: TimeInterval = 5
  @ObservationIgnored var stateReadTimeout = SafariBlockerCoordinator.defaultStateReadTimeout

  @ObservationIgnored private var gate = SafariBlockerReloadGate()
  @ObservationIgnored private var wanted = SafariBlockerInputs.none
  @ObservationIgnored private var forceReload = false
  @ObservationIgnored private var pump: Task<Void, Never>?
  @ObservationIgnored private var bundle: SafariBlockerListBundle?
  /// The fingerprint of the rules for `inputs`, so a foreground with nothing changed builds nothing.
  @ObservationIgnored private var built: (inputs: SafariBlockerInputs, fingerprint: String)?

  init(
    adapter: any SafariBlockerAdapter, metaStore: any SafariBlockerMetaStore,
    listSource: any SafariBlockerListSource, pacing: any SafariBlockerPacing,
    backgroundTime: any BackgroundTimeClient
  ) {
    self.adapter = adapter
    self.metaStore = metaStore
    self.listSource = listSource
    self.pacing = pacing
    self.backgroundTime = backgroundTime
  }

  convenience init(environment: AppEnvironment) {
    self.init(
      adapter: environment.safari.adapter, metaStore: environment.safari.meta,
      listSource: environment.safari.lists, pacing: environment.safari.pacing,
      backgroundTime: environment.backgroundTime)
  }

  // MARK: Derived

  /// Ungoon wants the list on; false until the meta is read.
  var expectedEnabled: Bool { meta?.expectedEnabled ?? false }

  /// A switch-off was told to the partner and the switch was not seen on since (one open episode). False for a
  /// switch that went off while the list was not wanted: that is never reported (plan 09 §7.2).
  var isSwitchOffReported: Bool { meta?.switchedOffReported ?? false }

  /// The M9 row (`SafariBlockerRowStatus.resolve`); nil before the first state read.
  var rowStatus: SafariBlockerRowStatus? {
    guard let state else { return nil }
    return SafariBlockerRowStatus.resolve(
      state: state, expectedEnabled: expectedEnabled, reloadFault: reloadFault, lastTest: lastTest)
  }

  /// The one word the heartbeat may carry (plan 09 §8): the settled state through
  /// `SafariBlockerTamperClassifier.reportableState`, never the raw adapter state. nil = not known, the field is
  /// left out. Review M2: also nil while the meta is not known (`isMetaKnown`), so a background run that found no
  /// `meta.json` (first run after the update, before any sync) never sends `not_set_up`, which would close an open
  /// switch-off episode on the server.
  var heartbeatState: WireWebBlockerState? {
    guard isMetaKnown, let state, let meta else { return nil }
    switch SafariBlockerTamperClassifier.reportableState(state, meta: meta) {
    case .notSetUp: return .notSetUp
    case .on: return .on
    case .off: return .off
    case .fault: return .fault
    }
  }

  // MARK: Sync (call order 1 and 2)

  /// Starts a sync without waiting for it. The expectation (`SafariBlockerMeta.expecting`) is saved before this
  /// returns, so a state read that follows already knows about Ungoon's own change. While a sync runs, the newest
  /// inputs replace the older ones and are loaded once it is done (folded, never queued).
  ///
  /// It runs whatever the switch reads: the file must be on disk before the user turns the switch on, and after
  /// delete + reinstall the switch reads on while the file is gone (plan 09 §9.1).
  /// - Parameter force: the row's "Try again": reload even when the rule bytes are unchanged, and forget the last
  ///   test.
  func startSync(_ inputs: SafariBlockerInputs, force: Bool = false) {
    guard loadMeta() else { return }
    wanted = inputs
    if force {
      forceReload = true
      lastTest = nil
    }
    updateMeta { $0.expecting(inputs.expectedEnabled) }
    isMetaKnown = true
    guard pump == nil else { return }
    isSyncing = true
    pump = Task { [weak self] in
      await self?.runPump()
      self?.pump = nil
      self?.isSyncing = false
    }
  }

  /// `startSync`, then waits until the rules are loaded or the reload gave up.
  func sync(_ inputs: SafariBlockerInputs, force: Bool = false) async {
    startSync(inputs, force: force)
    await waitUntilIdle()
  }

  /// Returns when no sync is running.
  func waitUntilIdle() async {
    while let running = pump { await running.value }
  }

  /// Reads the bundled lists' version, date and sizes for display (the first sync does it too).
  func loadListInfo() async { _ = await listBundle() }

  private func runPump() async {
    // A change made just before the app leaves the screen still reaches Safari.
    let endBackgroundTime = backgroundTime.begin(name: "safari-blocker-sync")
    defer { endBackgroundTime() }
    let bundled = await listBundle().lists
    while true {
      let inputs = wanted
      var rules: Data?
      if built?.inputs != inputs {
        let fresh = await Self.build(inputs, lists: bundled)
        built = (inputs, fresh.fingerprint)
        ruleSummary = fresh.summary
        rules = fresh.data
      }
      guard let fingerprint = built?.fingerprint else { return }
      let hasStoredRules = await adapter.hasStoredRules()
      guard let meta else { return }
      if inputs != wanted {
        // Newer inputs arrived while these were built: start over with them (a forced reload stays asked for).
        continue
      }
      // Taken here, after the last wait before the decision: a "Try again" that arrives while this pass builds the
      // rules or looks for the file is served by this pass, never dropped and never left over for a later sync.
      let force = forceReload
      forceReload = false
      let plan = SafariBlockerSync.plan(
        meta: meta, fingerprint: fingerprint, listVersion: bundled.version,
        hasStoredRules: hasStoredRules)
      guard plan.reload != nil || force else {
        // The stored rules are current: no reload. Same as saving `plan.metaWhenDone`, on the current meta.
        updateMeta { $0.recordingApplied(fingerprint: fingerprint, listVersion: bundled.version) }
        reloadFault = nil
        return
      }
      lastReloadReason = plan.reload ?? lastReloadReason
      let data: Data
      if let rules {
        data = rules
      } else {
        data = await Self.build(inputs, lists: bundled).data
      }
      // Review H3: what was applied is unknown from here until the reload worked. Saved before the write, so a
      // failed reload, or a process killed between the write and the reload, is planned again by the next sync.
      updateMeta { $0.recordingReloadStarted() }
      gate.request()
      if await runGate(rules: data) {
        // Only after a reload that worked; never after a failure (the next sync then plans the reload again).
        updateMeta { $0.recordingApplied(fingerprint: fingerprint, listVersion: bundled.version) }
        reloadFault = nil
        lastTest = nil
      } else {
        reloadFault = gate.fault ?? .reloadFailed
      }
      if inputs == wanted && !forceReload { return }
    }
  }

  /// Follows `SafariBlockerReloadGate`: spacing between reloads, one retry, then a fault. True when the rules were
  /// handed to Safari without an error (which does not prove they are loaded, plan 09 §9.1).
  private func runGate(rules: Data) async -> Bool {
    // Each request needs at most `maxAttempts` reloads with a wait before each; the bound only guards against a
    // clock that does not move.
    for _ in 0..<(gate.policy.maxAttempts * 2 + 2) {
      switch gate.next(now: pacing.now) {
      case .reload:
        do {
          try await adapter.apply(rules)
          gate.finished(error: nil, at: pacing.now)
        } catch {
          gate.finished(error: error, at: pacing.now)
        }
      case .wait(let until):
        await pacing.sleep(seconds: max(0.05, until.timeIntervalSince(pacing.now)))
      case .idle:
        return true
      case .fault, .inFlight:
        return false
      }
    }
    return false
  }

  private func listBundle() async -> SafariBlockerListBundle {
    if let bundle { return bundle }
    let loaded = await listSource.load()
    bundle = loaded
    listInfo = loaded.info
    return loaded
  }

  private nonisolated struct Built: Sendable {
    let data: Data
    let fingerprint: String
    let summary: SafariBlockerRuleSummary
  }

  /// About 46,000 sites and a SHA-256 over the file: off the main actor.
  @concurrent
  private nonisolated static func build(
    _ inputs: SafariBlockerInputs, lists: SafariBlockerLists
  ) async -> Built {
    let set = SafariBlockerRules.ruleSet(
      categories: inputs.categories, ownSites: inputs.ownSites, lists: lists)
    return Built(
      data: set.data, fingerprint: set.fingerprint,
      summary: SafariBlockerRuleSummary(domainCount: set.domainCount, ruleCount: set.ruleCount))
  }

  // MARK: Detection (call order 3)

  /// One read of the switch, classified with the meta (`SafariBlockerTamperClassifier`, plan 09 §7.2). The new
  /// meta is saved **before** this returns the decision, so a switch-off is acted on once. The caller acts:
  /// `.alertPartnerSwitchedOff` → tamper report, `.notifyPartnerRestored` → heartbeat; `.showFaultToUser` stays here
  /// as `state`.
  func detect() async -> SafariBlockerTamperDecision {
    guard loadMeta() else { return .nothing }
    // Bounded: the background check-in waits for this read before its heartbeat. A system call that never
    // answers must not cost that heartbeat (the partner would then hear "silent" after 36 h). No answer in time
    // is "not known", a fault, which is never a partner alert (plan 09 §7.2).
    let reading = await FirstAnswer.value(
      within: stateReadTimeout, otherwise: SafariBlockerState.fault(.stateUnavailable)
    ) { [adapter] in await adapter.state() }
    guard let meta else { return .nothing }
    let result = SafariBlockerTamperClassifier.classify(state: reading, meta: meta)
    updateMeta { _ in result.meta }
    state = result.state
    return result.decision
  }

  // MARK: Settings (call order 6)

  /// Whether "Open Safari settings" may call the system now.
  var settingsDecision: SafariBlockerSettingsDecision {
    SafariBlockerSettingsThrottle.decision(meta: meta ?? .initial, now: pacing.now)
  }

  /// Opens Settings on the extension's page, unless the last call was less than 15 s ago. The call time is kept
  /// after a success and after the system's own rate limit (its window is then evidently still running).
  func openSettings() async -> SafariBlockerSettingsOutcome {
    _ = loadMeta()
    if case .wait(let seconds) = settingsDecision { return .wait(seconds: seconds) }
    do {
      try await adapter.openSettings()
      updateMeta { $0.recordingSettingsOpen(at: pacing.now) }
      return .opened
    } catch {
      guard error == .settingsRateLimited else { return .unavailable }
      updateMeta { $0.recordingSettingsOpen(at: pacing.now) }
      return .wait(seconds: SafariBlockerSettingsThrottle.minimumInterval)
    }
  }

  // MARK: "Test now" (call order 7)

  /// Keeps the result of one "Test now" run (the two loads of the visible Safari sheet).
  @discardableResult
  func recordTest(_ probe: SafariBlockerProbe) -> SafariBlockerTestResult {
    lastTest = probe.result
    return probe.result
  }

  // MARK: Meta

  /// Reads the meta once. False while it cannot be read: nothing is concluded, saved or reported then.
  private func loadMeta() -> Bool {
    if meta != nil { return true }
    switch metaStore.load() {
    case .loaded(let stored):
      meta = stored
      isMetaKnown = true
    case .missing: meta = .initial
    case .unreadable: return false
    }
    return true
  }

  private func updateMeta(_ change: (SafariBlockerMeta) -> SafariBlockerMeta) {
    guard let current = meta else { return }
    let next = change(current)
    guard next != current else { return }
    meta = next
    metaStore.save(next)
  }
}

#if DEBUG
  extension SafariBlockerCoordinator {
    /// Previews: puts the store into a state without any adapter call.
    func debugSeed(
      state: SafariBlockerState?, meta: SafariBlockerMeta, reloadFault: SafariBlockerFault? = nil,
      lastTest: SafariBlockerTestResult? = nil, listInfo: SafariBlockerListInfo? = nil,
      isSyncing: Bool = false
    ) {
      self.state = state
      self.meta = meta
      self.isMetaKnown = true
      self.reloadFault = reloadFault
      self.lastTest = lastTest
      self.listInfo = listInfo ?? self.listInfo
      self.isSyncing = isSyncing
    }
  }
#endif
