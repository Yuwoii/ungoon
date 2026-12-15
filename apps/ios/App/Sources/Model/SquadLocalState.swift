import Foundation
import UngoonCore

/// Squads: what this phone remembers about my squad between launches (`DeviceSnapshot.squad`). On this device only:
/// my own weekly answer is never read back from the server, which does not even hold it while sharing is off
/// (SQ-6, D5). Emptied on sign-out, on leaving and when I was removed (`AppModel.applySquadMembership`).
nonisolated struct SquadLocalState: Codable, Sendable, Equatable {
  struct WeeklyAnswer: Codable, Sendable, Equatable {
    /// The Monday of the week it belongs to (local time).
    var week: LocalDay
    var answer: SquadCheckInAnswer
  }

  /// K4: my latest Weekly check-in answer, as I gave it.
  var answer: WeeklyAnswer?
  /// K1-WeekComplete (SQ-7): the completed week whose card was dismissed ("Nice").
  var celebratedWeek: LocalDay?
  /// K4-Done (D5): the one-time "Let your squad see how your week went?" offer was shown.
  var shareOfferShown = false
  /// The squad was Active (3 or more members) when last read, so the Sunday reminder also follows an offline launch.
  var isActive = false
  /// The server's week in which it last reported me as checked in (I may have answered on another phone), or the
  /// week of an answer erased here (`eraseAnswer`).
  var serverAnsweredWeek: LocalDay?

  init() {}

  /// Field by field: a value this build cannot read is dropped, so it never makes the whole snapshot unreadable.
  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    answer = try? container.decodeIfPresent(WeeklyAnswer.self, forKey: .answer)
    celebratedWeek = try? container.decodeIfPresent(LocalDay.self, forKey: .celebratedWeek)
    shareOfferShown = (try? container.decodeIfPresent(Bool.self, forKey: .shareOfferShown)) ?? false
    isActive = (try? container.decodeIfPresent(Bool.self, forKey: .isActive)) ?? false
    serverAnsweredWeek = try? container.decodeIfPresent(LocalDay.self, forKey: .serverAnsweredWeek)
  }

  /// The weeks known to be answered, here or on another phone.
  var answeredWeeks: Set<LocalDay> { Set([answer?.week, serverAnsweredWeek].compactMap { $0 }) }

  /// A fresh `squad_overview()`. The server's "not yet" for the week of my stored answer wins (I left and rejoined
  /// on another phone, which deletes the check-in), unless the answer is newer than the overview (`keepsAnswer`).
  /// "Not yet" says nothing about another week: far west of Zurich the server is already in the next one.
  mutating func apply(_ overview: SquadOverview, now: Date, keepsAnswer: Bool = false) {
    isActive = overview.phase == .active
    guard let checkedIn = overview.me?.checkedIn else { return }
    let week = SquadWeek.serverWeekStart(at: now)
    if checkedIn {
      serverAnsweredWeek = week
    } else {
      if serverAnsweredWeek == week { serverAnsweredWeek = nil }
      if !keepsAnswer, answer?.week == week { answer = nil }
    }
  }

  /// PR-4: forgets what I answered, not that the week is answered.
  mutating func eraseAnswer() {
    guard let week = answer?.week else { return }
    serverAnsweredWeek = max(week, serverAnsweredWeek ?? week)
    answer = nil
  }
}

/// The little P1 and T1 show about my squad (in memory, from the last `squad_overview()`).
nonisolated struct SquadSummary: Sendable, Equatable {
  /// No squad names (vault 11 Squads §1): "{owner}'s squad". nil only if the server sent no owner.
  var ownerName: String?
  var memberCount: Int

  init(_ overview: SquadOverview) {
    ownerName = overview.ownerName
    memberCount = overview.memberCount
  }
}

/// What K1 opens on top of itself once it has loaded (a row on P1, a tap on the Sunday reminder).
nonisolated enum SquadEntryRequest: Sendable, Hashable {
  /// K2 · Start a squad, when in no squad.
  case start
  /// P4 · Join with a code, when in no squad.
  case join
  /// K4 · Weekly check-in, when the squad is Active.
  case checkIn
}
