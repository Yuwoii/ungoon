import Foundation
import Testing

@testable import UngoonCore

/// Issue 11 §3: the Commit open needs the wait over AND a reason of 15 trimmed characters; the reason may be typed
/// while the wait runs and is kept as long as the wait is.
@Suite("Commit open gate (issue 11 §3)")
struct CommitOpenGateTests {
  static let start = Date(timeIntervalSince1970: 1_800_000_000)
  static let reason = "ranked match with Tim"
  static let module = Module(id: .gaming, level: .commit)
  static var wait: TimeInterval { TimeInterval(RuleConstants.commitCooldownBaseSeconds) }
  static var window: TimeInterval {
    TimeInterval(RuleConstants.commitCooldownResumeWindowSeconds)
  }

  static func fresh() -> ModuleRuntime {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
    return ModuleRuntime(module: module, now: start, calendar: calendar)
  }

  static func started() -> ModuleRuntime {
    var runtime = fresh()
    runtime.startCommitCooldown(module: module, now: start)
    return runtime
  }

  @Test("No wait started: blocked, whatever the reason")
  func notStarted() {
    let runtime = Self.fresh()
    #expect(runtime.commitOpenBlockers(reason: Self.reason, now: Self.start) == [.waitNotStarted])
    #expect(!runtime.canCompleteCommitOpen(reason: Self.reason, now: Self.start))
  }

  @Test("Open is blocked until both conditions hold")
  func bothConditions() {
    let runtime = Self.started()
    let minimum = RuleConstants.commitReasonMinimumCharacters
    #expect(
      runtime.commitOpenBlockers(reason: "", now: Self.start) == [
        .waitRunning(remainingSeconds: RuleConstants.commitCooldownBaseSeconds),
        .reasonTooShort(minimum: minimum),
      ])
    // Reason done during the wait: only the wait is missing.
    #expect(
      runtime.commitOpenBlockers(reason: Self.reason, now: Self.start + 10) == [
        .waitRunning(remainingSeconds: RuleConstants.commitCooldownBaseSeconds - 10)
      ])
    #expect(!runtime.canCompleteCommitOpen(reason: Self.reason, now: Self.start + Self.wait - 1))
    // Wait over, reason short (14 after trimming): only the reason is missing.
    #expect(
      runtime.commitOpenBlockers(reason: "  12345678901234  ", now: Self.start + Self.wait) == [
        .reasonTooShort(minimum: minimum)
      ])
    #expect(runtime.canCompleteCommitOpen(reason: Self.reason, now: Self.start + Self.wait))
  }

  @Test("The gate agrees with completeCommitOpen")
  func agreesWithTheOpen() throws {
    var runtime = Self.started()
    #expect(throws: RuleError.self) {
      try runtime.completeCommitOpen(module: Self.module, reason: Self.reason, now: Self.start + 5)
    }
    let ready = Self.start + Self.wait
    #expect(runtime.canCompleteCommitOpen(reason: Self.reason, now: ready))
    try runtime.completeCommitOpen(module: Self.module, reason: Self.reason, now: ready)
    // The step is used: the next open needs its own wait.
    #expect(runtime.commitOpenBlockers(reason: Self.reason, now: ready) == [.waitNotStarted])
  }

  @Test("The wait does not count while away, so the gate stays closed")
  func awayDoesNotCount() {
    var runtime = Self.started()
    runtime.leaveCommitCooldown(now: Self.start + 10)
    #expect(!runtime.canCompleteCommitOpen(reason: Self.reason, now: Self.start + 300))
  }

  @Test("The typed reason is kept exactly as long as the wait")
  func draftLifetime() throws {
    var runtime = Self.started()
    #expect(runtime.keepsCommitReasonDraft(forStep: 0, at: Self.start + 5))
    #expect(!runtime.keepsCommitReasonDraft(forStep: 1, at: Self.start + 5))
    runtime.leaveCommitCooldown(now: Self.start + 10)
    #expect(runtime.keepsCommitReasonDraft(forStep: 0, at: Self.start + 10 + Self.window))
    #expect(!runtime.keepsCommitReasonDraft(forStep: 0, at: Self.start + 10 + Self.window + 1))
    // Back in time: the wait continues, the draft stays.
    runtime.startCommitCooldown(module: Self.module, now: Self.start + 60)
    #expect(runtime.keepsCommitReasonDraft(forStep: 0, at: Self.start + 60))
    // The open uses the step: the draft goes.
    let ready = Self.start + 60 + Self.wait
    try runtime.completeCommitOpen(module: Self.module, reason: Self.reason, now: ready)
    #expect(!runtime.keepsCommitReasonDraft(forStep: 0, at: ready))
    #expect(!Self.fresh().keepsCommitReasonDraft(forStep: 0, at: Self.start))
  }
}
