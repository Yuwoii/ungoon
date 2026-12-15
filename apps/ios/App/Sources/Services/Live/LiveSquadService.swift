import Foundation
import UngoonCore

/// Squads K4 (vault "11 Squads" §7, §9): the real squad backend over the same `PartnerTransport` as
/// `LivePartnerService` (one session, one client). Pure Foundation + UngoonCore, so it is type-checked and tested on
/// Linux (`LiveSquadServiceTests` with `FakePartnerTransport`).
///
/// Mapping (method → operation):
/// - `overview` → `rpc/squad_overview` (`UG_NOT_FOUND` = in no squad → nil);
/// - `lookUpInvite` → `functions/v1/pairing` `lookup` (`kind`: partner | squad; the partner code brake applies);
/// - `create` / `createInvite` / `join` / `leave` / `remove` / `checkIn` / `setSharing` / `cheer` / `block` /
///   `unblock` → `functions/v1/squad` with the matching action;
/// - `publishStats` → `rpc/publish_squad_stats` (204).
///
/// PRIVACY (brief D7): bodies are `LiveWire.Squad` control bodies or the UngoonCore squad payloads. Nothing about a
/// module, an app, a site or a time of day; the only free text is the invite code.
final class LiveSquadService: SquadService {
  private let transport: any PartnerTransport
  private let clock: () -> Date

  init(transport: any PartnerTransport, clock: @escaping () -> Date = { Date() }) {
    self.transport = transport
    self.clock = clock
  }

  func overview() async throws(SquadError) -> SquadOverview? {
    try await requireSession()
    let (status, data) = try await call { () async throws(TransportError) in
      try await transport.rpc("squad_overview", params: Data("{}".utf8))
    }
    guard (200..<300).contains(status) else {
      let error = LiveErrorMapping.mapSquad(status: status, body: data, now: clock())
      if error == .notInSquad { return nil }  // K1-None
      throw error
    }
    let row: LiveWire.SquadOverviewRow = try decode(data)
    return Self.overview(row)
  }

  func lookUpInvite(code: String) async throws(SquadError) -> InviteLookup {
    let normalised = InviteCode.normalise(code)
    guard InviteCode.isComplete(normalised) else { throw .invalidCode }
    try await requireSession()
    let data = try await invoke("pairing", LiveWire.Pairing.lookup(normalised), join: true)
    let row: LiveWire.InviteLookupRow = try decode(data)
    guard row.kind == "squad" else { return .partner(inviterName: row.displayName) }
    return row.status == "in_squad"
      ? .squadWhileInSquad(inviterName: row.displayName) : .squad(inviterName: row.displayName)
  }

  func create() async throws(SquadError) {
    _ = try await squad(.plain(.create))
  }

  func createInvite() async throws(SquadError) -> SquadInvite {
    let row: LiveWire.SquadInviteRow = try decode(try await squad(.plain(.invite)))
    return SquadInvite(code: row.inviteCode, expiresAt: row.expiresAt)
  }

  func join(code: String) async throws(SquadError) {
    let normalised = InviteCode.normalise(code)
    guard InviteCode.isComplete(normalised) else { throw .invalidCode }
    _ = try await squad(.join(normalised), join: true)
  }

  func leave() async throws(SquadError) {
    _ = try await squad(.plain(.leave))
  }

  func remove(member: UUID) async throws(SquadError) {
    _ = try await squad(.member(.remove, member))
  }

  @discardableResult
  func checkIn(_ payload: SquadCheckInPayload) async throws(SquadError) -> Bool {
    try await requireSession()
    let row: LiveWire.SquadCheckedInRow = try decode(try await invoke("squad", payload))
    return row.moodShared
  }

  func setSharing(shareStreak: Bool?, shareAnswer: Bool?) async throws(SquadError) -> SquadSharing {
    let row: LiveWire.SquadSharingRow = try decode(
      try await squad(.sharing(streak: shareStreak, answer: shareAnswer)))
    return SquadSharing(shareStreak: row.shareStreak, shareAnswer: row.shareStrugglingSignal)
  }

  func cheer(_ payload: SquadCheerPayload) async throws(SquadError) {
    try await requireSession()
    _ = try await invoke("squad", payload)
  }

  func block(member: UUID) async throws(SquadError) {
    _ = try await squad(.member(.block, member))
  }

  func unblock(member: UUID) async throws(SquadError) {
    _ = try await squad(.member(.unblock, member))
  }

  /// SQ-16: `rpc/publish_squad_stats {p_current, p_best, p_as_of}` → 204.
  func publishStats(_ payload: SquadStatsPayload) async throws(SquadError) {
    try await requireSession()
    let body = try encode(payload)
    let (status, data) = try await call { () async throws(TransportError) in
      try await transport.rpc("publish_squad_stats", params: body)
    }
    guard (200..<300).contains(status) else {
      throw LiveErrorMapping.mapSquad(status: status, body: data, now: clock())
    }
  }

  // MARK: Mapping

  static func overview(_ row: LiveWire.SquadOverviewRow) -> SquadOverview {
    SquadOverview(
      phase: SquadPhase(rawValue: row.state) ?? SquadRules.phase(memberCount: row.memberCount),
      role: SquadRole(rawValue: row.role) ?? .member,
      memberCount: row.memberCount,
      streakWeeks: row.streakWeeks,
      bestStreakWeeks: row.bestStreakWeeks,
      lastCompleteWeek: row.lastCompleteWeek.flatMap(LocalDay.init(wire:)),
      nextOwnerID: row.nextOwnerId,
      members: (row.members ?? []).map { member in
        SquadMemberSummary(
          id: member.userId, displayName: member.displayName,
          role: SquadRole(rawValue: member.role) ?? .member, isMe: member.isMe,
          checkedIn: member.checkedIn, mood: member.mood.flatMap(SquadWeekMood.init(rawValue:)),
          overallStreak: member.overallCurrent,
          needsEncouragement: member.needsEncouragement ?? false)
      })
  }

  // MARK: Transport

  private func requireSession() async throws(SquadError) {
    guard await transport.session() != nil else { throw .notSignedIn }
  }

  /// A `squad` action with a control body.
  private func squad(_ body: LiveWire.Squad, join: Bool = false) async throws(SquadError) -> Data {
    try await requireSession()
    return try await invoke("squad", body, join: join)
  }

  /// An Edge Function call; returns the body of a 2xx answer.
  private func invoke(_ function: String, _ body: some Encodable, join: Bool = false)
    async throws(SquadError) -> Data
  {
    let payload = try encode(body)
    let (status, data) = try await call { () async throws(TransportError) in
      try await transport.invoke(function: function, body: payload)
    }
    guard (200..<300).contains(status) else {
      throw LiveErrorMapping.mapSquad(status: status, body: data, now: clock(), join: join)
    }
    return data
  }

  private func call(_ work: () async throws(TransportError) -> (Int, Data))
    async throws(SquadError) -> (Int, Data)
  {
    do {
      return try await work()
    } catch {
      throw LiveErrorMapping.mapSquad(error)
    }
  }

  private func encode(_ value: some Encodable) throws(SquadError) -> Data {
    do {
      return try LiveWire.encoder().encode(value)
    } catch {
      throw .server
    }
  }

  private func decode<T: Decodable>(_ data: Data) throws(SquadError) -> T {
    do {
      return try LiveWire.decoder().decode(T.self, from: data)
    } catch {
      throw .server
    }
  }
}
