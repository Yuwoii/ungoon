import Foundation
import UngoonCore

// Tech Architecture §8.3 / ON-7: this install's APNs token on the server (`device_tokens`). The app never writes
// that table directly (the server refuses it): only the RPCs `rpc/register_device_token` (`p_device_id`,
// `p_apns_token`, `p_apns_env`), `rpc/unregister_device_token` (`p_device_id`) and `rpc/claim_device`
// (`p_device_id`, 204) in `api/openapi.yaml`. Pure Foundation, so it is type-checked and tested on Linux; the UIKit
// side (`registerForRemoteNotifications`, the app delegate) is `Services/Live/PushRegistration.swift`.
//
// PRIVACY (brief D7): the parameters are exactly an opaque per-install UUID, the APNs token as lowercase hex and the
// APNs environment. Nothing about the phone, the user or a module.

/// The APNs environment the token belongs to (`apns_environment` enum on the server).
nonisolated enum APNsEnvironment: String, Sendable, Codable, Hashable, CaseIterable {
  case sandbox, production

  /// Debug builds (Xcode runs on a device) get development-signed tokens: `sandbox`. Release builds, which includes
  /// the TestFlight configuration (Release + `DEBUG_TESTFLIGHT`), get production APNs.
  static func forBuild(isDebug: Bool) -> APNsEnvironment { isDebug ? .sandbox : .production }

  static var current: APNsEnvironment {
    #if DEBUG
      forBuild(isDebug: true)
    #else
      forBuild(isDebug: false)
    #endif
  }
}

/// This install's token as `rpc/register_device_token` takes it (`p_device_id`, `p_apns_token`, `p_apns_env`; the
/// live service maps the fields). `user_id` is never sent: the server takes it from the session. The `device_id` /
/// `apns_token` / `apns_env` coding keys are the stored column names, used by `body()` and the privacy tests only.
nonisolated struct DeviceTokenRegistration: Sendable, Codable, Hashable {
  var deviceID: UUID
  /// Lowercase hex, 64 to 200 characters (server check `device_tokens_apns_token_hex`).
  var apnsToken: String
  var apnsEnv: APNsEnvironment

  enum CodingKeys: String, CodingKey {
    case deviceID = "device_id"
    case apnsToken = "apns_token"
    case apnsEnv = "apns_env"
  }

  /// nil when the token bytes do not give a hex string the server accepts.
  init?(deviceID: UUID, token: Data, env: APNsEnvironment) {
    let hex = PushTokenFormat.hex(token)
    guard PushTokenFormat.isValid(hex) else { return nil }
    self.deviceID = deviceID
    apnsToken = hex
    apnsEnv = env
  }

  /// The JSON body: snake_case keys, the UUID lowercased like every other UUID the app sends.
  func body() throws -> Data {
    let object: [String: String] = [
      CodingKeys.deviceID.rawValue: deviceID.uuidString.lowercased(),
      CodingKeys.apnsToken.rawValue: apnsToken,
      CodingKeys.apnsEnv.rawValue: apnsEnv.rawValue,
    ]
    return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
  }
}

nonisolated enum PushTokenFormat {
  static let lengths = 64...200

  /// The token bytes as lowercase hex, two digits per byte.
  static func hex(_ token: Data) -> String {
    let digits = Array("0123456789abcdef".utf8)
    var out: [UInt8] = []
    out.reserveCapacity(token.count * 2)
    for byte in token {
      out.append(digits[Int(byte >> 4)])
      out.append(digits[Int(byte & 0x0F)])
    }
    return String(decoding: out, as: UTF8.self)
  }

  /// `^[0-9a-f]{64,200}$` (the server's check constraint and the OpenAPI pattern).
  static func isValid(_ hex: String) -> Bool {
    lengths.contains(hex.utf8.count)
      && hex.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
  }
}

/// Where the install ID and the "uploaded" marker live (UserDefaults in the app, a dictionary in tests).
protocol PushTokenDefaults: AnyObject {
  func string(forKey key: String) -> String?
  func setString(_ value: String?, forKey key: String)
}

extension UserDefaults: PushTokenDefaults {
  func setString(_ value: String?, forKey key: String) {
    if let value { set(value, forKey: key) } else { removeObject(forKey: key) }
  }
}

final class InMemoryPushTokenDefaults: PushTokenDefaults {
  private(set) var values: [String: String] = [:]
  init(_ values: [String: String] = [:]) { self.values = values }
  func string(forKey key: String) -> String? { values[key] }
  func setString(_ value: String?, forKey key: String) { values[key] = value }
}

/// Asks iOS for this install's APNs token (`UIApplication.registerForRemoteNotifications`). The token arrives
/// later, through the app delegate, at `AppModel.pushTokenReceived(_:)`.
protocol RemotePushRegistrar: AnyObject {
  func register()
}

/// Previews, tests and the Linux type-check: never asks iOS.
final class FakeRemotePushRegistrar: RemotePushRegistrar {
  private(set) var registerCount = 0
  func register() { registerCount += 1 }
}

/// What the app should do about the server's copy of the token right now (`PushTokenStore.plan`).
nonisolated enum PushTokenAction: Sendable, Equatable {
  case none
  /// Ask iOS for the token (once per process; iOS may hand out a new one after a restore or reinstall).
  case requestToken
  case upload(DeviceTokenRegistration)
  /// Remove this install's row (`device_id=eq.<uuid>`).
  case delete(deviceID: UUID)
}

/// The inputs `plan` needs from `AppModel`.
nonisolated struct PushTokenContext: Sendable, Equatable {
  var isSignedIn: Bool
  var permission: NotificationPermission
  /// False after an offline launch: "no partner" may only mean "not loaded yet", so nothing is deleted.
  var isPartnerStateKnown: Bool
  /// A partner, an open invite (`partner_paired` goes to the inviter) or at least one friend I support.
  var hasPushRelationship: Bool
}

/// The pure state behind token registration: the stable install ID, the last token iOS gave this process, and
/// whether a row is (believed to be) on the server.
final class PushTokenStore {
  static let deviceIDKey = "push.deviceID"
  /// SHA-256 (hex) of `<token hex>|<env>` of the last successful registration; nil once the row was deleted (or
  /// never written). Only a digest: the APNs token itself is never stored on the phone.
  static let uploadedKey = "push.uploaded"

  private let defaults: any PushTokenDefaults
  let environment: APNsEnvironment
  /// The last token iOS gave this process (never persisted: iOS hands it out on every launch).
  private(set) var token: Data?
  private(set) var hasRequestedToken = false
  /// The registration upserted by this process (each process upserts once, so a row the server dropped because
  /// APNs reported the token unregistered comes back at the next launch).
  private(set) var uploadedThisProcess: DeviceTokenRegistration?

  init(
    defaults: any PushTokenDefaults = InMemoryPushTokenDefaults(),
    environment: APNsEnvironment = .current
  ) {
    self.defaults = defaults
    self.environment = environment
  }

  /// Opaque per-install UUID (never a hardware identifier). Made on first use and kept for the life of the install;
  /// sign-out keeps it, so the next account on this phone reuses the same row key.
  var deviceID: UUID {
    if let text = defaults.string(forKey: Self.deviceIDKey), let id = UUID(uuidString: text) {
      return id
    }
    let id = UUID()
    defaults.setString(id.uuidString, forKey: Self.deviceIDKey)
    return id
  }

  /// True while the server is believed to hold a row for this install.
  var isUploaded: Bool { defaults.string(forKey: Self.uploadedKey) != nil }

  var registration: DeviceTokenRegistration? {
    token.flatMap { DeviceTokenRegistration(deviceID: deviceID, token: $0, env: environment) }
  }

  func plan(_ context: PushTokenContext) -> PushTokenAction {
    // Without a session nothing can be written or deleted (sign-out deletes first, `AppModel.unregisterPushToken`).
    guard context.isSignedIn, context.isPartnerStateKnown else { return .none }
    guard context.hasPushRelationship else {
      return isUploaded ? .delete(deviceID: deviceID) : .none
    }
    // ON-7: only after the just-in-time permission was granted.
    guard context.permission == .allowed else { return .none }
    guard hasRequestedToken else { return .requestToken }
    guard let registration else { return .none }
    return uploadedThisProcess == registration ? .none : .upload(registration)
  }

  func noteTokenRequested() { hasRequestedToken = true }

  /// iOS gave a token (`didRegisterForRemoteNotificationsWithDeviceToken`).
  func receive(_ token: Data) {
    hasRequestedToken = true
    self.token = token
  }

  func noteUploaded(_ registration: DeviceTokenRegistration) {
    uploadedThisProcess = registration
    defaults.setString(Self.uploadedMarker(registration), forKey: Self.uploadedKey)
  }

  /// The persisted "uploaded" marker: a digest of token and environment, never the token.
  static func uploadedMarker(_ registration: DeviceTokenRegistration) -> String {
    SafariBlockerDigest.sha256Hex(
      Data("\(registration.apnsToken)|\(registration.apnsEnv.rawValue)".utf8))
  }

  /// The row is gone (deleted, or the session that owned it ended). The install ID stays.
  func noteDeleted() {
    uploadedThisProcess = nil
    defaults.setString(nil, forKey: Self.uploadedKey)
  }
}
