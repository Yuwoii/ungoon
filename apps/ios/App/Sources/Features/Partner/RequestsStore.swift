import Foundation
import Observation
import UngoonCore

/// P9 · Requests (UR-7, PA-7, build 8): everything waiting in one list. "To answer": the incoming unlock and
/// weakening requests of the people I support (tap → P6) and incoming partner-back requests (Accept / Decline).
/// "Mine": my own open unlock requests (→ S9), "Ask partner" weakening requests (→ M2 / M7-Sent) and my outgoing
/// partner-back request (Cancel). Only what the request already carries is shown: display name, module kind,
/// minutes, the kind of change and times; never an app, site, Custom label or typed reason (PR-1, PR-2).
@Observable
final class RequestsStore {
  enum Variant: String {
    case list = "P9-List"
    case partnerBack = "P9-PartnerBack"
    case empty = "P9-Empty"
    case offline = "P9-Offline"
  }

  let app: AppModel
  var isLoading = false
  /// P6 for the tapped "To answer" row.
  var openRequest: PartnerRequest?
  /// A partner-back Accept / Decline / Cancel is under way for this id.
  private(set) var workingID: UUID?
  /// Why the last Accept / Decline / Cancel failed (P4-AlreadyPaired / P4-PartnerCap wording, offline, …).
  private(set) var errorText: String?

  init(app: AppModel) { self.app = app }

  // MARK: Lists

  var toAnswer: [PartnerRequest] { app.incomingRequests }
  var incomingPartnerBack: [PartnerBackRequest] {
    app.partnerBackRequests.filter { $0.direction == .incoming }
  }
  var myUnlockRequests: [OutgoingUnlockRequest] { app.myOpenUnlockRequests }
  var myWeakeningRequests: [OpenWeakeningRequest] { app.myOpenWeakeningRequests }
  var myPartnerBack: PartnerBackRequest? { app.outgoingPartnerBack }

  var hasToAnswer: Bool { !toAnswer.isEmpty || !incomingPartnerBack.isEmpty }
  var hasMine: Bool {
    !myUnlockRequests.isEmpty || !myWeakeningRequests.isEmpty || myPartnerBack != nil
  }

  var variant: Variant {
    if app.requestsSyncError == .offline { return .offline }
    if !hasToAnswer && !hasMine { return .empty }
    return incomingPartnerBack.isEmpty ? .list : .partnerBack
  }

  var offlineText: String { String(localized: "You're offline. This list may be out of date.") }

  /// P9-Empty.
  var emptyText: String {
    if let partner = app.partnerName ?? app.friends.first?.displayName {
      return String(localized: "Nothing waiting. Requests from \(partner) and your own show up here.")
    }
    return String(localized: "Nothing waiting. Requests show up here.")
  }

  // MARK: Rows

  /// "Alex · Gaming · 15 min" / "Kim · Gambling".
  func title(_ request: PartnerRequest) -> String {
    let module = ModuleText.partnerFacingName(request.slot)
    switch request.kind {
    case .unlock(let minutes, _):
      return String(localized: "\(request.requesterName) · \(module) · \(minutes) min")
    case .weakening:
      return "\(request.requesterName) · \(module)"
    }
  }

  /// "expires 14:32" / "change request · expires 14:32".
  func detail(_ request: PartnerRequest) -> String {
    let time = Fmt.time(request.expiresAt, app.calendar)
    switch request.kind {
    case .unlock: return String(localized: "expires \(time)")
    case .weakening: return String(localized: "change request · expires \(time)")
    }
  }

  /// VoiceOver reads the row in full: "Alex asks to unlock Gaming for 15 minutes, expires 14:32".
  func accessibilityText(_ request: PartnerRequest) -> String {
    let module = ModuleText.partnerFacingName(request.slot)
    let time = Fmt.time(request.expiresAt, app.calendar)
    switch request.kind {
    case .unlock(let minutes, _):
      return String(
        localized: "\(request.requesterName) asks to unlock \(module) for \(minutes) minutes, expires \(time)")
    case .weakening:
      return String(
        localized: "\(request.requesterName) asks to make \(module) less strict, expires \(time)")
    }
  }

  /// P9-PartnerBack.
  func partnerBackTitle(_ request: PartnerBackRequest) -> String {
    String(localized: "\(request.displayName) asks you to be their partner too.")
  }

  var partnerBackDetail: String {
    String(
      localized: "You'd get their unlock requests and alerts. Nothing changes for your own modules.")
  }

  /// "Social · 15 min · waiting" / "Social · 15 min · approved".
  func title(_ request: OutgoingUnlockRequest) -> String {
    let module = moduleName(request.slot)
    let state =
      if case .approved = request.phase(at: app.now) {
        String(localized: "approved")
      } else {
        String(localized: "waiting")
      }
    return String(localized: "\(module) · \(request.requestedMinutes) min · \(state)")
  }

  /// "for Sam · expires 14:40" (waiting) / "for Sam · use by 14:40" (approved, not used yet).
  func detail(_ request: OutgoingUnlockRequest) -> String {
    let partner = app.partnerName ?? String(localized: "your partner")
    switch request.phase(at: app.now) {
    case .approved(_, let applyBy):
      return String(localized: "for \(partner) · use by \(Fmt.time(applyBy, app.calendar))")
    default:
      return String(localized: "for \(partner) · expires \(Fmt.time(request.expiresAt, app.calendar))")
    }
  }

  /// "Porn · change request · waiting".
  func title(_ request: OpenWeakeningRequest) -> String {
    String(localized: "\(moduleName(request.slot)) · change request · waiting")
  }

  func detail(_ request: OpenWeakeningRequest) -> String {
    let partner = app.partnerName ?? String(localized: "your partner")
    return String(localized: "for \(partner) · sent \(Fmt.time(request.sentAt, app.calendar))")
  }

  /// "Waiting for Alex" (my partner-back request; Cancel next to it).
  func title(_ request: PartnerBackRequest) -> String {
    String(localized: "You asked \(request.displayName) to be your partner too.")
  }

  func detail(_ request: PartnerBackRequest) -> String {
    String(
      localized:
        "Waiting for \(request.displayName). Ends \(Fmt.dayTime(request.expiresAt, app.calendar)).")
  }

  private func moduleName(_ slot: ModuleSlot) -> String {
    app.modules[slot].map(ModuleText.name) ?? ModuleText.partnerFacingName(slot)
  }

  // MARK: Intents

  func refresh() async {
    isLoading = true
    await app.refreshRequests()
    isLoading = false
  }

  /// "To answer" row → P6.
  func open(_ request: PartnerRequest) { openRequest = request }

  /// P6 closed: the answered request leaves the list.
  func requestSheetDismissed() { Task { await refresh() } }

  /// "Mine" weakening row → M2 of that module (M7-Sent).
  func openWeakening(_ request: OpenWeakeningRequest) {
    app.showHome()
    app.homePath = [.module(request.slot)]
  }

  /// P9-PartnerBack Accept / Decline.
  func answer(_ request: PartnerBackRequest, accept: Bool) async {
    guard workingID == nil else { return }
    workingID = request.id
    defer { workingID = nil }
    do {
      try await app.answerPartnerBack(request.id, accept: accept)
      errorText = nil
    } catch {
      errorText = PartnerErrorText.message(error, calendar: app.calendar)
    }
  }

  /// "Mine" partner-back "Cancel request".
  func cancelPartnerBack() async {
    guard workingID == nil, let request = myPartnerBack else { return }
    workingID = request.id
    defer { workingID = nil }
    do {
      try await app.cancelPartnerBack()
      errorText = nil
    } catch {
      errorText = PartnerErrorText.message(error, calendar: app.calendar)
    }
  }

  func isWorking(_ id: UUID) -> Bool { workingID == id }
}
