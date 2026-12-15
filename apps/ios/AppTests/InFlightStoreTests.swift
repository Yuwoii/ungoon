import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// What a store shows or offers while one of its awaited calls is still on its way.
@MainActor
@Suite("Stores while a call is in flight (P3, P4, O6)")
struct InFlightStoreTests {
  @Test("O7-Pairing is still offered when P3 closed before the invite came back")
  func prePromptWhenInviteReturnsAfterSheetClosed() async {
    let harness = Harness(notifications: FakeNotificationPermissionClient(current: .notDetermined))
    let model = harness.model
    harness.partner.account = PreviewData.alex
    await model.refresh()
    let hub = PartnerHubStore(app: model)
    hub.invite()
    #expect(hub.sheet == .askKinds)
    await hub.kindsAnswered()
    #expect(hub.sheet == .invite)
    // P3 is open and its `createInvite()` is still on its way; the user taps "Done" and the sheet closes.
    let invite = InviteStore(app: model)
    hub.sheet = nil
    hub.sheetDismissed()
    #expect(model.prePrompt == nil)
    // Now the invite comes back: nothing will report another dismissal, so the prompt is offered here.
    await invite.create()
    #expect(hub.variant == .invitePending)
    #expect(model.prePrompt == .pairing)
    #expect(model.queuedPrePrompt == nil)
    // An unrelated P1 sheet closing later shows nothing more.
    model.prePrompt = nil
    hub.unpair()
    hub.sheet = nil
    hub.sheetDismissed()
    #expect(model.prePrompt == nil)
  }

  @Test("O7-Partner is still offered when P4 closed before the accept came back")
  func prePromptWhenAcceptReturnsAfterSheetClosed() async {
    let harness = Harness(notifications: FakeNotificationPermissionClient(current: .notDetermined))
    let model = harness.model
    harness.partner.account = Account(displayName: "Robin", method: .apple)
    await model.refresh()
    let hub = PartnerHubStore(app: model)
    hub.enterCode()
    #expect(hub.sheet == .enterCode)
    let accept = AcceptInviteStore(app: model, code: "K7P2XQ9M")
    await accept.lookUp()
    hub.sheet = nil
    hub.sheetDismissed()
    await accept.accept()
    #expect(accept.phase == .done)
    #expect(model.prePrompt == .partner)
  }

  @Test("O6: 'You're protected.' is not shown while a retry is still applying or checking")
  func protectedOnlyWhenNothingIsChecking() async {
    let fake = FakeScreenTimeAdapter()
    let gated = GatedScreenTimeAdapter(fake: fake)
    var env = AppEnvironment.fake(screenTime: fake)
    env.screenTime = gated
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = true
    let model = AppModel(environment: env, snapshot: snapshot)
    await model.refresh()
    // O6-Partial after a first apply iOS did not keep; the module is saved with its picks.
    var picks = FakeSelection()
    picks.apps = ["App A"]
    var module = Module.withDefaults(.social)
    module.targets = ShieldTargetSet(opaque: picks.opaque, counts: picks.counts)
    model.setUpModules([module])
    let store = FirstProtectionApplyStore(
      app: model, module: module, phase: .partial(.notProtected))
    #expect(store.variantID == "O6-Partial")
    #expect(store.canRetry)

    // "Try again" waits on iOS.
    await gated.hold(.social)
    let retry = Task { await store.retry() }
    await gated.waitUntilHeld()
    #expect(store.isApplying)
    #expect(store.variantID == "O6-Applying", "no verdict before the self-check has run")

    await gated.release()
    await retry.value
    #expect(!store.isApplying)
    #expect(store.variantID == "O6-Protected")
  }
}
