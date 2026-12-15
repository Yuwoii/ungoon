import Foundation
import Testing

@testable import UngoonCore

/// R2-2 (ST-3): the snapshot the app publishes with `publish_streak_counts` after a day closes.
@Suite("ST-3 streak upload snapshot")
struct StreakUploadTests {
  static let user = PayloadPrivacyTests.user
  static let dec2 = LocalDay(year: 2026, month: 12, day: 2)
  static let dec3 = LocalDay(year: 2026, month: 12, day: 3)

  @Test func previousDayCrossesMonthYearAndDST() {
    #expect(
      LocalDay(year: 2026, month: 1, day: 1).previous(in: TS.cal)
        == LocalDay(year: 2025, month: 12, day: 31))
    #expect(
      LocalDay(year: 2026, month: 3, day: 1).previous(in: TS.cal)
        == LocalDay(year: 2026, month: 2, day: 28))
    // Zurich DST starts 2026-03-29 and ends 2026-10-25 (23 h / 25 h days).
    #expect(
      LocalDay(year: 2026, month: 3, day: 30).previous(in: TS.cal)
        == LocalDay(year: 2026, month: 3, day: 29))
    #expect(
      LocalDay(year: 2026, month: 10, day: 26).previous(in: TS.cal)
        == LocalDay(year: 2026, month: 10, day: 25))
    #expect(Self.dec3.previous(in: TS.cal).next(in: TS.cal) == Self.dec3)
  }

  @Test func asOfIsTheLastClosedDayOrYesterday() {
    let days = [
      StreakDay(day: Self.dec2, outcome: .clean),
      StreakDay(day: LocalDay(year: 2026, month: 11, day: 30), outcome: .broken),
    ]
    #expect(
      StreakCountSnapshot.asOfDay(closed: days, openDay: Self.dec3, calendar: TS.cal) == Self.dec2)
    // A module with no closed day yet reports as of the day before its open day.
    #expect(
      StreakCountSnapshot.asOfDay(closed: [], openDay: Self.dec3, calendar: TS.cal) == Self.dec2)
  }

  @Test func entriesAreOnePerSlotInSlotOrder() {
    let snapshot = StreakCountSnapshot([
      .init(slot: .custom2, summary: StreakSummary(current: 1, best: 2), day: Self.dec2),
      .init(slot: .gambling, summary: StreakSummary(current: 4, best: 9), day: Self.dec2),
      .init(slot: .gambling, summary: StreakSummary(current: 0, best: 0), day: Self.dec2),
      .init(slot: .social, summary: StreakSummary(), day: Self.dec2),
    ])
    #expect(snapshot.entries.map(\.slot) == [.social, .gambling, .custom2])
    #expect(
      snapshot.entries[1].summary == StreakSummary(current: 4, best: 9), "first duplicate wins")
    // Same state in another order → equal, so the app skips an unchanged publish.
    let reordered = StreakCountSnapshot(snapshot.entries.reversed())
    #expect(reordered == snapshot)
    // A new closed day (as_of moves) is a change even when the counts stay.
    let nextDay = StreakCountSnapshot(
      snapshot.entries.map { .init(slot: $0.slot, summary: $0.summary, day: Self.dec3) })
    #expect(nextDay != snapshot)
  }

  @Test func payloadsCarryOnlyStreakKeys() throws {
    let snapshot = StreakCountSnapshot([
      .init(slot: .porn, summary: StreakSummary(current: 3, best: 9), day: Self.dec2),
      .init(slot: .custom3, summary: StreakSummary(current: 0, best: 1), day: Self.dec2),
    ])
    let payloads = try snapshot.payloads(userID: Self.user)
    #expect(payloads.count == 2)
    let data = try OutboundPayloadKeys.encoder().encode(payloads)
    let array = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
    let expected: Set<String> = [
      "user_id", "module_kind", "module_slot", "current_streak", "best_streak", "as_of_date",
    ]
    for object in array {
      #expect(Set(object.keys) == expected)
      #expect(Set(object.keys).isSubset(of: OutboundPayloadKeys.allowlist))
      #expect(object["user_id"] as? String == Self.user.uuidString.lowercased())
      #expect(object["as_of_date"] as? String == "2026-12-02")
    }
    #expect(array[0]["module_kind"] as? String == "porn")
    #expect(array[0]["module_slot"] as? Int == 0)
    #expect(array[1]["module_kind"] as? String == "custom")
    #expect(array[1]["module_slot"] as? Int == 3)
    #expect(array[1]["current_streak"] as? Int == 0)
  }

  @Test func emptySnapshotSendsAnEmptyList() throws {
    #expect(try StreakCountSnapshot([]).payloads(userID: Self.user).isEmpty)
  }

  @Test func outOfRangeCountsThrow() {
    #expect(throws: RuleError.invalidStreakCount) {
      try StreakCountSnapshot([
        .init(slot: .porn, summary: StreakSummary(current: 5, best: 2), day: Self.dec2)
      ]).payloads(userID: Self.user)
    }
    #expect(throws: RuleError.invalidStreakCount) {
      try StreakCountSnapshot([
        .init(slot: .porn, summary: StreakSummary(current: 0, best: 36_601), day: Self.dec2)
      ]).payloads(userID: Self.user)
    }
  }

  /// Built from the calculator: the published counts are exactly what ST-1 shows on the phone.
  @Test func countsComeFromTheCalculator() throws {
    let days = [
      StreakDay(day: LocalDay(year: 2026, month: 11, day: 29), outcome: .clean),
      StreakDay(day: LocalDay(year: 2026, month: 11, day: 30), outcome: .broken),
      StreakDay(day: LocalDay(year: 2026, month: 12, day: 1), outcome: .clean),
      StreakDay(day: Self.dec2, outcome: .assisted),
    ]
    let summary = StreakCalculator.summary(of: days)
    let entry = StreakCountSnapshot.Entry(
      slot: .gaming, summary: summary,
      day: StreakCountSnapshot.asOfDay(closed: days, openDay: Self.dec3, calendar: TS.cal))
    let payload = try #require(try StreakCountSnapshot([entry]).payloads(userID: Self.user).first)
    #expect(payload.currentStreak == 2)
    #expect(payload.bestStreak == 2)
    #expect(payload.asOfDate == "2026-12-02")
  }
}
