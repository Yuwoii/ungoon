import SwiftUI
import UngoonCore

/// O6 for one module (FL-01b steps 8–9): applying + self-check, then protected or partial.
struct FirstProtectionApplyView: View {
  @State private var store: FirstProtectionApplyStore
  let onDone: () -> Void

  init(store: FirstProtectionApplyStore, onDone: @escaping () -> Void) {
    _store = State(initialValue: store)
    self.onDone = onDone
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) { content }
          .padding()
      }
      .hearthGround()
      .navigationTitle(Text(verbatim: store.name))
      .navigationBarTitleDisplayMode(.inline)
    }
    // Not while iOS is still applying: the result would have nowhere to show.
    .interactiveDismissDisabled(store.isApplying)
  }

  @ViewBuilder private var content: some View {
    switch store.phase {
    case .waiting, .applying:
      Text("Applying protection…").font(.title2.bold()).accessibilityAddTraits(.isHeader)
      LoadingRow(verb: String(localized: "Checking that iOS really put the shields in place."))
    case .protected:
      HeroSymbol(name: "checkmark.shield")
      Text("\(store.name) is protected.").font(.title2.bold()).accessibilityAddTraits(.isHeader)
      Text("Try opening one of its apps to see the shield.")
      PrimaryButton(title: String(localized: "Go to Home"), action: onDone)
    case .partial:
      StatusBanner(
        kind: .warning, title: String(localized: "\(store.name) isn't protected yet."),
        message: store.partialText)
      if store.canRetry {
        PrimaryButton(title: String(localized: "Try again")) { Task { await store.retry() } }
      }
      SecondaryButton(title: String(localized: "Go to Home"), action: onDone)
    case .rejected(let message):
      StatusBanner(kind: .error, title: message)
      SecondaryButton(title: String(localized: "Go to Home"), action: onDone)
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("O6-Single-Applying") {
    FirstProtectionApplyView(
      store: FirstProtectionApplyStore(
        app: PreviewData.model(.start), module: .withDefaults(.social), phase: .applying),
      onDone: {})
  }

  #Preview("O6-Single-Protected") {
    FirstProtectionApplyView(
      store: FirstProtectionApplyStore(
        app: PreviewData.model(.start), module: .withDefaults(.social), phase: .protected),
      onDone: {})
  }

  #Preview("O6-Single-Partial") {
    FirstProtectionApplyView(
      store: FirstProtectionApplyStore(
        app: PreviewData.model(.start), module: .withDefaults(.gaming),
        phase: .partial(.notProtected)),
      onDone: {})
  }
#endif
