import Foundation
import Testing

@testable import UngoonCore

/// Step 7 (plan 09 §6.4; WB-4, LV-10, LV-11): an own site that is in the Safari list only is not part of the module,
/// yet removing it takes the module's gate and waits like the removal of a Screen Time site.
@Suite("WB-4 / LV-11 removing an own site that is in the Safari list only")
struct SafariOnlySiteRemovalTests {
  static let screenTime: Set<String> = ["a.example", "b.example"]
  static let late = "late.example"

  /// A module with two Screen Time sites; `late.example` is kept next to it, for Safari only.
  static func module(_ level: Level = .lockdown, enabled: Bool = true) -> Module {
    var module = TS.module(.porn, level: level)
    module.isEnabled = enabled
    module.webFilter.customDomains = screenTime
    return module
  }

  static func holding(_ module: Module) -> Module {
    SafariOnlySiteRemoval.holding(module, sites: [late])
  }

  static func gate(_ module: Module, partner: Bool, now: Date = TS.now) -> ChangeGate {
    ChangePolicy.gate(
      from: holding(module), to: module, hasPartner: partner, commitOpensToday: 0, now: now,
      calendar: TS.cal)
  }

  /// The gate of the same module for one of its Screen Time sites.
  static func screenTimeGate(_ module: Module, partner: Bool, now: Date = TS.now) -> ChangeGate {
    var proposed = module
    proposed.webFilter.customDomains.remove("a.example")
    return ChangePolicy.gate(
      from: module, to: proposed, hasPartner: partner, commitOpensToday: 0, now: now,
      calendar: TS.cal)
  }

  // MARK: The gate

  @Test func itIsTheWeakeningRemoveCustomDomain() {
    let module = Self.module()
    let result = ModuleEditClassifier.classify(from: Self.holding(module), to: module)
    #expect(result.weakenings == [.removeCustomDomain])
    #expect(!result.strengthens)
  }

  @Test func theGateIsTheOneOfAScreenTimeSiteAtEveryLevel() {
    for level in Level.allCases {
      for partner in [true, false] {
        for enabled in [true, false] {
          let module = Self.module(level, enabled: enabled)
          #expect(
            Self.gate(module, partner: partner) == Self.screenTimeGate(module, partner: partner),
            "\(level), partner \(partner), enabled \(enabled)")
        }
      }
    }
  }

  @Test func lockdownWaitsForThePartnerOrADay() {
    let day = TS.now + TS.hours(24)
    #expect(Self.gate(Self.module(), partner: true) == .partnerApprovalOrDelay(delayUntil: day))
    // Without a partner an enabled Lockdown module first needs a lock period (LV-12), like every edit of it.
    #expect(
      Self.gate(Self.module(), partner: false)
        == .rejected(.lockdownWithoutPartnerNeedsLockPeriod))
    // A Lockdown module that is switched off has only the delay.
    #expect(Self.gate(Self.module(enabled: false), partner: false) == .delayOnly(delayUntil: day))
    // Inside a lock period nothing is weakened.
    var locked = Self.module()
    locked.lockPeriod = TS.lock(days: 7)
    #expect(
      Self.gate(locked, partner: true)
        == .rejected(.lockPeriodActive(until: TS.lock(days: 7).end)))
  }

  // MARK: Sites

  @Test func removedSitesAreSplitByWhereTheyAre() {
    let module = Self.module()
    let base = Self.holding(module)
    #expect(SafariOnlySiteRemoval.removedSites(from: base, to: module) == [Self.late])
    #expect(
      SafariOnlySiteRemoval.sites(
        removedFrom: base, to: module, safariOnly: [Self.late, "x.example"]) == [Self.late])
    // Once the site moved up into Screen Time it is no longer a Safari-only removal.
    #expect(SafariOnlySiteRemoval.sites(removedFrom: base, to: module, safariOnly: []).isEmpty)
    // A change that removes no own site never holds one.
    var lower = module
    lower.level = .commit
    #expect(
      SafariOnlySiteRemoval.comparable(
        module, base: module, proposed: lower, safariOnly: [Self.late]) == module)
  }

  // MARK: The 24 h change

  static func pending(_ module: Module, at date: Date = TS.now) -> PendingChanges {
    var pending = PendingChanges()
    pending.submit(PendingChange(base: holding(module), proposed: module, requestedAt: date))
    return pending
  }

  static func matured(
    _ pending: inout PendingChanges, _ live: Module, safariOnly: Set<String> = [late],
    at date: Date, partner: Bool = true
  ) -> PendingResolution {
    pending.takeMatured(
      current: [live.id: live], safariOnlySites: [live.id: safariOnly], hasPartner: partner,
      now: date)
  }

  @Test func itWaits24HoursAndIsNotDroppedAsStale() {
    let module = Self.module()
    var pending = Self.pending(module)
    #expect(
      Self.matured(&pending, module, at: TS.now + TS.hours(24) - 1) == PendingResolution())
    #expect(pending.bySlot[.porn] != nil)
    let ready = Self.matured(&pending, module, at: TS.now + TS.hours(24))
    #expect(ready.dropped.isEmpty)
    #expect(ready.apply.count == 1)
    let change = try? #require(ready.apply.first)
    #expect(change?.proposed == module)
    #expect(
      change.map {
        SafariOnlySiteRemoval.sites(
          removedFrom: $0.base, to: $0.proposed, safariOnly: [Self.late])
      } == [Self.late])
    #expect(pending.bySlot.isEmpty)
  }

  @Test func withoutTheSafariOnlySitesItWouldBeStale() {
    // The parameter's default is the behaviour from before Step 7.
    let module = Self.module()
    var pending = Self.pending(module)
    let result = pending.takeMatured(
      current: [.porn: module], hasPartner: true, now: TS.now + TS.hours(25))
    #expect(result.apply.isEmpty)
    #expect(result.dropped.map(\.reason) == [.moduleChanged])
  }

  @Test func anEditOfTheModuleStillDropsIt() {
    let module = Self.module()
    var pending = Self.pending(module)
    var edited = module
    edited.nudge.openCap += 1
    let result = Self.matured(&pending, edited, at: TS.now + TS.hours(25))
    #expect(result.apply.isEmpty)
    #expect(result.dropped.map(\.reason) == [.moduleChanged])
    #expect(pending.bySlot.isEmpty)
  }

  @Test func aSiteThatIsGoneFromTheListDropsIt() {
    let module = Self.module()
    var pending = Self.pending(module)
    let result = Self.matured(&pending, module, safariOnly: [], at: TS.now + TS.hours(25))
    #expect(result.apply.isEmpty)
    #expect(result.dropped.map(\.reason) == [.moduleChanged])
  }

  @Test func aLockPeriodSetMeanwhileIsAnEditToo() {
    let module = Self.module()
    var pending = Self.pending(module)
    var locked = module
    locked.lockPeriod = TS.lock(days: 7, from: TS.now + TS.hours(1))
    #expect(Self.matured(&pending, locked, at: TS.now + TS.hours(25)).dropped.count == 1)
  }

  @Test func withoutAPartnerTheMaturedChangeIsRevalidated() {
    // LV-12, as for every pending change: unpaired meanwhile, the module would stay at Lockdown with no lock period.
    let module = Self.module()
    var pending = Self.pending(module)
    let result = Self.matured(&pending, module, at: TS.now + TS.hours(25), partner: false)
    #expect(result.apply.isEmpty)
    #expect(
      result.dropped.map(\.reason) == [.noLongerValid(.lockdownWithoutPartnerNeedsLockPeriod)])
  }

  @Test func whileThePartnerStateIsNotKnownItStaysPendingInsteadOfBeingDropped() {
    // A cold launch: the 24 h are over, the partner state is not loaded yet. "No partner" is not known, so the
    // change that keeps Lockdown is neither applied nor dropped; the next call that knows resolves it.
    let module = Self.module()
    var pending = Self.pending(module)
    let early = pending.takeMatured(
      current: [.porn: module], safariOnlySites: [.porn: [Self.late]], hasPartner: false,
      isPartnerStateKnown: false, now: TS.now + TS.hours(25))
    #expect(early == PendingResolution())
    #expect(pending.bySlot[.porn] != nil)
    #expect(Self.matured(&pending, module, at: TS.now + TS.hours(25)).apply.count == 1)

    // The same for a Screen Time site, and a change that does not depend on the partner applies at once.
    var fewer = module
    fewer.webFilter.customDomains.remove("a.example")
    var lower = module
    lower.level = .commit
    for (proposed, applies) in [(fewer, false), (lower, true)] {
      var waiting = PendingChanges()
      waiting.submit(PendingChange(base: module, proposed: proposed, requestedAt: TS.now))
      let result = waiting.takeMatured(
        current: [.porn: module], hasPartner: false, isPartnerStateKnown: false,
        now: TS.now + TS.hours(25))
      #expect(result.dropped.isEmpty)
      #expect(result.apply.count == (applies ? 1 : 0))
      #expect((waiting.bySlot[.porn] == nil) == applies)
    }
  }

  @Test func aSiteThatMovedUpIntoScreenTimeBecomesAnOrdinaryRemoval() {
    // A place among the first 10 was freed and filled with the site while its removal waited.
    let module = Self.module()
    var pending = Self.pending(module)
    let promoted = Self.holding(module)
    let ready = Self.matured(&pending, promoted, safariOnly: [], at: TS.now + TS.hours(24))
    #expect(ready.dropped.isEmpty)
    #expect(ready.apply.first?.proposed == module, "applying it takes the site out of Screen Time")
    #expect(
      ready.apply.first.map {
        SafariOnlySiteRemoval.sites(removedFrom: $0.base, to: $0.proposed, safariOnly: [])
      } == [])
  }

  // MARK: Promotion while a change waits

  @Test func anotherPromotedSiteJoinsBothSides() {
    let module = Self.module()
    let rebased = SafariOnlySiteRemoval.rebasedAfterPromotion(
      base: Self.holding(module), proposed: module, promoted: ["older.example"])
    #expect(
      rebased.base.webFilter.customDomains == Self.screenTime.union([Self.late, "older.example"]))
    #expect(rebased.proposed.webFilter.customDomains == Self.screenTime.union(["older.example"]))
    // The live module after the promotion still matches the change.
    let live = SafariOnlySiteRemoval.holding(module, sites: ["older.example"])
    #expect(
      SafariOnlySiteRemoval.comparable(
        live, base: rebased.base, proposed: rebased.proposed, safariOnly: [Self.late])
        == rebased.base)
  }

  @Test func theRemovedSiteStaysRemovedWhenItIsPromotedItself() {
    let module = Self.module()
    let rebased = SafariOnlySiteRemoval.rebasedAfterPromotion(
      base: Self.holding(module), proposed: module, promoted: [Self.late, "older.example"])
    #expect(
      rebased.base.webFilter.customDomains == Self.screenTime.union([Self.late, "older.example"]))
    #expect(rebased.proposed.webFilter.customDomains == Self.screenTime.union(["older.example"]))
    #expect(!rebased.proposed.webFilter.customDomains.contains(Self.late))
  }

  @Test func aScreenTimeChangeGainsThePromotedSitesAsBefore() {
    // The rule from before Step 7 for an ordinary pending change: nothing it did not ask for is removed.
    let module = Self.module()
    var lower = module
    lower.level = .commit
    let rebased = SafariOnlySiteRemoval.rebasedAfterPromotion(
      base: module, proposed: lower, promoted: [Self.late])
    #expect(rebased.base == Self.holding(module))
    #expect(rebased.proposed.level == .commit)
    #expect(rebased.proposed.webFilter.customDomains == Self.screenTime.union([Self.late]))
  }
}
