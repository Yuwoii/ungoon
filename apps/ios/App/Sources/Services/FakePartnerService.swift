import Foundation
import UngoonCore

/// What the fake backend remembers across launches of the Simulator build: who is signed in, the pairing state
/// and the "I'm partner for" list. A real session survives a relaunch as well (Keychain + server).
nonisolated struct FakePartnerSession: Codable, Sendable, Equatable {
  var account: Account?
  var partnerState: MyPartnerState = .none
  var friendList: [FriendSummary] = []
  /// The user's own "Ask partner" requests (the server keeps them across launches). Nil in older files.
  var outgoing: [UUID: OutgoingRequestStatus]?
  /// PA-5: the `partner_notices` rows addressed to this user. Nil in older files.
  var notices: [FakePartnerNoticeRow]?
}

/// One `partner_notices` row as the fake backend keeps it (the server's `dismissed_at` and `created_at`).
nonisolated struct FakePartnerNoticeRow: Codable, Sendable, Equatable {
  var notice: PartnerNotice
  var dismissedAt: Date?
}

/// In-memory backend for the Simulator, previews and tests (Phase 0: no network, no Supabase project).
/// Scriptable: offline, a one-shot error, canned friends/overviews/alerts, the answer to a weakening request.
/// It records every outbound payload so tests can assert the privacy allowlist (PR-1).
final class FakePartnerService: PartnerService {
  // Scripted state
  var account: Account? { didSet { saveSession() } }
  var partnerState: MyPartnerState = .none { didSet { saveSession() } }
  var friendList: [FriendSummary] = [] { didSet { saveSession() } }
  var overviews: [UUID: FriendOverview] = [:]
  var alertFeed: [UUID: [PartnerAlert]] = [:]
  var isOffline = false
  /// The next call fails with this error, once.
  var nextError: PartnerError?
  /// Invite codes other people made (normalised, no dash) → inviter's display name.
  var knownInvites: [String: String] = ["K7P2XQ9M": "Alex"]
  /// What `weakeningRequestStatus` reports for new requests.
  var weakeningAnswer: OutgoingRequestStatus = .pending
  /// S8 / S9: the fake backend's unlock requests and their scripted answer (`FakePartnerService+Unlock.swift`).
  let unlocks = FakeUnlockRequests()
  var clock: () -> Date = { Date() }

  // Recorded outbound traffic
  private(set) var sentHeartbeats: [HeartbeatPayload] = []
  private(set) var sentUnlockRequests: [UnlockRequestPayload] = []
  private(set) var sentTamperEvents: [TamperEventPayload] = []
  private(set) var sentWeakeningRequests: [WeakeningRequestRecord] = []
  private(set) var sosPings: [Date] = []
  private(set) var answers: [UUID: RequestAnswer] = [:]
  /// PA-5: the tamper-style "unpaired" alerts the former partner's phone got (their P7), newest last.
  private(set) var alertsToFormerPartner: [PartnerAlert] = []
  /// PR-5: the server-side discreet flag (nil = never written; the server then treats the owner as discreet).
  private(set) var discreetNotifications: Bool?
  /// PA-8: the server's `profiles.partner_view` (default and reset value: `overall`).
  private(set) var partnerView: PartnerView = .overall
  /// Every stored `setPartnerView`, in order.
  private(set) var partnerViewWrites: [PartnerView] = []
  /// PA-8: every accepted call that carried module kinds, with the view the server had at that moment.
  private(set) var kindsSent: [KindsSentRecord] = []
  /// Tests: while set, `setPartnerView` fails with it (the other calls still work).
  var partnerViewError: PartnerError?
  /// Tests: the next `setPartnerView` waits for `releasePartnerView(failingWith:)`, like a slow connection.
  var holdsNextPartnerView = false
  private var heldPartnerView: CheckedContinuation<PartnerError?, Never>?
  /// PA-8: kinds of this pairing's requests and alerts on the server (tests add those of an older build).
  var earlierKinds: Set<ModuleKind> = []
  /// §8.3: the `device_tokens` rows of the signed-in account, by install ID (the server's upsert key is
  /// `user_id, device_id`; the fake keeps one account).
  private(set) var deviceTokens: [UUID: DeviceTokenRegistration] = [:]
  /// Every token call, in order (`register` / `delete`), for tests.
  private(set) var pushTokenCalls: [String] = []
  /// Every `claimDevice` install ID, in order.
  private(set) var claimedDevices: [UUID] = []
  private var outgoing: [UUID: OutgoingRequestStatus] = [:] { didSet { saveSession() } }
  /// PA-5: `partner_notices` rows for this user. Only the "other person unpaired" paths below add one.
  var noticeRows: [FakePartnerNoticeRow] = [] { didSet { saveSession() } }
  /// PA-4 (build 8): every `publishModuleStates` list, oldest first (the server's set is the last one).
  private(set) var publishedModuleStates: [[ModuleStatePayload]] = []
  /// R2-2 (ST-3): every `publishStreakCounts` snapshot, oldest first (the server's set is the last one).
  private(set) var publishedStreakCounts: [StreakCountSnapshot] = []
  /// PA-7 (build 8): the open partner-back requests the fake backend holds (`FakePartnerService+Build8.swift`).
  var partnerBackRows: [PartnerBackRequest] = []
  /// PA-7: every Accept / Decline, in order.
  private(set) var partnerBackAnswers: [(id: UUID, accept: Bool)] = []
  /// P9 "To answer" beyond the overviews' open requests (scripted by tests and previews).
  var extraIncomingRequests: [PartnerRequest] = []

  nonisolated struct KindsSentRecord: Sendable, Hashable {
    var kinds: Set<ModuleKind>
    var view: PartnerView
  }

  nonisolated struct WeakeningRequestRecord: Sendable, Hashable {
    var slot: ModuleSlot
    var from: Level
    var to: Level
    var change: WeakeningReason = .lowerLevel
  }

  /// Backend rule mirrored here only for the fake: one SOS ping per 10 min (X5-Throttled, **Proposed**).
  static let pingGapSeconds: TimeInterval = 10 * 60
  static let maxFriends = 5
  /// Mirrors the retention cron: a notice is deleted 30 days after it was created, dismissed or not.
  static let noticeRetentionSeconds: TimeInterval = 30 * 24 * 3600

  /// Set only by the Simulator app (`AppEnvironment.live()`); previews and tests keep nothing.
  private let sessionFile: FakeStateFile<FakePartnerSession>?

  init(sessionFile: FakeStateFile<FakePartnerSession>? = nil) {
    self.sessionFile = sessionFile
    if let session = sessionFile?.load() {
      account = session.account
      partnerState = session.partnerState
      friendList = session.friendList
      outgoing = session.outgoing ?? [:]
      noticeRows = session.notices ?? []
    }
  }

  private func saveSession() {
    sessionFile?.save(
      FakePartnerSession(
        account: account, partnerState: partnerState, friendList: friendList,
        outgoing: outgoing.isEmpty ? nil : outgoing,
        notices: noticeRows.isEmpty ? nil : noticeRows))
  }

  func gate() throws(PartnerError) {
    if let error = nextError {
      nextError = nil
      throw error
    }
    if isOffline { throw .offline }
  }

  func requireAccount() throws(PartnerError) {
    guard account != nil else { throw .notSignedIn }
  }

  // MARK: Account

  func currentAccount() async -> Account? {
    await waitWhileHeld()
    return account
  }

  // MARK: Held calls (tests: a backend that does not answer yet)

  /// Tests: while true, `currentAccount()` (the first backend call of every refresh) waits until
  /// `releaseHeldCalls()`, like a request that hangs.
  var holdsCalls = false
  private var heldCalls: [CheckedContinuation<Void, Never>] = []
  private var heldWatchers: [CheckedContinuation<Void, Never>] = []

  /// Returns once a call is being held.
  func waitUntilHeld() async {
    guard heldCalls.isEmpty else { return }
    await withCheckedContinuation { heldWatchers.append($0) }
  }

  /// Lets every held call go on and stops holding new ones.
  func releaseHeldCalls() {
    holdsCalls = false
    let calls = heldCalls
    heldCalls = []
    for call in calls { call.resume() }
  }

  private func waitWhileHeld() async {
    guard holdsCalls else { return }
    await withCheckedContinuation { continuation in
      heldCalls.append(continuation)
      let watchers = heldWatchers
      heldWatchers = []
      for watcher in watchers { watcher.resume() }
    }
  }

  func signInWithApple() async throws(PartnerError) -> Account {
    try gate()
    let value = account ?? Account(displayName: "", method: .apple)
    account = value
    return value
  }

  func sendMagicLink(to email: String) async throws(PartnerError) {
    try gate()
  }

  var supportsEmailSignIn: Bool { true }
  /// Tests: what P2-DisplayName is prefilled with after sign-in.
  var signInNameSuggestion: String?

  func setDisplayName(_ name: String) async throws(PartnerError) -> Account {
    try gate()
    var value = account ?? Account(displayName: name, method: .email)
    value.displayName = name
    account = value
    return value
  }

  func setNotificationPrivacy(discreet: Bool) async throws(PartnerError) {
    try gate()
    try requireAccount()
    discreetNotifications = discreet
  }

  func setPartnerView(_ view: PartnerView) async throws(PartnerError) {
    try gate()
    try requireAccount()
    if let partnerViewError { throw partnerViewError }
    var answer: PartnerError?
    if holdsNextPartnerView {
      holdsNextPartnerView = false
      answer = await withCheckedContinuation { heldPartnerView = $0 }
    }
    partnerView = view
    partnerViewWrites.append(view)
    if let answer { throw answer }
  }

  func waitUntilPartnerViewHeld() async {
    while heldPartnerView == nil { await Task.yield() }
  }

  /// The server takes the held write. `failingWith`: its answer does not reach the phone.
  func releasePartnerView(failingWith error: PartnerError? = nil) {
    heldPartnerView?.resume(returning: error)
    heldPartnerView = nil
  }

  func partnerSharing() async throws(PartnerError) -> PartnerSharing {
    try gate()
    try requireAccount()
    guard partnerState.partner != nil else { return PartnerSharing(view: partnerView) }
    return PartnerSharing(
      view: partnerView,
      publishedKinds: Set((publishedModuleStates.last ?? []).map(\.module.kind)),
      earlierKinds: earlierKinds)
  }

  /// `end_partnership` (PA-8): the view is reset, and nothing of the pairing counts for the next one.
  private func endSharing() {
    partnerView = .overall
    earlierKinds = []
    publishedModuleStates = []
  }

  /// `isHistory`: a request or an alert, which stays on the server after its module is deleted.
  func recordKinds(_ kinds: Set<ModuleKind>, isHistory: Bool = false) {
    if isHistory { earlierKinds.formUnion(kinds) }
    kindsSent.append(KindsSentRecord(kinds: kinds, view: partnerView))
  }

  func signOut() async { account = nil }

  func registerPushToken(_ registration: DeviceTokenRegistration) async throws(PartnerError) {
    try gate()
    try requireAccount()
    pushTokenCalls.append("register")
    deviceTokens[registration.deviceID] = registration
  }

  func deletePushToken(deviceID: UUID) async throws(PartnerError) {
    try gate()
    try requireAccount()
    pushTokenCalls.append("delete")
    deviceTokens[deviceID] = nil
  }

  func claimDevice(deviceID: UUID) async throws(PartnerError) {
    try gate()
    try requireAccount()
    pushTokenCalls.append("claim")
    claimedDevices.append(deviceID)
  }

  func exportData() async throws(PartnerError) -> Data {
    try gate()
    try requireAccount()
    let summary: [String: String] = [
      "display_name": account?.displayName ?? "",
      "partners": String(friendList.count + (partnerState.partner == nil ? 0 : 1)),
    ]
    return (try? JSONEncoder().encode(summary)) ?? Data()
  }

  /// What `deleteAccount()` reports about the Apple sign-in (T2-Deleted's manual hint shows for `.notConfirmed`).
  /// A `nextError` of `.cancelled` stands for closing the Apple sheet: nothing is deleted.
  /// With `revokeApple: false` (the fallback after a closed sheet) an Apple account reports `.notConfirmed`.
  var appleRevocation: AppleRevocation = .revoked
  /// The `revokeApple` value of each `deleteAccount` call that got past `gate()`.
  private(set) var deleteRevokeAppleFlags: [Bool] = []

  @discardableResult
  func deleteAccount(revokeApple: Bool) async throws(PartnerError) -> AppleRevocation {
    try gate()
    deleteRevokeAppleFlags.append(revokeApple)
    let revocation: AppleRevocation =
      revokeApple ? appleRevocation : (account?.method == .apple ? .notConfirmed : .notNeeded)
    account = nil
    partnerState = .none
    friendList = []
    discreetNotifications = nil
    // `partner_notices.recipient_id` cascades from the deleted user.
    noticeRows = []
    return revocation
  }

  // MARK: Pairing

  func myPartner() async throws(PartnerError) -> MyPartnerState {
    try gate()
    if case .invitePending(let invite) = partnerState, invite.expiresAt <= clock() {
      partnerState = .none
    }
    return partnerState
  }

  func friends() async throws(PartnerError) -> [FriendSummary] {
    try gate()
    return friendList
  }

  func createInvite() async throws(PartnerError) -> Invite {
    try gate()
    try requireAccount()
    let code = "Q4ZK8M2T"
    let invite = Invite(
      code: code,
      link: URL(string: "https://\(AppBrand.inviteLinkHost)/i/\(code)") ?? URL(filePath: "/"),
      expiresAt: clock().addingTimeInterval(24 * 3600))
    partnerState = .invitePending(invite)
    return invite
  }

  func cancelInvite() async throws(PartnerError) {
    try gate()
    if case .invitePending = partnerState { partnerState = .none }
  }

  func lookUpInvite(code: String) async throws(PartnerError) -> String {
    try gate()
    let normalised = InviteCode.normalise(code)
    if case .invitePending(let own) = partnerState, own.code == normalised { throw .ownInvite }
    guard let name = knownInvites[normalised] else { throw .invalidCode }
    return name
  }

  func acceptInvite(code: String) async throws(PartnerError) -> FriendSummary {
    try gate()
    try requireAccount()
    let name = try await lookUpInvite(code: code)
    guard friendList.count < Self.maxFriends else { throw .partnerCap }
    let friend = FriendSummary(
      id: UUID(), displayName: name, isMutual: false, modulesOn: 0, openAlerts: 0)
    friendList.append(friend)
    knownInvites.removeValue(forKey: InviteCode.normalise(code))
    return friend
  }

  /// PA-5: ends at once, whatever the module levels are. Mirrors `end_partnership`: open requests of the pairing
  /// are cancelled, a mutual pairing stops being mutual in the other direction, and the other person is told
  /// (name and time only). The notice (`partner_notices`) goes to the other person, never to the caller.
  func unpair() async throws(PartnerError) {
    try gate()
    guard let link = partnerState.partner else { return }
    partnerState = .none
    endSharing()
    if link.isMutual {
      for index in friendList.indices
      where friendList[index].isMutual && friendList[index].displayName == link.displayName {
        friendList[index].isMutual = false
      }
    }
    for (id, status) in outgoing where status == .pending { outgoing[id] = .withdrawn }
    // PA-7: unpairing ends an open partner-back request between the two.
    partnerBackRows.removeAll { $0.displayName == link.displayName }
    alertsToFormerPartner.append(
      PartnerAlert(
        id: UUID(), friendName: account?.displayName ?? "", kind: .unpaired, at: clock()))
  }

  /// PA-5 from the supporting side. Mirrors `end_partnership`: the friend is told, the reverse pairing stays.
  func stopSupporting(friend: UUID) async throws(PartnerError) {
    try gate()
    guard let summary = friendList.first(where: { $0.id == friend }) else { return }
    friendList.removeAll { $0.id == friend }
    overviews[friend] = nil
    alertFeed[friend] = nil
    partnerBackRows.removeAll { $0.displayName == summary.displayName }
    alertsToFormerPartner.append(
      PartnerAlert(
        id: UUID(), friendName: account?.displayName ?? "", kind: .unpaired, at: clock()))
    guard summary.isMutual, case .paired(var link) = partnerState,
      link.isMutual, link.displayName == summary.displayName
    else { return }
    link.isMutual = false
    partnerState = .paired(link)
  }

  // MARK: Partner side

  func overview(friend: UUID) async throws(PartnerError) -> FriendOverview {
    try gate()
    if let value = overviews[friend] { return value }
    guard let summary = friendList.first(where: { $0.id == friend }) else { throw .server }
    return FriendOverview(
      friend: summary, lastCheckIn: nil,
      thresholdHours: RuleConstants.heartbeatThresholdHours,
      sharing: .perModule([]), openRequest: nil, counts30Days: UnlockCounts(), hardMoments30Days: 0)
  }

  func answer(request: UUID, with answer: RequestAnswer) async throws(PartnerError) {
    try gate()
    guard answers[request] == nil else { throw .requestClosed }
    answers[request] = answer
    for (id, var value) in overviews where value.openRequest?.id == request {
      value.openRequest = nil
      overviews[id] = value
    }
  }

  func alerts(friend: UUID) async throws(PartnerError) -> [PartnerAlert] {
    try gate()
    return alertFeed[friend] ?? []
  }

  // MARK: User side

  func sendUnlockRequest(_ payload: UnlockRequestPayload) async throws(PartnerError) {
    try gate()
    sentUnlockRequests.append(payload)
  }

  func sendWeakeningRequest(
    slot: ModuleSlot, from: Level, to: Level, change: WeakeningReason
  ) async throws(PartnerError) -> UUID {
    try gate()
    guard partnerState.partner != nil else { throw .server }
    let id = UUID()
    outgoing[id] = .pending
    sentWeakeningRequests.append(
      WeakeningRequestRecord(slot: slot, from: from, to: to, change: change))
    recordKinds([slot.kind], isHistory: true)
    return id
  }

  func weakeningRequestStatus(_ id: UUID) async throws(PartnerError) -> OutgoingRequestStatus {
    try gate()
    guard let status = outgoing[id] else { throw .requestClosed }
    if status == .pending, weakeningAnswer != .pending { outgoing[id] = weakeningAnswer }
    return outgoing[id] ?? .expired
  }

  func withdrawWeakeningRequest(_ id: UUID) async throws(PartnerError) {
    try gate()
    outgoing[id] = .withdrawn
  }

  func sendSOSPing() async throws(PartnerError) {
    try gate()
    let now = clock()
    if let last = sosPings.last, now.timeIntervalSince(last) < Self.pingGapSeconds {
      throw .rateLimited(retryAt: last.addingTimeInterval(Self.pingGapSeconds))
    }
    sosPings.append(now)
  }

  func sendHeartbeat(_ payload: HeartbeatPayload) async throws(PartnerError) {
    try gate()
    sentHeartbeats.append(payload)
  }

  func reportTamper(_ event: TamperEventPayload) async throws(PartnerError) {
    try gate()
    if let module = event.module { recordKinds([module.kind], isHistory: true) }
    sentTamperEvents.append(event)
  }

  func publishModuleStates(_ states: [ModuleStatePayload]) async throws(PartnerError) {
    try gate()
    try requireAccount()
    recordKinds(Set(states.map(\.module.kind)))
    publishedModuleStates.append(states)
  }

  /// Like the server (`UG_NO_PARTNER` → `.server`): only with an active partner of my own.
  func publishStreakCounts(_ snapshot: StreakCountSnapshot) async throws(PartnerError) {
    try gate()
    try requireAccount()
    guard partnerState.partner != nil else { throw .server }
    publishedStreakCounts.append(snapshot)
  }

  /// PA-7: the request's answer is recorded (the rest of Accept lives in `FakePartnerService+Build8.swift`).
  func recordPartnerBackAnswer(_ id: UUID, accept: Bool) {
    partnerBackAnswers.append((id, accept))
  }

  // MARK: Simulator scripting (T1 debug section)

  /// PA-5, partner side: a friend ended the pairing. Access to their data ends at once: no row on P1, no P5
  /// overview, and none of their alerts (module kinds, level changes); there is no P7 row for unpairing. The only
  /// thing the former partner can still read is the notice for the Home card (M1-UnpairedCard): who and when.
  func simulateFriendUnpaired(_ friend: UUID) {
    guard let summary = friendList.first(where: { $0.id == friend }) else { return }
    friendList.removeAll { $0.id == friend }
    overviews[friend] = nil
    alertFeed[friend] = nil
    addUnpairedNotice(from: summary.displayName)
    // Mirrors `end_partnership`: the reverse pairing, if there is one, is no longer mutual.
    guard summary.isMutual, case .paired(var link) = partnerState,
      link.isMutual, link.displayName == summary.displayName
    else { return }
    link.isMutual = false
    partnerState = .paired(link)
  }

  /// Someone accepted the user's pending invite.
  func simulateInviteAccepted(by name: String) {
    partnerState = .paired(PartnerLink(displayName: name, since: clock(), isMutual: false))
  }
}

// MARK: - Partner notices (PA-5, M1-UnpairedCard)

extension FakePartnerService {
  func listPartnerNotices() async throws(PartnerError) -> [PartnerNotice] {
    try gate()
    try requireAccount()
    pruneNotices()
    return PartnerNotice.newestFirst(noticeRows.filter { $0.dismissedAt == nil }.map(\.notice))
  }

  func dismissPartnerNotice(_ id: UUID) async throws(PartnerError) {
    try gate()
    try requireAccount()
    pruneNotices()
    guard let index = noticeRows.firstIndex(where: { $0.notice.id == id }) else { throw .notFound }
    // Idempotent: the first `dismissed_at` is kept.
    if noticeRows[index].dismissedAt == nil { noticeRows[index].dismissedAt = clock() }
  }

  private func pruneNotices() {
    let cutoff = clock().addingTimeInterval(-Self.noticeRetentionSeconds)
    if noticeRows.contains(where: { $0.notice.occurredAt < cutoff }) {
      noticeRows.removeAll { $0.notice.occurredAt < cutoff }
    }
  }

  /// What `end_partnership` writes for the person who did not unpair: who, what and when.
  fileprivate func addUnpairedNotice(from name: String) {
    noticeRows.append(
      FakePartnerNoticeRow(
        notice: PartnerNotice(id: UUID(), counterpartName: name, occurredAt: clock())))
  }

  /// PA-5, user side: my partner ended the pairing. Mirrors `end_partnership` from the other side: my open
  /// requests are cancelled, a mutual pairing stops being mutual, and I get the notice for the Home card.
  func simulatePartnerUnpaired() {
    guard let link = partnerState.partner else { return }
    partnerState = .none
    endSharing()
    if link.isMutual {
      for index in friendList.indices
      where friendList[index].isMutual && friendList[index].displayName == link.displayName {
        friendList[index].isMutual = false
      }
    }
    for (id, status) in outgoing where status == .pending { outgoing[id] = .withdrawn }
    addUnpairedNotice(from: link.displayName)
  }
}

/// P4: invite-code input rules: 8 characters from an alphabet without ambiguous characters (no 0/O, 1/I/L).
nonisolated enum InviteCode {
  static let alphabet = Set("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
  static let length = 8

  /// Upper-cases, drops the dash/spaces and any character outside the alphabet, caps at 8.
  static func normalise(_ input: String) -> String {
    String(input.uppercased().filter { alphabet.contains($0) }.prefix(length))
  }

  static func isComplete(_ input: String) -> Bool { normalise(input).count == length }

  /// P4-Entry (FL-09b): the code inside typed or pasted text, trimmed and upper-cased, without the dash. Takes,
  /// in this order: the whole text when it is one code (`k7p2-xq9m`, ` K7P2XQ9M\n`); a `XXXX-XXXX` word (the
  /// shared invite message, `InviteText.share`); the code after `/i/` in an invite link; otherwise the first 8
  /// alphabet characters (normal typing). Never longer than 8.
  static func extract(_ input: String) -> String {
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    let compact = text.filter { $0 != "-" && !$0.isWhitespace }
    if compact.count == length, compact.allSatisfy(alphabet.contains) { return compact }
    let words = text.split { !($0.isLetter || $0.isNumber || $0 == "-") }.map(String.init)
    for word in words {
      let halves = word.split(separator: "-", omittingEmptySubsequences: false)
      if halves.count == 2, halves.allSatisfy({ $0.count == length / 2 }),
        halves.joined().allSatisfy(alphabet.contains)
      {
        return halves.joined()
      }
    }
    for (index, word) in words.enumerated().dropLast() where word == "I" {
      let next = words[index + 1]
      if next.count == length, next.allSatisfy(alphabet.contains) { return next }
    }
    return normalise(text)
  }

  /// `K7P2-XQ9M` display form while typing.
  static func display(_ input: String) -> String {
    let code = normalise(input)
    guard code.count > 4 else { return code }
    return "\(code.prefix(4))-\(code.dropFirst(4))"
  }
}
