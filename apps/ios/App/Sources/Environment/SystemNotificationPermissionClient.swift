import Foundation
import UserNotifications

/// UNUserNotificationCenter-backed client. `UNNotificationSettings` is not Sendable; the helpers read it where it
/// is delivered and hand on only Sendable values (`NotificationPermission`, `Bool`). With approachable concurrency
/// the `nonisolated` async helpers run on the caller's actor (here the main actor), not off it. Verified clean
/// with Xcode 26.3 / Swift 6.2 against the iOS 26.2 SDK (strict concurrency, no unsafe opt-outs).
struct SystemNotificationPermissionClient: NotificationPermissionClient {
  func status() async -> NotificationPermission { await Self.fetchStatus() }

  func request() async -> NotificationPermission {
    _ = await Self.requestAlerts()
    return await Self.fetchStatus()
  }

  nonisolated private static func fetchStatus() async -> NotificationPermission {
    let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    switch status {
    case .notDetermined: return .notDetermined
    case .denied: return .denied
    case .authorized, .provisional, .ephemeral: return .allowed
    // Same answer as before for a status this build does not know; the compiler flags new cases here.
    @unknown default: return .allowed
    }
  }

  nonisolated private static func requestAlerts() async -> Bool {
    (try? await UNUserNotificationCenter.current().requestAuthorization(options: [
      .alert, .sound, .badge,
    ]))
      ?? false
  }
}
