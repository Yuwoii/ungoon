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
  /// site: `WeakeningRequest(current: holding, proposed: proposed, gate: gate)` describes the change for M7. After
  /// the gate is passed call `AppModel.removeSafariOnlyOwnSite`.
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
  var safariBlockerInputs: SafariBlockerInputs {
    let active = moduleList.filter { $0.isActive(at: now, calendar: calendar) }
    return SafariBlockerInputs(
      categories: SafariBlockerCategory.enabled(by: active.map(\.webFilter)),
      ownSites: ownSites.domains(in: Set(active.map(\.id))))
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
    var holding = module
    holding.webFilter.customDomains.insert(domain)
    let gate = ChangePolicy.gate(
      from: holding, to: module, hasPartner: hasPartner, runtime: runtime(for: slot), now: now,
      calendar: calendar)
    return .safariOnly(holding: holding, proposed: module, gate: gate)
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
