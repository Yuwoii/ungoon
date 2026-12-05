import SwiftUI
import UngoonCore

/// S6 · Commit wait + reason (pushed inside X1). S6-Cooling → S6-Entry / S6-TooShort → S6-Done / S6-AllowanceUsed.
/// The wait counts only while Ungoon is in front: scene changes go to the store's intents (LV-4).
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
    .navigationTitle(Text(verbatim: store.title))
    .navigationBarTitleDisplayMode(.inline)
    .navigationBarBackButtonHidden(isDone)
    .toolbar {
      ToolbarItem(placement: .cancellationAction) {
        if isDone {
          Button(action: store.close) { Text("Close") }
        }
      }
    }
    .task { store.appear() }
    // Back, closing Get help, or a newer hand-off replacing the cover: the wait stops counting (LV-4). It resumes
    // when S6 is shown again ("Start the wait" on X1). AppModel also pauses every wait on background.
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

  // MARK: S6-Cooling / S6-Entry / S6-TooShort

  private var waitAndReason: some View {
    TimelineView(.periodic(from: .now, by: 1)) { _ in
      let now = store.app.now
      let isWaitOver = store.isWaitOver(at: now)
      let minutesLeft = store.wholeMinutesLeft(at: now)
      VStack(alignment: .leading, spacing: 20) {
        if isWaitOver {
          entry(now: now)
        } else {
          cooling(now: now)
        }
      }
      // VoiceOver (wireframes S6): the remaining whole minutes when they change, at most once a minute, then once
      // when the wait is over.
      .onChange(of: minutesLeft) { _, minutes in
        if minutes > 0 {
          AccessibilityNotification.Announcement(store.minutesLeftAnnouncement(minutes: minutes)).post()
        }
      }
      .onChange(of: isWaitOver) { _, over in
        if over { AccessibilityNotification.Announcement(store.waitOverAnnouncement).post() }
      }
    }
  }

  @ViewBuilder private func cooling(now: Date) -> some View {
    let left = store.remainingSeconds(at: now)
    Text("Wait first.").font(.title2.bold())
    Text(verbatim: Fmt.clock(seconds: left))
      .font(.system(size: clockSize, weight: .light, design: .rounded).monospacedDigit())
      .lineLimit(1)
      .minimumScaleFactor(0.5)
      .frame(maxWidth: .infinity)
      // VoiceOver hears whole minutes only (announced at most once a minute, wireframes S6).
      .accessibilityLabel(Text(Fmt.duration(seconds: ((left + 59) / 60) * 60)))
    Text(store.readyAtText(at: now))
    Text(
      "The wait only counts while \(AppBrand.name) is open. Away for more than 10 min, it starts again."
    )
    .foregroundStyle(.secondary)
    PrimaryButton(title: String(localized: "Write your reason"), isEnabled: false) {}
  }

  @ViewBuilder private func entry(now: Date) -> some View {
    Text("Why open it now?").font(.title2.bold())
    TextField(
      text: $store.reason, prompt: Text("One sentence, for you"), axis: .vertical
    ) {
      Text("Your reason")
    }
    .lineLimit(3...6)
    .textFieldStyle(.roundedBorder)
    .focused($isFieldFocused)
    // S6-TooShort only once the user has finished typing (focus left), never on the first keystroke.
    .onChange(of: isFieldFocused) { _, focused in
      if focused { store.reasonFieldFocused() } else { store.reasonFieldLostFocus() }
    }
    .accessibilityLabel(Text("Your reason, at least 15 characters. Stays on this phone."))
    HStack {
      Text("Only you see this.").foregroundStyle(.secondary)
      Spacer()
      // Colour is never the only signal (and red footnote text is under 4.5:1): a symbol shows the 15-character
      // threshold, the text stays secondary.
      HStack(spacing: 4) {
        Image(systemName: store.isReasonLongEnough ? "checkmark.circle" : "xmark.circle")
          .accessibilityHidden(true)
        Text(verbatim: store.counterText).monospacedDigit()
      }
      .foregroundStyle(.secondary)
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
    if store.isAllowanceUsed {
      Text(
        "Today's minutes are used: this is a 5-minute extension, and today won't be a clean day."
      )
      .font(.footnote)
      .foregroundStyle(.secondary)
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
