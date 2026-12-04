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
  case server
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

nonisolated enum FriendSharing: Sendable, Hashable {
  case perModule([FriendModuleState])
  /// P5-OverallOnly (T3 toggle on the friend's phone).
  case overallOnly(isProtected: Bool, modulesOn: Int, bestStreak: Int)
}

/// P6: what the partner is asked.
nonisolated enum PartnerRequestKind: Sendable, Hashable {
  case unlock(minutes: Int, reason: UnlockPresetReason?)
  case weakening(from: Level, to: Level)
}

nonisolated struct PartnerRequest: Sendable, Hashable, Identifiable {
  var id: UUID
  var requesterName: String
  var slot: ModuleSlot
  var kind: PartnerRequestKind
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
  var sosSessions30Days: Int
}

/// P7 feed item kinds (TA-1, TA-3, TA-4, TA-6, TA-7, SO-4, PA-5).
nonisolated enum PartnerAlertKind: Sendable, Hashable {
  case revoked
  case silent(hours: Int)
  case backOnline
  case restored
  case weakened(slot: ModuleSlot, from: Level, to: Level)
  case weakeningStarted(slot: ModuleSlot, from: Level, to: Level, appliesAt: Date)
  case sos
  /// PA-5 (owner decision 2026-12-04): the friend ended the pairing. A tamper-style alert like `revoked`: the name
  /// and the time, no module, no level, nothing else.
  case unpaired
}

nonisolated struct PartnerAlert: Sendable, Hashable, Identifiable {
  var id: UUID
  var friendName: String
  var kind: PartnerAlertKind
  var at: Date
}

/// M7: lifecycle of the user's own "Ask partner" weakening request.
nonisolated enum OutgoingRequestStatus: String, Sendable, Codable, Hashable {
  case pending, approved, denied, expired, withdrawn
}
