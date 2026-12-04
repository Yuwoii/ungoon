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
    let model = AppModel(environment: env, snapshot: DeviceSnapshot())
    await model.refresh()
    let store = OnboardingStore(app: model, step: .modules)
    store.setEnabled(.social, true)
    store.setEnabled(.gaming, true)
    store.pickerItem = SlotItem(slot: .social)
    var selection = FakeSelection()
    selection.apps = ["App A"]
    store.savePick(PickerSelection(opaque: selection.opaque, counts: selection.counts))
    store.protect()
    await store.skipWhy()
    #expect(store.resultVariantID == "O6-Partial")
    #expect(!store.showsProtectedResult)

    // "Pick Gaming apps" → Done → retry; iOS takes its time with Gaming's shield.
    store.pickUnpicked()
    store.savePick(PickerSelection(opaque: selection.opaque, counts: selection.counts))
    await gated.hold(.gaming)
    let retry = Task { await store.retryFailed() }
    await gated.waitUntilHeld()
    #expect(store.step == .result)
    #expect(store.applyStates[.gaming] == .checking)
    #expect(store.unprotectedSlots.isEmpty)
    #expect(store.isApplying)
    #expect(!store.showsProtectedResult, "no verdict before the self-check has run")
    #expect(store.resultVariantID == "O6-Applying")

    await gated.release()
    await retry.value
    #expect(!store.isApplying)
    #expect(store.showsProtectedResult)
    #expect(store.resultVariantID == "O6-Protected")
  }
}
