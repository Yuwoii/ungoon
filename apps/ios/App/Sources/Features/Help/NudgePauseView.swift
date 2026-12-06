import SwiftUI
import UngoonCore

/// S10 · Nudge pause (pushed inside X1). S10-Breathing → S10-Ready → S10-Done. Reuses X2's breathing guide; with
/// Reduce Motion the circle becomes text. The countdown ticks every second (wireframes §2 CountdownText).
struct NudgePauseView: View {
  @State private var store: NudgePauseStore
  @Environment(\.dismiss) private var dismiss

  init(store: NudgePauseStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    ScrollView {
      VStack(spacing: 24) {
        switch store.phase {
        case .pausing, .opening:
          pause
        case .done:
          done
        case .capReached:
          StatusBanner(
            kind: .info, title: String(localized: "No opens left today."),
            message: String(localized: "It resets at midnight."))
          SecondaryButton(title: String(localized: "Back")) { dismiss() }
        }
      }
      .padding()
      .frame(maxWidth: .infinity)
    }
    .hearthGround()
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
  }

  private var isDone: Bool {
    if case .done = store.phase { return true }
    return false
  }

  // MARK: S10-Breathing / S10-Ready

  private var pause: some View {
    TimelineView(.periodic(from: .now, by: 1)) { context in
      let now = store.app.now
      let isOver = store.isPauseOver(at: now)
      VStack(spacing: 24) {
        if isOver {
          VStack(spacing: 8) {
            Text("Still want it?").font(.title2.bold())
            Text("That's fine. It's your call.").foregroundStyle(.secondaryText)
          }
          .multilineTextAlignment(.center)
          .accessibilityElement(children: .combine)
          .accessibilityAddTraits(.isHeader)
        } else {
          BreathingGuide(date: context.date)
            .accessibilityHidden(true)
          Text(verbatim: "\(store.secondsLeft(at: now)) s")
            .font(.title3.monospacedDigit())
            .accessibilityLabel(Text("Breathe in, breathe out"))
        }
        if let error = store.errorText {
          StatusBanner(kind: .error, title: error)
        }
        VStack(spacing: 8) {
          PrimaryButton(
            title: store.openButtonTitle, isEnabled: store.canOpen(at: now),
            isLoading: store.phase == .opening
          ) {
            Task { await store.open() }
          }
          .accessibilityLabel(Text(store.openButtonAccessibilityLabel))
          .accessibilityInputLabels([Text(store.openButtonTitle)])
          Text(store.opensLeftText)
            .font(.footnote)
            .foregroundStyle(.secondaryText)
        }
        Button(action: store.close) {
          Text("Not now").frame(minHeight: 44)
        }
      }
      // S10-Breathing → S10-Ready: told once, so VoiceOver users need not poll the dimmed button.
      .onChange(of: isOver) { _, over in
        if over { AccessibilityNotification.Announcement(store.pauseOverAnnouncement).post() }
      }
    }
  }

  // MARK: S10-Done

  @ViewBuilder private var done: some View {
    if let title = store.doneTitle {
      StatusBanner(kind: .success, title: title, message: store.doneText)
    }
    PrimaryButton(title: String(localized: "Done"), action: store.close)
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("S10-Breathing") {
    NavigationStack { NudgePauseView(store: PreviewData.nudgePauseStore(.breathing)) }
  }
  #Preview("S10-Ready") {
    NavigationStack { NudgePauseView(store: PreviewData.nudgePauseStore(.ready)) }
  }
  #Preview("S10-Done") {
    NavigationStack { NudgePauseView(store: PreviewData.nudgePauseStore(.done)) }
  }
#endif
