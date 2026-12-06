import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Backlog B1 (PRD MO-7, 05 User Flows FL-10 step 6a): the app refreshes expired tokens, saves them, re-applies the
/// slot, or marks the module "Needs re-picking".
@MainActor
@Suite struct TokenExpiryHandlerTests {
  static func refreshed(_ module: Module) -> ShieldTargetSet {
    ShieldTargetSet(opaque: module.targets.opaque + Data([0xEE]), counts: module.targets.counts)
  }

  @Test func successfulRefreshIsSavedAndReappliedWithoutRepick() async throws {
    let harness = await Harness.protected()
    let social = try #require(harness.module(.social))
    let fresh = Self.refreshed(social)
    await harness.screenTime.scriptTokenRefresh(.social, .succeed(fresh))
    await harness.model.handleTokenExpiry(TokenExpiryEvent(slot: .social))

    #expect(await harness.screenTime.reappliedAfterRefresh == [.social])
    #expect(await harness.screenTime.storedTargets[.social] == fresh)
    #expect(harness.module(.social)?.targets == fresh)
    #expect(harness.model.snapshot.modules.first { $0.id == .social }?.targets == fresh)
    #expect(harness.model.protection(for: try #require(harness.module(.social))) == .protected)
    #expect(harness.model.tokenRepickSlots.isEmpty)
    // The next self-check re-applies the refreshed selection, not the expired one.
    await harness.model.runSelfCheck(reportRepairs: false)
    #expect(harness.model.lastCheck?.after.isHealthy == true)
  }

  @Test func failedRefreshMarksNeedsRepick() async throws {
    let harness = await Harness.protected()
    let gaming = try #require(harness.module(.gaming))
    await harness.screenTime.scriptTokenRefresh(.gaming, .fail)
    await harness.model.handleTokenExpiry(TokenExpiryEvent(slot: .gaming))

    #expect(harness.module(.gaming)?.targets == gaming.targets)
    #expect(harness.model.protection(for: gaming) == .needsRepick)
    #expect(HomeStore(app: harness.model).variant == .needsRepick)
    #expect(harness.model.snapshot.tokenRepickSlots == [.gaming])
    #expect(await harness.screenTime.reappliedAfterRefresh.isEmpty)
  }

  @Test func partialRefreshKeepsWhatCameBackAndNeedsRepick() async throws {
    let harness = await Harness.protected()
    let social = try #require(harness.module(.social))
    let fewer = ShieldTargetSet(opaque: Data([0x01]), counts: TargetCounts(applications: 1))
    await harness.screenTime.scriptTokenRefresh(.social, .succeed(fewer))
    await harness.model.handleTokenExpiry(TokenExpiryEvent(slot: .social))
    #expect(harness.module(.social)?.targets == fewer)
    #expect(harness.model.protection(for: try #require(harness.module(.social))) == .needsRepick)
    #expect(social.targets != fewer)
  }

  @Test func repickingClearsTheMark() async throws {
    let harness = await Harness.protected()
    await harness.screenTime.scriptTokenRefresh(.gaming, .fail)
    await harness.model.handleTokenExpiry(TokenExpiryEvent(slot: .gaming))
    var gaming = try #require(harness.module(.gaming))
    gaming.targets = ShieldTargetSet(opaque: Data([0x42]), counts: gaming.targets.counts)
    await harness.model.commit(gaming)
    #expect(harness.model.tokenRepickSlots.isEmpty)
    #expect(harness.model.protection(for: gaming) == .protected)
  }

  @Test func eventWithoutSlotRefreshesEveryEnabledModule() async throws {
    let harness = await Harness.protected()
    let enabled = harness.model.enabledModules.filter { !$0.targets.counts.isEmpty }.map(\.id)
    await harness.screenTime.scriptTokenRefresh(.porn, .fail)
    await harness.model.handleTokenExpiry(TokenExpiryEvent())
    let reapplied = await harness.screenTime.reappliedAfterRefresh
    #expect(Set(reapplied) == Set(enabled).subtracting([.porn]))
    let entry = try #require(harness.model.tokenExpiryLog.last)
    #expect(entry.refreshed == reapplied.count)
    #expect(entry.needsRepick == (enabled.contains(.porn) ? 1 : 0))
  }

  @Test func webFilterStoreIsUnchanged() async throws {
    let harness = await Harness.protected()
    let plan = await harness.screenTime.webPlan
    let gambling = try #require(harness.module(.gambling))
    await harness.screenTime.scriptTokenRefresh(.gambling, .succeed(Self.refreshed(gambling)))
    await harness.model.handleTokenExpiry(TokenExpiryEvent(slot: .gambling))
    await harness.screenTime.scriptTokenRefresh(.porn, .fail)
    await harness.model.handleTokenExpiry(TokenExpiryEvent(slot: .porn))
    #expect(await harness.screenTime.webPlan == plan)
  }

  @Test func debugLogHoldsCountsAndDatesOnly() async throws {
    let harness = await Harness.protected()
    await harness.screenTime.scriptTokenRefresh(.gaming, .fail)
    await harness.model.handleTokenExpiry(TokenExpiryEvent())
    harness.clock.advance(by: 3600)
    await harness.model.handleTokenExpiry(TokenExpiryEvent(slot: .social))

    let log = harness.model.tokenExpiryLog
    #expect(log.total == 2)
    #expect(log.entries.map(\.at) == [harness.clock.now - 3600, harness.clock.now])
    let data = try JSONEncoder().encode(try #require(harness.model.snapshot.tokenExpiryLog))
    let text = try #require(String(data: data, encoding: .utf8))
    for module in harness.model.moduleList {
      #expect(!text.contains(module.targets.opaque.base64EncodedString()))
      #expect(!text.contains(module.id.rawValue))
    }
    let settings = SettingsStore(app: harness.model)
    #expect(settings.tokenExpirySummary.hasPrefix("Token expiries: 2"))
    let lines = settings.tokenExpiryLines()
    #expect(lines.count == 2)
    #expect(lines.first?.contains("1 refreshed · 0 re-pick") == true)
    for line in lines + [settings.tokenExpirySummary] {
      for module in harness.model.moduleList {
        #expect(!line.contains(module.id.rawValue))
        #expect(!line.contains(ModuleText.name(module)))
      }
    }
  }

  @Test func listenerHandlesMessagesFromTheAdapter() async throws {
    let harness = await Harness.protected()
    let social = try #require(harness.module(.social))
    await harness.screenTime.scriptTokenRefresh(.social, .succeed(Self.refreshed(social)))
    harness.model.startObservingTokenExpiries()
    for _ in 0..<200 where await harness.screenTime.tokenExpiryListenerCount == 0 {
      await Task.yield()
    }
    await harness.screenTime.simulateTokenExpiry(slot: .social)
    for _ in 0..<200 where harness.model.tokenExpiryLog.isEmpty { await Task.yield() }
    #expect(harness.model.tokenExpiryLog.total == 1)
    #expect(harness.module(.social)?.targets == Self.refreshed(social))
  }

  @Test func snapshotRoundTripsTheMarkAndTheLog() async throws {
    let harness = await Harness.protected()
    await harness.screenTime.scriptTokenRefresh(.gaming, .fail)
    await harness.model.handleTokenExpiry(TokenExpiryEvent(slot: .gaming))
    let data = try JSONEncoder().encode(harness.model.snapshot)
    let decoded = try JSONDecoder().decode(DeviceSnapshot.self, from: data)
    #expect(decoded.tokenRepickSlots == [.gaming])
    #expect(decoded.tokenExpiryLog?.total == 1)
    #expect(DeviceSnapshot().tokenRepickSlots == nil)
  }

  // MARK: Open weakenings across a refresh (review fix)

  @Test("A pending 24 h change survives a refresh and applies with the refreshed tokens")
  func pendingChangeIsRebasedOntoRefreshedTokens() async throws {
    let harness = await Harness.protected()
    var porn = try #require(harness.module(.porn))
    porn.level = .commit
    await harness.model.schedulePendingChange(porn)
    let appliesAt = try #require(harness.model.pending.bySlot[.porn]?.appliesAt)

    let fresh = Self.refreshed(porn)
    await harness.screenTime.scriptTokenRefresh(.porn, .succeed(fresh))
    await harness.model.handleTokenExpiry(TokenExpiryEvent(slot: .porn))
    let rebased = try #require(harness.model.pending.bySlot[.porn])
    #expect(rebased.appliesAt == appliesAt)
    #expect(rebased.base.targets == fresh)
    #expect(rebased.proposed.targets == fresh)

    harness.clock.advance(by: 25 * 3600)
    await harness.model.refresh()
    let matured = try #require(harness.module(.porn))
    #expect(matured.level == .commit)
    #expect(matured.targets == fresh)
    #expect(await harness.screenTime.storedTargets[.porn] == fresh)
    #expect(!harness.model.tokenRepickSlots.contains(.porn))
  }

  @Test("A pending change with its own (old) selection applies, then shows Needs re-picking")
  func pendingOwnSelectionMarksRepickAfterApply() async throws {
    let harness = await Harness.protected()
    var porn = try #require(harness.module(.porn))
    porn.targets = ShieldTargetSet(opaque: Data([0x07]), counts: TargetCounts(webDomains: 1))
    await harness.model.schedulePendingChange(porn)

    let fresh = Self.refreshed(try #require(harness.module(.porn)))
    await harness.screenTime.scriptTokenRefresh(.porn, .succeed(fresh))
    await harness.model.handleTokenExpiry(TokenExpiryEvent(slot: .porn))
    #expect(harness.model.pending.bySlot[.porn]?.proposed.targets == porn.targets)
    #expect(harness.model.snapshot.tokenRepickProposalSlots == [.porn])
    // The proposal's own tokens are as old as the expired ones: the daily refresh after maturity cannot save them.
    await harness.screenTime.scriptTokenRefresh(.porn, .fail)

    harness.clock.advance(by: 25 * 3600)
    await harness.model.refresh()
    let applied = try #require(harness.module(.porn))
    #expect(applied.targets == porn.targets)
    #expect(harness.model.tokenRepickSlots.contains(.porn))
    #expect(harness.model.protection(for: applied) == .needsRepick)
    #expect(harness.model.tokenRepickProposalSlots.isEmpty)
  }

  @Test("An open Ask-partner request is re-based (same id) onto the refreshed tokens")
  func askPartnerRequestIsRebased() async throws {
    let harness = await Harness.protected()
    let porn = try #require(harness.module(.porn))
    var looser = porn
    looser.level = .commit
    let open = try await harness.model.askPartner(current: porn, proposed: looser)

    let fresh = Self.refreshed(porn)
    await harness.screenTime.scriptTokenRefresh(.porn, .succeed(fresh))
    await harness.model.handleTokenExpiry(TokenExpiryEvent(slot: .porn))
    let rebased = try #require(harness.model.weakeningRequests[.porn])
    #expect(rebased.id == open.id)
    #expect(rebased.base == harness.module(.porn))
    #expect(rebased.proposed.targets == fresh)
    #expect(rebased.proposed.level == .commit)
  }

  // MARK: Daily fallback (review fix: works even if the expiry message never arrives)

  @Test("Once a day on a foreground every enabled module is refreshed; a quiet run logs nothing")
  func dailyFallbackRefreshesWithoutTheMessage() async throws {
    let harness = await Harness.protected()
    harness.clock.advance(by: 3600)
    await harness.model.refresh()
    #expect(await harness.screenTime.reappliedAfterRefresh.isEmpty)

    harness.clock.advance(by: 24 * 3600)
    await harness.model.refresh()
    let enabled = harness.model.enabledModules.filter { !$0.targets.counts.isEmpty }.map(\.id)
    #expect(Set(await harness.screenTime.reappliedAfterRefresh) == Set(enabled))
    #expect(harness.model.tokenExpiryLog.isEmpty)
  }

  @Test("A daily run whose refresh changes no token stores, logs and re-bases nothing (review fix)")
  func dailyUnchangedRefreshLeavesEverythingAlone() async throws {
    let harness = await Harness.protected()
    var porn = try #require(harness.module(.porn))
    // A pending 24 h weakening that removes targets (its own selection).
    porn.level = .commit
    porn.targets = ShieldTargetSet(opaque: Data([0x07]), counts: TargetCounts(webDomains: 1))
    await harness.model.schedulePendingChange(porn)
    let pendingBefore = try #require(harness.model.pending.bySlot[.porn])
    let modulesBefore = harness.model.moduleList
    for slot in ModuleSlot.allCases {
      await harness.screenTime.scriptTokenRefresh(slot, .unchanged)
    }
    await harness.screenTime.clearRefreshRecord()

    harness.clock.advance(by: 25 * 3600)
    await harness.model.refreshTokensDailyIfDue()
    #expect(harness.model.snapshot.lastDailyTokenRefresh == harness.clock.now)
    #expect(harness.model.moduleList == modulesBefore)
    #expect(await harness.screenTime.reappliedAfterRefresh.isEmpty)
    #expect(harness.model.tokenExpiryLog.isEmpty)
    #expect(harness.model.tokenRepickSlots.isEmpty)
    #expect(harness.model.tokenRepickProposalSlots.isEmpty)
    #expect(harness.model.pending.bySlot[.porn] == pendingBefore)
  }

  @Test("A daily run that finds expired tokens refreshes them and logs a 'daily check' entry")
  func dailyFallbackLogsWhatItFixed() async throws {
    let harness = await Harness.protected()
    let social = try #require(harness.module(.social))
    await harness.screenTime.scriptTokenRefresh(.social, .succeed(Self.refreshed(social)))
    await harness.screenTime.scriptTokenRefresh(.gaming, .fail)
    harness.clock.advance(by: 25 * 3600)
    await harness.model.refresh()
    #expect(harness.module(.social)?.targets == Self.refreshed(social))
    #expect(harness.model.tokenRepickSlots == [.gaming])
    let entry = try #require(harness.model.tokenExpiryLog.last)
    #expect(entry.dailyCheck == true)
    #expect(entry.needsRepick == 1)
    #expect(
      SettingsStore(app: harness.model).tokenExpiryLines().first?.hasSuffix("daily check") == true)
    // The date is kept across a relaunch, so the next run is a day later.
    let data = try JSONEncoder().encode(harness.model.snapshot)
    let decoded = try JSONDecoder().decode(DeviceSnapshot.self, from: data)
    #expect(decoded.lastDailyTokenRefresh == harness.clock.now)
  }
}
