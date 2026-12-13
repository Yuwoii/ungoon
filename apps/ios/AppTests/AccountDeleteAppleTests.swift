import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Guideline 5.1.1(v): T2 "Delete account" also removes the Sign in with Apple authorization. Closing the Apple
/// sheet backs out (nothing deleted); a revoke that did not work never stops the deletion, and T2-Deleted then says
/// how to remove the Apple sign-in by hand.
@MainActor
@Suite("T2 Delete account and Sign in with Apple (5.1.1(v))")
struct AccountDeleteAppleTests {
  @Test("Apple sheet closed: back to T2-DeleteConfirm, no error, the account is still there")
  func sheetCancelled() async throws {
    let harness = await Harness.protected()
    let store = AccountStore(app: harness.model)
    store.askDelete()
    harness.partner.nextError = .cancelled
    await store.delete()
    #expect(store.phase == .deleteConfirm)
    #expect(store.variantID == "T2-DeleteConfirm")
    #expect(!store.appleRevokeHint)
    #expect(harness.model.isSignedIn)
    #expect(harness.partner.account != nil)
  }

  @Test(
    "Apple sheet closed, then \"Delete without Apple confirmation\": deleted without the sheet, manual hint shown (PR-4)"
  )
  func sheetCancelledThenFallback() async throws {
    let harness = await Harness.protected()
    let store = AccountStore(app: harness.model)
    store.askDelete()
    #expect(!store.appleSheetClosed)
    harness.partner.nextError = .cancelled
    await store.delete()
    #expect(store.phase == .deleteConfirm)
    #expect(store.appleSheetClosed)
    #expect(harness.partner.account != nil)

    await store.deleteWithoutApple()
    #expect(harness.partner.deleteRevokeAppleFlags == [false])
    #expect(harness.partner.account == nil)
    #expect(!harness.model.isSignedIn)
    #expect(store.variantID == "T2-Deleted")
    #expect(store.appleRevokeHint)
    #expect(!store.appleSheetClosed)
  }

  @Test("The fallback is offered only after a closed sheet, and Cancel forgets it")
  func fallbackResetsOnCancel() async throws {
    let harness = await Harness.protected()
    let store = AccountStore(app: harness.model)
    store.askDelete()
    harness.partner.nextError = .cancelled
    await store.delete()
    #expect(store.appleSheetClosed)
    store.cancelDelete()
    #expect(!store.appleSheetClosed)
    store.askDelete()
    #expect(!store.appleSheetClosed)
    #expect(!AccountStore.appleSheetClosedMessage.isEmpty)
  }

  @Test("Revoke not confirmed: the account is deleted anyway and T2-Deleted shows the manual hint")
  func notConfirmedShowsHint() async throws {
    let harness = await Harness.protected()
    harness.partner.appleRevocation = .notConfirmed
    let store = AccountStore(app: harness.model)
    store.askDelete()
    await store.delete()
    #expect(store.variantID == "T2-Deleted")
    #expect(store.appleRevokeHint)
    #expect(!harness.model.isSignedIn)
    #expect(AccountStore.appleRevokeHintMessage.contains("Sign in with Apple"))
    #expect(AccountStore.appleRevokeHintMessage.contains(AppBrand.name))
    store.acknowledge()
    #expect(!store.appleRevokeHint)
  }

  @Test("Revoked or not needed: T2-Deleted without the hint")
  func revokedHasNoHint() async throws {
    for revocation in [AppleRevocation.revoked, .notNeeded] {
      let harness = await Harness.protected()
      harness.partner.appleRevocation = revocation
      let store = AccountStore(app: harness.model)
      store.askDelete()
      await store.delete()
      #expect(store.variantID == "T2-Deleted")
      #expect(!store.appleRevokeHint)
    }
  }

  @Test("T2-DeleteConfirm says the Apple sheet comes, only for an Apple account")
  func confirmMentionsAppleSheet() async throws {
    let sentence =
      "You'll confirm with Sign in with Apple one more time, so we can also remove your Apple sign-in."
    let apple = await Harness.protected()
    #expect(apple.model.account?.method == .apple)
    #expect(AccountStore(app: apple.model).deleteMessage.contains(sentence))

    let email = Harness()
    email.partner.account = Account(displayName: "Alex", method: .email)
    await email.model.refresh()
    #expect(email.model.account?.method == .email)
    #expect(!AccountStore(app: email.model).deleteMessage.contains(sentence))
  }

  @Test("Live service + store: a closed sheet, then the fallback deletes without the sheet")
  func liveSheetCancelledThenFallback() async throws {
    let transport = FakePartnerTransport()
    let apple = FakeAppleSignIn()
    apple.result = .failure(.cancelled)
    let live = LivePartnerService(transport: transport, apple: apple)
    await #expect(throws: PartnerError.cancelled) { try await live.deleteAccount() }
    transport.answer("GET:partnerships", "[]")
    transport.answer("rpc:delete_my_account", 204, "")
    let revocation = try await live.deleteAccount(revokeApple: false)
    #expect(revocation == .notConfirmed)
    #expect(apple.requests == 1)
    #expect(transport.calls("invoke:revoke-apple").isEmpty)
    #expect(transport.currentSession == nil)
  }

  @Test("Live service + store: a closed sheet deletes nothing and sends nothing")
  func liveSheetCancelled() async throws {
    let transport = FakePartnerTransport()
    let apple = FakeAppleSignIn()
    apple.result = .failure(.cancelled)
    let live = LivePartnerService(transport: transport, apple: apple)
    await #expect(throws: PartnerError.cancelled) { try await live.deleteAccount() }
    #expect(transport.calls.isEmpty)
    #expect(transport.currentSession != nil)
  }
}
