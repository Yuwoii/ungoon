import SwiftUI
import UIKit
import UngoonCore

/// T1 · Settings home.
struct T1SettingsView: View {
  @State private var store: SettingsStore

  init(store: SettingsStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      Section {
        NavigationLink {
          T2AccountView(store: AccountStore(app: store.app))
        } label: {
          LabeledContent {
            Text(store.accountValue)
          } label: {
            Text("Account")
          }
        }
        NavigationLink {
          T3CheckInsView(store: CheckInsStore(app: store.app))
        } label: {
          LabeledContent {
            Text(store.checkInValue)
          } label: {
            Text("Check-ins")
          }
        }
        NavigationLink {
          T4NotificationsView(store: NotificationsStore(app: store.app))
        } label: {
          LabeledContent {
            Text(store.notificationsValue)
          } label: {
            Text("Notifications")
          }
        }
        NavigationLink {
          T5ProtectionStatusView(store: ProtectionStatusStore(app: store.app))
        } label: {
          LabeledContent {
            Text(store.protectionValue)
          } label: {
            Text("Protection status")
          }
        }
        NavigationLink {
          X4WhyView(store: WhyStore(app: store.app))
        } label: {
          Text("Your why")
        }
      }
      Section {
        LabeledContent {
          Text("coming soon")
        } label: {
          Text("Squads")
        }
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Squads, coming soon, dimmed"))
      }
      Section {
        NavigationLink {
          T7PrivacyView()
        } label: {
          Text("Privacy and about")
        }
      } footer: {
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: store.versionLine)
          #if DEBUG
            Text(verbatim: AppBrand.bundleID)
          #endif
        }
      }
      #if DEBUG
        if store.hasFakes { debugSection }
      #endif
      #if DEBUG || DEBUG_TESTFLIGHT
        testFlightDebugSection
      #endif
    }
    .navigationTitle(Text("Settings"))
  }

  #if DEBUG || DEBUG_TESTFLIGHT
    /// Settings > Debug (Improvement Round 1, shared conventions "TestFlight debug row"): compiled only into DEBUG
    /// builds and the TestFlight configuration (`DEBUG_TESTFLIGHT`), never into an App Store build. Owner testing
    /// only, so not translated.
    private var testFlightDebugSection: some View {
      Section {
        Button {
          store.useAllNudgeOpensToday()
        } label: {
          Text(verbatim: "Opens left today = 0")
        }
        .disabled(!store.hasNudgeModule)
      } header: {
        Text(verbatim: "Debug")
      } footer: {
        Text(verbatim: "TestFlight only. Uses up today's opens of every Nudge module.")
      }
    }
  #endif

  #if DEBUG
    /// Simulator scripting for the fakes (NFR-6). Never in release builds.
    private var debugSection: some View {
      Section {
        Button {
          Task { await store.simulateRevocation() }
        } label: {
          Text(verbatim: "Simulate: Screen Time revoked")
        }
        Button {
          Task { await store.simulateSilentDrop() }
        } label: {
          Text(verbatim: "Simulate: a shield silently dropped")
        }
        Button {
          Task { await store.simulateInviteAccepted() }
        } label: {
          Text(verbatim: "Simulate: invite accepted")
        }
        Button {
          Task { await store.simulatePartnerUnpaired() }
        } label: {
          Text(verbatim: "Simulate: partner unpaired")
        }
        .disabled(!store.canSimulatePartnerUnpaired)
        if store.canSimulateShieldHandoff {
          Button {
            Task { await store.simulateShieldHandoff() }
          } label: {
            Text(verbatim: "Simulate: shield Get help")
          }
          Button {
            Task { await store.simulateShieldHandoff(fromGambling: true) }
          } label: {
            Text(verbatim: "Simulate: shield Get help (Gambling)")
          }
          .disabled(!store.canSimulateGamblingHelp)
          Button {
            Task { await store.simulateShieldHandoff(level: .commit) }
          } label: {
            Text(verbatim: "Simulate: shield Get help (Commit)")
          }
          Button {
            Task { await store.simulateShieldHandoff(level: .nudge) }
          } label: {
            Text(verbatim: "Simulate: shield Get help (Nudge)")
          }
        }
        SwitchRow(isOn: $store.isFakeOffline, title: Text(verbatim: "Fake backend offline"))
      } header: {
        Text(verbatim: "DEBUG · fakes")
      }
    }
  #endif
}

/// T2 · Account.
struct T2AccountView: View {
  @State private var store: AccountStore

  init(store: AccountStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      switch store.phase {
      case .exporting:
        LoadingRow(verb: String(localized: "Collecting what our server holds about you…"))
      case .deleted:
        Section {
          StatusBanner(
            kind: .success, title: String(localized: "Your account is being deleted."),
            message: String(
              localized: "You're signed out. \(AppBrand.name) keeps working on this phone."))
          PrimaryButton(title: String(localized: "OK"), action: store.acknowledge)
        }
      default:
        if case .error(let message) = store.phase {
          Section { StatusBanner(kind: .error, title: message) }
        }
        if let account = store.app.account {
          signedIn(account)
        } else {
          Section {
            Text(
              "No account. Everything stays on this phone. You only need one to pair with a partner."
            )
            PrimaryButton(title: String(localized: "Sign in to pair")) {
              store.isSignInPresented = true
            }
          }
        }
      }
    }
    .navigationTitle(Text("Account"))
    .navigationBarTitleDisplayMode(.inline)
    .sheet(isPresented: $store.isSignInPresented) {
      P2SignInView(store: SignInStore(app: store.app)) { store.isSignInPresented = false }
    }
    .sheet(isPresented: $store.isNameEditPresented) {
      P2SignInView(store: SignInStore(app: store.app, phase: .displayName)) {
        store.isNameEditPresented = false
      }
    }
    .sheet(isPresented: isDeleteConfirming) {
      deleteConfirm
    }
  }

  @ViewBuilder private func signedIn(_ account: Account) -> some View {
    Section {
      Button {
        store.isNameEditPresented = true
      } label: {
        LabeledContent {
          Text(verbatim: account.displayName)
        } label: {
          Text("Name")
        }
        .frame(minHeight: 44)
      }
      Text(store.methodLine).foregroundStyle(.secondary)
    }
    Section {
      if case .exported(let json) = store.phase {
        ShareLink(item: json) {
          Text("Share my data (JSON)").frame(minHeight: 44)
        }
      } else {
        Button {
          Task { await store.export() }
        } label: {
          Text("Export my data")
        }
      }
      Button {
        Task { await store.signOut() }
      } label: {
        Text("Sign out")
      }
    }
    Section {
      Button(role: .destructive, action: store.askDelete) { Text("Delete account") }
        .accessibilityLabel(Text("Delete account and data"))
    }
  }

  private var isDeleteConfirming: Binding<Bool> {
    Binding(
      get: { store.phase == .deleteConfirm || store.phase == .deleting },
      set: { if !$0, store.phase == .deleteConfirm { store.cancelDelete() } })
  }

  private var deleteConfirm: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          Text(store.deleteMessage)
          PrimaryButton(
            title: String(localized: "Delete everything"), isLoading: store.phase == .deleting,
            role: .destructive
          ) {
            Task { await store.delete() }
          }
          .tint(.red)
        }
        .padding()
      }
      .navigationTitle(Text("Delete account?"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(action: store.cancelDelete) { Text("Cancel") }
        }
      }
    }
  }
}

/// T3 · Check-ins (TA-2, TA-3, PA-4).
struct T3CheckInsView: View {
  @State private var store: CheckInsStore

  init(store: CheckInsStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      if let partner = store.partnerName {
        Section {
          Picker(selection: $store.threshold) {
            ForEach(store.thresholdOptions, id: \.self) { hours in
              Text(store.optionLabel(hours))
                .accessibilityLabel(Text(store.optionAccessibilityLabel(hours)))
                .tag(hours)
            }
          } label: {
            Text("Alert \(partner) if my phone is silent for")
          }
          .pickerStyle(.segmented)
        } header: {
          Text("Alert \(partner) if my phone is silent for:")
        } footer: {
          Text("\(partner) can see this setting.")
        }
        if CheckInsStore.offersOverallOption {
          Section {
            SwitchRow(
              isOn: $store.overallOnly, title: Text("Show \(partner) only an overall state"))
          } footer: {
            Text("Hides the level per module.")
          }
        }
      } else {
        Section {
          Text("Check-ins only matter when you have a partner. Nothing is sent until then.")
          PrimaryButton(title: String(localized: "Add a partner"), action: store.addPartner)
        }
      }
    }
    .navigationTitle(Text("Check-ins"))
    .navigationBarTitleDisplayMode(.inline)
  }
}

/// T4 · Notifications and discreet mode (ON-7, PR-5).
struct T4NotificationsView: View {
  @State private var store: NotificationsStore
  @Environment(\.openURL) private var openURL

  init(store: NotificationsStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      switch store.permission {
      case .denied:
        Section {
          StatusBanner(
            kind: .error, title: String(localized: "Notifications are off."),
            message: String(localized: "Shield help, partner answers and alerts won't reach you."))
          PrimaryButton(title: String(localized: "Open iOS Settings"), action: openSettings)
        }
      case .notDetermined:
        Section {
          Text("Notifications haven't been turned on yet.")
          PrimaryButton(title: String(localized: "Turn on")) {
            Task { await store.turnOn() }
          }
        }
      case .allowed:
        Section {
          LabeledContent {
            Label {
              Text("allowed")
            } icon: {
              Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            }
          } label: {
            Text("Notifications")
          }
        }
      }
      Section {
        SwitchRow(isOn: $store.discreet, title: Text("Discreet"))
      } footer: {
        Text(store.previewLine)
      }
    }
    .navigationTitle(Text("Notifications"))
    .navigationBarTitleDisplayMode(.inline)
    .task { await store.refresh() }
  }

  private func openSettings() {
    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
  }
}

/// T5 · Protection status.
struct T5ProtectionStatusView: View {
  @State private var store: ProtectionStatusStore

  init(store: ProtectionStatusStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      switch store.variant {
      case .checking:
        LoadingRow(verb: String(localized: "Checking shields…"))
      case .ok:
        Section {
          StatusBanner(kind: .success, title: store.summary, message: store.checkedLine)
          repairCount
        }
        rows
        Section {
          SecondaryButton(title: String(localized: "Check now")) { Task { await store.checkNow() } }
        }
      case .repaired:
        Section {
          StatusBanner(kind: .success, title: store.summary, message: store.repairedDetail)
          repairCount
        }
        rows
        Section {
          SecondaryButton(title: String(localized: "Check now")) { Task { await store.checkNow() } }
        }
      case .failed:
        Section {
          StatusBanner(kind: .error, title: store.summary, message: String(localized: "Try these:"))
          Text("1. Check again")
          if store.failedSlot != nil { Text("2. Re-pick \(store.failedName)'s apps") }
          Text("3. Restart the iPhone")
        }
        rows
        Section {
          PrimaryButton(title: String(localized: "Check again")) { Task { await store.checkNow() } }
          if store.failedSlot != nil {
            SecondaryButton(
              title: String(localized: "Re-pick \(store.failedName) apps"), action: store.repick)
          }
        }
      }
    }
    .navigationTitle(Text("Protection"))
    .navigationBarTitleDisplayMode(.inline)
    .sheet(item: $store.repickItem) { item in
      let module = store.app.modules[item.slot] ?? .withDefaults(item.slot)
      M3TargetPickerView(
        store: TargetPickerStore(moduleName: ModuleText.name(module), targets: module.targets),
        onCancel: { store.repickItem = nil },
        onDone: { selection in Task { await store.saveRepick(selection) } })
    }
  }

  @ViewBuilder private var repairCount: some View {
    if let line = store.repairsThisMonthLine {
      Text(line).foregroundStyle(.secondary)
    }
  }

  private var rows: some View {
    Section {
      ForEach(store.rows) { row in
        ReflowRow {
          Text(verbatim: row.name)
        } trailing: {
          Label {
            Text(row.detail)
          } icon: {
            Image(systemName: ProtectionDot.symbol(row.status)).foregroundStyle(
              ProtectionDot.tint(row.status))
          }
          .font(.subheadline)
        }
        .frame(minHeight: 44)
        .fullWidthListSeparator()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(row.name), \(row.detail)"))
      }
    }
  }
}

/// T6 · Protection off takeover (full-screen, no close button; focus starts on the title).
struct T6TakeoverView: View {
  @State private var store: TakeoverStore
  @AccessibilityFocusState private var titleFocused: Bool

  init(store: TakeoverStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        switch store.app.takeoverPhase {
        case .revoked:
          HeroSymbol(name: "shield.slash")
          Text("Protection is off.")
            .font(.largeTitle.bold())
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($titleFocused)
          Text(store.revokedMessage)
          PrimaryButton(title: String(localized: "Turn back on")) {
            Task { await store.turnBackOn() }
          }
          SOSButton(fullWidth: true, action: store.openSOS)
          Button(action: store.notNow) {
            Text("Not now").frame(maxWidth: .infinity, minHeight: 44)
          }
        case .restoring:
          LoadingRow(verb: String(localized: "Putting your shields back…"))
            .padding(.top, 80)
        case .restored:
          StatusBanner(
            kind: .success, title: String(localized: "Protection is back on."),
            message: store.restoredMessage)
          PrimaryButton(title: String(localized: "Go to Home"), action: store.goHome)
        }
      }
      .padding()
    }
    .interactiveDismissDisabled()
    .onAppear { titleFocused = true }
    .fullScreenCover(item: $store.sosContext) { context in
      SOSFlowView(store: SOSStore(app: store.app, context: context))
    }
  }
}

/// T7 · Privacy and about (PR-1, PR-3, PR-6, WB-3). Static content: the field list comes from `PrivacyFacts`.
struct T7PrivacyView: View {
  var body: some View {
    List {
      Section {
        Text("Name · module kinds · levels · states · streak counts · times")
        DisclosureGroup {
          ForEach(PrivacyFacts.outboundFields, id: \.self) { field in
            Text(verbatim: field).font(.caption.monospaced())
          }
        } label: {
          Text("Exact fields")
        }
      } header: {
        Text("Leaves this phone (if paired)")
      }
      Section {
        Text("Apps, sites, your why, reasons, Custom names, urge ratings.")
        Text("No ads, no analytics SDKs.")
      } header: {
        Text("Never leaves")
      }
      Section {
        LabeledContent {
          Text("coming before release")
        } label: {
          Text("Privacy policy")
        }
        LabeledContent {
          Text("not bundled yet")
        } label: {
          Text("Gambling list")
        }
        LabeledContent {
          Text("none (no third-party code)")
        } label: {
          Text("Licences")
        }
      }
    }
    .navigationTitle(Text("Privacy"))
    .navigationBarTitleDisplayMode(.inline)
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("T1-Default") {
    NavigationStack { T1SettingsView(store: SettingsStore(app: PreviewData.model(.protected))) }
  }
  #Preview("T2-SignedOut") {
    NavigationStack { T2AccountView(store: AccountStore(app: PreviewData.model(.soloSocial))) }
  }
  #Preview("T2-SignedIn") {
    NavigationStack { T2AccountView(store: AccountStore(app: PreviewData.model(.protected))) }
  }
  #Preview("T2-Exporting") {
    NavigationStack {
      T2AccountView(store: AccountStore(app: PreviewData.model(.protected), phase: .exporting))
    }
  }
  #Preview("T2-DeleteConfirm") {
    NavigationStack {
      T2AccountView(store: AccountStore(app: PreviewData.model(.protected), phase: .deleteConfirm))
    }
  }
  #Preview("T2-Deleted") {
    NavigationStack {
      T2AccountView(store: AccountStore(app: PreviewData.model(.soloSocial), phase: .deleted))
    }
  }
  #Preview("T3-Default") {
    NavigationStack { T3CheckInsView(store: CheckInsStore(app: PreviewData.model(.protected))) }
  }
  #Preview("T3-NoPartner") {
    NavigationStack { T3CheckInsView(store: CheckInsStore(app: PreviewData.model(.soloSocial))) }
  }
  #Preview("T4-Allowed") {
    NavigationStack {
      T4NotificationsView(store: NotificationsStore(app: PreviewData.model(.protected)))
    }
  }
  #Preview("T4-Denied") {
    NavigationStack {
      T4NotificationsView(store: NotificationsStore(app: PreviewData.model(.notificationsOff)))
    }
  }
  #Preview("T5-OK") {
    NavigationStack {
      T5ProtectionStatusView(store: ProtectionStatusStore(app: PreviewData.model(.protected)))
    }
  }
  #Preview("T5-Repaired") {
    NavigationStack {
      T5ProtectionStatusView(store: ProtectionStatusStore(app: PreviewData.model(.repaired)))
    }
  }
  #Preview("T5-Failed") {
    NavigationStack {
      T5ProtectionStatusView(store: ProtectionStatusStore(app: PreviewData.model(.notProtected)))
    }
  }
  #Preview("T5-Checking") {
    NavigationStack {
      T5ProtectionStatusView(store: ProtectionStatusStore(app: PreviewData.model(.checking)))
    }
  }
  #Preview("T6-Revoked") {
    T6TakeoverView(store: TakeoverStore(app: PreviewData.model(.takeover(.revoked))))
  }
  #Preview("T6-Restoring") {
    T6TakeoverView(store: TakeoverStore(app: PreviewData.model(.takeover(.restoring))))
  }
  #Preview("T6-Restored") {
    T6TakeoverView(store: TakeoverStore(app: PreviewData.model(.takeover(.restored))))
  }
  #Preview("T7-Default") { NavigationStack { T7PrivacyView() } }
#endif
