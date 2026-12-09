import Foundation
import UngoonCore

// M9 "Your own sites" since Step 7 (plan 09 §6.4): where each site is blocked, in plain words. Own sites are
// shown only in this on-device UI (D7, WB-4).
extension WebBlockingStore {
  /// One of the first 10: Screen Time blocks it in every browser and app. False = in the Safari list only.
  func isInScreenTime(_ domain: String) -> Bool { app.isOwnSiteInScreenTime(domain, slot: slot) }

  /// Under each own site: where it is blocked.
  func coverage(_ domain: String) -> String {
    isInScreenTime(domain)
      ? String(localized: "Every browser and app") : String(localized: "Safari only")
  }

  /// The rule in plain words (plan 09 §6.4), under the list.
  var ownSitesRule: String {
    String(
      localized:
        """
        The first \(WebFilterPlanner.customDomainCap) sites you add are blocked by Screen Time in every browser \
        and app, and in Safari. Later ones are blocked in Safari only.
        """
    )
  }

  /// This module holds sites that only the Safari list blocks, and the Safari list is not on: they are not
  /// blocked at all right now.
  var safariOnlyWarning: String? {
    guard let status = safari.status, status != .on else { return nil }
    guard ownSites.contains(where: { !isInScreenTime($0) }) else { return nil }
    return String(
      localized: "The Safari list is not on, so sites marked “Safari only” are not blocked.")
  }
}
