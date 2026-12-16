import Foundation
import Observation
import UngoonCore

// Squads K5 (vault "06 Wireframes" §7a, "11 Squads" §4): the state behind the K2–K6 sheets and the K1 rows. Each
// store is thin: the squad calls and rules stay in `SquadStore` (and UngoonCore `SquadRules`); these only hold which
// state a sheet is in and the words for it. Nothing here shows or sends a module kind, a level, a time of day or
// anything about an app or site (SQ-5, D7).

// MARK: - K1 row

/// One K1 member row as text (SQ-5): name and role, Weekly check-in ✓ / not yet, the mood if revealed, the overall
/// streak or "—", the encouragement line. State is always words or a symbol with words, never colour alone.
struct SquadMemberRowText: Hashable, Identifiable {
  let member: SquadMemberSummary
  /// Did I answer this week (the D5 reveal gate)?
  let viewerAnswered: Bool

  var id: UUID { member.id }

  /// "Alex (owner) · you".
  var name: String {
    var text = member.displayName
    if member.role == .owner { text = String(localized: "\(text) (owner)") }
    if member.isMe { text = String(localized: "\(text) · you") }
    return text
  }

  /// nil while Forming (no stats, SQ-4).
  var hasCheckedIn: Bool? { member.checkedIn }

  /// "Checked in" / "Not yet"; nil while Forming.
  var checkInText: String? {
    member.checkedIn.map { $0 ? String(localized: "Checked in") : String(localized: "Not yet") }
  }

  /// The answer hides until I answered this week (D5): shown as "Hidden" for a member who checked in.
  var isMoodHidden: Bool {
    !member.isMe && !viewerAnswered && member.checkedIn == true && member.mood == nil
  }

  /// "Good" / "Mixed" / "Rough" / "Hidden"; nil when there is nothing to show.
  var moodText: String? {
    if let mood = member.mood { return Self.moodName(mood) }
    return isMoodHidden ? String(localized: "Hidden") : nil
  }

  /// "12 d" or "—"; nil while Forming.
  var streakText: String? {
    guard member.checkedIn != nil else { return nil }
    guard let days = member.overallStreak else { return "—" }
    return String(localized: "\(days) d")
  }

  var encouragementText: String? {
    member.needsEncouragement ? String(localized: "Could use some encouragement this week") : nil
  }

  /// One VoiceOver element: "Jo, member, checked in this week, good week, streak 12 days".
  var accessibilityLabel: String {
    var parts = [member.displayName]
    parts.append(member.role == .owner ? String(localized: "owner") : String(localized: "member"))
    if member.isMe { parts.append(String(localized: "you")) }
    if let checked = member.checkedIn {
      parts.append(
        checked ? String(localized: "checked in this week") : String(localized: "not checked in yet"))
      if let mood = member.mood {
        parts.append(Self.moodSpoken(mood))
      } else if isMoodHidden {
        parts.append(String(localized: "answer hidden until you check in"))
      }
      if let days = member.overallStreak {
        parts.append(String(localized: "streak \(days) days"))
      } else {
        parts.append(String(localized: "no streak shown"))
      }
    }
    if member.needsEncouragement {
      parts.append(String(localized: "could use some encouragement this week"))
    }
    return parts.joined(separator: ", ")
  }

  static func moodName(_ mood: SquadWeekMood) -> String {
    switch mood {
    case .good: String(localized: "Good")
    case .mixed: String(localized: "Mixed")
    case .rough: String(localized: "Rough")
    }
  }

  static func moodSpoken(_ mood: SquadWeekMood) -> String {
    switch mood {
    case .good: String(localized: "good week")
    case .mixed: String(localized: "mixed week")
    case .rough: String(localized: "rough week")
    }
  }
}

// MARK: - Shared words

/// K2 / P4-Squad / K6 "What your squad sees": one list, the same allowlist as T7 (SQ-5).
enum SquadSharedData {
  static var items: [String] {
    [
      String(localized: "your name"),
      String(localized: "your Weekly check-in"),
      String(localized: "your answer, if you share it"),
      String(localized: "one streak number, if shared"),
    ]
  }
  /// VoiceOver reads the list as one element: "your name, …, 4 items" (one string, no `Text + Text`).
  static var spokenList: String {
    items.joined(separator: ", ") + ", " + String(localized: "\(items.count) items")
  }
  static var never: String { String(localized: "Never apps, sites or which vice.") }
  static var knowsYouUseApp: String {
    String(localized: "Everyone in your squad will know you use \(AppBrand.name).")
  }
  static var relapseLine: String {
    String(localized: "Your streak can show that a relapse happened, never which vice.")
  }
  /// SQ-13: sharing starts on, so starting and joining both say so (App Review 5.1.2(i)).
  static var sharedByDefaultLine: String {
    String(localized: "Your streak is shared unless you turn it off in Squad settings.")
  }
}

/// SquadError → plain words (wireframes §2.1; no raw codes).
enum SquadErrorText {
  static func message(_ error: SquadError, calendar: Calendar) -> String {
    switch error {
    case .offline: String(localized: "You're offline. Squads need a connection.")
    case .notSignedIn: String(localized: "Sign in first.")
    case .alreadyInSquad: String(localized: "You're already in a squad. Leave it first to join another.")
    case .squadFull: String(localized: "Your squad is full: 8 people, counting open invites.")
    case .inviteLimit:
      String(localized: "Your squad already has 3 open invites. Wait until one is used or expires.")
    case .invalidCode: String(localized: "That code doesn't work. Ask for a new one.")
    case .rateLimited(let retryAt):
      String(localized: "Too many tries. Try again at \(Fmt.time(retryAt, calendar)).")
    case .invalidWeek: String(localized: "Your phone's date looks off. Try again later.")
    case .cheerLimit: String(localized: "No more cheers today. Try again tomorrow.")
    case .notInSquad, .server: String(localized: "That didn't work. Try again in a moment.")
    }
  }
}

/// Report (SQ-12 and P5, App Review 1.2): Mail to the published contact with opaque ids only (never a name, D7). nil while
/// no contact address is published (`AppBrand.contactEmail`).
enum SquadReport {
  /// Mail could not be opened (no mail app, no account): the address, to write from anywhere.
  static var failedText: String {
    String(localized: "Couldn't open Mail. Write to \(AppBrand.contactEmail ?? "").")
  }

  static func mailURL(
    member: UUID?, reporter: UUID?, subject: String = String(localized: "Squad report")
  ) -> URL? {
    guard let address = AppBrand.contactEmail else { return nil }
    var components = URLComponents()
    components.scheme = "mailto"
    components.path = address
    var lines: [String] = []
    if let member { lines.append("member: \(member.uuidString)") }
    if let reporter { lines.append("reporter: \(reporter.uuidString)") }
    components.queryItems = [
      URLQueryItem(name: "subject", value: subject),
      URLQueryItem(name: "body", value: lines.joined(separator: "\n")),
    ]
    return components.url
  }
}

// MARK: - K2 Start a squad

@Observable
final class SquadStartStore {
  enum Phase: Equatable {
    /// K2-Explain.
    case explain
    /// K2-NeedsAccount (→ P2, then back here, ON-5).
    case needsAccount
    /// K2-Creating.
    case creating
    case failed(SquadError)
    /// Created: the sheet closes on K1-Forming.
    case done
  }

  let squad: SquadStore
  var phase: Phase

  init(squad: SquadStore, phase: Phase? = nil) {
    self.squad = squad
    self.phase = phase ?? (squad.app.isSignedIn ? .explain : .needsAccount)
  }

  var errorText: String? {
    guard case .failed(let error) = phase else { return nil }
    return SquadErrorText.message(error, calendar: squad.app.calendar)
  }

  /// "Start a squad" (SQ-1).
  func start() async {
    guard squad.app.isSignedIn else {
      phase = .needsAccount
      return
    }
    phase = .creating
    if await squad.create() {
      phase = .done
    } else {
      phase = .failed(squad.lastError ?? .server)
    }
  }

  /// P2 closed: back to K2-Explain when an account now exists.
  func signInFinished() {
    phase = squad.app.isSignedIn ? .explain : .needsAccount
  }
}

// MARK: - Join with a code (P4-Squad / P4-InSquad from K1-None)

@Observable
final class SquadJoinStore {
  enum Phase: Equatable {
    case needsAccount
    /// P4-Entry.
    case entry
    case checking
    /// P4-Squad "Join a squad?".
    case confirm(inviter: String)
    case joining(inviter: String)
    /// P4-InSquad (decided on the phone first).
    case inSquad
    /// A partner code was typed here: it belongs to Partner → "I have a code".
    case partnerCode(inviter: String)
    /// P4-Error (one generic error for every bad code, D13), offline, rate limit.
    case failed(SquadError)
    /// Joined, or "No": the sheet closes.
    case done
  }

  let squad: SquadStore
  var phase: Phase
  var code: String

  init(squad: SquadStore, phase: Phase? = nil, code: String = "") {
    self.squad = squad
    self.code = code
    self.phase = phase ?? (squad.app.isSignedIn ? .entry : .needsAccount)
  }

  var canContinue: Bool {
    guard InviteCode.isComplete(code) else { return false }
    switch phase {
    case .entry, .failed: return true
    default: return false
    }
  }

  var errorText: String? {
    guard case .failed(let error) = phase else { return nil }
    return SquadErrorText.message(error, calendar: squad.app.calendar)
  }

  func normaliseInput(_ value: String) {
    let display = InviteCode.display(InviteCode.extract(value))
    if display != code { code = display }
    if case .failed = phase { phase = .entry }
  }

  /// The system Paste button: read only on the tap (ON-8).
  func paste(_ items: [String]) {
    guard
      let text = items.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
    else { return }
    code = InviteCode.display(InviteCode.extract(text))
    if case .failed = phase { phase = .entry }
  }

  /// "Continue": P4-InSquad without a call when I am already in a squad (SQ-3); otherwise the lookup.
  func continueTapped() async {
    guard canContinue else { return }
    guard !squad.isInSquad else {
      phase = .inSquad
      return
    }
    phase = .checking
    switch await squad.lookUp(code: code) {
    case .squad(let inviter): phase = .confirm(inviter: inviter)
    case .squadWhileInSquad: phase = .inSquad
    case .partner(let inviter): phase = .partnerCode(inviter: inviter)
    case nil: phase = .failed(squad.lastError ?? .server)
    }
  }

  /// P4-Squad "Join" (SQ-3).
  func join() async {
    guard case .confirm(let inviter) = phase else { return }
    phase = .joining(inviter: inviter)
    if await squad.join(code: InviteCode.normalise(code)) {
      phase = .done
    } else {
      phase = squad.lastError == .alreadyInSquad ? .inSquad : .failed(squad.lastError ?? .server)
    }
  }

  func decline() { phase = .done }

  func signInFinished() {
    phase = squad.app.isSignedIn ? .entry : .needsAccount
  }
}

// MARK: - K3 Squad invite

@Observable
final class SquadInviteStore {
  enum Phase: Equatable {
    case creating
    /// K3-Ready.
    case ready(SquadInvite)
    /// K3-Expired.
    case expired
    /// K3-Full.
    case full
    /// D2: 3 open codes already.
    case limit
    /// K3-Offline.
    case offline
    /// K3-Error.
    case error
  }

  let squad: SquadStore
  var phase: Phase
  var didCopy = false

  init(squad: SquadStore, phase: Phase = .creating) {
    self.squad = squad
    self.phase = phase
  }

  /// K3 opens: the code made in this process while it is still valid and nobody joined since (codes work once,
  /// SQ-2; a new one would use up one of the 3 open codes), otherwise a new one. K1 may be stale, so the squad is
  /// reloaded first when an old code could be reused (offline: the old code is shown).
  func appear() async {
    guard phase == .creating else {
      checkExpiry()
      return
    }
    if squad.invite != nil { await squad.refresh() }
    if let invite = squad.invite, invite.expiresAt > squad.app.now {
      phase = .ready(invite)
    } else {
      await create()
    }
  }

  /// K3 "New code".
  func create() async {
    phase = .creating
    didCopy = false
    if let invite = await squad.createInvite() {
      phase = invite.expiresAt > squad.app.now ? .ready(invite) : .expired
      return
    }
    switch squad.lastError {
    case .squadFull: phase = .full
    case .inviteLimit: phase = .limit
    case .offline: phase = .offline
    default: phase = .error
    }
  }

  func checkExpiry() {
    if case .ready(let invite) = phase, invite.expiresAt <= squad.app.now { phase = .expired }
  }

  /// K3-Ready stays open: turns into K3-Expired when the code runs out (the view restarts this on every phase).
  func waitForExpiry() async {
    guard case .ready(let invite) = phase else { return }
    let seconds = invite.expiresAt.timeIntervalSince(squad.app.now)
    if seconds > 0 {
      do {
        try await Task.sleep(for: .seconds(seconds))
      } catch {
        return  // cancelled: the sheet closed or the phase changed
      }
    }
    checkExpiry()
  }

  static func formatted(_ code: String) -> String {
    guard code.count == InviteCode.length else { return code }
    return "\(code.prefix(4))-\(code.suffix(4))"
  }

  func expiryText(_ invite: SquadInvite) -> String {
    String(localized: "Works once · until \(Fmt.dayTime(invite.expiresAt, squad.app.calendar))")
  }

  /// The share text holds only the code and my display name (K3; the link waits for `AppBrand.isInviteLinkLive`).
  func shareText(_ invite: SquadInvite) -> String {
    let name = squad.app.account?.displayName ?? ""
    return String(
      localized:
        "Join my \(AppBrand.name) squad? Code \(Self.formatted(invite.code)) (valid 24 h). — \(name)")
  }

  var message: String? {
    switch phase {
    case .expired: String(localized: "This code has expired.")
    case .full: SquadErrorText.message(.squadFull, calendar: squad.app.calendar)
    case .limit: SquadErrorText.message(.inviteLimit, calendar: squad.app.calendar)
    case .offline: String(localized: "You're offline.")
    case .error: String(localized: "Couldn't make an invite. Try again.")
    default: nil
    }
  }
}

// MARK: - K4 Weekly check-in

@Observable
final class SquadCheckInStore {
  enum Phase: Equatable {
    /// K4-Ask.
    case ask
    /// K4-Confirm.
    case confirm(SquadCheckInAnswer)
    case saving(SquadCheckInAnswer)
    /// K4-Done; `offersShare` = the one-time "Let your squad see how your week went?" (D5).
    case done(offersShare: Bool)
    case failed(SquadCheckInAnswer, SquadError)
    /// K4-Done "Yes" failed (the switch, or this week's resend): "Try again" / "Not now". The answer is saved.
    case shareFailed(SquadError)
    /// The sheet closes.
    case finished
  }

  let squad: SquadStore
  var phase: Phase

  init(squad: SquadStore, phase: Phase = .ask) {
    self.squad = squad
    self.phase = phase
  }

  /// K4 opens: the confirm line needs my sharing switches.
  func appear() async {
    if squad.sharing == nil { await squad.loadSharing() }
  }

  func choose(_ answer: SquadCheckInAnswer) { phase = .confirm(answer) }

  func back() { phase = .ask }

  static func answerTitle(_ answer: SquadCheckInAnswer) -> String {
    switch answer {
    case .good: String(localized: "Good")
    case .mixed: String(localized: "Mixed")
    case .rough: String(localized: "Rough")
    case .justCheckingIn: String(localized: "Just checking in")
    }
  }

  /// VoiceOver: "Good week", "Rough week", "Just checking in" (wireframes K4).
  static func answerSpoken(_ answer: SquadCheckInAnswer) -> String {
    switch answer {
    case .good: String(localized: "Good week")
    case .mixed: String(localized: "Mixed week")
    case .rough: String(localized: "Rough week")
    case .justCheckingIn: String(localized: "Just checking in")
    }
  }

  /// "Your squad will see: you checked in this week." or, with the answer shared, "…you checked in, Rough." An
  /// unknown switch reads as off (the save itself reads it first, `SquadStore.checkIn`).
  func confirmLine(_ answer: SquadCheckInAnswer) -> String {
    if squad.sharing?.shareAnswer == true, let mood = answer.mood {
      return String(
        localized: "Your squad will see: you checked in, \(SquadMemberRowText.moodName(mood)).")
    }
    return String(localized: "Your squad will see: you checked in this week.")
  }

  /// The extra K4-Confirm line for a shared Rough answer (copy 2026-12-15, ✅ owner).
  func roughLine(_ answer: SquadCheckInAnswer) -> String? {
    guard squad.sharing?.shareAnswer == true, answer == .rough else { return nil }
    return String(
      localized: "They'll see it on the squad screen and get one notification this evening.")
  }

  /// K4-Confirm "Save" → K4-Done.
  func save() async {
    let answer: SquadCheckInAnswer
    switch phase {
    case .confirm(let chosen), .failed(let chosen, _): answer = chosen
    default: return
    }
    phase = .saving(answer)
    guard await squad.checkIn(answer) else {
      phase = .failed(answer, squad.lastError ?? .server)
      return
    }
    let offers =
      squad.sharing?.shareAnswer == false && answer.mood != nil && !squad.app.squadLocal.shareOfferShown
    if offers { squad.app.updateSquadLocal { $0.shareOfferShown = true } }
    phase = .done(offersShare: offers)
  }

  /// K4-Done "Yes": share from now on, and this week's answer goes once more with its mood (SQ-8). A failure of
  /// either step stays on its own state ("Try again" repeats both; the switch call is idempotent).
  func acceptShare() async {
    guard await squad.setShareAnswer(true), await squad.resendAnswerAfterOptIn() else {
      phase = .shareFailed(squad.lastError ?? .server)
      return
    }
    phase = .finished
  }

  func finish() { phase = .finished }

  var errorText: String? {
    switch phase {
    case .failed(_, let error), .shareFailed(let error):
      SquadErrorText.message(error, calendar: squad.app.calendar)
    default: nil
    }
  }
}

// MARK: - K5 Member sheet

@Observable
final class SquadMemberStore {
  enum Phase: Equatable {
    /// K5-Default (with an optional notice line: CheerSent, CheerLimit, an error).
    case actions
    /// K5-ConfirmRemove (owner only).
    case confirmRemove
    /// K5-ConfirmBlock.
    case confirmBlock
    /// Blocked: the sheet offers "Leave the squad" (SQ-12).
    case blocked
    /// After a block, "Leave the squad": the same confirmation as K6 (ConfirmLeave / ConfirmLeaveOwner).
    case confirmLeave
    /// Removed, or left after a block: the sheet closes.
    case closed
  }

  enum Notice: Equatable {
    case cheerSent
    case cheerLimit
    case failed(SquadError)
    case mailFailed
  }

  let squad: SquadStore
  let member: SquadMemberSummary
  var phase: Phase
  var notice: Notice?

  init(squad: SquadStore, member: SquadMemberSummary, phase: Phase = .actions, notice: Notice? = nil) {
    self.squad = squad
    self.member = member
    self.phase = phase
    self.notice = notice ?? (squad.canCheer(member) ? nil : .cheerLimit)
  }

  var name: String { member.displayName }
  var canCheer: Bool { squad.canCheer(member) && notice != .cheerSent }
  /// "Remove" is shown only to the owner (SQ-11).
  var canRemove: Bool { squad.isOwner && !member.isMe }
  var reportURL: URL? { SquadReport.mailURL(member: member.id, reporter: squad.overview?.me?.id) }

  var noticeText: String? {
    switch notice {
    case .cheerSent: String(localized: "Cheer sent. \(name) gets it this evening.")
    case .cheerLimit: String(localized: "You already cheered \(name) today.")
    case .failed(let error): SquadErrorText.message(error, calendar: squad.app.calendar)
    case .mailFailed: SquadReport.failedText
    case nil: nil
    }
  }

  /// K5 "Cheer" (SQ-9).
  func cheer() async {
    if await squad.cheer(member) {
      notice = .cheerSent
    } else if squad.lastError == .cheerLimit, !squad.canCheer(member) {
      notice = .cheerLimit
    } else {
      notice = .failed(squad.lastError ?? .server)
    }
  }

  func askRemove() { if canRemove { phase = .confirmRemove } }
  func askBlock() { phase = .confirmBlock }
  func cancelConfirm() { phase = .actions }

  func confirmRemove() async {
    guard canRemove else { return }
    if await squad.remove(member) {
      phase = .closed
    } else {
      phase = .actions
      notice = .failed(squad.lastError ?? .server)
    }
  }

  func confirmBlock() async {
    if await squad.block(member) {
      phase = .blocked
    } else {
      phase = .actions
      notice = .failed(squad.lastError ?? .server)
    }
  }

  /// After a block: "Leave the squad" (SQ-12) asks first, as K6 does (an owner hands the squad over).
  func askLeave() { if phase == .blocked { phase = .confirmLeave } }
  func cancelLeave() { if phase == .confirmLeave { phase = .blocked } }

  func leaveAfterBlock() async {
    guard phase == .confirmLeave else { return }
    if await squad.leave() {
      phase = .closed
    } else {
      phase = .blocked
      notice = .failed(squad.lastError ?? .server)
    }
  }

  /// "Report": opens Mail on this phone (nothing goes to the backend).
  func report() async {
    guard let url = reportURL else { return }
    if !(await squad.app.env.links.open(url)) { notice = .mailFailed }
  }

  var removeTitle: String { String(localized: "Remove \(name)?") }
  var removeMessage: String { String(localized: "\(name) can't rejoin this squad for 30 days.") }
  var blockTitle: String { String(localized: "Block \(name)?") }
  var blockMessage: String {
    String(
      localized: """
        You can't join a squad together any more, and cheers between you stop. You both stay in this squad until one \
        of you leaves. \(name) isn't told.
        """)
  }
  var blockedMessage: String { String(localized: "\(name) is blocked.") }
  var leaveTitle: String { squad.leaveTitle }
  var leaveMessage: String { squad.leaveMessage }
}

// MARK: - K6 Squad settings

@Observable
final class SquadSettingsStore {
  enum Phase: Equatable {
    case settings
    /// K6-ConfirmLeave / K6-ConfirmLeaveOwner.
    case confirmLeave
    /// Left: K6 closes onto K1-None.
    case left
  }

  let squad: SquadStore
  var phase: Phase
  var errorText: String?

  init(squad: SquadStore, phase: Phase = .settings) {
    self.squad = squad
    self.phase = phase
  }

  func appear() async {
    if squad.sharing == nil { await squad.loadSharing() }
    errorText = squad.sharing == nil ? squad.lastError.map(text) : nil
  }

  /// nil until read: the switches are disabled then (never a guessed value).
  var shareStreak: Bool? { squad.sharing?.shareStreak }
  var shareAnswer: Bool? { squad.sharing?.shareAnswer }

  func setShareStreak(_ on: Bool) async {
    guard await squad.setShareStreak(on) else {
      errorText = squad.lastError.map(text)
      return
    }
    errorText = nil
  }

  func setShareAnswer(_ on: Bool) async {
    guard await squad.setShareAnswer(on) else {
      errorText = squad.lastError.map(text)
      return
    }
    errorText = nil
  }

  var reportURL: URL? { SquadReport.mailURL(member: nil, reporter: squad.overview?.me?.id) }

  func report() async {
    guard let url = reportURL else { return }
    errorText = await squad.app.env.links.open(url) ? nil : SquadReport.failedText
  }

  func askLeave() { phase = .confirmLeave }
  func cancelLeave() { phase = .settings }

  var leaveTitle: String { squad.leaveTitle }
  var leaveMessage: String { squad.leaveMessage }

  /// SQ-10: silent and immediate.
  func confirmLeave() async {
    if await squad.leave() {
      phase = .left
    } else {
      phase = .settings
      errorText = squad.lastError.map(text)
    }
  }

  private func text(_ error: SquadError) -> String {
    SquadErrorText.message(error, calendar: squad.app.calendar)
  }
}
