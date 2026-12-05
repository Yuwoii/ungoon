import Foundation

/// The single device-wide string web filter (AR-11, R-9, PF-13; architecture §4.4).
///
/// `WebDomain(domain:)` strings only work in `webContent.blockedByFilter`, and the merge rule between an `.auto`
/// policy in one named store and a `.specific` policy in another is UNVERIFIED. So all string-based web blocking
/// lives in ONE store (`ungoon.web`), computed here from every module that is shielded right now. The per-module
/// stores hold `shield.*` only. Device-only: the domain strings never leave the phone (PR-2).
public enum WebFilterPlan: Sendable, Hashable {
  /// Nothing string-based is blocked; the adapter sets `blockedByFilter = nil`.
  case off
  /// Porn on (WB-1): Apple's adult filter plus these extra domains (`.auto(extra)`).
  case auto(extraDomains: Set<String>)
  /// Porn off, Gambling list and/or custom domains on (WB-2, WB-4): `.specific(domains)`.
  case specific(domains: Set<String>)

  public var isActive: Bool { self != .off }

  /// Every string domain in the plan (≤ `TokenLimit.webFilterDomains`).
  public var domains: Set<String> {
    switch self {
    case .off: []
    case .auto(let extra): extra
    case .specific(let domains): domains
    }
  }
}

/// Builds the `ungoon.web` plan (PF-13). The 50-domain cap is shared by the whole store, so it is split:
/// at most **40** curated gambling domains (WB-2, by list priority) and at most **10** custom domains (WB-4) across
/// all modules. *Proposed.*
public enum WebFilterPlanner {
  /// WB-2: curated gambling domains that fit in the shared store.
  public static let gamblingDomainCap = 40
  /// WB-4: user-added domains across all modules.
  public static let customDomainCap = 10
  /// PF-13: the whole `ungoon.web` filter budget. `gamblingDomainCap + customDomainCap` must equal it
  /// (`capsFillFilterBudget`, checked by a test), so the planner can never exceed Apple's 50 entries.
  public static let filterDomainCap = TokenLimit.webFilterDomains
  /// The split adds up to the budget (test: `WebFilterPlannerTests.capsSumToFilterBudget`).
  public static let capsFillFilterBudget = gamblingDomainCap + customDomainCap == filterDomainCap

  /// M9 / T7 (WB-3): what the bundled gambling list contributes: its version, checked date and how many domains are
  /// actually applied (the valid distinct ones, at most `gamblingDomainCap`).
  public static func gamblingListSummary(_ resource: GamblingListResource) -> GamblingListSummary {
    GamblingListSummary(
      version: resource.version, checked: resource.checked,
      count: cappedGamblingDomains(resource.orderedDomains).count)
  }

  /// - Parameters:
  ///   - filters: the web filter of every module that is shielded right now (one per slot).
  ///   - gamblingDomains: the shipped curated list in priority order (highest first).
  /// - Throws: `.tooManyWebFilterDomains` when the modules hold more than `customDomainCap` distinct custom domains
  ///   (edits are validated against the same cap, so this is defence in depth).
  public static func plan(
    filters: [WebFilterSetting], gamblingDomains: [String]
  ) throws(RuleError) -> WebFilterPlan {
    let combined = WebFilterSetting.combined(filters)
    guard combined.customDomains.count <= customDomainCap else { throw .tooManyWebFilterDomains }
    var domains = combined.customDomains
    // A custom domain that is also on the list is one entry (a set), so it never costs two of the 50.
    if combined.gamblingList { domains.formUnion(cappedGamblingDomains(gamblingDomains)) }
    // Holds by construction (≤ 10 custom + ≤ 40 list); kept so a future cap change can never overfill the store,
    // which reportedly switches web filtering off silently (PF-13, UNVERIFIED).
    guard domains.count <= filterDomainCap else { throw .tooManyWebFilterDomains }
    if combined.adultFilter { return .auto(extraDomains: domains) }
    return domains.isEmpty ? .off : .specific(domains: domains)
  }

  /// WB-2 "Top N gambling sites blocked": the first `gamblingDomainCap` distinct valid domains of the priority list.
  public static func cappedGamblingDomains(_ list: [String]) -> [String] {
    var seen = Set<String>()
    var result: [String] = []
    for entry in list {
      guard let domain = DomainValidator.normalise(entry), seen.insert(domain).inserted else {
        continue
      }
      result.append(domain)
      if result.count == gamblingDomainCap { break }
    }
    return result
  }

  /// WB-4 edit check: the distinct custom domains of all modules (the edited one replacing its stored version) must
  /// fit the shared cap.
  public static func validateCustomDomains(_ modules: [Module]) throws(RuleError) {
    guard customDomains(in: modules).count <= customDomainCap else {
      throw .tooManyWebFilterDomains
    }
  }

  /// WB-4: every distinct own site across all modules (on or off): the "N of 10" on M9 counts these.
  /// Picker web tokens (`targets.counts.webDomains`, MO-3) are a separate budget and never counted here.
  public static func customDomains(in modules: [Module]) -> Set<String> {
    modules.reduce(into: Set<String>()) { $0.formUnion($1.webFilter.customDomains) }
  }

  /// WB-4: how many more own sites fit (0 = M9-OwnSitesFull).
  public static func customDomainsLeft(in modules: [Module]) -> Int {
    max(0, customDomainCap - customDomains(in: modules).count)
  }
}

/// M9 ("Swiss gambling sites + top foreign casinos · 40 sites · List v1 · checked <date>") and T7 (WB-3).
public struct GamblingListSummary: Sendable, Hashable {
  /// List version ("List v1").
  public var version: Int
  /// ISO day of the last re-check ("2026-12-05").
  public var checked: String
  /// Domains the Gambling list applies (≤ `WebFilterPlanner.gamblingDomainCap`).
  public var count: Int

  public init(version: Int, checked: String, count: Int) {
    self.version = version
    self.checked = checked
    self.count = count
  }

  /// `checked` as the start of that day in `calendar` (M9 shows it as "5 Dec 2026"); nil if it is not a real day.
  public func checkedDay(in calendar: Calendar) -> Date? { HelplineFile.day(checked, in: calendar) }
}

extension ModuleKind {
  /// WB-1, WB-2, WB-4: which module kinds have a web-blocking setting (Porn: adult filter, Gambling: curated list,
  /// Custom: custom domains). Social and Gaming block through picker tokens only.
  public var supportsWebBlocking: Bool {
    switch self {
    case .porn, .gambling, .custom: true
    case .social, .gaming: false
    }
  }
}
