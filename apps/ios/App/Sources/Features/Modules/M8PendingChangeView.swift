import SwiftUI
import UngoonCore

/// M8 · Pending change (pushed from M2-PendingChange "View ›").
struct M8PendingChangeView: View {
  @State private var store: PendingChangeStore

  init(store: PendingChangeStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    ScrollView {
      M8PendingChangeContent(store: store)
        .padding()
    }
    .hearthGround()
    .navigationTitle(Text("Pending change"))
    .navigationBarTitleDisplayMode(.inline)
  }
}

/// Shared body: also shown inside M7 right after "Wait 24 hours".
struct M8PendingChangeContent: View {
  let store: PendingChangeStore

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      switch store.variant {
      case .waiting, .replaced:
        if store.variant == .replaced {
          StatusBanner(
            kind: .warning,
            title: String(localized: "A new change replaced the old one. The 24 h started again."))
        }
        Text(store.changeLine).font(.title3.bold())
        Text(store.appliesText)
        if let change = store.change {
          CountdownText(until: change.appliesAt) { store.app.now }
            .foregroundStyle(.secondaryText)
        }
        if let told = store.partnerToldLine { Text(told).foregroundStyle(.secondaryText) }
        PrimaryButton(title: String(localized: "Cancel change")) {
          Task { await store.cancel() }
        }
        Text("Starting a new change restarts the 24 hours.")
          .font(.footnote)
          .foregroundStyle(.secondaryText)
      case .applied:
        StatusBanner(
          kind: .success,
          title: String(localized: "\(store.name) is now at \(store.appliedLevelName)."))
        if let name = store.app.partnerName {
          Text("\(name) was told. Your streak carries on.")
        } else {
          Text("Your streak carries on.")
        }
      case .cancelled:
        StatusBanner(
          kind: .success,
          title: String(localized: "Change cancelled. \(store.name) stays as it is."))
      case .none:
        Text("No change is pending.").foregroundStyle(.secondaryText)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("M8-Waiting") {
    let model = PreviewData.model(.pendingChange)
    NavigationStack { M8PendingChangeView(store: PendingChangeStore(app: model, slot: .porn)) }
  }

  #Preview("M8-Applied") {
    let model = PreviewData.model(.pendingApplied)
    NavigationStack { M8PendingChangeView(store: PendingChangeStore(app: model, slot: .porn)) }
  }

  #Preview("M8-Cancelled") {
    let model = PreviewData.model(.pendingChange)
    let store = PendingChangeStore(app: model, slot: .porn)
    store.didCancel = true
    return NavigationStack { M8PendingChangeView(store: store) }
  }

  #Preview("M8-Replaced") {
    let model = PreviewData.model(.pendingChange)
    NavigationStack {
      M8PendingChangeView(store: PendingChangeStore(app: model, slot: .porn, replaced: true))
    }
  }
#endif
