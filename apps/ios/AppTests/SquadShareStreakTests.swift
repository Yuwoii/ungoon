import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Owner decision 2026-12-15 (batch 2 item 6): no `squad_stats` upload while "Share my streak" is off (SQ-13);
/// switching it back on publishes at once.
@MainActor
@Suite("Squads · share my streak gates the stats upload")
struct SquadShareStreakTests {
  @Test("Off: day closes upload nothing; on again: published at once")
  func offThenOn() async throws {
    let harness = await SquadStoreTests.signedIn()
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    #expect(harness.model.squadSharesStreak == true)
    #expect(harness.squad.publishedStats.count == 1)

    #expect(await store.setShareStreak(false))
    #expect(harness.model.squadSharesStreak == false)
    harness.clock.advance(by: 24 * 3600)
    await harness.model.refresh()
    await harness.model.publishOnDayClose()
    #expect(harness.squad.publishedStats.count == 1)
    #expect(harness.squad.calls.filter { $0 == "publish_squad_stats" }.count == 1)

    #expect(await store.setShareStreak(true))
    #expect(harness.model.squadSharesStreak == true)
    await store.statsUpload?.value
    #expect(harness.squad.publishedStats.count == 2)
    let sent = try #require(harness.squad.publishedStats.last)
    #expect(
      sent.asOf
        == LocalDay(harness.model.now, calendar: harness.model.calendar)
        .previous(in: harness.model.calendar).description)
  }

  @Test("On again without a new day still publishes (the server row went stale while off)")
  func onAgainSameValue() async {
    let harness = await SquadStoreTests.signedIn()
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    #expect(await store.setShareStreak(false))
    #expect(await store.setShareStreak(true))
    await store.statsUpload?.value
    #expect(harness.squad.publishedStats.count == 2)
    // A read of the unchanged switch (K6 opening) does not upload again.
    let upload = store.statsUpload
    await store.loadSharing()
    #expect(store.statsUpload == upload)
    #expect(harness.squad.publishedStats.count == 2)
  }

  @Test("Relaunch with sharing off: the switch is read first and nothing is uploaded")
  func relaunchOff() async {
    let harness = await SquadStoreTests.signedIn()
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    #expect(await store.setShareStreak(false))
    let relaunched = AppModel(environment: harness.model.env, snapshot: harness.model.snapshot)
    #expect(relaunched.squadSharesStreak == nil)
    await relaunched.refresh()
    #expect(relaunched.isInSquad == true)
    #expect(relaunched.squadSharesStreak == false)
    #expect(harness.squad.publishedStats.count == 1)
  }

  @Test("Unknown switch and the read fails: nothing is sent; the next trigger reads and publishes")
  func unknownReadFails() async {
    let harness = await SquadStoreTests.signedIn()
    #expect(await SquadStore(app: harness.model).create())
    let relaunched = AppModel(environment: harness.model.env, snapshot: harness.model.snapshot)
    relaunched.setSquadMembership(true)
    harness.squad.nextError = .offline
    await relaunched.publishSquadStatsIfNeeded()
    #expect(relaunched.squadSharesStreak == nil)
    #expect(harness.squad.publishedStats.count == 1)
    await relaunched.publishSquadStatsIfNeeded()
    #expect(relaunched.squadSharesStreak == true)
    #expect(harness.squad.publishedStats.count == 2)
  }

  @Test("Unknown switch and the read says not in a squad: removal notice, membership dropped, nothing sent")
  func unknownReadNotInSquad() async {
    let harness = await SquadStoreTests.signedIn()
    #expect(await SquadStore(app: harness.model).create())
    let relaunched = AppModel(environment: harness.model.env, snapshot: harness.model.snapshot)
    relaunched.setSquadMembership(true)
    harness.squad.nextError = .notInSquad
    await relaunched.publishSquadStatsIfNeeded()
    #expect(relaunched.showsSquadRemovalNotice)
    #expect(relaunched.isInSquad == false)
    #expect(relaunched.squadSharesStreak == nil)
    #expect(harness.squad.publishedStats.count == 1)
  }

  @Test("Leaving forgets the switch; a new squad starts with it on (server default)")
  func leaveForgets() async {
    let harness = await SquadStoreTests.signedIn()
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    #expect(await store.setShareStreak(false))
    #expect(await store.leave())
    #expect(harness.model.squadSharesStreak == nil)
    #expect(await store.create())
    #expect(harness.model.squadSharesStreak == true)
    #expect(harness.squad.publishedStats.count == 2)
  }
}
