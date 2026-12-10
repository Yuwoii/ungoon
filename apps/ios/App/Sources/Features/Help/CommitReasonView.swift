import SwiftUI
import UngoonCore

/// S6 · Commit wait + reason (pushed inside X1). S6-Cooling / S6-Cooling-Ready → S6-Entry / S6-TooShort → S6-Done /
/// S6-AllowanceUsed. The reason field is editable while the wait runs (issue 11 §3); the open button works once
/// both are done. The wait counts only while Ungoon is in front: scene changes go to the store's intents (LV-4).
struct CommitReasonView: View {
  @State private var store: CommitReasonStore
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.dismiss) private var dismiss
  @FocusState private var isFieldFocused: Bool
  /// The countdown follows Dynamic Type (56 pt at the default size).
  @ScaledMetric(relativeTo: .largeTitle) private var clockSize: CGFloat = 56

  init(store: CommitReasonStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        switch store.phase {
        case .waiting, .opening:
          waitAndReason
        case .done:
          done
        }
      }
      .padding()
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .hearthGround()
    // A tap anywhere outside the field ends typing (S6-TooShort shows once the field is left): on the whole scroll
    // area, also the empty part under the content, not only on the content block.
    .contentShape(Rectangle())
    .onTapGesture { isFieldFocused = false }
    // Dragging the page pulls the keyboard down, so "Open for 10 min" is never stuck under it.
    .scrollDismissesKeyboard(.interactively)
    .navigationTitle(Text(verbatim: store.title))
    .navigationBarTitleDisplayMode(.inline)
    .navigationBarBackButtonHidden(isDone)
    .toolbar {
      ToolbarItem(placement: .cancellationAction) {
        if isDone {
          Button(action: store.close) { Text("Close") }
        }
      }
      // The field is multi-line, so Return can't end typing: the keyboard gets its own "Done".
      ToolbarItemGroup(placement: .keyboard) {
        Spacer()
        Button {
          isFieldFocused = false
        } label: {
          Text("Done")
        }
      }
    }
    .task { store.appear() }
    // Back, closing Get help, or a newer hand-off replacing the cover: the wait stops counting (LV-4). It resumes
    // when S6 is shown again ("Start 30 sec wait" on X1). AppModel also pauses every wait on background.
    .onDisappear { store.sceneBecameInactive() }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active {
        store.sceneBecameActive()
      } else {
        store.sceneBecameInactive()
      }
    }
  }

  private var isDone: Bool {
    if case .done = store.phase { return true }
    return false
  }

  // MARK: S6-Cooling / S6-Cooling-Ready / S6-Entry / S6-TooShort

  private var waitAndReason: some View {
    TimelineView(.periodic(from: .now, by: 1)) { _ in
      let now = store.app.now
      let isWaitOver = store.isWaitOver(at: now)
      let minutesLeft = store.wholeMinutesLeft(at: now)
      VStack(alignment: .leading, spacing: 20) {
        // The countdown sits above the field and goes away when the wait ends. The field keeps its place in the
        // view tree, so it keeps focus and text when that happens.
        if !isWaitOver { cooling(now: now) }
        entry(now: now)
      }
      // VoiceOver (wireframes S6): the remaining whole minutes when they change, at most once a minute, then once
      // when the wait is over.
      .onChange(of: minutesLeft) { _, minutes in
        if minutes > 0 {
          AccessibilityNotification.Announcement(store.minutesLeftAnnouncement(minutes: minutes))
            .post()
        }
      }
      .onChange(of: isWaitOver) { _, over in
        if over { AccessibilityNotification.Announcement(store.waitOverAnnouncement).post() }
      }
    }
  }

  @ViewBuilder private func cooling(now: Date) -> some View {
    let left = store.remainingSeconds(at: now)
    Text("Write your reason while you wait.").font(.title2.bold())
      .accessibilityAddTraits(.isHeader)
    Text(verbatim: Fmt.clock(seconds: left))
      .font(.system(size: clockSize, weight: .light, design: .rounded).monospacedDigit())
      .lineLimit(1)
      .minimumScaleFactor(0.5)
      .frame(maxWidth: .infinity)
      // The label is what the screen shows ("27 sec", not "1 min"); only the announcements are once a minute.
      .accessibilityLabel(Text(store.countdownAccessibilityText(secondsLeft: left)))
    Text(store.readyAtText(at: now))
    Text(
      "The wait only counts while \(AppBrand.name) is open. Away for more than 10 min, it starts again."
    )
    .foregroundStyle(.secondaryText)
  }

  @ViewBuilder private func entry(now: Date) -> some View {
    // One screen title: during the wait it is the line above the countdown.
    Text("Why open it now?").font(store.isWaitOver(at: now) ? .title2.bold() : .headline)
      .accessibilityAddTraits(.isHeader)
    TextField(
      text: $store.reason, prompt: Text("One sentence, for you").fieldPrompt(), axis: .vertical
    ) {
      Text("Your reason")
    }
    .lineLimit(3...6)
    // The Hearth input (§2.2: card fill, `Radius.m`); the system `.roundedBorder` was a pure-black box in dark.
    .hearthField()
    .focused($isFieldFocused)
    // The whole box starts typing, not only the text lines inside the padding (own focus binding, so not
    // `fieldTapTarget()`).
    .contentShape(Rectangle())
    // Simultaneous: a tap inside the text still reaches the field (cursor placement, selection).
    .simultaneousGesture(TapGesture().onEnded { isFieldFocused = true })
    // S6-TooShort only once the user has finished typing (focus left), never on the first keystroke.
    .onChange(of: isFieldFocused) { _, focused in
      if focused { store.reasonFieldFocused() } else { store.reasonFieldLostFocus() }
    }
    // Return ends typing (one sentence; a multi-line field would only add a line break).
    .onChange(of: store.reason) { _, _ in
      if store.takeReturnKey() { isFieldFocused = false }
    }
    .accessibilityLabel(
      Text("Your reason, at least 15 characters. Never sent to \(AppBrand.name)."))
    // Side by side while both fit; the counter under the hint otherwise (it broke into "31/15" and "+" at AX5).
    ReflowRow {
      Text("Only you see this.").foregroundStyle(.secondaryText)
    } trailing: {
      // Colour is never the only signal (and red footnote text is under 4.5:1): a symbol shows the 15-character
      // threshold, the text stays secondary.
      HStack(spacing: 4) {
        Image(systemName: store.isReasonLongEnough ? "checkmark.circle" : "xmark.circle")
          .accessibilityHidden(true)
        Text(verbatim: store.counterText).monospacedDigit().lineLimit(1).fixedSize()
      }
      .foregroundStyle(.secondaryText)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(store.counterAccessibilityText))
    }
    .font(.footnote)
    if let tooShort = store.tooShortText {
      StatusBanner(kind: .error, title: tooShort)
    }
    if let error = store.errorText {
      StatusBanner(kind: .error, title: error)
    }
    PrimaryButton(
      title: store.openButtonTitle, isEnabled: store.canSubmit(at: now),
      isLoading: store.phase == .opening
    ) {
      Task { await store.submit() }
    }
    .accessibilityLabel(Text(store.openButtonAccessibilityLabel))
    .accessibilityInputLabels([Text(store.openButtonTitle)])
    if let hint = store.openHint(at: now) {
      Text(hint).font(.footnote).foregroundStyle(.secondaryText)
    }
    if store.isAllowanceUsed {
      Text(
        "Today's minutes are used: this is a 5-minute extension, and today won't be a clean day."
      )
      .font(.footnote)
      .foregroundStyle(.secondaryText)
    }
  }

  // MARK: S6-Done / S6-AllowanceUsed

  @ViewBuilder private var done: some View {
    if let title = store.doneTitle {
      StatusBanner(
        kind: .success, title: title,
        message: [store.doneNote, store.doneText].compactMap { $0 }.joined(separator: " "))
    }
    PrimaryButton(title: String(localized: "Done"), action: store.close)
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("S6-Cooling") {
    NavigationStack { CommitReasonView(store: PreviewData.commitReasonStore(.cooling)) }
  }
  #Preview("S6-Cooling-Typing") {
    NavigationStack { CommitReasonView(store: PreviewData.commitReasonStore(.coolingTyping)) }
  }
  #Preview("S6-Cooling-Ready") {
    NavigationStack { CommitReasonView(store: PreviewData.commitReasonStore(.coolingReady)) }
  }
  #Preview("S6-Cooling-TooShort") {
    NavigationStack { CommitReasonView(store: PreviewData.commitReasonStore(.coolingTooShort)) }
  }
  #Preview("S6-Entry") {
    NavigationStack { CommitReasonView(store: PreviewData.commitReasonStore(.entry)) }
  }
  #Preview("S6-TooShort") {
    NavigationStack { CommitReasonView(store: PreviewData.commitReasonStore(.tooShort)) }
  }
  #Preview("S6-Done") {
    NavigationStack { CommitReasonView(store: PreviewData.commitReasonStore(.done)) }
  }
  #Preview("S6-AllowanceUsed") {
    NavigationStack { CommitReasonView(store: PreviewData.commitReasonStore(.allowanceUsed)) }
  }
#endif
