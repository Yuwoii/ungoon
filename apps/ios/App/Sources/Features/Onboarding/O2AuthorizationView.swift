import SwiftUI
import UngoonCore

/// O2 · Screen Time request (+ O2-Fake in Phase 0). `onFinished` gets the final authorisation (approved or denied);
/// "Continue without blocking" reports `.denied`.
struct O2AuthorizationView: View {
  @State private var store: AuthorizationStore
  let onFinished: (ScreenTimeAuthorization) -> Void

  init(store: AuthorizationStore, onFinished: @escaping (ScreenTimeAuthorization) -> Void) {
    _store = State(initialValue: store)
    self.onFinished = onFinished
  }

  var body: some View {
    // Scrolls when the content is taller than the screen or sheet (largest type sizes); centred otherwise.
    FitOrScroll { content.padding() }
      .accessibilityElement(children: .contain)
      .task {
        if store.phase == .idle { await store.start() }
      }
      .onChange(of: store.phase) { _, phase in
        if phase == .approved { onFinished(.approved) }
        if phase == .denied { onFinished(.denied) }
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
          .foregroundStyle(.secondary)
        Spacer()
      case .fake:
        fakeContent
      case .error:
        StatusBanner(
          kind: .error, title: String(localized: "Couldn't turn on Screen Time access"),
          message: store.errorText)
        Spacer()
        PrimaryButton(title: String(localized: "Try again")) { Task { await store.start() } }
        SecondaryButton(title: String(localized: "Continue without blocking")) {
          onFinished(.denied)
        }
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
        .foregroundStyle(.secondary)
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
        .foregroundStyle(.secondary)
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("O2-Requesting") {
    O2AuthorizationView(
      store: AuthorizationStore(app: PreviewData.model(.fresh), phase: .requesting),
      onFinished: { _ in })
  }

  #Preview("O2-Error") {
    O2AuthorizationView(
      store: AuthorizationStore(app: PreviewData.model(.fresh), phase: .error(.restricted)),
      onFinished: { _ in })
  }

  #Preview("O2-Fake") {
    O2AuthorizationView(
      store: AuthorizationStore(app: PreviewData.model(.fresh), phase: .fake), onFinished: { _ in })
  }
#endif
