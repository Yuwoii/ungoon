import Foundation
import UserNotifications

/// UNUserNotificationCenter-backed scheduler (TA-3a). Requests are built and handed over on the caller's actor;
/// only Sendable values (`String`, `TimeInterval`) cross into the helpers. `add` with an existing identifier
/// replaces the pending request (documented UNUserNotificationCenter behaviour); the delivered copy is removed
/// first so a new reminder never sits next to an old one.
struct SystemLocalNotificationScheduler: LocalNotificationScheduler {
  func replace(_ request: LocalNotificationRequest) async {
    await Self.add(id: request.id, body: request.body, delay: request.delay)
  }

  func cancel(id: String) async {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: [id])
    center.removeDeliveredNotifications(withIdentifiers: [id])
  }

  nonisolated private static func add(id: String, body: String, delay: TimeInterval) async {
    let center = UNUserNotificationCenter.current()
    center.removeDeliveredNotifications(withIdentifiers: [id])
    let content = UNMutableNotificationContent()
    content.body = body
    content.sound = .default
    // A time-interval trigger must be > 0; the debug row uses 120 s, the reminder 30 h.
    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(delay, 1), repeats: false)
    let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    try? await center.add(request)
  }
}
