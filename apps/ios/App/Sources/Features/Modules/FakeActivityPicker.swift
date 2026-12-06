import SwiftUI
import UngoonCore

/// Phase 0 stand-in for SYS-Picker (wireframes §11). The fake selection model is `FakeSelection` (Model/).
/// `headerText` mirrors the real picker's `headerText` (M3-Picking, Porn variant): a plain line above the lists.
struct FakeActivityPicker: View {
  @Binding var selection: PickerSelection
  let headerText: String?
  @State private var fake: FakeSelection
  private let original: FakeSelection

  init(selection: Binding<PickerSelection>, headerText: String? = nil) {
    _selection = selection
    self.headerText = headerText
    let decoded = FakeSelection(opaque: selection.wrappedValue.opaque)
    _fake = State(initialValue: decoded)
    original = decoded
  }

  var body: some View {
    List {
      if let headerText {
        Section {
          Text(headerText)
            .font(.subheadline)
            .foregroundStyle(.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      Section {
        ForEach(FakeSelection.appNames, id: \.self) { name in
          row(\.apps, name)
        }
        Stepper(value: $fake.extraApps, in: 0...60) {
          Text("Simulated extra apps: \(String(fake.extraApps))")
        }
      } header: {
        Text("Apps (Simulator fake)").foregroundStyle(.secondaryText)
      }
      Section {
        ForEach(FakeSelection.categoryNames, id: \.self) { name in
          row(\.categories, name)
        }
      } header: {
        Text("Categories").foregroundStyle(.secondaryText)
      }
      Section {
        ForEach(FakeSelection.siteNames, id: \.self) { name in
          row(\.sites, name)
        }
      } header: {
        Text("Websites").foregroundStyle(.secondaryText)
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
