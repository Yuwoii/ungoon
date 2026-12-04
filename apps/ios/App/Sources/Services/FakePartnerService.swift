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
  private var outgoing: [UUID: OutgoingRequestStatus] = [:] { didSet { saveSession() } }

  nonisolated struct WeakeningRequestRecord: Sendable, Hashable {
    var slot: ModuleSlot
    var from: Level
    var to: Level
  }

  /// Backend rule mirrored here only for the fake: one SOS ping per 10 min (X5-Throttled, **Proposed**).
  static let pingGapSeconds: TimeInterval = 10 * 60
  static let maxFriends = 5

  /// Set only by the Simulator app (`AppEnvironment.live()`); previews and tests keep nothing.
  private let sessionFile: FakeStateFile<FakePartnerSession>?

  init(sessionFile: FakeStateFile<FakePartnerSession>? = nil) {
    self.sessionFile = sessionFile
    if let session = sessionFile?.load() {
      account = session.account
      partnerState = session.partnerState
      friendList = session.friendList
      outgoing = session.outgoing ?? [:]
    }
  }

  private func saveSession() {
    sessionFile?.save(
      FakePartnerSession(
        account: account, partnerState: partnerState, friendList: friendList,
        outgoing: outgoing.isEmpty ? nil : outgoing))
  }

  private func gate() throws(PartnerError) {
    if let error = nextError {
      nextError = nil
      throw error
    }
    if isOffline { throw .offline }
  }

  private func requireAccount() throws(PartnerError) {
    guard account != nil else { throw .notSignedIn }
  }

  // MARK: Account

  func currentAccount() async -> Account? { account }

  func signInWithApple() async throws(PartnerError) -> Account {
    try gate()
    let value = account ?? Account(displayName: "", method: .apple)
    account = value
    return value
  }

  func sendMagicLink(to email: String) async throws(PartnerError) {
    try gate()
  }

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

  func signOut() async { account = nil }

  func exportData() async throws(PartnerError) -> Data {
    try gate()
    try requireAccount()
    let summary: [String: String] = [
      "display_name": account?.displayName ?? "",
      "partners": String(friendList.count + (partnerState.partner == nil ? 0 : 1)),
    ]
    return (try? JSONEncoder().encode(summary)) ?? Data()
  }

  func deleteAccount() async throws(PartnerError) {
    try gate()
    account = nil
    partnerState = .none
    friendList = []
    discreetNotifications = nil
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
  /// (name and time only).
  func unpair() async throws(PartnerError) {
    try gate()
    guard let link = partnerState.partner else { return }
    partnerState = .none
    if link.isMutual {
      for index in friendList.indices
      where friendList[index].isMutual && friendList[index].displayName == link.displayName {
        friendList[index].isMutual = false
      }
    }
    for (id, status) in outgoing where status == .pending { outgoing[id] = .withdrawn }
    alertsToFormerPartner.append(
      PartnerAlert(
        id: UUID(), friendName: account?.displayName ?? "", kind: .unpaired, at: clock()))
  }

  // MARK: Partner side

  func overview(friend: UUID) async throws(PartnerError) -> FriendOverview {
    try gate()
    if let value = overviews[friend] { return value }
    guard let summary = friendList.first(where: { $0.id == friend }) else { throw .server }
    return FriendOverview(
      friend: summary, lastCheckIn: nil,
      thresholdHours: RuleConstants.heartbeatThresholdDefaultHours,
      sharing: .perModule([]), openRequest: nil, counts30Days: UnlockCounts(), sosSessions30Days: 0)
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
    slot: ModuleSlot, from: Level, to: Level
  ) async throws(PartnerError) -> UUID {
    try gate()
    guard partnerState.partner != nil else { throw .server }
    let id = UUID()
    outgoing[id] = .pending
    sentWeakeningRequests.append(WeakeningRequestRecord(slot: slot, from: from, to: to))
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
    sentTamperEvents.append(event)
  }

  // MARK: Simulator scripting (T1 debug section)

  /// PA-5, partner side: a friend ended the pairing. Access to their data ends at once: no row on P1, no P5
  /// overview, and none of their earlier alerts (module kinds, level changes). The only thing the former partner
  /// can still read is the tamper-style alert itself (P7): who and when.
  func simulateFriendUnpaired(_ friend: UUID) {
    guard let summary = friendList.first(where: { $0.id == friend }) else { return }
    friendList.removeAll { $0.id == friend }
    overviews[friend] = nil
    alertFeed[friend] = [
      PartnerAlert(id: UUID(), friendName: summary.displayName, kind: .unpaired, at: clock())
    ]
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

/// P4: invite-code input rules: 8 characters from an alphabet without ambiguous characters (no 0/O, 1/I/L).
nonisolated enum InviteCode {
  static let alphabet = Set("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
  static let length = 8

  /// Upper-cases, drops the dash/spaces and any character outside the alphabet, caps at 8.
  static func normalise(_ input: String) -> String {
    String(input.uppercased().filter { alphabet.contains($0) }.prefix(length))
  }

  static func isComplete(_ input: String) -> Bool { normalise(input).count == length }

  /// `K7P2-XQ9M` display form while typing.
  static func display(_ input: String) -> String {
    let code = normalise(input)
    guard code.count > 4 else { return code }
    return "\(code.prefix(4))-\(code.dropFirst(4))"
  }
}
