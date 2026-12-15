import Foundation
import UngoonCore

/// One local notification on a calendar day (SQ-6). Wall-clock time: "Sunday 18:00" stays 18:00 when the phone
/// changes its time zone or daylight saving begins.
nonisolated struct CalendarNotificationRequest: Sendable, Equatable {
  var id: String
  var body: String
  /// The local (Gregorian) day and hour.
  var day: LocalDay
  var hour: Int
  /// `ungoon.type` in the notification's `userInfo`, read by `PushPayload` when it is tapped.
  var type: String
}

/// SQ-6 · the local "Weekly check-in" reminder: Sunday 18:00, only in an Active squad and only for a week I have not
/// answered. No server is involved. Rebuilt whenever the app learns something that changes it
/// (`AppModel.syncSquadReminder`); the days come from UngoonCore (`SquadRules.reminderDays`).
nonisolated struct SquadReminderPlan: Sendable, Equatable {
  /// `PushPayload.type` of the reminder. Set on this phone only; the server sends no such push.
  static let type = "squad_checkin_reminder"
  /// One stable id per place in the queue, so a new plan always replaces the whole old one.
  static let ids = (0..<SquadLimits.remindersAhead).map { "ungoon.squad-checkin-reminder.\($0)" }

  var requests: [CalendarNotificationRequest]
  /// A reminder already shown goes too. Only on Sunday evening, while this week is still unanswered, it stays in
  /// Notification Center.
  var clearsDelivered: Bool
  /// The zone the plan was made in. Part of the comparison only: after a flight the same days are scheduled again.
  var timeZoneID: String

  init(state: SquadLocalState, permission: NotificationPermission, discreet: Bool, now: Date, timeZone: TimeZone) {
    timeZoneID = timeZone.identifier
    guard state.isActive, permission == .allowed else {
      requests = []
      clearsDelivered = true
      return
    }
    let days = SquadRules.reminderDays(answeredWeeks: state.answeredWeeks, now: now, timeZone: timeZone)
    requests = zip(Self.ids, days).map { id, day in
      CalendarNotificationRequest(
        id: id, body: Self.body(discreet: discreet), day: day, hour: SquadLimits.reminderHour, type: Self.type)
    }
    let week = SquadWeek.start(containing: now, in: timeZone)
    clearsDelivered = state.answeredWeeks.contains(week) || days.first?.isoWeekStart == week
  }

  /// PR-5: with "Discreet" on, the text says nothing about a squad or a check-in.
  static func body(discreet: Bool) -> String {
    discreet
      ? String(localized: "You have a weekly reminder in \(AppBrand.name).")
      : String(localized: "How was your week? Your squad's Weekly check-in is open until midnight.")
  }
}
