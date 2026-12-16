import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Fixes from the build 5 reviews (Simulator walk and App Review audit, 2026-12-09).
@MainActor
@Suite("Build 5 review fixes")
struct Build5ReviewFixTests {
  // MARK: M2 "Web blocking" row counts every own site

  @Test("M2 counts the module's own sites as M9 lists them, the Safari-only ones included")
  func moduleDetailCountsSafariOnlySites() async {
    let fixture = await SafariFixture.launched(modules: [SafariFixture.module(.custom1)])
    let model = fixture.model
    for index in 1...12 { _ = await model.addOwnSite("site\(index).example", to: .custom1) }
    await model.safariBlocker.waitUntilIdle()
    // Screen Time holds the first 10 only; M9 lists 12.
    #expect(model.modules[.custom1]?.webFilter.customDomains.count == 10)
    #expect(fixture.webStore(.custom1).ownSites.count == 12)
    let detail = ModuleDetailStore(
      app: model, slot: .custom1, gamblingList: PreviewData.gamblingList(count: 40))
    #expect(detail.webLine == "12 of your own sites")
  }

  // MARK: M1-Repaired only when protection came back

  @Test("A cleared leftover shield is not reported as repaired; a restored one is")
  func repairedSlotsOnlyCountRestoredShields() {
    let healthy = SelfCheckReport(discrepancies: [])
    let cleared = SelfCheckResult(
      at: FixedClock.reference,
      before: SelfCheckReport(discrepancies: [.unexpected(.gambling)]), after: healthy)
    #expect(cleared.repairedSlots.isEmpty)
    let restored = SelfCheckResult(
      at: FixedClock.reference,
      before: SelfCheckReport(discrepancies: [.missing(.gambling), .unexpected(.social)]),
      after: healthy)
    #expect(restored.repairedSlots == [.gambling])
  }

  @Test("Outside its schedule window: the leftover shield is cleared, no repair banner")
  func outsideTheWindowNoRepairBanner() async {
    let clock = FixedClock()
    let parts = clock.calendar.dateComponents([.hour, .minute], from: clock.now)
    let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    // A two-hour window that starts two hours from now.
    var module = SafariFixture.module(.gambling)
    module.schedule = .windows([
      ScheduleWindow(
        weekdays: Weekday.everyDay, startMinute: (minute + 120) % 1440,
        endMinute: (minute + 240) % 1440)
    ])
    #expect(!module.isActive(at: clock.now, calendar: clock.calendar))
    let screenTime = FakeScreenTimeAdapter(status: .approved)
    // The shield of the last window is still on (nothing took it away while the app was closed).
    try? await screenTime.applyShield(
      ShieldRequest(
        slot: .gambling, level: module.level, targets: module.targets, webFilter: module.webFilter))
    #expect(await screenTime.appliedShields()[.gambling] != nil)
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = true
    snapshot.modules = [module]
    let harness = Harness(screenTime: screenTime, snapshot: snapshot)
    await harness.model.refresh()
    #expect(await screenTime.appliedShields()[.gambling] == nil)
    #expect(harness.model.lastCheck?.before.discrepancies == [.unexpected(.gambling)])
    #expect(harness.model.lastCheck?.after.isHealthy == true)
    #expect(harness.model.activeRepairNotice == nil)
    // The next launch has nothing to do either.
    await harness.model.refresh()
    #expect(harness.model.lastCheck?.before.isHealthy == true)
    #expect(harness.model.activeRepairNotice == nil)
  }

  // MARK: Licences

  // scripts/app-typecheck-linux.sh builds no app bundle, so the notice file is only there on the Mac.
  @Test(
    "Licences shows the bundled notices: both MIT texts, the ESBK / Gespa attribution",
    .enabled(if: Bundle(for: AppModel.self).bundleURL.pathExtension == "app"
      || Bundle(for: AppModel.self).bundleURL.pathExtension == "xctest"))
  func licenceNoticesAreBundledAndShown() async throws {
    let bundle = Bundle(for: AppModel.self)
    let notice = try #require(LicencesStore.notice(in: bundle))
    let expected = [
      "The MIT License (MIT)", "Copyright (c) 2016 Sinfonietta", "Steven Black", "ESBK", "Gespa",
      "Art. 86 BGS"
    ]
    for text in expected {
      #expect(notice.contains(text), "\(text)")
    }
    let fixture = await SafariFixture.launched(modules: [SafariFixture.module(.gambling)])
    let store = LicencesStore(app: fixture.model, bundle: bundle)
    #expect(store.notice == notice)
    await store.load()
    #expect(
      store.gamblingLine.hasPrefix("Gambling sites: blocklists of ESBK and Gespa, Art. 86 BGS."))
    #expect(store.pornLine.contains("MIT License"))
  }

  // MARK: Setup sheet copy (brief D7: own sites are in the iPhone backup)

  @Test("The setup sheet says the list is never sent, not that it stays on this phone")
  func setupSheetNeverSaysStaysOnThisPhone() async {
    let screen = await SafariListScreen.make()
    let lines = screen.store.setupLines
    #expect(lines.count == 2)
    #expect(
      lines[1] == "The list is never sent to Loggout. Loggout never learns which sites you visit.")
    #expect(!lines.contains { $0.contains("stays on this phone") })
  }
}
