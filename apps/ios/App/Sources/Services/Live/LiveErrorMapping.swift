import Foundation
import UngoonCore

/// HTTP status + error body (`api/openapi.yaml` `Error`, or a PostgREST error object) → `PartnerError`.
/// Raw codes never reach the UI (wireframes §2.1); `PartnerErrorText` turns the result into copy.
nonisolated enum LiveErrorMapping {
  /// Which call failed: the same code means different things on different screens.
  enum Context: Sendable {
    case general
    /// `pairing` `lookup` / `accept` (P4).
    case accept
    /// `pairing` `create_invite` / `end`.
    case pairing
    /// `unlock-respond` (P6): a request that is gone was answered, withdrawn or expired.
    case answer
    /// `unlock-request` (S8, M7).
    case request
    /// `sos` (X5).
    case sos
    /// `pairing` `request_back` (PA-7): `already_has_partner` means I have a partner of my own.
    case requestBack
    /// `pairing` `respond_back` (PA-7): `already_has_partner` means the asker got a partner meanwhile.
    case respondBack
  }

  /// When a 429 carries no `retry_at` (only `pairing` `lookup` sends one, and it is null for the global brake), the
  /// client uses the documented windows (*Proposed* numbers): 10 min between requests and hard-moment messages,
  /// 24 h for the daily request limit, 1 h for the invite-code brake.
  static let tooSoonSeconds: TimeInterval = 10 * 60
  static let dailyLimitSeconds: TimeInterval = 24 * 3600
  static let codeBrakeSeconds: TimeInterval = 3600

  /// `inviterName`: the name `lookup` returned for the code, for P4-AlreadyPaired after an `accept`.
  static func map(
    status: Int, body: Data, now: Date, context: Context, inviterName: String = ""
  ) -> PartnerError {
    let decoded = try? LiveWire.decoder().decode(LiveWire.ErrorBody.self, from: body)
    let code = decoded?.error ?? ""
    switch status {
    case 401:
      return .notSignedIn
    case 403:
      // `unverified_account` (lookup, accept): only a confirmed account may try codes (PA-2).
      return .notSignedIn
    case 404:
      switch context {
      case .accept: return .invalidCode
      case .answer, .respondBack: return .requestClosed
      default: return .notFound
      }
    case 409:
      switch code {
      case "self_pairing": return .ownInvite
      case "inviter_has_partner": return .alreadyPaired(name: inviterName)
      case "partner_limit": return .partnerCap
      case "not_pending": return .requestClosed
      case "profile_required": return .notSignedIn
      case "already_mutual": return .alreadyMutual
      case "already_has_partner":
        switch context {
        case .requestBack: return .ownPartnerExists
        case .respondBack: return .alreadyPaired(name: inviterName)
        default: return .server
        }
      default: return .server
      }
    case 410:
      return .requestClosed
    case 429:
      if let retryAt = decoded?.retryAt { return .rateLimited(retryAt: retryAt) }
      let wait: TimeInterval =
        switch code {
        case "daily_limit": dailyLimitSeconds
        case "too_soon": tooSoonSeconds
        default: context == .sos ? tooSoonSeconds : codeBrakeSeconds
        }
      return .rateLimited(retryAt: now.addingTimeInterval(wait))
    case 400:
      // The RPCs raise `UG_*` codes (PostgREST 400, SQLSTATE P0001, `message`).
      switch decoded?.message {
      case "UG_NOT_FOUND": return .notFound
      case "UG_NAME_NOT_ALLOWED": return .nameNotAllowed
      // `withdraw_request`: answered, expired or already cancelled.
      case "UG_NOT_PENDING": return .requestClosed
      case "UG_AUTH_REQUIRED", "UG_PROFILE_REQUIRED": return .notSignedIn
      default: return .server
      }
    default:
      return .server
    }
  }

  /// Squads K4: the `squad` Edge Function (`{error}` bodies) and the squad RPCs (PostgREST 400 with a `UG_*`
  /// `message`) → `SquadError`. `join`: a 404 is the one generic `invalid_code` (D13).
  static func mapSquad(status: Int, body: Data, now: Date, join: Bool = false) -> SquadError {
    let decoded = try? LiveWire.decoder().decode(LiveWire.ErrorBody.self, from: body)
    let code = decoded?.error ?? ""
    switch status {
    case 401, 403:
      // `auth_required`, `unverified_account` (only a confirmed account may create or join, ON-5).
      return .notSignedIn
    case 404:
      return join || code == "invalid_code" ? .invalidCode : .notInSquad
    case 409:
      switch code {
      case "already_in_squad", "in_squad": return .alreadyInSquad
      case "squad_full": return .squadFull
      case "invite_limit": return .inviteLimit
      case "profile_required": return .notSignedIn
      default: return .server
      }
    case 429:
      if code == "daily_limit" { return .cheerLimit }
      return .rateLimited(retryAt: decoded?.retryAt ?? now.addingTimeInterval(codeBrakeSeconds))
    case 400:
      if code == "invalid_week" { return .invalidWeek }
      switch decoded?.message {
      case "UG_NOT_FOUND": return .notInSquad
      case "UG_AUTH_REQUIRED", "UG_PROFILE_REQUIRED": return .notSignedIn
      case "UG_INVALID_WEEK": return .invalidWeek
      default: return .server
      }
    default:
      return .server
    }
  }

  static func mapSquad(_ error: TransportError) -> SquadError {
    switch error {
    case .offline: .offline
    case .notSignedIn: .notSignedIn
    case .cancelled, .failed: .server
    }
  }

  static func map(_ error: TransportError) -> PartnerError {
    switch error {
    case .offline: .offline
    case .notSignedIn: .notSignedIn
    case .cancelled: .cancelled
    case .failed: .server
    }
  }
}
