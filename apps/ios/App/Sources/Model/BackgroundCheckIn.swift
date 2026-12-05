import Foundation
import UngoonCore

/// Background app refresh requests (BGTaskScheduler on the device, a fake in previews and tests). No Apple types
/// cross this seam.
protocol BackgroundRefreshScheduler {
  /// Replaces the pending request with this identifier. The system decides when (and whether) it runs; it only
  /// guarantees "not before `earliestBegin`".
  func submit(identifier: String, earliestBegin: Date)
  func cancel(identifier: String)
}

/// Records requests like BGTaskScheduler keeps them: one per identifier.
final class FakeBackgroundRefreshScheduler: BackgroundRefreshScheduler {
  private(set) var pending: [String: Date] = [:]
  private(set) var submitCount = 0

  init() {}

  func submit(identifier: String, earliestBegin: Date) {
    pending[identifier] = earliestBegin
    submitCount += 1
  }

  func cancel(identifier: String) { pending[identifier] = nil }
}

/// TA-3b · best-effort background check-in (Improvement Round 1 Step 2; 03 Tech §7.3 "Heartbeat sources").
///
/// After each foreground (and after each background run) the app asks for one `BGAppRefreshTask` no earlier than
/// now + 8 h; when iOS runs it, `AppModel.backgroundCheckIn()` sends a heartbeat. iOS may run it much later or
/// never (Low Power Mode, force-quit, Background App Refresh off: **UNVERIFIED**), so copy never promises timing.
/// Only people with a partner of their own ask for it; supporters send no heartbeats (TA-3b, ON-8).
nonisolated enum BackgroundCheckIn {
  /// Must match `BGTaskSchedulerPermittedIdentifiers` in project.yml and project.screentime.yml.
  static let taskIdentifier = "ch.phish.ungoon.heartbeat"
  static let earliestDelay = TimeInterval(RuleConstants.backgroundHeartbeatEarliestHours) * 3600
}
