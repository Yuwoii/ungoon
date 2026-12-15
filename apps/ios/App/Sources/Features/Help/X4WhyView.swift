import SwiftUI
import UngoonCore

// X4 · My why (moved out of the old SOS flow file in Round 1 Step 3); Step 6 adds photos and videos: a media strip
// under each note (`WhyMediaStrip`), the Caption sheet and the full-screen viewer (`WhyMediaViewer`).

/// X4 · My why.
struct X4WhyView: View {
  @State private var store: WhyStore

  init(store: WhyStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      Group {
        if store.variant == .empty {
          Section {
            EmptyStateView(
              symbol: "heart.text.square",
              title: String(localized: "No why note yet."),
              message: String(localized: "A few words now help a lot later."),
              actionTitle: String(localized: "Write one"), action: { store.begin(.general) }
            )
            // Card-wide: the separator otherwise starts at the first text of the centred empty state.
            .fullWidthListSeparator()
            WhyMediaStrip(store: store, target: .general).fullWidthListSeparator()
          }
        } else {
          content
        }
        Section {
          EmptyView()
        } footer: {
          Text("\(AppBrand.name) never uploads your notes, photos or videos.").foregroundStyle(
            .secondaryText)
        }
      }
      .hearthRows()
    }
    .hearthGround()
    .navigationTitle(Text("Your why"))
    .toolbar {
      if store.editing == nil, !store.app.whyNote.isEmpty {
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
    .sheet(isPresented: isEditing) { WhyEditor(store: store).holdsPartnerConsent() }
    .sheet(item: $store.captionItem, onDismiss: store.cancelCaption) { _ in
      WhyMediaCaptionEditor(store: store).holdsPartnerConsent()
    }
    .fullScreenCover(item: $store.viewer, onDismiss: store.closeViewer) { _ in
      WhyMediaViewer(store: store).holdsPartnerConsent()
    }
    .privateContentShield()
  }

  @ViewBuilder private var content: some View {
    Section {
      if store.app.whyNote.isEmpty {
        Button {
          store.begin(.general)
        } label: {
          Text("Write your why")
        }
        // Card-wide: the separator otherwise starts at the text of the tile in the row below.
        .fullWidthListSeparator()
      } else {
        Text(verbatim: Fmt.quoted(store.app.whyNote)).font(.title3).fullWidthListSeparator()
      }
      WhyMediaStrip(store: store, target: .general).fullWidthListSeparator()
    }
    ForEach(store.moduleSections) { section in
      Section {
        if let text = section.text {
          Text(verbatim: Fmt.quoted(text))
          Button {
            store.begin(.module(section.slot))
          } label: {
            Text("Edit")
          }
          .accessibilityLabel(Text("Edit the note for \(section.name)"))
        } else {
          Button {
            store.begin(.module(section.slot))
          } label: {
            Text("Add a note for \(section.name)").frame(minHeight: 44)
          }
        }
        WhyMediaStrip(store: store, target: .module(section.slot))
      } header: {
        Text(verbatim: section.name).foregroundStyle(.secondaryText)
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
        Text("Never sent to \(AppBrand.name).").foregroundStyle(.secondaryText)
      }
    }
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
          TextField(text: $store.draft, prompt: Text("Your why").fieldPrompt(), axis: .vertical) {
            Text("Your why")
          }
          .lineLimit(6...14)
          // The Hearth input (§2.2: card fill, `Radius.m`); the system `.roundedBorder` was a pure-black box in dark.
          .hearthField()
          // wireframes O5/X4: the field reads "Your why. Never sent to Ungoon." (the text is in the normal iPhone
          // backup, PRD PR-2, so never "stays on this phone").
          .accessibilityLabel(Text("Your why. Never sent to \(AppBrand.name)."))
          Text("\(String(store.count))/\(String(AppModel.whyLimit))")
            .font(.caption.monospacedDigit())
            .foregroundStyle(store.isTooLong ? Color.errorText : Color.secondaryText)
            .frame(maxWidth: .infinity, alignment: .trailing)
          if store.isTooLong {
            Text("That's over 1,000 characters.").font(.footnote).foregroundStyle(Color.errorText)
          }
          Text("Never uploaded.").font(.footnote).foregroundStyle(.secondaryText)
        }
        .padding()
      }
      .hearthGround()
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
    .privateContentShield()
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
  #Preview("X4-Media") {
    NavigationStack { X4WhyView(store: PreviewData.whyStore(.media)) }
  }
  #Preview("X4-Importing") {
    NavigationStack { X4WhyView(store: PreviewData.whyStore(.importing)) }
  }
  #Preview("X4-ImportFailed") {
    NavigationStack { X4WhyView(store: PreviewData.whyStore(.importFailed)) }
  }
  #Preview("X4-Media · AX5") {
    NavigationStack { X4WhyView(store: PreviewData.whyStore(.media)) }
      .dynamicTypeSize(.accessibility5)
  }
  #Preview("X4-Media · dark") {
    NavigationStack { X4WhyView(store: PreviewData.whyStore(.media)) }
      .preferredColorScheme(.dark)
  }
  #Preview("X4-Edit") {
    WhyEditor(store: WhyStore(app: PreviewData.model(.whyFilled), editing: .general))
  }
#endif
