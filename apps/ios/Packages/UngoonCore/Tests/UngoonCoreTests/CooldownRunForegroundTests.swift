import Foundation
import Testing

@testable import UngoonCore

/// LV-4 / S6-Cooling: the Commit wait counts only while Ungoon is in front (Improvement Round 1 Step 1).
@Suite("LV-4 Commit wait in the foreground")
struct CooldownRunForegroundTests {
  @Test(arguments: zip(0...6, [30, 60, 120, 240, 480, 900, 900]))
  func firstOpenOfTheDayThenDoubling(step: Int, seconds: Int) {
    #expect(CommitCooldown.cooldown(forOpenIndex: step) == seconds)
    #expect(RuleConstants.commitCooldownBaseSeconds == 30)
    #expect(RuleConstants.commitCooldownCapSeconds == 15 * 60)
  }

  @Test func backgroundPausesTheCount() {
    var run = CooldownRun(step: 1, duration: 60, startedAt: TS.now)
    #expect(run.isRunning)
    run.leave(at: TS.now + 20)
    #expect(!run.isRunning)
    // Five minutes away: nothing counted.
    #expect(run.remainingSeconds(at: TS.now + 20 + TS.minutes(5)) == 40)
    #expect(!run.isFinished(at: TS.now + TS.hours(1)))
  }

  @Test func backWithinTenMinutesContinues() {
    var run = CooldownRun(step: 2, duration: 120, startedAt: TS.now)
    run.leave(at: TS.now + 50)
    let back = TS.now + 50 + TS.minutes(10)  // exactly 10 min: still continues
    #expect(!run.restartsOnReturn(at: back))
    run.resume(at: back)
    #expect(run.remainingSeconds(at: back) == 70)
    #expect(run.remainingSeconds(at: back + 70) == 0)
  }

  @Test func backAfterMoreThanTenMinutesRestartsTheSameStep() {
    var run = CooldownRun(step: 3, duration: 240, startedAt: TS.now)
    run.leave(at: TS.now + 200)
    let back = TS.now + 200 + TS.minutes(10) + 1
    #expect(run.restartsOnReturn(at: back))
    run.resume(at: back)
    #expect(run.step == 3)
    #expect(run.duration == 240)
    #expect(run.remainingSeconds(at: back) == 240)
  }

  @Test func readyAtAssumesUngoonStaysInFront() {
    var run = CooldownRun(step: 0, duration: 30, startedAt: TS.now)
    #expect(run.readyAt(ifInFrontFrom: TS.now + 10) == TS.now + 30)
    run.leave(at: TS.now + 10)
    // Still away: the 20 s left start counting only once Ungoon is back.
    #expect(run.readyAt(ifInFrontFrom: TS.now + 70) == TS.now + 90)
    // Away for too long: the full wait again.
    #expect(
      run.readyAt(ifInFrontFrom: TS.now + 10 + TS.minutes(11)) == TS.now + 10 + TS.minutes(11) + 30)
  }

  @Test func runtimeResumesTheSameStepWhenTheWaitIsStartedAgain() {
    let module = TS.module(.gaming)
    var runtime = ModuleRuntime(module: module, now: TS.now, calendar: TS.cal)
    runtime.startCommitCooldown(module: module, now: TS.now)
    runtime.leaveCommitCooldown(now: TS.now + 10)
    runtime.startCommitCooldown(module: module, now: TS.now + TS.minutes(5))
    #expect(runtime.cooldown?.remainingSeconds(at: TS.now + TS.minutes(5)) == 20)
  }

  @Test func stepOneValuesComeFromRuleConstants() {
    #expect(RuleConstants.nudgeSessionMinutes == 10)
    #expect(RuleConstants.commitSessionMaxMinutes == 10)
    #expect(RuleConstants.commitExtensionMinutes == 5)
    #expect(RuleConstants.commitReasonMinimumCharacters == 15)
    #expect(RuleConstants.nudgePauseDefaultSeconds == 8)
    #expect(RuleConstants.commitCooldownResumeWindowSeconds == 10 * 60)
    #expect(RuleConstants.shieldHandoffStaleSeconds == 10 * 60)
    #expect(RuleConstants.reshieldMinimumIntervalSeconds == 15 * 60)
  }
}
