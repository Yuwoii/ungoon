import SwiftUI
import UngoonCore

/// O2 · Screen Time request (+ O2-Fake in Phase 0), shown only inside the FL-01b gate's sheet (never at first
/// launch, ON-1). The answer reaches the gate through `AuthorizationStore.onSettled`; O2-Error's second button is
/// "Back to Home".
struct O2AuthorizationView: View {
  @State private var store: AuthorizationStore
  let onBackToHome: () -> Void

  init(store: AuthorizationStore, onBackToHome: @escaping () -> Void) {
    _store = State(initialValue: store)
    self.onBackToHome = onBackToHome
  }

  var body: some View {
    // Scrolls when the content is taller than the screen or sheet (largest type sizes); centred otherwise.
    FitOrScroll { content.padding() }
      // Fill the sheet, then paint the Hearth ground (the gate sheet is otherwise system white / black, §2.2).
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .hearthGround()
      .accessibilityElement(children: .contain)
      .task {
        if store.phase == .idle { await store.start() }
      }
  }

  private var content: some View {
    VStack(spacing: 20) {
      switch store.phase {
      case .idle, .requesting:
        Spacer()
        ProgressView()
        Text("Waiting for Apple's prompt…").font(.headline)
        Text("Approve with Face ID or your passcode to turn on blocking.")
          .multilineTextAlignment(.center)
          .foregroundStyle(.secondaryText)
        Spacer()
      case .fake:
        fakeContent
      case .error:
        StatusBanner(
          kind: .error, title: String(localized: "Couldn't turn on Screen Time access"),
          message: store.errorText)
        Spacer()
        PrimaryButton(title: String(localized: "Try again")) { Task { await store.start() } }
        SecondaryButton(title: String(localized: "Back to Home"), action: onBackToHome)
      case .denied, .approved:
        ProgressView()
      }
    }
  }

  /// O2-Fake: compiled into every build, but reachable only when the adapter is the fake (no build flag).
  private var fakeContent: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(verbatim: "DEBUG · FakeScreenTimeAdapter")
        .font(.caption.monospaced())
        .foregroundStyle(.secondaryText)
      Text("This build has no Family Controls. Pick what Apple “answers”:")
      PrimaryButton(title: String(localized: "Approve")) {
        Task { await store.fakeAnswer(.approve) }
      }
      SecondaryButton(title: String(localized: "Deny")) { Task { await store.fakeAnswer(.deny) } }
      SecondaryButton(title: String(localized: "Throw: restricted")) {
        Task { await store.fakeAnswer(.restricted) }
      }
      SecondaryButton(title: String(localized: "Throw: network")) {
        Task { await store.fakeAnswer(.network) }
      }
      Text("Shown only when the build flag UNGOON_FAMILY_CONTROLS is off.")
        .font(.footnote)
        .foregroundStyle(.secondaryText)
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("O2-Requesting") {
    O2AuthorizationView(
      store: AuthorizationStore(app: PreviewData.model(.start), phase: .requesting),
      onBackToHome: {})
  }

  #Preview("O2-Error") {
    O2AuthorizationView(
      store: AuthorizationStore(app: PreviewData.model(.start), phase: .error(.restricted)),
      onBackToHome: {})
  }

  #Preview("O2-Fake") {
    O2AuthorizationView(
      store: AuthorizationStore(app: PreviewData.model(.start), phase: .fake), onBackToHome: {})
  }
#endif
