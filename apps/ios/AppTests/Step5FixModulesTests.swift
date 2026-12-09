import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Step 5 fix round, Modules cluster: M9 own-site order and domain lines, the M9-NoAccess banner colour, the
/// "Your modules" section on an empty M1-NoAccess, and the "+" sheet's Custom footer name.
@MainActor
@Suite("Step 5 fixes · Modules")
struct Step5FixModulesTests {

  @Test("M9: own sites sort numbers by value (site2 before site10), Screen Time sites first")
  func ownSitesNaturalOrder() {
    // Step 7: the full list is 500 sites; the first 10 are the Screen Time ones.
    let store = PreviewData.webBlockingStore(.ownSitesFull)
    #expect(store.ownSites == (1...500).map { "site\($0).example" })
    #expect(store.ownSites.prefix(10).allSatisfy(store.isInScreenTime))
    #expect(!store.ownSites.dropFirst(10).contains(where: store.isInScreenTime))
  }

  @Test("M9: a domain may break only after a dot, on at most one line per label")
  func domainBreaksAfterDotsOnly() {
    let store = PreviewData.webBlockingStore(.defaultCustom)
    let shown = store.unhyphenated("shop-example.com")
    #expect(shown.filter { $0 != "\u{2060}" } == "shop-example.\u{200B}com")
    #expect(store.labelCount("shop-example.com") == 2)
    #expect(store.labelCount("deals.example.co.uk") == 4)
  }

  @Test("M9-NoAccess: amber when access was never approved, red only when it was turned off")
  func noAccessBannerKind() {
    #expect(PreviewData.webBlockingStore(.noAccessNever).noAccessBannerKind == .warning)
    #expect(PreviewData.webBlockingStore(.noAccessRevoked).noAccessBannerKind == .error)
  }

  @Test("M1-NoAccess with no modules: no empty \"Your modules\" section")
  func emptyNoAccessHidesModuleList() {
    let empty = HomeStore(app: PreviewData.model(.revokedStart))
    #expect(empty.variant == .noAccess)
    #expect(empty.rows.isEmpty)
    #expect(!empty.showsModuleList)
    #expect(empty.showsModules)

    let protected = HomeStore(app: PreviewData.model(.protected))
    #expect(protected.showsModuleList)
  }

  @Test("+ sheet: the Custom footer names the slot the next Custom module gets")
  func nextCustomPartnerName() {
    let app = PreviewData.model(.protected)
    #expect(ModuleSlot.customSlots.allSatisfy { app.modules[$0] == nil })
    let flow = HomeStore(app: app).flow
    #expect(flow.nextCustomPartnerName == ModuleText.partnerFacingName(.custom1))

    var custom = Module.withDefaults(.custom1)
    custom.customLabel = "Shopping"
    app.setUpModules([custom])
    #expect(flow.nextCustomPartnerName == ModuleText.partnerFacingName(.custom2))
  }
}
