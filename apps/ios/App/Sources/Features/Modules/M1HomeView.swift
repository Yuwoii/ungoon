import SwiftUI
import UngoonCore

/// M1 · Home: SOS first (NFR-8), status banner, modules (failing first), partner card.
struct M1HomeView: View {
  @State private var store: HomeStore

  init(store: HomeStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      Section {
        // Full row width: the touch area is the same as the accessibility frame (the whole row).
        SOSButton(fullWidth: true, action: store.openSOS)
          .listRowSeparator(.hidden)
        banner
      }
      if let card = store.unpairedCard {
        Section {
          UnpairedCard(card: card) {
            Task { await store.dismissUnpairedCard() }
          }
        }
      }
      if store.variant == .empty {
        Section {
          EmptyStateView(
            symbol: "shield",
            title: String(localized: "Nothing is protected yet."),
            message: String(localized: "Pick a vice to start with."),
            actionTitle: String(localized: "Add a module"),
            action: { store.isAddPresented = true })
        }
      } else {
        Section {
          ForEach(store.rows) { row in
            NavigationLink {
              M2ModuleDetailView(store: ModuleDetailStore(app: store.app, slot: row.id))
            } label: {
              ModuleRow(row: row)
            }
          }
        }
      }
      Section {
        if store.variant == .noAccess {
          NavigationLink {
            X4WhyView(store: WhyStore(app: store.app))
          } label: {
            Text("Your why")
          }
        }
        ReflowRow {
          Text(store.partnerLine)
        } trailing: {
          if let hint = store.partnerHint {
            Text(hint).font(.caption).foregroundStyle(.secondary)
          }
        }
        .accessibilityElement(children: .combine)
      }
    }
    .navigationTitle(Text(verbatim: AppBrand.name))
    .toolbar {
      if store.variant != .noAccess {
        ToolbarItem(placement: .primaryAction) {
          Button {
            store.isAddPresented = true
          } label: {
            Image(systemName: "plus")
          }
          .accessibilityLabel(Text("Add module"))
        }
      }
    }
    .task { await store.load() }
    .navigationDestination(item: $store.handoffDetail) { item in
      M2ModuleDetailView(store: ModuleDetailStore(app: store.app, slot: item.slot))
    }
    .sheet(isPresented: $store.isAddPresented) {
      AddModuleSheet(store: AddModuleStore(app: store.app))
    }
    .sheet(item: $store.repickItem) { item in
      let module = store.app.modules[item.slot] ?? .withDefaults(item.slot)
      M3TargetPickerView(
        store: TargetPickerStore(moduleName: ModuleText.name(module), targets: module.targets),
        onCancel: { store.repickItem = nil },
        onDone: { selection in Task { await store.saveRepick(selection) } })
    }
    .sheet(isPresented: $store.isAuthorizationPresented) {
      O2AuthorizationView(
        store: AuthorizationStore(app: store.app),
        onFinished: { _ in
          store.isAuthorizationPresented = false
          Task { await store.app.refresh() }
        })
    }
  }

  @ViewBuilder private var banner: some View {
    switch store.variant {
    case .repaired:
      StatusBanner(
        kind: .success,
        title: String(
          localized:
            "Protection repaired: \(store.bannerModuleName)'s shield was missing and is back on."),
        actionTitle: String(localized: "Dismiss"), action: store.dismissRepairBanner)
    case .notProtected:
      StatusBanner(
        kind: .error,
        title: String(localized: "\(store.bannerModuleName) isn't protected."),
        message: String(localized: "iOS didn't apply its shield."))
      NavigationLink {
        T5ProtectionStatusView(store: ProtectionStatusStore(app: store.app))
      } label: {
        Text("Fix")
      }
    case .needsRepick:
      StatusBanner(
        kind: .warning,
        title: String(
          localized: "\(store.bannerModuleName)'s picks stopped working (iOS changed them)."),
        message: String(localized: "Re-pick to keep it protected."),
        actionTitle: String(localized: "Re-pick \(store.bannerModuleName)"), action: store.repick)
    case .noAccess:
      StatusBanner(
        kind: .error,
        title: String(localized: "Screen Time access is off."),
        message: String(localized: "Nothing is blocked."),
        actionTitle: String(localized: "Turn back on"), action: store.turnBackOn)
    case .empty, .protected:
      EmptyView()
    }
  }
}

/// M1-UnpairedCard (PA-5): the sentence is one VoiceOver element, then "Got it, button".
struct UnpairedCard: View {
  let card: UnpairedCardModel
  let onDismiss: () -> Void
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      // At accessibility sizes the symbol sits above the sentence, so the sentence gets the full width.
      let layout =
        dynamicTypeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
      layout {
        Image(systemName: "exclamationmark.triangle.fill")
          .foregroundStyle(.orange)
          .font(.title3)
          .accessibilityHidden(true)
        Text(card.sentence)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      if let errorText = card.errorText {
        Text(errorText).font(.subheadline).foregroundStyle(.secondary)
      }
      PrimaryButton(title: String(localized: "Got it"), action: onDismiss)
    }
    .padding(.vertical, 4)
  }
}

/// ModuleRow (wireframes §2.1): one VoiceOver element, "Gaming, Commit, streak 12 days, protected".
struct ModuleRow: View {
  let row: ModuleRowModel
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    let isLarge = dynamicTypeSize.isAccessibilitySize
    let layout =
      isLarge
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
      : AnyLayout(HStackLayout(spacing: 12))
    layout {
      Image(systemName: ModuleText.symbol(row.kind))
        .frame(width: 28)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 4) {
        // Name and badge share a line only while both fit; the badge drops under the name otherwise.
        ReflowStack(stackedSpacing: 4) {
          Text(row.name).font(.headline)
          if row.isEnabled { LevelBadge(level: row.level) }
        }
        if let detail = row.detail {
          Text(detail).font(.subheadline).foregroundStyle(.secondary)
        }
      }
      if !isLarge { Spacer(minLength: 0) }
      VStack(alignment: isLarge ? .leading : .trailing, spacing: 4) {
        Text("\(String(row.streakDays)) d").font(.subheadline.monospacedDigit())
        ProtectionDot(status: row.status)
      }
      // The status column gets its one-line width first; the name column takes what is left.
      .layoutPriority(1)
    }
    .frame(minHeight: 44)
    .fullWidthListSeparator()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      Text(
        """
        \(row.name), \(ModuleText.levelName(row.level)), streak \(row.streakDays) days, \
        \(ProtectionDot.text(row.status))
        """
      ))
  }
}

/// (+) Add module.
struct AddModuleSheet: View {
  @State private var store: AddModuleStore
  @Environment(\.dismiss) private var dismiss

  init(store: AddModuleStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    NavigationStack {
      List {
        if !store.availablePresets.isEmpty {
          Section {
            ForEach(store.availablePresets, id: \.self) { slot in
              Button {
                Task {
                  await store.add(slot)
                  dismiss()
                }
              } label: {
                ReflowRow {
                  Label {
                    Text(ModuleText.kindName(slot.kind))
                  } icon: {
                    Image(systemName: ModuleText.symbol(slot.kind))
                  }
                } trailing: {
                  LevelBadge(level: slot.kind.defaultLevel)
                }
                .frame(minHeight: 44)
              }
            }
          } footer: {
            Text("Levels are suggestions; change them any time.")
          }
        }
        if store.canAddCustom {
          Section {
            TextField(text: $store.customLabel, prompt: Text("e.g. Shopping")) {
              Text("Name")
            }
            .accessibilityLabel(Text("Name"))
            .accessibilityHint(Text("Stays on this phone."))
            Button {
              Task {
                await store.addCustom()
                dismiss()
              }
            } label: {
              Text("Add custom module")
            }
            .disabled(!store.isLabelValid)
          } header: {
            Text("Custom")
          } footer: {
            Text("The name stays on this phone. Your partner sees “Custom 1”.")
          }
        }
      }
      .navigationTitle(Text("Add module"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button {
            dismiss()
          } label: {
            Text("Cancel")
          }
        }
      }
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("M1-Empty") {
    NavigationStack { M1HomeView(store: HomeStore(app: PreviewData.model(.empty))) }
  }

  #Preview("M1-Protected") {
    NavigationStack { M1HomeView(store: HomeStore(app: PreviewData.model(.protected))) }
  }

  #Preview("M1-Repaired") {
    NavigationStack { M1HomeView(store: HomeStore(app: PreviewData.model(.repaired))) }
  }

  #Preview("M1-NotProtected") {
    NavigationStack { M1HomeView(store: HomeStore(app: PreviewData.model(.notProtected))) }
  }

  #Preview("M1-NeedsRepick") {
    NavigationStack { M1HomeView(store: HomeStore(app: PreviewData.model(.needsRepick))) }
  }

  #Preview("M1-UnpairedCard") {
    NavigationStack { M1HomeView(store: HomeStore(app: PreviewData.model(.unpairedCard))) }
  }

  #Preview("M1-NoAccess") {
    NavigationStack { M1HomeView(store: HomeStore(app: PreviewData.model(.noAccess))) }
  }
#endif
