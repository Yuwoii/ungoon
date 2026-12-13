#if UNGOON_LIVE_BACKEND  // device spec only: the Simulator build has no Supabase package
import Foundation
import Supabase

/// Build 6: the real `PartnerTransport` (supabase-swift, pinned exact 2.55.8 in `project.screentime.yml`; Mac only,
/// excluded from the Linux type-check). A dumb forwarder: no mapping, no retries, no logging of bodies. All contract
/// logic is in `LivePartnerService`.
///
/// - Auth (`client.auth`): native Sign in with Apple (`signInWithIdToken`), the session with automatic refresh,
///   sign-out. The session lives in the library's Keychain storage under this app's own service name, with no
///   access group: the default group is the app's application identifier, so the extensions (shield, monitor,
///   report) never see it (03 Tech Architecture §8.1).
/// - Data calls: plain `URLSession` requests to `<project>/functions/v1/…` and `<project>/rest/v1/…` with the anon
///   key and the session's access token, so every status code and error body reaches the service unchanged
///   (supabase-swift's builders throw on non-2xx and decode for us; the service needs the raw answer).
///
/// PRIVACY (brief D7): no field is added to any body; the ephemeral session keeps no cookies or cache.
nonisolated final class SupabasePartnerTransport: PartnerTransport {
  private let config: LiveBackendConfig
  private let client: SupabaseClient
  private let http: URLSession

  /// Keychain service of the session (app only).
  static let keychainService = "ch.phish.ungoon.auth"

  init(config: LiveBackendConfig) {
    self.config = config
    http = URLSession(configuration: .ephemeral)
    client = SupabaseClient(
      supabaseURL: config.project,  // privacy-ok: the backend's own address
      supabaseKey: config.anonKey,
      options: SupabaseClientOptions(
        auth: .init(
          storage: KeychainLocalStorage(service: Self.keychainService, accessGroup: nil),
          emitLocalSessionAsInitialSession: true)))
  }

  // MARK: Data calls

  func invoke(function: String, body: Data) async throws(TransportError) -> (Int, Data) {
    try await send("POST", "functions/v1/\(function)", query: [], body: body, prefer: nil)
  }

  func rpc(_ name: String, params: Data) async throws(TransportError) -> (Int, Data) {
    try await send("POST", "rest/v1/rpc/\(name)", query: [], body: params, prefer: nil)
  }

  func rest(
    _ method: TransportMethod, path: String, query: [QueryParam], body: Data?, prefer: String?
  ) async throws(TransportError) -> (Int, Data) {
    try await send(method.rawValue, "rest/v1/\(path)", query: query, body: body, prefer: prefer)
  }

  // MARK: Auth

  func session() async -> TransportSession? {
    do {
      return Self.transportSession(try await client.auth.session.user)
    } catch {
      // Offline with an expired access token: still signed in (the refresh happens on the next call).
      return client.auth.currentSession.map { Self.transportSession($0.user) }
    }
  }

  /// The account id, and whether the user has an Apple identity (decided on the device, no network call).
  private static func transportSession(_ user: User) -> TransportSession {
    TransportSession(
      userID: user.id,
      isAppleUser: user.identities?.contains { $0.provider == "apple" } ?? false)
  }

  func signInWithApple(idToken: String, nonce: String) async throws(TransportError)
    -> TransportSession
  {
    do {
      let session = try await client.auth.signInWithIdToken(
        credentials: OpenIDConnectCredentials(provider: .apple, idToken: idToken, nonce: nonce))
      return Self.transportSession(session.user)
    } catch let error as URLError {
      throw TransportError.from(urlErrorCode: error.code)
    } catch {
      throw .failed
    }
  }

  func signOut() async {
    try? await client.auth.signOut(scope: .local)
  }

  // MARK: HTTP

  private func accessToken() async throws(TransportError) -> String {
    do {
      return try await client.auth.session.accessToken
    } catch let error as URLError {
      throw TransportError.from(urlErrorCode: error.code)
    } catch {
      throw .notSignedIn
    }
  }

  private func send(
    _ method: String, _ path: String, query: [QueryParam], body: Data?, prefer: String?
  ) async throws(TransportError) -> (Int, Data) {
    let token = try await accessToken()
    let base = config.project.appending(path: path)  // privacy-ok: the backend's own address
    let components = URLComponents(url: base, resolvingAgainstBaseURL: false)  // privacy-ok: same
    guard var parts = components else { throw .failed }
    if !query.isEmpty {
      let items = query.map { URLQueryItem(name: $0.name, value: $0.value) }  // privacy-ok: filters
      parts.queryItems = items
    }
    guard let target = parts.url else { throw .failed }  // privacy-ok: same
    var request = URLRequest(url: target)  // privacy-ok: same
    request.httpMethod = method
    request.setValue(config.anonKey, forHTTPHeaderField: "apikey")
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = body
    }
    if let prefer { request.setValue(prefer, forHTTPHeaderField: "Prefer") }
    do {
      let (data, response) = try await http.data(for: request)
      guard let answer = response as? HTTPURLResponse else { throw TransportError.failed }
      return (answer.statusCode, data)
    } catch let error as URLError {
      throw TransportError.from(urlErrorCode: error.code)
    } catch {
      throw .failed
    }
  }
}
#endif
