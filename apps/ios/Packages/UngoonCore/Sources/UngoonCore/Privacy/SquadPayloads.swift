import Foundation

// Squads (note 11 §6, §7, §9; PRD SQ-6, SQ-9, SQ-16): the only squad shapes that leave the device.
//
// Same rules as `Payloads.swift` (D7): typed fields only (enum words, bounded counts, `yyyy-MM-dd` days, opaque
// account UUIDs); no module kind or slot, no app / site / domain / category / token, no free text, no time of day.
// Keys are listed in `SquadPayloadKeys.allowlist`; its data keys (everything but `action`) are also in
// `OutboundPayloadKeys.allowlist`, so T7 lists them (the PR-1 contract test pins both to `api/openapi.yaml`).
//
// Wire shapes (`api/openapi.yaml` since K2; the RPC parameter names are frozen in K0):
// - `POST /functions/v1/squad` `{"action":"checkin","week_start":"2026-12-07","mood":"rough"}` → `squad_checkin(
//   p_week_start, p_mood)`; `mood` is omitted when not shared or "Just checking in".
// - `POST /functions/v1/squad` `{"action":"cheer","user_id":"<uuid>"}` → `squad_cheer(p_user)`.
// - `POST /rest/v1/rpc/publish_squad_stats` `{"p_as_of":"2026-12-13","p_best":40,"p_current":12}`.

/// The 10 `squad` Edge Function actions (frozen, K0).
public enum SquadAction: String, Sendable, Codable, Hashable, CaseIterable {
  case create
  case invite
  case join
  case leave
  case remove
  case checkin
  case setSharing = "set_sharing"
  case cheer
  case block
  case unblock
}

/// SQ-6: one Weekly check-in. The week is a Monday (`yyyy-MM-dd`), never a time; the mood only with consent (D5).
public struct SquadCheckInPayload: Sendable, Codable, Hashable {
  public let action: SquadAction
  public let weekStart: String
  public let mood: SquadWeekMood?

  enum CodingKeys: String, CodingKey {
    case action
    case weekStart = "week_start"
    case mood
  }

  /// Builds the check-in for the user's **current local** week. The mood is dropped unless `sharesAnswer` (the
  /// server drops it too; sending less is the point). Refuses a week the server window would reject.
  public init(answer: SquadCheckInAnswer, sharesAnswer: Bool, now: Date, timeZone: TimeZone)
    throws(SquadRefusal)
  {
    let week = SquadWeek.start(containing: now, in: timeZone)
    try self.init(
      week: week, mood: SquadRules.storedMood(for: answer, sharesAnswer: sharesAnswer), now: now)
  }

  /// Validating core: `week` must be a Monday inside the server's ±1 day window around `now`.
  public init(week: LocalDay, mood: SquadWeekMood?, now: Date) throws(SquadRefusal) {
    guard SquadWeek.isAcceptedByServer(week, at: now) else { throw .weekNotAccepted }
    action = .checkin
    weekStart = week.description
    self.mood = mood
  }

  public init(from decoder: any Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    guard try c.decode(SquadAction.self, forKey: .action) == .checkin else {
      throw DecodingError.dataCorruptedError(
        forKey: .action, in: c, debugDescription: "not a check-in")
    }
    let text = try c.decode(String.self, forKey: .weekStart)
    guard let week = LocalDay(wire: text), SquadWeek.isWeekStart(week) else {
      throw DecodingError.dataCorruptedError(
        forKey: .weekStart, in: c, debugDescription: "week_start must be a Monday")
    }
    action = .checkin
    weekStart = week.description
    mood = try c.decodeIfPresent(SquadWeekMood.self, forKey: .mood)
  }

  public func encode(to encoder: any Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(action, forKey: .action)
    try c.encode(weekStart, forKey: .weekStart)
    try c.encodeIfPresent(mood, forKey: .mood)
  }
}

/// SQ-9: one preset cheer to a member. Only the recipient's opaque account id; no text, no time.
public struct SquadCheerPayload: Sendable, Codable, Hashable {
  public let action: SquadAction
  public let recipient: UUID

  enum CodingKeys: String, CodingKey {
    case action
    case recipient = "user_id"
  }

  public init(to recipient: UUID, from sender: UUID) throws(SquadRefusal) {
    guard recipient != sender else { throw .cannotCheerSelf }
    action = .cheer
    self.recipient = recipient
  }

  public init(from decoder: any Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    guard try c.decode(SquadAction.self, forKey: .action) == .cheer else {
      throw DecodingError.dataCorruptedError(
        forKey: .action, in: c, debugDescription: "not a cheer")
    }
    action = .cheer
    recipient = try c.decode(UUID.self, forKey: .recipient)
  }

  public func encode(to encoder: any Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(action, forKey: .action)
    try c.encode(recipient.uuidString.lowercased(), forKey: .recipient)
  }
}

/// SQ-16 / D7: `publish_squad_stats(p_current, p_best, p_as_of)`, the kind-free overall streak. Built from all
/// module summaries at once so no module, kind or slot can even reach the type.
public struct SquadStatsPayload: Sendable, Codable, Hashable {
  public let current: Int
  public let best: Int
  public let asOf: String

  enum CodingKeys: String, CodingKey {
    case current = "p_current"
    case best = "p_best"
    case asOf = "p_as_of"
  }

  /// From every module's summary (max over all modules, §1). `day` = the local day the numbers are for.
  public init(summaries: [StreakSummary], day: LocalDay) throws(RuleError) {
    try self.init(overall: SquadRules.overallStreak(of: summaries), day: day)
  }

  /// Validating core: 0…36600, best ≥ current, a real date.
  public init(overall: StreakSummary, day: LocalDay) throws(RuleError) {
    let range = SquadLimits.overallStreakRange
    guard range.contains(overall.current), range.contains(overall.best),
      overall.best >= overall.current, day.isValidDate
    else { throw .invalidStreakCount }
    current = overall.current
    best = overall.best
    asOf = day.description
  }

  public init(from decoder: any Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    guard let day = LocalDay(wire: try c.decode(String.self, forKey: .asOf)) else {
      throw DecodingError.dataCorruptedError(
        forKey: .asOf, in: c, debugDescription: "invalid p_as_of")
    }
    do {
      try self.init(
        overall: StreakSummary(
          current: c.decode(Int.self, forKey: .current), best: c.decode(Int.self, forKey: .best)),
        day: day)
    } catch let error as RuleError {
      throw DecodingError.dataCorrupted(
        .init(codingPath: c.codingPath, debugDescription: "invalid squad stats: \(error)"))
    }
  }
}

extension LocalDay {
  /// Parses exactly `yyyy-MM-dd` (the only day format on the wire); nil for anything else or an impossible date.
  public init?(wire text: String) {
    let parts = text.split(separator: "-", omittingEmptySubsequences: false)
    guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
      parts.allSatisfy({ $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
      let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2])
    else { return nil }
    let day = LocalDay(year: y, month: m, day: d)
    guard day.isValidDate, day.description == text else { return nil }
    self = day
  }
}

/// PR-1 for squads: every JSON key a squad payload may use. All but the control key `action` are also in
/// `OutboundPayloadKeys.allowlist` (T7's "Leaves this phone" list, K2-Explain).
public enum SquadPayloadKeys {
  public static let allowlist: Set<String> = [
    // squad Edge Function bodies
    "action", "week_start", "mood", "user_id",
    // publish_squad_stats
    "p_current", "p_best", "p_as_of",
  ]
}
