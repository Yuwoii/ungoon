import Foundation
import Observation
import UngoonCore

/// S9 · Unlock status (06 Wireframes S9, FL-05 steps 9–12; UR-2 … UR-5, ST-2): the lifecycle of the module's
/// latest own unlock request. Waiting → Approved (applying) → Active → Ended, or Denied, NoAnswer (30 min),
/// ApprovalStale (not applied within 10 min). The states come from UngoonCore (`OutgoingUnlockRequest.phase`); the
/// approval is applied only through `AppModel.applyUnlockApproval`, which goes through the `ScreenTimeAdapter`.
///
/// Reached from S8 after sending, from X1's card while a request is open, and from a push tap
/// (`init(app:requestID:)`, `HomeRoute.unlockStatus`).
@Observable
final class UnlockStatusStore {
  /// Where a button leads (pushed on S9's stack).
  enum Destination: Hashable {
    /// S9-ApprovalStale "Ask again" → S8.
    case askAgain
    /// S9-Denied "Read your why" → X4.
    case why
    /// S9-NoAnswer "Lower the level: 24 h wait" → M2 (its gate, FL-06).
    case module
  }

  let app: AppModel
  /// The module, once known (a push tap for a request this phone has not stored yet learns it in `load()`).
  private(set) var slot: ModuleSlot?
  /// The push tap's request id (nil when opened for a module).
  let requestID: UUID?
  var destination: Destination?
  /// A backend read or a call is under way.
  private(set) var isWorking = false
  /// "Couldn't check with the server. …" / "Couldn't open Gaming. Try again." (nil = none).
  private(set) var errorText: String?
  /// A push tap whose request is not known here and could not be found (or belongs to a module this phone does not
  /// have).
  private(set) var isUnknown = false
  /// Counts the time-driven changes `followClock` saw; observed by `phase`, so the view draws again.
  private var clockTicks = 0
  /// False only in previews: the state shown is the seeded one (no backend read, no clock).
  private let followsBackend: Bool

  init(app: AppModel, slot: ModuleSlot, followsBackend: Bool = true) {
    self.app = app
    self.slot = slot
    self.requestID = nil
    self.followsBackend = followsBackend
  }

  /// WP-C's entry point: a push tap (`unlock_approved` / `_denied` / `_expired`) names the request by id only.
  init(app: AppModel, requestID: UUID) {
    self.app = app
    self.requestID = requestID
    self.slot = app.unlockRequest(id: requestID)?.slot
    self.followsBackend = true
  }

  // MARK: Derived

  var request: OutgoingUnlockRequest? {
    if let requestID {
      return app.unlockRequest(id: requestID)
    }
    return slot.flatMap { app.unlockRequests[$0] }
  }

  /// The state now (trusted time). nil = no request (or an unknown push).
  var phase: UnlockRequestPhase? {
    _ = clockTicks
    return request?.phase(at: app.now)
  }

  /// The 06 Wireframes state ID ("S9-Unknown" for a request that could not be found).
  var variantID: String { phase?.stateID ?? (isUnknown ? "S9-Unknown" : "S9-Loading") }

  var module: Module? { slot.flatMap { app.modules[$0] } }

  var moduleName: String {
    if let module { return ModuleText.name(module) }
    return slot.map(ModuleText.partnerFacingName) ?? String(localized: "This module")
  }

  var partnerName: String { app.partnerName ?? String(localized: "your partner") }

  var navigationTitle: String { String(localized: "Unlock request") }

  /// The status header.
  var headline: String {
    switch phase {
    case .waiting: String(localized: "Waiting for \(partnerName)")
    case .approved: String(localized: "\(partnerName) said yes. Opening \(moduleName)…")
    case .active(let until, _):
      String(localized: "\(moduleName) is open until \(Fmt.time(until, app.calendar)).")
    case .ended: String(localized: "\(moduleName) is shielded again.")
    case .denied: String(localized: "\(partnerName) said no this time.")
    case .noAnswer: String(localized: "No answer from \(partnerName) in 30 min.")
    case .approvalStale(let approvedAt):
      String(
        localized:
          "\(partnerName) approved at \(Fmt.time(approvedAt, app.calendar)), but it wasn't used within 10 min, so it expired."
      )
    case .withdrawn: String(localized: "You withdrew this request.")
    case nil:
      isUnknown
        ? String(localized: "This request isn't on this phone any more.")
        : String(localized: "Checking your request…")
    }
  }

  /// The timeline line(s) under the header.
  var detailLines: [String] {
    guard let request, let phase else { return [] }
    let calendar = app.calendar
    switch phase {
    case .waiting(let expiresAt):
      return [
        String(
          localized:
            "\(moduleName) · \(request.requestedMinutes) min · sent \(Fmt.time(request.sentAt, calendar))"
        ),
        String(localized: "Expires at \(Fmt.time(expiresAt, calendar)) if no answer."),
      ]
    case .approved:
      return [String(localized: "(checking with the server)")]
    case .active(_, let minutes):
      return [
        String(localized: "\(partnerName) approved \(minutes) min."),
        String(localized: "Today counts as clean, with help."),
      ]
    case .ended(let at):
      return [String(localized: "Ended at \(Fmt.time(at, calendar)).")]
    case .denied:
      return [
        module?.level == .lockdown
          ? String(localized: "\(moduleName) stays locked.")
          : String(localized: "\(moduleName) stays blocked.")
      ]
    case .noAnswer, .withdrawn:
      return [String(localized: "Nothing was unlocked.")]
    case .approvalStale:
      return []
    }
  }

  /// The header shows a spinner (S9-Waiting, S9-Approved).
  var showsProgress: Bool {
    switch phase {
    case .waiting, .approved: true
    case nil: !isUnknown
    default: false
    }
  }

  /// S9-Waiting: "Withdraw".
  var canWithdraw: Bool {
    if case .waiting = phase { return true }
    return false
  }

  /// S9-Waiting, -Denied, -NoAnswer: "Get help" (prominent on -Denied and -NoAnswer, GetHelpButton table).
  var offersGetHelp: Bool {
    switch phase {
    case .waiting, .denied, .noAnswer: true
    default: false
    }
  }

  /// S9-Denied: "Read your why".
  var offersWhy: Bool { phase == .denied }

  /// S9-NoAnswer: "Lower the level: 24 h wait" (FL-06), hidden during a lock period (UR-5) and when the module is
  /// gone. There is no auto-approve (G7).
  var lowerLevelTitle: String? {
    guard phase == .noAnswer, let module, !module.hasActiveLockPeriod(at: app.now) else { return nil }
    return module.level == .lockdown
      ? String(localized: "Lower the level: 24 h wait") : String(localized: "Lower the level")
  }

  /// S9-ApprovalStale: "Ask again" (a new S8), only while paired.
  var offersAskAgain: Bool {
    guard case .approvalStale = phase else { return false }
    return app.hasPartner && module != nil
  }

  /// S9-Ended (and the other finished states): "OK" forgets the request.
  var offersOK: Bool { phase.map { $0.isFinished && !offersGetHelp && !offersAskAgain } ?? isUnknown }

  /// S9-Approved after a failed lift: "Try again" (within the 10 min).
  var offersRetryApply: Bool {
    guard case .approved = phase else { return false }
    return errorText != nil && !isWorking
  }

  /// VoiceOver: state changes are announced (wireframes S9).
  var announcement: String {
    ([headline] + detailLines).joined(separator: " ")
  }

  /// When the state changes by the clock alone (expiry, the 10-min apply window, the end of the open), or the next
  /// backend read while waiting (no Realtime yet: a push or this poll brings the answer). nil = nothing to wait for.
  var nextChangeAt: Date? {
    switch phase {
    case .waiting(let expiresAt):
      min(expiresAt, app.now.addingTimeInterval(Self.pollSeconds))
    case .approved(_, let applyBy): applyBy
    case .active(let until, _): until
    default: nil
    }
  }

  /// How often S9-Waiting asks the backend while it is on screen. A backstop since build 8: the result push re-reads
  /// at once while Ungoon is in front (`AppModel.handleForegroundPush`). One small GET per 5 s, only while S9-Waiting
  /// is on screen (at most 30 min).
  static let pollSeconds: TimeInterval = 5

  // MARK: Intents

  /// `.task`: a push tap for a request this phone does not know is taken over from the backend first; then the
  /// request is re-read (UR-3: never trust the push alone), which also applies an approval.
  func load() async {
    guard followsBackend else { return }
    if let requestID, app.unlockRequest(id: requestID) == nil {
      isWorking = true
      defer { isWorking = false }
      do {
        slot = try await app.adoptUnlockRequest(id: requestID)
        isUnknown = slot == nil
      } catch {
        isUnknown = error == .notFound
        if !isUnknown { errorText = Self.checkErrorText }
      }
      return
    }
    slot = slot ?? request?.slot
    await refresh()
  }

  /// Re-reads the backend (and applies an approval). A failed read keeps what is shown, with a line saying so.
  func refresh() async {
    guard let slot, !isWorking else { return }
    isWorking = true
    defer { isWorking = false }
    do {
      let after = try await app.checkUnlockRequest(slot)
      errorText = nil
      // Still approved after the check: the lift failed (or the approval is not usable yet).
      if case .approved = after {
        errorText = String(localized: "Couldn't open \(moduleName). Try again.")
      }
    } catch {
      errorText = Self.checkErrorText
    }
  }

  static var checkErrorText: String {
    String(localized: "Couldn't check with the server. It will try again.")
  }

  /// S9-Approved "Try again" after a failed lift.
  func retryApply() async {
    guard let slot, !isWorking else { return }
    isWorking = true
    defer { isWorking = false }
    do {
      try await app.applyUnlockApproval(slot)
      errorText = nil
    } catch {
      switch error {
      case .liftFailed, .notYetValid:
        errorText = String(localized: "Couldn't open \(moduleName). Try again.")
      case .stale, .notAvailable:
        errorText = nil
      }
    }
  }

  /// S9-Waiting "Withdraw".
  func withdraw() async {
    guard canWithdraw, let slot, !isWorking else { return }
    isWorking = true
    defer { isWorking = false }
    do {
      try await app.withdrawUnlockRequest(slot)
      errorText = nil
    } catch {
      errorText =
        error == .offline
        ? String(localized: "You're offline. The request is still open.")
        : String(localized: "Couldn't withdraw it. Try again.")
    }
  }

  /// "OK" (S9-Ended and the other finished states): the request is forgotten.
  func acknowledge() {
    if let slot { app.acknowledgeUnlockRequest(slot) }
  }

  /// S9-ApprovalStale "Ask again".
  func askAgain() {
    guard offersAskAgain else { return }
    destination = .askAgain
  }

  func readWhy() {
    guard offersWhy else { return }
    destination = .why
  }

  func lowerLevel() {
    guard lowerLevelTitle != nil else { return }
    destination = .module
  }

  /// "Get help" outside X1 (S9 from a push on Home): opens X1 for the module. Inside X1 the view goes back instead.
  func openGetHelp() {
    app.openHelp(slot.map(HelpOrigin.module) ?? .home)
  }

  func makeAskAgainStore() -> UnlockRequestStore? {
    slot.map { UnlockRequestStore(app: app, slot: $0) }
  }

  /// Waits for the next time-driven change, then makes every reader of `phase` draw again; while waiting it also
  /// re-reads the backend. Checks the trusted clock at least every `pollSeconds`. Run from S9's `.task`.
  func followClock(
    sleep: (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
  ) async {
    guard followsBackend else { return }
    while let change = nextChangeAt {
      let remaining = change.timeIntervalSince(app.now)
      do { try await sleep(.seconds(min(max(remaining, 0.25), Self.pollSeconds))) } catch { return }
      if case .waiting = phase { await refresh() }
      clockTicks += 1
    }
  }
}
