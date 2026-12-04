import Foundation

/// Notification permission as the app needs it (ON-7, T4). No Apple types cross this seam.
nonisolated enum NotificationPermission: String, Sendable, Codable, Hashable {
  case notDetermined, allowed, denied
}

protocol NotificationPermissionClient {
  func status() async -> NotificationPermission
  /// Shows SYS-Notif (only after an O7 pre-prompt).
  func request() async -> NotificationPermission
}

final class FakeNotificationPermissionClient: NotificationPermissionClient {
  var current: NotificationPermission
  var answer: NotificationPermission
  private(set) var requestCount = 0

  init(
    current: NotificationPermission = .notDetermined, answer: NotificationPermission = .allowed
  ) {
    self.current = current
    self.answer = answer
  }

  func status() async -> NotificationPermission { current }

  func request() async -> NotificationPermission {
    requestCount += 1
    current = answer
    return current
  }
}
