import Foundation

/// Step 7 (plan 09 §6.4; WB-4, LV-10, LV-11): removing an own site that is in the Safari list only.
///
/// Only the first 10 own sites are part of `Module.webFilter.customDomains` (Screen Time). A later one is kept by
/// the app next to the module, so removing it does not change the module. It is still the weakening
/// `removeCustomDomain` and takes the same gate as a Screen Time site:
/// - the gate is computed from the module **as if it held the site** (`holding`) to the module as it is;
/// - a waiting change (24 h delay, "Ask partner") stores that holding module as its `base`;
/// - whenever the waiting change is looked at again, the live module is seen the same way (`comparable`), so the
///   change is not dropped as stale, and it is still dropped when the module was edited meanwhile;
/// - when it applies, the app takes `sites(removedFrom:to:safariOnly:)` off its own-site list.
///
/// A site that moved up into Screen Time while the change waited is then part of the live module, the change is an
/// ordinary module edit and applying `proposed` removes the site there.
///
/// Device-only: the sites never leave the phone (D7). A payload gets the weakening code, never the site.
public enum SafariOnlySiteRemoval {
  /// `module` as if it also held `sites` among its Screen Time own sites.
  public static func holding(_ module: Module, sites: Set<String>) -> Module {
    var copy = module
    copy.webFilter.customDomains.formUnion(sites)
    return copy
  }

  /// The own sites a change from `base` to `proposed` removes (LV-10 `removeCustomDomain`).
  public static func removedSites(from base: Module, to proposed: Module) -> Set<String> {
    base.webFilter.customDomains.subtracting(proposed.webFilter.customDomains)
  }

  /// The Safari-only sites the change removes.
  /// - Parameter safariOnly: the module's own sites that are in the Safari list only, **now**.
  public static func sites(
    removedFrom base: Module, to proposed: Module, safariOnly: Set<String>
  ) -> Set<String> {
    removedSites(from: base, to: proposed).intersection(safariOnly)
  }

  /// The live module as a change from `base` to `proposed` has to be compared with: `current` holding the
  /// Safari-only sites the change removes. Without such a site it is `current` itself.
  public static func comparable(
    _ current: Module, base: Module, proposed: Module, safariOnly: Set<String>
  ) -> Module {
    holding(current, sites: sites(removedFrom: base, to: proposed, safariOnly: safariOnly))
  }

  /// The module's Screen Time sites grew by `promoted` (a freed place among the first 10 was filled) while a
  /// change was waiting. The change keeps its own edit: both sides gain the promoted sites, except that a site the
  /// change removes stays removed.
  public static func rebasedAfterPromotion(
    base: Module, proposed: Module, promoted: Set<String>
  ) -> (base: Module, proposed: Module) {
    let removed = removedSites(from: base, to: proposed)
    return (
      holding(base, sites: promoted), holding(proposed, sites: promoted.subtracting(removed))
    )
  }
}
