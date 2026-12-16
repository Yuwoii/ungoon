import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Round 1 Step 2, slice 2B-supporter: the supporter-only path (FL-09b, ON-8): M1-Start "Supporting a friend? Enter
/// a code" → P4-Entry (Paste) → P2 → P4-Confirm → O7-Partner → M1-Supporter. Fake partner service (Step 2D later).
@MainActor
@Suite("Supporter path (FL-09b, ON-8)")
struct SupporterPathTests {

  // MARK: Fixtures

  /// Screen Time never asked, notifications undetermined (so O7-Partner is due), on Home after the intro.
  private static func harness(
    status: ScreenTimeAuthorization = .notDetermined, onboarded: Bool = true
  ) -> Harness {
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = onboarded
    snapshot.firstRunIntent = onboarded ? .cutBack : nil
    return Harness(
      screenTime: FakeScreenTimeAdapter(status: status, authorizationResponse: .approved),
      notifications: FakeNotificationPermissionClient(current: .notDetermined),
      snapshot: snapshot)
  }

  /// The share message InviteText builds for Alex's invite `K7P2XQ9M`.
  nonisolated static let sharedMessage =
    "Be my Loggout partner? Code K7P2-XQ9M or tap the link (valid 24 h). https://loggout.com/i/K7P2XQ9M — Alex"

  /// Walks the whole signed-out path with the Paste button; returns the Home store after the sheet closed.
  private func walkPath(_ harness: Harness) async -> HomeStore {
    let model = harness.model
    await model.refresh()
    await model.refreshNotifications()
    let home = HomeStore(app: model)
    #expect(home.variant == .start)
    home.enterCode()
    guard let flow = home.supporterFlow else {
      Issue.record("no supporter sheet")
      return home
    }
    #expect(flow.variantID == "P4-Entry")
    #expect(flow.invite.offersNoCode)
    flow.invite.paste([Self.sharedMessage])
    #expect(flow.invite.code == "K7P2-XQ9M")
    #expect(flow.invite.canContinue)

    await flow.invite.continueTapped()
    #expect(flow.step == .signIn)
    guard let signIn = flow.signIn else {
      Issue.record("no P2 store")
      return home
    }
    await signIn.continueWithApple()
    signIn.displayName = "Ben"
    await signIn.saveName()
    #expect(signIn.phase == .done)

    await flow.signInFinished()
    #expect(flow.step == .code)
    #expect(flow.invite.phase == .confirm(inviter: "Alex"))
    #expect(flow.variantID == "P4-Confirm")

    await flow.invite.accept()
    #expect(flow.invite.phase == .done)
    #expect(flow.outcome == .paired(friend: "Alex"))
    // O7-Partner waits for the sheet to close.
    #expect(model.prePrompt == nil)
    #expect(model.queuedPrePrompt == .supporter)

    home.supporterFlow = nil
    home.supporterFlowDismissed()
    return home
  }

  // MARK: The path

  @Test("Signed out: P4-Entry → P2 → P4-Confirm → O7-Partner → M1-Supporter, intent .support")
  func wholePath() async {
    let harness = Self.harness()
    let home = await walkPath(harness)
    let model = harness.model
    #expect(model.prePrompt == .supporter)
    #expect(PrePromptStore(trigger: .supporter, app: model).title.contains("Alex"))
    #expect(PrePromptStore(trigger: .supporter, app: model).actions.count == 1)
    #expect(home.variant == .supporter)
    #expect(model.selectedTab == .home)
    #expect(model.onboardingComplete)
    #expect(model.firstRunIntent == .support)
    #expect(model.snapshot.firstRunIntent == .support)
    #expect(!home.showsModules)
  }

  @Test("The path sets onboardingComplete even when it was not set yet")
  func setsOnboardingComplete() async {
    let harness = Self.harness(onboarded: false)
    _ = await walkPath(harness)
    #expect(harness.model.onboardingComplete)
    #expect(harness.model.firstRunIntent == .support)
  }

  @Test("Supporter: never asks for Screen Time, sends no heartbeat, schedules no check-in")
  func noScreenTimeNoHeartbeat() async {
    let harness = Self.harness()
    _ = await walkPath(harness)
    await harness.model.refresh()
    await harness.model.backgroundCheckIn()
    #expect(await harness.screenTime.requestAuthorizationCallCount == 0)
    #expect(harness.partner.sentHeartbeats.isEmpty)
    #expect(harness.partner.sentTamperEvents.isEmpty)
    #expect(harness.backgroundRefresh.submitCount == 0)
    #expect(harness.reminders.replaced.isEmpty)
    #expect(harness.model.isSupportingSomeone)
    #expect(!harness.model.hasPartner)
  }

  @Test("No T6 for a supporter, even when Screen Time reads denied")
  func noTakeover() async {
    for status in [ScreenTimeAuthorization.notDetermined, .denied] {
      let harness = Self.harness(status: status)
      let home = await walkPath(harness)
      await harness.model.refresh()
      #expect(harness.model.isTakeoverPresented == false)
      #expect(!harness.model.everApprovedScreenTime)
      #expect(home.variant == .supporter)
      #expect(await harness.screenTime.requestAuthorizationCallCount == 0)
    }
  }

  @Test("Heartbeats follow 'I have a partner', not 'I support someone'")
  func heartbeatOnlyWithOwnPartner() async {
    let supporter = Harness()
    supporter.partner.account = PreviewData.alex
    supporter.partner.friendList = [PreviewData.friendJo]
    await supporter.model.refresh()
    #expect(supporter.model.isSupportingSomeone)
    #expect(supporter.partner.sentHeartbeats.isEmpty)

    let both = Harness()
    both.partner.account = PreviewData.alex
    both.partner.friendList = [PreviewData.friendJo]
    both.partner.partnerState = .paired(PreviewData.sam)
    await both.model.refresh()
    #expect(both.partner.sentHeartbeats.count == 1)
  }

  @Test("Get help is on the supporter Home: same entry, drawn as a link, never hidden")
  func getHelpOnSupporterHome() async {
    let home = await walkPath(Self.harness())
    #expect(home.variant == .supporter)
    #expect(home.getHelpStyle == .link)
    home.openHelp()
    #expect(home.app.helpPresentation?.origin == .home)
  }

  @Test("Already signed in: Continue goes straight to P4-Confirm (no P2)")
  func signedInSkipsP2() async {
    let harness = Self.harness()
    harness.partner.account = PreviewData.alex
    await harness.model.refresh()
    let flow = SupporterOnboardingStore(app: harness.model)
    flow.invite.normaliseInput("k7p2xq9m")
    await flow.invite.continueTapped()
    #expect(flow.step == .code)
    #expect(flow.signIn == nil)
    #expect(flow.invite.phase == .confirm(inviter: "Alex"))
  }

  @Test("A bad code after sign-in shows P4's one generic error and finishes nothing")
  func badCodeAfterSignIn() async {
    let harness = Self.harness()
    await harness.model.refresh()
    let flow = SupporterOnboardingStore(app: harness.model)
    flow.invite.paste(["ZZZZ-ZZZZ"])
    await flow.invite.continueTapped()
    await flow.signIn?.continueWithApple()
    await flow.signInFinished()
    #expect(flow.invite.phase == .failed(.invalidCode))
    #expect(flow.variantID == "P4-Error")
    #expect(flow.outcome == nil)
    #expect(harness.model.firstRunIntent == .cutBack)
    // A new paste clears the error.
    flow.invite.paste(["K7P2XQ9M"])
    #expect(flow.invite.phase == .entry)
  }

  @Test("'I don't have a code yet' explains and returns; nothing is recorded")
  func noCodeYet() async {
    let harness = Self.harness()
    let home = HomeStore(app: harness.model)
    home.enterCode()
    guard let flow = home.supporterFlow else {
      Issue.record("no supporter sheet")
      return
    }
    flow.invite.noCodeTapped()
    #expect(flow.step == .noCode)
    #expect(flow.variantID == "FL-09b-NoCode")
    #expect(flow.outcome == .noCode)
    #expect(flow.noCodeHint.contains("Partner"))
    flow.backToEntry()
    #expect(flow.step == .code)
    home.supporterFlow = nil
    home.supporterFlowDismissed()
    #expect(home.variant == .start)
    #expect(harness.model.firstRunIntent == .cutBack)
    #expect(harness.model.prePrompt == nil)
    #expect(await harness.screenTime.requestAuthorizationCallCount == 0)
  }

  @Test("P1's own code entry keeps its old shape: no 'no code yet' link, O7 trigger .partner")
  func p1EntryUnchanged() {
    let store = AcceptInviteStore(app: PreviewData.model(.soloSocial))
    #expect(!store.offersNoCode)
    #expect(store.prePrompt == .partner)
  }

  // MARK: Code normalisation (paste and typing)

  @Test(
    "Pasted or typed codes are trimmed, upper-cased and reduced to the 8-character code",
    arguments: [
      ("k7p2xq9m", "K7P2XQ9M"),
      ("  K7P2-XQ9M\n", "K7P2XQ9M"),
      ("k7p2 xq9m", "K7P2XQ9M"),
      (SupporterPathTests.sharedMessage, "K7P2XQ9M"),
      ("https://loggout.com/i/Q4ZK8M2T", "Q4ZK8M2T"),
      ("K7P2-XQ", "K7P2XQ"),
      ("K7P2XQ9MAB", "K7P2XQ9M"),
    ])
  func extractCode(input: String, expected: String) {
    #expect(InviteCode.extract(input) == expected)
  }

  @Test("Paste fills the field in display form; empty items are skipped; 8 characters to continue")
  func pasteIntoField() {
    let store = AcceptInviteStore(app: PreviewData.model(.start))
    store.paste(["   ", " q4zk8m2t "])
    #expect(store.code == "Q4ZK-8M2T")
    #expect(store.canContinue)
    store.paste([])
    #expect(store.code == "Q4ZK-8M2T")
    store.paste(["k7p2"])
    #expect(store.code == "K7P2")
    #expect(!store.canContinue)
  }

  @Test("Typing (and the keyboard's own paste) normalises the same way")
  func typedNormalisation() {
    let store = AcceptInviteStore(app: PreviewData.model(.start))
    store.normaliseInput("  k7p2xq9m ")
    #expect(store.code == "K7P2-XQ9M")
    store.normaliseInput(Self.sharedMessage)
    #expect(store.code == "K7P2-XQ9M")
    #expect(store.canContinue)
  }

  // MARK: P1 supporter variant

  @Test("P1-NoPartner supporter variant: supporting line, invite for yourself, code in friends")
  func p1SupporterVariant() {
    let supporter = PartnerHubStore(app: PreviewData.model(.supporter))
    #expect(supporter.variant == .noPartner)
    #expect(supporter.isSupporterVariant)
    #expect(supporter.supportingLine.contains("Jo"))
    #expect(supporter.supportingLine.contains("Kim"))
    #expect(supporter.showsCodeInFriendsSection)

    let solo = PartnerHubStore(app: PreviewData.model(.soloSocial))
    #expect(!solo.isSupporterVariant)
    #expect(!solo.showsCodeInFriendsSection)

    let paired = PartnerHubStore(app: PreviewData.model(.partnerFor))
    #expect(!paired.isSupporterVariant)
    #expect(paired.showsCodeInFriendsSection)
  }
}
