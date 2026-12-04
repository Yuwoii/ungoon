import SwiftUI
import UngoonCore

/// M3 · Target picker. Header + footer are {{APP}}'s; the list is Apple's FamilyActivityPicker (behind the build
/// flag) or the Phase 0 fake. Over the cap, Done is disabled and nothing is saved (MO-3).
struct M3TargetPickerView: View {
  @State private var store: TargetPickerStore
  let onCancel: () -> Void
  let onDone: (PickerSelection) -> Void

  init(
    store: TargetPickerStore, onCancel: @escaping () -> Void,
    onDone: @escaping (PickerSelection) -> Void
  ) {
    _store = State(initialValue: store)
    self.onCancel = onCancel
    self.onDone = onDone
  }

  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        pickerContent
          .frame(maxHeight: .infinity)
        // The footer scrolls when it is taller than its share of the sheet (largest type sizes), so the
        // over-cap reason is never truncated.
        FitOrScroll { footer.padding() }
          .background(.bar)
      }
      .navigationTitle(Text("Pick for \(store.moduleName)"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(action: onCancel) { Text("Cancel") }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button {
            onDone(store.selection)
          } label: {
            if store.removesTargets { Text("Continue") } else { Text("Done") }
          }
          .disabled(!store.canSave)
        }
      }
    }
  }

  @ViewBuilder private var pickerContent: some View {
    #if UNGOON_FAMILY_CONTROLS
      FamilyActivityPickerHost(selection: $store.selection)
    #else
      FakeActivityPicker(selection: $store.selection)
    #endif
  }

  private var footer: some View {
    VStack(alignment: .leading, spacing: 8) {
      ReflowRow {
        Text(store.countLine)
      } trailing: {
        Text(store.capLine).monospacedDigit()
      }
      .font(.subheadline)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text("\(store.countLine). \(store.capLine) items"))
      switch store.variant {
      case .picking:
        Text("Tip: a category counts as one.")
          .font(.footnote)
          .foregroundStyle(.secondary)
      case .nearCap:
        StatusBanner(
          kind: .warning,
          title: String(localized: "\(store.capLine). iOS may stop shielding past the limit."),
          message: String(localized: "Pick a whole category instead of single apps."))
      case .overCap:
        StatusBanner(
          kind: .error,
          title: String(localized: "Remove \(String(store.overCapExcess)) to save."),
          message: String(localized: "iOS can only shield about 50 items of each kind per module."))
      }
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("M3-Picking") {
    M3TargetPickerView(
      store: TargetPickerStore(
        moduleName: "Gaming",
        targets: ShieldTargetSet(
          opaque: Data(), counts: TargetCounts(applications: 6, categories: 1))
      ),
      onCancel: {}, onDone: { _ in })
  }

  #Preview("M3-NearCap") {
    M3TargetPickerView(
      store: TargetPickerStore(
        moduleName: "Social", targets: ShieldTargetSet(counts: TargetCounts(applications: 43))),
      onCancel: {}, onDone: { _ in })
  }

  #Preview("M3-OverCap") {
    M3TargetPickerView(
      store: TargetPickerStore(
        moduleName: "Social", targets: ShieldTargetSet(counts: TargetCounts(applications: 54))),
      onCancel: {}, onDone: { _ in })
  }
#endif
