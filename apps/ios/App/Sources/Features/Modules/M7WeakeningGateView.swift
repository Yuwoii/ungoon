import SwiftUI
import UngoonCore

/// M7 · Weakening gate (sheet). Wait texts are static ("Ready at 14:05"); only the button state follows the clock.
struct M7WeakeningGateView: View {
  @State private var store: WeakeningGateStore
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.isInsideGetHelp) private var isInsideGetHelp

  init(store: WeakeningGateStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          Text(store.request.summary)
            .font(.title3.bold())
            .accessibilityAddTraits(.isHeader)
          content
          // SO-1: Get help at the bottom of every state (`.prominent` on M7-Denied); X1 opens with block 0
          // "Lower the level" for this module (LV-11). Not when M7 was reached from inside Get help (X1 → M2 → M7).
          if let style = store.getHelpStyle, !isInsideGetHelp {
            GetHelpButton(style: style) {
              store.openHelp()
              dismiss()
            }
          }
          if let error = store.errorText {
            StatusBanner(kind: .error, title: error)
          }
        }
        .padding()
      }
      .hearthGround()
      .navigationTitle(Text("Make \(store.name) less strict"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button {
            dismiss()
          } label: {
            Text("Close")
          }
        }
      }
      .onChange(of: store.phase) { _, phase in
        if phase == .done { dismiss() }
      }
    }
    .task { store.start() }
    // X1 from M7 "Ask {partner}": Get help closed and asks here (LV-11).
    .onChange(of: store.app.gateAskRequest) { _, _ in Task { await store.takeAskFromHelp() } }
    .onChange(of: scenePhase) { _, phase in
      // LV-4: the Commit cooldown paused while Ungoon was in the background; it resumes here.
      if phase == .active { store.sceneBecameActive() }
    }
  }

  @ViewBuilder private var content: some View {
    switch store.phase {
    case .nudge(let readyAt):
      Text("Take a breath first.")
      waitLine { Text("Ready at \(Fmt.time(readyAt, store.app.calendar)).") }
        .foregroundStyle(.secondaryText)
      confirmButton
      SecondaryButton(title: String(localized: "Keep it as it is")) { dismiss() }

    case .commit(let readyAt):
      waitLine { Text("Wait: ready at \(Fmt.time(readyAt, store.app.calendar)).") }
      VStack(alignment: .leading, spacing: 4) {
        Text("Why? (at least \(String(RuleConstants.commitReasonMinimumCharacters)) characters)")
          .font(.headline)
        // `fieldPrompt()`: the system placeholder grey was 1.7:1 on the field; `hearthField()` is the Hearth box.
        TextField(
          text: $store.reason, prompt: Text("A few honest words").fieldPrompt(), axis: .vertical
        ) {
          Text("Reason")
        }
        .lineLimit(3...6)
        .hearthField()
        // The whole box starts typing, not only the text lines inside the padding.
        .fieldTapTarget()
        // Explicit: with a prompt, the field's own label closure is not what VoiceOver reads.
        .accessibilityLabel(Text("Reason"))
        // The reason is in the normal iPhone backup (PRD PR-2): "never sent", never "stays on this phone".
        .accessibilityHint(Text("Never sent to \(AppBrand.name)."))
        // Same pattern as CommitReasonView: colour is never the only signal, and small orange text is under 4.5:1
        // on the Hearth ground and cards (NFR-8). A symbol marks the threshold; the text stays secondary.
        HStack(spacing: 4) {
          Image(systemName: store.isReasonValid ? "checkmark.circle" : "xmark.circle")
            .accessibilityHidden(true)
          Text(
            "\(String(store.reasonCount))/\(String(RuleConstants.commitReasonMinimumCharacters))+"
          )
          .monospacedDigit()
        }
        .font(.caption)
        .foregroundStyle(.secondaryText)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .ignore)
        // wireframes S6/M7: read as "8 of 15 characters".
        .accessibilityLabel(
          Text("\(store.reasonCount) of \(RuleConstants.commitReasonMinimumCharacters) characters"))
      }
      confirmButton

    case .lockdownChoice(let canAsk, let delayUntil):
      if canAsk {
        PrimaryButton(
          title: String(localized: "Ask \(store.partnerName)"), isLoading: store.isWorking
        ) {
          Task { await store.askPartner() }
        }
        Text("\(store.partnerName) approves or denies.").font(.footnote).foregroundStyle(
          .secondaryText)
      }
      SecondaryButton(title: String(localized: "Wait 24 hours")) {
        Task { await store.waitInstead() }
      }
      Group {
        if canAsk {
          Text(
            "Applies at \(Fmt.dayTime(delayUntil, store.app.calendar)). You can cancel. \(store.partnerName) is told."
          )
        } else {
          Text("Applies at \(Fmt.dayTime(delayUntil, store.app.calendar)). You can cancel.")
        }
      }
      .font(.footnote)
      .foregroundStyle(.secondaryText)

    case .lockActive(let until):
      // A calendar line, never a lock glyph (feedback #9).
      LockPeriodLine(until: until, calendar: store.app.calendar, showsTime: true)
        .font(.headline)
      // Every weakening is locked, not only the level (removing a site, deleting the module).
      Text("Nothing can be made less strict until then. Making it stricter still works.")
      Text("Struggling right now?").font(.headline)

    case .sent(_, let at):
      LoadingRow(
        verb: String(
          localized: "Asked \(store.partnerName) at \(Fmt.time(at, store.app.calendar))."))
      Text("\(store.name) stays at \(store.currentLevelName) until they answer.")
      if let checkedAt = store.checkedAt {
        Text("Checked \(Fmt.time(checkedAt, store.app.calendar)).")
          .font(.footnote)
          .foregroundStyle(.secondaryText)
      }
      PrimaryButton(title: String(localized: "Check for an answer"), isLoading: store.isWorking) {
        Task { await store.checkAnswer() }
      }
      SecondaryButton(title: String(localized: "Withdraw request")) {
        Task { await store.withdraw() }
      }
      SecondaryButton(title: String(localized: "Wait 24 hours instead")) {
        Task { await store.waitInstead() }
      }

    case .denied:
      Text("\(store.partnerName) said no. \(store.name) stays at \(store.currentLevelName).")
      SecondaryButton(title: String(localized: "Wait 24 hours instead")) {
        Task { await store.waitInstead() }
      }

    case .expired:
      Text("No answer from \(store.partnerName) within 24 h. Nothing changed.")
      PrimaryButton(title: String(localized: "Ask again"), isLoading: store.isWorking) {
        Task { await store.askAgain() }
      }
      SecondaryButton(title: String(localized: "Wait 24 hours")) {
        Task { await store.waitInstead() }
      }

    case .scheduled:
      if let pending = store.pendingStore {
        M8PendingChangeContent(store: pending)
      }
      PrimaryButton(title: String(localized: "OK")) { dismiss() }

    case .done:
      EmptyView()

    case .rejected(let message):
      StatusBanner(kind: .info, title: message)
    }
  }

  /// The static "ready at" text while the pause / cooldown runs, "Ready now." once it is over.
  private func waitLine(@ViewBuilder waiting: @escaping () -> Text) -> some View {
    TimelineView(.periodic(from: .now, by: 1)) { _ in
      if store.isReady(at: store.app.now) {
        Text("Ready now.")
      } else {
        waiting()
      }
    }
  }

  private var confirmButton: some View {
    TimelineView(.periodic(from: .now, by: 1)) { _ in
      let now = store.app.now
      PrimaryButton(title: store.confirmTitle(at: now), isEnabled: store.canConfirm(at: now)) {
        Task { await store.confirm() }
      }
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("M7-Nudge") {
    let model = PreviewData.model(.protected)
    M7WeakeningGateView(store: PreviewData.gateStore(model, slot: .social, to: nil, openCap: 20))
  }

  #Preview("M7-Commit") {
    let model = PreviewData.model(.protected)
    M7WeakeningGateView(store: PreviewData.gateStore(model, slot: .gaming, to: .nudge))
  }

  #Preview("M7-Commit-Ready") {
    let model = PreviewData.model(.protected)
    let store = PreviewData.gateStore(model, slot: .gaming, to: .nudge)
    store.start()
    store.phase = .commit(readyAt: model.now)
    store.reason = "Trying a lighter setup this week."
    return M7WeakeningGateView(store: store)
  }

  #Preview("M7-LockdownChoice") {
    let model = PreviewData.model(.protected)
    M7WeakeningGateView(store: PreviewData.gateStore(model, slot: .porn, to: .commit))
  }

  #Preview("M7-LockActive") {
    let model = PreviewData.model(.protected)
    M7WeakeningGateView(store: PreviewData.gateStore(model, slot: .gambling, to: .commit))
  }

  #Preview("M7-LockActive · dark") {
    let model = PreviewData.model(.protected)
    M7WeakeningGateView(store: PreviewData.gateStore(model, slot: .gambling, to: .commit))
      .preferredColorScheme(.dark)
  }

  #Preview("M7-LockActive · AX5") {
    let model = PreviewData.model(.protected)
    M7WeakeningGateView(store: PreviewData.gateStore(model, slot: .gambling, to: .commit))
      .dynamicTypeSize(.accessibility5)
  }

  #Preview("M7-Sent") {
    let model = PreviewData.model(.protected)
    let store = PreviewData.gateStore(model, slot: .porn, to: .commit)
    store.phase = .sent(requestID: UUID(), at: model.now)
    return M7WeakeningGateView(store: store)
  }

  #Preview("M7-Denied") {
    let model = PreviewData.model(.protected)
    let store = PreviewData.gateStore(model, slot: .porn, to: .commit)
    store.phase = .denied
    return M7WeakeningGateView(store: store)
  }

  #Preview("M7-Expired") {
    let model = PreviewData.model(.protected)
    let store = PreviewData.gateStore(model, slot: .porn, to: .commit)
    store.phase = .expired
    return M7WeakeningGateView(store: store)
  }
#endif
