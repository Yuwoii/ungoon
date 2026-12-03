import Foundation
import Testing

@testable import UngoonCore

@Suite("LV-4 Commit cooldown")
struct CooldownTests {
  @Test(arguments: zip(0...8, [30, 60, 120, 240, 480, 900, 900, 900, 900]))
  func defaultFormula(index: Int, seconds: Int) {
    #expect(CommitCooldown.cooldown(forOpenIndex: index) == seconds)
  }

  @Test(arguments: [-1, -100])
  func negativeIndexIsFirstStep(index: Int) {
    #expect(CommitCooldown.cooldown(forOpenIndex: index) == 30)
  }

  @Test(arguments: [40, 64, 1_000, Int.max])
  func hugeIndexStaysAtCapWithoutOverflow(index: Int) {
    #expect(CommitCooldown.cooldown(forOpenIndex: index) == 900)
  }

  @Test func customBaseAndCap() {
    let settings = CommitSettings(
      allowanceMinutes: 30, cooldownBaseSeconds: 45, cooldownCapSeconds: 200)
    #expect(
      (0...4).map { CommitCooldown.cooldown(forOpenIndex: $0, settings: settings) } == [
        45, 90, 180, 200, 200,
      ])
  }

  @Test func runCountsDown() {
    let run = CooldownRun(step: 0, duration: 30, startedAt: TS.now)
    #expect(run.remainingSeconds(at: TS.now) == 30)
    #expect(run.remainingSeconds(at: TS.now + 10.2) == 20)
    #expect(!run.isFinished(at: TS.now + 29.9))
    #expect(run.isFinished(at: TS.now + 30))
    #expect(run.remainingSeconds(at: TS.now + 1_000) == 0)
  }

  @Test func leavingPausesAndReturnWithinTenMinutesContinues() {
    var run = CooldownRun(step: 2, duration: 120, startedAt: TS.now)
    run.leave(at: TS.now + 50)
    #expect(run.remainingSeconds(at: TS.now + 500) == 70)
    run.resume(at: TS.now + 50 + 600)
    #expect(run.remainingSeconds(at: TS.now + 50 + 600) == 70)
    #expect(run.step == 2)
  }

  @Test func returnAfterTenMinutesRestartsAtSameStep() {
    var run = CooldownRun(step: 3, duration: 240, startedAt: TS.now)
    run.leave(at: TS.now + 200)
    run.resume(at: TS.now + 200 + 601)
    #expect(run.remainingSeconds(at: TS.now + 801) == 240)
    #expect(run.step == 3)
  }

  @Test func leaveAndResumeAreIdempotent() {
    var run = CooldownRun(step: 0, duration: 30, startedAt: TS.now)
    run.resume(at: TS.now + 5)
    #expect(run.remainingSeconds(at: TS.now + 10) == 20)
    run.leave(at: TS.now + 10)
    run.leave(at: TS.now + 20)
    #expect(run.remainingSeconds(at: TS.now + 100) == 20)
  }
}
