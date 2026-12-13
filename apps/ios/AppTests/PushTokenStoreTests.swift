import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// §8.3 / ON-7 (build 6 WP-C): this install's APNs token on the server (`device_tokens`). Delivery itself is
/// device-only; these pin the format, the environment, when the token is asked for, uploaded and deleted.
@MainActor
@Suite("Push token registration (§8.3, ON-7)")
struct PushTokenStoreTests {
  static let token = Data((0..<32).map { UInt8($0 * 8 + 1) })

  @Test("Token bytes → lowercase hex, two digits per byte, server pattern ^[0-9a-f]{64,200}$")
  func hexFormat() throws {
    #expect(PushTokenFormat.hex(Data([0x00, 0x0A, 0xAB, 0xFF])) == "000aabff")
    let hex = PushTokenFormat.hex(Self.token)
    #expect(hex.count == 64)
    #expect(hex == hex.lowercased())
    #expect(PushTokenFormat.isValid(hex))
    #expect(!PushTokenFormat.isValid(hex.uppercased()))
    #expect(!PushTokenFormat.isValid(String(hex.prefix(62))))
    #expect(!PushTokenFormat.isValid(String(repeating: "a", count: 202)))
    // Too short for the server's check: no registration at all.
    #expect(
      DeviceTokenRegistration(deviceID: UUID(), token: Data([1, 2, 3]), env: .sandbox) == nil)
  }

  @Test("apns_env: sandbox in DEBUG, production otherwise (TestFlight is Release → production)")
  func environmentChoice() {
    #expect(APNsEnvironment.forBuild(isDebug: true) == .sandbox)
    #expect(APNsEnvironment.forBuild(isDebug: false) == .production)
    // The Linux type-check defines DEBUG, like an Xcode Debug build.
    #expect(APNsEnvironment.current == .sandbox)
  }

  @Test("Body = DeviceTokenUpsert exactly: device_id, apns_token, apns_env and nothing else")
  func bodyShape() throws {
    let id = try #require(UUID(uuidString: "0B7C1E1A-3F7D-4C2E-9A51-6F2D8E4B1C90"))
    let registration = try #require(
      DeviceTokenRegistration(deviceID: id, token: Self.token, env: .production))
    let object = try #require(
      try JSONSerialization.jsonObject(with: registration.body()) as? [String: String])
    #expect(Set(object.keys) == ["device_id", "apns_token", "apns_env"])
    #expect(object["device_id"] == "0b7c1e1a-3f7d-4c2e-9a51-6f2d8e4b1c90")
    #expect(object["apns_token"] == PushTokenFormat.hex(Self.token))
    #expect(object["apns_env"] == "production")
    // The Codable form uses the same keys (for a transport that encodes it itself).
    let coded = try #require(
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(registration)) as? [String: Any])
    #expect(Set(coded.keys) == ["device_id", "apns_token", "apns_env"])
  }

  @Test("device_id: one stable install UUID, kept in the defaults, kept across sign-out")
  func stableInstallID() {
    let defaults = InMemoryPushTokenDefaults()
    let store = PushTokenStore(defaults: defaults)
    let first = store.deviceID
    #expect(store.deviceID == first)
    #expect(PushTokenStore(defaults: defaults).deviceID == first)
    store.noteDeleted()
    #expect(store.deviceID == first)
    #expect(PushTokenStore(defaults: InMemoryPushTokenDefaults()).deviceID != first)
  }

  @Test(
    "plan: nothing before sign-in, before ON-7 permission, or while the partner state is unknown")
  func planGates() throws {
    let store = PushTokenStore(environment: .sandbox)
    let ready = PushTokenContext(
      isSignedIn: true, permission: .allowed, isPartnerStateKnown: true, hasPushRelationship: true)
    var context = ready
    context.isSignedIn = false
    #expect(store.plan(context) == .none)
    context = ready
    context.permission = .notDetermined
    #expect(store.plan(context) == .none)
    context.permission = .denied
    #expect(store.plan(context) == .none)
    context = ready
    context.isPartnerStateKnown = false
    #expect(store.plan(context) == .none)
    context = ready
    context.hasPushRelationship = false
    #expect(store.plan(context) == .none)

    #expect(store.plan(ready) == .requestToken)
    store.noteTokenRequested()
    #expect(store.plan(ready) == .none)  // waiting for iOS
    store.receive(Self.token)
    let registration = try #require(
      DeviceTokenRegistration(deviceID: store.deviceID, token: Self.token, env: .sandbox))
    #expect(store.plan(ready) == .upload(registration))
    store.noteUploaded(registration)
    #expect(store.plan(ready) == .none)
    #expect(store.isUploaded)
    // A new token from iOS is uploaded again.
    store.receive(Data(Self.token.reversed()))
    if case .upload = store.plan(ready) {} else { Issue.record("expected an upload") }
  }

  @Test("The persisted 'uploaded' marker is a SHA-256 of token|env, never the token itself")
  func uploadedMarkerIsADigest() throws {
    let defaults = InMemoryPushTokenDefaults()
    let store = PushTokenStore(defaults: defaults, environment: .sandbox)
    let registration = try #require(
      DeviceTokenRegistration(deviceID: store.deviceID, token: Self.token, env: .sandbox))
    store.noteUploaded(registration)
    let marker = try #require(defaults.values[PushTokenStore.uploadedKey])
    #expect(marker.count == 64)
    #expect(!marker.contains(registration.apnsToken))
    #expect(
      marker
        == SafariBlockerDigest.sha256Hex(Data("\(registration.apnsToken)|sandbox".utf8)))
    #expect(!defaults.values.values.contains { $0.contains(registration.apnsToken) })
  }

  @Test("plan: no partner, no invite, no friend → the row is deleted (unpair-to-none)")
  func planDeletesWhenNoRelationshipLeft() throws {
    let store = PushTokenStore(environment: .sandbox)
    store.receive(Self.token)
    let registration = try #require(
      DeviceTokenRegistration(deviceID: store.deviceID, token: Self.token, env: .sandbox))
    store.noteUploaded(registration)
    let none = PushTokenContext(
      isSignedIn: true, permission: .allowed, isPartnerStateKnown: true, hasPushRelationship: false)
    #expect(store.plan(none) == .delete(deviceID: store.deviceID))
    store.noteDeleted()
    #expect(store.plan(none) == .none)
    #expect(!store.isUploaded)
  }

  // MARK: AppModel hook

  static func paired() async -> (Harness, FakeRemotePushRegistrar) {
    let harness = await Harness.protected()
    let registrar = FakeRemotePushRegistrar()
    harness.model.attachPush(
      tokens: PushTokenStore(environment: .production), registrar: registrar)
    return (harness, registrar)
  }

  @Test("Signed in, paired, permission given → iOS is asked once, the token is upserted once")
  func registersWhenPaired() async throws {
    let (harness, registrar) = await Self.paired()
    await harness.model.refresh()
    #expect(registrar.registerCount == 1)
    await harness.model.pushTokenReceived(Self.token)
    let row = try #require(harness.partner.deviceTokens[harness.model.pushTokens.deviceID])
    #expect(row.apnsToken == PushTokenFormat.hex(Self.token))
    #expect(row.apnsEnv == .production)
    await harness.model.refresh()
    #expect(registrar.registerCount == 1)
    #expect(harness.partner.pushTokenCalls == ["register"])
  }

  @Test("ON-7: no permission yet → no token is asked for; granting it registers")
  func waitsForPermission() async {
    let notifications = FakeNotificationPermissionClient(current: .notDetermined, answer: .allowed)
    let harness = Harness(notifications: notifications)
    let registrar = FakeRemotePushRegistrar()
    harness.model.attachPush(tokens: PushTokenStore(), registrar: registrar)
    harness.partner.account = PreviewData.alex
    harness.partner.partnerState = .paired(PreviewData.sam)
    await harness.model.refresh()
    #expect(registrar.registerCount == 0)
    await harness.model.requestNotifications()
    #expect(registrar.registerCount == 1)
  }

  @Test("Signed out → nothing is asked for or sent")
  func signedOutDoesNothing() async {
    let harness = Harness()
    let registrar = FakeRemotePushRegistrar()
    harness.model.attachPush(tokens: PushTokenStore(), registrar: registrar)
    await harness.model.refresh()
    await harness.model.pushTokenReceived(Self.token)
    #expect(registrar.registerCount == 0)
    #expect(harness.partner.pushTokenCalls.isEmpty)
  }

  @Test("Sign-out deletes the row while the session still exists")
  func signOutDeletes() async {
    let (harness, _) = await Self.paired()
    await harness.model.refresh()
    await harness.model.pushTokenReceived(Self.token)
    #expect(!harness.partner.deviceTokens.isEmpty)
    await harness.model.signOutAndForget()
    #expect(harness.partner.deviceTokens.isEmpty)
    #expect(harness.partner.pushTokenCalls == ["register", "delete"])
    #expect(!harness.model.pushTokens.isUploaded)
  }

  @Test(
    "Sign-out while offline: the phone forgets the row anyway (no session to delete it with later)")
  func signOutOffline() async {
    let (harness, _) = await Self.paired()
    await harness.model.refresh()
    await harness.model.pushTokenReceived(Self.token)
    harness.partner.isOffline = true
    await harness.model.signOutAndForget()
    #expect(!harness.model.pushTokens.isUploaded)
  }

  @Test("Unpair with nobody left (no partner, no friend) deletes the row")
  func unpairToNoneDeletes() async throws {
    let (harness, _) = await Self.paired()
    await harness.model.refresh()
    await harness.model.pushTokenReceived(Self.token)
    try await harness.model.unpair()
    #expect(harness.partner.deviceTokens.isEmpty)
    #expect(harness.partner.pushTokenCalls.last == "delete")
  }

  @Test(
    "Unpair while still supporting a friend keeps the row (their requests still need to reach me)")
  func unpairKeepsRowForFriends() async throws {
    let (harness, _) = await Self.paired()
    harness.partner.friendList = [PreviewData.friendJo]
    await harness.model.refresh()
    await harness.model.pushTokenReceived(Self.token)
    try await harness.model.unpair()
    #expect(!harness.partner.deviceTokens.isEmpty)
    #expect(harness.partner.pushTokenCalls == ["register"])
  }
}
