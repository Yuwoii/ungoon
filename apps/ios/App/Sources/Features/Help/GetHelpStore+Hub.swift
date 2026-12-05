import Foundation
import UngoonCore

/// X1 hub (blocks 1–3), X2 guide, X3 outcome and X5 message for `GetHelpStore` (SO-2 … SO-5), merged from the old
/// SOS hub (Round 1 Step 3). Works offline; only the message to the partner (X5) needs the network. Nothing typed or
/// answered here leaves the phone (PR-2): the message carries sender and time only (SO-4).
///
/// X3 asks "Did you get through it?" (yes / no plus an optional feeling) instead of the old 1–5 score (Round 1
/// Step 3 decision 1): private journal (PR-4), never sent (PR-2, D7).
extension GetHelpStore {
  // MARK: X1 blocks 1–3

  /// Block 2 "Remember why": the first line of the note for the module this help is about (a Gambling block shows
  /// the Gambling note), else of the general note; nil when there is none yet ("Write your why"). On this phone
  /// only (PR-2, PR-4).
  var whyPreview: String? {
    let moduleNote = origin.slot.flatMap { app.moduleWhy[$0] }
    let candidates = [moduleNote, app.whyNote].compactMap { $0 }
    for note in candidates {
      let line = note.split(whereSeparator: \.isNewline).lazy
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .first { !$0.isEmpty }
      if let line { return line }
    }
    return nil
  }

  /// Block 2's **one** thumbnail (SO-3, Round 1 Step 6): the module's own first item when X1 is about a module that
  /// has media (its block screen, M2 or M7), else the general why's first; nil without media (no thumbnail). Shown
  /// as a still: nothing autoplays in X1.
  var whyThumbnail: WhyMediaRef? { app.rememberWhyMedia(preferring: origin.slot).first }

  /// VoiceOver for the thumbnail: "Photo 1 of 4, {caption}" / "Video 1 of 2, 24 seconds" (wireframes X4).
  var whyThumbnailLabel: String? {
    guard let ref = whyThumbnail else { return nil }
    return why.accessibilityLabel(for: ref, in: app.media(for: ref.scope))
  }

  /// The thumbnail → X4-Viewer on that item (wireframes X4-Viewer: "opens on the thumbnail that was shown"),
  /// paging through the rest of the same why. A video waits for ▶ (no autoplay from Get help, SO-3).
  func openWhyThumbnail() {
    guard let ref = whyThumbnail else { return }
    why.openViewer(ref, autoplay: false)
  }

  /// X2's quiet "Look at my why" link: only when there is a why text or media (wireframes X2).
  var showsLookAtWhy: Bool {
    !app.whyNote.isEmpty || !app.moduleWhy.isEmpty || !app.whyMedia.isEmpty
  }

  /// X2 "Look at my why" → X4, pushed over the guide; the timer keeps running (it lives in the model). Nothing
  /// plays by itself there either.
  func lookAtWhy() {
    guard showsLookAtWhy else { return }
    destination = .why
  }

  /// The X4 pushed inside Get help (block 2's link, X2's "Look at my why"): its own store (its viewer must not share
  /// X1's cover), on the app's one importer, and its videos wait for ▶ too (SO-3: nothing autoplays in Get help).
  func makePushedWhyStore() -> WhyStore { WhyStore(app: app, autoplaysVideos: false) }

  /// Block 3 "Reach someone": the message to the partner, or "Add a partner" without one (X1-Home-Solo).
  var canPing: Bool { app.hasPartner }

  /// X5 entry: "Message Sam" (SO-4; was "SOS ping").
  var messageTitle: String { String(localized: "Message \(partnerName)") }

  /// The visible disclosure under "Message Sam" (SO-4): exactly what the partner's phone shows. The payload is
  /// unchanged (`PartnerService.sendSOSPing`: sender and time only).
  var messageDisclosure: String {
    String(localized: "\(partnerName) gets: “\(ownName) is having a hard moment.” Nothing else.")
  }

  /// The user's own name as the partner sees it.
  var ownName: String { app.account?.displayName ?? String(localized: "You") }

  /// Without a partner, block 3 offers "Add a partner": closes Get help and opens the Partner tab.
  func addPartner() {
    app.selectedTab = .partner
    close()
  }

  /// The module kind the helplines are ordered for (SO-5): the block's, M2's or M7's module; nil from Home and
  /// Settings (and a hand-off without a slot), so 143 comes first. Gambling puts SOS Spielsucht first.
  var helplineModule: ModuleKind? { origin.slot?.kind }

  /// The help is about a Gambling module (helpline order, Spielsperre note).
  var isGambling: Bool { helplineModule == .gambling }

  /// Block 3's helplines (was X6), always shown for every origin and every module (#13): the bundled catalog,
  /// decoded once per launch (`HelplineFile.bundled`), ordered for this entry.
  func makeHelplinesStore() -> HelplinesStore {
    HelplinesStore(links: app.env.links, module: helplineModule, file: HelplineFile.bundled)
  }

  /// Same from raw JSON (tests pass the checked-in file).
  func makeHelplinesStore(data: Data?) -> HelplinesStore {
    HelplinesStore(links: app.env.links, module: helplineModule, data: data)
  }

  // MARK: X2 "Get through the urge · 10 min"

  /// Block 1 "Get through the urge" → X2. Clears any answer left from an earlier round.
  func startGuide() {
    resetOutcome()
    app.startUrgeTimer()
    phase = .guide
  }

  /// X2 on screen: starts the urge timer if none is running (an X2-Resumed timer keeps its start).
  func guideAppeared() {
    if app.sosTimerStart == nil { app.startUrgeTimer() }
  }

  /// The 10-minute length (`AppModel.urgeTimerSeconds`) is an assumption; see there.
  func secondsRemaining(at date: Date) -> Int { app.urgeSecondsRemaining(at: date) }

  /// One prompt per 2 minutes (wireframes X2). The prompts promise nothing (App Review 1.4.1; no "will pass", no
  /// "already weaker", no "peak and pass"): they only invite noticing and breathing.
  func prompt(at date: Date) -> String {
    let elapsed = AppModel.urgeTimerSeconds - secondsRemaining(at: date)
    let index = min(Self.promptCount - 1, max(0, elapsed / 120))
    return Self.prompt(index)
  }

  static let promptCount = 5

  static func prompt(_ index: Int) -> String {
    switch index {
    case 0: String(localized: "Urges usually rise and fall. Notice where you feel it.")
    case 1: String(localized: "You don't have to act on it. Just watch it for a moment.")
    case 2: String(localized: "Breathe out slowly. Longer out than in.")
    case 3: String(localized: "Notice what the urge is doing now. You only need to watch it.")
    default: String(localized: "A few minutes left. Keep breathing slowly.")
    }
  }

  /// VoiceOver hears the minutes only, so the countdown is announced at most once a minute.
  func accessibilityRemaining(at date: Date) -> String {
    let minutes = (secondsRemaining(at: date) + 59) / 60
    return String(localized: "\(minutes) minutes left")
  }

  /// X2's visible "Stop", at any time (also the cover's close button while the guide runs). Like ending early it
  /// still asks the outcome (X3-Ask); nothing shames stopping.
  func stop() { finishGuide() }

  /// X2-Done "Continue" and "Stop" both lead to the outcome question (X3-Ask). The session stays pending on the
  /// device until it is answered or skipped (`AppModel.awaitUrgeOutcome`), so a kill on X3-Ask does not lose it.
  func finishGuide() {
    app.awaitUrgeOutcome()
    resetOutcome()
    phase = .outcome
  }

  /// The model dropped the guide or the pending outcome under this screen (a stale timer, or a stale X3-Ask counted
  /// as skipped, on a foreground): X2 would freeze at 10:00 and X3 would save the session twice, so X1 shows
  /// instead. `finishGuide` and the saves change the phase first, so they never land here.
  func urgeStateChanged() {
    switch phase {
    case .guide where app.sosTimerStart == nil: phase = .hub
    case .outcome where app.urgeOutcomePendingSince == nil: phase = .hub
    default: break
    }
  }

  // MARK: X3 "Did you get through it?"

  /// X3-Ask's optional "The urge now". Tapping the selected feeling again clears it.
  func setFeeling(_ value: UrgeFeeling?) {
    feeling = (value == feeling) ? nil : value
  }

  /// "Yes, I did" / "Not this time": saved on the device with the optional feeling (PR-4), then X3-Saved.
  func answer(outcome: UrgeOutcome) {
    save(outcome: outcome, feeling: feeling)
  }

  /// "Skip": the session still counts (ST-3), with no outcome and no feeling.
  func skip() {
    save(outcome: nil, feeling: nil)
  }

  private func save(outcome: UrgeOutcome?, feeling: UrgeFeeling?) {
    guard phase == .outcome else { return }
    app.saveUrge(outcome: outcome, feeling: feeling)
    savedOutcome = outcome
    self.feeling = nil
    phase = .saved
  }

  private func resetOutcome() {
    feeling = nil
    savedOutcome = nil
  }

  /// X3-Saved after "Not this time": a kind line, never shame copy. nil otherwise.
  var savedComfort: String? {
    savedOutcome == .notThisTime ? String(localized: "That's okay. Noticing it is a start.") : nil
  }

  /// X3-Saved: "You got through 7 of 9 urges this month." Until something was answered this month (only skips, or
  /// only records from before the yes / no outcome) it names the session count instead.
  var savedLine: String {
    let summary = app.urgeMonthSummary
    if summary.hasAnswers {
      return String(
        localized: "You got through \(summary.gotThrough) of \(summary.answered) urges this month.")
    }
    return String(localized: "Saved. You used the guide \(summary.sessions) times this month.")
  }

  /// X3-Saved "Urge still strong? Get help": back to X1 (block 0 included).
  func stillStrong() { backToHub() }

  /// X3 / X5 "Back to help": X1 again, the context card included.
  func backToHub() {
    resetOutcome()
    phase = .hub
  }

  // MARK: X5

  func ping() async {
    isPinging = true
    defer { isPinging = false }
    phase = .ping(await app.pingPartner())
  }

  /// X5-Sent / X5-Queued / X5-Throttled.
  var pingMessage: String {
    guard case .ping(let result) = phase else { return "" }
    switch result {
    case .sent:
      return String(localized: "\(partnerName) got: “\(ownName) is having a hard moment.”")
    case .queued:
      return String(
        localized: "You're offline. The message goes out when you're back online, if within 1 h.")
    case .failed:
      return String(localized: "The message didn't go out. Try again in a moment.")
    case .throttled(let retryAt):
      let last = retryAt.addingTimeInterval(-FakePartnerService.pingGapSeconds)
      return String(
        localized:
          """
          You messaged \(partnerName) at \(Fmt.time(last, app.calendar)). You can again at \
          \(Fmt.time(retryAt, app.calendar)).
          """
      )
    }
  }
}
