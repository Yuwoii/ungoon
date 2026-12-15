import SwiftUI
import UngoonCore

/// P10-Ask · "Show your module kinds to {partner}?" (PA-8). Two buttons of the same style and size, none pre-selected,
/// and no close button: swiping the sheet away is "no answer", which shows nothing.
struct ModuleKindsAskView: View {
  @State private var store: ModuleKindsAskStore
  /// The sheet may close; an invite or a partner-back request goes on from here.
  let onAnswered: () -> Void

  init(store: ModuleKindsAskStore, onAnswered: @escaping () -> Void) {
    _store = State(initialValue: store)
    self.onAnswered = onAnswered
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text(store.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
        if let line = store.updateLine { Text(line) }
        list
        Text(store.meaning)
        Text(store.withoutIt)
        if let line = store.pastLine { Text(line) }
        if let error = store.errorText { StatusBanner(kind: .error, title: error) }
        SecondaryButton(title: String(localized: "Show module kinds"), isEnabled: !store.isSaving) {
          Task { await store.show() }
        }
        SecondaryButton(title: String(localized: "Don't show kinds"), isEnabled: !store.isSaving) {
          Task { await store.dontShow() }
        }
        if store.isSaving { LoadingRow(verb: String(localized: "Saving…")) }
      }
      .fixedSize(horizontal: false, vertical: true)
      .padding()
      .padding(.top, 12)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .hearthGround()
    .hearthTypography()
    .presentationDragIndicator(.visible)
    // While the answer is on its way the sheet stays: closing it would leave the choice unknown.
    .interactiveDismissDisabled(store.isSaving)
    .onAppear { store.appeared() }
    .onChange(of: store.isAnswered) { _, answered in
      if answered { onAnswered() }
    }
  }

  @ViewBuilder private var list: some View {
    if store.rows.isEmpty {
      Text(store.emptyListText).foregroundStyle(.secondaryText)
    } else {
      VStack(alignment: .leading, spacing: 8) {
        Text(store.listLead).font(.headline)
        ForEach(store.rows) { row in
          ReflowRow {
            Text(row.name)
          } trailing: {
            if let level = row.level { LevelBadge(level: level) }
          }
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: store.spokenList))
    }
  }
}

/// P10-NewKind · "Show “Gaming” to {partner} too?" (PA-8 rule 4). No close button and no swipe; unanswered, it comes
/// back at the next app open.
struct NewModuleKindView: View {
  @State private var store: NewModuleKindStore
  let onAnswered: () -> Void

  init(store: NewModuleKindStore, onAnswered: @escaping () -> Void) {
    _store = State(initialValue: store)
    self.onAnswered = onAnswered
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text(store.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
        Text(store.message)
        Text(store.stopMeaning)
        SecondaryButton(title: String(localized: "Show")) {
          store.show()
          onAnswered()
        }
        SecondaryButton(title: String(localized: "Stop showing kinds")) {
          store.stop()
          onAnswered()
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      .padding()
      .padding(.top, 12)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .hearthGround()
    .hearthTypography()
    .interactiveDismissDisabled()
  }
}

/// P10 over the whole app (root sheet): once after the update, or for a new kind.
struct PartnerConsentPromptView: View {
  let model: AppModel
  let prompt: PartnerConsentPrompt

  var body: some View {
    Group {
      switch prompt {
      case .existingPair:
        ModuleKindsAskView(store: ModuleKindsAskStore(app: model, context: .afterUpdate), onAnswered: close)
      case .newKinds(let kinds):
        NewModuleKindView(store: NewModuleKindStore(app: model, kinds: kinds), onAnswered: close)
      }
    }
    .onAppear { model.partnerConsentPromptAppeared() }
  }

  private func close() { model.partnerConsentPrompt = nil }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("P10-Ask") {
    ModuleKindsAskView(
      store: ModuleKindsAskStore(app: PreviewData.model(.protected), context: .invite)) {}
  }

  #Preview("P10-Ask · no module") {
    ModuleKindsAskView(
      store: ModuleKindsAskStore(app: PreviewData.model(.supporter), context: .askBack(name: "Jo"))) {}
  }

  #Preview("P10-Ask · after the update") {
    PartnerConsentPromptView(model: PreviewData.model(.partnerFor), prompt: .existingPair)
  }

  #Preview("P10-Ask · after the update · AX5") {
    PartnerConsentPromptView(model: PreviewData.model(.partnerFor), prompt: .existingPair)
      .dynamicTypeSize(.accessibility5)
  }

  #Preview("P10-NewKind") {
    PartnerConsentPromptView(model: PreviewData.model(.partnerFor), prompt: .newKinds([.gaming, .porn]))
  }
#endif
