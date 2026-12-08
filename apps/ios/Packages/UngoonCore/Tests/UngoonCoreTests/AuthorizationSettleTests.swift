import Foundation
import Testing

@testable import UngoonCore

/// Scripted answers and the pauses asked for, so the rule is tested without waiting.
private actor SettleProbe {
  private var answers: [ScreenTimeAuthorization]
  private let last: ScreenTimeAuthorization
  private(set) var readCount = 0
  private(set) var pauses: [Duration] = []

  init(_ answers: [ScreenTimeAuthorization], then last: ScreenTimeAuthorization) {
    self.answers = answers
    self.last = last
  }

  func read() -> ScreenTimeAuthorization {
    readCount += 1
    return answers.isEmpty ? last : answers.removeFirst()
  }

  func pause(_ duration: Duration) { pauses.append(duration) }
}

@Suite("Issue 10 / PF-06: a Screen Time authorisation answer counts only once it has settled")
struct AuthorizationSettleTests {
  private func settle(
    _ probe: SettleProbe, rule: AuthorizationSettle = .standard
  ) async -> ScreenTimeAuthorization {
    await rule.settled(read: { await probe.read() }, pause: { await probe.pause($0) })
  }

  @Test func theStandardRuleReadsAgainEvery300msForAbout3s() {
    #expect(AuthorizationSettle.standard.interval == .milliseconds(300))
    #expect(AuthorizationSettle.standard.window == .seconds(3))
    #expect(AuthorizationSettle.standard.rereadLimit == 10)
  }

  @Test func approvedCountsAtOnce() async {
    let probe = SettleProbe([], then: .approved)
    #expect(await settle(probe) == .approved)
    #expect(await probe.readCount == 1)
    #expect(await probe.pauses.isEmpty)
  }

  @Test(arguments: [ScreenTimeAuthorization.notDetermined, .denied])
  func aFirstNonApprovedAnswerIsReadAgainAndApprovedEndsItEarly(
    first: ScreenTimeAuthorization
  ) async {
    let probe = SettleProbe([first, first], then: .approved)
    #expect(await settle(probe) == .approved)
    #expect(await probe.readCount == 3)
    #expect(await probe.pauses == [.milliseconds(300), .milliseconds(300)])
  }

  @Test(arguments: [ScreenTimeAuthorization.notDetermined, .denied])
  func anAnswerThatStaysNonApprovedCountsOnlyAfterTheWholeWindow(
    status: ScreenTimeAuthorization
  ) async {
    let probe = SettleProbe([], then: status)
    #expect(await settle(probe) == status)
    #expect(await probe.readCount == 11)
    let pauses = await probe.pauses
    #expect(pauses.count == 10)
    #expect(pauses.reduce(Duration.zero, +) == .seconds(3))
  }

  @Test func approvalOnTheLastReadOfTheWindowStillCounts() async {
    let probe = SettleProbe(Array(repeating: .notDetermined, count: 10), then: .approved)
    #expect(await settle(probe) == .approved)
    #expect(await probe.readCount == 11)
  }

  @Test func theLatestAnswerCountsNotTheFirst() async {
    let probe = SettleProbe([.notDetermined], then: .denied)
    #expect(await settle(probe) == .denied)
  }

  @Test func aWindowThatIsNotAWholeNumberOfIntervalsIsRoundedUp() {
    let rule = AuthorizationSettle(interval: .milliseconds(400), window: .seconds(1))
    #expect(rule.rereadLimit == 3)
  }

  @Test func withoutAWindowOrAnIntervalThereIsOneRead() async {
    let noWindow = AuthorizationSettle(interval: .milliseconds(300), window: .zero)
    let noInterval = AuthorizationSettle(interval: .zero, window: .seconds(3))
    for rule in [noWindow, noInterval] {
      let probe = SettleProbe([], then: .notDetermined)
      #expect(rule.rereadLimit == 0)
      #expect(await settle(probe, rule: rule) == .notDetermined)
      #expect(await probe.readCount == 1)
    }
  }

  @Test func theRealPauseWaits() async {
    let clock = ContinuousClock()
    let start = clock.now
    await AuthorizationSettle.wait(.milliseconds(20))
    #expect(clock.now - start >= .milliseconds(20))
  }

  // MARK: Fake adapter

  @Test func theFakeSettlesAColdStartGlitchWithoutWaiting() async {
    let adapter = FakeScreenTimeAdapter(status: .approved)
    await adapter.simulateUnsettledReads([.notDetermined, .notDetermined])
    #expect(await adapter.settledAuthorizationStatus() == .approved)
    #expect(await adapter.authorizationReadCount == 3)
    #expect(await adapter.settleWaits == [.milliseconds(300), .milliseconds(300)])
    #expect(await adapter.unsettledReads.isEmpty)
    #expect(await adapter.requestAuthorizationCallCount == 0)
  }

  @Test func theFakeScriptsSingleReadsToo() async {
    let adapter = FakeScreenTimeAdapter(status: .approved)
    await adapter.simulateUnsettledReads([.notDetermined])
    #expect(await adapter.authorizationStatus() == .notDetermined)
    #expect(await adapter.authorizationStatus() == .approved)
    // The real status never changed: shields can be applied while a read is scripted.
    #expect(await adapter.status == .approved)
  }

  @Test func theFakeReportsARealSwitchOffAfterTheWholeWindowAndNeverRequests() async {
    let adapter = FakeScreenTimeAdapter(status: .approved)
    await adapter.simulateRevocation()
    #expect(await adapter.settledAuthorizationStatus() == .denied)
    #expect(await adapter.authorizationReadCount == 11)
    #expect(await adapter.settleWaits.count == 10)
    #expect(await adapter.settledStatusCallCount == 1)
    #expect(await adapter.requestAuthorizationCallCount == 0)
    #expect(await adapter.status == .denied)
  }
}
