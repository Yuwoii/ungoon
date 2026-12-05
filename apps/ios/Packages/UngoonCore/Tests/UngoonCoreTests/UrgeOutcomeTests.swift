import Foundation
import Testing

@testable import UngoonCore

/// SO-2 / Round 1 Step 3 decision 1: the yes/no outcome and "You got through N of M urges this month".
@Suite("Urge outcome (SO-2)")
struct UrgeOutcomeTests {
  typealias Entry = UrgeMonthSummary.Entry

  @Test func gotThroughOverAnswered() {
    let entries = [
      Entry(endedAt: TS.date(2026, 12, 1, 9), outcome: .gotThrough),
      Entry(endedAt: TS.date(2026, 12, 2, 22), outcome: .notThisTime),
      Entry(endedAt: TS.date(2026, 12, 3, 8), outcome: .gotThrough),
    ]
    let summary = UrgeMonthSummary(entries: entries, now: TS.now, calendar: TS.cal)
    #expect(summary == UrgeMonthSummary(sessions: 3, answered: 3, gotThrough: 2))
    #expect(summary.hasAnswers)
  }

  @Test func skippedAndLegacyRatingOnlyRecordsCountAsSessionsOnly() {
    // A skipped X3 and an old record that only had the 1–5 rating both arrive without an outcome.
    let entries = [
      Entry(endedAt: TS.date(2026, 12, 1, 9), outcome: nil),
      Entry(endedAt: TS.date(2026, 12, 2, 9), outcome: nil),
      Entry(endedAt: TS.date(2026, 12, 2, 10), outcome: .gotThrough),
    ]
    let summary = UrgeMonthSummary(entries: entries, now: TS.now, calendar: TS.cal)
    #expect(summary.sessions == 3)
    #expect(summary.answered == 1)
    #expect(summary.gotThrough == 1)
    let onlySkipped = UrgeMonthSummary(entries: entries.prefix(2), now: TS.now, calendar: TS.cal)
    #expect(onlySkipped == UrgeMonthSummary(sessions: 2, answered: 0, gotThrough: 0))
    #expect(!onlySkipped.hasAnswers)
  }

  @Test func otherMonthsAreIgnored() {
    let entries = [
      // Last minute of November and first second of December, Zurich time.
      Entry(endedAt: TS.date(2026, 11, 30, 23, 59), outcome: .gotThrough),
      Entry(endedAt: TS.date(2026, 12, 1, 0, 0), outcome: .notThisTime),
      Entry(endedAt: TS.date(2027, 1, 1, 0, 0), outcome: .gotThrough),  // next month
    ]
    let summary = UrgeMonthSummary(entries: entries, now: TS.now, calendar: TS.cal)
    #expect(summary == UrgeMonthSummary(sessions: 1, answered: 1, gotThrough: 0))
  }

  @Test func emptyMonth() {
    let summary = UrgeMonthSummary(entries: [Entry](), now: TS.now, calendar: TS.cal)
    #expect(summary == UrgeMonthSummary(sessions: 0, answered: 0, gotThrough: 0))
  }

  @Test func rawValuesAreStable() throws {
    // Stored on the device (private journal, PR-4): renaming a case would lose upgraded users' answers.
    #expect(UrgeOutcome.allCases.map(\.rawValue) == ["gotThrough", "notThisTime"])
    #expect(UrgeFeeling.allCases.map(\.rawValue) == ["weaker", "same", "stronger"])
    let data = try JSONEncoder().encode([UrgeOutcome.notThisTime])
    #expect(String(decoding: data, as: UTF8.self) == #"["notThisTime"]"#)
  }
}
