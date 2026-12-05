import Foundation
import Testing
import UngoonCore

@testable import Ungoon

@MainActor
@Suite("AppModel")
struct AppModelTests {
  @Test("Launch self-check applies every expected shield (TA-5)")
  func launchApplies() async {
    let harness = await Harness.protected()
    #expect(harness.model.authorization == .approved)
    #expect(harness.model.hasPartner)
    let applied = await harness.screenTime.appliedShields()
    #expect(Set(applied.keys) == [.social, .gaming, .gambling, .porn])
    #expect(harness.model.lastCheck?.after.isHealthy == true)
    for module in harness.model.moduleList {
      #expect(harness.model.protection(for: module) == .protected)
    }
  }

  @Test("A silently dropped shield is repaired and reported once (M1-Repaired)")
  func silentDropRepaired() async {
    let harness = await Harness.protected()
    let repairsBefore = harness.model.repairsInCurrentMonth
    await harness.screenTime.simulateSilentDrop(.gaming)
    await harness.model.refresh()
    #expect(harness.model.activeRepairNotice?.slots == [.gaming])
    #expect(harness.model.repairsInCurrentMonth == repairsBefore + 1)
    #expect(await harness.screenTime.appliedShields()[.gaming] != nil)
  }

  @Test("Revocation raises T6 and tells the partner (TA-1)")
  func revocationWhilePaired() async {
    let harness = await Harness.protected()
    await harness.screenTime.simulateRevocation()
    await harness.model.refresh()
    #expect(harness.model.isTakeoverPresented)
    #expect(harness.model.takeoverPhase == .revoked)
    #expect(harness.partner.sentTamperEvents.map(\.kind) == [.authRevoked])
    // Reported once, not on every foreground.
    await harness.model.refresh()
    #expect(harness.partner.sentTamperEvents.count == 1)
  }

  @Test("Without a partner nothing is sent (TA-6)")
  func revocationSolo() async {
    let harness = await Harness.protected(paired: false)
    await harness.screenTime.simulateRevocation()
    await harness.model.refresh()
    #expect(harness.model.isTakeoverPresented)
    #expect(harness.partner.sentTamperEvents.isEmpty)
    #expect(harness.partner.sentHeartbeats.isEmpty)
  }

  @Test("T6 Turn back on restores shields")
  func restore() async {
    let harness = await Harness.protected()
    await harness.screenTime.simulateRevocation()
    await harness.model.refresh()
    await harness.model.restoreProtection()
    #expect(harness.model.takeoverPhase == .restored)
    #expect(harness.model.authorization == .approved)
    #expect(await harness.screenTime.appliedShields().count == 4)
  }

  @Test("A 24 h weakening matures on a later foreground (LV-11)")
  func pendingMatures() async throws {
    let harness = await Harness.protected()
    var porn = try #require(harness.module(.porn))
    porn.level = .commit
    await harness.model.schedulePendingChange(porn)
    #expect(harness.model.pending.bySlot[.porn] != nil)
    #expect(harness.partner.sentTamperEvents.last?.kind == .weakeningStarted)
    #expect(harness.partner.sentTamperEvents.last?.weakenChange == .lowerLevel)

    harness.clock.advance(by: 23 * 3600)
    await harness.model.refresh()
    #expect(harness.module(.porn)?.level == .lockdown)

    harness.clock.advance(by: 2 * 3600)
    await harness.model.refresh()
    #expect(harness.module(.porn)?.level == .commit)
    #expect(harness.model.appliedChanges[.porn] != nil)
    #expect(harness.partner.sentTamperEvents.last?.kind == .moduleWeakened)
  }

  @Test("Cancelling a pending change is immediate and reported")
  func cancelPending() async throws {
    let harness = await Harness.protected()
    var porn = try #require(harness.module(.porn))
    porn.level = .nudge
    await harness.model.schedulePendingChange(porn)
    await harness.model.cancelPendingChange(.porn)
    #expect(harness.model.pending.bySlot.isEmpty)
    #expect(harness.partner.sentTamperEvents.last?.kind == .weakeningCancelled)
  }

  @Test("Everything sent uses only allowlisted keys (PR-1, D7)")
  func outboundPrivacy() async throws {
    let harness = await Harness.protected()
    var porn = try #require(harness.module(.porn))
    porn.level = .commit
    await harness.model.schedulePendingChange(porn)
    await harness.screenTime.simulateRevocation()
    await harness.model.refresh()
    #expect(!harness.partner.sentHeartbeats.isEmpty)
    let keys = try outboundKeys(harness.partner)
    #expect(!keys.isEmpty)
    #expect(keys.isSubset(of: OutboundPayloadKeys.allowlist))
  }

  @Test("State survives a relaunch through storage")
  func persistence() async {
    let harness = await Harness.protected()
    harness.model.setWhy("For the flat.")
    harness.model.setModuleWhy("A week of rent.", for: .gambling)
    let snapshot = harness.model.snapshot
    let data = try? JSONEncoder().encode(snapshot)
    let decoded = data.flatMap { try? JSONDecoder().decode(DeviceSnapshot.self, from: $0) }
    #expect(decoded == snapshot)
    #expect(decoded?.moduleWhy[.gambling] == "A week of rent.")
  }

  @Test("Module notes: empty text removes the note")
  func moduleWhyRemoval() {
    let harness = Harness()
    harness.model.setModuleWhy("x", for: .social)
    harness.model.setModuleWhy("   ", for: .social)
    #expect(harness.model.moduleWhy.isEmpty)
  }

  @Test("O7 pre-prompt is offered once per trigger, only while undetermined")
  func prePromptOnce() async {
    let harness = Harness(notifications: FakeNotificationPermissionClient(current: .notDetermined))
    await harness.model.refreshNotifications()
    harness.model.offerPrePrompt(.pairing)
    #expect(harness.model.prePrompt == .pairing)
    harness.model.prePrompt = nil
    harness.model.offerPrePrompt(.pairing)
    #expect(harness.model.prePrompt == nil)
  }
}

@Suite("ProtectionResolver")
struct ProtectionResolverTests {
  @Test("Access off wins over everything")
  func needsAccess() {
    let module = Module(
      id: .social, targets: ShieldTargetSet(counts: TargetCounts(applications: 1)))
    #expect(
      ProtectionResolver.status(
        for: module, authorization: .denied, report: nil, hasPendingChange: false)
        == .needsAccess)
  }

  @Test("Off, no targets, pending")
  func basics() {
    var module = Module(id: .gaming)
    #expect(
      ProtectionResolver.status(
        for: module, authorization: .approved, report: nil, hasPendingChange: false)
        == .noTargets)
    module.targets = ShieldTargetSet(counts: TargetCounts(applications: 2))
    #expect(
      ProtectionResolver.status(
        for: module, authorization: .approved, report: nil, hasPendingChange: true)
        == .changePending)
    module.isEnabled = false
    #expect(
      ProtectionResolver.status(
        for: module, authorization: .approved, report: nil, hasPendingChange: false)
        == .off)
  }

  @Test("Home order: failing first, then Lockdown, Commit, Nudge, then off")
  func homeOrder() {
    let social = Module(id: .social)
    let gaming = Module(id: .gaming)
    var porn = Module(id: .porn)
    porn.isEnabled = false
    let gambling = Module(id: .gambling)
    let order = ProtectionResolver.homeOrder([
      (module: social, status: .protected), (module: porn, status: .off),
      (module: gaming, status: .notProtected), (module: gambling, status: .protected),
    ])
    #expect(order.map(\.id) == [.gaming, .gambling, .social, .porn])
  }
}

@Suite("InviteCode")
struct InviteCodeTests {
  @Test(
    "Normalises case, dashes and ambiguous characters",
    arguments: [
      ("k7p2-xq9m", "K7P2XQ9M"), ("K7P2 XQ9M", "K7P2XQ9M"), ("O0I1L", ""),
      ("K7P2XQ9MZZ", "K7P2XQ9M"),
    ])
  func normalise(input: String, expected: String) {
    #expect(InviteCode.normalise(input) == expected)
  }

  @Test("Display form")
  func display() {
    #expect(InviteCode.display("k7p2xq") == "K7P2-XQ")
    #expect(InviteCode.isComplete("K7P2-XQ9M"))
    #expect(!InviteCode.isComplete("K7P2-XQ9"))
  }
}

@MainActor
@Suite("PR-5 discreet notifications reach the server")
struct DiscreetNotificationsTests {
  @Test("Signing in writes the device's discreet flag before the first pairing (ON-5)")
  func writtenAtAccountCreation() async {
    let harness = Harness()
    #expect(harness.partner.discreetNotifications == nil)
    let store = SignInStore(app: harness.model)
    await store.continueWithApple()
    #expect(harness.model.account != nil)
    #expect(harness.partner.discreetNotifications == harness.model.settings.discreetNotifications)
  }

  @Test("T4 toggle writes the flag to the server")
  func toggleWritesServer() async {
    let harness = await Harness.protected()
    await harness.model.setDiscreetNotifications(false).value
    #expect(harness.partner.discreetNotifications == false)
    let store = NotificationsStore(app: harness.model)
    store.discreet = true
    #expect(store.discreet)
    await harness.model.refresh()
    #expect(harness.partner.discreetNotifications == true)
  }

  @Test("Offline: kept on the device and retried on the next foreground")
  func retriedAfterOffline() async {
    let harness = await Harness.protected()
    harness.partner.isOffline = true
    await harness.model.setDiscreetNotifications(false).value
    #expect(harness.model.settings.discreetNotifications == false)
    harness.partner.isOffline = false
    await harness.model.refresh()
    #expect(harness.partner.discreetNotifications == false)
  }

  @Test("Signed out: nothing is sent")
  func signedOutSendsNothing() async {
    let harness = Harness()
    await harness.model.setDiscreetNotifications(false).value
    #expect(harness.partner.discreetNotifications == nil)
  }
}

@MainActor
@Suite("G2 shield hand-offs route to X1 · Get help")
struct ShieldHandoffTests {
  @Test("A hand-off opens Get help for that hand-off id, with the shield origin")
  func opensGetHelp() async {
    let harness = await Harness.protected()
    let handoff = ShieldHandoff(slot: .gambling, at: harness.model.now)
    harness.handoffs.queued = [handoff]
    await harness.model.refresh()
    #expect(harness.model.helpPresentation?.id == handoff.id)
    #expect(harness.model.helpPresentation?.handoff?.slot == .gambling)
    #expect(harness.model.helpPresentation?.origin == .shield(handoff))
    #expect(harness.handoffs.queued.isEmpty)
  }

  @Test("Routes before any network call: the backend is still hanging")
  func routesBeforeNetwork() async {
    let harness = await Harness.protected()
    let handoff = ShieldHandoff(slot: .social, at: harness.model.now)
    harness.handoffs.queued = [handoff]
    harness.partner.holdsCalls = true
    let refresh = Task { await harness.model.refresh() }
    await harness.partner.waitUntilHeld()
    #expect(harness.model.helpPresentation?.id == handoff.id)
    harness.partner.releaseHeldCalls()
    await refresh.value
    #expect(harness.model.helpPresentation?.id == handoff.id)
  }

  @Test("Launch routes before its first await, with the backend hanging")
  func launchRoutesFirst() async {
    let harness = await Harness.protected()
    let handoff = ShieldHandoff(slot: .gaming, at: harness.model.now)
    harness.handoffs.queued = [handoff]
    harness.partner.holdsCalls = true
    let launch = Task { await harness.model.launch() }
    await harness.partner.waitUntilHeld()
    #expect(harness.model.helpPresentation?.id == handoff.id)
    harness.partner.releaseHeldCalls()
    await launch.value
  }

  @Test("The same module twice presents twice (routed by id, never by slot)")
  func sameSlotTwice() async {
    let harness = await Harness.protected()
    let first = ShieldHandoff(slot: .social, at: harness.model.now)
    harness.handoffs.queued = [first]
    await harness.model.refresh()
    #expect(harness.model.helpPresentation?.id == first.id)
    // Still showing: a second tap from the same block screen replaces it with a new presentation.
    let second = ShieldHandoff(slot: .social, at: harness.model.now)
    harness.handoffs.queued = [second]
    await harness.model.refresh()
    #expect(harness.model.helpPresentation?.id == second.id)
    #expect(first.id != second.id)
    // Closed in between: the next tap presents again.
    harness.model.closeHelp()
    let third = ShieldHandoff(slot: .social, at: harness.model.now)
    harness.handoffs.queued = [third]
    await harness.model.refresh()
    #expect(harness.model.helpPresentation?.id == third.id)
  }

  @Test("Several queued: the newest one is shown")
  func newestWins() async {
    let harness = await Harness.protected()
    let older = ShieldHandoff(slot: .gaming, at: harness.model.now - 120)
    let newer = ShieldHandoff(slot: .social, at: harness.model.now - 10)
    harness.handoffs.queued = [newer, older]
    await harness.model.refresh()
    #expect(harness.model.helpPresentation?.id == newer.id)
  }

  @Test("Stale: hand-offs 10 min or older are ignored")
  func staleIgnored() async {
    let harness = await Harness.protected()
    harness.handoffs.queued = [ShieldHandoff(slot: .social, at: harness.model.now - 11 * 60)]
    await harness.model.refresh()
    #expect(harness.model.helpPresentation == nil)
    #expect(harness.handoffs.queued.isEmpty)
  }

  @Test("No slot (PF-09) → X1-Shield-Generic")
  func nilSlotGeneric() async throws {
    let harness = await Harness.protected()
    harness.handoffs.queued = [ShieldHandoff(slot: nil, at: harness.model.now)]
    await harness.model.refresh()
    let context = try #require(harness.model.helpPresentation)
    #expect(context.handoff != nil)
    #expect(context.handoff?.slot == nil)
    #expect(GetHelpStore(app: harness.model, context: context).variantID == "X1-Shield-Generic")
  }

  @Test("A legacy (v1) record without an id decodes, gets an id and is routed")
  func legacyRecordRoutes() async throws {
    let harness = await Harness.protected()
    let at = harness.model.now.timeIntervalSinceReferenceDate
    let json = #"[{"slot":"gaming","kind":"commitReason","at":\#(at)}]"#
    let records = ShieldHandoffRecord.decodeQueue(Data(json.utf8))
    let record = try #require(records.first)
    harness.handoffs.queued = records.map(ShieldHandoff.init(record:))
    await harness.model.refresh()
    let context = try #require(harness.model.helpPresentation)
    #expect(context.id == record.id)
    #expect(context.handoff?.slot == .gaming)
    #expect(context.handoff?.kind == .getHelp)
  }

  @Test("Held until onboarding is finished, then shown if still fresh")
  func heldUntilOnboarded() async {
    let harness = Harness()
    let handoff = ShieldHandoff(slot: .social, at: harness.model.now)
    harness.handoffs.queued = [handoff]
    await harness.model.refresh()
    #expect(harness.model.helpPresentation == nil)
    #expect(harness.handoffs.queued.isEmpty)
    harness.model.completeOnboarding()
    #expect(harness.model.helpPresentation?.id == handoff.id)
  }

  @Test("A held hand-off that went stale during onboarding is dropped")
  func heldGoesStale() async {
    let harness = Harness()
    harness.handoffs.queued = [ShieldHandoff(slot: .social, at: harness.model.now)]
    await harness.model.refresh()
    harness.clock.now += ShieldHandoff.staleAfterSeconds
    harness.model.completeOnboarding()
    #expect(harness.model.helpPresentation == nil)
  }

  @Test("Get help from a module uses the same cover; a hand-off replaces it without a second cover")
  func moduleHelpSharesTheCover() async {
    let harness = await Harness.protected()
    harness.model.openHelp(.module(.gambling))
    #expect(harness.model.helpPresentation?.origin == .module(.gambling))
    #expect(harness.model.helpPresentation?.handoff == nil)
    let handoff = ShieldHandoff(slot: .gaming, at: harness.model.now)
    harness.handoffs.queued = [handoff]
    await harness.model.refresh()
    #expect(harness.model.helpPresentation?.id == handoff.id)
    harness.model.closeHelp()
    #expect(harness.model.helpPresentation == nil)
  }
}
