import Foundation
import UngoonCore

/// What `AppModel.addOwnSite` did.
nonisolated enum OwnSiteAddResult: Sendable, Equatable {
  /// Added. `inScreenTime`: it is one of the first 10 and also blocked by Screen Time in every browser; false =
  /// Safari list only.
  case added(inScreenTime: Bool)
  /// Not a site name (M9-InvalidDomain); `suggestion` is what the user most likely meant, if anything.
  case invalid(suggestion: String?)
  /// The module already lists it.
  case duplicate
  /// The shared cap (`SafariBlockerRules.ownSiteCap`) is reached.
  case full
  /// The rules refused the edit of the module.
  case rejected(RuleError)
  /// There is no such module.
  case noModule
}

/// How one own site can be removed (`AppModel.ownSiteRemoval`). Either way it is the weakening
/// `remove_custom_domain` at the module's **current** level (LV-10, WB-5).
nonisolated enum OwnSiteRemoval: Sendable, Equatable {
  /// One of the Screen Time sites: the existing path. Route `proposed` through M7 for `gate`;
  /// `AppModel.commit(proposed)` then removes the site from Screen Time and from the Safari list.
  case screenTime(proposed: Module, gate: ChangeGate)
  /// In the Safari list only, so the module itself does not change. `holding` is the module as if it held the
  /// site: `WeakeningRequest(current: holding, proposed: proposed, gate: gate)` describes the change for M7. A gate
  /// that ends in one sitting (Nudge, Commit) calls `AppModel.removeSafariOnlyOwnSite` when it is passed. At
  /// Lockdown the removal waits like any weakening (LV-11): `AppModel.schedulePendingChange(proposed, from:
  /// holding)` or `AppModel.askPartner(current: holding, proposed:)`, and `AppModel` removes the site when the
  /// 24 h are over or the partner said yes.
  case safariOnly(holding: Module, proposed: Module, gate: ChangeGate)
}

// Step 7 (plan 09 §6.1, §6.4, §7.3; ADR-0003): how the app's device state drives the Safari content blocker. The
// store is `safariBlocker`; this file feeds it (what is on, which own sites) and acts on what it finds (tamper
// report, heartbeat). No site, list name or category leaves the phone here (D7): the partner side gets
// `TamperEventPayload.webBlockerOff(at:)` and the heartbeat's one state word.
extension AppModel {
  // MARK: Sync

  /// What the Safari list is built from right now: the web filters and own sites of the modules that are on and
  /// inside their schedule, the same modules whose web filter Screen Time holds (`WebFilterPlanner.plan`). An open
  /// (S10 / S6) or a partner grant does **not** take a module out: nothing would put the rules back when it ends
  /// while the app is closed.
  ///
  /// Whether Ungoon **wants** the list does not follow the schedule: a module that is switched on wants Safari's
  /// switch on at every hour (`isWantedOutsideSchedule`). The schedule only shapes the rule bytes. Otherwise every
  /// schedule edge would count as Ungoon's own change and reset the alert baseline, and a switch-off made outside
  /// the window would never be told to the partner (plan 09 §7.2: "was on, Ungoon did not change it").
  var safariBlockerInputs: SafariBlockerInputs {
    let enabled = moduleList.filter(\.isEnabled)
    let active = enabled.filter { $0.isActive(at: now, calendar: calendar) }
    let wantedByEnabled = SafariBlockerSync.expectedEnabled(
      categories: SafariBlockerCategory.enabled(by: enabled.map(\.webFilter)),
      ownSites: ownSites.domains(in: Set(enabled.map(\.id))))
    return SafariBlockerInputs(
      categories: SafariBlockerCategory.enabled(by: active.map(\.webFilter)),
      ownSites: ownSites.domains(in: Set(active.map(\.id))),
      isWantedOutsideSchedule: active.count < enabled.count && wantedByEnabled)
  }

  /// Rebuilds the rules for the current modules and reloads them when their bytes changed. Returns at once. Never
  /// from stored state that could not be read: an empty state would write "nothing is on" over the real rules.
  func startSafariBlockerSync(force: Bool = false) {
    guard !isStoredStateUnreadable, !isStoredStateDamaged else { return }
    safariBlocker.startSync(safariBlockerInputs, force: force)
  }

  /// The M9 row's "Try again": rebuild and reload even when nothing changed, then read the switch again.
  func retrySafariBlocker() async {
    startSafariBlockerSync(force: true)
    await safariBlocker.waitUntilIdle()
    await checkSafariBlocker()
  }

  // MARK: Detection

  /// Reads Safari's switch once and acts on the classifier's decision (plan 09 §7.2):
  /// - switched off in Settings while the list was wanted → the partner is told at once (`web_blocker_off`, a time
  ///   only), exactly once per episode;
  /// - back on after that → the heartbeat reports "on" and the server sends the quiet "protection restored";
  /// - not working → shown to the user only (`safariBlocker.state`), **never** the partner.
  ///
  /// Call it when the app comes back from Settings (setup, repair) as well. `heartbeatFollows`: the caller sends
  /// the heartbeat itself right after.
  @discardableResult
  func checkSafariBlocker(heartbeatFollows: Bool = false) async -> SafariBlockerTamperDecision {
    let decision = await safariBlocker.detect()
    switch decision {
    case .alertPartnerSwitchedOff:
      await report(.webBlockerOff(at: now))
    case .notifyPartnerRestored:
      if !heartbeatFollows { await sendHeartbeatIfPaired() }
    case .nothing, .showFaultToUser:
      break
    }
    return decision
  }

  // MARK: Own sites (WB-4, plan 09 §6.4)

  /// One module's own sites, oldest first (Screen Time and Safari-only ones).
  func ownSites(for slot: ModuleSlot) -> [String] { ownSites.sites(for: slot) }

  /// Distinct own sites across all modules, and how many more fit (the cap of 500 is shared).
  var ownSiteCount: Int { ownSites.allDomains.count }
  var ownSitesLeft: Int { ownSites.sitesLeft }

  /// Whether the site is one of the first 10, which Screen Time blocks in every browser.
  func isOwnSiteInScreenTime(_ domain: String, slot: ModuleSlot) -> Bool {
    modules[slot]?.webFilter.customDomains.contains(domain) ?? false
  }

  /// Adds an own site to a module: a strengthening, applied at once. While Screen Time has room (fewer than 10
  /// own sites in all) it goes through the module as before Step 7; after that it goes into the Safari list only.
  func addOwnSite(_ text: String, to slot: ModuleSlot) async -> OwnSiteAddResult {
    guard let module = modules[slot] else { return .noModule }
    guard let domain = DomainValidator.normalise(text) else {
      return .invalid(suggestion: DomainValidator.suggestion(for: text))
    }
    guard !ownSites.contains(domain, in: slot) else { return .duplicate }
    guard ownSites.sitesLeft > 0 || ownSites.allDomains.contains(domain) else { return .full }
    let inScreenTime = WebFilterPlanner.customDomains(in: moduleList)
    if inScreenTime.contains(domain) || inScreenTime.count < WebFilterPlanner.customDomainCap {
      var proposed = module
      proposed.webFilter.customDomains.insert(domain)
      switch gate(for: proposed) {
      case .applyNow:
        await commit(proposed)
        return .added(inScreenTime: true)
      case .rejected(let error):
        return .rejected(error)
      case .nudgePause, .commitCooldown, .partnerApprovalOrDelay, .delayOnly:
        // Adding a site is never a weakening; kept so a future rule change cannot apply one ungated.
        return .rejected(.invalidDomain)
      }
    }
    updateOwnSites { $0.append(domain, to: slot) }
    persist()
    startSafariBlockerSync()
    return .added(inScreenTime: false)
  }

  /// How to remove `domain` from a module; nil when the module does not list it.
  func ownSiteRemoval(_ domain: String, from slot: ModuleSlot) -> OwnSiteRemoval? {
    guard let module = modules[slot], ownSites.contains(domain, in: slot) else { return nil }
    if module.webFilter.customDomains.contains(domain) {
      var proposed = module
      proposed.webFilter.customDomains.remove(domain)
      return .screenTime(proposed: proposed, gate: gate(for: proposed))
    }
    let holding = SafariOnlySiteRemoval.holding(module, sites: [domain])
    return .safariOnly(
      holding: holding, proposed: module, gate: gate(from: holding, to: module))
  }

  // MARK: Waiting removals of Safari-only sites (LV-11, `SafariOnlySiteRemoval`)

  /// The gate of a change that was computed against `current` instead of the stored module: the removal of a
  /// Safari-only own site, where `current` is the module "holding" the site.
  func gate(from current: Module, to proposed: Module) -> ChangeGate {
    ChangePolicy.gate(
      from: current, to: proposed, hasPartner: hasPartner, runtime: runtime(for: current.id),
      now: now, calendar: calendar)
  }

  /// Applies a weakening that waited out its gate (24 h, or the partner's yes; LV-11). The Safari-only own sites it
  /// removes are taken off the own-site list (`removeSafariOnlyOwnSite`: the partner hears `remove_custom_domain`,
  /// never the site; the Safari rules are rebuilt and reloaded). Everything else is the module edit it always was.
  func applyWaitedWeakening(from base: Module, to proposed: Module) async {
    let sites = safariOnlySites(removedFrom: base, to: proposed)
    guard !sites.isEmpty else {
      await commit(proposed, fromProposal: true)
      return
    }
    for site in sites.sorted() { await removeSafariOnlyOwnSite(site, from: proposed.id) }
    if modules[proposed.id] != proposed { await commit(proposed, fromProposal: true) }
  }

  /// The module's own sites that are in the Safari list only (not among the first 10 in Screen Time).
  func safariOnlyOwnSites(for slot: ModuleSlot) -> Set<String> {
    Set(ownSites.sites(for: slot)).subtracting(modules[slot]?.webFilter.customDomains ?? [])
  }

  var safariOnlyOwnSitesBySlot: [ModuleSlot: Set<String>] {
    Dictionary(uniqueKeysWithValues: modules.keys.map { ($0, safariOnlyOwnSites(for: $0)) })
  }

  /// The Safari-only own sites a weakening from `base` to `proposed` removes, as the list is now.
  func safariOnlySites(removedFrom base: Module, to proposed: Module) -> Set<String> {
    SafariOnlySiteRemoval.sites(
      removedFrom: base, to: proposed, safariOnly: safariOnlyOwnSites(for: proposed.id))
  }

  /// The stored module as a waiting weakening from `base` to `proposed` has to be compared with: holding the
  /// Safari-only own sites the weakening removes. For every other weakening it is the stored module itself.
  func moduleHolding(
    _ slot: ModuleSlot, removedFrom base: Module, to proposed: Module
  ) -> Module? {
    modules[slot].map {
      SafariOnlySiteRemoval.comparable(
        $0, base: base, proposed: proposed, safariOnly: safariOnlyOwnSites(for: slot))
    }
  }

  /// Removes an own site that is in the Safari list only, **after** its gate (`ownSiteRemoval`) was passed. The
  /// partner is told like for any applied weakening (TA-4: module and `remove_custom_domain`, never the site).
  /// False when the module does not hold the site as a Safari-only one.
  @discardableResult
  func removeSafariOnlyOwnSite(_ domain: String, from slot: ModuleSlot) async -> Bool {
    guard case .safariOnly(let holding, let module, _)? = ownSiteRemoval(domain, from: slot) else {
      return false
    }
    updateOwnSites { $0.remove(domain, from: slot) }
    persist()
    let weakened = TamperEventPayload.moduleWeakened(
      from: holding, to: module,
      classification: ModuleEditClassifier.classify(from: holding, to: module), at: now)
    if let weakened { await report(weakened) }
    startSafariBlockerSync()
    return true
  }
}
