import SwiftUI
import UngoonCore

/// K6 · Squad settings: K6-Default (Share my streak; Let my squad see my weekly answer; what is shared; Report;
/// Leave), K6-ConfirmLeave, K6-ConfirmLeaveOwner. Each switch reads its full sentence and state (VoiceOver).
struct K6SquadSettingsView: View {
  @State private var store: SquadSettingsStore
  @Environment(\.dismiss) private var dismiss

  init(store: SquadSettingsStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      Group { content }
        .hearthRows()
    }
    .hearthGround()
    .navigationTitle(Text("Squad settings"))
    .task { await store.appear() }
    .onChange(of: store.phase) { _, phase in
      if phase == .left { dismiss() }
    }
  }

  @ViewBuilder private var content: some View {
    switch store.phase {
    case .settings, .left:
      if let error = store.errorText {
        Section { StatusBanner(kind: .error, title: error) }
      }
      Section {
        Toggle(isOn: shareStreakBinding) {
          Text("Share my streak")
        }
        .frame(minHeight: 44)
        .disabled(store.shareStreak == nil || store.squad.isWorking)
        Toggle(isOn: shareAnswerBinding) {
          Text(
            "Let my squad see my weekly answer. A Rough answer shows on the squad screen and sends them one notification that evening."
          )
        }
        .frame(minHeight: 44)
        .disabled(store.shareAnswer == nil || store.squad.isWorking)
      }
      Section {
        DisclosureGroup {
          SquadSharedDataList(title: nil)
            .padding(.vertical, 4)
        } label: {
          Text("What your squad sees").frame(minHeight: 44, alignment: .leading)
        }
      }
      Section {
        if store.reportURL != nil {
          Button {
            Task { await store.report() }
          } label: {
            Text("Report a problem").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
          }
        }
        Button(role: .destructive, action: store.askLeave) {
          Text("Leave the squad")
            .foregroundStyle(Color.errorText)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
      }
    case .confirmLeave:
      Section {
        VStack(alignment: .leading, spacing: 12) {
          Text(verbatim: store.leaveTitle).font(.headline).accessibilityAddTraits(.isHeader)
          Text(verbatim: store.leaveMessage)
          if let error = store.errorText { StatusBanner(kind: .error, title: error) }
          PrimaryButton(title: String(localized: "Leave"), isLoading: store.squad.isWorking, role: .destructive) {
            Task { await store.confirmLeave() }
          }
          SecondaryButton(title: String(localized: "Cancel"), action: store.cancelLeave)
        }
        .padding(.vertical, 4)
      }
    }
  }

  /// Unknown switches show the server default and stay disabled until read (never a guessed write).
  private var shareStreakBinding: Binding<Bool> {
    Binding(
      get: { store.shareStreak ?? true },
      set: { value in Task { await store.setShareStreak(value) } })
  }

  private var shareAnswerBinding: Binding<Bool> {
    Binding(
      get: { store.shareAnswer ?? false },
      set: { value in Task { await store.setShareAnswer(value) } })
  }
}

#if DEBUG
  #Preview("K6-Default") {
    NavigationStack {
      K6SquadSettingsView(store: SquadSettingsStore(squad: PreviewData.squadStore(.active)))
    }
  }
  #Preview("K6-ConfirmLeave") {
    let squad = PreviewData.squadStore(.active)
    return NavigationStack {
      K6SquadSettingsView(store: SquadSettingsStore(squad: squad, phase: .confirmLeave))
    }
  }
  #Preview("K6-ConfirmLeaveOwner") {
    NavigationStack {
      K6SquadSettingsView(
        store: SquadSettingsStore(squad: PreviewData.squadStore(.forming), phase: .confirmLeave))
    }
  }
#endif
