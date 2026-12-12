import Foundation
import Testing

@testable import UngoonCore

@Suite("LV-9…LV-12 change policy, MO-5, WB-5, PA-5")
struct ChangePolicyTests {
  typealias Edit = @Sendable (inout Module) -> Void

  static let weakeningEdits: [(String, Edit, WeakeningReason)] = [
    ("lower level", { $0.level = .nudge }, .lowerLevel),
    ("disable", { $0.isEnabled = false }, .disableModule),
    ("remove targets", { $0.targets = TS.targets(apps: 2) }, .removeTargets),
    ("raise allowance", { $0.commit.allowanceMinutes = 60 }, .raiseAllowance),
    ("shorten cooldown base", { $0.commit.cooldownBaseSeconds = 15 }, .shortenCooldown),
    ("shorten cooldown cap", { $0.commit.cooldownCapSeconds = 300 }, .shortenCooldown),
    (
      "narrow schedule",
      {
        $0.schedule = .windows([ScheduleWindow(weekdays: [.friday], startMinute: 0, endMinute: 600)]
        )
      },
      .narrowSchedule
    ),
    ("custom domain removed", { $0.webFilter.customDomains = [] }, .removeCustomDomain),
  ]

  /// Gaming at Commit with one custom domain, used as the "before" for edits.
  static func base() -> Module {
    var module = TS.module(.gaming)
    module.webFilter.customDomains = ["games.example"]
    return module
  }

  @Test(arguments: 0..<weakeningEdits.count)
  func classifiesWeakenings(index: Int) {
    let (_, edit, reason) = Self.weakeningEdits[index]
    var proposed = Self.base()
    edit(&proposed)
    let result = ModuleEditClassifier.classify(from: Self.base(), to: proposed, targetsRemoved: nil)
    #expect(result.weakenings.contains(reason))
  }

  @Test func nudgeSpecificWeakenings() {
    let before = TS.module(.social)
    var cap = before
    cap.nudge.openCap = 20
    #expect(ModuleEditClassifier.classify(from: before, to: cap).weakenings == [.raiseOpenCap])
    var pause = before
    pause.nudge.pauseSeconds = 3
    #expect(ModuleEditClassifier.classify(from: before, to: pause).weakenings == [.shortenPause])
  }

  @Test func webFilterOffIsWeakening() {
    let before = TS.module(.porn)
    var after = before
    after.webFilter.adultFilter = false
    #expect(ModuleEditClassifier.classify(from: before, to: after).weakenings == [.webFilterOff])
  }

  @Test func strengtheningsAreNotWeakenings() {
    let before = TS.module(.gaming)
    var stricter = before
    stricter.level = .lockdown
    stricter.commit.allowanceMinutes = 10
    stricter.webFilter.customDomains = ["new.example"]
    let result = ModuleEditClassifier.classify(from: before, to: stricter, targetsRemoved: 0)
    #expect(!result.isWeakening)
    #expect(result.strengthens)
  }

  @Test func addingTargetsNeedsZeroRemovedHint() {
    let before = TS.module(.gaming)
    var after = before
    after.targets = TS.targets(apps: 5, tag: 2)
    #expect(!ModuleEditClassifier.classify(from: before, to: after, targetsRemoved: 0).isWeakening)
    // Unknown removal count → fail safe: weakening.
    #expect(ModuleEditClassifier.classify(from: before, to: after, targetsRemoved: nil).isWeakening)
    // Swap: same counts, one removed.
    var swapped = before
    swapped.targets = TS.targets(tag: 9)
    #expect(
      ModuleEditClassifier.classify(from: before, to: swapped, targetsRemoved: 1).weakenings == [
        .removeTargets
      ])
    // Counts fell even though the hint claims nothing was removed → still a weakening.
    var fewer = before
    fewer.targets = TS.targets(apps: 1)
    #expect(ModuleEditClassifier.classify(from: before, to: fewer, targetsRemoved: 0).isWeakening)
  }

  /// Build 8 (phone test 2026-12-11): the app passes the picker's removed count through `AppModel.commit`. Pinned
  /// here so that hand-off cannot change the rule: unknown → fail safe, exactly `remove_targets`; a known 0 with
  /// targets added → a strengthening, no gate.
  @Test func build8_changedSelectionWithUnknownRemovedCountIsRemoveTargets() {
    let before = TS.module(.porn)
    var after = before
    after.targets = TS.targets(apps: 5, tag: 2)
    let result = ModuleEditClassifier.classify(from: before, to: after, targetsRemoved: nil)
    #expect(result.weakenings == [.removeTargets])
    #expect(result.isWeakening)
    // The default argument is the same fail-safe nil.
    #expect(ModuleEditClassifier.classify(from: before, to: after) == result)
  }

  @Test func build8_zeroRemovedWithTargetsAddedIsNotAWeakening() {
    let before = TS.module(.porn)
    var after = before
    after.targets = TS.targets(apps: 5, categories: 2, web: 1, tag: 2)
    let result = ModuleEditClassifier.classify(from: before, to: after, targetsRemoved: 0)
    #expect(result.weakenings.isEmpty)
    #expect(!result.isWeakening)
    #expect(result.strengthens)
  }

  @Test func renamingCustomLabelIsNeutral() {
    var before = TS.module(.custom1)
    before.customLabel = "Reddit"
    var after = before
    after.customLabel = "News"
    #expect(ModuleEditClassifier.classify(from: before, to: after).isNeutral)
  }

  // MARK: Gates

  func gate(
    _ current: Module, _ proposed: Module, partner: Bool = true, opens: Int = 0, removed: Int? = 0,
    now: Date = TS.now
  ) -> ChangeGate {
    ChangePolicy.gate(
      from: current, to: proposed, hasPartner: partner, commitOpensToday: opens,
      targetsRemoved: removed, now: now,
      calendar: TS.cal)
  }

  @Test(arguments: [Level.nudge, .commit])
  func strengtheningAppliesNow(level: Level) {
    let current = TS.module(.social, level: level)
    var proposed = current
    proposed.level = .commit == level ? .lockdown : .commit
    if proposed.level == .lockdown { proposed.lockPeriod = TS.lock(days: 1) }
    #expect(gate(current, proposed, partner: false) == .applyNow)
  }

  @Test func nudgeWeakeningNeedsPause() {
    let current = TS.module(.social)
    var proposed = current
    proposed.nudge.openCap = 30
    #expect(gate(current, proposed) == .nudgePause(seconds: 8))
  }

  @Test(arguments: zip([0, 1, 5, 9], [30, 60, 900, 900]))
  func commitWeakeningNeedsCurrentCooldownAndReason(opens: Int, seconds: Int) {
    let current = TS.module(.gaming)
    var proposed = current
    proposed.level = .nudge
    #expect(
      gate(current, proposed, opens: opens)
        == .commitCooldown(seconds: seconds, reasonMinimumCharacters: 15))
  }

  @Test func lockdownWeakeningWithPartnerOffersApprovalOrDelay() {
    let current = TS.module(.gambling)
    var proposed = current
    proposed.level = .commit
    #expect(gate(current, proposed) == .partnerApprovalOrDelay(delayUntil: TS.now + TS.hours(24)))
  }

  @Test func lockdownWeakeningWithoutPartnerIsDelayOnlyAfterLockEnds() {
    let lock = TS.lock(days: 1)
    let current = TS.module(.gambling, lock: lock)
    var proposed = current
    proposed.level = .commit
    let afterLock = lock.end + 60
    #expect(
      gate(current, proposed, partner: false, now: afterLock)
        == .delayOnly(delayUntil: afterLock + TS.hours(24)))
  }

  @Test func activeLockPeriodBlocksEveryWeakening() {
    let lock = TS.lock(days: 30)
    let current = TS.module(.porn, lock: lock)
    let relevant = [0, 1, 2, 6].map { Self.weakeningEdits[$0].1 }
    for edit in relevant + [{ $0.webFilter.adultFilter = false }] {
      var proposed = current
      edit(&proposed)
      #expect(
        gate(current, proposed, removed: nil) == .rejected(.lockPeriodActive(until: lock.end)))
      #expect(
        gate(current, proposed, partner: false, removed: nil)
          == .rejected(.lockPeriodActive(until: lock.end)))
    }
    #expect(
      ChangePolicy.deleteGate(
        current, hasPartner: true, commitOpensToday: 0, now: TS.now, calendar: TS.cal)
        == .rejected(.lockPeriodActive(until: lock.end)))
  }

  @Test func activeLockPeriodCannotBeShortenedOrRemoved() throws {
    let lock = TS.lock(days: 30)
    let current = TS.module(.porn, lock: lock)
    var shorter = current
    shorter.lockPeriod = TS.lock(days: 7)
    #expect(gate(current, shorter) == .rejected(.lockPeriodCannotBeShortened))
    var removed = current
    removed.lockPeriod = nil
    #expect(gate(current, removed) == .rejected(.lockPeriodCannotBeShortened))
    var extended = current
    extended.lockPeriod = try lock.extended(
      to: lock.end + TS.hours(240), now: TS.now, calendar: TS.cal)
    #expect(gate(current, extended) == .applyNow)
    var moreTargets = current
    moreTargets.targets = TS.targets(apps: 10, tag: 3)
    #expect(gate(current, moreTargets) == .applyNow)
  }

  @Test func lockdownWithoutPartnerNeedsLockPeriod() {
    let current = TS.module(.social)
    var proposed = current
    proposed.level = .lockdown
    #expect(
      gate(current, proposed, partner: false) == .rejected(.lockdownWithoutPartnerNeedsLockPeriod))
    #expect(gate(current, proposed, partner: true) == .applyNow)
    proposed.lockPeriod = TS.lock(days: 7)
    #expect(gate(current, proposed, partner: false) == .applyNow)
  }

  @Test func expiredLockWithoutPartnerRequiresNewPeriodOnNextEdit() {
    let lock = TS.lock(days: 1)
    let current = TS.module(.gambling, lock: lock)
    var proposed = current
    proposed.targets = TS.targets(apps: 9, tag: 4)
    #expect(
      gate(current, proposed, partner: false, now: lock.end + 1)
        == .rejected(.lockdownWithoutPartnerNeedsLockPeriod))
  }

  @Test func invalidProposalRejected() {
    let current = TS.module(.social)
    var proposed = current
    proposed.nudge.pauseSeconds = 99
    #expect(gate(current, proposed) == .rejected(.invalidPause))
  }

  @Test func deleteIsAWeakeningOfTheCurrentLevel() {
    #expect(
      ChangePolicy.deleteGate(
        TS.module(.social), hasPartner: true, commitOpensToday: 0, now: TS.now, calendar: TS.cal)
        == .nudgePause(seconds: 8))
    #expect(
      ChangePolicy.deleteGate(
        TS.module(.gambling), hasPartner: true, commitOpensToday: 0, now: TS.now, calendar: TS.cal)
        == .partnerApprovalOrDelay(delayUntil: TS.now + TS.hours(24)))
  }

  /// PA-5 (owner decision 2026-12-04): unpairing has no gate at any level. What the rule reports is what it leaves
  /// behind: enabled Lockdown modules without an active lock period (LV-12).
  @Test func unpairLeavesLockdownModulesThatNeedALockPeriod() {
    #expect(
      ChangePolicy.lockdownSlotsLeftByUnpair(
        modules: [TS.module(.social), TS.module(.gaming)], now: TS.now) == [])
    let locked = TS.module(.gambling, lock: TS.lock(days: 7))
    var disabled = TS.module(.custom1, level: .lockdown)
    disabled.isEnabled = false
    #expect(
      ChangePolicy.lockdownSlotsLeftByUnpair(
        modules: [TS.module(.porn), locked, disabled, TS.module(.social, level: .lockdown)],
        now: TS.now) == [.social, .porn])
    // A lock period that has ended no longer covers the module.
    #expect(
      ChangePolicy.lockdownSlotsLeftByUnpair(
        modules: [locked], now: (locked.lockPeriod?.end ?? TS.now) + 1) == [.gambling])
  }

  /// After unpairing, a Lockdown module is not easier to leave: an edit that stays at Lockdown needs a lock
  /// period (LV-12), and lowering the level waits 24 h with nobody to approve it sooner (LV-11).
  @Test func partnerlessLockdownAfterUnpairStaysProtective() {
    let current = TS.module(.porn)
    var moreTargets = current
    moreTargets.targets = TS.targets(apps: 9, tag: 4)
    #expect(
      gate(current, moreTargets, partner: false)
        == .rejected(.lockdownWithoutPartnerNeedsLockPeriod))
    var lower = current
    lower.level = .commit
    #expect(gate(current, lower, partner: false) == .delayOnly(delayUntil: TS.now + TS.hours(24)))
    var withLock = current
    withLock.lockPeriod = TS.lock(days: 7)
    #expect(gate(current, withLock, partner: false) == .applyNow)
  }

  // MARK: Pending weakening (LV-11)

  func weakened(_ module: Module) -> Module {
    var copy = module
    copy.level = .commit
    return copy
  }

  func pendingFor(_ current: Module, _ proposed: Module? = nil, at date: Date = TS.now)
    -> PendingChange
  {
    PendingChange(base: current, proposed: proposed ?? weakened(current), requestedAt: date)
  }

  func matured(
    _ pending: inout PendingChanges, _ current: Module, at date: Date, partner: Bool = true
  ) -> PendingResolution {
    pending.takeMatured(current: [current.id: current], hasPartner: partner, now: date)
  }

  @Test func pendingChangeMaturesAfter24Hours() {
    let current = TS.module(.gambling)
    var pending = PendingChanges()
    pending.submit(pendingFor(current))
    #expect(matured(&pending, current, at: TS.now + TS.hours(24) - 1) == PendingResolution())
    let ready = matured(&pending, current, at: TS.now + TS.hours(24))
    #expect(ready.apply.map(\.proposed.level) == [.commit])
    #expect(ready.dropped.isEmpty)
    #expect(pending.bySlot.isEmpty)
  }

  @Test func newerWeakeningReplacesAndRestartsDelay() {
    let current = TS.module(.gambling)
    var pending = PendingChanges()
    pending.submit(pendingFor(current))
    var nudge = current
    nudge.level = .nudge
    pending.submit(pendingFor(current, nudge, at: TS.now + TS.hours(20)))
    #expect(pending.bySlot.count == 1)
    #expect(matured(&pending, current, at: TS.now + TS.hours(24)).apply.isEmpty)
    let ready = matured(&pending, current, at: TS.now + TS.hours(44))
    #expect(ready.apply.first?.proposed.level == .nudge)
  }

  @Test func lockPeriodBlocksMaturityWhileActive() {
    // The pending change was computed against a module whose (later-set) lock is part of its base.
    let current = TS.module(.gambling, lock: TS.lock(days: 7))
    var pending = PendingChanges()
    pending.submit(pendingFor(current))
    #expect(matured(&pending, current, at: TS.now + TS.hours(25)) == PendingResolution())
    let end = current.lockPeriod!.end
    #expect(matured(&pending, current, at: end).apply.count == 1)
  }

  /// Review finding: an edit applied during the delay without `moduleEdited` must drop the stale snapshot, never
  /// apply it over the newer settings.
  @Test func strengtheningDuringDelayDropsTheStaleSnapshot() {
    let current = TS.module(.gambling, targets: TS.targets(apps: 3))
    var pending = PendingChanges()
    var narrowed = current
    narrowed.schedule = .windows([
      ScheduleWindow(weekdays: [.friday], startMinute: 0, endMinute: 600)
    ])
    pending.submit(pendingFor(current, narrowed))
    var edited = current
    edited.targets = TS.targets(apps: 10, tag: 2)
    let result = matured(&pending, edited, at: TS.now + TS.hours(25))
    #expect(result.apply.isEmpty)
    #expect(result.dropped.map(\.reason) == [.moduleChanged])
    #expect(pending.bySlot.isEmpty)
    // Setting a lock period after the request is also an edit: the change is dropped.
    var pending2 = PendingChanges()
    pending2.submit(pendingFor(current))
    var locked = current
    locked.lockPeriod = TS.lock(days: 7, from: TS.now + TS.hours(1))
    #expect(matured(&pending2, locked, at: TS.now + TS.hours(25)).dropped.count == 1)
  }

  @Test func pendingChangeForMissingModuleIsDropped() {
    let current = TS.module(.gambling)
    var pending = PendingChanges()
    pending.submit(pendingFor(current))
    let result = pending.takeMatured(current: [:], hasPartner: true, now: TS.now + TS.hours(25))
    #expect(result.apply.isEmpty)
    #expect(result.dropped.map(\.reason) == [.moduleMissing])
  }

  /// LV-12 re-checked at apply time: after unpairing, a matured change that leaves Lockdown without a lock period
  /// is dropped instead of applied.
  @Test func maturedChangeRevalidatesLV12() {
    let current = TS.module(.gambling)
    var stillLockdown = current
    stillLockdown.targets = TS.targets(apps: 2)
    var pending = PendingChanges()
    pending.submit(pendingFor(current, stillLockdown))
    let result = matured(&pending, current, at: TS.now + TS.hours(25), partner: false)
    #expect(result.apply.isEmpty)
    #expect(
      result.dropped.map(\.reason) == [.noLongerValid(.lockdownWithoutPartnerNeedsLockPeriod)])
  }

  @Test func cancelApproveAndEditRemovePending() throws {
    let current = TS.module(.porn)
    var pending = PendingChanges()
    #expect(throws: RuleError.noPendingChange) {
      var copy = PendingChanges()
      try copy.cancel(.porn)
    }
    pending.submit(pendingFor(current))
    try pending.cancel(.porn)
    pending.submit(pendingFor(current))
    let approved = try pending.approve(.porn, current: current, hasPartner: true, now: TS.now)
    #expect(approved.level == .commit)
    let empty = pending
    #expect(throws: RuleError.noPendingChange) {
      var copy = empty
      _ = try copy.approve(.porn, current: current, hasPartner: true, now: TS.now)
    }
    pending.submit(pendingFor(current))
    var edited = current
    edited.targets = TS.targets(apps: 9, tag: 3)
    #expect(throws: RuleError.pendingChangeOutdated) {
      _ = try pending.approve(.porn, current: edited, hasPartner: true, now: TS.now)
    }
    pending.submit(pendingFor(current))
    let dropped = pending.moduleEdited(.porn)
    let droppedAgain = pending.moduleEdited(.porn)
    #expect(dropped)
    #expect(!droppedAgain)
  }

  @Test func clockForwardWithServerAnchorDoesNotMatureEarly() {
    let current = TS.module(.gambling)
    var reference = TimeReference()
    reference.recordServerTime(TS.now, uptime: 100)
    var pending = PendingChanges()
    pending.submit(pendingFor(current))
    let trusted = reference.trustedNow(deviceNow: TS.now + TS.hours(48), uptime: 100 + TS.hours(1))
    #expect(matured(&pending, current, at: trusted) == PendingResolution())
  }

  /// LV-8 / LV-11 (review finding): without any server anchor, a forward clock does not mature a weakening early.
  @Test func clockForwardWithoutAnchorDoesNotMatureEarly() {
    let current = TS.module(.gambling)
    var reference = TimeReference()
    reference.observe(deviceNow: TS.now, uptime: 500)
    var pending = PendingChanges()
    pending.submit(pendingFor(current))
    let trusted = reference.trustedNow(deviceNow: TS.now + TS.hours(48), uptime: 500 + TS.hours(1))
    #expect(trusted == TS.now + TS.hours(1))
    #expect(matured(&pending, current, at: trusted) == PendingResolution())
    // After 24 h of real (monotonic) time it matures, whatever the wall clock says.
    let later = reference.trustedNow(deviceNow: TS.now - TS.hours(100), uptime: 500 + TS.hours(24))
    #expect(matured(&pending, current, at: later).apply.count == 1)
  }

  // MARK: Review regressions: identity, lock bounds, inactive-level settings

  @Test func changingModuleIdentityIsRejected() {
    let current = TS.module(.gaming)
    var proposed = current
    proposed.id = .custom1
    #expect(gate(current, proposed) == .rejected(.moduleIdentityChanged))
  }

  @Test func backdatedNewLockPeriodIsRejected() throws {
    let current = TS.module(.porn, level: .commit)
    var proposed = current
    proposed.level = .lockdown
    proposed.lockPeriod = try LockPeriod.make(
      start: TS.now - TS.hours(24) + 1, end: TS.now + 1, calendar: TS.cal)
    #expect(gate(current, proposed, partner: false) == .rejected(.lockPeriodMustStartNow))
  }

  @Test func futureStartLockPeriodCannotReplaceAnActiveOne() throws {
    let current = TS.module(.porn, lock: TS.lock(days: 7))
    var proposed = current
    proposed.lockPeriod = try LockPeriod.make(
      start: TS.now + TS.hours(24 * 3650), days: 365, calendar: TS.cal)
    #expect(gate(current, proposed, partner: false) == .rejected(.lockPeriodChangeNotAnExtension))
    // A future-start period as a brand-new lock is refused too.
    let open = TS.module(.porn, level: .commit)
    var future = open
    future.level = .lockdown
    future.lockPeriod = try LockPeriod.make(start: TS.now + TS.hours(48), days: 7, calendar: TS.cal)
    #expect(gate(open, future, partner: false) == .rejected(.lockPeriodMustStartNow))
  }

  @Test func extensionBeyondOneYearFromNowIsRejected() throws {
    let lock = TS.lock(days: 300, from: TS.now - TS.hours(24 * 200))
    let current = TS.module(.porn, lock: lock)
    var proposed = current
    proposed.lockPeriod = try lock.extended(
      to: TS.now + TS.hours(24 * 300), now: TS.now, calendar: TS.cal)
    #expect(gate(current, proposed) == .applyNow)
    let tooFar = try lock.extended(
      to: TS.now + TS.hours(24 * 400), now: TS.now + TS.hours(24 * 100), calendar: TS.cal)
    proposed.lockPeriod = tooFar
    #expect(gate(current, proposed) == .rejected(.lockPeriodTooLong))
  }

  @Test func newLockPeriodWithinToleranceIsAccepted() throws {
    let current = TS.module(.porn, level: .commit)
    var proposed = current
    proposed.level = .lockdown
    proposed.lockPeriod = TS.lock(days: 1, from: TS.now - 60)
    #expect(gate(current, proposed, partner: false) == .applyNow)
  }

  @Test func inactiveLevelSettingsAreStillWeakenings() {
    let current = TS.module(.gambling)  // Lockdown with a partner
    var allowance = current
    allowance.commit.allowanceMinutes = 480
    allowance.commit.cooldownBaseSeconds = 15
    #expect(
      gate(current, allowance) == .partnerApprovalOrDelay(delayUntil: TS.now + TS.hours(24)))
    #expect(
      ModuleEditClassifier.classify(from: current, to: allowance).weakenings
        == [.raiseAllowance, .shortenCooldown])
    var lowered = allowance
    lowered.level = .commit
    #expect(
      ModuleEditClassifier.classify(from: current, to: lowered).weakenings
        == [.lowerLevel, .raiseAllowance, .shortenCooldown])
    let commit = TS.module(.gaming)
    var nudgeSettings = commit
    nudgeSettings.nudge.openCap = 50
    nudgeSettings.nudge.pauseSeconds = 3
    #expect(
      ModuleEditClassifier.classify(from: commit, to: nudgeSettings).weakenings
        == [.raiseOpenCap, .shortenPause])
  }
}
