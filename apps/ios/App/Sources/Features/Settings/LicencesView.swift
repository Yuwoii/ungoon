import SwiftUI
import UngoonCore

struct LicencesView: View {
  @State private var store: LicencesStore

  init(store: LicencesStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      Group {
        Section {
          Text(store.codeLine)
        }
        Section {
          Text(store.pornLine)
          Text(store.gamblingLine)
        } header: {
          Text("Bundled website lists").foregroundStyle(.secondaryText)
        }
        Section {
          // The licence texts are legal wording in their original language: shown as they are, never translated.
          Text(verbatim: store.notice ?? store.missingText)
            .font(.footnote)
            .foregroundStyle(.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
        } header: {
          Text("Licence texts").foregroundStyle(.secondaryText)
        }
      }
      .hearthRows()
    }
    .hearthGround()
    .navigationTitle(Text("Licences"))
    .navigationBarTitleDisplayMode(.inline)
    .task { await store.load() }
  }
}

#if DEBUG
  #Preview("Licences") {
    NavigationStack { LicencesView(store: LicencesStore(app: PreviewData.model(.protected))) }
  }
#endif
