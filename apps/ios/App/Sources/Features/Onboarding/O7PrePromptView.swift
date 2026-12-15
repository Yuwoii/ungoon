import SwiftUI
import UngoonCore

/// O7 · Notification pre-prompt (half sheet). One reason line before SYS-Notif (ON-7); once per trigger. Exactly one
/// button, "Continue"; no close or cancel control. Swiping the sheet down returns without the system prompt
/// (05 User Flows Q13).
struct O7PrePromptView: View {
  @State private var store: PrePromptStore
  @Environment(\.dismiss) private var dismiss
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  init(store: PrePromptStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    // Half sheet at standard sizes; at accessibility sizes the reason and the button need the full height.
    // Either way the content scrolls when it doesn't fit, so "Continue" stays reachable.
    FitOrScroll { content.padding() }
      // Fill the sheet, then paint the Hearth ground: the system sheet is white / black, not Oat / #1E1916 (§2.2).
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .hearthGround()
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
      ForEach(store.actions, id: \.self) { title in
        PrimaryButton(title: title) {
          Task {
            await store.continueTapped()
            dismiss()
          }
        }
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

  #Preview("O7-Partner-Supporter") {
    O7PrePromptView(
      store: PrePromptStore(trigger: .supporter, app: PreviewData.model(.supporter)))
  }

  #Preview("O7-Squad") {
    O7PrePromptView(
      store: PrePromptStore(trigger: .squad, app: PreviewData.model(.protected)))
  }

  #Preview("O7-Allowance") {
    O7PrePromptView(
      store: PrePromptStore(trigger: .allowance, app: PreviewData.model(.protected)))
  }
#endif
