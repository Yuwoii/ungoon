import Foundation
import UngoonCore

/// Squads K4 (NFR-6): the in-memory squad backend for the Simulator, previews and tests. It applies the same rules as
/// the server (one squad per user, 8 cap, 3 open codes, single-use codes, mood only with consent, the reveal gate,
/// cheer limits, the squad streak once per week) using UngoonCore's `SquadRules` / `SquadStreak`, and records every
/// outbound payload so tests can check the squad allowlist (PR-1). `clock` is the debug clock for week boundaries.
final class FakeSquadService: SquadService {
  struct Member: Sendable, Hashable {
    var id: UUID
    var name: String
    var role: SquadRole
    var joinedWeek: LocalDay
    var shareStreak = true
    var shareAnswer = false
    /// The overall streak this member published (others: scripted).
    var overall: Int?
  }

  // Scripted state
  var isOffline = false
  /// The next call fails with this error, once.
  var nextError: SquadError?
  var clock: () -> Date = { Date() }
  var timeZone = TimeZone.current
  /// Me (the signed-in account). nil = signed out (`notSignedIn`).
  var me: (id: UUID, name: String)? = (UUID(uuidString: "5D0F7A52-8A3E-4F0E-B7A4-2A9C3E1D6B11")!, "Alex")
  /// Squad codes other people made (normalised) → the inviter and the members of their squad (Simulator: "Jo").
  var knownSquadInvites: [String: [Member]] = [:]
  /// Partner codes `lookUpInvite` reports as `.partner` (the partner fake owns them).
  var knownPartnerInvites: [String: String] = ["K7P2XQ9M": "Alex"]

  // The squad
  private(set) var members: [Member] = []
  private(set) var streak = SquadStreak()
  /// D6: the week a resumed streak was moved to; nobody completed it, so it is not reported as complete.
  private var resumedMarker: LocalDay?
  /// The open codes of my squad (code → expiry).
  private(set) var openInvites: [String: Date] = [:]
  /// This week's check-ins by member (week → mood as stored: nil without consent or "Just checking in").
  private(set) var checkIns: [UUID: (week: LocalDay, mood: SquadWeekMood?)] = [:]
  private(set) var cheers: [SquadCheerRecord] = []
  private(set) var blocked: Set<UUID> = []
  private(set) var removedFromSquad = false

  // Recorded outbound traffic
  private(set) var sentCheckIns: [SquadCheckInPayload] = []
  private(set) var sentCheers: [SquadCheerPayload] = []
  private(set) var publishedStats: [SquadStatsPayload] = []
  /// Every call, by action / RPC name, in order.
  private(set) var calls: [String] = []

  init() {}

  var isInSquad: Bool { !members.isEmpty }
  private var today: LocalDay { SquadWeek.localDay(clock(), in: timeZone) }
  private var currentWeek: LocalDay { SquadWeek.start(containing: clock(), in: timeZone) }

  // MARK: SquadService

  func overview() async throws(SquadError) -> SquadOverview? {
    let myID = try gate("overview")
    guard let mine = member(myID) else { return nil }
    let phase = SquadRules.phase(memberCount: members.count)
    let week = currentWeek
    let answered = checkIns[myID]?.week == week
    let rows = members.sorted { ($0.name, $0.id.uuidString) < ($1.name, $1.id.uuidString) }.map {
      member -> SquadMemberSummary in
      let isMe = member.id == myID
      let checkIn = checkIns[member.id].flatMap { $0.week == week ? $0 : nil }
      let shared = member.shareAnswer ? checkIn?.mood : nil
      return SquadMemberSummary(
        id: member.id, displayName: member.name, role: member.role, isMe: isMe,
        checkedIn: phase == .active ? checkIn != nil : nil,
        mood: phase == .active
          ? SquadRules.visibleMood(shared, isMe: isMe, viewerAnsweredThisWeek: answered) : nil,
        overallStreak: phase == .active && member.shareStreak ? member.overall : nil,
        needsEncouragement: phase == .active
          && SquadRules.showsNeedsEncouragement(
            sharedMood: shared, sharesAnswer: member.shareAnswer, isMe: isMe,
            viewerAnsweredThisWeek: answered))
    }
    return SquadOverview(
      phase: phase, role: mine.role, memberCount: members.count,
      streakWeeks: streak.displayed(currentWeek: week, phase: phase),
      bestStreakWeeks: phase == .active ? streak.bestStreakWeeks : nil,
      lastCompleteWeek: phase == .active ? visibleCompleteWeek(joined: mine.joinedWeek) : nil,
      // `members` is in join order.
      nextOwnerID: mine.role == .owner ? members.first { $0.id != myID }?.id : nil, members: rows)
  }

  /// `squad_overview().last_complete_week`: this or last week, not from before I joined.
  private func visibleCompleteWeek(joined: LocalDay) -> LocalDay? {
    guard let week = streak.lastCompleteWeek, week != resumedMarker, week >= joined,
      week >= SquadWeek.previous(currentWeek)
    else { return nil }
    return week
  }

  func lookUpInvite(code: String) async throws(SquadError) -> InviteLookup {
    _ = try gate("lookup")
    let normalised = InviteCode.normalise(code)
    if let name = knownPartnerInvites[normalised] { return .partner(inviterName: name) }
    guard let inviter = knownSquadInvites[normalised]?.first else { throw .invalidCode }
    return isInSquad
      ? .squadWhileInSquad(inviterName: inviter.name) : .squad(inviterName: inviter.name)
  }

  func create() async throws(SquadError) {
    let myID = try gate("create")
    guard !isInSquad else { throw .alreadyInSquad }
    members = [Member(id: myID, name: me?.name ?? "", role: .owner, joinedWeek: currentWeek)]
    streak = SquadStreak()
    removedFromSquad = false
  }

  func createInvite() async throws(SquadError) -> SquadInvite {
    _ = try gate("invite")
    guard isInSquad else { throw .notInSquad }
    let now = clock()
    openInvites = openInvites.filter { $0.value > now }
    let statuses = openInvites.values.map { SquadInviteStatus(expiresAt: $0) }
    do {
      try SquadRules.canCreateInvite(memberCount: members.count, invites: statuses, now: now)
    } catch {
      throw error == .squadFull ? .squadFull : .inviteLimit
    }
    let alphabet = Array(InviteCode.alphabet)
    var code = ""
    repeat {
      code = String((0..<InviteCode.length).map { _ in alphabet.randomElement() ?? "A" })
    } while openInvites[code] != nil
    let expires = SquadRules.inviteExpiry(createdAt: now)
    openInvites[code] = expires
    return SquadInvite(code: code, expiresAt: expires)
  }

  func join(code: String) async throws(SquadError) {
    let myID = try gate("join")
    guard !isInSquad else { throw .alreadyInSquad }
    let normalised = InviteCode.normalise(code)
    guard let others = knownSquadInvites.removeValue(forKey: normalised),
      others.count < SquadLimits.maxMembers,
      !others.contains(where: { blocked.contains($0.id) })
    else { throw .invalidCode }
    members = others + [Member(id: myID, name: me?.name ?? "", role: .member, joinedWeek: currentWeek)]
    streak = SquadStreak()
    removedFromSquad = false
  }

  func leave() async throws(SquadError) {
    let myID = try gate("leave")
    guard isInSquad else { throw .notInSquad }
    members = []
    checkIns = [:]
    openInvites = [:]
    cheers.removeAll { $0.from == myID || $0.to == myID }
  }

  func remove(member target: UUID) async throws(SquadError) {
    let myID = try gate("remove")
    do {
      try SquadRules.canRemove(target, by: myID, in: members.map(squadMember))
    } catch {
      throw .notInSquad
    }
    members.removeAll { $0.id == target }
    checkIns[target] = nil
    evaluateWeek()
  }

  @discardableResult
  func checkIn(_ payload: SquadCheckInPayload) async throws(SquadError) -> Bool {
    let myID = try gate("checkin")
    guard let mine = member(myID) else { throw .notInSquad }
    // The server window (current ISO week ±1 day) and never a week before I joined.
    guard
      let week = SquadWeek.serverAcceptedWeekStarts(at: clock()).first(where: {
        $0.description == payload.weekStart
      }), week >= mine.joinedWeek
    else { throw .invalidWeek }
    sentCheckIns.append(payload)
    let stored = mine.shareAnswer ? payload.mood : nil
    checkIns[myID] = (week, stored)
    evaluateWeek()
    return stored != nil
  }

  func setSharing(shareStreak: Bool?, shareAnswer: Bool?) async throws(SquadError) -> SquadSharing {
    let myID = try gate("set_sharing")
    guard let index = members.firstIndex(where: { $0.id == myID }) else { throw .notInSquad }
    if let shareStreak { members[index].shareStreak = shareStreak }
    if let shareAnswer { members[index].shareAnswer = shareAnswer }
    // SQ-8: turning the signal off nulls my stored moods at once.
    if !members[index].shareAnswer, let checkIn = checkIns[myID] {
      checkIns[myID] = (checkIn.week, nil)
    }
    return SquadSharing(
      shareStreak: members[index].shareStreak, shareAnswer: members[index].shareAnswer)
  }

  func cheer(_ payload: SquadCheerPayload) async throws(SquadError) {
    let myID = try gate("cheer")
    let day = today
    do {
      try SquadRules.canCheer(
        from: myID, to: payload.recipient, members: Set(members.map(\.id)),
        sentToday: cheers.filter { $0.day == day }, today: day)
    } catch {
      switch error {
      case .cheerAlreadySentToday, .squadCheerLimitReached: throw .cheerLimit
      default: throw .notInSquad
      }
    }
    sentCheers.append(payload)
    // A block in either direction makes the cheer a silent no-op (the blocked person is never told).
    if !blocked.contains(payload.recipient) {
      cheers.append(SquadCheerRecord(from: myID, to: payload.recipient, day: day))
    }
  }

  func block(member target: UUID) async throws(SquadError) {
    let myID = try gate("block")
    guard target != myID, member(target) != nil else { throw .notInSquad }
    blocked.insert(target)
  }

  func unblock(member target: UUID) async throws(SquadError) {
    _ = try gate("unblock")
    blocked.remove(target)
  }

  func publishStats(_ payload: SquadStatsPayload) async throws(SquadError) {
    let myID = try gate("publish_squad_stats")
    guard let index = members.firstIndex(where: { $0.id == myID }) else { throw .notInSquad }
    publishedStats.append(payload)
    members[index].overall = payload.current
  }

  // MARK: Debug and test helpers

  /// Simulator / tests: another person joins my squad (their `squad_member_joined` push is not modelled).
  @discardableResult
  func debugAddMember(name: String, overall: Int? = nil, shareAnswer: Bool = false) -> UUID {
    let id = UUID()
    members.append(
      Member(
        id: id, name: name, role: .member, joinedWeek: currentWeek, shareAnswer: shareAnswer,
        overall: overall))
    if members.count == SquadLimits.minActiveMembers {
      let before = streak.lastCompleteWeek
      streak.resumeAfterForming(currentWeek: currentWeek)
      if streak.lastCompleteWeek != before { resumedMarker = streak.lastCompleteWeek }
    }
    return id
  }

  /// Another member answers this week (stored as the server would: the mood only with their consent).
  func debugCheckIn(_ member: UUID, mood: SquadWeekMood?) {
    guard let other = self.member(member) else { return }
    checkIns[member] = (currentWeek, other.shareAnswer ? mood : nil)
    evaluateWeek()
  }

  /// The owner removed me (SQ-11): the next overview is K1-Removed / K1-None.
  func debugRemoveMe() {
    members = []
    checkIns = [:]
    removedFromSquad = true
  }

  // MARK: Private

  private func gate(_ call: String) throws(SquadError) -> UUID {
    calls.append(call)
    if let error = nextError {
      nextError = nil
      throw error
    }
    if isOffline { throw .offline }
    guard let me else { throw .notSignedIn }
    return me.id
  }

  private func member(_ id: UUID) -> Member? { members.first { $0.id == id } }

  private func squadMember(_ member: Member) -> SquadMember {
    SquadMember(
      userID: member.id, role: member.role, joinedAt: clock(), joinedWeek: member.joinedWeek)
  }

  /// SQ-7: the current week completes once every required member answered (Active squads only).
  private func evaluateWeek() {
    let week = currentWeek
    SquadStreakRules.evaluate(
      &streak, week: week, members: members.map(squadMember),
      checkedIn: Set(checkIns.filter { $0.value.week == week }.keys))
  }
}
