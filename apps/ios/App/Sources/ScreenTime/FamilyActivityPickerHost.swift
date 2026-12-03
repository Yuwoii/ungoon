// Real SYS-Picker wrapper (MO-2). Compiled ONLY with UNGOON_FAMILY_CONTROLS (project.screentime.yml, PHASE 1).
// FamilyActivitySelectionCoding lives in Extensions/Shared (also compiled into the extensions).
// The selection is encoded on the device and stored opaquely in Module.targets; it never leaves the phone (D7).
#if UNGOON_FAMILY_CONTROLS
  import FamilyControls
  import Foundation
  import SwiftUI
  import UngoonCore

  struct FamilyActivityPickerHost: View {
    @Binding var selection: PickerSelection
    @State private var activity: FamilyActivitySelection
    private let original: FamilyActivitySelection

    init(selection: Binding<PickerSelection>) {
      _selection = selection
      let decoded = FamilyActivitySelectionCoding.decode(selection.wrappedValue.opaque)
      _activity = State(initialValue: decoded)
      original = decoded
    }

    var body: some View {
      FamilyActivityPicker(selection: $activity)
        .onChange(of: activity) { _, value in
          selection = PickerSelection(
            opaque: FamilyActivitySelectionCoding.encode(value),
            counts: FamilyActivitySelectionCoding.counts(value),
            removed: FamilyActivitySelectionCoding.removed(from: original, to: value))
        }
    }
  }
#endif
