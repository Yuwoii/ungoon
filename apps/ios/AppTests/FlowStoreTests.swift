import Foundation
import Testing
import UngoonCore

@testable import Ungoon

@MainActor
@Suite("Onboarding (O1–O7)")
struct OnboardingStoreTests {
  @Test("Skip jumps to the honesty page, never past it")
  func skip() {
    let store = OnboardingStore(app: PreviewData.model(.fresh))
    store.skip()
    #expect(store.page == OnboardingStore.pageCount - 1)
    #expect(store.step == .explainer)
    store.next()
    #expect(store.step == .authorization)
  }

  @Test("Fake approve → modules → protect → applied, onboarding complete")
  func happyPath() async {
    let model = PreviewData.model(.fresh)
    let auth = AuthorizationStore(app: model)
    await auth.start()
    #expect(auth.phase == .fake)
    await auth.fakeAnswer(.approve)
    #expect(auth.phase == .approved)

    let store = OnboardingStore(app: model, step: .authorization)
    store.authorizationFinished(.approved)
    #expect(store.step == .modules)
    store.setEnabled(.social, true)
    store.setEnabled(.gaming, true)
    #expect(store.o4VariantID == "O4-Default")
    store.pickerItem = SlotItem(slot: .social)
    var selection = FakeSelection()
    selection.apps = ["App A", "App B"]
    store.savePick(PickerSelection(opaque: selection.opaque, counts: selection.counts))
    store.pickerItem = SlotItem(slot: .gaming)
    store.savePick(PickerSelection(opaque: selection.opaque, counts: selection.counts))
    #expect(store.canProtect)
    store.protect()
    store.whyDraft = "Evenings back."
    await store.saveWhy()
    #expect(store.step == .result)
    #expect(store.resultVariantID == "O6-Protected")
    store.finish()
    #expect(model.onboardingComplete)
    #expect(model.whyNote == "Evenings back.")
    #expect(model.modules[.social]?.level == .nudge)
    #expect(model.modules[.gaming]?.level == .commit)
  }

  @Test("Denial goes to O3; continuing without blocking still reaches setup")
  func denial() async {
    let model = PreviewData.model(.fresh)
    let auth = AuthorizationStore(app: model)
    await auth.fakeAnswer(.deny)
    #expect(auth.phase == .denied)
    let store = OnboardingStore(app: model, step: .authorization)
    store.authorizationFinished(.denied)
    #expect(store.step == .denied)
    store.continueWithoutBlocking()
    #expect(store.o4VariantID == "O4-NoAccess")
  }

  @Test("Porn at Lockdown without a partner needs a lock period (LV-12)")
  func needsLock() {
    let store = OnboardingStore(app: PreviewData.model(.freshApproved), step: .modules)
    store.setEnabled(.porn, true)
    #expect(store.o4VariantID == "O4-NeedsLockPeriod")
    #expect(!store.canProtect)
    store.setLockPeriod(.porn, days: 7)
    #expect(store.canProtect)
    store.lower(.porn)
    #expect(store.drafts[.porn]?.level == .commit)
  }

  @Test("A one-off apply failure is repaired by the follow-up self-check (TA-5)")
  func partial() async {
    let model = PreviewData.model(.freshApproved)
    await model.env.fakeScreenTime?.setFailNextApply(true)
    let store = OnboardingStore(app: model, step: .modules)
    store.setEnabled(.social, true)
    store.pickerItem = SlotItem(slot: .social)
    var selection = FakeSelection()
    selection.apps = ["App A"]
    store.savePick(PickerSelection(opaque: selection.opaque, counts: selection.counts))
    store.protect()
    await store.skipWhy()
    #expect(store.resultVariantID == "O6-Protected")
    #expect(await model.env.screenTime.appliedShields()[.social] != nil)
  }
}

@MainActor
@Suite("Partner stores (P1–P8)")
struct PartnerStoreTests {
  @Test("P2 → P3: sign in with Apple, name, then an invite")
  func signInAndInvite() async {
    let model = PreviewData.model(.soloSocial)
    let signIn = SignInStore(app: model)
    await signIn.continueWithApple()
    #expect(signIn.phase == .displayName)
    signIn.displayName = "  Alex  "
    await signIn.saveName()
    #expect(signIn.phase == .done)
    #expect(model.account?.displayName == "Alex")

    let invite = InviteStore(app: model)
    await invite.create()
    guard case .ready(let value) = invite.phase else {
      Issue.record("expected an invite")
      return
    }
    #expect(value.code.count == 8)
    #expect(PartnerHubStore(app: model).variant == .invitePending)
    let text = invite.shareText(value)
    #expect(!text.contains("Social"))
  }

  @Test("P2 → P3 → O7: the pairing pre-prompt waits until the P3 sheet has closed")
  func prePromptAfterInviteSheet() async {
    let harness = Harness(notifications: FakeNotificationPermissionClient(current: .notDetermined))
    let model = harness.model
    await model.refreshNotifications()
    let hub = PartnerHubStore(app: model)
    hub.invite()
    #expect(hub.sheet == .signInThenInvite)
    let signIn = SignInStore(app: model)
    await signIn.continueWithApple()
    signIn.displayName = "Robin"
    await signIn.saveName()
    hub.signInFinished()
    #expect(hub.sheet == .invite)
    // SwiftUI reports P2's dismissal while P3 is already the sheet: nothing may be presented then.
    hub.sheetDismissed()
    await InviteStore(app: model).create()
    #expect(hub.variant == .invitePending)
    #expect(hub.sheet == .invite)
    #expect(model.prePrompt == nil)
    #expect(model.queuedPrePrompt == .pairing)
    hub.sheetDismissed()
    #expect(model.prePrompt == nil)
    // "Done" on P3.
    hub.sheet = nil
    hub.sheetDismissed()
    #expect(model.prePrompt == .pairing)
    #expect(model.queuedPrePrompt == nil)
    // Once per trigger (ON-7).
    model.prePrompt = nil
    await InviteStore(app: model).create()
    hub.sheetDismissed()
    #expect(model.prePrompt == nil)
  }

  @Test("P4: a valid code confirms then accepts; bad codes get one generic error")
  func acceptInvite() async {
    let model = PreviewData.model(.soloSocial)
    model.env.fakePartner?.account = PreviewData.alex
    model.setAccount(PreviewData.alex)
    let store = AcceptInviteStore(app: model)
    store.normaliseInput("k7p2xq9m")
    #expect(store.code == "K7P2-XQ9M")
    await store.lookUp()
    #expect(store.phase == .confirm(inviter: "Alex"))
    await store.accept()
    #expect(store.phase == .done)
    #expect(model.friends.map(\.displayName) == ["Alex"])

    let bad = AcceptInviteStore(app: model, code: "ZZZZ-ZZZZ")
    await bad.lookUp()
    #expect(bad.variantID == "P4-Error")
  }

  @Test("P4: offline is reported, own invite is P4-Self")
  func acceptErrors() async {
    let model = PreviewData.model(.invitePending)
    let own = AcceptInviteStore(app: model, code: PreviewData.invite.code)
    await own.lookUp()
    #expect(own.variantID == "P4-Self")
    model.env.fakePartner?.isOffline = true
    let offline = AcceptInviteStore(app: model, code: "K7P2XQ9M")
    await offline.lookUp()
    #expect(offline.phase == .failed(.offline))
  }

  @Test("O6-Partial when the shield stays missing")
  func partialPersistent() async {
    let model = PreviewData.model(.freshApproved)
    let store = OnboardingStore(app: model, step: .modules)
    store.setEnabled(.social, true)
    store.pickerItem = SlotItem(slot: .social)
    var selection = FakeSelection()
    selection.extraApps = 51
    store.savePick(PickerSelection(opaque: selection.opaque, counts: selection.counts))
    store.protect()
    await store.skipWhy()
    #expect(store.resultVariantID == "O6-Partial")
    #expect(store.failedSlots == [.social])
  }

  @Test("O6: a module switched on with nothing picked is not an iOS failure, and picking fixes it")
  func partialWithoutTargets() async {
    let model = PreviewData.model(.freshApproved)
    let store = OnboardingStore(app: model, step: .modules)
    store.setEnabled(.social, true)
    store.setEnabled(.gaming, true)
    store.pickerItem = SlotItem(slot: .social)
    var selection = FakeSelection()
    selection.apps = ["App A"]
    store.savePick(PickerSelection(opaque: selection.opaque, counts: selection.counts))
    // FL-01 step 7: a module with no targets can be finished later, so O4 does not block.
    #expect(store.canProtect)
    #expect(store.protectTitle == "Protect 2 modules")
    store.protect()
    await store.skipWhy()
    #expect(store.resultVariantID == "O6-Partial")
    #expect(store.failedSlots.isEmpty)
    #expect(store.unpickedSlots == [.gaming])
    #expect(store.applyStates[.social] == .applied)
    // "Try again" changes nothing for it: there is still nothing to shield.
    await store.retryFailed()
    #expect(store.unpickedSlots == [.gaming])
    #expect(store.failedSlots.isEmpty)
    store.pickUnpicked()
    #expect(store.pickerItem?.slot == .gaming)
    store.savePick(PickerSelection(opaque: selection.opaque, counts: selection.counts))
    await store.retryFailed()
    #expect(store.resultVariantID == "O6-Protected")
    #expect(store.unprotectedSlots.isEmpty)
  }

  // The Linux type-check stand-in for `String(localized:)` (scripts/app-typecheck-linux.sh) returns the key
  // text, so the singular forms from the String Catalog can only be checked on Apple platforms.
  #if canImport(Darwin)
    @Test("Counts use the catalog's plural forms")
    func plurals() async {
      let model = PreviewData.model(.freshApproved)
      let store = OnboardingStore(app: model, step: .modules)
      store.setEnabled(.social, true)
      #expect(store.protectTitle == "Protect 1 module")
      #expect(
        TargetText.counts(TargetCounts(applications: 1, categories: 1, webDomains: 1))
          == "1 app · 1 category · 1 site")
      #expect(
        TargetText.counts(TargetCounts(applications: 2, categories: 3, webDomains: 4))
          == "2 apps · 3 categories · 4 sites")
      let lock = LockPeriodStore(app: PreviewData.model(.protected), slot: .gambling)
      #expect(lock.presetAccessibilityLabel(1).hasPrefix("1 day, ends "))
      #expect(lock.presetAccessibilityLabel(7).hasPrefix("7 days, ends "))
      let saved = PreviewData.model(.soloSocial)
      saved.saveUrge(rating: nil)
      #expect(SOSStore(app: saved).savedLine == "Saved. That's 1 urge ridden out this month.")
      #expect(
        SOSStore(app: PreviewData.model(.urgesSaved)).savedLine
          == "Saved. That's 4 urges ridden out this month.")
    }
  #endif

  @Test("P5 variants")
  func overviewVariants() {
    #expect(PreviewData.overviewStore(.loaded).variant == .loaded)
    #expect(PreviewData.overviewStore(.stale).variant == .stale)
    #expect(PreviewData.overviewStore(.overallOnly).variant == .overallOnly)
    #expect(PreviewData.overviewStore(.empty).variant == .empty)
  }

  @Test("P6: approve, deny, already answered, expired")
  func decisions() async {
    let model = PreviewData.model(.partnerFor)
    let store = RequestDecisionStore(app: model, request: PreviewData.unlockRequest)
    #expect(store.variantID == "P6-Unlock")
    await store.approve(minutes: 30)
    #expect(store.variantID == "P6-Answered")
    let again = RequestDecisionStore(app: model, request: PreviewData.unlockRequest)
    await again.deny()
    #expect(again.phase == .answered("Already answered on your other device."))
    (model.env.clock as? FixedClock)?.advance(by: 3600)
    let late = RequestDecisionStore(app: model, request: PreviewData.weakeningRequest)
    #expect(late.variantID == "P6-Weakening")
    let expired = RequestDecisionStore(app: model, request: PreviewData.unlockRequest)
    #expect(expired.variantID == "P6-Expired")
  }

  @Test("P7 sentences never carry a Custom label")
  func alertSentences() {
    let store = PreviewData.alertsStore(.weakened(slot: .custom1, from: .lockdown, to: .commit))
    let sentence = store.alerts.first.map(store.sentence) ?? ""
    #expect(sentence.contains("Custom 1"))
  }

  @Test("P8: Lockdown makes unpairing a 24 h wait; otherwise immediate")
  func unpair() async {
    let gated = UnpairStore(app: PreviewData.model(.protected))
    #expect(gated.variantID == "P8-Gated")
    gated.waitInstead()
    if case .scheduled = gated.phase {} else { Issue.record("expected scheduled") }

    let model = PreviewData.model(.pairedNoLockdown)
    let now = UnpairStore(app: model)
    #expect(now.variantID == "P8-Immediate")
    await now.unpair()
    #expect(now.phase == .done)
    #expect(!model.hasPartner)
  }
}

@MainActor
@Suite("SOS (X1–X6)")
struct SOSStoreTests {
  @Test("Hub variants")
  func hub() {
    #expect(SOSStore(app: PreviewData.model(.protected)).variantID == "X1-Paired")
    #expect(SOSStore(app: PreviewData.model(.soloSocial)).variantID == "X1-Solo")
    #expect(
      SOSStore(app: PreviewData.model(.protected), context: SOSContext(fromGambling: true))
        .variantID
        == "X1-Gambling")
  }

  @Test("Timer runs 10 minutes, then check-out saves on device only")
  func timer() async {
    let model = PreviewData.model(.protected)
    let clock = model.env.clock as? FixedClock
    let store = SOSStore(app: model)
    store.startTimer()
    #expect(store.variantID == "X2-Running")
    clock?.advance(by: 138)
    #expect(store.secondsRemaining(at: model.now) == 462)
    #expect(store.accessibilityRemaining(at: model.now) == "8 minutes left")
    clock?.advance(by: 500)
    #expect(store.variantID == "X2-Done")
    store.finishTimer()
    #expect(store.phase == .checkOut)
    store.rate(2)
    #expect(store.phase == .saved)
    #expect(model.urgesThisMonth == 1)
    #expect(model.urgeRecords.last?.rating == 2)
    #expect(model.env.fakePartner?.sentTamperEvents.isEmpty == true)
  }

  @Test("Ping: sent, then throttled for 10 minutes, queued offline")
  func ping() async {
    let model = PreviewData.model(.protected)
    let store = SOSStore(app: model)
    await store.ping()
    #expect(store.variantID == "X5-Sent")
    await store.ping()
    #expect(store.variantID == "X5-Throttled")
    model.env.fakePartner?.isOffline = true
    await store.ping()
    #expect(store.variantID == "X5-Queued")
  }

  @Test("X4: edit general and module notes")
  func why() {
    let model = PreviewData.model(.protected)
    let store = WhyStore(app: model)
    #expect(store.variant == .empty)
    store.begin(.general)
    #expect(store.variant == .edit)
    store.draft = "For the flat."
    store.save()
    store.begin(.module(.gambling))
    store.draft = "Rent."
    store.save()
    #expect(store.variant == .view)
    #expect(store.moduleNotes.map(\.slot) == [.gambling])
    store.begin(.general)
    store.draft = String(repeating: "a", count: AppModel.whyLimit + 1)
    #expect(store.isTooLong)
    store.save()
    #expect(model.whyNote == "For the flat.")
  }

  @Test("Solo add-partner switches to the Partner tab and closes SOS")
  func addPartner() {
    let model = PreviewData.model(.soloSocial)
    model.openSOS()
    SOSStore(app: model).addPartner()
    #expect(model.selectedTab == .partner)
    #expect(model.sosPresentation == nil)
  }
}

@MainActor
@Suite("Settings (T1–T7)")
struct SettingsStoreTests {
  @Test("T5 variants")
  func protectionVariants() {
    #expect(ProtectionStatusStore(app: PreviewData.model(.protected)).variant == .ok)
    #expect(ProtectionStatusStore(app: PreviewData.model(.repaired)).variant == .repaired)
    #expect(ProtectionStatusStore(app: PreviewData.model(.notProtected)).variant == .failed)
    #expect(ProtectionStatusStore(app: PreviewData.model(.checking)).variant == .checking)
  }

  @Test("T2: export, then delete signs out (never blocked by Lockdown)")
  func account() async {
    let model = PreviewData.model(.protected)
    let store = AccountStore(app: model)
    #expect(store.variantID == "T2-SignedIn")
    await store.export()
    if case .exported(let json) = store.phase {
      #expect(json.contains("Alex"))
    } else {
      Issue.record("expected export")
    }
    store.askDelete()
    #expect(store.variantID == "T2-DeleteConfirm")
    await store.delete()
    #expect(store.variantID == "T2-Deleted")
    #expect(!model.isSignedIn)
  }

  @Test("T3: only the allowed thresholds are stored")
  func checkIns() {
    let model = PreviewData.model(.protected)
    model.setHeartbeatThreshold(48)
    #expect(model.settings.heartbeatThresholdHours == 48)
    model.setHeartbeatThreshold(5)
    #expect(model.settings.heartbeatThresholdHours == 48)
  }

  @Test("T6 variants and Go to Home")
  func takeover() {
    let model = PreviewData.model(.takeover(.restored))
    model.isTakeoverPresented = true
    let store = TakeoverStore(app: model)
    #expect(store.variantID == "T6-Restored")
    store.goHome()
    #expect(!model.isTakeoverPresented)
    #expect(
      TakeoverStore(app: PreviewData.model(.takeover(.revoked))).revokedMessage.contains("Sam"))
  }

  @Test("T7 lists exactly UngoonCore's allowlist")
  func privacy() {
    #expect(Set(PrivacyFacts.outboundFields) == OutboundPayloadKeys.allowlist)
  }
}

@MainActor
@Suite("Settings and gate stores (T3, T4, O7, M7, P2)")
struct SmallStoreTests {
  @Test("T3: threshold and overall-only go through the model; invalid thresholds are ignored")
  func checkIns() {
    let store = CheckInsStore(app: PreviewData.model(.protected))
    #expect(store.partnerName != nil)
    store.threshold = 72
    #expect(store.app.settings.heartbeatThresholdHours == 72)
    store.threshold = 5
    #expect(store.threshold == 72)
    store.overallOnly = true
    #expect(store.app.settings.overallStateOnly)
    // Brief D6 (2026-12-03): the toggle is not offered in v1; the partner sees per-module levels.
    #expect(!CheckInsStore.offersOverallOption)
    #expect(CheckInsStore(app: PreviewData.model(.soloSocial)).partnerName == nil)
  }

  @Test("T4: the preview line follows discreet mode and never names an app")
  func notifications() {
    let store = NotificationsStore(app: PreviewData.model(.protected))
    store.discreet = true
    #expect(store.previewLine.contains("a module"))
    store.discreet = false
    #expect(store.previewLine.contains("Gaming"))
  }

  @Test("O7: titles per trigger; Partner names the newest friend")
  func prePrompt() {
    let model = PreviewData.model(.partnerFor)
    let partner = PrePromptStore(trigger: .partner, app: model)
    if let newest = model.friends.last?.displayName {
      #expect(partner.title.contains(newest))
    }
    #expect(!PrePromptStore(trigger: .allowance, app: model).title.isEmpty)
  }

  @Test("M7: 'Wait 24 hours' keeps one M8 store, so Cancel stays cancelled")
  func gateKeepsPendingStore() async {
    let model = PreviewData.model(.protected)
    let gate = PreviewData.gateStore(model, slot: .porn, to: .commit)
    await gate.waitInstead()
    let pending = gate.pendingStore
    #expect(pending != nil)
    await pending?.cancel()
    #expect(gate.pendingStore === pending)
    #expect(gate.pendingStore?.variant == .cancelled)
  }

  @Test("M7: confirm title counts down")
  func confirmTitle() {
    let model = PreviewData.model(.protected)
    let gate = PreviewData.gateStore(model, slot: .social, to: nil, openCap: 20)
    guard let readyAt = gate.readyAt else {
      Issue.record("expected a Nudge pause")
      return
    }
    #expect(gate.confirmTitle(at: readyAt - 3).contains("3"))
    #expect(gate.confirmTitle(at: readyAt) == String(localized: "Confirm"))
  }

  @Test("P2: resend waits 60 s")
  func resend() async {
    let model = PreviewData.model(.soloSocial)
    let store = SignInStore(app: model)
    store.email = "a@example.com"
    await store.sendLink()
    #expect(store.resendWait(at: model.now) == 60)
    #expect(store.resendWait(at: model.now + 61) == 0)
    #expect(store.resendTitle(at: model.now + 61) == String(localized: "Send again"))
  }

  @Test("P1: share text comes from the store and names no module")
  func hubShareText() {
    let store = PartnerHubStore(app: PreviewData.model(.invitePending))
    let text = store.pendingInviteShareText
    #expect(text != nil)
    #expect(text?.contains("Gambling") == false)
  }

  @Test("M2: web-blocking row only for Porn, Gambling and Custom")
  func webRow() {
    let model = PreviewData.model(.protected)
    #expect(!ModuleDetailStore(app: model, slot: .social).showsWebBlocking)
    #expect(ModuleDetailStore(app: model, slot: .porn).showsWebBlocking)
  }
}
