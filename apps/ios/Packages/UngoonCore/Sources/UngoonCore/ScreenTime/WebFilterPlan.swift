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
    if combined.gamblingList { domains.formUnion(cappedGamblingDomains(gamblingDomains)) }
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
    let all = modules.reduce(into: Set<String>()) { $0.formUnion($1.webFilter.customDomains) }
    guard all.count <= customDomainCap else { throw .tooManyWebFilterDomains }
  }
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
