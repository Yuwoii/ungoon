import Foundation
import UngoonCore

/// The contract's response rows and control bodies (`api/openapi.yaml`), decoded and encoded by
/// `LivePartnerService` only. Responses are decoded with snake_case → camelCase and Postgres `date-time` strings
/// (fractional seconds and `+00:00` offsets included).
///
/// PRIVACY (brief D7): request bodies are the UngoonCore payloads (`OutboundPayloadKeys.allowlist`) or the control
/// bodies below, whose keys are listed in `controlKeys`; `OutboundPayloadPrivacyTests` checks every live request
/// body against both lists. No body carries an app, site, domain, token or free text other than the display name,
/// the invite code, and Apple's one-time authorization code for `revoke-apple` (opaque, from Apple, never typed by
/// the user and never stored).
nonisolated enum LiveWire {
  /// Keys of the control bodies (pairing, answers, profile, RPC parameters). Display name and invite code are the
  /// only free text (PR-2); the one other opaque value is Apple's one-time authorization code for `revoke-apple`
  /// (`authorization_code`, from Apple, never typed by the user and never stored).
  static let controlKeys: Set<String> = [
    "action", "code", "partnership_id", "request_id", "decision", "granted_minutes", "p_user",
    "p_limit", "p_id", "p_request_id",
    "id", "display_name", "discreet_notifications",
    // PA-8: `per_module` / `overall`. Says whether kinds are shown, never which ones.
    "partner_view",
    // `register_device_token` / `unregister_device_token` (§8.3): the APNs address of this install, never a
    // Screen Time token.
    "p_device_id", "p_apns_token", "p_apns_env",
    // Build 8: `publish_module_states` (`p_modules`, elements are `ModuleStatePayload`) and `pairing`
    // `respond_back` (`accept`).
    "p_modules", "accept",
    // R2-2: `publish_streak_counts` (`p_counts`, elements are `StreakCountPayload`).
    "p_counts",
    // `revoke-apple` (guideline 5.1.1(v)): Apple's one-time code from the Delete account sheet, never stored.
    "authorization_code",
  ]

  // MARK: Coding

  static func encoder() -> JSONEncoder {
    let encoder = OutboundPayloadKeys.encoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    return encoder
  }

  static func decoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    decoder.dateDecodingStrategy = .custom { decoder in
      let container = try decoder.singleValueContainer()
      let text = try container.decode(String.self)
      guard let date = LiveWire.date(text) else {
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "not a date-time")
      }
      return date
    }
    return decoder
  }

  /// The contract's `Timestamp`: Postgres sends fractional seconds and `+00:00`, other writers may not.
  static func date(_ text: String) -> Date? {
    (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text))
      ?? (try? Date.ISO8601FormatStyle().parse(text))
  }

  /// `module_kind` + `module_slot` back to the app's slot; nil for a combination the app does not have.
  static func slot(kind: ModuleKind?, number: Int?) -> ModuleSlot? {
    guard let kind else { return nil }
    let number = number ?? 0
    return ModuleSlot.allCases.first {
      WireModule($0).kind == kind && WireModule($0).number == number
    }
  }

  static func id(_ value: UUID) -> String { value.uuidString.lowercased() }

  // MARK: Control bodies (requests)

  /// `POST /functions/v1/pairing` (`PairingCreateInvite` / `PairingAccept` / `PairingLookupRequest` /
  /// `PairingEnd`).
  /// Build 8 (PA-7): `PairingRequestBack` / `PairingRespondBack` / `PairingCancelBack` too.
  struct Pairing: Encodable {
    var action: String
    var code: String?
    var partnershipId: String?
    var requestId: String?
    var accept: Bool?

    static let createInvite = Pairing(action: "create_invite")
    static func accept(_ code: String) -> Pairing { Pairing(action: "accept", code: code) }
    static func lookup(_ code: String) -> Pairing { Pairing(action: "lookup", code: code) }
    static func end(_ id: UUID) -> Pairing {
      Pairing(action: "end", partnershipId: LiveWire.id(id))
    }
    static func requestBack(_ partnership: UUID) -> Pairing {
      Pairing(action: "request_back", partnershipId: LiveWire.id(partnership))
    }
    static func respondBack(_ request: UUID, accept: Bool) -> Pairing {
      Pairing(action: "respond_back", requestId: LiveWire.id(request), accept: accept)
    }
    static func cancelBack(_ request: UUID) -> Pairing {
      Pairing(action: "cancel_back", requestId: LiveWire.id(request))
    }
  }

  /// `publish_module_states` parameter `p_modules` (PA-4, build 8): the whole set, typed payloads only.
  struct ModuleStatesParams: Encodable {
    var pModules: [ModuleStatePayload]
  }

  /// `publish_streak_counts` parameter `p_counts` (R2-2, ST-3): the whole set, typed payloads only.
  struct StreakCountsParams: Encodable {
    var pCounts: [StreakCountPayload]
  }

  /// `POST /functions/v1/unlock-respond` (`UnlockRespond`).
  struct Respond: Encodable {
    var requestId: String
    var decision: String
    var grantedMinutes: Int?
  }

  /// `POST /rest/v1/profiles` (`ProfileCreate`).
  struct ProfileCreate: Encodable {
    var id: String
    var displayName: String
    var discreetNotifications: Bool?
  }

  /// `PATCH /rest/v1/profiles` (`ProfileUpdate`).
  struct ProfileUpdate: Encodable {
    var displayName: String?
    var discreetNotifications: Bool?
    var partnerView: PartnerView?
  }

  /// RPC parameters `p_user` (+ `p_limit`).
  struct UserParams: Encodable {
    var pUser: String
    var pLimit: Int?
  }

  /// `register_device_token` parameters (§8.3).
  struct DeviceTokenParams: Encodable {
    var pDeviceId: String
    var pApnsToken: String
    var pApnsEnv: String
  }

  /// `unregister_device_token` parameter `p_device_id`.
  struct DeviceIDParams: Encodable {
    var pDeviceId: String
  }

  /// `withdraw_request` parameter `p_request_id` (S9-Waiting, M2-RequestSent "Withdraw").
  struct WithdrawParams: Encodable {
    var pRequestId: String
  }

  /// `dismiss_partner_notice` parameter `p_id`.
  struct NoticeParams: Encodable {
    var pId: String
  }

  /// `{}`: RPCs without parameters and the hard-moment message (`SosCreate`, `module_kind` left out).
  struct Empty: Encodable {}

  /// `revoke-apple` body: `{"authorization_code": …}` (single use, 5 minutes).
  struct RevokeApple: Encodable {
    var authorizationCode: String
  }

  /// `revoke-apple` 200 answer: `{"revoked": true}`.
  struct RevokeAppleResult: Decodable {
    var revoked: Bool
  }

  // MARK: Rows (responses)

  /// `{error, field}` from the Edge Functions, or a PostgREST error object (`message: UG_NOT_FOUND`).
  struct ErrorBody: Decodable {
    var error: String?
    var message: String?
    /// `429 rate_limited` from `pairing` `lookup` (`PairingRateLimited`); null for the global brake.
    var retryAt: Date?
  }

  /// `pairing` `lookup` → `PairingLookup` (P4-Confirm): the inviter's display name only, never an id.
  struct PairingLookup: Decodable {
    var status: String
    var displayName: String
    var expiresAt: Date
  }

  /// `withdraw_request` → `{ok, id, request_kind, status: cancelled, partner_push_withdrawn}`.
  struct Withdrawn: Decodable {
    var ok: Bool
    var id: UUID
    var status: String
  }

  struct ProfileRow: Decodable {
    var id: UUID
    var displayName: String
  }

  struct PartnershipRow: Decodable {
    var id: UUID
    var requesterId: UUID
    var partnerId: UUID?
    var status: String
    var mutual: Bool
    var createdAt: Date
    var acceptedAt: Date?
    var inviteExpiresAt: Date?
  }

  struct InviteCreated: Decodable {
    var inviteCode: String
    var expiresAt: Date
  }

  struct Accepted: Decodable {
    var partnershipId: UUID
    var mutual: Bool
  }

  struct OverviewRow: Decodable {
    var partnershipId: UUID
    var userId: UUID
    var displayName: String
    var mutual: Bool
    var acceptedAt: Date
    var lastCheckInAt: Date?
    var heartbeatThresholdHours: Int
    var silent: Bool
    var partnerView: String?
    var lastSosAt: Date?
    /// `sos_count_30d` (P5 "Hard moments {n}").
    var sosCount30d: Int?

    private enum CodingKeys: String, CodingKey {
      case partnershipId, userId, displayName, mutual, acceptedAt, lastCheckInAt,
        heartbeatThresholdHours, silent, partnerView, lastSosAt
    }

    /// Any key, to find `sos_count_30d`: the snake-case conversion of `30d` differs between Foundation versions
    /// (`30d` or `30D`).
    private struct AnyKey: CodingKey {
      var stringValue: String
      var intValue: Int? { nil }
      init(stringValue: String) { self.stringValue = stringValue }
      init?(intValue: Int) { nil }
    }

    init(from decoder: any Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      partnershipId = try c.decode(UUID.self, forKey: .partnershipId)
      userId = try c.decode(UUID.self, forKey: .userId)
      displayName = try c.decode(String.self, forKey: .displayName)
      mutual = try c.decode(Bool.self, forKey: .mutual)
      acceptedAt = try c.decode(Date.self, forKey: .acceptedAt)
      lastCheckInAt = try c.decodeIfPresent(Date.self, forKey: .lastCheckInAt)
      heartbeatThresholdHours = try c.decode(Int.self, forKey: .heartbeatThresholdHours)
      silent = try c.decode(Bool.self, forKey: .silent)
      partnerView = try c.decodeIfPresent(String.self, forKey: .partnerView)
      lastSosAt = try c.decodeIfPresent(Date.self, forKey: .lastSosAt)
      let any = try decoder.container(keyedBy: AnyKey.self)
      let key = any.allKeys.first { $0.stringValue.lowercased().hasPrefix("soscount30") }
      sosCount30d = try key.flatMap { try any.decodeIfPresent(Int.self, forKey: $0) }
    }
  }

  struct ModuleRow: Decodable {
    var moduleKind: ModuleKind?
    var moduleSlot: Int?
    var enabled: Bool?
    var level: Level?
    var lockUntil: Date?
    var currentStreak: Int?
    var bestStreak: Int?
    var modulesOn: Int
  }

  struct TamperRow: Decodable {
    var id: UUID
    var kind: String
    var moduleKind: ModuleKind?
    var moduleSlot: Int?
    var weakenChange: String?
    var levelFrom: Level?
    var levelTo: Level?
    var effectiveAt: Date?
    var detectedAt: Date
    var resolvedAt: Date?
  }

  struct CountRow: Decodable {
    var moduleKind: ModuleKind?
    var windowDays: Int
    var requested: Int
    var approved: Int
    var denied: Int
  }

  /// `my_partner_sharing` (PA-8): my own view and the kinds the server has of this pairing.
  struct SharingRow: Decodable {
    var partnerView: PartnerView
    var publishedKinds: [ModuleKind]
    var earlierKinds: [ModuleKind]
  }

  struct UnlockRequestRow: Decodable {
    var id: UUID
    /// Who asked (P9 "To answer" maps it to the friend's name); optional because not every select includes it.
    var requesterId: UUID?
    var requestKind: String
    /// Null in `partner_requests` when the friend does not share module kinds (PA-8); always set on my own rows.
    var moduleKind: ModuleKind?
    var moduleSlot: Int?
    var level: Level?
    var requestedMinutes: Int?
    var weakenChange: String?
    var levelTo: Level?
    var reasonCode: UnlockPresetReason?
    var status: String
    var grantedMinutes: Int?
    var createdAt: Date
    var expiresAt: Date
    var respondedAt: Date?
  }

  /// `pending_partner_back` → `PartnerBackRequest` (PA-7).
  struct PartnerBackRow: Decodable {
    var requestId: UUID
    var direction: PartnerBackRequest.Direction
    var displayName: String
    var createdAt: Date
    var expiresAt: Date
  }

  /// `pairing` `request_back` → `PartnerBackRequested`.
  struct PartnerBackCreated: Decodable {
    var requestId: UUID
    var created: Bool
    var expiresAt: Date
  }

  struct UnlockCreated: Decodable {
    var request: UnlockRequestRow
  }

  struct StatusRow: Decodable {
    var id: UUID
    var status: String
  }

  struct IDRow: Decodable {
    var id: UUID
  }
}
