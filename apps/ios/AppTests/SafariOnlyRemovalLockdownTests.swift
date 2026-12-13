import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Step 7 (plan 09 §6.4; WB-4, WB-5, LV-10, LV-11, TA-4): removing an own site that is in the Safari list only, on a
/// Lockdown module. It waits exactly like the removal of a Screen Time site: the partner's yes or 24 hours, shown as
/// pending, cancellable, applied at the next foreground after it matured; then the Safari rules are rebuilt and
/// reloaded once. The partner side hears `remove_custom_domain` and never the site (D7).
@MainActor
@Suite("Safari-only own site: removal on a Lockdown module")
struct SafariOnlyRemovalLockdownTests {
  typealias Fixture = SafariFixture

  static let late = "site11.example"
  static let day = RuleConstants.lockdownWeakeningDelaySeconds

  static func sites(_ range: ClosedRange<Int>) -> [String] { range.map { "site\($0).example" } }

  /// Porn at Lockdown with 11 own sites (the 11th is in the Safari list only), the Safari list on, first
  /// foreground done.
  static func lockdown(paired: Bool = true, enabled: Bool = true) async -> Fixture {
    let all = sites(1...11)
    let module = Fixture.module(.porn, own: Set(all.prefix(10)), level: .lockdown, enabled: enabled)
    let fixture = await Fixture.launched(
      modules: [module], paired: paired, safari: FakeSafariBlockerAdapter(state: .on),
      ownSites: OwnSiteList(entries: all.map { OwnSiteEntry(domain: $0, slot: .porn) }))
    await fixture.model.safariBlocker.waitUntilIdle()
    return fixture
  }

  /// Taps (−) on the Safari-only site and returns M7.
  static func openGate(_ fixture: Fixture) async throws -> (WebBlockingStore, WeakeningGateStore) {
    let store = fixture.webStore(.porn)
    await store.removeSite(late)
    guard case .gate(let gate)? = store.sheet else {
      throw GateMissing(sheet: String(describing: store.sheet), notice: store.removeNotice)
    }
    return (store, gate)
  }

  struct GateMissing: Error {
    let sheet: String
    let notice: String?
  }

  static func advance(_ fixture: Fixture, by seconds: TimeInterval) {
    (fixture.model.env.clock as? FixedClock)?.advance(by: seconds)
  }

  /// Everything that left the phone, as one text.
  static func wire(_ partner: FakePartnerService) throws -> String {
    let encoder = OutboundPayloadKeys.encoder()
    let events = try #require(
      String(bytes: try encoder.encode(partner.sentTamperEvents), encoding: .utf8))
    let heartbeats = try #require(
      String(bytes: try encoder.encode(partner.sentHeartbeats), encoding: .utf8))
    let requests = partner.sentWeakeningRequests.map { "\($0.slot) \($0.from) \($0.to)" }
    return ([events, heartbeats] + requests).joined(separator: "\n")
  }

  static func expectNoSite(_ partner: FakePartnerService) throws {
    let text = try wire(partner)
    #expect(!text.contains("site11"))
    #expect(!text.contains(".example"))
    #expect(try outboundKeys(partner).isSubset(of: OutboundPayloadKeys.allowlist))
  }

  // MARK: Wait 24 hours

  @Test(
    "Wait 24 hours: pending, not removed, rules untouched; after 24 h removed with exactly one reload"
  )
  func waitsADayThenIsRemoved() async throws {
    let fixture = await Self.lockdown()
    let model = fixture.model
    let rules = await fixture.safari.loadedRules
    let reloads = await fixture.safari.applyCallCount
    let sent = fixture.partner.sentTamperEvents.count
    #expect(rules == Fixture.rules([.porn], ownSites: Self.sites(1...11)))

    let (store, gate) = try await Self.openGate(fixture)
    #expect(gate.variantID == "M7-LockdownChoice")
    #expect(gate.request.summary == "Porn: remove one of your own sites")
    #expect(store.removeNotice == nil)
    await gate.waitInstead()
    #expect(gate.variantID == "M8-Waiting")
    #expect(gate.pendingStore?.changeLine == "Porn: remove one of your own sites")
    let change = try #require(model.pending.bySlot[.porn])
    #expect(change.appliesAt == model.now.addingTimeInterval(Self.day))
    #expect(change.proposed == model.modules[.porn], "the module itself does not change")
    // Shown as pending the same way as any 24 h change.
    #expect(ModuleDetailStore(app: model, slot: .porn).variant == .pendingChange)
    #expect(PendingChangeStore(app: model, slot: .porn).variant == .waiting)
    // Nothing is removed yet.
    #expect(model.ownSites(for: .porn) == Self.sites(1...11))
    #expect(await fixture.safari.loadedRules == rules)
    #expect(await fixture.safari.applyCallCount == reloads)

    // A foreground before the 24 h are over changes nothing.
    Self.advance(fixture, by: Self.day - 60)
    await model.refresh()
    #expect(model.pending.bySlot[.porn] != nil, "not dropped as stale")
    #expect(model.ownSites(for: .porn).count == 11)
    #expect(await fixture.safari.applyCallCount == reloads)

    // The next foreground after it matured applies it.
    Self.advance(fixture, by: 60)
    await model.refresh()
    #expect(model.pending.bySlot[.porn] == nil)
    #expect(model.ownSites(for: .porn) == Self.sites(1...10))
    #expect(model.modules[.porn]?.webFilter.customDomains == Set(Self.sites(1...10)))
    #expect(await fixture.safari.applyCallCount == reloads + 1, "one reload")
    #expect(
      await fixture.safari.loadedRules == Fixture.rules([.porn], ownSites: Self.sites(1...10)))
    #expect(PendingChangeStore(app: model, slot: .porn).variant == .applied)

    // TA-4: told at the start and when it applied, with the change kind only.
    let events = Array(fixture.partner.sentTamperEvents.dropFirst(sent))
    #expect(events.map(\.kind) == [.weakeningStarted, .moduleWeakened])
    let text = try Self.wire(fixture.partner)
    #expect(text.contains("remove_custom_domain"))
    try Self.expectNoSite(fixture.partner)
  }

  @Test("It matures while the app is closed and is applied at the next launch")
  func maturesWhileClosed() async throws {
    let first = await Self.lockdown()
    let (_, gate) = try await Self.openGate(first)
    await gate.waitInstead()
    let reloads = await first.safari.applyCallCount
    let meta = try #require(first.meta.meta)

    // A new process a day later: the same state file, rule file and meta file.
    let clock = FixedClock(now: first.model.now.addingTimeInterval(Self.day + 1))
    let relaunched = Fixture.stored(
      modules: [], safari: first.safari, meta: InMemorySafariBlockerMetaStore(meta: meta),
      storage: InMemoryLocalStateStorage(snapshot: first.model.snapshot), clock: clock)
    #expect(relaunched.model.pending.bySlot[.porn] != nil)
    #expect(relaunched.model.ownSites(for: .porn).count == 11)
    await relaunched.model.launch()
    #expect(relaunched.model.pending.bySlot[.porn] == nil)
    #expect(relaunched.model.ownSites(for: .porn) == Self.sites(1...10))
    #expect(await first.safari.applyCallCount == reloads + 1)
    #expect(
      await first.safari.loadedRules == Fixture.rules([.porn], ownSites: Self.sites(1...10)))
    #expect(relaunched.partner.sentTamperEvents.map(\.kind) == [.moduleWeakened])
    try Self.expectNoSite(relaunched.partner)
  }

  @Test(
    "A Screen Time site whose 24 h ended while the app was closed is removed at the next launch too"
  )
  func screenTimeSiteMaturesWhileClosed() async throws {
    // The same cold launch for the path from before Step 7: the partner state is loaded after the stored state,
    // and the change must wait for it instead of being dropped as "no partner" (LV-12).
    let first = await Self.lockdown()
    guard
      case .screenTime(let proposed, _)? = first.model.ownSiteRemoval("site1.example", from: .porn)
    else {
      Issue.record("expected a Screen Time removal")
      return
    }
    await first.model.schedulePendingChange(proposed)
    let clock = FixedClock(now: first.model.now.addingTimeInterval(Self.day + 1))
    let relaunched = Fixture.stored(
      modules: [], safari: first.safari,
      meta: InMemorySafariBlockerMetaStore(meta: first.meta.meta),
      storage: InMemoryLocalStateStorage(snapshot: first.model.snapshot), clock: clock)
    await relaunched.model.launch()
    #expect(relaunched.model.pending.bySlot[.porn] == nil)
    // Gone from Screen Time and from the list; the Safari-only site moved up into the free place.
    #expect(relaunched.model.ownSites(for: .porn) == Self.sites(2...11))
    #expect(
      relaunched.model.modules[.porn]?.webFilter.customDomains == Set(Self.sites(2...11)))
    #expect(relaunched.partner.sentTamperEvents.map(\.kind) == [.moduleWeakened])
    try Self.expectNoSite(relaunched.partner)
  }

  @Test("Cancel: nothing is removed, also not a day later")
  func cancelKeepsTheSite() async throws {
    let fixture = await Self.lockdown()
    let model = fixture.model
    let reloads = await fixture.safari.applyCallCount
    let sent = fixture.partner.sentTamperEvents.count
    let (_, gate) = try await Self.openGate(fixture)
    await gate.waitInstead()
    let pending = try #require(gate.pendingStore)
    await pending.cancel()
    #expect(pending.variant == .cancelled)
    #expect(model.pending.bySlot[.porn] == nil)

    Self.advance(fixture, by: Self.day + 60)
    await model.refresh()
    #expect(model.ownSites(for: .porn) == Self.sites(1...11))
    #expect(await fixture.safari.applyCallCount == reloads)
    #expect(
      await fixture.safari.loadedRules == Fixture.rules([.porn], ownSites: Self.sites(1...11)))
    let events = Array(fixture.partner.sentTamperEvents.dropFirst(sent))
    #expect(events.map(\.kind) == [.weakeningStarted, .weakeningCancelled])
    try Self.expectNoSite(fixture.partner)
  }

  @Test("An edit of the module while it waits drops it, like every pending change")
  func anEditDropsIt() async throws {
    let fixture = await Self.lockdown()
    let model = fixture.model
    let (_, gate) = try await Self.openGate(fixture)
    await gate.waitInstead()
    var stricter = try #require(model.modules[.porn])
    stricter.nudge.openCap -= 1
    await model.commit(stricter)
    #expect(model.pending.bySlot[.porn] == nil)
    Self.advance(fixture, by: Self.day + 60)
    await model.refresh()
    #expect(model.ownSites(for: .porn).count == 11)
  }

}

// MARK: - Ask partner, no partner

extension SafariOnlyRemovalLockdownTests {
  @Test(
    "Paired: the request carries the module and two levels, no site; a yes removes the site at once"
  )
  func askPartnerThenApproved() async throws {
    let fixture = await Self.lockdown()
    let model = fixture.model
    let reloads = await fixture.safari.applyCallCount
    let sent = fixture.partner.sentTamperEvents.count
    let (store, gate) = try await Self.openGate(fixture)
    await gate.askPartner()
    #expect(gate.variantID == "M7-Sent")
    #expect(
      fixture.partner.sentWeakeningRequests
        == [.init(slot: .porn, from: .lockdown, to: .lockdown, change: .removeCustomDomain)])
    #expect(model.ownSites(for: .porn).count == 11)
    #expect(await fixture.safari.applyCallCount == reloads)
    try Self.expectNoSite(fixture.partner)

    // The open request is resumed, never asked twice: from M9 (the same tap again) and from M2's banner.
    await store.removeSite(Self.late)
    guard case .gate(let again)? = store.sheet else {
      Issue.record("expected M7-Sent again")
      return
    }
    #expect(again.variantID == "M7-Sent")
    let detail = ModuleDetailStore(app: model, slot: .porn)
    #expect(detail.requestMessage == "Porn stays at Lockdown until they answer.")
    detail.viewRequest()
    guard case .gate(let banner)? = detail.sheet else {
      Issue.record("expected M7 from the banner")
      return
    }
    #expect(banner.variantID == "M7-Sent")
    #expect(banner.request.action == .removeSafariOnlySite(Self.late))
    #expect(fixture.partner.sentWeakeningRequests.count == 1)

    // A foreground while the partner has not answered changes nothing.
    await model.refresh()
    #expect(model.weakeningRequests[.porn]?.state == .pending)
    #expect(model.ownSites(for: .porn).count == 11)

    fixture.partner.weakeningAnswer = .approved
    await gate.checkAnswer()
    await model.safariBlocker.waitUntilIdle()
    #expect(gate.phase == .done)
    #expect(model.weakeningRequests[.porn] == nil)
    #expect(model.ownSites(for: .porn) == Self.sites(1...10))
    #expect(await fixture.safari.applyCallCount == reloads + 1)
    #expect(
      await fixture.safari.loadedRules == Fixture.rules([.porn], ownSites: Self.sites(1...10)))
    let events = Array(fixture.partner.sentTamperEvents.dropFirst(sent))
    #expect(events.map(\.kind) == [.moduleWeakened])
    #expect(try Self.wire(fixture.partner).contains("remove_custom_domain"))
    try Self.expectNoSite(fixture.partner)
  }

  @Test("Paired: a no removes nothing; \"Wait 24 hours instead\" withdraws the request")
  func deniedThenWait() async throws {
    let fixture = await Self.lockdown()
    let model = fixture.model
    let (_, gate) = try await Self.openGate(fixture)
    await gate.askPartner()
    fixture.partner.weakeningAnswer = .denied
    await gate.checkAnswer()
    #expect(gate.phase == .denied)
    #expect(model.ownSites(for: .porn).count == 11)

    let (_, second) = try await Self.openGate(fixture)
    fixture.partner.weakeningAnswer = .pending
    await second.askPartner()
    #expect(model.weakeningRequests[.porn] != nil)
    await second.waitInstead()
    #expect(model.weakeningRequests[.porn] == nil)
    #expect(model.pending.bySlot[.porn] != nil)
    #expect(model.ownSites(for: .porn).count == 11)
    // Unpairing would leave an enabled Lockdown module without a lock period: the change stops with the partner.
    #expect(model.pendingSlotsCancelledByUnpair == [.porn])
  }

  // MARK: Without a partner

  @Test(
    "Solo: the same answer as for a Screen Time site (LV-12), and a switched-off module waits 24 h"
  )
  func solo() async throws {
    // Enabled, no partner, no lock period: every edit that keeps Lockdown first needs a lock period. That is the
    // rule for a Screen Time site, and a Safari-only site gets no easier one.
    let enabled = await Self.lockdown(paired: false)
    let screenTime = try #require(enabled.model.ownSiteRemoval("site1.example", from: .porn))
    let safariOnly = try #require(enabled.model.ownSiteRemoval(Self.late, from: .porn))
    guard case .screenTime(_, let hard) = screenTime, case .safariOnly(_, _, let soft) = safariOnly
    else {
      Issue.record("unexpected removal kinds")
      return
    }
    #expect(hard == .rejected(.lockdownWithoutPartnerNeedsLockPeriod))
    #expect(soft == hard)
    let store = enabled.webStore(.porn)
    await store.removeSite(Self.late)
    #expect(store.sheet == nil)
    #expect(
      store.removeNotice
        == "You have no partner, so Lockdown needs a lock period (1 day to 1 year).")
    #expect(enabled.model.ownSites(for: .porn).count == 11)

    // Switched off, no partner: only the 24 h delay.
    let off = await Self.lockdown(paired: false, enabled: false)
    let (_, gate) = try await Self.openGate(off)
    #expect(gate.phase == .lockdownChoice(canAsk: false, delayUntil: off.model.now + Self.day))
    await gate.waitInstead()
    #expect(off.model.pending.bySlot[.porn] != nil)
    #expect(off.model.ownSites(for: .porn).count == 11)
    Self.advance(off, by: Self.day)
    await off.model.refresh()
    #expect(off.model.pending.bySlot[.porn] == nil)
    #expect(off.model.ownSites(for: .porn) == Self.sites(1...10))
    #expect(off.partner.sentTamperEvents.isEmpty, "no partner, nothing sent")
  }
}
