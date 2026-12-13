import Foundation
import Testing

@testable import UngoonCore

/// Plan 09 §6.1, §9.1: the bookkeeping around the adapter (meta file, reload decision, reload spacing and retry).
@Suite("Safari blocker sync (plan 09 §6.1, §9.1)")
struct SafariBlockerSyncTests {
  static let synced = SafariBlockerMeta(
    listVersion: 3, rulesFingerprint: "aaaa", expectedEnabled: true, everSeenOn: true,
    seenOnSinceExpected: true)

  /// Every key of `meta.json`, in the order the encoder writes them (sorted).
  static let metaKeys: [String] =
    ("everSeenOn expectedEnabled lastSettingsOpenAt listVersion rulesFingerprint schema"
    + " seenOnSinceExpected switchedOffReported").split(separator: " ").map(String.init)

  /// The fault a request ends in when its retry fails with `error`.
  static func faultAfterRetry(_ error: SafariBlockerError) -> SafariBlockerFault? {
    var gate = SafariBlockerReloadGate(
      policy: SafariBlockerReloadPolicy(minimumSpacing: 0, retryDelay: 0, maxAttempts: 2))
    gate.request()
    _ = gate.next(now: TS.now)
    gate.finished(error: .reloadFailed, at: TS.now)
    _ = gate.next(now: TS.now)
    gate.finished(error: error, at: TS.now)
    return gate.fault
  }

  // MARK: meta.json

  @Test func meta_roundTripsThroughJSON_withSortedKeys() throws {
    var meta = Self.synced
    meta.switchedOffReported = true
    meta.lastSettingsOpenAt = TS.now
    let data = try meta.encoded()
    #expect(SafariBlockerMeta.decode(data) == meta)
    #expect(try meta.encoded() == data)
    let text = try #require(String(bytes: data, encoding: .utf8))
    let positions = try Self.metaKeys.map { try #require(text.range(of: "\"\($0)\"")).lowerBound }
    #expect(positions == positions.sorted())
  }

  @Test func meta_missingOrCorruptFile_isTheInitialState() {
    #expect(SafariBlockerMeta.decode(nil) == .initial)
    #expect(SafariBlockerMeta.decode(Data("nope".utf8)) == .initial)
    #expect(SafariBlockerMeta.decode(Data("{}".utf8)) == .initial)
    let initial = SafariBlockerMeta.initial
    #expect(!initial.expectedEnabled)
    #expect(!initial.everSeenOn)
    #expect(initial.rulesFingerprint == nil)
    #expect(initial.listVersion == nil)
    #expect(initial.lastSettingsOpenAt == nil)
    // An older file without the newer keys still decodes.
    let old = SafariBlockerMeta.decode(Data(#"{"expectedEnabled":true,"everSeenOn":true}"#.utf8))
    #expect(old.expectedEnabled && old.everSeenOn && !old.switchedOffReported)
  }

  @Test func meta_holdsNoSiteListOrCategory() throws {
    // Device-only file, but it still carries states, counts and timestamps only.
    let object = try JSONSerialization.jsonObject(with: Self.synced.encoded())
    let keys = Set(try #require(object as? [String: Any]).keys)
    #expect(keys.isSubset(of: Self.metaKeys))
  }

  @Test func expectedEnabled_whenACategoryOrAnOwnSiteIsOn() {
    #expect(!SafariBlockerSync.expectedEnabled(categories: [], ownSites: []))
    #expect(SafariBlockerSync.expectedEnabled(categories: [.porn], ownSites: []))
    #expect(SafariBlockerSync.expectedEnabled(categories: [], ownSites: ["a.example"]))
    #expect(!SafariBlockerSync.expectedEnabled(categories: [], ownSites: ["not a domain"]))
  }

  // MARK: Does this change need a reload?

  @Test func plan_firstLaunch_rebuildsAndReloads() {
    let plan = SafariBlockerSync.plan(
      meta: .initial, fingerprint: "aaaa", listVersion: 3, hasStoredRules: false)
    #expect(plan.reload == .firstLaunch)
    #expect(plan.metaWhenDone.rulesFingerprint == "aaaa")
    #expect(plan.metaWhenDone.listVersion == 3)
  }

  @Test func plan_unchangedBytes_needNoReload() {
    let plan = SafariBlockerSync.plan(
      meta: Self.synced, fingerprint: "aaaa", listVersion: 3, hasStoredRules: true)
    #expect(plan.reload == nil)
    #expect(plan.metaWhenDone == Self.synced)
  }

  @Test func plan_ruleFileMissingWhileTheSwitchReadsOn_reloads() {
    // Spike (§9.1): delete + reinstall keeps the switch, loses the file. Same bytes, still a reload.
    let plan = SafariBlockerSync.plan(
      meta: Self.synced, fingerprint: "aaaa", listVersion: 3, hasStoredRules: false)
    #expect(plan.reload == .ruleFileMissing)
  }

  @Test func plan_changedRules_reload() {
    let plan = SafariBlockerSync.plan(
      meta: Self.synced, fingerprint: "bbbb", listVersion: 3, hasStoredRules: true)
    #expect(plan.reload == .rulesChanged)
    #expect(plan.metaWhenDone.rulesFingerprint == "bbbb")
    // Everything else in the meta survives.
    #expect(plan.metaWhenDone.everSeenOn && plan.metaWhenDone.expectedEnabled)
  }

  @Test func plan_newListVersion_reloadsWhenTheBytesChanged() {
    let plan = SafariBlockerSync.plan(
      meta: Self.synced, fingerprint: "bbbb", listVersion: 4, hasStoredRules: true)
    #expect(plan.reload == .listVersionChanged)
    #expect(plan.metaWhenDone.listVersion == 4)
  }

  @Test func plan_newListVersionWithTheSameBytes_onlyRecordsTheVersion() {
    // An update that only changed a list that is switched off: no reload, the meta follows.
    let plan = SafariBlockerSync.plan(
      meta: Self.synced, fingerprint: "aaaa", listVersion: 4, hasStoredRules: true)
    #expect(plan.reload == nil)
    #expect(plan.metaWhenDone.listVersion == 4)
    #expect(plan.metaWhenDone != Self.synced)
  }

  @Test func plan_reloadThatNeverFinished_isPlannedAgain_evenWithTheSameBytes() {
    // Review H3: the fingerprint is cleared before every reload and set again only after it worked. A failed
    // reload, or a process killed between the write and the reload (the file then holds the new bytes), is
    // never taken for "unchanged".
    let started = Self.synced.recordingReloadStarted()
    #expect(started.rulesFingerprint == nil)
    #expect(started.listVersion == Self.synced.listVersion)
    #expect(started.expectedEnabled == Self.synced.expectedEnabled)
    let plan = SafariBlockerSync.plan(
      meta: started, fingerprint: "aaaa", listVersion: 3, hasStoredRules: true)
    #expect(plan.reload != nil)
    // After the reload worked, the same bytes need no reload again.
    let done = started.recordingApplied(fingerprint: "aaaa", listVersion: 3)
    #expect(
      SafariBlockerSync.plan(meta: done, fingerprint: "aaaa", listVersion: 3, hasStoredRules: true)
        .reload == nil)
  }

  // MARK: Reload gate (never two reloads in quick succession; one retry after 2 s, then fault)

  @Test func gate_firstRequest_reloadsAtOnce_thenIsIdle() {
    var gate = SafariBlockerReloadGate()
    #expect(gate.next(now: TS.now) == .idle)
    gate.request()
    #expect(gate.isBusy)
    #expect(gate.next(now: TS.now) == .reload(attempt: 1))
    #expect(gate.next(now: TS.now) == .inFlight)
    gate.finished(error: nil, at: TS.now.addingTimeInterval(1))
    #expect(gate.next(now: TS.now.addingTimeInterval(1)) == .idle)
    #expect(!gate.isBusy)
    #expect(gate.fault == nil)
  }

  @Test func gate_secondRequestRightAfterAReload_waitsForTheSpacing() {
    var gate = SafariBlockerReloadGate()
    gate.request()
    _ = gate.next(now: TS.now)
    let done = TS.now.addingTimeInterval(1)
    gate.finished(error: nil, at: done)
    gate.request()
    let earliest = done.addingTimeInterval(SafariBlockerReloadPolicy.standard.minimumSpacing)
    #expect(gate.next(now: done.addingTimeInterval(0.5)) == .wait(until: earliest))
    #expect(gate.next(now: earliest) == .reload(attempt: 1))
  }

  @Test func gate_requestWhileInFlight_runsOnceMoreAfterwards() {
    var gate = SafariBlockerReloadGate()
    gate.request()
    #expect(gate.next(now: TS.now) == .reload(attempt: 1))
    gate.request()
    gate.request()
    #expect(gate.next(now: TS.now) == .inFlight)
    let done = TS.now.addingTimeInterval(1)
    gate.finished(error: nil, at: done)
    #expect(gate.next(now: done) == .wait(until: done.addingTimeInterval(2)))
    #expect(gate.next(now: done.addingTimeInterval(2)) == .reload(attempt: 1))
    gate.finished(error: nil, at: done.addingTimeInterval(3))
    #expect(gate.next(now: done.addingTimeInterval(9)) == .idle)
  }

  @Test func gate_failure_retriesOnceAfter2Seconds_thenFault() {
    #expect(SafariBlockerReloadPolicy.standard.retryDelay == 2)
    #expect(SafariBlockerReloadPolicy.standard.maxAttempts == 2)
    var gate = SafariBlockerReloadGate()
    gate.request()
    #expect(gate.next(now: TS.now) == .reload(attempt: 1))
    let failed = TS.now.addingTimeInterval(1)
    gate.finished(error: .reloadFailed, at: failed)
    #expect(
      gate.next(now: failed.addingTimeInterval(1.9)) == .wait(until: failed.addingTimeInterval(2)))
    #expect(gate.next(now: failed.addingTimeInterval(2)) == .reload(attempt: 2))
    gate.finished(error: .reloadFailed, at: failed.addingTimeInterval(3))
    #expect(gate.next(now: failed.addingTimeInterval(3)) == .fault(.reloadFailed))
    // No third attempt by itself, however long it waits.
    #expect(gate.next(now: failed.addingTimeInterval(600)) == .fault(.reloadFailed))
    #expect(gate.fault == .reloadFailed)
    #expect(!gate.isBusy)
  }

  @Test func gate_retryThatWorks_clearsTheFailure() {
    var gate = SafariBlockerReloadGate()
    gate.request()
    _ = gate.next(now: TS.now)
    gate.finished(error: .reloadFailed, at: TS.now)
    #expect(gate.next(now: TS.now.addingTimeInterval(2)) == .reload(attempt: 2))
    gate.finished(error: nil, at: TS.now.addingTimeInterval(3))
    #expect(gate.next(now: TS.now.addingTimeInterval(3)) == .idle)
    #expect(gate.fault == nil)
  }

  @Test func gate_tryAgainAfterAFault_startsAFreshCycle() {
    var gate = SafariBlockerReloadGate()
    gate.request()
    _ = gate.next(now: TS.now)
    gate.finished(error: .rulesRejected, at: TS.now)
    _ = gate.next(now: TS.now.addingTimeInterval(2))
    gate.finished(error: .rulesRejected, at: TS.now.addingTimeInterval(2))
    #expect(gate.fault == .rulesRejected)
    gate.request()
    #expect(gate.fault == nil)
    // Still spaced from the last attempt.
    #expect(
      gate.next(now: TS.now.addingTimeInterval(3)) == .wait(until: TS.now.addingTimeInterval(4)))
    #expect(gate.next(now: TS.now.addingTimeInterval(4)) == .reload(attempt: 1))
  }

  @Test func gate_faultNamesTheLastError() {
    #expect(Self.faultAfterRetry(.storageFailed) == .storageFailed)
    #expect(Self.faultAfterRetry(.reloadFailed) == .reloadFailed)
    #expect(Self.faultAfterRetry(.rulesRejected) == .rulesRejected)
  }

  @Test func gate_newRulesRequestedDuringAFailingReload_startFresh() {
    var gate = SafariBlockerReloadGate()
    gate.request()
    _ = gate.next(now: TS.now)
    gate.request()
    gate.finished(error: .reloadFailed, at: TS.now)
    #expect(gate.next(now: TS.now.addingTimeInterval(2)) == .reload(attempt: 1))
  }

  @Test func gate_clockSetBack_doesNotBlockTheReload() {
    var gate = SafariBlockerReloadGate(lastFinishedAt: TS.now)
    gate.request()
    #expect(gate.next(now: TS.now.addingTimeInterval(-3600)) == .reload(attempt: 1))
  }

  @Test func gate_finishedWithoutAReloadInFlight_isIgnored() {
    var gate = SafariBlockerReloadGate()
    gate.finished(error: .reloadFailed, at: TS.now)
    #expect(gate.next(now: TS.now) == .idle)
    #expect(gate.lastFinishedAt == nil)
  }
}
