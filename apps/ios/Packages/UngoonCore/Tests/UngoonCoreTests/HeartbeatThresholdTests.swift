import Foundation
import Testing

@testable import UngoonCore

/// TA-3 / TA-3a / TA-3b (Improvement Round 1 Step 2, slice 2C): the check-in threshold is fixed at 36 h.
@Suite("TA-3 fixed 36 h check-in")
struct HeartbeatThresholdTests {
  @Test func thresholdIsFixedAt36Hours() {
    #expect(RuleConstants.heartbeatThresholdHours == 36)
  }

  @Test func reminderFiresSixHoursBeforeTheAlert() {
    #expect(RuleConstants.checkInReminderOffsetHours == 30)
    #expect(RuleConstants.heartbeatThresholdHours - RuleConstants.checkInReminderOffsetHours == 6)
  }

  @Test func backgroundCheckInIsRequestedWellBeforeTheReminder() {
    #expect(RuleConstants.backgroundHeartbeatEarliestHours == 8)
    #expect(
      RuleConstants.backgroundHeartbeatEarliestHours < RuleConstants.checkInReminderOffsetHours)
  }

  /// A choice of thresholds (the retired 24 / 36 / 48 / 72 h setting, T3) must not come back: the server only
  /// accepts 36. A removed static member cannot be observed at run time, so the source is checked.
  @Test func noThresholdOptionsAPIExists() throws {
    var url = URL(fileURLWithPath: #filePath)
    // …/Tests/UngoonCoreTests/<file> → package root
    for _ in 0..<3 { url.deleteLastPathComponent() }
    let source = try String(
      contentsOf: url.appending(path: "Sources/UngoonCore/Rules/RuleConstants.swift"),
      encoding: .utf8)
    #expect(source.contains("heartbeatThresholdHours = 36"))
    #expect(!source.contains("heartbeatThresholdOptions"))
    #expect(!source.contains("heartbeatThresholdDefault"))
  }
}
