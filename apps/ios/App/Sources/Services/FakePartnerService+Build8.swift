import Foundation
import UngoonCore

// Build 8 (PA-7 partner-back, UR-7 Requests list) on the fake backend. Mirrors `pairing` `request_back` /
// `respond_back` / `cancel_back` and `rpc/pending_partner_back`: one open request per pair, 7 days, the usual
// partner rules at Accept (PA-6, at most 5 friends).
extension FakePartnerService {
  /// `request_back` / `pending_partner_back` lifetime (*Proposed*).
  static let partnerBackDays: TimeInterval = 7 * 24 * 3600

  func pendingPartnerBack() async throws(PartnerError) -> [PartnerBackRequest] {
    try gate()
    try requireAccount()
    let now = clock()
    partnerBackRows.removeAll { $0.expiresAt <= now }
    return partnerBackRows.sorted { $0.createdAt > $1.createdAt }
  }

  /// B (me) asks the friend A I support. Refused when we are mutual already or I have a partner of my own (PA-6).
  func requestPartnerBack(friend: UUID) async throws(PartnerError) -> PartnerBackRequest {
    try gate()
    try requireAccount()
    guard let summary = friendList.first(where: { $0.id == friend }) else { throw .notFound }
    guard !summary.isMutual else { throw .alreadyMutual }
    guard partnerState.partner == nil else { throw .ownPartnerExists }
    if let open = partnerBackRows.first(where: {
      $0.direction == .outgoing && $0.displayName == summary.displayName && $0.expiresAt > clock()
    }) {
      return open
    }
    let now = clock()
    let request = PartnerBackRequest(
      id: UUID(), direction: .outgoing, displayName: summary.displayName, createdAt: now,
      expiresAt: now.addingTimeInterval(Self.partnerBackDays))
    partnerBackRows.append(request)
    return request
  }

  /// A (me) answers an incoming request. Accept: I become the asker's partner too (mutual both ways).
  func respondPartnerBack(_ id: UUID, accept: Bool) async throws(PartnerError) {
    try gate()
    try requireAccount()
    guard let request = partnerBackRows.first(where: { $0.id == id && $0.direction == .incoming })
    else { throw .requestClosed }
    guard request.expiresAt > clock() else {
      partnerBackRows.removeAll { $0.id == id }
      throw .requestClosed
    }
    if accept {
      guard friendList.count < Self.maxFriends else { throw .partnerCap }
    }
    partnerBackRows.removeAll { $0.id == id }
    recordPartnerBackAnswer(id, accept: accept)
    guard accept else { return }
    let friend = FriendSummary(
      id: UUID(), displayName: request.displayName, isMutual: true, modulesOn: 0, openAlerts: 0)
    friendList.append(friend)
    if case .paired(var link) = partnerState, link.displayName == request.displayName {
      link.isMutual = true
      partnerState = .paired(link)
    }
  }

  func cancelPartnerBack(_ id: UUID) async throws(PartnerError) {
    try gate()
    try requireAccount()
    guard partnerBackRows.contains(where: { $0.id == id && $0.direction == .outgoing }) else {
      throw .requestClosed
    }
    partnerBackRows.removeAll { $0.id == id }
  }

  /// P9 "To answer": the friends' open requests (the overviews P5 reads) plus scripted extras, newest first.
  func incomingRequests() async throws(PartnerError) -> [PartnerRequest] {
    try gate()
    let now = clock()
    let all = overviews.values.compactMap(\.openRequest) + extraIncomingRequests
    var seen = Set<UUID>()
    return all.filter { $0.expiresAt > now && seen.insert($0.id).inserted && answers[$0.id] == nil }
      .sorted { $0.sentAt > $1.sentAt }
  }

  // MARK: Simulator scripting

  /// PA-7: the person who supports me asks me to support them too (A's side).
  @discardableResult
  func simulatePartnerBackRequested(by name: String) -> PartnerBackRequest {
    let now = clock()
    let request = PartnerBackRequest(
      id: UUID(), direction: .incoming, displayName: name, createdAt: now,
      expiresAt: now.addingTimeInterval(Self.partnerBackDays))
    partnerBackRows.append(request)
    return request
  }

  /// PA-7: the friend I asked accepted (B's side): they are my partner now, and mutual.
  func simulatePartnerBackAccepted(_ id: UUID) {
    guard let request = partnerBackRows.first(where: { $0.id == id }) else { return }
    partnerBackRows.removeAll { $0.id == id }
    partnerState = .paired(
      PartnerLink(displayName: request.displayName, since: clock(), isMutual: true))
    for index in friendList.indices where friendList[index].displayName == request.displayName {
      friendList[index].isMutual = true
    }
  }
}
