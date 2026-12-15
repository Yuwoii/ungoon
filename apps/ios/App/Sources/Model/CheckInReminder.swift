import Foundation
import UngoonCore

/// One local notification as the app needs it (TA-3a). No Apple types cross this seam, so the reminder logic is
/// testable on fakes and type-checks on Linux.
nonisolated struct LocalNotificationRequest: Sendable, Equatable {
  /// Stable id: scheduling the same id again replaces the earlier request (never a second one).
  var id: String
  var body: String
  /// Seconds from now. A time-interval trigger, so changing the device clock does not move it.
  var delay: TimeInterval
}

/// Pending local notifications (UNUserNotificationCenter on the device, a fake in previews and tests).
protocol LocalNotificationScheduler {
  /// Replaces the pending request with the same id and removes an already delivered one with that id, so there
  /// is at most one reminder, pending or shown.
  func replace(_ request: LocalNotificationRequest) async
  /// Removes the pending and the delivered request with this id.
  func cancel(id: String) async
  /// SQ-6: replaces every pending request with one of `ids` by `requests` (none = cancelled). Already delivered ones
  /// are removed only when `clearsDelivered`. False when a request was refused.
  func replace(_ requests: [CalendarNotificationRequest], ids: [String], clearsDelivered: Bool) async -> Bool
}

/// In-memory scheduler for previews and tests: keyed by id like the real notification center.
final class FakeLocalNotificationScheduler: LocalNotificationScheduler {
  private(set) var pending: [String: LocalNotificationRequest] = [:]
  /// Every `replace` call, oldest first.
  private(set) var replaced: [LocalNotificationRequest] = []
  private(set) var cancelCount = 0
  /// SQ-6: the pending calendar requests, in order, and every `replace` of them (counted apart from the above).
  private(set) var calendar: [CalendarNotificationRequest] = []
  private(set) var calendarReplaceCount = 0
  private(set) var lastClearsDelivered: Bool?
  /// The next calendar `replace` fails, once, and changes nothing.
  var failsNextCalendarReplace = false

  init() {}

  func replace(_ requests: [CalendarNotificationRequest], ids: [String], clearsDelivered: Bool) async -> Bool {
    calendarReplaceCount += 1
    if failsNextCalendarReplace {
      failsNextCalendarReplace = false
      return false
    }
    calendar = calendar.filter { !ids.contains($0.id) } + requests
    lastClearsDelivered = clearsDelivered
    return true
  }

  func replace(_ request: LocalNotificationRequest) async {
    pending[request.id] = request
    replaced.append(request)
  }

  func cancel(id: String) async {
    pending[id] = nil
    cancelCount += 1
  }
}

/// TA-3a · the check-in reminder on the phone (Improvement Round 1 Step 2; 03 Tech §7.3 "Pre-alert, device side").
///
/// After each successful heartbeat the app replaces one pending local notification, fired at last heartbeat +
/// 30 h (the 36 h silence alert − 6 h): "Open Ungoon so {partner} knows you're okay." Only while paired and with
/// notifications allowed; cancelled on unpair. The text names no app, site or module (brief D7, PR-5): only the
/// product and the partner's display name, which the user chose to share with that partner.
nonisolated enum CheckInReminder {
  static let id = "ungoon.checkin-reminder"
  /// Last heartbeat + 30 h (`RuleConstants.checkInReminderOffsetHours`).
  static let delay = TimeInterval(RuleConstants.checkInReminderOffsetHours) * 3600
  #if DEBUG || DEBUG_TESTFLIGHT
    /// TestFlight debug row "Check-in reminder after 2 min" (TA-3a, device check 7). Not in the App Store build.
    static let debugDelay: TimeInterval = 2 * 60
  #endif

  static func body(partner: String) -> String {
    String(localized: "Open \(AppBrand.name) so \(partner) knows you're okay.")
  }

  static func request(partner: String, delay: TimeInterval = delay) -> LocalNotificationRequest {
    LocalNotificationRequest(id: id, body: body(partner: partner), delay: delay)
  }
}
