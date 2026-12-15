import SwiftUI
import UngoonCore

/// M1 · Home: Get help first (NFR-8), status banner, then by variant: the three start cards (M1-Start), the friends
/// (M1-Supporter) or the modules (failing first) and the partner card. "(+)" and Get help show on every variant.
struct M1HomeView: View {
  @State private var store: HomeStore

  init(store: HomeStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    let flow = store.flow
    List {
      Section {
        // `.prominent` fills the row, so the touch area is the same as the accessibility frame (the whole row);
        // M1-Supporter draws it as a `.link` (smaller, never hidden).
        GetHelpButton(style: store.getHelpStyle, action: store.openHelp)
          .listRowSeparator(.hidden)
        banner
        // S9 "reached as an M1 banner while a request is active" (build 6).
        ForEach(store.unlockBanners) { item in
          StatusBanner(
            kind: item.kind, title: item.title, message: item.message,
            actionTitle: String(localized: "Details"),
            action: { store.openUnlockStatus(item.id) })
        }
        if store.resumeModule != nil {
          // O3-Resume on Home: access was turned on in Settings after O3 was closed (ON-3).
          StatusBanner(
            kind: .success,
            title: String(localized: "Screen Time access is on."),
            message: String(
              localized:
                "You turned it on in Settings. Let's pick what \(store.resumeModuleName) blocks."),
            actionTitle: String(localized: "Continue with \(store.resumeModuleName)"),
            action: { Task { await store.resumeWaitingModule() } })
        }
      }
      .hearthRows()
      if let card = store.unpairedCard {
        Section {
          UnpairedCard(card: card) {
            Task { await store.dismissUnpairedCard() }
          }
        }
        .hearthRows()
      }
      switch store.variant {
      case .start:
        M1StartCards(store: store)
      case .supporter:
        M1SupporterSection(store: store)
      default:
        // M1-NoAccess with no modules: no "Your modules" header over an empty section.
        if store.showsModuleList {
          Section {
            ForEach(store.rows) { row in
              // By value: the model owns Home's path, so a deleted module's page is popped with it.
              NavigationLink(value: HomeRoute.module(row.id)) {
                ModuleRow(row: row, calendar: store.app.calendar)
              }
              // "Tapping a streak opens M10" (wireframes M1): the row opens M2, so the history is a second action on
              // it — a long press, and a VoiceOver / Voice Control action (R2-5).
              .contextMenu {
                Button {
                  store.openStreakHistory(row.id)
                } label: {
                  Label {
                    Text("Streak history")
                  } icon: {
                    Image(systemName: "calendar")
                  }
                }
              }
              .accessibilityAction(named: Text("Streak history")) {
                store.openStreakHistory(row.id)
              }
            }
          } header: {
            // The board's "Your modules" card label: quiet footnote, sentence case (§2.2 type).
            Text("Your modules")
              .font(.hearthFootnote)
              .foregroundStyle(.secondaryText)
              .textCase(nil)
          }
          .hearthRows()
        }
      }
      if store.showsModules {
        Section {
          if store.variant == .noAccess {
            NavigationLink(value: HomeRoute.why) {
              Text("Your why")
            }
          }
          if let hint = store.partnerHint {
            // "Partner: none yet   Add ›" (wireframes M1): the row opens the Partner tab.
            Button(action: store.addPartner) {
              ReflowRow {
                Text(store.partnerLine).foregroundStyle(Color.bodyText)
              } trailing: {
                HStack(spacing: 6) {
                  Text("Add")
                  Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .accessibilityHidden(true)
                }
              }
              .frame(minHeight: 44)
              .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(verbatim: "\(store.partnerLine), \(String(localized: "Add"))"))
            .accessibilityHint(Text(hint))
          } else {
            Text(store.partnerLine)
          }
        }
        .hearthRows()
      }
    }
    .hearthGround()
    .navigationTitle(Text(verbatim: AppBrand.name))
    .navigationDestination(for: HomeRoute.self) { route in
      switch route {
      case .module(let slot):
        M2ModuleDetailView(store: ModuleDetailStore(app: store.app, slot: slot))
      case .why:
        X4WhyView(store: WhyStore(app: store.app))
      case .protectionStatus:
        T5ProtectionStatusView(store: ProtectionStatusStore(app: store.app))
      case .friend(let friend):
        P5FriendOverviewView(store: FriendOverviewStore(app: store.app, friend: friend))
      case .alerts(let friend):
        P7AlertsView(store: AlertsStore(app: store.app, friend: friend))
      case .unlockStatus(let requestID):
        UnlockStatusView(store: UnlockStatusStore(app: store.app, requestID: requestID))
      case .streakHistory(let slot):
        M10StreakHistoryView(store: StreakHistoryStore(app: store.app, slot: slot))
      }
    }
    .toolbar {
      // The brand mark in Home's header (§2.2 "Screens as on the board"), decorative: the title says the name.
      // No shared Liquid Glass capsule (iOS 26+): in a glass bubble the mark would look like a button that does
      // nothing, also to Voice Control users. Mac walk: check at iOS 26.5 and 27.
      ToolbarItem(placement: .topBarLeading) {
        BrandMarkView(side: 24, relativeTo: .headline)
      }
      .sharedBackgroundVisibility(.hidden)
      if store.showsAddButton {
        ToolbarItem(placement: .primaryAction) {
          Button(action: store.addModule) {
            Image(systemName: "plus")
          }
          .accessibilityLabel(Text("Add module"))
        }
      }
    }
    .task { await store.load() }
    // The unlock banners change by the clock alone (expiry, the end of an open): redraw then.
    .task(id: store.unlockBannersChangeAt) {
      guard let change = store.unlockBannersChangeAt else { return }
      try? await Task.sleep(for: .seconds(max(change.timeIntervalSince(store.app.now), 1)))
      store.clockDidPass()
    }
    // FL-01b: one sheet for the whole add-module flow, the Screen Time gate included. It is presented once with a
    // stable identity and the step changes INSIDE it (`sheet(item:)` with a per-step id would dismiss and present
    // again on every step, overlapping the system prompt and M6's dialog). A swipe writes nil, which still answers
    // the gate (`AddModuleFlowStore.screen` didSet). Mac check: `.interactiveDismissDisabled` follows the step.
    .sheet(
      isPresented: Binding(
        get: { flow.screen != nil },
        set: { if !$0 { flow.screen = nil } }),
      onDismiss: flow.sheetDismissed
    ) {
      AddModuleFlowSheet(flow: flow).holdsPartnerConsent()
    }
    .sheet(item: $store.repickItem) { item in
      let module = store.app.modules[item.slot] ?? .withDefaults(item.slot)
      M3TargetPickerView(
        store: TargetPickerStore(
          moduleName: ModuleText.name(module), kind: module.id.kind, webFilter: module.webFilter,
          targets: module.targets),
        onCancel: { store.repickItem = nil },
        onDone: { selection in Task { await store.saveRepick(selection) } })
        .holdsPartnerConsent()
    }
    // FL-09b: one sheet for the whole supporter path (P4 → P2 → P4-Confirm); O7-Partner follows once it closed.
    .sheet(item: $store.supporterFlow, onDismiss: store.supporterFlowDismissed) { flow in
      SupporterOnboardingView(store: flow).holdsPartnerConsent()
    }
    .sheet(item: $store.openRequest, onDismiss: store.requestSheetDismissed) { request in
      P6RequestDecisionView(store: RequestDecisionStore(app: store.app, request: request))
        .holdsPartnerConsent()
    }
    // A push tap on a friend's request (P6), also when it started the app.
    .onChange(of: store.app.pushedRequest, initial: true) { store.takePushedRequest() }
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
      NavigationLink(value: HomeRoute.protectionStatus) {
        Text("Fix")
      }
    case .needsRepick:
      StatusBanner(
        kind: .warning,
        title: String(
          localized: "\(store.bannerModuleName)'s picks stopped working (iOS changed them)."),
        message: String(localized: "Re-pick to keep it protected."),
        actionTitle: String(localized: "Re-pick \(store.bannerModuleName)"), action: store.repick)
    case .needsAccess:
      // Amber, not red: access was never approved, nothing was turned off (ON-3).
      StatusBanner(
        kind: .warning,
        title: String(localized: "Blocking needs Screen Time access."),
        actionTitle: String(localized: "Allow…"),
        action: { Task { await store.allowAccess() } })
    case .noAccess:
      StatusBanner(
        kind: .error,
        title: String(localized: "Screen Time access is off."),
        message: String(localized: "Nothing is blocked."),
        actionTitle: String(localized: "Turn back on"), action: store.turnBackOn)
    case .start, .supporter, .protected:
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
          .foregroundStyle(StatusTone.warn.graphicColor)
          .font(.title3)
          .accessibilityHidden(true)
        Text(card.sentence)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      if let errorText = card.errorText {
        Text(errorText).font(.subheadline).foregroundStyle(.secondaryText)
      }
      PrimaryButton(title: String(localized: "Got it"), action: onDismiss)
    }
    .padding(.vertical, 4)
  }
}

/// ModuleRow (wireframes §2.1): one VoiceOver element, "Gaming, Commit, streak 12 days, protected".
struct ModuleRow: View {
  let row: ModuleRowModel
  /// For the lock line's date; the model's injected calendar.
  let calendar: Calendar
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    let isLarge = dynamicTypeSize.isAccessibilitySize
    let layout =
      isLarge
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
      : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
    layout {
      // KindIcon (§2.1): Sage symbol on a Mist tile, 40 pt at the default size; hidden (the row reads the name).
      KindIcon(kind: row.kind, size: .row)
      VStack(alignment: .leading, spacing: 4) {
        // First line: name and badge, with the status column beside them. The lines below it (allowance, lock
        // period) take the row's full width, so the status column no longer squeezes them into two or three lines.
        let firstLine =
          isLarge
          ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
          : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        firstLine {
          // The badge always sits under the name: side by side only short names fitted ("Social"), so rows of one
          // list were laid out differently. The name wraps instead of being cut ("Social Me…" at AX5).
          VStack(alignment: .leading, spacing: 4) {
            Text(row.name).font(.headline).fixedSize(horizontal: false, vertical: true)
            if let level = row.badge.level {
              LevelBadge(level: level)
              LevelDescription(level: level)
            }
          }
          if !isLarge { Spacer(minLength: 0) }
          VStack(alignment: isLarge ? .leading : .trailing, spacing: 4) {
            // Streak in Sage, as on the board (5.8:1 on the ground, 6.2:1 on a card).
            Text("\(String(row.streakDays)) d")
              .font(.subheadline.weight(.semibold).monospacedDigit())
              .foregroundStyle(BrandColor(.brandPrimary))
            ProtectionDot(status: row.status)
          }
          // The status column gets its one-line width first; the name column takes what is left.
          .layoutPriority(1)
        }
        if let detail = row.detail {
          Text(detail).font(.subheadline).foregroundStyle(.secondaryText)
        }
        if let end = row.badge.lockedUntil {
          LockPeriodLine(until: end, calendar: calendar).font(.subheadline)
        }
      }
    }
    .frame(minHeight: 44)
    .fullWidthListSeparator()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      Text(
        """
        \(row.name), \(ModuleText.levelSpoken(row.level)), streak \(row.streakDays) days, \
        \(ProtectionDot.text(row.status))
        """
      )
    )
    // What the row shows under the name is read as the value: "… protected, 18 of 30 min left" or
    // "… protected, Locked until 3 March 2027".
    .accessibilityValue(Text(verbatim: row.spokenValue(calendar)))
  }
}

/// (+) Add module, the first step of the add-module flow (FL-01b step 2: the kind). Picking a kind moves on to M4;
/// nothing is saved here.
struct AddModuleSheet: View {
  @Bindable var flow: AddModuleFlowStore
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      List {
        Group {
          if !flow.availablePresets.isEmpty {
            Section {
              ForEach(flow.availablePresets, id: \.self) { slot in
                Button {
                  flow.choose(slot)
                } label: {
                  ReflowRow {
                    Label {
                      VStack(alignment: .leading, spacing: 2) {
                        Text(ModuleText.kindName(slot.kind))
                        LevelDescription(level: slot.kind.defaultLevel)
                      }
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
              Text("Levels are suggestions; change them any time.").foregroundStyle(.secondaryText)
            }
          }
          if flow.canAddCustom {
            Section {
              TextField(text: $flow.customLabel, prompt: Text("e.g. Shopping").fieldPrompt()) {
                Text("Name")
              }
              .accessibilityLabel(Text("Name"))
              .accessibilityHint(Text("Never sent to \(AppBrand.name)."))
              Button(action: flow.chooseCustom) {
                Text("Add custom module")
              }
              .disabled(!flow.isLabelValid)
            } header: {
              Text("Custom").foregroundStyle(.secondaryText)
            } footer: {
              // The slot this module will get ("Custom 2" when Custom 1 is taken), not always "Custom 1" (PA-4).
              Text(flow.customNameNote).foregroundStyle(.secondaryText)
            }
          }
        }
        .hearthRows()
      }
      .hearthGround()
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

/// The add-module flow's one sheet: each `AddModuleFlowStore.Screen` is one step (FL-01b), switched inside the
/// same presentation.
struct AddModuleFlowSheet: View {
  let flow: AddModuleFlowStore

  var body: some View {
    content
      .animation(.default, value: flow.screen)
  }

  @ViewBuilder private var content: some View {
    switch flow.screen {
    case nil:
      EmptyView()
    case .kind:
      AddModuleSheet(flow: flow)
    case .level:
      if let level = flow.levelStore {
        M4LevelPickerView(
          store: level,
          onWeakening: { _ in },
          onChooseLockPeriod: flow.setLockPeriod,
          onAddPartnerFirst: flow.addPartnerFirst,
          onLowerToCommit: { Task { await flow.lowerToCommit() } },
          onSetUp: { module in Task { await flow.levelChosen(module) } })
      }
    case .lockPeriod:
      if let lock = flow.lockStore {
        M6LockPeriodView(store: lock)
      }
    case .access:
      ScreenTimeAccessGateView(gate: flow.gate)
    case .picker:
      if let picker = flow.pickerStore {
        M3TargetPickerView(
          store: picker, onCancel: flow.pickerCancelled,
          onDone: { selection in Task { await flow.picked(selection) } })
      }
    case .applying:
      if let apply = flow.applyStore {
        FirstProtectionApplyView(store: apply, onDone: flow.finish)
      }
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("M1-Start") {
    NavigationStack { M1HomeView(store: HomeStore(app: PreviewData.model(.start))) }
  }

  #Preview("M1-Protected · unlock request waiting") {
    NavigationStack { M1HomeView(store: PreviewData.homeStore(unlock: .waiting)) }
  }

  #Preview("M1-Protected · unlock approved, opening") {
    NavigationStack { M1HomeView(store: PreviewData.homeStore(unlock: .approved)) }
  }

  #Preview("M1-Protected · unlock open") {
    NavigationStack { M1HomeView(store: PreviewData.homeStore(unlock: .active)) }
  }

  #Preview("M1-Supporter") {
    NavigationStack { M1HomeView(store: HomeStore(app: PreviewData.model(.supporter))) }
  }

  #Preview("M1-NeedsAccess") {
    NavigationStack { M1HomeView(store: HomeStore(app: PreviewData.model(.needsAccess))) }
  }

  #Preview("M1-NoAccess-NoModules") {
    NavigationStack { M1HomeView(store: HomeStore(app: PreviewData.model(.revokedStart))) }
  }

  #Preview("M1-AddModule-Kind") {
    let store = HomeStore(app: PreviewData.model(.start))
    store.addModule()
    return AddModuleFlowSheet(flow: store.flow)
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

  #Preview("M1-NeedsRepick-TokenExpired") {
    NavigationStack { M1HomeView(store: HomeStore(app: PreviewData.tokenExpiredModel())) }
  }

  #Preview("M1-UnpairedCard") {
    NavigationStack { M1HomeView(store: HomeStore(app: PreviewData.model(.unpairedCard))) }
  }

  #Preview("M1-NoAccess") {
    NavigationStack { M1HomeView(store: HomeStore(app: PreviewData.model(.noAccess))) }
  }
#endif
