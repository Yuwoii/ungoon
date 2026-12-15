import Foundation
import UserNotifications

/// UNUserNotificationCenter-backed scheduler (TA-3a, SQ-6). Requests are built and handed over on the caller's actor;
/// only Sendable values cross into the helpers. `add` with an existing identifier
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

  func replace(_ requests: [CalendarNotificationRequest], ids: [String], clearsDelivered: Bool) async -> Bool {
    let center = UNUserNotificationCenter.current()
    // Only the ids not added again: removal runs asynchronously, and `add` replaces a pending request by itself.
    let kept = Set(requests.map(\.id))
    center.removePendingNotificationRequests(withIdentifiers: ids.filter { !kept.contains($0) })
    if clearsDelivered { center.removeDeliveredNotifications(withIdentifiers: ids) }
    var isApplied = true
    for request in requests {
      let isAdded = await Self.add(request)
      if !isAdded { isApplied = false }
    }
    return isApplied
  }

  /// SQ-6: no time zone in the components and a calendar that follows the phone's zone, so iOS fires at that wall-clock
  /// hour wherever the phone is. The calendar is Gregorian whatever the phone's setting, as `LocalDay` is.
  nonisolated private static func add(_ request: CalendarNotificationRequest) async -> Bool {
    let content = UNMutableNotificationContent()
    content.body = request.body
    content.sound = .default
    content.userInfo = ["ungoon": ["type": request.type]]
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .autoupdatingCurrent
    let components = DateComponents(
      calendar: calendar, year: request.day.year, month: request.day.month,
      day: request.day.day, hour: request.hour, minute: 0)
    let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
    do {
      try await UNUserNotificationCenter.current().add(
        UNNotificationRequest(identifier: request.id, content: content, trigger: trigger))
      return true
    } catch {
      return false
    }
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
