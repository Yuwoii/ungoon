import Foundation
import UngoonCore

// Lane U1 (plan 08 §6.1, ADR-0004): the app half of the URL filter seam. Not wired into `AppEnvironment` or the
// heartbeat yet: that is slice U5 (real `NEURLFilterAdapter` behind `#if UNGOON_URL_FILTER` in
// `project.urlfilter.yml`, the backend enum, the M9 row). Foundation only, so it is type-checked on the NUC.

/// What reading `urlfilter/meta.json` found. "Nothing stored" and "stored but not readable" stay apart, as for the
/// Safari blocker: an unreadable file must not be answered by saving an empty meta over it (that would forget an
/// open switch-off episode).
nonisolated enum UrlFilterMetaLoad: Sendable, Equatable {
  case missing
  case loaded(UrlFilterMeta)
  case unreadable
}

/// Where `UrlFilterMeta` lives between runs: the App Group file on the device, memory in the Simulator, previews
/// and tests. Flags and one timestamp, never a site (D7).
protocol UrlFilterMetaStore {
  func load() -> UrlFilterMetaLoad
  /// False when nothing was written.
  @discardableResult func save(_ meta: UrlFilterMeta) -> Bool
}

/// Simulator, previews and tests. `isUnreadable` plays a file that cannot be read.
final class InMemoryUrlFilterMetaStore: UrlFilterMetaStore {
  private(set) var meta: UrlFilterMeta?
  private(set) var saveCount = 0
  var isUnreadable = false

  init(meta: UrlFilterMeta? = nil) { self.meta = meta }

  func load() -> UrlFilterMetaLoad {
    if isUnreadable { return .unreadable }
    return meta.map(UrlFilterMetaLoad.loaded) ?? .missing
  }

  @discardableResult
  func save(_ meta: UrlFilterMeta) -> Bool {
    guard !isUnreadable else { return false }
    self.meta = meta
    saveCount += 1
    return true
  }
}

/// `urlfilter/meta.json` in the App Group. Protected until the first unlock after boot, so the background
/// check-in can read it on a locked phone; it holds nothing private.
struct FileUrlFilterMetaStore: UrlFilterMetaStore {
  /// nil = no App Group container: every load is `.unreadable`.
  var url: URL?

  func load() -> UrlFilterMetaLoad {
    guard let url else { return .unreadable }
    do {
      // Bytes that are not a meta are unreadable, not "initial": the health check then saves nothing over them.
      return UrlFilterMeta.decodeIfValid(try Data(contentsOf: url)).map(UrlFilterMetaLoad.loaded)
        ?? .unreadable
    } catch {
      let cocoa = error as NSError
      let missing =
        (cocoa.domain == NSCocoaErrorDomain
          && (cocoa.code == NSFileReadNoSuchFileError || cocoa.code == NSFileNoSuchFileError))
        || (cocoa.domain == NSPOSIXErrorDomain && cocoa.code == Int(ENOENT))
      return missing ? .missing : .unreadable
    }
  }

  @discardableResult
  func save(_ meta: UrlFilterMeta) -> Bool {
    guard let url, let data = try? meta.encoded() else { return false }
    do {
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try data.write(
        to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
      return true
    } catch {
      return false
    }
  }
}

/// The result of one health read: what to do, what to show, and the one word the heartbeat may carry.
nonisolated struct UrlFilterHealthReport: Sendable, Equatable {
  var decision: UrlFilterTamperDecision
  var state: UrlFilterState
  var row: UrlFilterRowStatus
  /// nil = leave the field out: the meta was not known (missing or not saved), so a fresh install or a locked
  /// phone can never send `not_set_up` and close an open switch-off episode on the server.
  var heartbeatState: UrlFilterHeartbeatState?
}

/// One read of the URL filter's health, on every foreground and in the background heartbeat run (plan 08 §6.1). It
/// reads the adapter, settles the state with `UrlFilterTamperClassifier`, saves the meta **before** the caller acts
/// on the decision, and returns only states and decisions: never a site, a key or a category (D7).
struct UrlFilterHealthCheck {
  let adapter: any UrlFilterAdapter
  let metaStore: any UrlFilterMetaStore

  /// nil when the meta file exists but cannot be read: nothing is decided and nothing is reported.
  func run(
    now: Date, serviceStatus: UrlFilterServiceStatus = .ok
  ) async -> UrlFilterHealthReport? {
    let stored: UrlFilterMeta
    var isMetaKnown = true
    switch metaStore.load() {
    case .unreadable: return nil
    case .missing:
      stored = .initial
      isMetaKnown = false
    case .loaded(let meta): stored = meta
    }
    let state = await adapter.status()
    let result = UrlFilterTamperClassifier.classify(
      state: state, meta: stored, serviceStatus: serviceStatus, now: now)
    if result.meta != stored {
      isMetaKnown = metaStore.save(result.meta) && isMetaKnown
    }
    // A partner decision that could not be remembered would repeat on every run: hold it back.
    let decision: UrlFilterTamperDecision =
      !isMetaKnown && result.decision.tellsPartner ? .nothing : result.decision
    return UrlFilterHealthReport(
      decision: decision, state: result.state,
      row: UrlFilterRowStatus.resolve(
        state: result.state, expectedEnabled: result.meta.expectedEnabled,
        serviceStatus: serviceStatus),
      heartbeatState: isMetaKnown
        ? UrlFilterTamperClassifier.heartbeatState(result.state, meta: result.meta) : nil)
  }

  /// Ungoon's own change: writes the expectation **before** the adapter call (plan 08 §6.1), so the next read never
  /// takes Ungoon's own switch-off for tamper. False when it could not be saved; the caller then does not switch.
  @discardableResult
  func expect(_ wanted: Bool) -> Bool {
    let current: UrlFilterMeta
    switch metaStore.load() {
    case .unreadable: return false
    case .missing: current = .initial
    case .loaded(let meta): current = meta
    }
    return metaStore.save(current.expecting(wanted))
  }
}
