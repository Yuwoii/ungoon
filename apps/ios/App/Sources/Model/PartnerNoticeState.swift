import Foundation
import Observation

/// PA-5 · M1-UnpairedCard: what the app knows about the user's partner notices. Memory only: the server is the
/// source, so nothing about a former partner is stored on the device.
@Observable
final class PartnerNoticeState {
  /// My undismissed notices as the server last listed them, newest first.
  private(set) var listed: [PartnerNotice] = []
  /// Notices dismissed in this session, in flight or confirmed. A list that was fetched before the dismissal
  /// must not bring the card back.
  private var dismissedIDs: Set<UUID> = []
  /// Why the last "Got it" did not reach the server (the card is back until it does).
  private(set) var dismissError: PartnerError?

  /// The card Home shows: one at a time, the newest first (FL-09 step 11a).
  var current: PartnerNotice? { listed.first { !dismissedIDs.contains($0.id) } }

  func replace(with list: [PartnerNotice]) {
    listed = PartnerNotice.newestFirst(list)
    // Only ids the server still lists need remembering.
    dismissedIDs.formIntersection(list.map(\.id))
  }

  /// False when this notice is already being dismissed (a second tap).
  func beginDismissal(_ id: UUID) -> Bool {
    guard dismissedIDs.insert(id).inserted else { return false }
    dismissError = nil
    return true
  }

  func finishDismissal(_ id: UUID) { listed.removeAll { $0.id == id } }

  func failDismissal(_ id: UUID, _ error: PartnerError) {
    dismissedIDs.remove(id)
    dismissError = error
  }

  func forget() {
    listed = []
    dismissedIDs = []
    dismissError = nil
  }

  #if DEBUG
    /// Previews and tests: what a load would have found.
    func seed(_ list: [PartnerNotice]) { listed = PartnerNotice.newestFirst(list) }
  #endif
}

extension AppModel {
  var partnerNotices: [PartnerNotice] { notices.listed }
  var unpairedNotice: PartnerNotice? { notices.current }
  var noticeDismissError: PartnerError? { notices.dismissError }

  /// Runs whenever Home loads and on every foreground. Signed out there is nothing to ask for. A failed fetch
  /// keeps what is already showing: the card must not disappear just because the phone is offline.
  func loadPartnerNotices() async {
    guard isSignedIn else {
      notices.forget()
      return
    }
    guard let list = try? await env.partner.listPartnerNotices() else { return }
    // Signed out while the request was under way: the answer belongs to nobody.
    guard isSignedIn else { return }
    notices.replace(with: list)
  }

  /// "Got it": the card goes at once and the dismissal is sent. If it does not reach the server the card comes
  /// back with the reason and stays until a later "Got it" does (FL-09 step 11a "Offline"). `notFound` means the
  /// server no longer has the notice (deleted after 30 days), which is the same as dismissed.
  func dismissPartnerNotice(_ id: UUID) async {
    guard notices.beginDismissal(id) else { return }
    do {
      try await env.partner.dismissPartnerNotice(id)
    } catch {
      guard error == .notFound else {
        notices.failDismissal(id, error)
        return
      }
    }
    notices.finishDismissal(id)
  }
}
