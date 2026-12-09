import SwiftUI
import UngoonCore

/// T7 → Licences. The app has no third-party code, but it bundles third-party **website lists** (Step 7): the
/// MIT-licensed Sinfonietta / StevenBlack list and the official Swiss gambling blocklists (ESBK, Gespa; PF-29). Their
/// notices are in `blocker/LICENSES.md` in the app bundle and are shown here word for word (the MIT terms ask for
/// the notice in every copy).
@MainActor
@Observable
final class LicencesStore {
  let app: AppModel
  /// The notice file as bundled; nil when it could not be read.
  private(set) var notice: String?

  init(app: AppModel, bundle: Bundle = .main) {
    self.app = app
    notice = Self.notice(in: bundle)
  }

  /// Reads `blocker/LICENSES.md`; nil when the folder or the file is missing or empty.
  nonisolated static func notice(in bundle: Bundle) -> String? {
    guard let folder = BundledSafariBlockerLists.folder(in: bundle),
      let data = try? Data(contentsOf: folder.appending(path: fileName)),
      let raw = String(data: data, encoding: .utf8)
    else { return nil }
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    return text.isEmpty ? nil : text
  }

  nonisolated static let fileName = "LICENSES.md"

  var codeLine: String { String(localized: "\(AppBrand.name) contains no third-party code.") }

  var pornLine: String {
    String(localized: "Adult sites: Sinfonietta and StevenBlack/hosts, MIT License.")
  }

  /// PF-29: the attribution with the list's date ("Blocklists of ESBK and Gespa, Art. 86 BGS. List of 9 Dec 2026.").
  var gamblingLine: String {
    let source = String(localized: "Gambling sites: blocklists of ESBK and Gespa, Art. 86 BGS.")
    guard let info = app.safariBlocker.listInfo, info.version > 0 else { return source }
    let date = info.day.map { Fmt.day($0, app.calendar) } ?? info.date
    return source + " " + String(localized: "List of \(date).")
  }

  var missingText: String { String(localized: "The licence texts could not be read.") }

  func load() async { await app.safariBlocker.loadListInfo() }
}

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
