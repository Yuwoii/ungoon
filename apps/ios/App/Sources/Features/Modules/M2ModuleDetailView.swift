import SwiftUI
import UngoonCore

/// M2 · Module detail. Device-only data (targets, Custom label) is shown here and never sent (D7).
struct M2ModuleDetailView: View {
  @State private var store: ModuleDetailStore
  @Environment(\.dismiss) private var dismiss
  @Environment(\.isInsideGetHelp) private var isInsideGetHelp

  init(store: ModuleDetailStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      // Group: `hearthRows()` reaches every section of the page (a Group hands its modifiers to each member).
      Group {
        header
        // SO-1: the same "Get help" as everywhere; for a Gambling module X1 lists SOS Spielsucht first. Hidden when M2
        // is pushed inside Get help itself (X1's "Lower the level" card): X1 is one "Back" away, and a second help
        // cover must not stack on the first.
        if !isInsideGetHelp {
          Section {
            GetHelpButton(style: .link, action: store.openHelp)
          }
        }
        // Nothing below the header for a module that is gone (deleted): no empty state, no "Pick apps".
        if let module = store.module {
          banners
          targetsSection(module)
          settingsSection(module)
          streakSection
          dangerSection(module)
        }
      }
      .hearthRows()
    }
    .hearthGround()
    .labeledContentStyle(.readable)
    .navigationTitle(Text(verbatim: store.name))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Menu {
          Button(role: .destructive) {
            Task { await store.requestDelete() }
          } label: {
            Label {
              Text("Delete module")
            } icon: {
              Image(systemName: "trash")
            }
          }
        } label: {
          // The name sits inside the menu's own label: a label set on the Menu from outside added a second,
          // unnamed button to the accessibility tree.
          Label {
            Text("More: delete")
          } icon: {
            Image(systemName: "ellipsis.circle")
          }
          .labelStyle(.iconOnly)
        }
      }
    }
    .sheet(item: $store.sheet) { sheet in
      sheetContent(sheet).holdsPartnerConsent()
    }
    // Step 7: the Safari list's setup sheet (just in time) and the read after the return from Settings.
    .safariListFlow(store.safari)
    // WB-7: after the add-module flow, the setup is offered here at once.
    .task { await store.takeSafariSetupOffer() }
    // M9 · Web blocking: one store per visit, made by `openWebBlocking()`; "Back" clears it.
    .navigationDestination(isPresented: isWebBlockingShown) {
      if let webBlocking = store.webBlocking {
        M9WebBlockingView(store: webBlocking)
      }
    }
    // M10 · Streak history (R2-5): one store per visit, made by `openHistory()`; "Back" clears it.
    .navigationDestination(isPresented: isHistoryShown) {
      if let history = store.history {
        M10StreakHistoryView(store: history)
      }
    }
    .confirmationDialog(
      Text("Delete \(store.name)?"), isPresented: $store.isDeleteConfirming,
      titleVisibility: .visible
    ) {
      Button(role: .destructive) {
        Task { await store.confirmDelete() }
      } label: {
        Text("Delete module")
      }
    } message: {
      Text("Its picks, settings and streak history are removed from this phone.")
    }
    .holdsPartnerConsent(while: store.isDeleteConfirming)
    .onChange(of: store.isDeleted) { _, deleted in
      if deleted { dismiss() }
    }
  }

  private var isWebBlockingShown: Binding<Bool> {
    Binding(get: { store.webBlocking != nil }, set: { if !$0 { store.closeWebBlocking() } })
  }

  private var isHistoryShown: Binding<Bool> {
    Binding(get: { store.history != nil }, set: { if !$0 { store.closeHistory() } })
  }

  // MARK: Sections

  private var header: some View {
    Section {
      ReflowRow(spacing: 12) {
        ReflowStack(spacing: 12) {
          // KindIcon header (§2.1, 56 pt): decorative, the title names the module.
          KindIcon(kind: store.slot.kind, size: .header)
          // The page's one level glyph (feedback #9); the Settings "Level" row shows the word only.
          if let level = store.headerBadge?.level {
            LevelBadge(level: level)
          }
          if store.variant == .off {
            Text("Streak paused at \(String(store.streak.current)) d").font(.subheadline)
          } else {
            Text("Streak \(String(store.streak.current)) d").font(.subheadline)
          }
        }
      } trailing: {
        ProtectionDot(status: store.status)
      }
      .fullWidthListSeparator()
      .accessibilityElement(children: .combine)
      // A lock period is a calendar line, never a lock glyph next to the badge. On M2-Locked the locked banner
      // carries it instead, so the page shows the date once.
      if let end = store.headerLockLineEnd {
        LockPeriodLine(until: end, calendar: store.app.calendar)
          .font(.subheadline)
      }
    }
  }

  @ViewBuilder private var banners: some View {
    if let counts = store.savedBannerCounts {
      Section {
        StatusBanner(
          kind: .success,
          title: String(localized: "Saved · \(store.name) now covers \(TargetText.counts(counts)).")
        )
      }
    }
    if let info = store.infoText {
      Section { StatusBanner(kind: .info, title: info) }
    }
    if store.needsLockPeriod {
      Section {
        StatusBanner(
          kind: .warning,
          title: String(localized: "Lockdown without a partner needs a lock period."),
          message: String(localized: "Or add a partner: they approve unlocks instead."))
        Button {
          store.openLockPeriod(makesLockdown: true)
        } label: {
          Text("Set lock period")
        }
        Button {
          store.openLevel()
        } label: {
          Text("Lower the level")
        }
      }
    }
    M2RequestBanner(store: store)
    switch store.variant {
    case .empty:
      Section {
        EmptyStateView(
          symbol: ModuleText.symbol(store.slot.kind),
          title: String(localized: "Nothing picked yet."),
          message: String(localized: "Pick apps or a whole category."),
          actionTitle: String(localized: "Pick apps"),
          action: { Task { await store.openPicker() } })
      }
    case .error:
      Section {
        StatusBanner(
          kind: .error, title: String(localized: "This module isn't protected."),
          message: String(localized: "Its picks may have changed."))
        Button {
          Task { await store.openPicker() }
        } label: {
          Text("Re-pick apps")
        }
        Button {
          Task { await store.retryProtection() }
        } label: {
          Text("Try again")
        }
      }
    case .locked:
      // 06 Wireframes M2-Locked: the page's one calendar line, with the time, and the LV-9 sentence.
      if let end = store.lockedBannerLineEnd {
        Section {
          VStack(alignment: .leading, spacing: 4) {
            LockPeriodLine(until: end, calendar: store.app.calendar, showsTime: true)
              .font(.headline)
            Text("You can make it stronger, not weaker, until then.")
              .font(.subheadline)
              .foregroundStyle(.secondaryText)
          }
          .accessibilityElement(children: .combine)
        }
      }
    case .pendingChange:
      Section {
        StatusBanner(kind: .warning, title: store.pendingLine, message: partnerToldText)
        NavigationLink {
          M8PendingChangeView(store: PendingChangeStore(app: store.app, slot: store.slot))
        } label: {
          Text("View")
        }
        Button {
          Task { await store.cancelPending() }
        } label: {
          Text("Cancel change")
        }
      }
    case .off:
      Section {
        Text("\(store.name) is off. Nothing is shielded and the streak is frozen.")
        PrimaryButton(title: String(localized: "Turn on again")) { Task { await store.turnOn() } }
      }
    case .loaded:
      EmptyView()
    }
  }

  private var partnerToldText: String? {
    store.app.hasPartner ? String(localized: "Your partner was told.") : nil
  }

  private func targetsSection(_ module: Module) -> some View {
    Section {
      Button {
        Task { await store.openPicker() }
      } label: {
        DisclosureRow(title: store.targetsLine) {
          if store.variant == .locked { Text("Add") } else { Text("Edit") }
        }
      }
      // Step 7: the other-browser tip (optional; "Pick browsers" opens the same picker as the row above).
      if let tip = store.browserTip {
        M2BrowserTip(tip: tip) { Task { await store.openPicker() } }
      }
    } header: {
      Text("Targets").foregroundStyle(.secondaryText)
    }
  }

  private func settingsSection(_ module: Module) -> some View {
    Section {
      M2LevelRow(store: store, module: module)
      // R2-4: read-only, all day (no schedule editor in v1.0; F5 / M5 after release).
      LabeledContent {
        Text(store.scheduleLine)
      } label: {
        Text("Blocks")
      }
      switch module.level {
      case .nudge:
        LabeledContent {
          Text(store.nudgeLine)
        } label: {
          Text("Pause and opens")
        }
      case .commit:
        LabeledContent {
          Text(store.allowanceLine)
        } label: {
          Text("Open time")
        }
        LabeledContent {
          Text(store.cooldownLine)
        } label: {
          Text("Wait grows")
        }
      case .lockdown:
        Button {
          store.openLockPeriod()
        } label: {
          DisclosureRow(title: String(localized: "Lock period")) {
            // Inside a lock period the page already shows its end once (banner or header line): "Extend" only.
            if store.lockEnd != nil {
              Text("Extend")
            } else {
              Text("Set")
            }
          }
        }
      }
      // Step 4: "Web blocking ›" opens M9. Stays enabled while locked: adding sites is a strengthening (LV-9);
      // M9 routes removals and "filter off" through M7.
      if store.showsWebBlocking {
        Button(action: store.openWebBlocking) {
          DisclosureRow(title: String(localized: "Web blocking")) { Text(store.webLine) }
        }
        // On the button itself, as the Level row: an extra element here put the row in the tree twice.
        .accessibilityLabel(Text("Web blocking"))
        .accessibilityValue(Text(store.webLine))
        .accessibilityHint(Text("Opens web blocking"))
      }
      // Step 7: "Safari list  Not set up ›" opens the setup sheet just in time; in every other state M9.
      if store.showsSafariList {
        M2SafariListRow(store: store)
      }
    } footer: {
      // R2-4: Commit only. How the open time is counted (charged when an open starts; no usage tracking in v1.0).
      if let footer = store.allowanceFooter {
        Text(footer)
          .font(.footnote)
          .foregroundStyle(.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  private var streakSection: some View {
    Section {
      Text("\(String(store.streak.current)) d (best \(String(store.streak.best)))")
      // ST-6 / R2-5: the 90-day calendar, counts and own reasons (M10).
      Button(action: store.openHistory) {
        DisclosureRow(title: String(localized: "History")) { Text("Last 90 days") }
      }
      .accessibilityLabel(Text("History"))
      .accessibilityValue(Text("Last 90 days"))
      .accessibilityHint(Text("Opens your streak history"))
    } header: {
      Text("Streak").foregroundStyle(.secondaryText)
    }
  }

  @ViewBuilder private func dangerSection(_ module: Module) -> some View {
    Section {
      if module.isEnabled {
        Button(role: .destructive) {
          Task { await store.turnOff() }
        } label: {
          if let end = store.lockEnd {
            // Disabled, but it carries the lock date: `secondaryText` (the system's disabled grey was 1.8:1).
            Text("Turn off (locked until \(Fmt.day(end, store.app.calendar)))")
              .foregroundStyle(.secondaryText)
          } else {
            // The system's destructive red is only 3.6:1 on white; `errorText` is 6.5:1.
            Text("Turn off \(store.name)").foregroundStyle(Color.errorText)
          }
        }
        .disabled(store.lockEnd != nil)
      } else {
        Button(role: .destructive) {
          Task { await store.requestDelete() }
        } label: {
          Text("Delete module").foregroundStyle(Color.errorText)
        }
      }
    }
  }

  // MARK: Sheets

  @ViewBuilder private func sheetContent(_ sheet: ModuleDetailStore.Sheet) -> some View {
    switch sheet {
    case .level:
      if let module = store.module {
        M4LevelPickerView(
          store: LevelPickerStore(app: store.app, module: module),
          onWeakening: { request in store.showGate(request) },
          onChooseLockPeriod: { store.openLockPeriod(makesLockdown: true) })
      }
    case .access:
      ScreenTimeAccessGateView(gate: store.gate)
    case .picker:
      if let module = store.module {
        M3TargetPickerView(
          store: TargetPickerStore(
            moduleName: store.name, kind: store.slot.kind, webFilter: module.webFilter,
            targets: module.targets),
          onCancel: { store.sheet = nil },
          onDone: { selection in Task { await store.savePicked(selection) } })
      }
    case .lockPeriod(let makesLockdown):
      M6LockPeriodView(
        store: LockPeriodStore(app: store.app, slot: store.slot, makesLockdown: makesLockdown),
        onChangeLevel: { store.openLevel() })
    case .gate(let gate):
      M7WeakeningGateView(store: gate)
    }
  }
}

/// "Level  Commit": the word only (the header carries the glyph and the lock line). Inside a lock period the
/// level can't change, so the row is plain text, not a dimmed button (a disabled row drew the word at 1.3:1).
struct M2LevelRow: View {
  let store: ModuleDetailStore
  let module: Module

  var body: some View {
    let level = store.levelRowBadge?.level ?? module.level
    let levelName = ModuleText.levelName(level)
    if let end = store.lockEnd {
      VStack(alignment: .leading, spacing: 2) {
        ReflowRow {
          Text("Level")
        } trailing: {
          Text(levelName).foregroundStyle(.secondaryText)
        }
        LevelDescription(level: level)
      }
      .frame(minHeight: 44)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text("Level"))
      .accessibilityValue(Text(verbatim: ModuleText.levelSpoken(level)))
      .accessibilityHint(
        Text(verbatim: ModuleBadgeContent.lockedUntilSpoken(end, store.app.calendar)))
    } else {
      Button(action: store.openLevel) {
        VStack(alignment: .leading, spacing: 2) {
          DisclosureRow(title: String(localized: "Level")) { Text(levelName) }
          LevelDescription(level: level)
        }
      }
      // One label and one value: the badge's own label ("Level Commit") made the row read "Level, Level Commit".
      .accessibilityLabel(Text("Level"))
      .accessibilityValue(Text(verbatim: ModuleText.levelSpoken(level)))
      .accessibilityHint(Text("Opens the level picker"))
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("M2-Empty") {
    let model = PreviewData.model(.gamingEmpty)
    return NavigationStack {
      M2ModuleDetailView(store: ModuleDetailStore(app: model, slot: .gaming))
    }
  }

  #Preview("M2-Loaded") {
    let model = PreviewData.model(.protected)
    return NavigationStack {
      M2ModuleDetailView(store: ModuleDetailStore(app: model, slot: .gaming))
    }
  }

  #Preview("M2-Error") {
    let model = PreviewData.model(.notProtected)
    return NavigationStack {
      M2ModuleDetailView(store: ModuleDetailStore(app: model, slot: .gaming))
    }
  }

  #Preview("M2-Locked") {
    let model = PreviewData.model(.protected)
    return NavigationStack {
      M2ModuleDetailView(
        store: ModuleDetailStore(
          app: model, slot: .gambling, gamblingList: PreviewData.gamblingList()))
    }
  }

  #Preview("M2-Locked · Porn web row") {
    let model = PreviewData.model(.protected)
    return NavigationStack {
      M2ModuleDetailView(
        store: ModuleDetailStore(
          app: model, slot: .porn, gamblingList: PreviewData.gamblingList()))
    }
  }

  #Preview("M2-Locked · dark") {
    let model = PreviewData.model(.protected)
    return NavigationStack {
      M2ModuleDetailView(
        store: ModuleDetailStore(
          app: model, slot: .gambling, gamblingList: PreviewData.gamblingList()))
    }
    .preferredColorScheme(.dark)
  }

  #Preview("M2-Locked · AX5") {
    let model = PreviewData.model(.protected)
    return NavigationStack {
      M2ModuleDetailView(
        store: ModuleDetailStore(
          app: model, slot: .gambling, gamblingList: PreviewData.gamblingList()))
    }
    .dynamicTypeSize(.accessibility5)
  }

  #Preview("M2-PendingChange") {
    let model = PreviewData.model(.pendingChange)
    return NavigationStack { M2ModuleDetailView(store: ModuleDetailStore(app: model, slot: .porn)) }
  }

  #Preview("M2-Off") {
    let model = PreviewData.model(.socialOff)
    return NavigationStack {
      M2ModuleDetailView(store: ModuleDetailStore(app: model, slot: .social))
    }
  }

  #Preview("M3-Saved") {
    let model = PreviewData.model(.protected)
    let store = ModuleDetailStore(app: model, slot: .gaming)
    store.savedCounts = model.modules[.gaming]?.targets.counts
    return NavigationStack { M2ModuleDetailView(store: store) }
  }
#endif
