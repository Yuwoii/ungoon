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

  /// K1's sheets (K2, join, K3, K4, K5). K6 is pushed.
  enum Sheet: Hashable, Identifiable {
    case start
    case join
    case invite
    case checkIn
    case member(SquadMemberSummary)

    var id: String {
      switch self {
      case .start: "start"
      case .join: "join"
      case .invite: "invite"
      case .checkIn: "checkIn"
      case .member(let member): "member-\(member.id.uuidString)"
      }
    }
  }

  let app: AppModel
  private(set) var phase: Phase = .loading
  /// While a sheet is up (and until it has finished closing, see `sheetDismissed()`), O7-Squad waits in `AppModel`.
  var sheet: Sheet? {
    didSet { if sheet != nil { app.holdPrePrompts() } }
  }
  /// The last loaded squad (kept while a later refresh fails, so K1 can show it with an offline line).
  private(set) var overview: SquadOverview?
  /// The week `overview` calls "this week": the server's (Zurich), when it was loaded.
  private var overviewWeek: LocalDay?
  /// The last action's failure (K3-Error, K5-CheerLimit, P4-Error, …); nil after a success.
  private(set) var lastError: SquadError?
  /// K3: the code made in this process (the server keeps only its hash, so an older code cannot be shown again).
  private(set) var invite: SquadInvite?
  /// The members when `invite` was made (anyone who joined later may have used it).
  private var inviteMembers: Set<UUID>?
  /// K6 toggles; nil until read (`loadSharing`) or set.
  private(set) var sharing: SquadSharing?
  /// K5-CheerSent: the members I cheered today (cleared when the day changes).
  private(set) var cheeredToday: (day: LocalDay, members: Set<UUID>)?
  var isWorking = false
  /// The stats upload a switch change started (tests await it; screens never do).
  private(set) var statsUpload: Task<Void, Never>?
  /// K1 loads on appear (live, ✅ owner 2026-12-15). Previews pass false and seed `phase` instead.
  let loadsOnAppear: Bool
  /// Only the Partner tab's K1 answers `AppModel.squadEntryRequest` (a K1 left open under Settings must not take it).
  let takesEntryRequests: Bool

  init(app: AppModel, takesEntryRequests: Bool = false) {
    self.app = app
    loadsOnAppear = true
    self.takesEntryRequests = takesEntryRequests
  }

  /// Previews and tests: a store already in a K1 state (no load on appear). `sharing` / `answer` seed K4 and K6.
  init(
    app: AppModel, phase: Phase, sharing: SquadSharing? = nil, answer: SquadCheckInAnswer? = nil,
    lastError: SquadError? = nil
  ) {
    self.app = app
    loadsOnAppear = false
    takesEntryRequests = false
    self.phase = phase
    switch phase {
    case .forming(let loaded), .active(let loaded): overview = loaded
    default: overview = nil
    }
    overviewWeek = SquadWeek.serverWeekStart(at: app.now)
    self.sharing = sharing
    self.lastError = lastError
    if let answer {
      let week = SquadWeek.start(containing: app.now, in: app.calendar.timeZone)
      app.updateSquadLocal { $0.answer = .init(week: week, answer: answer) }
    }
  }

  private var service: any SquadService { app.env.squad }
  private var timeZone: TimeZone { app.calendar.timeZone }
  var currentWeek: LocalDay { SquadWeek.start(containing: app.now, in: timeZone) }

  var isInSquad: Bool { overview != nil }
  var isOwner: Bool { overview?.role == .owner }

  /// K1: did I do this week's Weekly check-in? "This week" is the phone's local week. The server's `checked_in` is
  /// about its own week (Zurich), so it counts only while both are the same week: on Sunday evening in New York the
  /// server is already in the next one, on Monday morning in Auckland still in the last one. Else the phone knows.
  var hasAnsweredThisWeek: Bool {
    if overviewWeek == currentWeek, let checked = overview?.me?.checkedIn { return checked }
    return app.squadLocal.answeredWeeks.contains(currentWeek)
  }

  /// K4-Done / K1: my answer for the current week, if I gave one on this phone. Kept on the phone across launches and
  /// never read back from the server (with the opt-in off it holds no mood at all, D5). An answer from last week is
  /// not "this week".
  var answerThisWeek: SquadCheckInAnswer? {
    guard let mine = app.squadLocal.answer, mine.week == currentWeek else { return nil }
    return mine.answer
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

  // MARK: K1 presentation (text only; the rules are above and in UngoonCore)

  /// K1 title: "{owner}'s squad" (no squad names, §1), or "Squad" while none is loaded.
  var title: String {
    guard let owner = overview?.ownerName else { return String(localized: "Squad") }
    return String(localized: "\(owner)'s squad")
  }

  /// K1-Forming: "2 of at least 3 people".
  var formingLine: String? {
    guard case .forming(let loaded) = phase else { return nil }
    return String(localized: "\(loaded.memberCount) of at least \(SquadLimits.minActiveMembers) people")
  }

  /// K1-Forming's prominent button: "Invite 1 more".
  var inviteMoreTitle: String? {
    guard case .forming(let loaded) = phase, loaded.membersNeededToActivate > 0 else { return nil }
    return String(localized: "Invite \(loaded.membersNeededToActivate) more")
  }

  /// K1-Active header: "4 people · Squad streak: 3 weeks".
  var activeHeaderLine: String? {
    guard case .active(let loaded) = phase else { return nil }
    let people = String(localized: "\(loaded.memberCount) people")
    let weeks = String(localized: "Squad streak: \(loaded.streakWeeks ?? 0) weeks")
    return "\(people) · \(weeks)"
  }

  /// K1-Active: the "Do your Weekly check-in" card until I answered this week.
  var showsCheckInCard: Bool {
    guard case .active = phase else { return false }
    return !hasAnsweredThisWeek
  }

  /// K1-WeekComplete (SQ-7): the server counted a week as complete and its card was not dismissed yet. Also for last
  /// week: the last answer often comes on Sunday evening, and the push about it goes out on Monday at 18:00. The
  /// server decides, so a member who joined this week (exempt, still "Not yet") does not hold the card back.
  var showsWeekComplete: Bool {
    guard case .active(let loaded) = phase, let weeks = loaded.streakWeeks, weeks > 0,
      let complete = loaded.lastCompleteWeek
    else { return false }
    return app.squadLocal.celebratedWeek != complete
  }

  /// "Everyone checked in. 4 weeks in a row."
  var weekCompleteLine: String? {
    guard showsWeekComplete, let weeks = overview?.streakWeeks else { return nil }
    return String(localized: "\(weeks) weeks in a row.")
  }

  /// K1-WeekComplete "Nice": shown once per completed week.
  func acknowledgeWeekComplete() {
    guard let complete = overview?.lastCompleteWeek else { return }
    app.updateSquadLocal { $0.celebratedWeek = complete }
  }

  /// K1 member row tap: my own row opens no sheet (K5).
  func openMember(_ member: SquadMemberSummary) {
    guard !member.isMe else { return }
    sheet = .member(member)
  }

  /// K6-ConfirmLeave / K5 after a block: "Leave Alex's squad?" / "Leave your squad?" (owner).
  var leaveTitle: String {
    if isOwner { return String(localized: "Leave your squad?") }
    guard let owner = overview?.ownerName else { return String(localized: "Leave the squad?") }
    return String(localized: "Leave \(owner)'s squad?")
  }

  /// K6-ConfirmLeave / -LeaveOwner: the server says who comes next (the member who joined first, SQ-10). Described
  /// instead of named only if it did not.
  var leaveMessage: String {
    guard isOwner else { return String(localized: "You can rejoin only with a new code.") }
    if (overview?.memberCount ?? 1) <= 1 { return String(localized: "The squad ends.") }
    if let next = overview?.nextOwnerName { return String(localized: "\(next) becomes owner.") }
    return String(localized: "The member who joined first becomes owner.")
  }

  /// K1-Offline: the last loaded squad with the offline line on top.
  var isShowingStaleSquad: Bool { lastError == .offline && overview != nil }

  /// K1 member rows (SQ-5), in the server's order. My own row agrees with the check-in card (`hasAnsweredThisWeek`);
  /// the reveal gate (D5) is the server's, so it keeps the server's flag.
  var rows: [SquadMemberRowText] {
    let viewerAnswered = overview?.me?.checkedIn ?? hasAnsweredThisWeek
    return (overview?.members ?? []).map { member in
      var shown = member
      if member.isMe, let checked = member.checkedIn, checked != hasAnsweredThisWeek {
        shown.checkedIn = hasAnsweredThisWeek
        // A mood of the server's other week.
        shown.mood = nil
      }
      return SquadMemberRowText(member: shown, viewerAnswered: viewerAnswered)
    }
  }

  // MARK: Load

  /// K1 appears, pull-to-refresh, a squad push tap.
  func refresh() async {
    await load()
    openRequestedEntry()
  }

  /// The sheet a P1 row or a reminder tap asked for, once K1 knows its state. Dropped when it does not fit any more
  /// (a check-in without an Active squad, "Start" while in one, nothing loaded).
  func openRequestedEntry() {
    guard takesEntryRequests, let entry = app.squadEntryRequest, phase != .loading else { return }
    app.setSquadEntryRequest(nil)
    switch (entry, phase) {
    case (.checkIn, .active): sheet = .checkIn
    case (.start, .none): sheet = .start
    case (.join, .none): sheet = .join
    default: break
    }
  }

  private func load() async {
    let answersSeen = app.squadAnswerCount
    do {
      let loaded = try await service.overview()
      apply(loaded)
      lastError = nil
      await app.squadMembershipChanged(loaded, answersSeen: answersSeen)
    } catch {
      // Signed out: K1-None (Start → K2-NeedsAccount, Join → needsAccount), never a K1-Error whose "Try again"
      // cannot succeed. Sign-out already cleared the app's membership, so this is no removal.
      if error == .notSignedIn {
        lastError = nil
        clearSquadState()
        phase = .none
        return
      }
      lastError = error
      // Offline after a `squad_removed` tap: the push already said so, K1-Removed needs no load.
      if overview == nil { phase = app.showsSquadRemovalNotice ? .removed : .failed(error) }
    }
  }

  /// No squad here any more (signed out, left): nothing of the old one stays on screen.
  private func clearSquadState() {
    overview = nil
    invite = nil
    inviteMembers = nil
    sharing = nil
  }

  private func apply(_ loaded: SquadOverview?) {
    let wasInSquad = overview != nil
    overview = loaded
    overviewWeek = SquadWeek.serverWeekStart(at: app.now)
    guard let loaded else {
      // Gone between two loads without leaving here: the owner removed me (SQ-11), or the squad no longer exists.
      // A fresh store learns it from the app (push tap, launch refresh, refused stats upload).
      // `leave()` and sign-out clear the app's membership first, so neither counts as a removal.
      if wasInSquad || app.isInSquad == true { app.setSquadRemovalNotice(true) }
      phase = app.showsSquadRemovalNotice ? .removed : .none
      clearSquadState()
      return
    }
    // In a squad (again): an old removal notice no longer applies.
    app.setSquadRemovalNotice(false)
    // Codes work once (SQ-2): once someone joined after the code was made, it may be the used one, so K3 makes a new
    // one rather than show a dead code.
    if let known = inviteMembers, !Set(loaded.members.map(\.id)).isSubset(of: known) {
      invite = nil
      inviteMembers = nil
    }
    phase = loaded.phase == .active ? .active(loaded) : .forming(loaded)
  }

  /// K1-Removed "Got it" → K1-None (shown once).
  func acknowledgeRemoval() {
    guard phase == .removed else { return }
    app.setSquadRemovalNotice(false)
    phase = .none
  }

  /// The K1 sheet has finished closing and K1 shows again: O7-Squad is offered now (`AppModel.presentQueuedPrePrompt`).
  /// Nothing when one sheet was swapped for the next.
  func sheetDismissed() {
    guard sheet == nil else { return }
    app.presentQueuedPrePrompt()
  }

  // MARK: Membership (K2, P4-Squad, K6)

  /// K2 "Start a squad" (SQ-1).
  func create() async -> Bool {
    let done = await run { () async throws(SquadError) in
      do throws(SquadRefusal) {
        try SquadRules.canCreateSquad(isInSquad: isInSquad)
      } catch {
        throw SquadError(error)
      }
      try await service.create()
      app.squadMembershipStarted()
    }
    // O7-Squad (✅ owner 2026-12-15): once, only if iOS was never asked. Squad pushes and the Sunday reminder need it.
    if done { app.queuePrePrompt(.squad) }
    return done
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
    let done = await run { () async throws(SquadError) in
      do throws(SquadRefusal) {
        try SquadRules.canStartJoin(isInSquad: isInSquad)
      } catch {
        throw SquadError(error)
      }
      try await service.join(code: code)
      app.squadMembershipStarted()
    }
    if done { app.queuePrePrompt(.squad) }
    return done
  }

  /// K6 "Leave the squad" (SQ-10): silent and immediate.
  func leave() async -> Bool {
    let done = await run(reload: false) { () async throws(SquadError) in try await service.leave() }
    guard done else { return false }
    clearSquadState()
    phase = .none
    cheeredToday = nil
    await app.squadMembershipChanged(nil)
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
      inviteMembers = overview.map { Set($0.members.map(\.id)) }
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
    if done { await app.squadAnswered(answer, week: week) }
    return done
  }

  // MARK: Settings (K6)

  /// K6 appears: the current toggles (a `set_sharing` call without flags reads them).
  func loadSharing() async {
    do {
      let loaded = try await service.setSharing(shareStreak: nil, shareAnswer: nil)
      sharing = loaded
      lastError = nil
      sharingLoaded(loaded)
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

  /// The app learns the result too: switching "Share my streak" back on publishes the stats at once (owner decision
  /// 2026-12-15, batch 2 item 6), off stops the uploads.
  private func setSharing(shareStreak: Bool?, shareAnswer: Bool?) async -> Bool {
    let done = await run(reload: true) { () async throws(SquadError) in
      sharing = try await service.setSharing(shareStreak: shareStreak, shareAnswer: shareAnswer)
    }
    if done, let sharing { sharingLoaded(sharing) }
    return done
  }

  /// Tells the app; a due stats upload runs on its own task, so no screen waits for it (`statsUpload`).
  private func sharingLoaded(_ loaded: SquadSharing) {
    guard app.squadSharingLoaded(loaded) else { return }
    let app = app
    statsUpload = Task { await app.publishSquadStatsIfNeeded() }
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
