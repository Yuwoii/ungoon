import Foundation

/// LV-10: every kind of weakening UngoonCore recognises (**Proposed — owner to confirm** the list).
public enum WeakeningReason: String, Sendable, Codable, Hashable, CaseIterable, Comparable {
  case lowerLevel
  case disableModule
  case deleteModule
  case removeTargets
  case raiseAllowance
  case raiseOpenCap
  case narrowSchedule
  case shortenPause
  case shortenCooldown
  case webFilterOff
  case removeCustomDomain
  // Unpairing is not a weakening (owner decision 2026-12-04, PA-5): the former `unpairWithLockdown` reason was
  // retired together with `unpair_with_lockdown` in `api/openapi.yaml`.

  public static func < (lhs: Self, rhs: Self) -> Bool {
    (allCases.firstIndex(of: lhs) ?? 0) < (allCases.firstIndex(of: rhs) ?? 0)
  }
}

/// Result of comparing two versions of a module (LV-9, LV-10).
public struct ChangeClassification: Sendable, Hashable {
  /// Sorted, unique.
  public let weakenings: [WeakeningReason]
  /// `true` if anything got stricter (alongside or without weakenings).
  public let strengthens: Bool

  public var isWeakening: Bool { !weakenings.isEmpty }
  /// No difference that matters for strictness (e.g. renaming a Custom label).
  public var isNeutral: Bool { weakenings.isEmpty && !strengthens }
}

/// LV-9 / LV-10: classifies an edit.
///
/// Targets are opaque, so UngoonCore cannot see *which* tokens changed. The picker wrapper (which can compare tokens
/// on device) passes `targetsRemoved`. Rule: a changed selection is a removal (weakening) unless `targetsRemoved == 0`
/// is supplied **and** no per-type count fell — fail safe when unknown (MO-2).
/// Lock periods: a new or longer period is a strengthening; shortening/removing an *active* one is rejected by
/// `ChangePolicy` (LV-8) and removing an ended one is neutral, so the classifier never reports it as a weakening.
public enum ModuleEditClassifier {
  public static func classify(from old: Module, to new: Module, targetsRemoved: Int? = nil)
    -> ChangeClassification
  {
    var weak = Set<WeakeningReason>()
    var stronger = false

    if new.level < old.level {
      weak.insert(.lowerLevel)
    } else if new.level > old.level {
      stronger = true
    }
    if old.isEnabled && !new.isEnabled {
      weak.insert(.disableModule)
    } else if !old.isEnabled && new.isEnabled {
      stronger = true
    }

    if old.targets != new.targets {
      let countsFell = !new.targets.counts.isAtLeast(old.targets.counts)
      if countsFell || targetsRemoved != 0 { weak.insert(.removeTargets) }
      if new.targets.counts.total > old.targets.counts.total || (targetsRemoved == 0 && !countsFell)
      {
        stronger = true
      }
    }

    // Every level's settings are compared, whatever the current level: a Commit allowance raised while the module
    // sits at Lockdown is still a weakening, so it cannot be smuggled in before a later "lower level" (LV-10).
    if new.commit.allowanceMinutes > old.commit.allowanceMinutes { weak.insert(.raiseAllowance) }
    if new.commit.allowanceMinutes < old.commit.allowanceMinutes { stronger = true }
    if new.commit.cooldownBaseSeconds < old.commit.cooldownBaseSeconds
      || new.commit.cooldownCapSeconds < old.commit.cooldownCapSeconds
    {
      weak.insert(.shortenCooldown)
    }
    if new.commit.cooldownBaseSeconds > old.commit.cooldownBaseSeconds
      || new.commit.cooldownCapSeconds > old.commit.cooldownCapSeconds
    {
      stronger = true
    }
    if new.nudge.openCap > old.nudge.openCap { weak.insert(.raiseOpenCap) }
    if new.nudge.openCap < old.nudge.openCap { stronger = true }
    if new.nudge.pauseSeconds < old.nudge.pauseSeconds { weak.insert(.shortenPause) }
    if new.nudge.pauseSeconds > old.nudge.pauseSeconds { stronger = true }

    if !old.schedule.isCovered(by: new.schedule) { weak.insert(.narrowSchedule) }
    if !new.schedule.isCovered(by: old.schedule) { stronger = true }

    let oldWeb = old.webFilter
    let newWeb = new.webFilter
    if (oldWeb.adultFilter && !newWeb.adultFilter) || (oldWeb.gamblingList && !newWeb.gamblingList)
    {
      weak.insert(.webFilterOff)
    }
    if (!oldWeb.adultFilter && newWeb.adultFilter) || (!oldWeb.gamblingList && newWeb.gamblingList)
    {
      stronger = true
    }
    if !oldWeb.customDomains.isSubset(of: newWeb.customDomains) { weak.insert(.removeCustomDomain) }
    if !newWeb.customDomains.isSubset(of: oldWeb.customDomains) { stronger = true }

    switch (old.lockPeriod, new.lockPeriod) {
    case (let before?, let after?) where after.end > before.end: stronger = true
    case (nil, .some): stronger = true
    default: break
    }

    return ChangeClassification(weakenings: weak.sorted(), strengthens: stronger)
  }
}

/// What the user must go through before a proposed edit applies (LV-9 … LV-12, MO-5, WB-5).
public enum ChangeGate: Sendable, Equatable {
  /// LV-9 (strengthening / neutral) — apply immediately.
  case applyNow
  /// LV-10 at Nudge: the module's pause (LV-2), then confirm.
  case nudgePause(seconds: Int)
  /// LV-10 at Commit: the current cooldown step (counting as an open, LV-4) + a typed reason (LV-5).
  case commitCooldown(seconds: Int, reasonMinimumCharacters: Int)
  /// LV-11 with a partner: "Ask partner" now, or "Wait 24 h" until `delayUntil`.
  case partnerApprovalOrDelay(delayUntil: Date)
  /// LV-11 without a partner: only the 24 h delay.
  case delayOnly(delayUntil: Date)
  /// Not allowed at all.
  case rejected(RuleError)
}

/// The weakening-gate rule (LV-9 … LV-12). The **current** level decides the gate (LV-10: "weakening follows the
/// current level").
///
/// 0. A change of module identity (slot) → rejected `moduleIdentityChanged`.
/// 1. Invalid proposals are rejected (`Module.validate`).
/// 2. LV-8 lock periods, whenever the proposed period differs from the current one:
///    - while a period is active it can only be **extended**: same start, same or later end, end ≤ now + 365 days
///      (`LockPeriod.extended`); removing it while staying at Lockdown, or shortening it → rejected;
///    - otherwise a new period must start at `now` and end between start + 1 day and now + 365 days
///      (`LockPeriod.validateNew`), so backdated or future-dated periods never pass.
/// 3. LV-12: a proposal at Lockdown with no partner and no active lock period → rejected
///    (`lockdownWithoutPartnerNeedsLockPeriod`), whether or not it is a weakening.
/// 4. Not a weakening → `applyNow` (LV-9).
/// 5. Weakening at Lockdown with an active lock period → rejected `lockPeriodActive(until:)` (LV-11).
/// 6. Weakening at Lockdown → partner approval or 24 h delay (delay only without a partner) (LV-11).
/// 7. Weakening at Commit → the runtime's current cooldown step + reason; passing it counts as an open
///    (`ModuleRuntime.completeWeakeningCooldown`, LV-10). **Proposed — owner to confirm.**
/// 8. Weakening at Nudge → the pause + confirm (LV-10). **Proposed — owner to confirm.**
///
/// `now` must be the trusted time (`TimeReference.trustedNow`, SC-6).
public enum ChangePolicy {
  public static func gate(
    from current: Module,
    to proposed: Module,
    hasPartner: Bool,
    runtime: ModuleRuntime?,
    targetsRemoved: Int? = nil,
    now: Date,
    calendar: Calendar
  ) -> ChangeGate {
    gate(
      from: current, to: proposed, hasPartner: hasPartner,
      commitOpensToday: runtime?.usage.commitOpens ?? 0, targetsRemoved: targetsRemoved, now: now,
      calendar: calendar)
  }

  /// Test seam: the same gate with a raw open count (the app passes the runtime).
  static func gate(
    from current: Module,
    to proposed: Module,
    hasPartner: Bool,
    commitOpensToday: Int,
    targetsRemoved: Int? = nil,
    now: Date,
    calendar: Calendar
  ) -> ChangeGate {
    guard proposed.id == current.id else { return .rejected(.moduleIdentityChanged) }
    do { try proposed.validate() } catch { return .rejected(error) }

    if proposed.lockPeriod != current.lockPeriod {
      let activeLock = current.hasActiveLockPeriod(at: now) ? current.lockPeriod : nil
      switch (activeLock, proposed.lockPeriod) {
      case (let lock?, let next?):
        guard next.start == lock.start else { return .rejected(.lockPeriodChangeNotAnExtension) }
        guard next.end >= lock.end else { return .rejected(.lockPeriodCannotBeShortened) }
        do {
          guard try lock.extended(to: next.end, now: now, calendar: calendar) == next else {
            return .rejected(.lockPeriodChangeNotAnExtension)
          }
        } catch { return .rejected(error) }
      case (.some, nil):
        if proposed.level == .lockdown { return .rejected(.lockPeriodCannotBeShortened) }
      case (nil, let next?):
        do { try next.validateNew(now: now, calendar: calendar) } catch { return .rejected(error) }
      case (nil, nil):
        break
      }
    }

    if proposed.level == .lockdown && proposed.isEnabled && !hasPartner
      && !proposed.hasActiveLockPeriod(at: now)
    {
      return .rejected(.lockdownWithoutPartnerNeedsLockPeriod)
    }

    let classification = ModuleEditClassifier.classify(
      from: current, to: proposed, targetsRemoved: targetsRemoved)
    guard classification.isWeakening else { return .applyNow }

    let delayUntil = now.addingTimeInterval(RuleConstants.lockdownWeakeningDelaySeconds)
    switch current.level {
    case .lockdown:
      if current.hasActiveLockPeriod(at: now), let end = current.lockPeriod?.end {
        return .rejected(.lockPeriodActive(until: end))
      }
      return hasPartner
        ? .partnerApprovalOrDelay(delayUntil: delayUntil) : .delayOnly(delayUntil: delayUntil)
    case .commit:
      return .commitCooldown(
        seconds: CommitCooldown.cooldown(forOpenIndex: commitOpensToday, settings: current.commit),
        reasonMinimumCharacters: RuleConstants.commitReasonMinimumCharacters)
    case .nudge:
      return .nudgePause(seconds: current.nudge.pauseSeconds)
    }
  }

  /// MO-5: deleting a module is a weakening of that module; same gate as disabling it.
  public static func deleteGate(
    _ module: Module, hasPartner: Bool, runtime: ModuleRuntime?, now: Date, calendar: Calendar
  ) -> ChangeGate {
    deleteGate(
      module, hasPartner: hasPartner, commitOpensToday: runtime?.usage.commitOpens ?? 0, now: now,
      calendar: calendar)
  }

  /// Test seam (see `gate`).
  static func deleteGate(
    _ module: Module, hasPartner: Bool, commitOpensToday: Int, now: Date, calendar: Calendar
  ) -> ChangeGate {
    var disabled = module
    disabled.isEnabled = false
    return gate(
      from: module, to: disabled, hasPartner: hasPartner, commitOpensToday: commitOpensToday,
      now: now,
      calendar: calendar)
  }

  /// PA-5 (owner decision 2026-12-04): unpairing is **always allowed and takes effect at once**, for either side
  /// and at every level. It is not a weakening: no gate, no partner approval, no 24 h delay. The other person is
  /// told with a tamper-style alert instead (states and a timestamp only, brief D7).
  ///
  /// What unpairing leaves behind (LV-12): every enabled Lockdown module without an active lock period keeps
  /// blocking, has nobody to approve an unlock, and needs a lock period or a lower level at its next edit (`gate`
  /// rule 3; lowering the level is then a `delayOnly` 24 h weakening). Returns those slots in slot order, so the
  /// unpair screen can say so before the user confirms. An empty result changes nothing about unpairing itself.
  public static func lockdownSlotsLeftByUnpair(modules: [Module], now: Date) -> [ModuleSlot] {
    modules
      .filter { $0.isEnabled && $0.level == .lockdown && !$0.hasActiveLockPeriod(at: now) }
      .map(\.id)
      .sorted()
  }
}

/// LV-11: a weakening waiting out its 24 h delay.
///
/// It stores the module it was computed against (`base`). If the live module differs from `base` when the change
/// would apply, the change is **dropped** (and reported), never applied over the newer settings.
public struct PendingChange: Sendable, Codable, Hashable {
  public let slot: ModuleSlot
  /// The module as it was when the weakening was requested.
  public let base: Module
  public let proposed: Module
  public let requestedAt: Date
  public let appliesAt: Date

  public init(base: Module, proposed: Module, requestedAt: Date) {
    self.slot = proposed.id
    self.base = base
    self.proposed = proposed
    self.requestedAt = requestedAt
    self.appliesAt = requestedAt.addingTimeInterval(RuleConstants.lockdownWeakeningDelaySeconds)
  }

  /// The live module is still the one the change was computed against.
  public func isCurrent(_ current: Module) -> Bool {
    base.id == proposed.id && current == base
  }

  /// Matured: the 24 h have passed by trusted time, the module is unchanged since the request, and it has no
  /// active lock period (a lock period set after the request blocks it until it ends, LV-11).
  public func isMature(current: Module, now: Date) -> Bool {
    now >= appliesAt && isCurrent(current) && !current.hasActiveLockPeriod(at: now)
  }

  /// Re-checks the change at apply time: still current, still valid, LV-12 still satisfied.
  public func validateForApply(current: Module, hasPartner: Bool, now: Date) throws(RuleError) {
    guard isCurrent(current) else { throw .pendingChangeOutdated }
    try proposed.validate()
    if proposed.level == .lockdown && proposed.isEnabled && !hasPartner
      && !proposed.hasActiveLockPeriod(at: now)
    {
      throw .lockdownWithoutPartnerNeedsLockPeriod
    }
  }
}

/// Why a pending weakening was dropped instead of applied (LV-11).
public enum PendingDropReason: Sendable, Hashable {
  /// The module was deleted.
  case moduleMissing
  /// The module was edited after the request; the change was computed against old settings.
  case moduleChanged
  /// The proposal no longer passes validation or LV-12 (e.g. after unpairing).
  case noLongerValid(RuleError)
}

/// A pending weakening removed without being applied.
public struct DroppedChange: Sendable, Hashable {
  public let change: PendingChange
  public let reason: PendingDropReason
}

/// Result of `PendingChanges.takeMatured`.
public struct PendingResolution: Sendable, Hashable {
  /// Matured and re-validated: apply these, in slot order.
  public var apply: [PendingChange] = []
  /// Removed without applying (tell the user; nothing is weakened).
  public var dropped: [DroppedChange] = []
}

/// LV-11: at most one pending weakening per module.
///
/// - A new weakening for the same module **replaces** the older one and its 24 h restart.
/// - The user may cancel at any time.
/// - A partner approval applies the change at once and removes it (only if the module is unchanged).
/// - Any other edit of the module that applies while one is pending (e.g. a strengthening) **cancels** the pending
///   weakening, because it was computed against the old settings (**Proposed — owner to confirm**). The app calls
///   `moduleEdited`; independently, `takeMatured` and `approve` refuse a change whose `base` no longer matches.
public struct PendingChanges: Sendable, Codable, Hashable {
  public private(set) var bySlot: [ModuleSlot: PendingChange] = [:]

  public init() {}

  public mutating func submit(_ change: PendingChange) { bySlot[change.slot] = change }

  public mutating func cancel(_ slot: ModuleSlot) throws(RuleError) {
    guard bySlot.removeValue(forKey: slot) != nil else { throw .noPendingChange }
  }

  /// Another edit applied to `slot` → drop its pending weakening. Returns whether one was dropped.
  @discardableResult
  public mutating func moduleEdited(_ slot: ModuleSlot) -> Bool {
    bySlot.removeValue(forKey: slot) != nil
  }

  /// B1 / MO-7: the module's expired tokens were refreshed (`base` → `newBase`, only `targets` differ). The pending
  /// weakening is kept with the same request time (so the same `appliesAt`), re-based on the refreshed module, and
  /// its proposal re-based by `TokenRefreshRebase`. Returns nil when no change was pending or it did not belong to
  /// `oldBase` (then it stays as it is and drops as stale, like any outdated change).
  @discardableResult
  public mutating func rebaseAfterTokenRefresh(
    _ slot: ModuleSlot, oldBase: Module, newBase: Module
  ) -> TokenRefreshRebase.Outcome? {
    guard let change = bySlot[slot], change.base == oldBase else { return nil }
    let outcome = TokenRefreshRebase.rebase(
      proposed: change.proposed, before: oldBase.targets, refreshed: newBase.targets)
    bySlot[slot] = PendingChange(
      base: newBase, proposed: outcome.proposed, requestedAt: change.requestedAt)
    return outcome
  }

  /// LV-11 partner approval: returns the change to apply now. A change whose module was edited since the request
  /// is removed and refused (`pendingChangeOutdated`).
  public mutating func approve(_ slot: ModuleSlot, current: Module, hasPartner: Bool, now: Date)
    throws(RuleError) -> Module
  {
    guard let change = bySlot.removeValue(forKey: slot) else { throw .noPendingChange }
    try change.validateForApply(current: current, hasPartner: hasPartner, now: now)
    return change.proposed
  }

  /// Removes matured changes (to apply) and stale ones (to drop). A change is dropped as soon as its module is
  /// missing or differs from its `base`; a matured one is re-validated (validation + LV-12) before it is returned.
  ///
  /// - Parameter safariOnlySites: Step 7: each module's own sites that are in the Safari list only. A change that
  ///   removes one of them was computed against the module "holding" that site (`SafariOnlySiteRemoval`), so the
  ///   live module is compared the same way. The caller applies such a change by taking
  ///   `SafariOnlySiteRemoval.sites(removedFrom:to:safariOnly:)` off its own-site list.
  /// - Parameter isPartnerStateKnown: false while the app has not loaded the partner state yet (a cold launch, or
  ///   offline). `hasPartner == false` then only means "not known": a matured change that fails LV-12 for that
  ///   reason alone **stays pending** instead of being dropped, and is resolved by the next call that knows.
  public mutating func takeMatured(
    current: [ModuleSlot: Module], safariOnlySites: [ModuleSlot: Set<String>] = [:],
    hasPartner: Bool, isPartnerStateKnown: Bool = true, now: Date
  ) -> PendingResolution {
    var result = PendingResolution()
    for change in bySlot.values.sorted(by: { $0.slot < $1.slot }) {
      guard let live = current[change.slot] else {
        result.dropped.append(DroppedChange(change: change, reason: .moduleMissing))
        continue
      }
      let module = SafariOnlySiteRemoval.comparable(
        live, base: change.base, proposed: change.proposed,
        safariOnly: safariOnlySites[change.slot] ?? [])
      guard change.isCurrent(module) else {
        result.dropped.append(DroppedChange(change: change, reason: .moduleChanged))
        continue
      }
      guard change.isMature(current: module, now: now) else { continue }
      do {
        try change.validateForApply(current: module, hasPartner: hasPartner, now: now)
        result.apply.append(change)
      } catch {
        if error == .lockdownWithoutPartnerNeedsLockPeriod && !isPartnerStateKnown { continue }
        result.dropped.append(DroppedChange(change: change, reason: .noLongerValid(error)))
      }
    }
    for change in result.apply { bySlot.removeValue(forKey: change.slot) }
    for entry in result.dropped { bySlot.removeValue(forKey: entry.change.slot) }
    return result
  }
}
