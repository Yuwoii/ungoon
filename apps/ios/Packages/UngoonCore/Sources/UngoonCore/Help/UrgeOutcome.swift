import Foundation

/// X3 · after "Get through the urge": "Did you get through it?" (SO-2, Improvement Round 1 Step 3 decision 1).
/// Replaces the 1–5 score: urge surfing changes what you do, not how strong the urge feels, so the honest question is
/// the outcome. Private on-device journal (PR-4): never sent (D7, PR-2).
public enum UrgeOutcome: String, Sendable, Hashable, Codable, CaseIterable {
  /// "Yes, I did".
  case gotThrough
  /// "Not this time".
  case notThisTime
}

/// X3, optional: "The urge now: weaker / about the same / stronger". On the device only.
public enum UrgeFeeling: String, Sendable, Hashable, Codable, CaseIterable {
  case weaker, same, stronger
}

/// "You got through N of M urges this month" (X3, SO-2).
///
/// `gotThrough` of `answered`: only sessions with an outcome count towards the ratio. Skipped sessions and legacy
/// records that only have the old 1–5 rating count as sessions only. Sessions in other months are ignored.
public struct UrgeMonthSummary: Sendable, Hashable {
  /// One finished urge session as the summary needs it (the app's `UrgeRecord` maps onto this).
  public struct Entry: Sendable, Hashable {
    public var endedAt: Date
    /// nil = skipped, or a legacy rating-only record.
    public var outcome: UrgeOutcome?

    public init(endedAt: Date, outcome: UrgeOutcome?) {
      self.endedAt = endedAt
      self.outcome = outcome
    }
  }

  /// Sessions this month, answered or not.
  public let sessions: Int
  /// Sessions this month with an outcome.
  public let answered: Int
  /// Sessions this month answered "Yes, I did".
  public let gotThrough: Int

  public init(sessions: Int, answered: Int, gotThrough: Int) {
    self.sessions = sessions
    self.answered = answered
    self.gotThrough = gotThrough
  }

  /// The month that contains `now` in `calendar` (the user's calendar and time zone).
  public init(entries: some Sequence<Entry>, now: Date, calendar: Calendar) {
    let month = calendar.dateInterval(of: .month, for: now)
    let inMonth = entries.filter { entry in
      guard let month else { return false }
      return month.start <= entry.endedAt && entry.endedAt < month.end
    }
    sessions = inMonth.count
    answered = inMonth.filter { $0.outcome != nil }.count
    gotThrough = inMonth.filter { $0.outcome == .gotThrough }.count
  }

  /// Show "You got through N of M urges this month" only once something was answered.
  public var hasAnswers: Bool { answered > 0 }
}
