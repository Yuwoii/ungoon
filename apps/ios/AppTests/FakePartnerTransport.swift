import Foundation

@testable import Ungoon

/// Build 6 test double for `PartnerTransport`: plays recorded JSON (`AppTests/Fixtures/live/*.json`, shaped by the
/// `api/openapi.yaml` schemas) per route and records every call, so `LivePartnerServiceTests` can check the request
/// shape and `OutboundPayloadPrivacyTests` every body the live service would send.
///
/// Routes: `invoke:<function>`, `rpc:<name>`, `<METHOD>:<table>` (e.g. `GET:profiles`). A route answers its
/// scripted responses in order and then keeps repeating the last one it gave; an unscripted route answers `500`.
final class FakePartnerTransport: PartnerTransport {
  struct Call: Equatable {
    var route: String
    var query: [QueryParam] = []
    var body: Data?
    var prefer: String?

    /// The body as a JSON object (nil when there is none or it is not an object).
    var json: [String: Any]? {
      body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }

    /// The body as text (the live encoder sorts keys, so it can be compared as a string).
    var text: String { body.map { String(decoding: $0, as: UTF8.self) } ?? "" }

    func param(_ name: String) -> String? { query.first { $0.name == name }?.value }
  }

  var currentSession: TransportSession?
  /// What `signInWithApple` returns (and stores as the session). An Apple account, like the live build.
  var signInResult: Result<TransportSession, TransportError> = .success(
    TransportSession(userID: LiveFixture.me, isAppleUser: true))
  /// The next call fails with this transport error, once.
  var failNext: TransportError?
  private var responses: [String: [(Int, Data)]] = [:]
  /// The last answer each route gave (repeated once its queue is empty).
  private var played: [String: (Int, Data)] = [:]
  private(set) var calls: [Call] = []
  private(set) var signIns: [(idToken: String, nonce: String)] = []
  private(set) var signOuts = 0

  /// `appleUser`: the session has an `apple` identity (true models the live build, which is Sign in with Apple
  /// only; false models a local email test account).
  init(signedIn: Bool = true, appleUser: Bool = true) {
    currentSession =
      signedIn ? TransportSession(userID: LiveFixture.me, isAppleUser: appleUser) : nil
  }

  /// Scripts a route. `body` is raw JSON text.
  func answer(_ route: String, _ status: Int, _ body: String) {
    responses[route, default: []].append((status, Data(body.utf8)))
  }

  /// Scripts a `200` answer.
  func answer(_ route: String, _ body: String) { answer(route, 200, body) }

  /// Scripts a route with a fixture file.
  func answer(_ route: String, _ status: Int = 200, fixture name: String) throws {
    responses[route, default: []].append((status, try LiveFixture.data(name)))
  }

  func calls(_ route: String) -> [Call] { calls.filter { $0.route == route } }

  private func play(_ call: Call) throws(TransportError) -> (Int, Data) {
    calls.append(call)
    if let error = failNext {
      failNext = nil
      throw error
    }
    if var queue = responses[call.route], !queue.isEmpty {
      let next = queue.removeFirst()
      responses[call.route] = queue
      played[call.route] = next
      return next
    }
    return played[call.route] ?? (500, Data(#"{"error":"internal"}"#.utf8))
  }

  // MARK: PartnerTransport

  func invoke(function: String, body: Data) async throws(TransportError) -> (Int, Data) {
    try play(Call(route: "invoke:\(function)", body: body))
  }

  func rpc(_ name: String, params: Data) async throws(TransportError) -> (Int, Data) {
    try play(Call(route: "rpc:\(name)", body: params))
  }

  func rest(
    _ method: TransportMethod, path: String, query: [QueryParam], body: Data?, prefer: String?
  ) async throws(TransportError) -> (Int, Data) {
    try play(Call(route: "\(method.rawValue):\(path)", query: query, body: body, prefer: prefer))
  }

  func session() async -> TransportSession? { currentSession }

  func signInWithApple(idToken: String, nonce: String) async throws(TransportError)
    -> TransportSession
  {
    signIns.append((idToken, nonce))
    let session = try signInResult.get()
    currentSession = session
    return session
  }

  func signOut() async {
    signOuts += 1
    currentSession = nil
  }
}

/// Sign in with Apple stand-in.
final class FakeAppleSignIn: AppleIDTokenProviding {
  var result: Result<AppleIDCredential, TransportError> = .success(
    AppleIDCredential(
      idToken: "header.payload.signature", rawNonce: "raw-nonce", givenName: "Sam",
      authorizationCode: "apple-auth-code"))
  private(set) var requests = 0

  func requestCredential() async throws(TransportError) -> AppleIDCredential {
    requests += 1
    return try result.get()
  }
}

/// Fixture ids and loading (`AppTests/Fixtures/live/`, found next to this file like `HelplineTests.repoFile`).
enum LiveFixture {
  static let me = UUID(uuidString: "5d0f7a52-8a3e-4f0e-b7a4-2a9c3e1d6b11")!
  static let partner = UUID(uuidString: "9c8b7a65-4321-4fed-8cba-0987654321fe")!
  static let friend = UUID(uuidString: "2f3e4d5c-6b7a-4980-a1b2-c3d4e5f60718")!
  static let friendPairing = UUID(uuidString: "3b2a1c0d-9e8f-4a7b-8c6d-5e4f3a2b1c0d")!
  static let myPairing = UUID(uuidString: "7a1e2b3c-4d5e-4f60-8a71-92b3c4d5e6f7")!

  static func data(_ name: String) throws -> Data {
    let source = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
    return try Data(
      contentsOf: source.deletingLastPathComponent().appending(path: "Fixtures/live/\(name).json"))
  }

  /// 2026-12-10T09:00:00Z.
  static let now = Date(timeIntervalSince1970: 1_796_893_200)

  static func date(_ text: String) -> Date { LiveWire.date(text)! }
}
