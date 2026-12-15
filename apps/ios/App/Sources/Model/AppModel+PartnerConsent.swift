import Foundation
import UngoonCore

/// P10 shown over the whole app (root sheet).
enum PartnerConsentPrompt: Hashable, Identifiable {
  /// P10-Ask once for people who were paired before the consent step existed (PA-8 rule 2).
  case existingPair
  /// P10-NewKind (rule 4): the kinds my yes does not cover yet.
  case newKinds([ModuleKind])

  var id: String {
    switch self {
    case .existingPair: "existing"
    case .newKinds(let kinds): "new-" + kinds.map(\.rawValue).joined(separator: "-")
    }
  }
}

/// The one running write of `partner_view` and what it writes.
struct PartnerViewWrite {
  let view: PartnerView
  let task: Task<PartnerError?, Never>
}

/// PA-8 (legal point L2): the app side of the consent. The rules are in UngoonCore (`PartnerKindConsent`); here they
/// meet the server, which alone decides what my partner reads (`profiles.partner_view`).
///
/// Two promises, both fail closed:
/// 1. `per_module` is written only for an explicit yes that covers every kind, also those the server already has.
/// 2. A kind that yes does not cover leaves this phone only after the server confirmed `overall` in this process.
///
/// Known limit (two phones, one account): between two refreshes a phone does not notice that the other one opened the
/// view. Every refresh reads it back (`checkPartnerSharing`) and closes it again.
extension AppModel {
  /// Every module I have, on or off: that is what is uploaded.
  var moduleKinds: Set<ModuleKind> { Set(moduleList.map(\.kind)) }

  /// What my partner gets right now, for my own screens (rule 11). "Not sure" is no.
  var showsKindsToPartner: Bool {
    partnerConsent.covers(moduleKinds) && partnerConsent.storedView == .perModule
  }

  /// I said no (or switched it off) and the server does not have it yet (T7 "Not saved yet").
  var isKindRefusalUnsaved: Bool {
    partnerConsent.answer == .no && partnerConsent.storedView != .overall
  }

  // MARK: Server

  private var needsPartnerViewWrite: Bool {
    switch partnerConsent.view(for: moduleKinds) {
    // Not repeated at every launch: a withdrawal on my other phone must not be undone by this one.
    case .perModule: partnerConsent.storedView != .perModule
    case .overall: partnerConsent.storedView != .overall || !isOverallViewConfirmed
    }
  }

  /// Makes the server hold what the consent says now. One write at a time; an answer that changes meanwhile is
  /// written after it, also when the older write failed (a withdrawal never waits for a lost yes). Returns once
  /// nothing is left to write.
  func storePartnerView() async throws(PartnerError) {
    while needsPartnerViewWrite {
      guard !isStoredStateUnreadable else { throw .server }
      guard account != nil else { throw .notSignedIn }
      let write = partnerViewWrite ?? startPartnerViewWrite()
      if let error = await write.task.value, write.view == partnerConsent.view(for: moduleKinds) {
        throw error
      }
    }
  }

  private func startPartnerViewWrite() -> PartnerViewWrite {
    partnerViewWriteCount += 1
    let view = partnerConsent.view(for: moduleKinds)
    let generation = partnerConsentGeneration
    isOverallViewConfirmed = false
    // Re-confirming the stored view leaves it known; a change makes it unknown until the server has answered.
    if partnerConsent.storedView != view { updatePartnerConsent { $0.willStoreView() } }
    let task = Task<PartnerError?, Never> {
      var failure: PartnerError?
      var isStored = false
      do throws(PartnerError) {
        if view == .perModule {
          isStored = try await openView(generation: generation)
        } else {
          try await env.partner.setPartnerView(view)
          isStored = true
        }
      } catch {
        failure = error
      }
      if isStored, generation == partnerConsentGeneration {
        isOverallViewConfirmed = view == .overall
        updatePartnerConsent { $0.didStore(view) }
      }
      partnerViewWrite = nil
      return failure
    }
    let write = PartnerViewWrite(view: view, task: task)
    partnerViewWrite = write
    return write
  }

  /// Writes `per_module`, but first asks the server which kinds it would open. Requests and alerts of a kind that no
  /// sheet named (an older build, a reinstall, my other phone) are noted: the yes does not cover them, so nothing is
  /// written and P10 asks. False then, or when the answer changed meanwhile.
  private func openView(generation: Int) async throws(PartnerError) -> Bool {
    let server = try await env.partner.partnerSharing()
    guard generation == partnerConsentGeneration else { return false }
    updatePartnerConsent { $0.noteOnServer(server.earlierKinds) }
    guard partnerConsent.view(for: moduleKinds) == .perModule else { return false }
    // Module states of a deleted module, or from my other phone: the next publish replaces them, then it can open.
    guard server.publishedKinds.isSubset(of: partnerConsent.agreedKinds) else {
      forgetPublishedSharedState()
      throw .server
    }
    try await env.partner.setPartnerView(.perModule)
    return true
  }

  /// While paired, at every partner refresh: what the server holds and shows, read back.
  /// - Kinds of this pairing this phone does not know of are noted, so P10-Ask names them.
  /// - `overall` although this phone stored `per_module`: I withdrew it on another phone. That counts here too.
  /// - `per_module` although this phone needs `overall`: closed again.
  func checkPartnerSharing() async {
    guard isPartnerStateKnown, hasPartner, !isStoredStateUnreadable, partnerViewWrite == nil else {
      return
    }
    let (generation, writes) = (partnerConsentGeneration, partnerViewWriteCount)
    let server: PartnerSharing
    do throws(PartnerError) { server = try await env.partner.partnerSharing() } catch { return }
    guard generation == partnerConsentGeneration, writes == partnerViewWriteCount else { return }
    updatePartnerConsent { $0.noteOnServer(server.earlierKinds) }
    if server.view == .overall, partnerConsent.storedView == .perModule {
      isOverallViewConfirmed = true
      updatePartnerConsent {
        $0.refuse()
        $0.didStore(.overall)
      }
    } else if server.view == .perModule {
      isOverallViewConfirmed = false
    }
    if needsPartnerViewWrite { try? await storePartnerView() }
  }

  /// The state of the Safari list hints at the kind, so it is told only while the server has the view I want
  /// (otherwise the next heartbeat carries it; the server opens the alert from it). On a locked phone the answer is
  /// not readable: then what was last saved counts.
  func canTellSafariState() async -> Bool {
    if isStoredStateUnreadable {
      return env.storage.loadHeartbeatContext()?.isPartnerViewUnsaved != true
    }
    guard needsPartnerViewWrite else { return true }
    do throws(PartnerError) {
      try await storePartnerView()
      return true
    } catch {
      return false
    }
  }

  // MARK: Before anything that names a module kind is sent

  /// These kinds may go out now: I agreed to all of them, or the server confirmed that it hides them and the phone
  /// has noted that they were sent.
  func areKindsCleared(_ kinds: Set<ModuleKind>) -> Bool {
    guard !isStoredStateUnreadable else { return false }
    if partnerConsent.covers(kinds) { return true }
    return isOverallViewConfirmed && partnerConsent.storedView == .overall
      && kinds.isSubset(of: partnerConsent.agreedKinds.union(partnerConsent.unagreedSentKinds))
  }

  /// Notes the kinds, then has the server confirm `overall` unless I agreed to every one of them (rule 4: first
  /// `overall`, then the upload, then the question).
  func clearKindsForSending(_ kinds: Set<ModuleKind>) async throws(PartnerError) {
    guard !areKindsCleared(kinds) else { return }
    updatePartnerConsent { $0.willSend(kinds) }
    try await storePartnerView()
    guard areKindsCleared(kinds) else { throw .server }
  }

  func canSendKinds(_ kinds: Set<ModuleKind>) async -> Bool {
    do throws(PartnerError) {
      try await clearKindsForSending(kinds)
      return true
    } catch {
      return false
    }
  }

  // MARK: Pairing

  /// After every partner refresh: the answer belongs to this pairing, or to none (rule 5).
  func bindPartnerConsent() {
    guard isPartnerStateKnown, account != nil else { return }
    var updated = partnerConsent
    if let link = myPartner.partner { updated.bind(to: link.since) } else { updated.pairingIsGone() }
    guard updated != partnerConsent else { return }
    if partnerConsent.answer != nil, updated.answer == nil {
      forgetPartnerConsent()
      if let link = myPartner.partner {
        updatePartnerConsent { $0.bind(to: link.since) }
        // A new pairing this phone saw without the end of the old one: its partner needs the states again.
        forgetPublishedSharedState()
      }
    } else {
      updatePartnerConsent { $0 = updated }
    }
    if myPartner.partner == nil { partnerConsentPrompt = nil }
  }

  /// Unpaired or signed out: nothing of the answer stays, and the next partner is asked about from scratch.
  func forgetPartnerConsent() {
    partnerConsentGeneration += 1
    isOverallViewConfirmed = false
    partnerConsentPrompt = nil
    updatePartnerConsent { $0 = PartnerKindConsent() }
    dropHeldTamperEvents()
  }

  /// A sign-in may be another account. An answer bound to a pairing is checked against it at the next refresh; one
  /// that still waits for a pairing is dropped.
  func partnerConsentSignedIn() {
    isOverallViewConfirmed = false
    if partnerConsent.pairedSince == nil { forgetPartnerConsent() }
  }

  // MARK: Answers

  /// P10-Ask before an invite or a partner-back request: the choice is stored first. A failure throws and leaves
  /// everything as it was, so no invite is made on an answer the server does not have (rule 10).
  func answerBeforePairing(show listed: Set<ModuleKind>?) async throws(PartnerError) {
    let before = partnerConsent
    // No partner: nothing was sent that the next one could read, so every invite starts from the kinds on its sheet.
    let startsOver = isPartnerStateKnown && !hasPartner
    updatePartnerConsent {
      if startsOver { $0 = PartnerKindConsent() }
      if let listed { $0.agree(to: listed) } else { $0.refuse() }
    }
    do throws(PartnerError) {
      try await storePartnerView()
    } catch {
      updatePartnerConsent {
        $0 = before
        $0.willStoreView()  // the failed write may have arrived all the same
      }
      isOverallViewConfirmed = false
      throw error
    }
  }

  /// Everywhere else: the answer counts on this phone at once and is stored now, or at the next refresh. Until a
  /// yes is stored the partner sees the overall state; until a no is stored nothing with a kind is uploaded. A failed
  /// save is tried again a few times (`partnerViewRetryDelays`), then at every refresh.
  func answerWhilePaired(_ change: (inout PartnerKindConsent) -> Void) {
    updatePartnerConsent(change)
    partnerConsentSave = Task {
      var isSaved = await savePartnerConsent()
      for delay in partnerViewRetryDelays where !isSaved {
        try? await Task.sleep(for: delay)
        isSaved = await savePartnerConsent()
      }
      guard isSaved else { return }
      await sendHeldTamperEvents()
      if hasPartner { await publishSharedState() }
      // A kind the server had and no sheet named (`openView`).
      offerPartnerConsent()
    }
  }

  private func savePartnerConsent() async -> Bool {
    do throws(PartnerError) {
      try await storePartnerView()
      return true
    } catch {
      // Old module states may be in the way of a yes (`openView`): replaced now.
      if hasPartner, partnerConsent.answer == .yes { await publishSharedState() }
      return false
    }
  }

  // MARK: Questions over the whole app

  /// At the end of every refresh, and when a sheet or cover of ours has closed. Never over another screen of ours:
  /// UIKit drops a sheet presented over another one, and SwiftUI then takes the other one down with it.
  func offerPartnerConsent() {
    guard onboardingComplete, hasPartner, isPartnerStateKnown, !isStoredStateUnreadable,
      helpPresentation == nil, !isTakeoverPresented, waitingHelp == nil, !isTakeoverWaiting, waitingRequest == nil,
      prePrompt == nil, !isSheetHoldingPrePrompts, !isAddModuleFlowOpen, openSheets.isEmpty,
      pushedRequest == nil, partnerConsentPrompt == nil, !isPartnerConsentOnScreen
    else { return }
    let new = partnerConsent.newKinds(for: moduleKinds)
    if !new.isEmpty {
      partnerConsentPrompt = .newKinds(ModuleKind.allCases.filter(new.contains))
    } else if partnerConsent.asksExistingPair {
      partnerConsentPrompt = .existingPair
    }
  }

  /// P10-Ask really appeared while paired: it does not come back by itself (rule 2).
  func partnerConsentAsked() {
    guard hasPartner else { return }
    updatePartnerConsent { $0.markAskedWhilePaired() }
  }

  /// Start of a refresh: a question that never reached the screen (UIKit dropped it) is offered again at its end.
  func dropUnseenPartnerConsentPrompt() {
    if !isPartnerConsentOnScreen { partnerConsentPrompt = nil }
  }

  func partnerConsentPromptAppeared() { isPartnerConsentOnScreen = true }

  /// The root sheet has finished closing: what waited for it goes first, then the next question, if there is one.
  func partnerConsentPromptDismissed() {
    isPartnerConsentOnScreen = false
    presentWaitingCovers()
    offerPartnerConsent()
  }

  // MARK: Get help and T6 come first

  /// X1 · Get help never waits for an answer to P10: the question leaves the screen (it comes back when the cover has
  /// closed), and the cover is presented once it is gone.
  func presentHelp(_ context: HelpContext) {
    if closePartnerConsentPrompt() {
      waitingHelp = context
      presentWaitingCoversSoon()
    } else {
      helpPresentation = context
    }
  }

  /// T6 · protection off: the same.
  func presentTakeover() {
    if closePartnerConsentPrompt() {
      isTakeoverWaiting = true
      presentWaitingCoversSoon()
    } else {
      isTakeoverPresented = true
    }
  }

  /// P6 from a push tap: the same, so the tap is never lost under the question.
  func presentPushedRequest(_ request: PartnerRequest) {
    if closePartnerConsentPrompt() {
      waitingRequest = request
      presentWaitingCoversSoon()
    } else {
      pushedRequest = request
    }
  }

  /// True when the sheet is still on screen, so a cover has to wait for its `onDismiss`.
  private func closePartnerConsentPrompt() -> Bool {
    if partnerConsentPrompt == .existingPair { updatePartnerConsent { $0.askAgainWhilePaired() } }
    partnerConsentPrompt = nil
    return isPartnerConsentOnScreen
  }

  /// Safety net: Get help must come even if the sheet's `onDismiss` does not.
  private func presentWaitingCoversSoon() {
    Task {
      try? await Task.sleep(for: .seconds(2))
      guard waitingHelp != nil || isTakeoverWaiting || waitingRequest != nil else { return }
      partnerConsentPromptDismissed()
    }
  }

  private func presentWaitingCovers() {
    if isTakeoverWaiting {
      isTakeoverWaiting = false
      isTakeoverPresented = true
    }
    if let help = waitingHelp {
      waitingHelp = nil
      helpPresentation = help
    }
    if let request = waitingRequest {
      waitingRequest = nil
      pushedRequest = request
    }
  }

  // MARK: Other sheets (`holdsPartnerConsent`)

  func sheetOpened(_ id: UUID) { openSheets.insert(id) }

  /// The last one is gone: offer the question, after the closing animation and unless another sheet follows at once.
  func sheetClosed(_ id: UUID) {
    guard openSheets.remove(id) != nil, openSheets.isEmpty else { return }
    Task {
      try? await Task.sleep(for: .milliseconds(600))
      offerPartnerConsent()
    }
  }
}
