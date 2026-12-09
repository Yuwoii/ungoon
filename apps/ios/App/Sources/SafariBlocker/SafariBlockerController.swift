import Foundation
import Observation
import UngoonCore

/// Step 7 slice 3 (note 09 §6, §7; ADR-0003): the app's one owner of the Safari content blocker. `AppModel` holds it
/// and calls it at three points; M9 reads it. Every decision comes from UngoonCore (`SafariBlockerRules`,
/// `SafariBlockerTamperClassifier`, `SafariBlockerTestResult`); this class only orders the adapter calls and the
/// App Group meta.
///
/// - `noteModules(_:)` (every `AppModel.persist()`): when the categories or own sites of the enabled modules
///   changed, `expectedEnabled` is written to the App Group FIRST (§7.3: before any change Ungoon makes itself), then
///   the rules are rebuilt off the main actor and applied (write + reload, one retry, last good kept). That covers a
///   strengthening at once and a weakening after the M7 gate (WB-5, LV-10: `AppModel.commit` persists).
/// - `foreground(modules:)` (every foreground): the first one of a process always rebuilds, so a rule file lost by
///   delete + reinstall or a new list version after an app update is written again (§9.1); bytes whose reload
///   succeeded before (digest in the meta, review H3) are skipped without a reload (`applyRules`). Then one state
///   read and the classifier. The "Test now" after setup runs in its own task afterwards (review L1), so it never
///   delays the heartbeat.
/// - `background()` (BGTask heartbeat, also on a locked phone): state read and classifier only, no build.
///
/// A `switchedOff` verdict calls `onSwitchedOff` (the tamper report `web_blocker_off`). The heartbeat carries
/// `heartbeatValue` (`web_blocker_state`), so the server raises the alert even when that report fails, and a later
/// `on` resolves it (the quiet "restored"). Faults stay on this phone (owner rule). The switch is read on every check,
/// even with a standing write/reload fault (review M1), so a real switch-off is never hidden behind a fault. While
/// the meta is unknown (background run that could not read `meta.json`) the heartbeat leaves the field out (review
/// M2): `not_set_up` would close an open episode on the server.
///
/// Privacy (D7): the rule file holds the domains and lives only in the App Group; nothing here logs or sends a domain,
/// a category or the list. The heartbeat value and the tamper kind are states only.
@Observable
final class SafariBlockerController {
  /// What `openSettings()` did, for the setup sheet.
  enum SettingsOpenResult: Equatable {
    case opened
    /// Rate-limited (§9.1): "wait a few seconds".
    case wait(seconds: Int)
    case unavailable
  }

  /// Review L1: how long after "Open Safari settings" the next "on" still runs "Test now" by itself.
  static let testAfterSetupWindow: TimeInterval = 10 * 60

  /// The shipped lists' date and counts (M9); nil when the manifest is missing.
  let listSummary: SafariListSummary?
  /// The latest classification (nil until the first check of this process).
  private(set) var verdict: SafariBlockerVerdict?
  private(set) var meta: SafariBlockerMeta
  /// Set when writing or reloading the rules failed; cleared by the next success.
  private(set) var applyFault: SafariBlockerFault?
  /// True while a rule build + apply runs.
  private(set) var isApplying = false
  /// "Test now": running, and the last result of this process.
  private(set) var isTesting = false
  private(set) var lastTest: SafariBlockerTestResult?
  /// Own sites the builder had to leave out (above `SafariBlockerRules.ownSiteCap`; the edit check prevents it).
  private(set) var ownSitesOverCap = 0
  /// Called once per switch-off seen (verdict partner signal `.switchedOff`): AppModel sends `web_blocker_off`.
  @ObservationIgnored var onSwitchedOff: (() async -> Void)?

  @ObservationIgnored private let adapter: any SafariBlockerAdapter
  @ObservationIgnored private let metaStore: any SafariBlockerMetaStore
  @ObservationIgnored private let testRunner: any SafariBlockerTestRunner
  @ObservationIgnored private let lists: SafariListSource
  @ObservationIgnored private let retryDelay: Duration
  @ObservationIgnored private let autoTestDelay: Duration
  @ObservationIgnored private let now: () -> Date
  /// Review M2: the meta was read from the store, or is known from the modules (a foreground notes them). False only
  /// while nothing could be read (fresh install before the first foreground, or `meta.json` unreadable).
  @ObservationIgnored private(set) var isMetaKnown: Bool
  /// The input of the enabled modules as last noted, and the one whose rules are in the file now.
  @ObservationIgnored private var input: SafariBlockerInput?
  @ObservationIgnored private var appliedInput: SafariBlockerInput?
  /// Builds run one after another (never two reloads in quick succession, §6.1).
  @ObservationIgnored private var applyTask: Task<Void, Never>?
  /// No build before the first foreground of the process (a background run only reads the state).
  @ObservationIgnored private var canApply = false
  /// The user opened Settings from the setup sheet: until this time, the next foreground that reads "on" runs
  /// "Test now" once (§6.4; review L1: expires after `testAfterSetupWindow`).
  @ObservationIgnored private(set) var testAfterSetupUntil: Date?
  /// The "Test now" after setup (own task, review L1); tests await it.
  @ObservationIgnored private(set) var autoTestTask: Task<Void, Never>?

  /// - Parameters:
  ///   - retryDelay: wait before the one reload retry (2 s on the device).
  ///   - autoTestDelay: wait after reading "on" before the test after setup (review L1: Safari loads the rules
  ///     3–4 s after the switch goes on), and before its one retry.
  ///   - now: the clock for the setup-test window.
  init(
    adapter: any SafariBlockerAdapter, metaStore: any SafariBlockerMetaStore,
    testRunner: any SafariBlockerTestRunner, lists: SafariListSource,
    retryDelay: Duration = .seconds(2), autoTestDelay: Duration = .seconds(4),
    now: @escaping () -> Date = { Date() }
  ) {
    self.adapter = adapter
    self.metaStore = metaStore
    self.testRunner = testRunner
    self.lists = lists
    self.retryDelay = retryDelay
    self.autoTestDelay = autoTestDelay
    self.now = now
    listSummary = lists.summary
    let stored = metaStore.load()
    meta = stored ?? .initial
    isMetaKnown = stored != nil
  }

  // MARK: What M9 and the heartbeat read

  /// M9 row (note 09 §6.4). Before the first check: what the stored meta says.
  var status: SafariBlockerStatus {
    if let verdict { return verdict.status }
    return meta.expectedEnabled ? .notSetUp : .off
  }

  /// `heartbeats.web_blocker_state` (§8); nil before the first check of this process, and while the meta is unknown
  /// (review M2: the field is then left out rather than sending a `not_set_up` that would close an open episode).
  var heartbeatValue: WireWebBlockerState? {
    guard isMetaKnown else { return nil }
    return verdict.flatMap { WireWebBlockerState(rawValue: $0.heartbeat.wireValue) }
  }

  /// Kept for M9 and tests: a setup test is still pending (not expired).
  var testAfterSetup: Bool { testAfterSetupUntil.map { now() <= $0 } ?? false }

  // MARK: AppModel hooks

  /// Every `AppModel.persist()`: notes the enabled modules' categories and own sites. A change writes
  /// `expectedEnabled` at once and (after the first foreground) rebuilds + applies in order.
  /// Returns true when it queued a rebuild.
  @discardableResult
  func noteModules(_ modules: [Module]) -> Bool {
    let next = SafariBlockerInput(modules: modules)
    guard next != input else { return false }
    input = next
    if !isMetaKnown || meta.expectedEnabled != next.isNeeded {
      meta.expectedEnabled = next.isNeeded
      isMetaKnown = true
      metaStore.save(meta)
    }
    guard canApply else { return false }
    scheduleApply()
    return true
  }

  /// Every foreground (`AppModel.refresh`): rebuild if needed (always once per process), then classify. Returns the
  /// verdict (AppModel sends the heartbeat after this). The test after setup starts in its own task and is not
  /// awaited (review L1).
  @discardableResult
  func foreground(modules: [Module]) async -> SafariBlockerVerdict {
    canApply = true
    if !noteModules(modules), appliedInput != input { scheduleApply() }
    await applyTask?.value
    let verdict = await check()
    if let until = testAfterSetupUntil {
      if now() > until {
        testAfterSetupUntil = nil
      } else if verdict.status == .on {
        testAfterSetupUntil = nil
        startTestAfterSetup()
      }
    }
    return verdict
  }

  /// The BGTask heartbeat run (also on a locked phone, where the snapshot cannot be read): state read and
  /// classifier only. The meta comes from the App Group, readable after the first unlock.
  @discardableResult
  func background() async -> SafariBlockerVerdict {
    if !canApply {
      if let stored = metaStore.load() {
        meta = stored
        isMetaKnown = true
      } else if input == nil {
        isMetaKnown = false
      }
    }
    return await check()
  }

  // MARK: User actions (M9, setup sheet)

  /// M9 "Try again" (Not working): rebuild + apply again (with a reload, review H3), then re-read the state.
  func retry() async {
    appliedInput = nil
    forgetAppliedDigest()
    scheduleApply()
    await applyTask?.value
    await check()
  }

  /// Setup sheet "Open Safari settings": opens Settings on the extension's page (rate-limited, §9.1). On success the
  /// next foreground within `testAfterSetupWindow` that reads "on" runs "Test now" once.
  func openSettings() async -> SettingsOpenResult {
    do {
      try await adapter.openSettings()
      testAfterSetupUntil = now().addingTimeInterval(Self.testAfterSetupWindow)
      return .opened
    } catch .settingsRateLimited(let retryAfter) {
      return .wait(seconds: max(1, Int(retryAfter.rounded(.up))))
    } catch {
      return .unavailable
    }
  }

  /// "Test now" (§6.4): the built-rules canary in a visible Safari sheet, then the control page; when the canary
  /// opened, the fallback canary too (review H2: "backup rules only"). Foreground only, on the user's tap or once
  /// after setup. "Backup rules only" forces one rebuild + reload.
  func runTest() async {
    guard !isTesting,
      let canary = URL(string: SafariBlockerRules.canaryURL),
      let control = URL(string: SafariBlockerRules.controlURL),
      let fallbackCanary = URL(string: SafariBlockerRules.fallbackCanaryURL)
    else { return }
    isTesting = true
    let canaryLoad = await testRunner.load(canary)
    let controlLoad = await testRunner.load(control)
    var fallbackLoad: SafariBlockerTestLoad?
    if SafariBlockerTestResult.needsFallbackLoad(canary: canaryLoad), controlLoad == .loaded {
      fallbackLoad = await testRunner.load(fallbackCanary)
    }
    let result = SafariBlockerTestResult.from(
      canary: canaryLoad, control: controlLoad, fallback: fallbackLoad)
    lastTest = result
    isTesting = false
    if result == .backupOnly { await retry() }
  }

  // MARK: Internals

  /// Review L1: wait for Safari to load the rules after the switch went on, test, and test once more if the canary
  /// still opened. Runs after the heartbeat, never blocking `refresh()`.
  private func startTestAfterSetup() {
    let delay = autoTestDelay
    autoTestTask = Task { [weak self] in
      try? await Task.sleep(for: delay)
      guard let self else { return }
      await self.runTest()
      guard self.lastTest == .notBlocking else { return }
      try? await Task.sleep(for: delay)
      await self.runTest()
    }
  }

  /// One state read through the classifier; stores the record and signals a switch-off. Review M1: the switch is
  /// always read; a standing apply fault is reported only while the switch reads on (a switch that reads off is a
  /// switch-off, told to the partner; an unreadable one stays the state-call fault).
  @discardableResult
  private func check() async -> SafariBlockerVerdict {
    let read = await adapter.state()
    let current: SafariBlockerState
    if let applyFault, meta.expectedEnabled, read == .on {
      current = .fault(applyFault)
    } else {
      current = read
    }
    let next = SafariBlockerTamperClassifier.classify(
      record: meta.record, current: current, expectedEnabled: meta.expectedEnabled)
    // Review M2: never overwrite a meta that could not be read with a made-up one.
    if isMetaKnown, next.record != meta.record {
      meta.record = next.record
      metaStore.save(meta)
    }
    verdict = next
    if isMetaKnown, next.partner == .switchedOff { await onSwitchedOff?() }
    return next
  }

  private func forgetAppliedDigest() {
    guard meta.appliedRulesDigest != nil else { return }
    meta.appliedRulesDigest = nil
    if isMetaKnown { metaStore.save(meta) }
  }

  private func scheduleApply() {
    let previous = applyTask
    applyTask = Task { [weak self] in
      await previous?.value
      await self?.applyLatest()
    }
  }

  /// Builds the rules for the latest input (skipped when they are already applied) and applies them. Review H3: the
  /// digest of a successfully reloaded file is stored in the meta; only that makes a later identical build
  /// "unchanged".
  private func applyLatest() async {
    guard let input, input != appliedInput else { return }
    isApplying = true
    defer { isApplying = false }
    let built = await Self.build(input, lists: lists)
    guard let built else {
      applyFault = .writeFailed
      return
    }
    ownSitesOverCap = built.rules.ownSitesOverCap
    do {
      _ = try await adapter.applyRules(
        built.rules.data, digest: built.digest, lastAppliedDigest: meta.appliedRulesDigest,
        retryDelay: retryDelay)
      if meta.appliedRulesDigest != built.digest {
        meta.appliedRulesDigest = built.digest
        metaStore.save(meta)
      }
      // A newer input may have arrived meanwhile; its own queued task applies it.
      appliedInput = input
      applyFault = nil
    } catch {
      appliedInput = nil
      applyFault = error.fault ?? .writeFailed
    }
  }

  /// The rule build (~0.3–1.7 s for 47k domains, ADR-0003) and its digest (review H3) off the main actor. nil only if
  /// WebKit's rule cap would be exceeded, which shape A cannot reach.
  @concurrent
  private static func build(_ input: SafariBlockerInput, lists: SafariListSource) async
    -> (rules: SafariBlockerRuleSet, digest: String)?
  {
    let loaded = input.categories.isEmpty ? SafariBlockerLists() : lists.load()
    guard
      let rules = try? SafariBlockerRules.build(
        categories: input.categories, ownSites: input.ownSites, lists: loaded)
    else { return nil }
    return (rules, SHA256Digest.hex(rules.data))
  }
}
