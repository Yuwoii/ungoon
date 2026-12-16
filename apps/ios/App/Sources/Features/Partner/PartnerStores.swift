import Foundation
import Observation
import UngoonCore

// Partner screens show only display names, module kinds, levels, states, counts and times (PA-4, PR-1).

/// P1 Partner hub: "My partner" + "I'm partner for".
@Observable
final class PartnerHubStore {
  enum Variant: String {
    case noPartner = "P1-NoPartner"
    case invitePending = "P1-InvitePending"
    case paired = "P1-Paired"
    case mutual = "P1-Mutual"
  }

  enum Sheet: String, Identifiable {
    /// `askKinds` is P10-Ask before P3, `askKindsBack` before a partner-back request (PA-8).
    case signInThenInvite, signInThenCode, askKinds, askKindsBack, invite, enterCode, unpair
    var id: String { rawValue }
  }

  let app: AppModel
  /// While a sheet is up (and until it has finished closing, see `sheetDismissed()`), O7 pre-prompts triggered
  /// inside it wait in `AppModel`.
  var sheet: Sheet? {
    didSet { if sheet != nil { app.holdPrePrompts() } }
  }
  var isLoading = false

  init(app: AppModel) { self.app = app }

  var variant: Variant {
    switch app.myPartner {
    case .none: .noPartner
    case .invitePending: .invitePending
    case .paired(let link): link.isMutual ? .mutual : .paired
    }
  }

  /// P1-NoPartner, supporter variant (ON-8, Wireframes P1 note): no partner of their own, but partner for someone.
  /// The top card reads "You're supporting Jo. Want a partner for yourself? Invite ›".
  var isSupporterVariant: Bool { variant == .noPartner && app.isSupportingSomeone }

  /// "You're supporting Jo." / "You're supporting Jo and Kim."
  var supportingLine: String {
    let names = app.friends.map(\.displayName).formatted(.list(type: .and))
    return String(localized: "You're supporting \(names).")
  }

  /// "I have a code" sits in "I'm partner for" whenever the top card does not already offer it.
  var showsCodeInFriendsSection: Bool { variant != .noPartner || isSupporterVariant }

  /// P1-NotificationsOff: persistent while the user is someone's partner and notifications are denied (ON-7).
  var showsNotificationsWarning: Bool {
    !app.friends.isEmpty && app.notificationPermission == .denied
  }

  var errorText: String? {
    app.partnerSyncError.map { PartnerErrorText.message($0, calendar: app.calendar) }
  }

  var pendingInvite: Invite? {
    if case .invitePending(let invite) = app.myPartner { return invite }
    return nil
  }

  /// P1-InvitePending "Share again".
  var pendingInviteShareText: String? {
    pendingInvite.map { InviteText.share($0, from: app.account?.displayName ?? "") }
  }

  func refresh() async {
    isLoading = true
    await app.refreshPartner()
    await app.refreshNotifications()
    await app.refreshRequests()
    isLoading = false
  }

  // MARK: Squad section (K1, SQ-14: never mixed with the partner sections)

  /// Shown in every P1 state, signed out included.
  var squadEntry: SquadEntry { app.squadEntry }

  /// "Start a squad" → K2, "Join with a code" → P4; both on top of K1, so closing them leaves the squad's screen.
  func startSquad() { app.openSquad(.start) }
  func joinSquad() { app.openSquad(.join) }

  // MARK: Requests (UR-7) and partner-back (PA-7, build 8)

  /// P1's "Requests" row (top of the tab) whenever a request can exist; P9 opens from it.
  var showsRequestsRow: Bool { app.showsRequestsEntry }

  /// "Requests (2)" when something is open, else "Requests".
  var requestsRowTitle: String {
    let count = app.openRequestsCount
    return count > 0 ? String(localized: "Requests (\(count))") : String(localized: "Requests")
  }

  /// P1-AskedBack: the friends I may ask "be my partner too" (I have no partner, we are not mutual).
  var partnerBackFriends: [FriendSummary] {
    app.friends.filter { app.offersPartnerBack(to: $0) }
  }

  func askBackTitle(_ friend: FriendSummary) -> String {
    String(localized: "Ask \(friend.displayName) to be my partner too")
  }

  /// P1-AskedBack: "You asked Alex to be your partner too · 14:02".
  var askedBackLine: String? {
    app.outgoingPartnerBack.map { request in
      String(
        localized:
          "You asked \(request.displayName) to be your partner too · \(Fmt.time(request.createdAt, app.calendar))"
      )
    }
  }

  /// "Waiting for Alex. Ends 19 Dec, 14:02."
  var askedBackDetail: String? {
    app.outgoingPartnerBack.map { request in
      String(
        localized:
          "Waiting for \(request.displayName). Ends \(Fmt.dayTime(request.expiresAt, app.calendar)).")
    }
  }

  /// After the request ended without an answer of yes (no reason is ever given).
  var askedBackEndedText: String? {
    switch app.partnerBackEnded {
    case .declined(let name)?: String(localized: "\(name) said no for now. You can ask again later.")
    case .expired(let name)?: String(localized: "No answer from \(name). You can ask again.")
    case nil: nil
    }
  }

  /// A failed ask or cancel (already mutual, a partner of my own, offline, …).
  private(set) var askBackError: String?
  private(set) var isAskingBack = false

  /// The friend P10-Ask is about (`askKindsBack`).
  private(set) var askBackFriend: FriendSummary?

  /// "Ask Jo to be my partner too": P10-Ask first (PA-8); either answer then sends the request.
  func askBackTapped(_ friend: FriendSummary) {
    guard !isAskingBack else { return }
    askBackFriend = friend
    sheet = .askKindsBack
  }

  /// P10-Ask was answered and the answer is stored: on to P3, or the partner-back request goes out.
  func kindsAnswered() async {
    switch sheet {
    case .askKinds:
      sheet = .invite
    case .askKindsBack:
      sheet = nil
      if let friend = askBackFriend { await askBack(friend) }
    default:
      return
    }
  }

  func askBack(_ friend: FriendSummary) async {
    guard !isAskingBack else { return }
    isAskingBack = true
    defer { isAskingBack = false }
    do {
      try await app.askPartnerBack(friend)
      askBackError = nil
    } catch {
      askBackError = PartnerErrorText.message(error, calendar: app.calendar)
      if error == .alreadyMutual || error == .ownPartnerExists { await app.refreshPartner() }
    }
  }

  func cancelAskBack() async {
    guard !isAskingBack else { return }
    isAskingBack = true
    defer { isAskingBack = false }
    do {
      try await app.cancelPartnerBack()
      askBackError = nil
    } catch {
      askBackError = PartnerErrorText.message(error, calendar: app.calendar)
    }
  }

  /// Every tap asks P10-Ask again (PA-8 rule 5); swiping it away makes no invite.
  func invite() { sheet = app.isSignedIn ? .askKinds : .signInThenInvite }
  func enterCode() { sheet = app.isSignedIn ? .enterCode : .signInThenCode }
  func unpair() { sheet = .unpair }

  /// P1-Paired, under the name: what my partner sees (PA-8 rule 11).
  var partnerSeesLine: String {
    app.showsKindsToPartner
      ? String(localized: "Sees: levels, streaks, states")
      : String(localized: "Sees: only an overall state")
  }

  func cancelInvite() async {
    try? await app.env.partner.cancelInvite()
    await refresh()
  }

  /// The P1 sheet has finished closing. Also runs when P2 is swapped for P3 / P4, where `sheet` is already the
  /// next one: then nothing happens. Otherwise an O7 pre-prompt queued by P3 or P4 is offered now (ON-7), and
  /// one whose trigger fires later (a slow `createInvite()` / `acceptInvite()`) is offered directly.
  func sheetDismissed() {
    guard sheet == nil else { return }
    app.presentQueuedPrePrompt()
  }

  /// After P2 finishes, continue where the user wanted to go.
  func signInFinished() {
    switch sheet {
    case .signInThenInvite: sheet = .askKinds
    case .signInThenCode: sheet = .enterCode
    default: sheet = nil
    }
  }
}

/// P2 Sign in at pairing (ON-5): Apple or email magic link, then a display name (1–30 characters).
@Observable
final class SignInStore {
  enum Phase: Equatable {
    case choose
    case working
    case emailSent(String)
    case linkExpired
    case displayName
    case error
    case done
  }

  let app: AppModel
  var phase: Phase
  var email = ""
  var displayName = ""
  var resendAt: Date?

  init(app: AppModel, phase: Phase = .choose) {
    self.app = app
    self.phase = phase
  }

  var variantID: String {
    switch phase {
    case .choose, .working: "P2-Choose"
    case .emailSent: "P2-EmailSent"
    case .linkExpired: "P2-LinkExpired"
    case .displayName: "P2-DisplayName"
    case .error: "P2-Error"
    case .done: "done"
    }
  }

  var isEmailValid: Bool {
    let parts = email.trimmingCharacters(in: .whitespaces).split(separator: "@")
    return parts.count == 2 && parts[1].contains(".") && !parts[0].isEmpty
  }

  /// The address for display (P2-EmailSent): a word joiner (U+2060) between all characters, so the text system adds
  /// no hyphen ("you@example.-com" at AX5), and a zero-width space (U+200B) after "@" and each ".", the only places a
  /// line may break. As `WebBlockingStore.unhyphenated`. Display only: never sent, never the VoiceOver label.
  static func unhyphenatedEmail(_ address: String) -> String {
    var result = ""
    var previous: Character?
    for character in address {
      if let previous {
        result.append(previous == "@" || previous == "." ? "\u{200B}" : "\u{2060}")
      }
      result.append(character)
      previous = character
    }
    return result
  }

  var trimmedName: String { displayName.trimmingCharacters(in: .whitespacesAndNewlines) }
  var isNameValid: Bool { Account.displayNameLength.contains(trimmedName.count) }

  /// P2: the live build hides "or", the email field and "Email me a link" (Sign in with Apple only).
  var supportsEmailSignIn: Bool { app.env.partner.supportsEmailSignIn }

  func continueWithApple() async {
    phase = .working
    do {
      let account = try await app.env.partner.signInWithApple()
      await app.claimThisDevice()
      await app.accountCreated(account)
      // A first sign-in has no name yet: Apple's given name (if Apple sent one) prefills P2-DisplayName.
      displayName =
        account.displayName.isEmpty
        ? (app.env.partner.signInNameSuggestion ?? "") : account.displayName
      phase = account.displayName.isEmpty ? .displayName : .done
    } catch {
      // Closing the Apple sheet is not an error: back to the choice, no banner.
      phase = error == .cancelled ? .choose : .error
    }
  }

  func sendLink() async {
    guard isEmailValid else { return }
    phase = .working
    do {
      try await app.env.partner.sendMagicLink(to: email.trimmingCharacters(in: .whitespaces))
      resendAt = app.now.addingTimeInterval(60)
      phase = .emailSent(email)
    } catch {
      phase = error == .linkExpired ? .linkExpired : .error
    }
  }

  /// P2-EmailSent: seconds until "Send again" is enabled.
  func resendWait(at date: Date) -> Int {
    max(0, Int((resendAt ?? .distantPast).timeIntervalSince(date).rounded(.up)))
  }

  func resendTitle(at date: Date) -> String {
    let wait = resendWait(at: date)
    return wait > 0
      ? String(localized: "Send again (in \(wait) s)") : String(localized: "Send again")
  }

  /// Phase 0 only: there is no mail or universal link yet, so the tester "opens" the link.
  func simulateLinkOpened() { phase = .displayName }

  /// Under the name field: the server refused the name.
  private(set) var nameError: String?

  func saveName() async {
    guard isNameValid else { return }
    nameError = nil
    phase = .working
    do {
      let account = try await app.env.partner.setDisplayName(trimmedName)
      await app.accountCreated(account)
      phase = .done
    } catch {
      // App Review 1.2: the name stays editable, with the reason.
      if error == .nameNotAllowed {
        nameError = PartnerErrorText.message(error, calendar: app.calendar)
        phase = .displayName
      } else {
        phase = .error
      }
    }
  }
}

/// P3 Invite (PA-1): 8-character code + link, single use, 24 h.
@Observable
final class InviteStore {
  enum Phase: Equatable {
    case creating
    case ready(Invite)
    case expired
    case offline
    case error
  }

  let app: AppModel
  var phase: Phase
  var didCopy = false
  /// Previews pass false to stay on P3-Creating.
  let createsOnAppear: Bool

  init(app: AppModel, phase: Phase = .creating, createsOnAppear: Bool = true) {
    self.app = app
    self.phase = phase
    self.createsOnAppear = createsOnAppear
  }

  var variantID: String {
    switch phase {
    case .creating: "P3-Creating"
    case .ready: "P3-Ready"
    case .expired: "P3-Expired"
    case .offline: "P3-Offline"
    case .error: "P3-Error"
    }
  }

  /// P3-Offline only without a connection; P3-Error for every other failure (build 8: build 7 said "offline" for all).
  var errorTitle: String? {
    switch phase {
    case .offline: String(localized: "You're offline. Invites need a connection.")
    case .error: String(localized: "Couldn't make an invite. Try again in a moment.")
    default: nil
    }
  }

  func create() async {
    phase = .creating
    do {
      let invite = try await app.env.partner.createInvite()
      phase = invite.expiresAt <= app.now ? .expired : .ready(invite)
      app.setMyPartner(.invitePending(invite))
      // P3 is a sheet: O7-Pairing follows when it closes (PartnerHubStore.sheetDismissed), or right away
      // when it has closed already.
      app.queuePrePrompt(.pairing)
    } catch {
      phase = error == .offline ? .offline : .error
    }
  }

  func shareText(_ invite: Invite) -> String {
    InviteText.share(invite, from: app.account?.displayName ?? "")
  }

  func expiryText(_ invite: Invite) -> String {
    String(localized: "Works once · until \(Fmt.dayTime(invite.expiresAt, app.calendar))")
  }
}

/// P1 / P3: prefilled share text, never a module, app, site or reason (PA-1). The link is in it only once invite
/// links are live (`AppBrand.isInviteLinkLive`); until then the message carries the code alone.
enum InviteText {
  static func share(
    _ invite: Invite, from name: String, withLink: Bool = AppBrand.isInviteLinkLive
  ) -> String {
    guard withLink else {
      return String(
        localized:
          "Be my \(AppBrand.name) partner? Code \(invite.formattedCode) (valid 24 h). — \(name)"
      )
    }
    return String(
      localized:
        """
        Be my \(AppBrand.name) partner? Code \(invite.formattedCode) or tap the link (valid 24 \
        h). \(invite.link.absoluteString) — \(name)
        """
    )
  }
}

/// P4 Accept invite (PA-2, PA-3, PA-6).
@Observable
final class AcceptInviteStore {
  enum Phase: Equatable {
    case entry
    case checking
    case confirm(inviter: String)
    case accepting(inviter: String)
    case failed(PartnerError)
    case done
  }

  let app: AppModel
  var phase: Phase
  var code = ""
  /// The O7 pre-prompt queued after accepting: `.partner` from P1, `.supporter` on the supporter path (FL-09b).
  let prePrompt: PrePromptTrigger
  /// FL-09b: P4-Entry → P2 → P4-Confirm. When set and the user is signed out, "Continue" hands over to sign-in
  /// instead of looking the code up (the P1 path signs in before P4 opens, so it leaves this nil).
  @ObservationIgnored var onSignInNeeded: (() -> Void)?
  /// FL-09b: P4-Entry offers "I don't have a code yet" only when this is set.
  @ObservationIgnored var onNoCode: (() -> Void)?
  /// FL-09b: runs once a pairing was accepted, before the sheet closes.
  @ObservationIgnored var onAccepted: ((FriendSummary) -> Void)?

  init(
    app: AppModel, phase: Phase = .entry, code: String = "", prePrompt: PrePromptTrigger = .partner
  ) {
    self.app = app
    self.phase = phase
    self.code = code
    self.prePrompt = prePrompt
  }

  /// P4-Entry shows "I don't have a code yet ›" (supporter path only).
  var offersNoCode: Bool { onNoCode != nil }

  var variantID: String {
    switch phase {
    case .entry, .checking: "P4-Entry"
    case .confirm, .accepting, .done: "P4-Confirm"
    case .failed(let error):
      switch error {
      case .rateLimited: "P4-RateLimited"
      case .ownInvite: "P4-Self"
      case .alreadyPaired: "P4-AlreadyPaired"
      case .partnerCap: "P4-PartnerCap"
      default: "P4-Error"
      }
    }
  }

  var canContinue: Bool { InviteCode.isComplete(code) }

  /// Trimmed, upper-case, no ambiguous characters, shown as `K7P2-XQ9M`. A whole pasted invite message (typed into
  /// the field with the keyboard's own paste) still yields its code (`InviteCode.extract`).
  func normaliseInput(_ value: String) {
    let display = InviteCode.display(InviteCode.extract(value))
    if display != code { code = display }
  }

  /// The system Paste button (P4-Entry). The pasteboard is only read when the user taps it, never on appear
  /// (ON-8). The first non-empty item wins; a failed check's message goes away with the new code.
  func paste(_ items: [String]) {
    guard
      let text = items.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
    else { return }
    code = InviteCode.display(InviteCode.extract(text))
    if case .failed = phase { phase = .entry }
  }

  /// P4-Entry "Continue": on the supporter path a signed-out user signs in first (FL-09b step 2); otherwise the
  /// code is looked up.
  func continueTapped() async {
    guard canContinue else { return }
    if !app.isSignedIn, let onSignInNeeded {
      onSignInNeeded()
      return
    }
    await lookUp()
  }

  /// "I don't have a code yet" (FL-09b).
  func noCodeTapped() { onNoCode?() }

  func lookUp() async {
    guard canContinue else { return }
    phase = .checking
    do {
      let inviter = try await app.env.partner.lookUpInvite(code: code)
      phase = .confirm(inviter: inviter)
    } catch {
      phase = .failed(error)
    }
  }

  var isAccepting: Bool {
    if case .accepting = phase { return true }
    return false
  }

  func accept() async {
    guard case .confirm(let inviter) = phase else { return }
    phase = .accepting(inviter: inviter)
    do {
      let friend = try await app.env.partner.acceptInvite(code: code)
      app.addFriend(friend)
      // PA-3 / PA-4 (build 8): accepting the code of the person who supports me makes it mutual, so I have a
      // partner now too: re-read it, which publishes my module states at once.
      if friend.isMutual { await app.refreshPartner() }
      // P4 is a sheet: O7-Partner follows when it closes (PartnerHubStore.sheetDismissed /
      // HomeStore.supporterFlowDismissed), or right away when it has closed already.
      app.queuePrePrompt(prePrompt)
      onAccepted?(friend)
      phase = .done
    } catch {
      phase = .failed(error)
    }
  }

  func decline() {
    phase = .entry
    code = ""
  }

  var errorText: String {
    guard case .failed(let error) = phase else { return "" }
    return PartnerErrorText.message(error, calendar: app.calendar)
  }
}

/// P5 Friend overview (PA-4, ST-4, UR-6, TA-3, SO-4).
@Observable
final class FriendOverviewStore {
  enum Phase: Equatable {
    case loading
    case loaded(FriendOverview)
    case offline
    case error
  }

  enum Variant: String {
    case loaded = "P5-Loaded"
    case stale = "P5-Stale"
    case overallOnly = "P5-OverallOnly"
    case empty = "P5-Empty"
  }

  let app: AppModel
  let friend: FriendSummary
  var phase: Phase
  var openRequest: PartnerRequest?

  init(app: AppModel, friend: FriendSummary, phase: Phase = .loading) {
    self.app = app
    self.friend = friend
    self.phase = phase
  }

  var overview: FriendOverview? {
    if case .loaded(let value) = phase { return value }
    return nil
  }

  var variant: Variant? {
    guard let overview else { return nil }
    if case .overallOnly = overview.sharing { return .overallOnly }
    if isStale(overview) { return .stale }
    if case .perModule(let rows) = overview.sharing, rows.allSatisfy({ !$0.isEnabled }) {
      return .empty
    }
    return .loaded
  }

  /// TA-3: silent for longer than the friend's threshold.
  func isStale(_ overview: FriendOverview) -> Bool {
    guard let last = overview.lastCheckIn else { return false }
    return app.now.timeIntervalSince(last) > TimeInterval(overview.thresholdHours) * 3600
  }

  var silentHours: Int {
    guard let last = overview?.lastCheckIn else { return 0 }
    return Int(app.now.timeIntervalSince(last) / 3600)
  }

  func load() async {
    do {
      let overview = try await app.env.partner.overview(friend: friend.id)
      phase = .loaded(overview)
    } catch {
      phase = error == .offline ? .offline : .error
    }
  }

  func lastCheckInText(_ overview: FriendOverview) -> String {
    guard let last = overview.lastCheckIn else { return String(localized: "No check-in yet") }
    return String(localized: "Last check-in \(Fmt.relative(last, now: app.now))")
  }

  var messageText: String { String(localized: "Hey, how are you doing?") }

  // MARK: Partner-back (PA-7, build 8)

  /// P5 "Ask {name} to be my partner too": not mutual, no partner of my own, nothing of mine open.
  var offersPartnerBack: Bool { app.offersPartnerBack(to: friend) }

  var askBackTitle: String { String(localized: "Ask \(friend.displayName) to be my partner too") }

  /// P1-AskedBack's line, also on P5 while my request to this friend is open.
  var askedBackDetail: String? {
    guard let request = app.outgoingPartnerBack, request.displayName == friend.displayName else {
      return nil
    }
    return String(
      localized:
        "Waiting for \(request.displayName). Ends \(Fmt.dayTime(request.expiresAt, app.calendar)).")
  }

  private(set) var askBackError: String?
  /// P10-Ask before the request goes out (PA-8).
  var isAskingKinds = false

  func askBackTapped() { isAskingKinds = true }

  func askBack() async {
    do {
      try await app.askPartnerBack(friend)
      askBackError = nil
    } catch {
      askBackError = PartnerErrorText.message(error, calendar: app.calendar)
    }
  }

  // MARK: Stop being the partner (PA-5 from this side; App Review 1.2)

  var isConfirmingStop = false
  private(set) var isStopping = false
  private(set) var stopError: String?
  /// The pairing ended: P5 closes.
  private(set) var didStop = false

  var stopTitle: String { String(localized: "Stop being \(friend.displayName)'s partner") }
  var stopMessage: String {
    String(
      localized: "\(friend.displayName) will be told. You won't get their requests or alerts any more.")
  }

  func stopTapped() { isConfirmingStop = true }

  func stop() async {
    guard !isStopping else { return }
    isStopping = true
    defer { isStopping = false }
    do {
      try await app.stopSupporting(friend)
      stopError = nil
      didStop = true
    } catch {
      stopError = PartnerErrorText.message(error, calendar: app.calendar)
    }
  }

  var reportURL: URL? {
    SquadReport.mailURL(
      member: friend.id, reporter: nil, subject: String(localized: "Partner report"))
  }

  /// Opens Mail on this phone (nothing goes to the backend).
  func report() async {
    guard let url = reportURL else { return }
    stopError = await app.env.links.open(url) ? nil : SquadReport.failedText
  }
}

/// P6 Request decision (UR-2, UR-4, LV-11): the partner approves or denies.
@Observable
final class RequestDecisionStore {
  enum Phase: Equatable {
    case open
    case sending
    case answered(String)
    case expired
    case error(String)
  }

  let app: AppModel
  let request: PartnerRequest
  var phase: Phase

  init(app: AppModel, request: PartnerRequest, phase: Phase? = nil) {
    self.app = app
    self.request = request
    self.phase = phase ?? (request.expiresAt <= app.now ? .expired : .open)
  }

  var variantID: String {
    switch phase {
    case .open, .sending, .error: isWeakening ? "P6-Weakening" : "P6-Unlock"
    case .answered: "P6-Answered"
    case .expired: "P6-Expired"
    }
  }

  var moduleName: String { ModuleText.partnerFacingName(request.slot) }

  var isWeakening: Bool {
    if case .weakening = request.kind { return true }
    return false
  }

  var requestedMinutes: Int? {
    if case .unlock(let minutes, _) = request.kind { return minutes }
    return nil
  }

  var reasonText: String? {
    guard case .unlock(_, let reason?) = request.kind else { return nil }
    return PresetReasonText.name(reason)
  }

  /// PA-8: the friend does not share module kinds, so the request is one sentence about "a module". nil otherwise.
  var undisclosedSentence: String? {
    guard request.slot == nil else { return nil }
    let name = request.requesterName
    guard let minutes = requestedMinutes else {
      return String(localized: "\(name) asks to make a module less strict.")
    }
    guard let reasonText else {
      return String(localized: "\(name) asks to unlock a module for \(String(minutes)) min")
    }
    return String(
      localized: "\(name) asks to unlock a module for \(String(minutes)) min · \(reasonText)")
  }

  var undisclosedNote: String {
    String(
      localized:
        "\(request.requesterName) doesn't share which module. Message them if you're unsure.")
  }

  /// P6-Weakening without a target level (every kind but `lower_level`).
  func weakeningSentence(change: WeakeningReason?) -> String {
    let name = request.requesterName
    guard let change else {
      return String(localized: "\(name) wants to make \(moduleName) less strict.")
    }
    return String(
      localized:
        "\(name) wants to make \(moduleName) less strict: \(Self.requestChangeName(change)).")
  }

  /// P6 without a target level: "{name} wants to make {module} less strict: {kind}." Never the target.
  static func requestChangeName(_ change: WeakeningReason) -> String {
    switch change {
    case .lowerLevel: String(localized: "lower the level")
    case .disableModule: String(localized: "switch the module off")
    case .deleteModule: String(localized: "delete the module")
    case .removeTargets: String(localized: "remove blocked items")
    case .raiseAllowance: String(localized: "raise the daily allowance")
    case .raiseOpenCap: String(localized: "allow more opens per day")
    case .narrowSchedule: String(localized: "shorten the blocking schedule")
    case .shortenPause: String(localized: "shorten the pause before opening")
    case .shortenCooldown: String(localized: "shorten the cooldown")
    case .webFilterOff: String(localized: "switch the web filter off")
    // privacy-ok: the change kind only, never the site
    case .removeCustomDomain: String(localized: "remove a blocked website")  // privacy-ok: kind
    }
  }

  var sentText: String {
    String(
      localized:
        "Sent \(Fmt.time(request.sentAt, app.calendar)) · expires \(Fmt.time(request.expiresAt, app.calendar))"
    )
  }

  func approve(minutes: Int? = nil) async {
    await send(.approve(minutes: minutes))
  }

  func deny() async { await send(.deny) }

  private func send(_ answer: RequestAnswer) async {
    guard request.expiresAt > app.now else {
      phase = .expired
      return
    }
    phase = .sending
    do {
      try await app.env.partner.answer(request: request.id, with: answer)
      let time = Fmt.time(app.now, app.calendar)
      switch answer {
      case .approve(let minutes):
        let value = String(minutes ?? requestedMinutes ?? RuleConstants.unlockDefaultMinutes)
        phase = .answered(
          requestedMinutes == nil
            ? String(localized: "You approved at \(time).")
            : String(localized: "You approved \(value) min at \(time)."))
      case .deny:
        phase = .answered(String(localized: "You said no at \(time)."))
      }
    } catch {
      if error == .requestClosed {
        phase = .answered(String(localized: "Already answered on your other device."))
      } else {
        phase = .error(String(localized: "Couldn't send your answer. Try again."))
      }
    }
  }
}

enum PresetReasonText {
  static func name(_ reason: UnlockPresetReason) -> String {
    switch reason {
    case .work: String(localized: "Work")
    case .talkingToSomeone: String(localized: "Talking to someone")
    case .other: String(localized: "Other")
    }
  }
}

/// P7 Alerts feed (TA-1, TA-3, TA-4, TA-6, TA-7, SO-4, PA-5).
@Observable
final class AlertsStore {
  let app: AppModel
  let friend: FriendSummary
  var alerts: [PartnerAlert]
  var isLoading = false
  var errorText: String?

  init(app: AppModel, friend: FriendSummary, alerts: [PartnerAlert] = []) {
    self.app = app
    self.friend = friend
    self.alerts = alerts
  }

  func load() async {
    isLoading = true
    defer { isLoading = false }
    do {
      alerts = try await app.env.partner.alerts(friend: friend.id).sorted { $0.at > $1.at }
      errorText = nil
    } catch {
      errorText = PartnerErrorText.message(error, calendar: app.calendar)
    }
  }

  /// The event sentence: display name, event, module kind, level change, time only (TA-6).
  func sentence(_ alert: PartnerAlert) -> String {
    let name = alert.friendName
    switch alert.kind {
    case .revoked:
      return String(localized: "\(name)'s protection was switched off.")
    case .silent(let hours):
      return String(
        localized:
          "\(name)'s phone hasn't checked in for \(String(hours)) h. The app may have been removed."
      )
    case .backOnline:
      return String(localized: "\(name) is back online.")
    case .restored:
      return String(localized: "\(name)'s protection is back on.")
    case .weakened(let slot, let from, let to):
      return String(
        localized:
          """
          \(name) made \(ModuleText.partnerFacingName(slot)) less strict: \
          \(ModuleText.levelName(from)) → \(ModuleText.levelName(to)).
          """
      )
    case .weakenedChange(let slot, let change):
      let module = ModuleText.partnerFacingName(slot)
      guard let change else { return String(localized: "\(name) made \(module) less strict.") }
      return String(localized: "\(name) made \(module) less strict: \(Self.changeName(change)).")
    case .weakenedUndisclosed:
      return String(localized: "\(name) made a module less strict.")
    case .weakeningStartedUndisclosed(let appliesAt):
      let applies = Fmt.dayTime(appliesAt, app.calendar)
      return String(localized: "\(name) started a 24 h change to a module. Applies \(applies).")
    case .weakeningStartedChange(let slot, let change, let appliesAt):
      let module = ModuleText.partnerFacingName(slot)
      let applies = Fmt.dayTime(appliesAt, app.calendar)
      guard let change else {
        return String(localized: "\(name) started a 24 h change to \(module). Applies \(applies).")
      }
      return String(
        localized:
          "\(name) started a 24 h change to \(module): \(Self.changeName(change)). Applies \(applies)."
      )
    case .weakeningStarted(let slot, let from, let to, let appliesAt):
      return String(
        localized:
          """
          \(name) started a 24 h change: \(ModuleText.partnerFacingName(slot)) \
          \(ModuleText.levelName(from)) → \(ModuleText.levelName(to)). Applies \
          \(Fmt.dayTime(appliesAt, app.calendar)).
          """
      )
    case .webBlockerOff:
      // Plan 09 §7.2: the main switch only, and plainly a Safari-only layer with gaps. No site, no category.
      return String(
        localized:
          """
          \(name)'s Safari website list was switched off. It covers Safari only; switching it off for one site, \
          for private tabs or for one profile is not seen.
          """
      )
    case .sos:
      // Exactly the words X1's disclosure promises (SO-4, P7-SOS): "{name} is having a hard moment." Nothing else.
      return String(localized: "\(name) is having a hard moment.")
    case .unpaired:
      return String(
        localized: "\(name) unpaired from you. You no longer see their modules or alerts.")
    }
  }

  /// The KIND of a weakening for P7 (`weaken_change`, LV-10): never its target (no app, site or list).
  static func changeName(_ change: WeakeningReason) -> String {
    switch change {
    case .lowerLevel: String(localized: "lowered the level")
    case .disableModule: String(localized: "switched the module off")
    case .deleteModule: String(localized: "deleted the module")
    case .removeTargets: String(localized: "removed blocked items")
    case .raiseAllowance: String(localized: "raised the daily allowance")
    case .raiseOpenCap: String(localized: "allowed more opens per day")
    case .narrowSchedule: String(localized: "shortened the blocking schedule")
    case .shortenPause: String(localized: "shortened the pause before opening")
    case .shortenCooldown: String(localized: "shortened the cooldown")
    case .webFilterOff: String(localized: "switched the web filter off")
    // privacy-ok: the change kind only, never the site
    case .removeCustomDomain: String(localized: "removed a blocked website")  // privacy-ok: kind
    }
  }

  func symbol(_ alert: PartnerAlert) -> String {
    switch alert.kind {
    case .revoked, .silent, .unpaired, .webBlockerOff: "exclamationmark.triangle.fill"
    case .backOnline, .restored: "checkmark.circle.fill"
    case .weakened, .weakenedChange, .weakenedUndisclosed: "arrow.down.circle.fill"
    case .weakeningStarted, .weakeningStartedChange, .weakeningStartedUndisclosed: "clock"
    case .sos: "heart.fill"
    }
  }

  /// "Message them" is offered on alert-type items. Not for `unpaired`: the pairing has ended (PA-5).
  func offersMessage(_ alert: PartnerAlert) -> Bool {
    switch alert.kind {
    case .backOnline, .restored, .unpaired: false
    default: true
    }
  }

  /// P7-SOS: a hard moment is the one item whose "Message" is the full-width primary button (`[[ Message Alex ]]` in
  /// 06 Wireframes); every other item offers it as a secondary button.
  func messageIsPrimary(_ alert: PartnerAlert) -> Bool { alert.kind == .sos }

  var messageText: String { String(localized: "Hey, saw the alert. All ok?") }
}

/// P8 Unpair (PA-5, LV-12). Owner decision 2026-12-04: unpairing is always allowed and immediate; the screen
/// is a plain confirm that says the partner will be told and, if it applies, which Lockdown modules stay locked.
@Observable
final class UnpairStore {
  enum Phase: Equatable {
    case confirm
    case working
    case done
    case error
  }

  let app: AppModel
  var phase: Phase
  let partnerName: String
  /// The modules whose pending 24 h change this unpair cancelled (kept for P8-Done, where they are gone).
  private var cancelledSlots: [ModuleSlot]?

  init(app: AppModel, phase: Phase = .confirm) {
    self.app = app
    self.phase = phase
    partnerName = app.partnerName ?? String(localized: "your partner")
  }

  var variantID: String {
    switch phase {
    case .confirm, .working, .error: lockdownNotice == nil ? "P8-Immediate" : "P8-Lockdown"
    case .done: "P8-Done"
    }
  }

  /// LV-12: the Lockdown modules without a lock period, named before and after unpairing. They keep blocking;
  /// nothing about them is weakened by unpairing.
  var lockdownNotice: String? {
    let names = app.lockdownSlotsLeftByUnpair.compactMap { app.modules[$0] }.map(
      ModuleText.name)
    guard let first = names.first else { return nil }
    if names.count == 1 { return String(localized: "\(first) stays at Lockdown.") }
    return String(localized: "\(names.formatted(.list(type: .and))) stay at Lockdown.")
  }

  /// P8-Lockdown's explanation under the Lockdown notice (06 Wireframes, drawn text; shown in full since build 8).
  var lockdownExplanation: String? {
    guard lockdownNotice != nil else { return nil }
    return String(
      localized:
        """
        Without a partner nobody can approve an unlock, and the next change needs a lock period or a \
        lower level.
        """
    )
  }

  /// LV-11 / LV-12: a pending 24 h change that keeps a module at Lockdown without a lock period cannot apply
  /// without a partner. Unpairing cancels it; the screen says so before and after. Information, not a gate.
  var pendingNotice: String? {
    let names = (cancelledSlots ?? app.pendingSlotsCancelledByUnpair).map { slot in
      app.modules[slot].map(ModuleText.name) ?? ModuleText.partnerFacingName(slot)
    }
    guard let first = names.first else { return nil }
    if names.count == 1 {
      return String(localized: "Unpairing cancels the pending change to \(first).")
    }
    return String(
      localized: "Unpairing cancels the pending changes to \(names.formatted(.list(type: .and))).")
  }

  func unpair() async {
    phase = .working
    let cancelled = app.pendingSlotsCancelledByUnpair
    do {
      try await app.unpair()
      cancelledSlots = cancelled
      phase = .done
    } catch {
      phase = .error
    }
  }
}
