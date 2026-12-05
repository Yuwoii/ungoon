import SwiftUI
import UngoonCore

// X4 · My why, unchanged, moved out of the old SOS flow file (Round 1 Step 3); Step 6 adds photos and videos.

/// X4 · My why.
struct X4WhyView: View {
  @State private var store: WhyStore

  init(store: WhyStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      switch store.variant {
      case .empty:
        EmptyStateView(
          symbol: "heart.text.square",
          title: String(localized: "No why note yet."),
          message: String(localized: "A few words now help a lot later."),
          actionTitle: String(localized: "Write one"), action: { store.begin(.general) })
      case .view:
        Section {
          if store.app.whyNote.isEmpty {
            Button {
              store.begin(.general)
            } label: {
              Text("Write your why")
            }
          } else {
            Text(verbatim: "“\(store.app.whyNote)”").font(.title3)
          }
        }
        ForEach(store.moduleNotes) { note in
          Section {
            Text(verbatim: "“\(note.text)”")
            Button {
              store.begin(.module(note.slot))
            } label: {
              Text("Edit")
            }
            .accessibilityLabel(Text("Edit the note for \(note.name)"))
          } header: {
            Text(verbatim: note.name)
          }
        }
        if !store.modulesWithoutNote.isEmpty {
          Section {
            ForEach(store.modulesWithoutNote) { module in
              Button {
                store.begin(.module(module.id))
              } label: {
                Text("Add a note for \(ModuleText.name(module))").frame(minHeight: 44)
              }
            }
          } footer: {
            Text("Stays on this phone.")
          }
        }
      case .edit:
        EmptyView()
      }
    }
    .navigationTitle(Text("Your why"))
    .toolbar {
      if store.variant == .view, !store.app.whyNote.isEmpty {
        ToolbarItem(placement: .primaryAction) {
          Button {
            store.begin(.general)
          } label: {
            Text("Edit")
          }
          .accessibilityLabel(Text("Edit your why"))
        }
      }
    }
    .sheet(isPresented: isEditing) { WhyEditor(store: store) }
  }

  private var isEditing: Binding<Bool> {
    Binding(get: { store.editing != nil }, set: { if !$0 { store.cancel() } })
  }
}

/// X4-Edit.
struct WhyEditor: View {
  @Bindable var store: WhyStore

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 8) {
          TextField(text: $store.draft, axis: .vertical) { Text("Your why") }
            .lineLimit(6...14)
            .textFieldStyle(.roundedBorder)
            .accessibilityHint(Text("Never uploaded."))
          Text("\(String(store.count))/\(String(AppModel.whyLimit))")
            .font(.caption.monospacedDigit())
            .foregroundStyle(store.isTooLong ? Color.red : Color.secondary)
            .frame(maxWidth: .infinity, alignment: .trailing)
          if store.isTooLong {
            Text("That's over 1,000 characters.").font(.footnote).foregroundStyle(.red)
          }
          Text("Never uploaded.").font(.footnote).foregroundStyle(.secondary)
        }
        .padding()
      }
      .navigationTitle(Text(store.editTitle))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(action: store.cancel) { Text("Cancel") }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(action: store.save) { Text("Save") }
            .disabled(store.isTooLong)
        }
      }
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("X4-Empty") {
    NavigationStack { X4WhyView(store: WhyStore(app: PreviewData.model(.protected))) }
  }
  #Preview("X4-View") {
    NavigationStack { X4WhyView(store: WhyStore(app: PreviewData.model(.whyFilled))) }
  }
  #Preview("X4-Edit") {
    WhyEditor(store: WhyStore(app: PreviewData.model(.whyFilled), editing: .general))
  }
#endif
