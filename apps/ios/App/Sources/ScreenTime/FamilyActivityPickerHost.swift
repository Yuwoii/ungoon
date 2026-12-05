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
    /// M3-Picking, Porn variant (Porn and Gambling only): drawn by iOS inside the system picker
    /// (`FamilyActivityPicker(headerText:footerText:selection:)`, iOS 16+, checked in Apple's documentation
    /// 2026-12-05). nil keeps the picker exactly as before.
    let headerText: String?
    @State private var activity: FamilyActivitySelection
    private let original: FamilyActivitySelection

    init(selection: Binding<PickerSelection>, headerText: String? = nil) {
      _selection = selection
      self.headerText = headerText
      let decoded = FamilyActivitySelectionCoding.decode(selection.wrappedValue.opaque)
      _activity = State(initialValue: decoded)
      original = decoded
    }

    var body: some View {
      FamilyActivityPicker(headerText: headerText, footerText: nil, selection: $activity)
        .onChange(of: activity) { _, value in
          selection = PickerSelection(
            opaque: FamilyActivitySelectionCoding.encode(value),
            counts: FamilyActivitySelectionCoding.counts(value),
            removed: FamilyActivitySelectionCoding.removed(from: original, to: value))
        }
    }
  }
#endif
