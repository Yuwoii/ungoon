import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Review round (build 6): P2 with the system Apple button — a closed sheet is silent, every sign-in claims this
/// install for the account (`rpc/claim_device`), Apple's given name prefills the name step, and the email path is
/// offered only when the backend has it.
@MainActor
@Suite("P2 sign-in (build 6 review)")
struct SignInFlowTests {
  @Test("Closing the Apple sheet: back to P2-Choose, no error banner, nothing claimed")
  func cancelIsSilent() async throws {
    let model = PreviewData.model(.soloSocial)
    let fake = try #require(model.env.fakePartner)
    fake.nextError = .cancelled
    let store = SignInStore(app: model)
    await store.continueWithApple()
    #expect(store.phase == .choose)
    #expect(store.variantID == "P2-Choose")
    #expect(model.account == nil)
    #expect(fake.claimedDevices.isEmpty)
  }

  @Test("Any other failure still shows P2-Error")
  func otherFailureShowsError() async throws {
    let model = PreviewData.model(.soloSocial)
    try #require(model.env.fakePartner).nextError = .offline
    let store = SignInStore(app: model)
    await store.continueWithApple()
    #expect(store.phase == .error)
  }

  @Test("Every successful sign-in claims this install (any partner state or permission)")
  func signInClaimsDevice() async throws {
    let model = PreviewData.model(.soloSocial)
    let fake = try #require(model.env.fakePartner)
    let store = SignInStore(app: model)
    await store.continueWithApple()
    #expect(fake.claimedDevices == [model.pushTokens.deviceID])
    #expect(fake.pushTokenCalls == ["claim"])
  }

  @Test("First sign-in: Apple's given name prefills P2-DisplayName")
  func givenNamePrefills() async throws {
    let model = PreviewData.model(.soloSocial)
    try #require(model.env.fakePartner).signInNameSuggestion = "Sam"
    let store = SignInStore(app: model)
    await store.continueWithApple()
    #expect(store.phase == .displayName)
    #expect(store.displayName == "Sam")
    #expect(store.isNameValid)
  }

  @Test("The email path is shown only when the backend supports it (fake yes, live no)")
  func emailPathFollowsTheService() {
    let model = PreviewData.model(.soloSocial)
    #expect(SignInStore(app: model).supportsEmailSignIn)
    let live = LivePartnerService(transport: FakePartnerTransport(), apple: FakeAppleSignIn())
    #expect(!live.supportsEmailSignIn)
  }

  @Test("T2-DeleteConfirm: deleted right away; partner and supported people are told")
  func deleteCopy() async throws {
    let model = PreviewData.model(.soloSocial)
    let solo = AccountStore(app: model).deleteMessage
    #expect(solo.contains("right away"))
    #expect(!solo.contains("24"))
    #expect(!solo.contains("People you support"))
    model.addFriend(
      FriendSummary(id: UUID(), displayName: "Robin", isMutual: false, modulesOn: 1, openAlerts: 0))
    #expect(
      AccountStore(app: model).deleteMessage.contains("People you support are told you left."))
  }

  @Test("A failed delete says nothing was deleted yet and to try again")
  func deleteFailure() async throws {
    let model = PreviewData.model(.soloSocial)
    let fake = try #require(model.env.fakePartner)
    let signIn = SignInStore(app: model)
    await signIn.continueWithApple()
    fake.nextError = .server
    let store = AccountStore(app: model)
    await store.delete()
    #expect(store.phase == .error(AccountStore.deleteFailedMessage))
    #expect(AccountStore.deleteFailedMessage.contains("Nothing was deleted yet"))
  }
}
