import Foundation
import Observation
import UngoonCore

// Squads K4 (vault "11 Squads" §3, §4, §9): the state behind K1–K6 and P4-Squad. Views are K5's (K1 has a minimal
// placeholder, `K1SquadHomeView`, so the squad route and push taps have a destination).
// Squad screens show display names, roles, check-in states, shared moods and overall streak numbers only (SQ-5);
// never a module kind, a level, a time of day or anything about an app or site (D7).

/// K1 · Squad home, and the state every squad screen reads.
@Observable
final class SquadStore {
  /// K1 states (wireframes K1): None → Forming → Active, plus loading and the failure states.
  enum Phase: Equatable {
    /// Nothing loaded yet in this store.
    case loading
    /// K1-None: in no squad (Start → K2 · Join → P4).
    case none
    /// K1-Removed: the owner removed me (a `squad_removed` push, or a load that found me gone after being in a
    /// squad: `AppModel.showsSquadRemovalNotice`, so a fresh store and a relaunch from the push show it too).
    case removed
    /// K1-Forming: fewer than 3 members (names and "Invite N more" only).
    case forming(SquadOverview)
    /// K1-Active.
    case active(SquadOverview)
    /// K1-Offline / K1-Error (with nothing loaded before).
    case failed(SquadError)
  }

  let app: AppModel
  private(set) var phase: Phase = .loading
  /// The last loaded squad (kept while a later refresh fails, so K1 can show it with an offline line).
  private(set) var overview: SquadOverview?
  /// The last action's failure (K3-Error, K5-CheerLimit, P4-Error, …); nil after a success.
  private(set) var lastError: SquadError?
  /// K3: the code made in this process (the server keeps only its hash, so an older code cannot be shown again).
  private(set) var invite: SquadInvite?
  /// K6 toggles; nil until read (`loadSharing`) or set.
  private(set) var sharing: SquadSharing?
  /// K4: my answer this week, as I gave it (kept on the phone, never read back from the server; with the opt-in off
  /// the server holds no mood at all, D5). The week it belongs to: an answer from last week is not "this week".
  private(set) var myAnswer: (week: LocalDay, answer: SquadCheckInAnswer)?
  /// K5-CheerSent: the members I cheered today (cleared when the day changes).
  private(set) var cheeredToday: (day: LocalDay, members: Set<UUID>)?
  var isWorking = false

  init(app: AppModel) { self.app = app }

  private var service: any SquadService { app.env.squad }
  private var timeZone: TimeZone { app.calendar.timeZone }
  var currentWeek: LocalDay { SquadWeek.start(containing: app.now, in: timeZone) }

  var isInSquad: Bool { overview != nil }
  var isOwner: Bool { overview?.role == .owner }

  /// K1: did I do this week's Weekly check-in? From the server's row (`checked_in`) when Active, else from the phone.
  var hasAnsweredThisWeek: Bool {
    if let me = overview?.me, let checked = me.checkedIn { return checked }
    return answerThisWeek != nil
  }

  /// K4-Done / K1: my answer for the current week, if I gave one on this phone.
  var answerThisWeek: SquadCheckInAnswer? {
    guard let myAnswer, myAnswer.week == currentWeek else { return nil }
    return myAnswer.answer
  }

  /// Members other than me (K5 targets), in the server's order.
  var otherMembers: [SquadMemberSummary] { overview?.members.filter { !$0.isMe } ?? [] }

  /// K5: "Cheer" is offered (the server still enforces 1 per member per day and 20 per squad per day).
  func canCheer(_ member: SquadMemberSummary) -> Bool {
    guard !member.isMe, overview?.members.contains(where: { $0.id == member.id }) == true else { return false }
    return !(cheeredTodaySet.contains(member.id))
  }

  private var cheeredTodaySet: Set<UUID> {
    let today = SquadWeek.localDay(app.now, in: timeZone)
    guard let cheeredToday, cheeredToday.day == today else { return [] }
    return cheeredToday.members
  }

  // MARK: Load

  /// K1 appears, pull-to-refresh, a squad push tap.
  func refresh() async {
    do {
      let loaded = try await service.overview()
      apply(loaded)
      lastError = nil
      await app.squadMembershipChanged(loaded != nil)
    } catch {
      lastError = error
      // Offline after a `squad_removed` tap: the push already said so, K1-Removed needs no load.
      if overview == nil { phase = app.showsSquadRemovalNotice ? .removed : .failed(error) }
    }
  }

  private func apply(_ loaded: SquadOverview?) {
    let wasInSquad = overview != nil
    overview = loaded
    guard let loaded else {
      // Gone between two loads without leaving here: the owner removed me (SQ-11), or the squad no longer exists.
      // A fresh store learns it from the app (push tap, launch refresh, refused stats upload).
      // `leave()` and sign-out clear the app's membership first, so neither counts as a removal.
      if wasInSquad || app.isInSquad == true { app.setSquadRemovalNotice(true) }
      phase = app.showsSquadRemovalNotice ? .removed : .none
      invite = nil
      sharing = nil
      return
    }
    // In a squad (again): an old removal notice no longer applies.
    app.setSquadRemovalNotice(false)
    phase = loaded.phase == .active ? .active(loaded) : .forming(loaded)
  }

  /// K1-Removed "Got it" → K1-None (shown once).
  func acknowledgeRemoval() {
    guard phase == .removed else { return }
    app.setSquadRemovalNotice(false)
    phase = .none
  }

  // MARK: Membership (K2, P4-Squad, K6)

  /// K2 "Start a squad" (SQ-1).
  func create() async -> Bool {
    await run { () async throws(SquadError) in
      do throws(SquadRefusal) {
        try SquadRules.canCreateSquad(isInSquad: isInSquad)
      } catch {
        throw SquadError(error)
      }
      try await service.create()
    }
  }

  /// P4: what a typed or pasted code leads to (P4-Squad / P4-InSquad, or the partner path).
  func lookUp(code: String) async -> InviteLookup? {
    isWorking = true
    defer { isWorking = false }
    do {
      let found = try await service.lookUpInvite(code: code)
      lastError = nil
      return found
    } catch {
      lastError = error
      return nil
    }
  }

  /// P4-Squad "Join" (SQ-3). P4-InSquad is decided on the phone first (no server call).
  func join(code: String) async -> Bool {
    await run { () async throws(SquadError) in
      do throws(SquadRefusal) {
        try SquadRules.canStartJoin(isInSquad: isInSquad)
      } catch {
        throw SquadError(error)
      }
      try await service.join(code: code)
    }
  }

  /// K6 "Leave the squad" (SQ-10): silent and immediate.
  func leave() async -> Bool {
    let done = await run(reload: false) { () async throws(SquadError) in try await service.leave() }
    guard done else { return false }
    overview = nil
    phase = .none
    invite = nil
    sharing = nil
    myAnswer = nil
    cheeredToday = nil
    await app.squadMembershipChanged(false)
    return true
  }

  // MARK: Invite (K3)

  /// K3-Ready. K3-Full / K3-Error come from `lastError` (`.squadFull`, `.inviteLimit`, `.offline`, …).
  func createInvite() async -> SquadInvite? {
    isWorking = true
    defer { isWorking = false }
    do {
      let made = try await service.createInvite()
      invite = made
      lastError = nil
      return made
    } catch {
      lastError = error
      return nil
    }
  }

  // MARK: Weekly check-in (K4)

  /// K4-Confirm → K4-Done. The payload drops the mood unless I share my answer (D5); the phone keeps my own answer.
  /// The opt-in is read from the server first when this store has not loaded it: guessing "off" would send no mood
  /// and the upsert would wipe a mood already shared this week. If it cannot be read, nothing is sent.
  func checkIn(_ answer: SquadCheckInAnswer) async -> Bool {
    if sharing == nil {
      isWorking = true
      await loadSharing()
      isWorking = false
      guard sharing != nil else { return false }
    }
    let shares = sharing?.shareAnswer ?? false
    let week = currentWeek
    let done = await run { () async throws(SquadError) in
      let payload: SquadCheckInPayload
      do {
        payload = try SquadCheckInPayload(
          answer: answer, sharesAnswer: shares, now: app.now, timeZone: timeZone)
      } catch {
        throw .invalidWeek
      }
      try await service.checkIn(payload)
    }
    if done { myAnswer = (week, answer) }
    return done
  }

  // MARK: Settings (K6)

  /// K6 appears: the current toggles (a `set_sharing` call without flags reads them).
  func loadSharing() async {
    do {
      sharing = try await service.setSharing(shareStreak: nil, shareAnswer: nil)
      lastError = nil
    } catch {
      lastError = error
    }
  }

  /// K6 "Share my streak" (SQ-13). Off hides the number at once.
  func setShareStreak(_ on: Bool) async -> Bool {
    await setSharing(shareStreak: on, shareAnswer: nil)
  }

  /// K6 / K4-Done "Let my squad see my weekly answer" (SQ-8, D5). Turning it on applies from the next answer;
  /// K4-Done may resend this week's answer once (`resendAnswerAfterOptIn`).
  func setShareAnswer(_ on: Bool) async -> Bool {
    await setSharing(shareStreak: nil, shareAnswer: on)
  }

  /// SQ-8: after opting in on K4-Done, this week's answer goes once more, now with its mood.
  func resendAnswerAfterOptIn() async -> Bool {
    guard let answer = answerThisWeek, answer.mood != nil, sharing?.shareAnswer == true else {
      return false
    }
    return await checkIn(answer)
  }

  private func setSharing(shareStreak: Bool?, shareAnswer: Bool?) async -> Bool {
    await run(reload: true) { () async throws(SquadError) in
      sharing = try await service.setSharing(shareStreak: shareStreak, shareAnswer: shareAnswer)
    }
  }

  // MARK: Members (K5)

  /// K5 "Cheer" → K5-CheerSent; `.cheerLimit` → K5-CheerLimit. A second cheer to the same member today is refused
  /// here, without a call (the server enforces it too, and the squad-wide 20 per day).
  func cheer(_ member: SquadMemberSummary) async -> Bool {
    guard let me = overview?.me else { return false }
    guard canCheer(member) else {
      lastError = cheeredTodaySet.contains(member.id) ? .cheerLimit : .notInSquad
      return false
    }
    let done = await run(reload: false) { () async throws(SquadError) in
      let payload: SquadCheerPayload
      do {
        payload = try SquadCheerPayload(to: member.id, from: me.id)
      } catch {
        throw .notInSquad
      }
      try await service.cheer(payload)
    }
    if done {
      let today = SquadWeek.localDay(app.now, in: timeZone)
      var set = cheeredTodaySet
      set.insert(member.id)
      cheeredToday = (today, set)
    }
    return done
  }

  /// K5-ConfirmRemove (owner only, SQ-11).
  func remove(_ member: SquadMemberSummary) async -> Bool {
    await run { () async throws(SquadError) in try await service.remove(member: member.id) }
  }

  /// K5-ConfirmBlock (SQ-12). The blocked person is not told; K5 then offers "Leave the squad".
  func block(_ member: SquadMemberSummary) async -> Bool {
    await run(reload: false) { () async throws(SquadError) in
      try await service.block(member: member.id)
    }
  }

  func unblock(_ member: UUID) async -> Bool {
    await run(reload: false) { () async throws(SquadError) in try await service.unblock(member: member) }
  }

  // MARK: Private

  /// Runs one action; on success reloads K1 (and reports the membership to the app), on failure keeps the error.
  private func run(reload: Bool = true, _ work: () async throws(SquadError) -> Void) async -> Bool {
    isWorking = true
    defer { isWorking = false }
    do {
      try await work()
      lastError = nil
    } catch {
      lastError = error
      return false
    }
    if reload { await refresh() }
    return true
  }
}

extension SquadError {
  /// The phone-side pre-checks (UngoonCore `SquadRules`) in the screens' terms.
  init(_ refusal: SquadRefusal) {
    switch refusal {
    case .alreadyInSquad: self = .alreadyInSquad
    case .squadFull: self = .squadFull
    case .tooManyOpenInvites: self = .inviteLimit
    case .cheerAlreadySentToday, .squadCheerLimitReached: self = .cheerLimit
    case .weekNotAccepted: self = .invalidWeek
    case .notAMember, .notOwner, .cannotRemoveSelf, .cannotCheerSelf: self = .notInSquad
    }
  }
}
