import Foundation

/// Build 6 transport seam (docs/archive/PLAN-BUILD6-NUC.md "a transport seam"): the five calls `LivePartnerService` needs
/// from Supabase, and nothing else. The real one (`SupabasePartnerTransport`, supabase-swift, Mac only) forwards
/// them without any logic; tests use `FakePartnerTransport`, which plays recorded JSON. All mapping from the
/// contract (`api/openapi.yaml`) to `PartnerModels` and `PartnerError` lives in `LivePartnerService`, so it is
/// type-checked and tested on Linux.
///
/// Every call returns the HTTP status and the raw body, whatever the status: the service maps error bodies itself.
/// A call throws only when there is no answer at all (`TransportError`).
///
/// PRIVACY (brief D7): bodies are built by `LivePartnerService` from typed UngoonCore payloads or the small
/// control bodies in `LiveWire`; the transport never adds a field.
protocol PartnerTransport: Sendable {
  /// `POST /functions/v1/<function>` with a JSON body.
  func invoke(function: String, body: Data) async throws(TransportError) -> (Int, Data)
  /// `POST /rest/v1/rpc/<name>` with the JSON parameters.
  func rpc(_ name: String, params: Data) async throws(TransportError) -> (Int, Data)
  /// A PostgREST table call: `<method> /rest/v1/<path>?<query>` with an optional JSON body and an optional
  /// `Prefer` header (`resolution=merge-duplicates` for the `device_tokens` upsert).
  func rest(
    _ method: TransportMethod, path: String, query: [QueryParam], body: Data?, prefer: String?
  ) async throws(TransportError) -> (Int, Data)
  /// The stored session (Keychain), refreshed if needed; nil when signed out.
  func session() async -> TransportSession?
  /// Native Sign in with Apple: the ID token from Apple and the raw nonce whose SHA-256 Apple saw.
  func signInWithApple(idToken: String, nonce: String) async throws(TransportError)
    -> TransportSession
  /// Ends the session on this device (local scope). Never fails: a stale session is dropped either way.
  func signOut() async
}

/// The HTTP methods the contract uses on PostgREST tables.
nonisolated enum TransportMethod: String, Sendable, Hashable {
  case get = "GET"
  case post = "POST"
  case patch = "PATCH"
  case delete = "DELETE"
}

/// One PostgREST query parameter (`select`, a filter such as `id=eq.<uuid>`, `order`, `limit`), in order.
nonisolated struct QueryParam: Sendable, Hashable {
  var name: String
  var value: String
}

/// The signed-in Supabase user, as far as the service needs it: the account id and whether it signed in with Apple
/// (never the JWT, never the Apple user id).
nonisolated struct TransportSession: Sendable, Hashable {
  var userID: UUID
  /// The account has an `apple` identity (`user.identities`), read from the session on the device. Live builds are
  /// Sign in with Apple only, so this is true there; local email test accounts have false and skip the Apple sheet
  /// and `revoke-apple` at "Delete account".
  var isAppleUser: Bool = false
}

/// The transport got no HTTP answer.
nonisolated enum TransportError: Error, Sendable, Equatable {
  /// No connection, a timeout, or the host could not be reached.
  case offline
  /// No session (signed out, or the refresh token was revoked).
  case notSignedIn
  /// The user closed the Sign in with Apple sheet.
  case cancelled
  /// Anything else (bad response, sign-in refused by the server).
  case failed
}

extension TransportError {
  /// P3-Offline vs P3-Error (build 8): only a missing connection is "offline". Build 7 mapped every `URLError` to
  /// offline, so P3 said "You're offline" for any failure. Anything else (TLS, a bad URL, a cancelled task, a bad
  /// server response) is `.failed`.
  static func from(urlErrorCode code: URLError.Code) -> TransportError {
    switch code {
    case .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost,
      .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff:
      .offline
    default:
      .failed
    }
  }
}
