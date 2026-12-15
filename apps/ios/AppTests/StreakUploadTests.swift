import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// R2-2 (ST-3 / ST-4): the app publishes its streak counts (`publish_streak_counts`) on the same triggers as the
/// module states: right after pairing, on every change, once per launch (heartbeat) and when a day closes.
@MainActor
@Suite("R2-2 streak upload")
struct StreakUploadAppTests {
  @Test(
    "Pairing publishes the streak counts once, for every module; an unchanged set is not sent again"
  )
  func publishOnPairing() async throws {
    let harness = await Harness.protected()
    #expect(harness.partner.publishedStreakCounts.count == 1)
    let sent = try #require(harness.partner.publishedStreakCounts.last)
    #expect(sent == harness.model.streakCountSnapshot)
    #expect(Set(sent.entries.map(\.slot)) == Set(harness.model.moduleList.map(\.id)))
    let yesterday = LocalDay(harness.model.now, calendar: harness.model.calendar)
      .previous(in: harness.model.calendar)
    #expect(sent.entries.allSatisfy { $0.day == yesterday && $0.summary == StreakSummary() })
    await harness.model.refresh()
    #expect(harness.partner.publishedStreakCounts.count == 1)
  }

  @Test("Unpaired: nothing is published")
  func noPublishUnpaired() async {
    let harness = await Harness.protected(paired: false)
    #expect(harness.partner.publishedStreakCounts.isEmpty)
    await harness.model.publishOnDayClose()
    #expect(harness.partner.publishedStreakCounts.isEmpty)
  }

  /// The seeded harness has no stored runtimes; the app creates them when modules are set up (FalseRevocationTests).
  private static func withRuntimes() async -> Harness {
    let harness = await Harness.protected()
    harness.model.setUpModules(harness.model.moduleList)
    return harness
  }

  @Test("A day close publishes the new counts as of that day")
  func publishOnDayClose() async throws {
    let harness = await Self.withRuntimes()
    let before = try #require(harness.partner.publishedStreakCounts.last)
    harness.clock.advance(by: 24 * 3600)
    await harness.model.refresh()
    #expect(harness.partner.publishedStreakCounts.count == 2)
    let sent = try #require(harness.partner.publishedStreakCounts.last)
    #expect(sent == harness.model.streakCountSnapshot)
    #expect(sent != before)
    let closed = LocalDay(harness.model.now, calendar: harness.model.calendar)
      .previous(in: harness.model.calendar)
    for entry in sent.entries {
      #expect(entry.day == closed)
      #expect(entry.summary == harness.model.streak(for: entry.slot))
    }
  }

  @Test(
    "A failed publish is retried by the next trigger; deleting a module republishes the set without it"
  )
  func retryAndDelete() async throws {
    let harness = await Self.withRuntimes()
    harness.clock.advance(by: 24 * 3600)
    // Offline for this whole foreground: the day-close publish fails and nothing is marked as sent.
    harness.partner.isOffline = true
    await harness.model.refresh()
    harness.partner.isOffline = false
    #expect(harness.partner.publishedStreakCounts.count == 1)
    await harness.model.refresh()
    #expect(harness.partner.publishedStreakCounts.count == 2)
    #expect(harness.partner.publishedStreakCounts.last == harness.model.streakCountSnapshot)

    let slot = try #require(harness.model.moduleList.last?.id)
    await harness.model.deleteModule(slot)
    let last = try #require(harness.partner.publishedStreakCounts.last)
    #expect(!last.entries.contains { $0.slot == slot })
  }

  @Test("Unpairing forgets what was sent; pairing again publishes at once")
  func unpairAndPairAgain() async throws {
    let harness = await Harness.protected()
    try await harness.model.unpair()
    #expect(harness.model.streakCountPublisher.published == nil)
    await harness.model.publishOnDayClose()
    #expect(harness.partner.publishedStreakCounts.count == 1, "no partner: nothing sent")
    harness.partner.partnerState = .paired(PreviewData.sam)
    await harness.model.refreshPartner()
    #expect(harness.partner.publishedStreakCounts.count == 2)
  }

  @Test("The day-close hook has the streak publisher and takes another one (squad stats later)")
  func dayCloseHookTakesMorePublishers() async {
    let harness = await Self.withRuntimes()
    // Squads K4 registers the squad stats publisher in `init`; a second registration under the same name replaces it.
    #expect(harness.model.dayClosePublishers.map(\.name) == ["streak_counts", "squad_stats"])
    let runs = RunCounter()
    harness.model.registerDayClosePublisher(
      DayClosePublisher(name: "squad_stats") { runs.count += 1 })
    harness.model.registerDayClosePublisher(
      DayClosePublisher(name: "squad_stats") { runs.count += 10 })
    #expect(harness.model.dayClosePublishers.map(\.name) == ["streak_counts", "squad_stats"])
    harness.clock.advance(by: 24 * 3600)
    await harness.model.refresh()
    // The day close ran it, and the heartbeat backstop ran it again.
    #expect(runs.count == 20)
  }

  @Test("Only PR-1 keys leave the device")
  func onlyAllowlistedKeys() async throws {
    let harness = await Harness.protected()
    #expect(try outboundKeys(harness.partner).isSubset(of: OutboundPayloadKeys.allowlist))
    #expect(try outboundKeys(harness.partner).contains("best_streak"))
  }
}

@MainActor
private final class RunCounter {
  var count = 0
}
