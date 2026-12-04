import SwiftUI
import UngoonCore

/// Phase 0 stand-in for SYS-Picker (wireframes §11). The fake selection model is `FakeSelection` (Model/).
struct FakeActivityPicker: View {
  @Binding var selection: PickerSelection
  @State private var fake: FakeSelection
  private let original: FakeSelection

  init(selection: Binding<PickerSelection>) {
    _selection = selection
    let decoded = FakeSelection(opaque: selection.wrappedValue.opaque)
    _fake = State(initialValue: decoded)
    original = decoded
  }

  var body: some View {
    List {
      Section {
        ForEach(FakeSelection.appNames, id: \.self) { name in
          row(\.apps, name)
        }
        Stepper(value: $fake.extraApps, in: 0...60) {
          Text("Simulated extra apps: \(String(fake.extraApps))")
        }
      } header: {
        Text("Apps (Simulator fake)")
      }
      Section {
        ForEach(FakeSelection.categoryNames, id: \.self) { name in
          row(\.categories, name)
        }
      } header: {
        Text("Categories")
      }
      Section {
        ForEach(FakeSelection.siteNames, id: \.self) { name in
          row(\.sites, name)
        }
      } header: {
        Text("Websites")
      }
    }
    .onChange(of: fake) { _, value in
      selection = PickerSelection(
        opaque: value.opaque, counts: value.counts, removed: value.removed(comparedTo: original))
    }
  }

  /// A checkmark row instead of a Toggle: no custom Binding needed, VoiceOver reads "selected".
  private func row(
    _ path: WritableKeyPath<FakeSelection, Set<String>>, _ name: String
  ) -> some View {
    let isOn = fake[keyPath: path].contains(name)
    return Button {
      if isOn { fake[keyPath: path].remove(name) } else { fake[keyPath: path].insert(name) }
    } label: {
      HStack {
        Text(verbatim: name)
        Spacer()
        if isOn { Image(systemName: "checkmark").foregroundStyle(.tint) }
      }
      .frame(minHeight: 44)
      .contentShape(Rectangle())
    }
    .foregroundStyle(.primary)
    .accessibilityAddTraits(isOn ? .isSelected : [])
  }
}
