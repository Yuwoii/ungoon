import Foundation
import UserNotifications

/// UNUserNotificationCenter-backed client. The settings object never leaves the nonisolated helpers, so no
/// non-Sendable value crosses to the main actor (verify on the Mac: Swift 6 + iOS 26 SDK annotations).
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
    default: return .allowed
    }
  }

  nonisolated private static func requestAlerts() async -> Bool {
    (try? await UNUserNotificationCenter.current().requestAuthorization(options: [
      .alert, .sound, .badge,
    ]))
      ?? false
  }
}
