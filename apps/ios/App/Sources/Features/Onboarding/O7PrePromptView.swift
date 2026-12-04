import SwiftUI
import UngoonCore

/// O7 · Notification pre-prompt (half sheet). One reason line before SYS-Notif (ON-7); once per trigger.
struct O7PrePromptView: View {
  @State private var store: PrePromptStore
  @Environment(\.dismiss) private var dismiss
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  init(store: PrePromptStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    // Half sheet at standard sizes; at accessibility sizes the reason and both buttons need the full height.
    // Either way the content scrolls when it doesn't fit, so "Turn on" and "Not now" stay reachable.
    FitOrScroll { content.padding() }
      .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium])
  }

  private var content: some View {
    VStack(alignment: .leading, spacing: 16) {
      Image(systemName: "bell.badge")
        .font(.largeTitle)
        .foregroundStyle(.tint)
        .accessibilityHidden(true)
      Text(store.title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
      Text(store.message)
      PrimaryButton(title: String(localized: "Turn on")) {
        Task {
          await store.turnOn()
          dismiss()
        }
      }
      Button {
        dismiss()
      } label: {
        // 48, not 44: iOS draws a half sheet at about 0.96 scale (measured 2026-12-05: a 44 pt label is 42.2 pt
        // on screen), so the label needs the margin to stay at least 44 pt tall where it is touched.
        Text("Not now").frame(maxWidth: .infinity, minHeight: 48).tapTarget()
      }
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("O7-Pairing") {
    O7PrePromptView(
      store: PrePromptStore(trigger: .pairing, app: PreviewData.model(.protected)))
  }

  #Preview("O7-Partner") {
    O7PrePromptView(
      store: PrePromptStore(trigger: .partner, app: PreviewData.model(.partnerFor)))
  }

  #Preview("O7-Allowance") {
    O7PrePromptView(
      store: PrePromptStore(trigger: .allowance, app: PreviewData.model(.protected)))
  }

  #Preview("O7-ShieldHandoff") {
    O7PrePromptView(
      store: PrePromptStore(trigger: .shieldHandoff, app: PreviewData.model(.protected)))
  }
#endif
