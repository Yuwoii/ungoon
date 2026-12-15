import Foundation

// Squads v1.0 (note 11 "Squads", PRD F6b SQ-1 … SQ-16): the pure rules the app mirrors. The server enforces every
// one of them again in SQL (K1); these exist so the UI never offers an action the server would refuse, and so the
// rules have Swift Testing tests (§9). Nothing here touches the network, a module kind or a Screen Time token.

/// Why a squad action is refused. Pure value; the app maps it to String Catalog keys.
public enum SquadRefusal: Error, Sendable, Hashable {
  // Membership (SQ-1, SQ-3, SQ-11)
  /// P4-InSquad / SQ-1: one squad per user.
  case alreadyInSquad
  /// K3-Full: members + open codes already at 8, or 8 members.
  case squadFull
  /// D2: at most 3 open (unused, unexpired) codes per squad.
  case tooManyOpenInvites
  /// The caller or the other person is not in this squad (server: `UG_NOT_FOUND`).
  case notAMember
  /// SQ-11: only the owner removes, and never themself (leave instead).
  case notOwner
  case cannotRemoveSelf
  // Cheers (SQ-9)
  case cannotCheerSelf
  case cheerAlreadySentToday
  case squadCheerLimitReached
  // Weekly check-in (SQ-6)
  /// `week_start` is not a Monday, or outside the server's ±1 day window.
  case weekNotAccepted
}

/// D1/SQ-4: below 3 members a squad is Forming, from 3 on it is Active.
///
/// The raw values are the **proposed** `squad_overview().state` words (`forming` | `active`); they are not frozen in
/// note 11 yet (K0 report open question).
public enum SquadPhase: String, Sendable, Codable, Hashable, CaseIterable {
  case forming
  case active
}

/// `squad_role`: `owner` | `member` (frozen, K0).
public enum SquadRole: String, Sendable, Codable, Hashable, CaseIterable {
  case owner
  case member
}

/// D11 `squad_week_mood` (frozen, K0). "Just checking in" has no mood: it is `null` on the wire.
public enum SquadWeekMood: String, Sendable, Codable, Hashable, CaseIterable {
  case good
  case mixed
  case rough
}

/// SQ-6 / K4-Ask: the four Weekly check-in answers.
public enum SquadCheckInAnswer: String, Sendable, Codable, Hashable, CaseIterable {
  case good
  case mixed
  case rough
  case justCheckingIn

  /// The mood this answer carries (nil for "Just checking in").
  public var mood: SquadWeekMood? {
    switch self {
    case .good: .good
    case .mixed: .mixed
    case .rough: .rough
    case .justCheckingIn: nil
    }
  }
}

/// Every squad constant from note 11, in one place.
public enum SquadLimits {
  /// D6 / §1: 3–8 members.
  public static let minActiveMembers = 3
  public static let maxMembers = 8
  /// D2: open (unused, unexpired) codes per squad.
  public static let maxOpenInvites = 3
  /// SQ-2: invite codes live 24 h.
  public static let inviteLifetime: TimeInterval = 24 * 3600
  /// SQ-9: cheers.
  public static let cheersPerPairPerDay = 1
  public static let cheersPerSquadPerDay = 20
  /// SQ-5: an overall streak older than this many days shows "—".
  public static let statsStaleAfterDays = 7
  /// D9: rejoin bar after a removal.
  public static let rejoinBarDays = 30
  /// D10: check-ins older than current Monday − 14 days are deleted (only current + previous week are read).
  public static let checkInRetentionDays = 14
  /// §5: `streak_weeks` / `best_streak_weeks` / `week_count` bounds.
  public static let maxStreakWeeks = 5300
  /// §5: `squad_stats.overall_current` / `overall_best` bounds (same as ST-3 streak counts).
  public static let overallStreakRange = 0...36_600
  /// SQ-6: the local reminder fires Sunday 18:00 if the week is unanswered (`SquadRules.reminderDays`).
  public static let reminderHour = 18
  /// How many Sundays ahead are scheduled at a time (rescheduled whenever the app runs).
  public static let remindersAhead = 4
}

/// One member as the rules need it: opaque account id, role, and when they joined.
public struct SquadMember: Sendable, Codable, Hashable {
  public let userID: UUID
  public let role: SquadRole
  public let joinedAt: Date
  /// The ISO week (Monday) in which they joined (SQ-7 exemption, SQ-5 join-week cut-off).
  public let joinedWeek: LocalDay

  public init(userID: UUID, role: SquadRole, joinedAt: Date, joinedWeek: LocalDay) {
    self.userID = userID
    self.role = role
    self.joinedAt = joinedAt
    self.joinedWeek = joinedWeek
  }
}

/// An invite code's state as the client sees it (never the code or its hash).
public struct SquadInviteStatus: Sendable, Codable, Hashable {
  public let expiresAt: Date
  public let usedAt: Date?

  public init(expiresAt: Date, usedAt: Date? = nil) {
    self.expiresAt = expiresAt
    self.usedAt = usedAt
  }

  /// SQ-2: single-use and 24 h. A code is open while unused and `now < expiresAt`.
  public func isOpen(at now: Date) -> Bool { usedAt == nil && now < expiresAt }
}

/// One cheer that was sent on a day (SQ-9 limit bookkeeping).
public struct SquadCheerRecord: Sendable, Codable, Hashable {
  public let from: UUID
  public let to: UUID
  public let day: LocalDay

  public init(from: UUID, to: UUID, day: LocalDay) {
    self.from = from
    self.to = to
    self.day = day
  }
}

/// One member's stored Weekly check-in (`squad_week_checkins` row as far as the rules care).
public struct SquadWeekCheckIn: Sendable, Codable, Hashable {
  public let weekStart: LocalDay
  /// Null unless the member shared their answer (D5) and the answer had a mood.
  public var mood: SquadWeekMood?
  /// SQ-8: the Rough signal for this week went out already.
  public var roughPushed: Bool

  public init(weekStart: LocalDay, mood: SquadWeekMood?, roughPushed: Bool = false) {
    self.weekStart = weekStart
    self.mood = mood
    self.roughPushed = roughPushed
  }
}

public enum SquadRules {
  // MARK: Phase and invites (SQ-1 … SQ-4, D2)

  /// SQ-4: Forming below 3 members, Active from 3.
  public static func phase(memberCount: Int) -> SquadPhase {
    memberCount >= SquadLimits.minActiveMembers ? .active : .forming
  }

  /// K1-Forming "Invite N more": members still missing until Active (0 once Active).
  public static func membersNeededToActivate(memberCount: Int) -> Int {
    max(0, SquadLimits.minActiveMembers - memberCount)
  }

  /// SQ-2 / D2: may a member create another code? Members + open codes stay ≤ 8, at most 3 open codes.
  /// Full is reported first, because K3-Full is the screen the user needs then.
  public static func canCreateInvite(memberCount: Int, invites: [SquadInviteStatus], now: Date)
    throws(SquadRefusal)
  {
    let open = invites.filter { $0.isOpen(at: now) }.count
    if memberCount + open >= SquadLimits.maxMembers { throw .squadFull }
    if open >= SquadLimits.maxOpenInvites { throw .tooManyOpenInvites }
  }

  /// SQ-2: a new code's expiry.
  public static func inviteExpiry(createdAt: Date) -> Date {
    createdAt + SquadLimits.inviteLifetime
  }

  /// SQ-3 client-side pre-check before any lookup (P4-InSquad comes first, no server call).
  public static func canStartJoin(isInSquad: Bool) throws(SquadRefusal) {
    if isInSquad { throw .alreadyInSquad }
  }

  /// SQ-1: "Start a squad" shows only for someone in no squad.
  public static func canCreateSquad(isInSquad: Bool) throws(SquadRefusal) {
    try canStartJoin(isInSquad: isInSquad)
  }

  /// D9: after a removal the same squad is closed to that person for 30 days (day grain).
  public static func isRejoinBarred(removedOn: LocalDay, today: LocalDay) -> Bool {
    removedOn.days(until: today) < SquadLimits.rejoinBarDays
  }

  // MARK: Leave and remove (SQ-10, SQ-11)

  /// SQ-10: the owner after `leaving` leaves: unchanged if a member leaves; the earliest `joined_at` (ties by
  /// account id, so it is deterministic) when the owner leaves; nil when nobody is left (the squad is deleted).
  public static func ownerAfterLeave(of members: [SquadMember], leaving: UUID) -> UUID? {
    let rest = members.filter { $0.userID != leaving }
    if let owner = rest.first(where: { $0.role == .owner }) { return owner.userID }
    return rest.min {
      ($0.joinedAt, $0.userID.uuidString) < ($1.joinedAt, $1.userID.uuidString)
    }?.userID
  }

  /// SQ-11: only the owner removes, never themself, only a current member.
  public static func canRemove(_ target: UUID, by actor: UUID, in members: [SquadMember])
    throws(SquadRefusal)
  {
    guard let me = members.first(where: { $0.userID == actor }) else {
      throw .notAMember
    }
    guard me.role == .owner else { throw .notOwner }
    if target == actor { throw .cannotRemoveSelf }
    guard members.contains(where: { $0.userID == target }) else { throw .notAMember }
  }

  // MARK: Cheers (SQ-9)

  /// SQ-9: 1 cheer per sender → recipient per day, 20 per squad per day, never to oneself, members only.
  /// `sentToday` = every cheer of this squad on `today`.
  public static func canCheer(
    from sender: UUID, to recipient: UUID, members: Set<UUID>, sentToday: [SquadCheerRecord],
    today: LocalDay
  ) throws(SquadRefusal) {
    if sender == recipient { throw .cannotCheerSelf }
    guard members.contains(sender), members.contains(recipient) else {
      throw .notAMember
    }
    let todays = sentToday.filter { $0.day == today }
    let pair = todays.filter { $0.from == sender && $0.to == recipient }.count
    if pair >= SquadLimits.cheersPerPairPerDay { throw .cheerAlreadySentToday }
    if todays.count >= SquadLimits.cheersPerSquadPerDay { throw .squadCheerLimitReached }
  }

  // MARK: Weekly check-in (SQ-6, SQ-8, D5)

  /// D5 / SQ-6: what may be stored for an answer: the mood only when the member shares it; otherwise nothing.
  public static func storedMood(for answer: SquadCheckInAnswer, sharesAnswer: Bool)
    -> SquadWeekMood?
  {
    sharesAnswer ? answer.mood : nil
  }

  /// SQ-6: an answer can be changed while its week is still the current local week.
  public static func canChangeAnswer(answeredWeek: LocalDay, now: Date, timeZone: TimeZone) -> Bool
  {
    answeredWeek == SquadWeek.start(containing: now, in: timeZone)
  }

  /// SQ-6: the local days (Sundays) on which the 18:00 reminder is still to come: the next `count` Sundays whose week
  /// is not in `answeredWeeks` (week starts). A Sunday counts until 18:00 local; from 18:00 on the next one is first.
  ///
  /// Days, not instants: the app schedules them as wall-clock dates, so a time zone or daylight saving change still
  /// gives Sunday 18:00. More than one, because one repeating trigger could not leave out an answered week, and one
  /// single trigger would stop after the first week in which the app was not opened.
  public static func reminderDays(
    answeredWeeks: Set<LocalDay>, now: Date, timeZone: TimeZone, count: Int = SquadLimits.remindersAhead
  ) -> [LocalDay] {
    guard count > 0 else { return [] }
    let hour = SquadWeek.gregorian(timeZone).component(.hour, from: now)
    let today = SquadWeek.localDay(now, in: timeZone)
    let passed = today.isoWeekday == 7 && hour >= SquadLimits.reminderHour
    var week = today.isoWeekStart.adding(days: passed ? 7 : 0)
    var days: [LocalDay] = []
    while days.count < count {
      if !answeredWeeks.contains(week) { days.append(week.adding(days: 6)) }
      week = week.adding(days: 7)
    }
    return days
  }

  /// SQ-8 / D4: the Rough signal is due (in the next digest) when the member shares their answer, this week's stored
  /// mood is Rough, and it was not sent this week yet. At most once per week: changing Rough → Good → Rough after it
  /// went out never sends a second one. Never derived from resets, unlocks, silence or SOS (no such input exists).
  public static func roughSignalDue(_ checkIn: SquadWeekCheckIn, sharesAnswer: Bool) -> Bool {
    sharesAnswer && checkIn.mood == .rough && !checkIn.roughPushed
  }

  /// SQ-8: turning sharing off nulls the stored mood of the current and the previous week at once (older weeks are
  /// pruned anyway, D10). `roughPushed` stays, so turning it back on cannot resend that week.
  public static func applyOptOut(_ checkIns: [SquadWeekCheckIn], currentWeek: LocalDay)
    -> [SquadWeekCheckIn]
  {
    let affected: Set<LocalDay> = [currentWeek, SquadWeek.previous(currentWeek)]
    return checkIns.map { checkIn in
      var copy = checkIn
      if affected.contains(checkIn.weekStart) { copy.mood = nil }
      return copy
    }
  }

  /// SQ-8 / K4-Done: after turning sharing on, the device may resend this week's answer once so the squad sees it.
  public static func shouldResendAfterOptIn(
    localAnswerWeek: LocalDay?, alreadyResentWeek: LocalDay?, now: Date, timeZone: TimeZone
  ) -> Bool {
    let week = SquadWeek.start(containing: now, in: timeZone)
    return localAnswerWeek == week && alreadyResentWeek != week
  }

  /// D10: the oldest `week_start` still kept.
  public static func oldestRetainedWeek(currentWeek: LocalDay) -> LocalDay {
    currentWeek.adding(days: -SquadLimits.checkInRetentionDays)
  }

  // MARK: What members see (SQ-5, D5)

  /// D5 reveal gate: my own answer is always visible to me (it is kept on the device); another member's mood only
  /// once I answered this week and they shared one.
  public static func visibleMood(
    _ mood: SquadWeekMood?, isMe: Bool, viewerAnsweredThisWeek: Bool
  ) -> SquadWeekMood? {
    (isMe || viewerAnsweredThisWeek) ? mood : nil
  }

  /// SQ-5: "could use some encouragement this week" = shared + Rough. Behind the same reveal gate as the mood, so a
  /// hidden Rough cannot be read off the flag before I answered (D5). Never shown for myself.
  public static func showsNeedsEncouragement(
    sharedMood: SquadWeekMood?, sharesAnswer: Bool, isMe: Bool, viewerAnsweredThisWeek: Bool
  ) -> Bool {
    !isMe && viewerAnsweredThisWeek && sharesAnswer && sharedMood == .rough
  }

  /// SQ-5 join-week cut-off: nothing from before my join week is shown to me.
  public static func isVisible(week: LocalDay, toViewerWhoJoined joinedWeek: LocalDay) -> Bool {
    week >= joinedWeek
  }

  // MARK: Overall streak (SQ-5, SQ-16, D7)

  /// §1 / SQ-16: the kind-free overall streak = the longest current streak over **all** modules (no enabled filter,
  /// same as the partner `overall` view) and the longest best. The result has no module in it.
  public static func overallStreak(of summaries: [StreakSummary]) -> StreakSummary {
    StreakSummary(
      current: summaries.map(\.current).max() ?? 0,
      best: max(summaries.map(\.best).max() ?? 0, summaries.map(\.current).max() ?? 0))
  }

  /// SQ-5: the number shown for a member, or nil for "—": not shared, nothing published, or `as_of` more than 7 days
  /// before `today`. Stats are hidden altogether while Forming (§7).
  public static func displayedOverall(
    current: Int?, asOf: LocalDay?, sharesStreak: Bool, phase: SquadPhase, today: LocalDay
  ) -> Int? {
    guard phase == .active, sharesStreak, let current, let asOf else { return nil }
    return asOf.days(until: today) > SquadLimits.statsStaleAfterDays ? nil : current
  }
}
