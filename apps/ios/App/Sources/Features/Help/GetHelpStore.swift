import Foundation
import Observation
import UngoonCore

/// X1 · Get help, opened from a block screen (05 User Flows X1-Shield-*, Improvement Round 1 Step 1 slice C).
///
/// The top card matches the block and comes from `UnlockEngine.decide` (through `UnlockEngine.topCard`): Nudge leads
/// to S10 (pause, then open), Commit starts the wait and leads to S6 (wait + one sentence), Lockdown offers no way
/// to open. Below the card: "Get through the urge" (X2), "Read my why" (X4) and the helplines (X6 content).
///
/// Nothing here leaves the phone (D7): the hand-off's slot and target token stay on the device.
@Observable
final class GetHelpStore {
  /// Where the top card leads. Both carry the hand-off, whose opaque target token the open needs (`SessionRequest`).
  enum Destination: Hashable {
    /// S10 · Nudge pause.
    case nudgePause(ShieldHandoff)
    /// S6 · Commit wait + reason (the wait has been started).
    case commitWait(ShieldHandoff)
    /// M2 · the module page, pushed inside X1 (X1-Shield-Lockdown-Solo "Lower the level: 24 h wait", FL-06).
    case module(ModuleSlot)
  }

  /// What the top card's button does. nil on cards without a button.
  enum CardAction: Equatable {
    /// X1-Shield-Nudge → S10.
    case openAfterPause
    /// X1-Shield-Commit → starts the wait → S6.
    case startCommitWait
    /// X1-Shield-Lockdown-Paired: shown **disabled** until Step 2D builds S8 / S9.
    case askPartner
    /// X1-Shield-Lockdown-Solo → M2 for the module (lowering the level takes the 24 h wait, FL-06).
    case lowerLevel
    /// X1-Shield-Generic → closes Get help and goes to Home's module list, to re-pick the apps (M3).
    case repick
    /// X1-Shield-OpenToo → lifts this target too, until the module's open ends (no open counted).
    case openToo
  }

  let app: AppModel
  let context: HelpContext
  /// Helplines (X6 content) for every module, not only Gambling. Step 3 removes the flag (always on).
  let showsHelplinesForEveryModule: Bool
  var destination: Destination?
  /// X1-Shield-OpenToo: the lift is running.
  private(set) var isOpeningToo = false
  /// X1-Shield-OpenToo: the lift failed ("Couldn't open … Try again.").
  private(set) var openTooErrorText: String?

  init(app: AppModel, context: HelpContext, helplinesForEveryModule: Bool = true) {
    self.app = app
    self.context = context
    self.showsHelplinesForEveryModule = helplinesForEveryModule
  }

  // MARK: Top card

  var handoff: ShieldHandoff? { context.handoff }

  /// The blocked module (nil = the hand-off has no slot, PF-09, or the module no longer exists).
  var module: Module? { handoff?.slot.flatMap { app.modules[$0] } }

  /// Recomputed on every read: the card follows the trusted clock and the module's counters.
  var topCard: ShieldTopCard {
    UnlockEngine.topCard(
      module: module, runtime: module.map { app.runtime(for: $0.id) },
      context: DecisionContext(now: app.now, calendar: app.calendar, hasPartner: app.hasPartner))
  }

  /// The 05 User Flows state ID (`X1-Shield-*`).
  var variantID: String { isOpenToo ? "X1-Shield-OpenToo" : topCard.stateID }

  /// X1-Shield-OpenToo (G11, FL-03 step 6): the module has a live open, but it lifted another app or site of this
  /// module; this hand-off's target is still blocked. Only from a block screen: the hand-off shows the target was
  /// blocked when "Get help" was tapped.
  var isOpenToo: Bool {
    guard case .open(let until?) = topCard, app.now < until, let handoff else { return false }
    return !app.isTargetOpen(handoff)
  }

  /// On this phone only (MO-4: a Custom label may show here).
  var moduleName: String { module.map(ModuleText.name) ?? String(localized: "This app") }

  var partnerName: String { app.partnerName ?? String(localized: "your partner") }

  /// The block is a Gambling module's: the helplines then include SOS Spielsucht and the Spielsperre note.
  var isGambling: Bool { module?.id.kind == .gambling }

  /// The top card's title says plainly what it does (wireframes X1-Shield-*; App Review note).
  var cardTitle: String {
    switch topCard {
    case .nudge:
      String(localized: "Open \(moduleName) after a pause")
    case .capReached:
      String(localized: "No opens left today.")
    case .commit:
      String(localized: "Open \(moduleName) after a wait")
    case .lockdownPaired, .lockdownSolo, .lockActive:
      String(localized: "\(moduleName) is locked")
    case .open(let until):
      until.map { String(localized: "\(moduleName) is open until \(Fmt.time($0, app.calendar))") }
        ?? String(localized: "\(moduleName) isn't blocked right now.")
    case .generic:
      String(localized: "This block needs a refresh.")
    }
  }

  /// The line under the title, if any.
  var cardDetail: String? {
    switch topCard {
    case .nudge(_, let remaining):
      String(localized: "\(remaining) opens left today")
    case .capReached:
      String(localized: "It resets at midnight.")
    case .commit(let wait, _):
      wait > 0
        ? String(
          localized:
            "Wait \(Fmt.duration(seconds: wait)), then write one sentence. Then it opens for \(commitOpenMinutes) min."
        )
        : String(
          localized:
            "The wait is over. Write one sentence, then it opens for \(commitOpenMinutes) min.")
    case .lockdownPaired(let until):
      until.map { String(localized: "Locked until \(Fmt.dayTime($0, app.calendar))") }
    case .lockdownSolo:
      String(localized: "No partner and no lock period.")
    case .lockActive(let until):
      String(
        localized:
          "Locked until \(Fmt.dayTime(until, app.calendar)). There is no way to open it.")
    case .open:
      isOpenToo
        ? String(localized: "This one is still blocked. You can open it too, until the same time.")
        : String(localized: "Open it from your Home Screen.")
    case .generic:
      nil
    }
  }

  var cardAction: CardAction? {
    switch topCard {
    case .nudge: .openAfterPause
    case .commit: .startCommitWait
    case .lockdownPaired: .askPartner
    case .lockdownSolo: module == nil ? nil : .lowerLevel
    case .generic: .repick
    case .open: isOpenToo ? .openToo : nil
    case .capReached, .lockActive: nil
    }
  }

  var cardActionTitle: String? {
    switch cardAction {
    case .openAfterPause: String(localized: "Pause, then open")
    case .startCommitWait:
      isCommitWaitOver
        ? String(localized: "Write one sentence") : String(localized: "Start the wait")
    case .askPartner:
      app.partnerName.map { String(localized: "Ask \($0) to open it") }
        ?? String(localized: "Ask your partner to open it")
    case .lowerLevel: String(localized: "Lower the level: 24 h wait")
    case .repick: String(localized: "Re-pick its apps in \(AppBrand.name)")
    case .openToo:
      openUntil.map { String(localized: "Open it too (until \(Fmt.time($0, app.calendar)))") }
    case nil: nil
    }
  }

  /// X1-Shield-Commit with the wait already done today (S6 asks for the sentence at once).
  private var isCommitWaitOver: Bool {
    if case .commit(let wait, _) = topCard { return wait == 0 }
    return false
  }

  private var openUntil: Date? {
    if case .open(let until) = topCard { return until }
    return nil
  }

  /// The Lockdown-Paired card is shown but disabled until partner requests exist (Step 2D).
  var isCardActionEnabled: Bool { cardAction != nil && cardAction != .askPartner }

  /// Small print under a disabled button.
  var cardNote: String? {
    cardAction == .askPartner ? String(localized: "Partner requests arrive in a later build.") : nil
  }

  /// LV-4 / LV-6: how long a Commit open lasts: up to 10 min while allowance remains, else the 5-min extension.
  var commitOpenMinutes: Int {
    guard case .commit(_, let allowance) = topCard else {
      return RuleConstants.commitSessionMaxMinutes
    }
    return allowance > 0
      ? min(allowance, RuleConstants.commitSessionMaxMinutes) : RuleConstants.commitExtensionMinutes
  }

  // MARK: Rows below the card

  /// X6 content: for every module from a block screen (Step 1), otherwise for Gambling only.
  var showsHelplines: Bool { showsHelplinesForEveryModule || module?.id.kind == .gambling }

  /// X2 pushed from here: the urge timer starts on screen; its check-out (X3) closes Get help.
  func makeUrgeStore() -> SOSStore {
    SOSStore(
      app: app, context: SOSContext(fromGambling: module?.id.kind == .gambling), phase: .timer)
  }

  // MARK: Intents

  func performCardAction() {
    switch cardAction {
    case .openAfterPause: openAfterPause()
    case .startCommitWait: startCommitWait()
    case .lowerLevel: lowerLevel()
    case .repick: repick()
    case .openToo: Task { await openToo() }
    case .askPartner, nil: break
    }
  }

  /// X1-Shield-OpenToo: lifts this hand-off's target until the module's open ends. Afterwards the card is
  /// X1-Shield-Open ("Open it from your Home Screen.").
  func openToo() async {
    guard isOpenToo, !isOpeningToo, let handoff else { return }
    isOpeningToo = true
    openTooErrorText = nil
    defer { isOpeningToo = false }
    do {
      try await app.openTargetToo(route: handoff)
    } catch {
      openTooErrorText = String(localized: "Couldn't open \(moduleName). Try again.")
    }
  }

  /// X1-Shield-Lockdown-Solo → M2 for this module, where lowering the level starts the 24 h wait (FL-06).
  func lowerLevel() {
    guard case .lockdownSolo = topCard, let slot = module?.id else { return }
    destination = .module(slot)
  }

  /// X1-Shield-Generic: the hand-off names no module (PF-09), so Get help closes on Home's module list, where the
  /// module whose picks stopped working is re-picked (M3).
  func repick() {
    guard case .generic = topCard else { return }
    app.closeHelp()
    app.selectedTab = .home
  }

  /// X1-Shield-Nudge → S10.
  func openAfterPause() {
    guard case .nudge = topCard, let handoff else { return }
    destination = .nudgePause(handoff)
  }

  /// X1-Shield-Commit → starts (or resumes) today's wait for this module, then S6.
  func startCommitWait() {
    guard case .commit = topCard, let handoff, let slot = module?.id else { return }
    app.startCommitWait(slot)
    destination = .commitWait(handoff)
  }

  func close() { app.closeHelp() }
}
