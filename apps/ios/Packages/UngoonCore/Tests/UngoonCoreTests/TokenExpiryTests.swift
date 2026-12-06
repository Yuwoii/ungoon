import Foundation
import Testing

@testable import UngoonCore

/// Backlog B1 (PRD MO-7, FL-10 step 6a): token-expiry seam, refresh classification, the fake and the debug log.
@Suite struct TokenExpiryTests {
  static func request(_ module: Module) -> ShieldRequest {
    ShieldRequest(
      slot: module.id, level: module.level, targets: module.targets, webFilter: module.webFilter)
  }

  static let refreshedSocial = ShieldTargetSet(
    opaque: Data([0xAA, 0x01]), counts: TS.module(.social).targets.counts)

  // MARK: Classification

  @Test func everyTokenBackIsRefreshed() {
    let before = TargetCounts(applications: 3, categories: 1)
    let after = ShieldTargetSet(opaque: Data([1]), counts: before)
    #expect(TokenRefreshResult.classify(before: before, after: after) == .refreshed(after))
    #expect(!TokenRefreshResult.refreshed(after).needsRepick)
  }

  @Test func fewerTokensArePartialAndNeedRepick() {
    let before = TargetCounts(applications: 3, categories: 1)
    let after = ShieldTargetSet(
      opaque: Data([1]), counts: TargetCounts(applications: 2, categories: 1))
    let result = TokenRefreshResult.classify(before: before, after: after)
    #expect(result == .partial(after))
    #expect(result.needsRepick)
    #expect(result.targets == after)
  }

  @Test func noTokensBackIsAFailure() {
    let result = TokenRefreshResult.classify(
      before: TargetCounts(applications: 3), after: ShieldTargetSet(opaque: Data([1])))
    #expect(result == .failed)
    #expect(result.needsRepick)
    #expect(result.targets == nil)
    #expect(!TokenRefreshResult.notApplied.needsRepick)
  }

  // MARK: Fake adapter

  @Test func fakeRefreshSavesAndReappliesTheSlot() async throws {
    let adapter = FakeScreenTimeAdapter()
    let social = TS.module(.social)
    try await adapter.applyShield(Self.request(social))
    await adapter.simulateTokenRotation(.social, counts: TargetCounts(applications: 1))
    await adapter.scriptTokenRefresh(.social, .succeed(Self.refreshedSocial))
    let result = await adapter.refreshTokens(slot: .social)
    #expect(result == .refreshed(Self.refreshedSocial))
    #expect(await adapter.storedTargets[.social] == Self.refreshedSocial)
    #expect(await adapter.appliedShields()[.social]?.counts == social.targets.counts)
    #expect(await adapter.reappliedAfterRefresh == [.social])
  }

  @Test func fakeFailedRefreshWritesNothing() async throws {
    let adapter = FakeScreenTimeAdapter()
    let social = TS.module(.social)
    try await adapter.applyShield(Self.request(social))
    await adapter.scriptTokenRefresh(.social, .fail)
    #expect(await adapter.refreshTokens(slot: .social) == .failed)
    #expect(await adapter.storedTargets[.social] == social.targets)
    #expect(await adapter.reappliedAfterRefresh.isEmpty)
  }

  @Test func fakeUnchangedRefreshWritesAndReappliesNothing() async throws {
    let adapter = FakeScreenTimeAdapter()
    let social = TS.module(.social)
    try await adapter.applyShield(Self.request(social))
    await adapter.scriptTokenRefresh(.social, .unchanged)
    let result = await adapter.refreshTokens(slot: .social)
    #expect(result == .unchanged)
    #expect(!result.needsRepick)
    #expect(result.targets == nil)
    #expect(await adapter.storedTargets[.social] == social.targets)
    #expect(await adapter.reappliedAfterRefresh.isEmpty)
  }

  @Test func nothingStoredIsNotApplied() async throws {
    let adapter = FakeScreenTimeAdapter()
    #expect(await adapter.refreshTokens(slot: .social) == .notApplied)
    var gambling = TS.module(.gambling)
    gambling.targets = .empty
    gambling.webFilter = WebFilterSetting(gamblingList: true)
    try await adapter.applyShield(Self.request(gambling))
    #expect(await adapter.refreshTokens(slot: .gambling) == .notApplied)
    let denied = FakeScreenTimeAdapter(status: .denied)
    #expect(await denied.refreshTokens(slot: .social) == .notApplied)
  }

  @Test func refreshNeverTouchesTheWebStore() async throws {
    let adapter = FakeScreenTimeAdapter(gamblingDomains: ["casino.example", "bet.example"])
    var gambling = TS.module(.gambling)
    gambling.webFilter = WebFilterSetting(gamblingList: true, customDomains: ["own.example"])
    try await adapter.applyShield(Self.request(gambling))
    let plan = await adapter.webPlan
    #expect(plan != .off)
    _ = await adapter.refreshTokens(slot: .gambling)
    await adapter.scriptTokenRefresh(.gambling, .fail)
    _ = await adapter.refreshTokens(slot: .gambling)
    #expect(await adapter.webPlan == plan)
    #expect(await adapter.appliedShields()[.gambling]?.webFilterApplied == true)
  }

  @Test func refreshDuringAnOpenLeavesTheLiftAndEndSessionPutsTheRefreshBack() async throws {
    let adapter = FakeScreenTimeAdapter()
    let social = TS.module(.social)
    try await adapter.applyShield(Self.request(social))
    try await adapter.openSession(
      SessionRequest(slot: .social, target: nil, until: TS.now + TS.minutes(10), kind: .nudge))
    let fewer = ShieldTargetSet(opaque: Data([2]), counts: TargetCounts(applications: 1))
    await adapter.scriptTokenRefresh(.social, .succeed(fewer))
    #expect(await adapter.refreshTokens(slot: .social) == .partial(fewer))
    #expect(await adapter.appliedShields()[.social] == nil)
    await adapter.endSession(for: .social)
    #expect(await adapter.appliedShields()[.social]?.counts == fewer.counts)
  }

  @Test func expiryStreamDeliversSimulatedMessages() async {
    let adapter = FakeScreenTimeAdapter()
    let stream = await adapter.tokenExpiries()
    #expect(await adapter.tokenExpiryListenerCount == 1)
    await adapter.simulateTokenExpiry(slot: .gaming)
    await adapter.simulateTokenExpiry()
    var iterator = stream.makeAsyncIterator()
    #expect(await iterator.next() == TokenExpiryEvent(slot: .gaming))
    #expect(await iterator.next() == TokenExpiryEvent(slot: nil))
  }

  // MARK: Debug log (counts and dates only)

  @Test func logKeepsTheNewestEntriesAndCountsAll() {
    var log = TokenExpiryLog()
    #expect(log.isEmpty)
    for index in 0..<(TokenExpiryLog.maxEntries + 5) {
      log.record(.init(at: TS.now + Double(index), refreshed: 1, needsRepick: 0))
    }
    #expect(log.total == TokenExpiryLog.maxEntries + 5)
    #expect(log.entries.count == TokenExpiryLog.maxEntries)
    #expect(log.last?.at == TS.now + Double(TokenExpiryLog.maxEntries + 4))
  }

  @Test func logEncodesOnlyCountsAndDates() throws {
    var log = TokenExpiryLog()
    log.record(.init(at: TS.now, refreshed: 2, needsRepick: 1))
    let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(log)) as? [String: Any]
    #expect(Set(json?.keys.map { $0 } ?? []) == ["entries", "total"])
    let entry = (json?["entries"] as? [[String: Any]])?.first
    #expect(Set(entry?.keys.map { $0 } ?? []) == ["at", "refreshed", "needsRepick"])
  }

  // MARK: Rebasing open weakenings (review fix)

  @Test func proposalWithTheOldSelectionGetsTheRefreshedOne() {
    var base = TS.module(.social)
    base.level = .lockdown
    var proposed = base
    proposed.level = .commit
    let outcome = TokenRefreshRebase.rebase(
      proposed: proposed, before: base.targets, refreshed: Self.refreshedSocial)
    #expect(outcome.proposed.targets == Self.refreshedSocial)
    #expect(outcome.proposed.level == .commit)
    #expect(!outcome.proposalHasOwnSelection)
  }

  @Test func proposalWithItsOwnSelectionIsKeptAndFlagged() {
    let base = TS.module(.social)
    var proposed = base
    proposed.targets = ShieldTargetSet(opaque: Data([9]), counts: TargetCounts(applications: 1))
    let outcome = TokenRefreshRebase.rebase(
      proposed: proposed, before: base.targets, refreshed: Self.refreshedSocial)
    #expect(outcome.proposed == proposed)
    #expect(outcome.proposalHasOwnSelection)
  }

  @Test func pendingChangeKeepsItsTimeAndMaturesOnTheRefreshedModule() throws {
    let base = TS.module(.social)
    var proposed = base
    proposed.level = .nudge
    let requestedAt = Date(timeIntervalSince1970: 1_000_000)
    var pending = PendingChanges()
    pending.submit(PendingChange(base: base, proposed: proposed, requestedAt: requestedAt))
    var refreshed = base
    refreshed.targets = Self.refreshedSocial

    let rebased = pending.rebaseAfterTokenRefresh(.social, oldBase: base, newBase: refreshed)
    let outcome = try #require(rebased)
    #expect(!outcome.proposalHasOwnSelection)
    let change = try #require(pending.bySlot[.social])
    #expect(change.requestedAt == requestedAt)
    #expect(change.isCurrent(refreshed))
    #expect(change.proposed.targets == Self.refreshedSocial)

    let later = requestedAt.addingTimeInterval(RuleConstants.lockdownWeakeningDelaySeconds + 1)
    let resolution = pending.takeMatured(
      current: [.social: refreshed], hasPartner: true, now: later)
    #expect(resolution.apply.map(\.proposed.targets) == [Self.refreshedSocial])
    #expect(resolution.dropped.isEmpty)
  }

  @Test func pendingChangeForAnotherBaseIsLeftAlone() {
    let base = TS.module(.social)
    var edited = base
    edited.nudge.openCap += 1
    var pending = PendingChanges()
    pending.submit(PendingChange(base: edited, proposed: edited, requestedAt: Date()))
    var refreshed = base
    refreshed.targets = Self.refreshedSocial
    let outcome = pending.rebaseAfterTokenRefresh(.social, oldBase: base, newBase: refreshed)
    #expect(outcome == nil)
    #expect(pending.bySlot[.social]?.base == edited)
  }

  // MARK: Fake: gambling list update (WB-3 review fix)

  @Test func fakeReconcilesTheWebPlanOnlyWhenTheListVersionChanged() async throws {
    let fake = FakeScreenTimeAdapter(gamblingDomains: [])
    var gambling = TS.module(.gambling)
    gambling.webFilter = WebFilterSetting(gamblingList: true, customDomains: ["mine.example"])
    try await fake.applyShield(Self.request(gambling))
    #expect(await fake.webPlan == .specific(domains: ["mine.example"]))

    await fake.reconcileWebPlan()
    #expect(await fake.webPlan == .specific(domains: ["mine.example"]))

    let list = (1...41).map { "casino\($0).example" }
    await fake.simulateGamblingListUpdate(domains: list, version: 1)
    await fake.reconcileWebPlan()
    #expect(await fake.webPlan.domains.count == WebFilterPlanner.gamblingDomainCap + 1)
    #expect(await fake.appliedGamblingListVersion == 1)
    #expect(await fake.appliedShields()[.gambling]?.counts == gambling.targets.counts)
  }
}
