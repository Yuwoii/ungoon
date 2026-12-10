import Foundation
import Observation
import UngoonCore

/// X1 · Get help (SO-1 … SO-5, 05 User Flows X1): the **one** help store, for every entry (Improvement Round 1
/// Step 3). M1, M2, M7, T1 and every block screen open the same screen; the origin only chooses block 0 (the context
/// card) and the helpline order. It never leaves the phone (D7).
///
/// Phases: `.hub` (X1), `.guide` (X2 "Get through the urge"), `.outcome` (X3-Ask), `.saved` (X3-Saved) and
/// `.ping` (X5). The hub, guide, outcome and ping logic is in `GetHelpStore+Hub.swift`.
///
/// Block 0 from a block screen comes from `UnlockEngine.decide` (through `UnlockEngine.topCard`): Nudge leads to S10
/// (pause, then open), Commit starts the wait and leads to S6 (wait + one sentence), Lockdown offers no way to open.
/// From M7 it is the "Lower the level" card, which repeats the gate's path for that module (LV-11). Home, Settings
/// and a module page get no card.
@Observable
final class GetHelpStore {
  enum Phase: Equatable {
    /// X1 (`X1-Shield-*` or `X1-Home-*`).
    case hub
    /// X2 (Running / Resumed / Done follow the model's timer).
    case guide
    /// X3-Ask.
    case outcome
    /// X3-Saved.
    case saved
    /// X5.
    case ping(PingResult)
  }

  /// Block 0 (05 User Flows X1). nil = no card (Home, Settings, a module page).
  enum ContextCard: Equatable {
    /// From a block screen (X1-Shield-*), unchanged from Step 1.
    case shield(ShieldTopCard)
    /// From M7 (LV-11): "Lower {Module}'s level", the gate's path for that module.
    case lowerLevel(LowerLevelPath)
  }

  /// What lowering the module's level takes right now (M7's gate, LV-10 … LV-12).
  enum LowerLevelPath: Equatable {
    /// Lockdown during an active lock period: no weakening until then (M7-LockActive).
    case locked(until: Date)
    /// Lockdown without a lock period: the 24 h wait; with a partner also "Ask {partner}", which stays **disabled**
    /// until Step 2D builds the partner requests (M7-LockdownChoice).
    case waitOrAsk(canAsk: Bool)
    /// Nudge (pause + confirm) or Commit (wait + reason): the gate runs on M7, reached from the module page.
    case gate(Level)
  }

  /// Where the top card leads. The shield ones carry the hand-off, whose opaque target token the open needs
  /// (`SessionRequest`).
  enum Destination: Hashable {
    /// S10 · Nudge pause.
    case nudgePause(ShieldHandoff)
    /// S6 · Commit wait + reason (the wait has been started).
    case commitWait(ShieldHandoff)
    /// M2 · the module page, pushed inside X1 (X1-Shield-Lockdown-Solo "Lower the level: 24 h wait", FL-06, and the
    /// M7 "Lower the level" card).
    case module(ModuleSlot)
    /// X4 · Your why, pushed inside X1 from X2's "Look at my why" (Round 1 Step 6). Block 2 pushes X4 by its own
    /// link.
    case why
    /// S8 · Unlock request composer for the module (UR-1; build 6).
    case unlockRequest(ModuleSlot)
    /// S9 · Unlock status of the module's request in flight (build 6).
    case unlockStatus(ModuleSlot)
  }

  /// What the top card's button does. nil on cards without a button.
  enum CardAction: Equatable {
    /// X1-Shield-Nudge → S10.
    case openAfterPause
    /// X1-Shield-Commit → starts the wait → S6.
    case startCommitWait
    /// X1-Shield-Lockdown-Paired, and X1-Shield-CapReached with a partner (FL-03 row 8) → S8, or S9 while the
    /// module's request is in flight (live since build 6, Step 2D).
    case askPartner
    /// X1-Shield-Lockdown-Solo and the M7 card → M2 for the module (lowering the level takes its gate, FL-06).
    case lowerLevel
    /// X1-Shield-Generic → closes Get help and goes to Home's module list, to re-pick the apps (M3).
    case repick
    /// X1-Shield-OpenToo → lifts this target too, until the module's open ends (no open counted).
    case openToo
  }

  let app: AppModel
  let context: HelpContext
  /// Block 2's thumbnail → X4-Viewer, presented by X1 itself (Round 1 Step 6). Its own `WhyStore`: a pushed X4 gets a
  /// fresh one, so the two viewers never share one presentation.
  let why: WhyStore
  var phase: Phase
  var destination: Destination?
  /// X5: the message to the partner is being sent.
  var isPinging = false
  /// X3-Ask: the optional "The urge now", picked before the outcome (set through `setFeeling(_:)`). On the device
  /// only (PR-4).
  var feeling: UrgeFeeling?
  /// X3-Saved: what was just answered (nil = skipped), for the line after "Not this time".
  var savedOutcome: UrgeOutcome?
  /// Counts what X2's timeline reports about the countdown (`guideClockChanged`). Observed by `isGuideOver`.
  private var guideClockChanges = 0
  /// Counts the ends of an open that `followCardClock` saw. Observed by `topCard`, so the card is drawn again.
  private var cardClockChanges = 0
  /// X1-Shield-OpenToo: the lift is running.
  private(set) var isOpeningToo = false
  /// X1-Shield-OpenToo: the lift failed ("Couldn't open … Try again.").
  private(set) var openTooErrorText: String?

  /// `phase` nil = X1, except that an urge guide still running from an earlier visit picks up where it is
  /// (X2-Resumed), as long as it is fresh (`AppModel.hasFreshUrgeTimer`; a start from days ago opens X1), and an
  /// outcome left unanswered (the app was killed on X3-Ask) is asked again while fresh
  /// (`AppModel.hasFreshUrgeOutcomePending`). A block screen's entry always starts on X1, so its card is the first
  /// thing seen.
  init(app: AppModel, context: HelpContext, phase: Phase? = nil) {
    self.app = app
    self.context = context
    self.why = WhyStore(app: app, autoplaysVideos: false)
    let fromHome = context.handoff == nil
    let asks = fromHome && app.hasFreshUrgeOutcomePending
    let resumes = fromHome && app.hasFreshUrgeTimer
    self.phase = phase ?? (asks ? .outcome : (resumes ? .guide : .hub))
  }

  var origin: HelpOrigin { context.origin }

  /// The 05 User Flows state ID.
  var variantID: String {
    switch phase {
    case .hub:
      if handoff != nil { return isOpenToo ? "X1-Shield-OpenToo" : (topCard?.stateID ?? "") }
      return app.hasPartner ? "X1-Home-Paired" : "X1-Home-Solo"
    case .guide:
      if secondsRemaining(at: app.now) == 0 { return "X2-Done" }
      return app.sosTimerResumed ? "X2-Resumed" : "X2-Running"
    case .outcome: return "X3-Ask"
    case .saved: return "X3-Saved"
    case .ping(let result):
      switch result {
      case .sent: return "X5-Sent"
      case .queued, .failed: return "X5-Queued"
      case .throttled: return "X5-Throttled"
      }
    }
  }

  // MARK: Block 0 (the context card)

  var handoff: ShieldHandoff? { context.handoff }

  /// The module this help is about (nil = Home, Settings, a hand-off without a slot (PF-09), or the module no longer
  /// exists).
  var module: Module? { origin.slot.flatMap { app.modules[$0] } }

  /// The shield card (X1-Shield-*), recomputed on every read: it follows the trusted clock and the module's counters.
  /// nil when X1 was not opened from a block screen.
  var topCard: ShieldTopCard? {
    _ = cardClockChanges
    guard handoff != nil else { return nil }
    return UnlockEngine.topCard(
      module: module, runtime: module.map { app.runtime(for: $0.id) },
      context: DecisionContext(now: app.now, calendar: app.calendar, hasPartner: app.hasPartner))
  }

  /// Block 0: the shield card (block screen), the "Lower the level" card (M7), or none (Home, Settings, M2).
  var contextCard: ContextCard? {
    switch origin {
    case .shield: return topCard.map(ContextCard.shield)
    case .weakeningGate: return lowerLevelPath.map(ContextCard.lowerLevel)
    case .home, .settings, .module: return nil
    }
  }

  /// M7's gate for this module, read from the module itself (LV-10 … LV-12). nil when the module no longer exists.
  var lowerLevelPath: LowerLevelPath? {
    guard case .weakeningGate = origin, let module else { return nil }
    if module.hasActiveLockPeriod(at: app.now), let end = module.lockPeriod?.end {
      return .locked(until: end)
    }
    switch module.level {
    case .lockdown: return .waitOrAsk(canAsk: app.hasPartner)
    case .nudge, .commit: return .gate(module.level)
    }
  }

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

  /// The card's title says plainly what it does (wireframes X1-Shield-*; App Review note). nil = no card.
  var cardTitle: String? {
    switch contextCard {
    case .shield(let card): shieldTitle(card)
    case .lowerLevel: String(localized: "Lower \(moduleName)'s level")
    case nil: nil
    }
  }

  private func shieldTitle(_ card: ShieldTopCard) -> String {
    switch card {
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
    switch contextCard {
    case .shield(let card): shieldDetail(card)
    case .lowerLevel(let path): lowerLevelDetail(path)
    case nil: nil
    }
  }

  private func shieldDetail(_ card: ShieldTopCard) -> String? {
    switch card {
    case .nudge:
      // "6 opens left today." sits under the button (`cardNote`, wireframes X1-Shield-Nudge).
      nil
    case .capReached:
      String(localized: "It resets at midnight.")
    case .commit(let wait, _):
      wait > 0
        ? String(
          localized:
            "Wait \(Fmt.duration(seconds: wait)) and write a reason. Then it opens for \(commitOpenMinutes) min."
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

  private func lowerLevelDetail(_ path: LowerLevelPath) -> String {
    switch path {
    case .locked(let until):
      String(
        localized:
          "\(moduleName) is locked until \(Fmt.dayTime(until, app.calendar)). No level changes until then."
      )
    case .waitOrAsk:
      String(localized: "Lowering \(moduleName) takes a 24 h wait.")
    case .gate(.nudge):
      String(localized: "Lowering \(moduleName) takes a short pause first.")
    case .gate:
      String(localized: "Lowering \(moduleName) takes a wait and one sentence.")
    }
  }

  var cardAction: CardAction? {
    switch contextCard {
    case .shield(let card):
      switch card {
      case .nudge: .openAfterPause
      case .commit: .startCommitWait
      case .lockdownPaired: .askPartner
      case .lockdownSolo: module == nil ? nil : .lowerLevel
      case .generic: .repick
      case .open: isOpenToo ? .openToo : nil
      // FL-03 row 8: "Ask partner" joins the cap card once S8 exists (UR-1).
      case .capReached: canAskPartner ? .askPartner : nil
      case .lockActive: nil
      }
    case .lowerLevel(.locked): nil
    case .lowerLevel: .lowerLevel
    case nil: nil
    }
  }

  var cardActionTitle: String? {
    switch cardAction {
    case .openAfterPause: String(localized: "Pause, then open")
    case .startCommitWait:
      // Issue 11 §3: the button names the real wait ("Start 30 sec wait").
      commitWaitSeconds.map { String(localized: "Start \(Fmt.duration(seconds: $0)) wait") }
        ?? String(localized: "Write one sentence")
    case .askPartner:
      askPartnerTitle
    case .lowerLevel:
      switch lowerLevelPath {
      case .gate: String(localized: "Lower the level")
      // M7 card (wireframes "X1 from M7 (block 0)").
      case .waitOrAsk: String(localized: "Wait 24 h, then it changes")
      // X1-Shield-Lockdown-Solo (no M7 origin, so no path).
      case .locked, nil: String(localized: "Lower the level: 24 h wait")
      }
    case .repick: String(localized: "Re-pick its apps in \(AppBrand.name)")
    case .openToo:
      openUntil.map { String(localized: "Open it too (until \(Fmt.time($0, app.calendar)))") }
    case nil: nil
    }
  }

  /// X1-Shield-Commit: the seconds of wait left. nil once the wait is done (S6 asks for the sentence at once).
  private var commitWaitSeconds: Int? {
    if case .commit(let wait, _) = topCard, wait > 0 { return wait }
    return nil
  }

  private var openUntil: Date? {
    if case .open(let until) = topCard { return until }
    return nil
  }

  var isCardActionEnabled: Bool { cardAction != nil }

  // MARK: "Ask {partner}" (S8 / S9; UR-1, FL-05, FL table row 8; build 6)

  /// UR-1 (UngoonCore `UnlockDecision.canRequestPartner`): the block offers "Ask partner": Lockdown with a partner,
  /// or with a partner once the Nudge cap is reached or the Commit allowance is used. From a block screen only.
  var canAskPartner: Bool {
    guard handoff != nil, let module else { return false }
    return app.decision(for: module).canRequestPartner
  }

  /// The module's own unlock request is still waiting or approved: the card leads to S9 instead of a new S8.
  var hasRequestInFlight: Bool {
    guard let slot = module?.id else { return false }
    return app.unlockRequests[slot]?.phase(at: app.now).isInFlight ?? false
  }

  /// "Ask Sam to open it", or "See your request" while one is in flight.
  var askPartnerTitle: String {
    if hasRequestInFlight { return String(localized: "See your request") }
    return app.partnerName.map { String(localized: "Ask \($0) to open it") }
      ?? String(localized: "Ask your partner to open it")
  }

  /// X1-Shield-Commit with today's allowance used and a partner (FL table row 8): "Ask {partner} to open it" as a
  /// second button under "Start the wait" (the 5-min extension stays the first way). nil otherwise.
  var secondaryAskTitle: String? {
    guard case .shield(.commit) = contextCard, canAskPartner else { return nil }
    return askPartnerTitle
  }

  /// S8 for the module, or S9 while its request is in flight.
  func askPartner() {
    guard canAskPartner, let slot = module?.id else { return }
    destination = hasRequestInFlight ? .unlockStatus(slot) : .unlockRequest(slot)
  }

  /// The M7 card's second button with a partner: "Ask {partner}", the gate's other path (LV-11; live since build 6,
  /// Step 2D). nil otherwise.
  var gateAskTitle: String? {
    guard case .waitOrAsk(canAsk: true) = lowerLevelPath else { return nil }
    return String(localized: "Ask \(partnerName)")
  }

  /// "Ask {partner}" on the M7 card: Get help closes and M7, which knows the proposed level, sends the request
  /// (`AppModel.requestGateAsk`; slot and levels only, PR-1).
  func askPartnerFromGate() {
    guard gateAskTitle != nil, case .weakeningGate(let slot) = origin else { return }
    app.requestGateAsk(slot)
  }

  /// Small print under the card's button.
  var cardNote: String? {
    // X1-Shield-Nudge: "6 opens left today." under "Pause, then open" (wireframes X1-Shield-Nudge).
    if case .shield(.nudge(_, let remaining)) = contextCard {
      return String(localized: "\(remaining) opens left today.")
    }
    return nil
  }

  /// When the card's content changes by the clock alone: the end of the open it shows (X1-Shield-Open /
  /// X1-Shield-OpenToo). The view redraws the card then. nil = nothing to wait for.
  var cardChangesAt: Date? {
    guard case .shield(.open(let until?)) = contextCard, app.now < until else { return nil }
    return until
  }

  /// Waits for the end of the open the card shows, then makes every reader of the card draw again. The clock is not
  /// observable state: an explicit `TimelineView` around the card did not redraw it in the running app (re-walk
  /// R2-02: "Social is open until 16:47" was still there at 16:49). Checks the trusted clock again at least every
  /// 30 s, so a suspended app or a clock that lags the wall clock cannot miss the end. Run from X1's `.task`.
  func followCardClock(
    sleep: (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
  ) async {
    var waited = false
    while let change = cardChangesAt {
      waited = true
      let remaining = change.timeIntervalSince(app.now)
      do { try await sleep(.seconds(min(max(remaining, 0.25), 30))) } catch { return }
    }
    if waited { cardClockChanges += 1 }
  }

  /// X2-Done: the ten minutes are up. The clock is not observable state, so X2's own once-a-second timeline reports
  /// the change (`guideClockChanged`); reading the counter here makes everything that depends on this (the cover's x)
  /// redraw at 0, also outside that timeline.
  var isGuideOver: Bool {
    _ = guideClockChanges
    return phase == .guide && secondsRemaining(at: app.now) == 0
  }

  /// X2's timeline saw the countdown reach 0 (or leave it: a new guide).
  func guideClockChanged() { guideClockChanges += 1 }

  /// The cover's close button (x). X1, X3-Saved and X5 have it ("Close Get help"); while X2 runs it ends the guide
  /// and asks X3, like the visible "Stop" ("Stop the guide"). X3-Ask and X2-Done have none (wireframes X2-Done):
  /// "Continue" is the one way on, so no control says "Close" and then asks a question.
  var showsCloseButton: Bool { phase != .outcome && !isGuideOver }

  /// VoiceOver label of the x: "Stop the guide" while X2 runs (the visible button is "Stop": no two controls share
  /// a label), else "Close Get help".
  var closeButtonLabel: String {
    phase == .guide ? String(localized: "Stop the guide") : String(localized: "Close Get help")
  }

  /// LV-4 / LV-6: how long a Commit open lasts: up to 10 min while allowance remains, else the 5-min extension.
  var commitOpenMinutes: Int {
    guard case .commit(_, let allowance) = topCard else {
      return RuleConstants.commitSessionMaxMinutes
    }
    return allowance > 0
      ? min(allowance, RuleConstants.commitSessionMaxMinutes) : RuleConstants.commitExtensionMinutes
  }

  // MARK: Intents (block 0)

  func performCardAction() {
    switch cardAction {
    case .openAfterPause: openAfterPause()
    case .startCommitWait: startCommitWait()
    case .lowerLevel: lowerLevel()
    case .repick: repick()
    case .openToo: Task { await openToo() }
    case .askPartner: askPartner()
    case nil: break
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

  /// X1-Shield-Lockdown-Solo or the M7 card → M2 for this module, where lowering the level starts its gate (FL-06).
  func lowerLevel() {
    guard cardAction == .lowerLevel, let slot = module?.id else { return }
    destination = .module(slot)
  }

  /// X1-Shield-Generic: the hand-off names no module (PF-09), so Get help closes on Home's module list, where the
  /// module whose picks stopped working is re-picked (M3).
  func repick() {
    guard case .generic = topCard else { return }
    app.closeHelp()
    app.showHome()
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
