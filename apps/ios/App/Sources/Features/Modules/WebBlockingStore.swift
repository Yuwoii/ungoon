import Foundation
import Observation
import UngoonCore

/// M9 · Web blocking (WB-1 … WB-5, LV-9, LV-10; Improvement Round 1 Step 4; Step 7): one module's web filter. Porn
/// shows Apple's adult filter, Gambling the bundled list (version, checked date, count), every web module the
/// "Safari list" row (`SafariListStore`) and "Your own sites": at most `SafariBlockerRules.ownSiteCap` (500) across
/// all modules, of which the first `WebFilterPlanner.customDomainCap` (10) are also blocked by Screen Time in every
/// browser and app; the rest are in the Safari list only (plan 09 §6.4).
///
/// Rules (all from UngoonCore, never decided here):
/// - adding a valid own site or turning a filter on is a strengthening: it is committed at once and applied through
///   `AppModel` → the injected `ScreenTimeAdapter` (LV-9);
/// - removing an own site (`.removeCustomDomain`) or turning a filter off (`.webFilterOff`) is a weakening: it goes
///   to the M7 gate of the module's **current** level (LV-10, `ChangePolicy`), also for a site that is in the Safari
///   list only (`AppModel.ownSiteRemoval`);
/// - without Screen Time access nothing can be blocked: M9-NoAccess routes to Step 2's FL-01b just-in-time gate when
///   access was never approved, or to T6 when it was approved and then revoked (TA-7).
///
/// Privacy (D7, PR-2, WB-4): domain strings live only on this phone: in the app's own state file (the module and the
/// ordered own-site list), the real adapter's `ungoon.web` ledger in the app's own `UserDefaults.standard`, and, since
/// Step 7, the Safari rule file `blocker/rules.json` in the App Group, which Safari's content blocker extension reads.
/// Never a payload, never a log. Tamper events and partner requests carry only the weakening code.
@Observable
final class WebBlockingStore {
  enum Variant: String {
    case `default` = "M9-Default"
    case listCapped = "M9-ListCapped"
    case invalidDomain = "M9-InvalidDomain"
    case ownSitesFull = "M9-OwnSitesFull"
    case noAccess = "M9-NoAccess"
  }

  /// Which M9-Default variant: what the filter row shows.
  enum Kind: String {
    /// Apple's adult filter (WB-1).
    case porn
    /// The bundled gambling list (WB-2, WB-3).
    case gambling
    /// Own sites only (WB-4).
    case custom
  }

  /// M9-NoAccess: where its button goes.
  enum AccessRoute: Equatable {
    /// Never approved: "Allow…" opens the FL-01b gate (O2-PreAlert).
    case allowAccess
    /// Approved before, revoked since: "Turn back on" opens T6.
    case turnBackOn
  }

  /// The inline message under the add field.
  enum AddError: Equatable {
    /// M9-InvalidDomain; `suggestion` fills the field ("Use example.com"), nil for IPs, `localhost` and the like.
    case invalid(suggestion: String?)
    /// M9-OwnSitesFull: the shared cap is reached.
    case full
    /// The site is already one of this module's own sites (nothing changes).
    case duplicate
    /// The rules refused the change (plain words from `RuleErrorText`).
    case rejected(String)
  }

  enum Sheet: Identifiable {
    /// FL-01b: the Screen Time gate (M9-NoAccess "Allow…").
    case access
    /// M7. Made once by the intent that opens the gate, never inside a view body.
    case gate(WeakeningGateStore)

    var id: String {
      switch self {
      case .access: "access"
      case .gate(let gate): "gate-\(gate.request.id)"
      }
    }
  }

  let app: AppModel
  let slot: ModuleSlot
  /// FL-01b: the same just-in-time gate M2 and Home use.
  let gate: ScreenTimeAccessGate
  /// The bundled list as decoded for this process (`BundledGamblingList.bundled`); tests and previews inject one.
  let gamblingList: BundledGamblingList.Loaded
  /// The "Safari list" row, its setup sheet and "Test now" (Step 7).
  let safari: SafariListStore
  /// The add field ("Add a site, like example.com").
  var draft = "" {
    didSet {
      if draft != oldValue, addError != .full { addError = nil }
      if draft != oldValue { removeNotice = nil }
    }
  }
  /// Why a removal could not start (a Safari-only site at Lockdown); plain words under the list.
  private(set) var removeNotice: String?
  private(set) var addError: AddError?
  /// A swipe on the gate's sheet answers the gate (`.cancelled`).
  var sheet: Sheet? {
    didSet {
      if case .access? = oldValue, sheet == nil { gate.sheetDismissed() }
    }
  }

  init(
    app: AppModel, slot: ModuleSlot,
    gamblingList: BundledGamblingList.Loaded = BundledGamblingList.bundled,
    draft: String = "", addError: AddError? = nil
  ) {
    self.app = app
    self.slot = slot
    self.gamblingList = gamblingList
    self.draft = draft
    self.addError = addError
    gate = ScreenTimeAccessGate(app: app)
    safari = SafariListStore(app: app)
  }

  var module: Module? { app.modules[slot] }
  var name: String { module.map(ModuleText.name) ?? ModuleText.partnerFacingName(slot) }

  var kind: Kind {
    switch slot.kind {
    case .porn: .porn
    case .gambling: .gambling
    case .custom, .social, .gaming: .custom
    }
  }

  // MARK: State

  var hasAccess: Bool { app.authorization == .approved }

  var accessRoute: AccessRoute { app.everApprovedScreenTime ? .turnBackOn : .allowAccess }

  /// The most specific state on screen: no access, then the add field's error, then a full list, then the capped
  /// gambling list, else the default.
  var variant: Variant {
    if !hasAccess { return .noAccess }
    switch addError {
    case .invalid: return .invalidDomain
    case .full: return .ownSitesFull
    case .duplicate, .rejected, nil: break
    }
    if isOwnSitesFull { return .ownSitesFull }
    if isListCapped { return .listCapped }
    return .default
  }

  /// "M9-Default-Porn" etc. for previews and the UI verifier; the other states keep their plain IDs.
  var variantID: String {
    variant == .default ? "\(variant.rawValue)-\(kind.rawValue.capitalized)" : variant.rawValue
  }

  // MARK: Filter row (Porn, Gambling)

  var showsFilterToggle: Bool { kind != .custom }

  /// Apple's adult filter (Porn) or the gambling list (Gambling) is on for this module.
  var isFilterOn: Bool {
    guard let web = module?.webFilter else { return false }
    return switch kind {
    case .porn: web.adultFilter
    case .gambling: web.gamblingList
    case .custom: false
    }
  }

  /// The switch's name (also its VoiceOver label). A neutral name, never a claim: it is read out with "off" too
  /// (review fix, WB-1 honest copy). The claim lives in `filterDetail`, only while the filter is on.
  var filterTitle: String {
    switch kind {
    case .porn: String(localized: "Apple adult filter")
    case .gambling: String(localized: "Swiss gambling sites + top foreign casinos")
    case .custom: ""
    }
  }

  /// WB-2: the bundled list holds more valid domains than the planner applies ("Top 40").
  var isListCapped: Bool {
    kind == .gambling && gamblingList.domains.count > WebFilterPlanner.gamblingDomainCap
  }

  /// M9-ListCapped: appended to the list title.
  var listCappedTitle: String? {
    guard isListCapped else { return nil }
    return String(localized: "Top \(WebFilterPlanner.gamblingDomainCap)")
  }

  /// M9-ListCapped: why only 40.
  var listCappedNote: String? {
    guard isListCapped else { return nil }
    return String(
      localized:
        "iOS lets an app block \(WebFilterPlanner.filterDomainCap) sites by name. \(WebFilterPlanner.customDomainCap) are kept for your own."
    )
  }

  /// Under the filter row: the honest Porn line while the filter is on, a plain "Off" line otherwise (WB-1), or the
  /// list's count, version and date (WB-3).
  var filterDetail: String {
    switch kind {
    case .porn:
      return isFilterOn
        ? String(
          localized:
            "Adult websites: blocked by Apple's filter. Catches most adult sites, not all. Add one it misses below."
        )
        : String(localized: "Off. Adult websites are not filtered.")
    case .gambling:
      let updates = String(localized: "Updates come with app updates.")
      guard let summary = gamblingList.summary else { return updates }
      let checked =
        summary.checkedDay(in: app.calendar).map { Fmt.day($0, app.calendar) }
        ?? summary.checked
      return String(
        localized:
          "\(summary.count) sites · List v\(summary.version) · checked \(checked). Updates come with app updates."
      )
    case .custom:
      return ""
    }
  }

  // MARK: Own sites (WB-4)

  /// This module's own sites: first the ones Screen Time blocks everywhere, then the Safari-only ones, each group
  /// sorted naturally (site2 before site10) for a stable list.
  var ownSites: [String] {
    let all = app.ownSites(for: slot)
    let screenTime = module?.webFilter.customDomains ?? []
    func sorted(_ sites: [String]) -> [String] {
      sites.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
    return sorted(all.filter(screenTime.contains)) + sorted(all.filter { !screenTime.contains($0) })
  }

  /// Distinct own sites across all modules (the cap is shared).
  var ownSitesUsed: Int { app.ownSiteCount }

  var isOwnSitesFull: Bool { app.ownSitesLeft == 0 }

  var ownSitesTitle: String { String(localized: "Your own sites") }

  /// "3 of 500".
  var ownSitesCount: String {
    String(localized: "\(ownSitesUsed) of \(SafariBlockerRules.ownSiteCap)")
  }

  var addPlaceholder: String { String(localized: "Add a site, like example.com") }
  /// The field's visible prompt at standard sizes: the same English, a shorter German that fits on one line
  /// ("Website, z. B. example.com"). The field's label and the AX-size hint keep `addPlaceholder` (with the verb).
  var addPrompt: String {
    String(
      localized: "web.addPrompt", defaultValue: "Add a site, like example.com",
      comment: "M9 add field placeholder only, inside the field (short in German so it fits one line)")
  }
  /// The field's prompt at accessibility type sizes, where `addPlaceholder` is a line above the field. Not translated.
  static let exampleSite = "example.com"

  /// The add field is off while the list is full or access is missing.
  var canAdd: Bool { hasAccess && !isOwnSitesFull }

  var footer: String { String(localized: "Sites are never sent to \(AppBrand.name).") }

  /// The domain for display: a word joiner (U+2060) between all characters, so the text system adds no hyphen,
  /// and a zero-width space (U+200B) after each dot, the only place a line may break. Display only: never stored,
  /// never used as the VoiceOver label.
  func unhyphenated(_ domain: String) -> String {
    domain.split(separator: ".", omittingEmptySubsequences: false)
      .map { $0.map(String.init).joined(separator: "\u{2060}") }
      .joined(separator: ".\u{200B}")
  }

  /// The number of labels ("deals.example" = 2): the line limit of an own-site row (at most one line per label).
  func labelCount(_ domain: String) -> Int {
    domain.split(separator: ".", omittingEmptySubsequences: false).count
  }

  func removeLabel(_ domain: String) -> String { String(localized: "Remove \(domain)") }

  /// The inline error line under the field.
  var addErrorText: String? {
    switch addError {
    case .invalid: String(localized: "Use just the site, like example.com (no https, no /…)")
    case .full: ownSitesFullText
    case .duplicate: String(localized: "That site is already on your list.")
    case .rejected(let text): text
    case nil:
      isOwnSitesFull ? ownSitesFullText : nil
    }
  }

  /// Names of the other modules that hold own sites, in Home order. Module names only: on-device text (D7).
  var otherModulesWithOwnSites: [String] {
    app.homeModules
      .filter { $0.id != slot && !app.ownSites(for: $0.id).isEmpty }
      .map(ModuleText.name)
  }

  /// M9-OwnSitesFull. The cap is shared by all modules, so when this module lists none of the 500 the message says
  /// where they are ("… Remove one in Gambling first."); otherwise the user could not tell what to remove.
  private var ownSitesFullText: String {
    let cap = SafariBlockerRules.ownSiteCap
    let others = otherModulesWithOwnSites
    guard ownSites.isEmpty, !others.isEmpty else {
      return String(localized: "You can add \(cap) sites. Remove one first.")
    }
    let names = others.formatted(.list(type: .or))
    return String(
      localized: "You can add \(cap) sites across all modules. Remove one in \(names) first.")
  }

  /// M9-InvalidDomain: the site read from the text, if any.
  var suggestion: String? {
    if case .invalid(let suggestion) = addError { return suggestion }
    return nil
  }

  /// "Use example.com".
  var suggestionButtonTitle: String? { suggestion.map { String(localized: "Use \($0)") } }

  // MARK: No access

  var noAccessMessage: String {
    switch accessRoute {
    case .turnBackOn: String(localized: "Screen Time access is off, so no sites are blocked.")
    case .allowAccess: String(localized: "Blocking sites needs Screen Time access.")
    }
  }

  /// Amber when access was never approved (nothing was turned off, as M1-NeedsAccess, ON-3); red only when it was
  /// approved and is now off (a fault, §2.2 "red only for faults").
  var noAccessBannerKind: StatusBannerKind {
    switch accessRoute {
    case .turnBackOn: .error
    case .allowAccess: .warning
    }
  }

  var noAccessButtonTitle: String {
    switch accessRoute {
    case .turnBackOn: String(localized: "Turn back on")
    case .allowAccess: String(localized: "Allow…")
    }
  }

  // MARK: Intents

  /// "Add": a valid site is a strengthening and applies at once (`AppModel.addOwnSite`: Screen Time while it has
  /// room, then the Safari list only); anything else shows the inline error.
  func addSite() async {
    guard hasAccess else { return }
    removeNotice = nil
    switch await app.addOwnSite(draft, to: slot) {
    case .added:
      draft = ""
      addError = nil
    case .invalid(let suggestion):
      addError = .invalid(suggestion: suggestion)
    case .duplicate:
      addError = .duplicate
    case .full, .rejected(.tooManyWebFilterDomains):
      addError = .full
    case .rejected(let error):
      addError = .rejected(RuleErrorText.message(error, calendar: app.calendar))
    case .noModule:
      break
    }
  }

  /// M9-InvalidDomain "Use example.com": fills the field with the suggestion (the user still taps Add).
  func useSuggestion() {
    guard let suggestion else { return }
    draft = suggestion
    addError = nil
  }

  /// (−) / swipe: a weakening, so it goes to M7 (`.removeCustomDomain`), whether the site is in Screen Time or in
  /// the Safari list only.
  func removeSite(_ domain: String) async {
    guard let removal = app.ownSiteRemoval(domain, from: slot) else { return }
    if addError == .full { addError = nil }
    removeNotice = nil
    switch removal {
    case .screenTime(let proposed, _):
      await route(proposed)
    case .safariOnly(let holding, let proposed, let gate):
      await routeSafariOnly(domain, holding: holding, proposed: proposed, gate: gate)
    }
  }

  /// A site that is in the Safari list only: the module itself does not change, so the gate is run on the module
  /// "as if it held the site" and the removal is done by `AppModel.removeSafariOnlyOwnSite` once it is passed.
  private func routeSafariOnly(
    _ domain: String, holding: Module, proposed: Module, gate: ChangeGate
  ) async {
    switch gate {
    case .applyNow:
      await app.removeSafariOnlyOwnSite(domain, from: slot)
    case .rejected(.lockPeriodActive), .nudgePause, .commitCooldown:
      sheet = .gate(
        WeakeningGateStore(
          app: app,
          request: WeakeningRequest(
            current: holding, proposed: proposed, gate: gate,
            action: .removeSafariOnlySite(domain))))
    case .partnerApprovalOrDelay, .delayOnly:
      // Nothing can hold a waiting removal of a Safari-only site yet (no 24 h change, no partner request):
      // say so instead of opening a gate that could not finish.
      removeNotice = String(
        localized:
          """
          This site is in the Safari list only. At Lockdown it can't be removed yet; sites blocked in every \
          browser can.
          """
      )
    case .rejected(let error):
      removeNotice = RuleErrorText.message(error, calendar: app.calendar)
    }
  }

  /// The filter toggle: on applies at once; off goes to M7 (`.webFilterOff`). Never turns the Porn filter or the
  /// gambling list on for another kind.
  func setFilter(_ on: Bool) async {
    guard var proposed = module, kind != .custom, on != isFilterOn else { return }
    switch kind {
    case .porn: proposed.webFilter.adultFilter = on
    case .gambling: proposed.webFilter.gamblingList = on
    case .custom: return
    }
    await route(proposed)
  }

  /// M9-NoAccess button: T6 after a revoke (TA-7), otherwise the FL-01b gate (O2-PreAlert), which closes again
  /// whatever the answer (M9 then shows the default state if access is on).
  func resolveAccess() async {
    switch accessRoute {
    case .turnBackOn:
      app.isTakeoverPresented = true
    case .allowAccess:
      if gate.needsPrompt { sheet = .access }
      _ = await gate.requestJustInTime(moduleName: name)
      if case .access? = sheet { sheet = nil }
    }
  }

  // MARK: Helpers

  /// Applies `proposed` when its gate is `applyNow` (true), opens M7 for a weakening, or shows the rule's refusal.
  @discardableResult
  private func route(_ proposed: Module) async -> Bool {
    guard let current = module else { return false }
    let gate = app.gate(for: proposed)
    switch gate {
    case .applyNow:
      await app.commit(proposed)
      return true
    case .rejected(.lockPeriodActive), .nudgePause, .commitCooldown, .partnerApprovalOrDelay,
      .delayOnly:
      sheet = .gate(
        WeakeningGateStore(
          app: app, request: WeakeningRequest(current: current, proposed: proposed, gate: gate)))
      return false
    case .rejected(.tooManyWebFilterDomains):
      addError = .full
      return false
    case .rejected(let error):
      addError = .rejected(RuleErrorText.message(error, calendar: app.calendar))
      return false
    }
  }
}
