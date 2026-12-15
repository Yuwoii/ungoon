import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// R2-5 (ST-6, UR-6): M10 Streak history in the app — the store, the day-close hook and the 90-day trim.
@MainActor
@Suite("R2-5 streak history (M10)")
struct StreakHistoryStoreTests {
  @Test("M10-Loaded: calendar, the same streak as Home, counts and own reasons newest first")
  func loaded() throws {
    let model = PreviewData.streakHistoryModel()
    let store = StreakHistoryStore(app: model, slot: .gaming)
    #expect(store.variant == .loaded)
    #expect(store.history.days.count == 90)
    #expect(store.history.summary == model.streak(for: .gaming))
    #expect(store.history.summary == StreakSummary(current: 3, best: 29))
    let tally = HistoryTally(store.history.days)
    #expect(tally == HistoryTally(clean: 50, assisted: 2, broken: 3, off: 5, noRecord: 30))
    #expect(store.history.days.filter(\.protectionWasOff).count == 1)

    #expect(store.counts7 == HistoryCounts(requests: 1, approvals: 1, denials: 0, extensions: 1))
    #expect(store.counts30 == HistoryCounts(requests: 2, approvals: 1, denials: 1, extensions: 2))
    #expect(store.reasons.count == 2)
    #expect(store.reasons.first?.quoted.contains("finishing a ranked match with Tim") == true)
    #expect(store.reasons.last?.isExtension == true)
    #expect(store.showsPicker)
    #expect(store.slots == model.moduleList.map(\.id))
  }

  @Test("M10-Empty: local data with no closed day (an install from before history) shows the empty state")
  func empty() {
    let model = PreviewData.streakHistoryModel(empty: true)
    for slot in model.moduleList.map(\.id) {
      let store = StreakHistoryStore(app: model, slot: slot)
      #expect(store.variant == .empty)
      #expect(store.history.summary == StreakSummary())
    }
  }

  @Test("Another module's reasons, and reasons older than the window, are not shown")
  func reasonsScope() {
    let model = PreviewData.streakHistoryModel()
    #expect(StreakHistoryStore(app: model, slot: .social).reasons.isEmpty)
    let old = PreviewData.model(.protected) { snapshot, now, _ in
      snapshot.commitReasons = [
        CommitReasonRecord(slot: .gaming, text: "an old reason, long ago", at: now - 91 * 86_400),
        CommitReasonRecord(slot: .gaming, text: "a reason from this morning", at: now - 3600),
      ]
    }
    let reasons = StreakHistoryStore(app: old, slot: .gaming).reasons
    #expect(reasons.count == 1)
    #expect(reasons.first?.quoted.contains("this morning") == true)
  }

  @Test("VoiceOver: each day and week is read with words, never colour only")
  func spokenLabels() throws {
    let model = PreviewData.streakHistoryModel()
    let store = StreakHistoryStore(app: model, slot: .gaming)
    let tamper = try #require(store.history.days.first { $0.protectionWasOff })
    let label = store.dayLabel(tamper)
    #expect(label.contains("broken"))
    #expect(label.contains("Protection was off"))
    let assisted = try #require(store.history.days.first { $0.state == .assisted })
    #expect(store.dayLabel(assisted).contains("assisted"))
    let week = try #require(store.history.weeks.last)
    #expect(store.weekLabel(week).hasPrefix("Week of "))
    #expect(store.weekLabel(week).hasSuffix(": 3 clean, 1 broken"))
    #expect(StreakHistoryStore.legend.map(StreakHistoryStore.word) == ["clean", "assisted", "broken", "off"])
    #expect(store.history.shownWeeks.last == store.history.weeks.last)
    #expect(Set(HistoryDayState.allCases.map(StreakHistoryStore.symbol)).count == HistoryDayState.allCases.count)
    #expect(store.weekdayInitials.count == 7)
  }

  @Test("The grid starts at the first week with a record; the legend names every symbol it draws")
  func shownWeeksAndLegend() throws {
    let model = PreviewData.streakHistoryModel()
    let history = StreakHistoryStore(app: model, slot: .gaming).history
    let first = try #require(history.shownWeeks.first)
    #expect(first.days.contains { $0.state != .noRecord })
    #expect(history.shownWeeks.count < history.weeks.count)
    let store = StreakHistoryStore(app: model, slot: .gaming)
    let drawn = Set(history.shownDays.map(\.state))
    #expect(drawn.isSubset(of: Set(store.legendStates)))
    #expect(store.legendStates.prefix(4) == StreakHistoryStore.legend[...])
    #expect(store.legendStates.contains(.noRecord) == drawn.contains(.noRecord))
  }

  @Test("A deleted module falls back to the first one in the picker")
  func deletedSelection() async {
    let model = PreviewData.streakHistoryModel()
    let store = StreakHistoryStore(app: model, slot: .gaming)
    await model.deleteModule(.gaming)
    #expect(store.slot != .gaming)
    #expect(store.slot == model.moduleList.first?.id)
  }

  @Test("M1's streak action pushes M10; deleting the module pops it")
  func homeRoute() async {
    let model = PreviewData.model(.protected)
    HomeStore(app: model).openStreakHistory(.gaming)
    #expect(model.homePath == [.streakHistory(.gaming)])
    await model.deleteModule(.gaming)
    #expect(model.homePath.isEmpty)
  }

  @Test("M2's History row opens M10 for its module; Back clears it")
  func detailRow() {
    let store = ModuleDetailStore(app: PreviewData.model(.protected), slot: .porn)
    store.openHistory()
    #expect(store.history?.slot == .porn)
    store.closeHistory()
    #expect(store.history == nil)
  }

  /// The seeded harness has no stored runtimes; the app creates them when modules are set up.
  private static func withRuntimes() async -> Harness {
    let harness = await Harness.protected()
    harness.model.setUpModules(harness.model.moduleList)
    return harness
  }

  @Test("The day-close hook writes each closed day with its detail; M10 shows it")
  func dayCloseWritesHistory() async throws {
    let harness = await Self.withRuntimes()
    let slot = try #require(harness.model.moduleList.first { $0.isEnabled }?.id)
    #expect(StreakHistoryStore(app: harness.model, slot: slot).variant == .empty)
    harness.clock.advance(by: 24 * 3600)
    await harness.model.refresh()
    let store = StreakHistoryStore(app: harness.model, slot: slot)
    #expect(store.variant == .loaded)
    let last = try #require(store.history.days.last)
    #expect(last.day == LocalDay(harness.model.now, calendar: harness.model.calendar).previous(in: harness.model.calendar))
    #expect(last.state == .clean)
    #expect(harness.model.streakDays[slot]?.last?.detail != nil)
  }

  @Test("Storage keeps 90 days, but a 120-day streak stays 120 (baseline), also after a relaunch")
  func trimKeepsLongStreaks() async throws {
    let harness = await Self.withRuntimes()
    let slot = try #require(harness.model.moduleList.first { $0.isEnabled }?.id)
    harness.clock.advance(by: 120 * 24 * 3600)
    await harness.model.refresh()
    #expect(harness.model.streakDays[slot]?.count == 90)
    #expect(harness.model.streak(for: slot) == StreakSummary(current: 120, best: 120))
    #expect(StreakHistoryStore(app: harness.model, slot: slot).history.summary.current == 120)
    let snapshot = harness.model.snapshot
    #expect(snapshot.streakBaselines?[slot] == StreakSummary(current: 30, best: 30))
    let data = try JSONEncoder().encode(snapshot)
    #expect(try JSONDecoder().decode(DeviceSnapshot.self, from: data) == snapshot)
    #expect(harness.model.streakCountSnapshot.entries.first { $0.slot == slot }?.summary.current == 120)
  }
}
