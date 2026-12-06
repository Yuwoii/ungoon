import SwiftUI
import UngoonCore

/// M3 · Target picker. Header + footer are {{APP}}'s; the list is Apple's FamilyActivityPicker (behind the build
/// flag) or the Phase 0 fake. Over the cap, Done is disabled and nothing is saved (MO-3).
struct M3TargetPickerView: View {
  @State private var store: TargetPickerStore
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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
      // The module's name alone: between "Cancel" and "Done" a longer title was cut ("Auswahl für Glüc…").
      .navigationTitle(Text(verbatim: store.moduleName))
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
      FamilyActivityPickerHost(selection: $store.selection, headerText: store.pickerHeader)
    #else
      FakeActivityPicker(selection: $store.selection, headerText: store.pickerHeader)
    #endif
  }

  private var footer: some View {
    VStack(alignment: .leading, spacing: 8) {
      switch store.variant {
      case .picking:
        VStack(alignment: .leading, spacing: 4) {
          Text(store.countLine)
          Text(store.mostOfOneKindLine).monospacedDigit()
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        // Not at accessibility sizes: the pinned bar then covered about 40 % of the screen.
        if !dynamicTypeSize.isAccessibilitySize {
          Text("Tip: a category counts as one.")
            .font(.footnote)
            .foregroundStyle(.secondaryText)
        }
      case .nearCap:
        StatusBanner(
          kind: .warning,
          title: store.nearCapTitle,
          message: String(localized: "Pick a whole category instead of single apps."))
      case .overCap:
        StatusBanner(kind: .error, title: store.overCapTitle, message: TargetText.capRule)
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

  #Preview("M3-Picking · Porn") {
    M3TargetPickerView(
      store: TargetPickerStore(
        moduleName: "Porn", kind: .porn, webFilter: .defaultSetting(for: .porn),
        targets: ShieldTargetSet(opaque: Data(), counts: TargetCounts(applications: 2))),
      onCancel: {}, onDone: { _ in })
  }

  #Preview("M3-Picking · Gambling") {
    M3TargetPickerView(
      store: TargetPickerStore(
        moduleName: "Gambling", kind: .gambling, webFilter: .defaultSetting(for: .gambling),
        targets: ShieldTargetSet(opaque: Data(), counts: TargetCounts(applications: 2))),
      onCancel: {}, onDone: { _ in })
  }

  #Preview("M3-Picking · Porn · dark") {
    M3TargetPickerView(
      store: TargetPickerStore(
        moduleName: "Porn", kind: .porn, webFilter: .defaultSetting(for: .porn),
        targets: ShieldTargetSet(opaque: Data(), counts: TargetCounts(applications: 2))),
      onCancel: {}, onDone: { _ in }
    )
    .preferredColorScheme(.dark)
  }

  #Preview("M3-Picking · Gambling · AX5") {
    M3TargetPickerView(
      store: TargetPickerStore(
        moduleName: "Gambling", kind: .gambling, webFilter: .defaultSetting(for: .gambling),
        targets: ShieldTargetSet(opaque: Data(), counts: TargetCounts(applications: 2))),
      onCancel: {}, onDone: { _ in }
    )
    .dynamicTypeSize(.accessibility5)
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
