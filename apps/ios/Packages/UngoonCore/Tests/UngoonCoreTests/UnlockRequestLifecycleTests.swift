import Foundation
import Testing

@testable import UngoonCore

/// S9 states (UR-2 … UR-5) and the S8 limit (UR-4) from `OutgoingUnlockRequest` / `UnlockRequestPolicy.limit`.
struct UnlockRequestLifecycleTests {
  let id = UUID()

  func request(
    sentAt: Date = TS.now, status: UnlockRequestStatus = .pending, granted: Int? = nil,
    respondedAt: Date? = nil, minutes: Int = 15
  ) -> OutgoingUnlockRequest {
    OutgoingUnlockRequest(
      id: id, slot: .gaming, requestedMinutes: minutes, reason: .work, sentAt: sentAt,
      status: status, grantedMinutes: granted, respondedAt: respondedAt)
  }

  @Test func pendingWaitsUntilThirtyMinutesThenNoAnswer() {
    let value = request()
    #expect(value.expiresAt == TS.now + TS.minutes(30))
    #expect(value.phase(at: TS.now + TS.minutes(29)) == .waiting(expiresAt: value.expiresAt))
    #expect(value.phase(at: TS.now + TS.minutes(30)) == .noAnswer)
    #expect(value.phase(at: TS.now).isInFlight)
    #expect(!value.phase(at: TS.now).isFinished)
  }

  @Test func approvedIsApplyingForTenMinutesThenStale() {
    let answered = TS.now + TS.minutes(3)
    let value = request(status: .approved, respondedAt: answered)
    #expect(
      value.phase(at: answered + TS.minutes(10))
        == .approved(minutes: 15, applyBy: answered + TS.minutes(10)))
    #expect(
      value.phase(at: answered + TS.minutes(10) + 1) == .approvalStale(approvedAt: answered))
    #expect(value.phase(at: answered + TS.minutes(11)).isFinished)
  }

  @Test func approveForOtherMinutesUsesTheGrantedMinutes() throws {
    let answered = TS.now + TS.minutes(1)
    var value = request(status: .approved, granted: 30, respondedAt: answered)
    var grant = try #require(value.pendingGrant)
    #expect(grant.minutes == 30)
    try grant.apply(at: answered + TS.minutes(1))
    try value.recordApplied(grant)
    #expect(value.pendingGrant == nil)
    let until = answered + TS.minutes(31)
    #expect(value.phase(at: answered + TS.minutes(5)) == .active(until: until, minutes: 30))
    #expect(value.phase(at: until) == .ended(at: until))
    #expect(value.phase(at: until).isFinished)
  }

  @Test func appliedGrantSurvivesAStaleServerRead() throws {
    let answered = TS.now + TS.minutes(1)
    var value = request(status: .approved, respondedAt: answered)
    var grant = try #require(value.pendingGrant)
    try grant.apply(at: answered)
    try value.recordApplied(grant)
    value.update(from: request(status: .pending))
    #expect(value.status == .approved)
    #expect(value.phase(at: answered + TS.minutes(2)) == .active(until: answered + TS.minutes(15), minutes: 15))
  }

  @Test func recordAppliedRefusesAnUnappliedOrForeignGrant() throws {
    var value = request(status: .approved, respondedAt: TS.now)
    let unapplied = try UnlockGrant(slot: .gaming, approvedAt: TS.now, minutes: 15)
    #expect(throws: RuleError.approvalExpiredUnused) { try value.recordApplied(unapplied) }
    var other = try UnlockGrant(slot: .porn, approvedAt: TS.now, minutes: 15)
    try other.apply(at: TS.now)
    #expect(throws: RuleError.grantForOtherModule) { try value.recordApplied(other) }
  }

  @Test func missingAnswerTimeFailsClosedToTheSendTime() {
    let value = request(status: .approved, respondedAt: nil)
    #expect(value.phase(at: TS.now + TS.minutes(11)) == .approvalStale(approvedAt: TS.now))
  }

  @Test func deniedExpiredAndCancelled() {
    #expect(request(status: .denied, respondedAt: TS.now).phase(at: TS.now) == .denied)
    #expect(request(status: .expired).phase(at: TS.now) == .noAnswer)
    #expect(request(status: .cancelled).phase(at: TS.now) == .withdrawn)
    #expect(UnlockRequestPhase.denied.stateID == "S9-Denied")
  }

  @Test func updateIgnoresAnotherRequest() {
    var value = request()
    let other = OutgoingUnlockRequest(
      id: UUID(), slot: .gaming, requestedMinutes: 15, reason: nil, sentAt: TS.now,
      status: .denied)
    value.update(from: other)
    #expect(value.status == .pending)
  }

  @Test func historyRecordCarriesCountsOnly() {
    let record = request(status: .denied).historyRecord
    #expect(record == UnlockRequestRecord(slot: .gaming, requestedMinutes: 15, sentAt: TS.now, status: .denied))
  }

  // MARK: S8 limit (UR-4)

  /// One request per entry, sent that many minutes before `TS.now`.
  func history(_ minutesAgo: [Double]) -> [UnlockRequestRecord] {
    minutesAgo.map {
      UnlockRequestRecord(slot: .gaming, requestedMinutes: 15, sentAt: TS.now - TS.minutes($0))
    }
  }

  @Test func noLimitWhenTheGapAndTheDayAreFree() {
    #expect(UnlockRequestPolicy.limit(history: [], now: TS.now) == nil)
    #expect(UnlockRequestPolicy.limit(history: history([10]), now: TS.now) == nil)
  }

  @Test func tenMinuteGap() {
    #expect(
      UnlockRequestPolicy.limit(history: history([4]), now: TS.now)
        == .tooSoon(retryAt: TS.now + TS.minutes(6)))
  }

  @Test func sixInTwentyFourHoursUntilTheOldestLeaves() {
    let six = history([1200, 600, 300, 180, 120, 60])
    #expect(
      UnlockRequestPolicy.limit(history: six, now: TS.now)
        == .dailyLimit(retryAt: TS.now + TS.hours(4)))
    // Older than 24 h does not count.
    let old = history([1500, 600, 300])
    #expect(UnlockRequestPolicy.limit(history: old, now: TS.now) == nil)
  }

  @Test func theLaterRetryWins() {
    // Six in the window and the last one 2 min ago: the daily limit frees later than the gap.
    let six = history([1380, 600, 300, 180, 60, 2])
    #expect(
      UnlockRequestPolicy.limit(history: six, now: TS.now)
        == .dailyLimit(retryAt: TS.now + TS.hours(1)))
    // The oldest frees in 1 min but the gap needs 8 more: the gap wins.
    let soon = history([1439, 600, 300, 180, 60, 2])
    #expect(
      UnlockRequestPolicy.limit(history: soon, now: TS.now)
        == .tooSoon(retryAt: TS.now + TS.minutes(8)))
  }

  // MARK: UR-4 gap only between unlock requests (build 8, owner decision 2026-12-12)

  func record(_ kind: PartnerRequestKind, minutesAgo: Double, slot: ModuleSlot = .gaming)
    -> UnlockRequestRecord
  {
    UnlockRequestRecord(
      slot: slot, requestedMinutes: 15, sentAt: TS.now - TS.minutes(minutesAgo), kind: kind)
  }

  @Test func UR4_unlockAfterUnlockWithinTenMinutesIsLimited() {
    // Across modules too.
    let history = [record(.unlock, minutesAgo: 4, slot: .porn)]
    #expect(
      UnlockRequestPolicy.limit(history: history, now: TS.now, kind: .unlock)
        == .tooSoon(retryAt: TS.now + TS.minutes(6)))
    #expect(throws: RuleError.unlockRequestTooSoon(retryAt: TS.now + TS.minutes(6))) {
      try UnlockRequestPolicy.validate(
        slot: .gaming, minutes: 15, hasPartner: true, history: history, now: TS.now,
        calendar: TS.cal, kind: .unlock)
    }
  }

  @Test func UR4_weakeningAfterUnlockIsNotGapLimited() throws {
    let history = [record(.unlock, minutesAgo: 1)]
    #expect(UnlockRequestPolicy.limit(history: history, now: TS.now, kind: .weakening) == nil)
    try UnlockRequestPolicy.validate(
      slot: .gaming, minutes: 15, hasPartner: true, history: history, now: TS.now,
      calendar: TS.cal, kind: .weakening)
  }

  @Test func UR4_unlockAfterWeakeningIsNotGapLimited() throws {
    let history = [record(.weakening, minutesAgo: 1)]
    #expect(UnlockRequestPolicy.limit(history: history, now: TS.now, kind: .unlock) == nil)
    try UnlockRequestPolicy.validate(
      slot: .gaming, minutes: 15, hasPartner: true, history: history, now: TS.now,
      calendar: TS.cal, kind: .unlock)
    // The gap counts the last UNLOCK request, not a later weakening one.
    let mixed = [record(.unlock, minutesAgo: 8), record(.weakening, minutesAgo: 1)]
    #expect(
      UnlockRequestPolicy.limit(history: mixed, now: TS.now, kind: .unlock)
        == .tooSoon(retryAt: TS.now + TS.minutes(2)))
    // Weakening after weakening: no gap either.
    #expect(UnlockRequestPolicy.limit(history: mixed, now: TS.now, kind: .weakening) == nil)
  }

  @Test func UR4_dailyCapCountsBothKindsForBothKinds() {
    let six = [
      record(.unlock, minutesAgo: 1200), record(.weakening, minutesAgo: 600),
      record(.unlock, minutesAgo: 300), record(.weakening, minutesAgo: 180),
      record(.unlock, minutesAgo: 120), record(.weakening, minutesAgo: 60),
    ]
    for kind in PartnerRequestKind.allCases {
      #expect(
        UnlockRequestPolicy.limit(history: six, now: TS.now, kind: kind)
          == .dailyLimit(retryAt: TS.now + TS.hours(4)), "\(kind)")
      #expect(throws: RuleError.unlockRequestDailyLimitReached) {
        try UnlockRequestPolicy.validate(
          slot: .gaming, minutes: 15, hasPartner: true, history: six, now: TS.now,
          calendar: TS.cal, kind: kind)
      }
    }
    let five = Array(six.prefix(5))
    #expect(UnlockRequestPolicy.limit(history: five, now: TS.now, kind: .weakening) == nil)
  }

  @Test func UR4_serverRetryForAWeakeningIsTheDailyLimit() {
    // No gap applies to a weakening request, so a `rate_limited` answer can only be the daily cap.
    #expect(
      UnlockRequestPolicy.limit(
        history: [], now: TS.now, serverRetryAt: TS.now + TS.minutes(7), kind: .weakening)
        == .dailyLimit(retryAt: TS.now + TS.minutes(7)))
  }

  @Test func recordKindDefaultsToUnlockAndOldStateDecodes() throws {
    #expect(UnlockRequestRecord(slot: .porn, requestedMinutes: 5, sentAt: TS.now).kind == .unlock)
    // State persisted before build 8 has no `kind`.
    let old = try JSONEncoder().encode(
      OldRecord(slot: .porn, requestedMinutes: 5, sentAt: TS.now, status: .denied))
    let decoded = try JSONDecoder().decode(UnlockRequestRecord.self, from: old)
    #expect(
      decoded
        == UnlockRequestRecord(slot: .porn, requestedMinutes: 5, sentAt: TS.now, status: .denied))
    let weakening = record(.weakening, minutesAgo: 3)
    let again = try JSONDecoder().decode(
      UnlockRequestRecord.self, from: try JSONEncoder().encode(weakening))
    #expect(again == weakening)
  }

  struct OldRecord: Codable {
    var slot: ModuleSlot
    var requestedMinutes: Int
    var sentAt: Date
    var status: UnlockRequestStatus
  }

  @Test func newUnlockRequestDoesNotCancelAPendingWeakeningRequest() {
    let history = [record(.weakening, minutesAgo: 20), record(.unlock, minutesAgo: 15)]
    let new = record(.unlock, minutesAgo: 0)
    let result = UnlockRequestPolicy.replacing(history, with: new, now: TS.now)
    #expect(result.map(\.status) == [.pending, .cancelled, .pending])
  }

  @Test func unlockCountsIgnoreWeakeningRequests() {
    let history = [record(.weakening, minutesAgo: 20), record(.unlock, minutesAgo: 15)]
    #expect(
      UnlockRequestPolicy.counts(history, lastDays: 7, now: TS.now)[.gaming]
        == UnlockCounts(requests: 1))
  }

  @Test func serverRetryAtIsMappedToALimit() {
    #expect(
      UnlockRequestPolicy.limit(history: [], now: TS.now, serverRetryAt: TS.now + TS.minutes(7))
        == .tooSoon(retryAt: TS.now + TS.minutes(7)))
    #expect(
      UnlockRequestPolicy.limit(history: [], now: TS.now, serverRetryAt: TS.now + TS.hours(3))
        == .dailyLimit(retryAt: TS.now + TS.hours(3)))
    let six = history([1200, 600, 300, 180, 120, 60])
    #expect(
      UnlockRequestPolicy.limit(history: six, now: TS.now, serverRetryAt: TS.now + TS.minutes(5))
        == .dailyLimit(retryAt: TS.now + TS.hours(4)))
  }

  // MARK: UR-1 "Ask partner"

  @Test func canRequestPartnerFollowsTheDecision() {
    #expect(UnlockDecision.lockedRequestPartner(lockedUntil: nil).canRequestPartner)
    #expect(!UnlockDecision.lockedNoPartner(lockedUntil: nil).canRequestPartner)
    #expect(UnlockDecision.dailyLimitReached(canRequestPartner: true).canRequestPartner)
    #expect(!UnlockDecision.dailyLimitReached(canRequestPartner: false).canRequestPartner)
    #expect(
      UnlockDecision.cooldown(
        remainingSeconds: 10, step: 0, allowanceRemainingMinutes: 0, canRequestPartner: true
      ).canRequestPartner)
    #expect(!UnlockDecision.pause(seconds: 8, opensRemaining: 3).canRequestPartner)
    #expect(!UnlockDecision.open(until: nil, reason: .notShielded).canRequestPartner)
  }

  @Test func partnerGrantSessionKindRoundTrips() throws {
    let request = SessionRequest(slot: .porn, until: TS.now, kind: .partnerGrant)
    let data = try JSONEncoder().encode(request)
    #expect(try JSONDecoder().decode(SessionRequest.self, from: data) == request)
  }
}
