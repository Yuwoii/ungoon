import Foundation
import UngoonCore

// Partner-side models (P1–P8, X5, T2). PRIVACY (brief D7, PR-1, PA-4): these carry display names, module slots
// (kind + custom number, never a Custom label), levels, states, counts and times only. A field that could carry an
// app, site, domain, category or token identity, a typed reason or a "why" note is a defect.

/// Why a partner call failed. Mapped to copy by the stores; raw codes are never shown (wireframes §2.1).
nonisolated enum PartnerError: Error, Sendable, Equatable {
  case offline
  /// P4-RateLimited / X5-Throttled.
  case rateLimited(retryAt: Date)
  /// P4-Error: one generic error for unknown, expired and used codes (no enumeration, PA-2).
  case invalidCode
  /// P4-Self.
  case ownInvite
  /// P4-AlreadyPaired: the inviter already has a partner.
  case alreadyPaired(name: String)
  /// P4-PartnerCap: already partner for 5 people.
  case partnerCap
  /// P2-LinkExpired.
  case linkExpired
  /// The request was already answered, expired or withdrawn (P6-Answered / P6-Expired).
  case requestClosed
  case notSignedIn
  /// `UG_NOT_FOUND`: the row is not the caller's, or no longer exists (the server never says which).
  case notFound
  /// The user closed the system sheet (Sign in with Apple). Silent: the screen goes back, no error is shown.
  case cancelled
  /// PA-7 `already_mutual`: the person I support is already my partner too.
  case alreadyMutual
  /// PA-7 / PA-6 `already_has_partner` when I ask for a partner-back: I already have a partner of my own.
  case ownPartnerExists
  /// `UG_NAME_NOT_ALLOWED` (App Review 1.2): the server refused the display name (P2).
  case nameNotAllowed
  case server
}

/// What happened to the Sign in with Apple authorization during T2 "Delete account" (guideline 5.1.1(v)).
nonisolated enum AppleRevocation: Sendable, Equatable {
  /// `revoke-apple` answered 200: Apple no longer lists Ungoon for this Apple Account.
  case revoked
  /// Not an Apple account (local email test accounts): there is nothing to revoke.
  case notNeeded
  /// No code, offline, or `revoke-apple` answered an error: the account is deleted anyway and T2-Deleted shows how
  /// to remove the Apple sign-in by hand.
  case notConfirmed
}

nonisolated enum SignInMethod: String, Sendable, Codable, Hashable {
  case apple, email
}

/// T2 / P2: the account is created only when pairing starts (ON-5). Display name 1–30 characters.
nonisolated struct Account: Sendable, Codable, Hashable {
  var displayName: String
  var method: SignInMethod

  static let displayNameLength = 1...30
}

/// P3: 8-character code + universal link, single use, 24 h.
nonisolated struct Invite: Sendable, Codable, Hashable {
  var code: String
  var link: URL
  var expiresAt: Date

  /// The code shown as `K7P2-XQ9M`.
  var formattedCode: String {
    guard code.count == 8 else { return code }
    return "\(code.prefix(4))-\(code.suffix(4))"
  }
}

/// P1 "My partner".
nonisolated struct PartnerLink: Sendable, Codable, Hashable {
  var displayName: String
  var since: Date
  var isMutual: Bool
}

nonisolated enum MyPartnerState: Sendable, Codable, Hashable {
  case none
  case invitePending(Invite)
  case paired(PartnerLink)

  var partner: PartnerLink? {
    if case .paired(let link) = self { return link }
    return nil
  }
}

/// P1 "I'm partner for": one friend.
nonisolated struct FriendSummary: Sendable, Codable, Hashable, Identifiable {
  var id: UUID
  var displayName: String
  var isMutual: Bool
  var modulesOn: Int
  var openAlerts: Int
}

/// P5: one module row as the partner sees it (kind, on/off, level, lock end, streak).
nonisolated struct FriendModuleState: Sendable, Hashable, Identifiable {
  var id: ModuleSlot
  var isEnabled: Bool
  var level: Level
  var lockedUntil: Date?
  var streak: StreakSummary
}

/// PA-8: my own sharing as the server has it, for the current pairing only.
nonisolated struct PartnerSharing: Sendable, Hashable {
  var view: PartnerView
  /// Kinds in my module states and streak counts.
  var publishedKinds: Set<ModuleKind> = []
  /// Kinds in my requests and alerts, also those of modules I deleted.
  var earlierKinds: Set<ModuleKind> = []
}

nonisolated enum FriendSharing: Sendable, Hashable {
  case perModule([FriendModuleState])
  /// P5-OverallOnly: the friend has not agreed to show module kinds (PA-8). The server sends no kind at all.
  case overallOnly(isProtected: Bool, modulesOn: Int, bestStreak: Int)
}

/// P6: what the partner is asked.
nonisolated enum PartnerRequestDetail: Sendable, Hashable {
  case unlock(minutes: Int, reason: UnlockPresetReason?)
  /// LV-11 "Ask partner": the KIND of the change (`weaken_change`, never its target) and the module's current
  /// level. `to` only for `lower_level` with a `level_to`; every other kind has no target level and is shown by its
  /// kind alone. `change` is nil when the server sent no kind.
  /// `from` is nil when the friend does not share module kinds (PA-8): then nothing but "a module" is known.
  case weakening(change: WeakeningReason?, from: Level?, to: Level?)
}

nonisolated struct PartnerRequest: Sendable, Hashable, Identifiable {
  var id: UUID
  var requesterName: String
  /// nil: the friend does not share module kinds (PA-8). Every screen then says "a module".
  var slot: ModuleSlot?
  var kind: PartnerRequestDetail
  var sentAt: Date
  var expiresAt: Date
}

nonisolated enum RequestAnswer: Sendable, Hashable {
  /// `minutes` overrides the requested duration ("Approve for…"); nil = as asked.
  case approve(minutes: Int?)
  case deny
}

/// P5: what a partner may see about a friend.
nonisolated struct FriendOverview: Sendable, Hashable {
  var friend: FriendSummary
  var lastCheckIn: Date?
  var thresholdHours: Int
  var sharing: FriendSharing
  var openRequest: PartnerRequest?
  var counts30Days: UnlockCounts
  /// P5 "Hard moments {n}": the friend's "hard moment" messages (SO-4, `sos_pings`) in the last 30 days, which the
  /// partner already got as pushes. Nothing about the urge guide is shared (SO-2, PR-2).
  var hardMoments30Days: Int
}

extension FriendOverview {
  /// Decision 3a (TA-3): the friend's 36 h silence alert is sent only while at least one module is on.
  var hasEnabledModules: Bool {
    switch sharing {
    case .perModule(let rows): rows.contains(where: \.isEnabled)
    case .overallOnly(_, let modulesOn, _): modulesOn > 0
    }
  }
}

/// P7 feed item kinds (TA-1, TA-3, TA-4, TA-6, TA-7, SO-4, PA-5).
nonisolated enum PartnerAlertKind: Sendable, Hashable {
  case revoked
  case silent(hours: Int)
  case backOnline
  case restored
  /// `module_weakened` with `lower_level` and both levels (the only change kind that carries them).
  case weakened(slot: ModuleSlot, from: Level, to: Level)
  /// `module_weakened` without levels: shown by the KIND of change only (`weaken_change`, LV-10), never with
  /// made-up levels and never with the target. nil when the server sent no kind.
  case weakenedChange(slot: ModuleSlot, change: WeakeningReason?)
  case weakeningStarted(slot: ModuleSlot, from: Level, to: Level, appliesAt: Date)
  /// `weakening_started` without levels, like `weakenedChange`.
  case weakeningStartedChange(slot: ModuleSlot, change: WeakeningReason?, appliesAt: Date)
  /// PA-8: a weakening by a friend who does not share module kinds (the server also sends a switched-off Safari
  /// list this way, because it hints at the kind). No module, level or kind of change.
  case weakenedUndisclosed
  /// PA-8: a started 24 h change by such a friend; the time it applies stays.
  case weakeningStartedUndisclosed(appliesAt: Date)
  case sos
  /// Step 7 (plan 09 §7.2): the friend's Safari website list was switched off in Settings (tamper kind
  /// `web_blocker_off`). The name and the time only: never a site, a list or a category. Its end arrives as
  /// `restored`.
  case webBlockerOff
  /// PA-5 (owner decision 2026-12-04): the friend ended the pairing. A tamper-style alert like `revoked`: the name
  /// and the time, no module, no level, nothing else. This is the push; in the app it is delivered as the Home
  /// card (`PartnerNotice`, M1-UnpairedCard), never as a P7 feed row, and it offers no "Message".
  case unpaired
}

nonisolated struct PartnerAlert: Sendable, Hashable, Identifiable {
  var id: UUID
  var friendName: String
  var kind: PartnerAlertKind
  var at: Date
}

/// PA-5 · M1-UnpairedCard: the one-time Home card for the person who did **not** unpair (contract schema
/// `PartnerNotice`, `list_partner_notices`). Who, what and when only (brief D7): a display-name snapshot, a closed
/// kind and a time; never a module, level, app or site.
nonisolated struct PartnerNotice: Sendable, Codable, Hashable, Identifiable {
  /// The contract's closed value set (one value today).
  nonisolated enum Kind: String, Sendable, Codable, Hashable {
    case partnerUnpaired = "partner_unpaired"
  }

  var id: UUID
  var kind: Kind
  /// The unpairing person's display name at that moment (1–30 characters, PR-2).
  var counterpartName: String
  var occurredAt: Date

  private enum CodingKeys: String, CodingKey {
    case id, kind
    case counterpartName = "counterpart_name"
    case occurredAt = "occurred_at"
  }

  init(id: UUID, kind: Kind = .partnerUnpaired, counterpartName: String, occurredAt: Date) {
    self.id = id
    self.kind = kind
    self.counterpartName = counterpartName
    self.occurredAt = occurredAt
  }

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(UUID.self, forKey: .id)
    kind = try container.decode(Kind.self, forKey: .kind)
    let name = try container.decode(String.self, forKey: .counterpartName)
    guard Account.displayNameLength.contains(name.count), !name.contains(where: \.isNewline) else {
      throw DecodingError.dataCorruptedError(
        forKey: .counterpartName, in: container, debugDescription: "not a display name")
    }
    counterpartName = name
    let text = try container.decode(String.self, forKey: .occurredAt)
    guard let date = Self.timestamp(text) else {
      throw DecodingError.dataCorruptedError(
        forKey: .occurredAt, in: container, debugDescription: "not an RFC 3339 date-time")
    }
    occurredAt = date
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(id, forKey: .id)
    try container.encode(kind, forKey: .kind)
    try container.encode(counterpartName, forKey: .counterpartName)
    try container.encode(
      occurredAt.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)),
      forKey: .occurredAt)
  }

  /// The contract's `Timestamp` (`date-time`); Postgres sends fractional seconds, other writers may not.
  private static func timestamp(_ text: String) -> Date? {
    (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text))
      ?? (try? Date.ISO8601FormatStyle().parse(text))
  }

  /// Decodes the body of `list_partner_notices`. A notice of a kind this build does not know is left out, so a
  /// newer server never makes the app show the wrong sentence or lose the notices it does understand. Anything
  /// else that breaks the contract fails the whole list.
  static func decodeList(from data: Data) throws -> [PartnerNotice] {
    try JSONDecoder().decode([Lenient].self, from: data).compactMap(\.notice)
  }

  private struct Lenient: Decodable {
    let notice: PartnerNotice?

    init(from decoder: any Decoder) throws {
      let raw = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .kind)
      notice = Kind(rawValue: raw) == nil ? nil : try PartnerNotice(from: decoder)
    }
  }

  /// What Home shows: one card at a time, the newest first (FL-09 step 11a).
  static func newestFirst(_ notices: [PartnerNotice]) -> [PartnerNotice] {
    notices.sorted {
      $0.occurredAt == $1.occurredAt
        ? $0.id.uuidString < $1.id.uuidString : $0.occurredAt > $1.occurredAt
    }
  }
}

/// PA-7 · P9-PartnerBack / P1-AskedBack (`rpc/pending_partner_back`): an open "be my partner too" request between
/// me and someone I support (outgoing) or someone who supports me (incoming). The other person's display name and
/// times only; never a module, level or app (PR-1).
nonisolated struct PartnerBackRequest: Sendable, Hashable, Identifiable {
  nonisolated enum Direction: String, Sendable, Hashable, Decodable {
    /// Someone who supports me asks me to support them too (I answer: Accept / Decline).
    case incoming
    /// I asked the person I support to be my partner too (I can cancel).
    case outgoing
  }

  var id: UUID
  var direction: Direction
  /// incoming: who asked; outgoing: who was asked.
  var displayName: String
  var createdAt: Date
  var expiresAt: Date
}

/// M7: lifecycle of the user's own "Ask partner" weakening request.
nonisolated enum OutgoingRequestStatus: String, Sendable, Codable, Hashable {
  case pending, approved, denied, expired, withdrawn
}
