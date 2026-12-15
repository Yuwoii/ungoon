import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Lane U1 (plan 08 §6.1, ADR-0004): the app half of the URL filter seam. One health read settles the state,
/// saves the meta before anyone acts, and hands the heartbeat one state word only when the meta is known.
@MainActor
@Suite("URL filter health check (plan 08 §6.1)")
struct UrlFilterHealthCheckTests {
  static let now = FixedClock.reference
  static let armed = UrlFilterMeta(expectedEnabled: true, everSeenOn: true)

  @Test func switchOffInSettings_alertsOnce_andSavesTheEpisode() async {
    let fake = FakeUrlFilterAdapter(state: .on)
    let store = InMemoryUrlFilterMetaStore(meta: Self.armed)
    let check = UrlFilterHealthCheck(adapter: fake, metaStore: store)
    await fake.switchInSettings(on: false)
    let first = await check.run(now: Self.now)
    #expect(first?.decision == .alertPartnerSwitchedOff)
    #expect(first?.heartbeatState == .off)
    #expect(first?.row == .switchedOff)
    #expect(store.meta?.switchedOffReported == true)
    let second = await check.run(now: Self.now)
    #expect(second?.decision == UrlFilterTamperDecision.nothing)
    await fake.switchInSettings(on: true)
    let restored = await check.run(now: Self.now)
    #expect(restored?.decision == .notifyPartnerRestored)
    #expect(restored?.heartbeatState == .on)
  }

  @Test func configurationRemovedInSettings_alertsOnce() async {
    let fake = FakeUrlFilterAdapter(state: .on)
    let store = InMemoryUrlFilterMetaStore(meta: Self.armed)
    let check = UrlFilterHealthCheck(adapter: fake, metaStore: store)
    await fake.removeInSettings()
    let first = await check.run(now: Self.now)
    #expect(first?.decision == .alertPartnerSwitchedOff)
    #expect(first?.heartbeatState == .off)
    #expect(first?.row == .waitingForSetup)
    let second = await check.run(now: Self.now)
    #expect(second?.decision == UrlFilterTamperDecision.nothing)
    #expect(second?.heartbeatState == .off)
  }

  @Test func unreadableState_keepsTheEpisode_andLeavesTheWordOut() async {
    let fake = FakeUrlFilterAdapter(state: .on)
    let reported = UrlFilterMeta(expectedEnabled: true, everSeenOn: true, switchedOffReported: true)
    let store = InMemoryUrlFilterMetaStore(meta: reported)
    let check = UrlFilterHealthCheck(adapter: fake, metaStore: store)
    await fake.setStateUnavailable(true)
    let report = await check.run(now: Self.now)
    #expect(report?.decision == UrlFilterTamperDecision.nothing)
    #expect(report?.heartbeatState == nil)
    #expect(report?.row == .unknown)
    #expect(store.meta == reported)
    #expect(store.saveCount == 0)
  }

  @Test func ungoonsOwnSwitchOff_isNeverTamper() async throws {
    let fake = FakeUrlFilterAdapter(state: .on)
    let store = InMemoryUrlFilterMetaStore(meta: Self.armed)
    let check = UrlFilterHealthCheck(adapter: fake, metaStore: store)
    #expect(check.expect(false))
    try await fake.setEnabled(false)
    let report = await check.run(now: Self.now)
    #expect(report?.decision == UrlFilterTamperDecision.nothing)
    #expect(report?.heartbeatState == .notSetUp)
    #expect(report?.row == .off)
  }

  @Test func outage_isAServiceProblemForTheUser_notThePartner() async {
    let fake = FakeUrlFilterAdapter(state: .on)
    let check = UrlFilterHealthCheck(
      adapter: fake, metaStore: InMemoryUrlFilterMetaStore(meta: Self.armed))
    await fake.setServiceUp(false)
    await fake.restart()
    let report = await check.run(now: Self.now, serviceStatus: .outage)
    #expect(report?.decision == .showServiceProblemToUser)
    #expect(report?.row == .serviceProblem)
    #expect(report?.heartbeatState == .fault)
  }

  @Test func missingMeta_neverReportsAWord() async {
    let check = UrlFilterHealthCheck(
      adapter: FakeUrlFilterAdapter(state: .off), metaStore: InMemoryUrlFilterMetaStore())
    let report = await check.run(now: Self.now)
    #expect(report?.heartbeatState == nil)
    #expect(report?.decision == UrlFilterTamperDecision.nothing)
  }

  @Test func unreadableMeta_decidesNothing() async {
    let store = InMemoryUrlFilterMetaStore(meta: Self.armed)
    store.isUnreadable = true
    let check = UrlFilterHealthCheck(adapter: FakeUrlFilterAdapter(state: .off), metaStore: store)
    #expect(await check.run(now: Self.now) == nil)
    #expect(!check.expect(true))
  }

  @Test func fileStore_roundTripsAndTellsMissingFromUnreadable() throws {
    let folder = FileManager.default.temporaryDirectory
      .appending(path: "urlfilter-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = FileUrlFilterMetaStore(url: folder.appending(path: UrlFilterFiles.metaFile))
    #expect(store.load() == .missing)
    #expect(store.save(Self.armed))
    #expect(store.load() == .loaded(Self.armed))
    #expect(FileUrlFilterMetaStore(url: nil).load() == .unreadable)
  }

  @Test func fileStore_corruptBytes_areUnreadable_andNothingIsSavedOverThem() async throws {
    let folder = FileManager.default.temporaryDirectory
      .appending(path: "urlfilter-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appending(path: UrlFilterFiles.metaFile)
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let garbage = Data([0xFF, 0x00, 0x7B, 0x13])
    try garbage.write(to: url)
    let store = FileUrlFilterMetaStore(url: url)
    #expect(store.load() == .unreadable)
    let check = UrlFilterHealthCheck(adapter: FakeUrlFilterAdapter(state: .off), metaStore: store)
    #expect(await check.run(now: Self.now) == nil)
    #expect(!check.expect(true))
    #expect(try Data(contentsOf: url) == garbage)
  }
}
