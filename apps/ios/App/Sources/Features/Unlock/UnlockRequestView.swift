import SwiftUI
import UngoonCore

/// S8 · Unlock request composer (06 Wireframes S8-Compose, -Sending, -LimitReached, -Offline, -Error). Pushed inside
/// X1. No free-text field (PR-2). Once sent, the same screen shows S9 for the request.
struct UnlockRequestView: View {
  @State private var store: UnlockRequestStore
  @Environment(\.dismiss) private var dismiss
  @ScaledMetric(relativeTo: .body) private var chipMinWidth: CGFloat = 120

  init(store: UnlockRequestStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    if store.phase == .sent, let status = store.status {
      UnlockStatusView(store: status)
    } else {
      composer
    }
  }

  private var composer: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        switch store.phase {
        case .compose:
          compose
        case .sending:
          VStack(spacing: 12) {
            ProgressView()
            Text("Sending…")
          }
          .frame(maxWidth: .infinity)
          .accessibilityElement(children: .combine)
        case .limitReached:
          if let title = store.limitTitle {
            StatusBanner(kind: .warning, title: title, message: store.limitDetail)
          }
          GetHelpButton(style: .prominent) { dismiss() }
        case .offline:
          StatusBanner(kind: .error, title: store.offlineTitle, message: store.offlineDetail)
          GetHelpButton(style: .prominent) { dismiss() }
          SecondaryButton(title: String(localized: "Try again")) { Task { await store.send() } }
        case .error:
          StatusBanner(kind: .error, title: store.errorTitle)
          PrimaryButton(title: String(localized: "Try again")) { Task { await store.send() } }
          GetHelpButton(style: .link) { dismiss() }
        case .sent:
          EmptyView()
        }
      }
      .padding()
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .hearthGround()
    .navigationTitle(Text(verbatim: store.title))
    .navigationBarTitleDisplayMode(.inline)
    .navigationBarBackButtonHidden(true)
    .toolbar {
      ToolbarItem(placement: .cancellationAction) {
        Button { dismiss() } label: { Text(verbatim: store.dismissTitle) }
          .disabled(store.phase == .sending)
      }
    }
  }

  // MARK: S8-Compose

  @ViewBuilder private var compose: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(verbatim: store.durationQuestion)
        .font(.headline)
        .accessibilityAddTraits(.isHeader)
      Picker(
        selection: Binding(get: { store.minutes }, set: { store.selectMinutes($0) })
      ) {
        ForEach(store.durations, id: \.self) { value in
          Text(verbatim: store.durationLabel(value))
            .accessibilityLabel(Text(verbatim: store.durationAccessibilityLabel(value)))
            .tag(value)
        }
      } label: {
        Text(verbatim: store.durationQuestion)
      }
      .pickerStyle(.segmented)
    }
    .hearthCard()

    VStack(alignment: .leading, spacing: 12) {
      Text("Reason (optional)")
        .font(.headline)
        .accessibilityAddTraits(.isHeader)
      LazyVGrid(
        columns: [GridItem(.adaptive(minimum: chipMinWidth))], alignment: .leading, spacing: 8
      ) {
        ForEach(store.reasons, id: \.self) { reason in
          reasonChip(reason)
        }
      }
    }
    .hearthCard()

    VStack(alignment: .leading, spacing: 4) {
      Text(verbatim: store.previewText)
      Text(verbatim: store.previewNote).foregroundStyle(.secondaryText)
    }
    .fixedSize(horizontal: false, vertical: true)
    .accessibilityElement(children: .combine)
    .hearthCard()

    PrimaryButton(title: String(localized: "Send"), isEnabled: store.canSend) {
      Task { await store.send() }
    }
  }

  private func reasonChip(_ reason: UnlockPresetReason) -> some View {
    let isSelected = store.isSelected(reason)
    return Button {
      store.toggleReason(reason)
    } label: {
      HStack(spacing: 4) {
        if isSelected { Image(systemName: "checkmark").accessibilityHidden(true) }
        Text(verbatim: UnlockRequestStore.reasonTitle(reason))
      }
      .fontWeight(isSelected ? .semibold : .regular)
      .foregroundStyle(isSelected ? Color.brand(.brandPrimary) : Color.bodyText)
      .frame(maxWidth: .infinity, minHeight: 44)
    }
    .buttonStyle(.bordered)
    .buttonBorderShape(.roundedRectangle(radius: Radius.s))
    .tint(isSelected ? Color.brand(.surfaceTint) : Color.secondaryText)
    .accessibilityLabel(Text(verbatim: UnlockRequestStore.reasonTitle(reason)))
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityInputLabels([Text(verbatim: UnlockRequestStore.reasonTitle(reason))])
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("S8-Compose") {
    NavigationStack { UnlockRequestView(store: PreviewData.unlockRequestStore(.compose)) }
  }
  #Preview("S8-Compose · reason picked") {
    NavigationStack { UnlockRequestView(store: PreviewData.unlockRequestStore(.composeWithReason)) }
  }
  #Preview("S8-Sending") {
    NavigationStack { UnlockRequestView(store: PreviewData.unlockRequestStore(.sending)) }
  }
  #Preview("S8-LimitReached") {
    NavigationStack { UnlockRequestView(store: PreviewData.unlockRequestStore(.limitGap)) }
  }
  #Preview("S8-LimitReached · 6 in 24 h") {
    NavigationStack { UnlockRequestView(store: PreviewData.unlockRequestStore(.limitDaily)) }
  }
  #Preview("S8-Offline") {
    NavigationStack { UnlockRequestView(store: PreviewData.unlockRequestStore(.offline)) }
  }
  #Preview("S8-Error") {
    NavigationStack { UnlockRequestView(store: PreviewData.unlockRequestStore(.error)) }
  }
#endif
