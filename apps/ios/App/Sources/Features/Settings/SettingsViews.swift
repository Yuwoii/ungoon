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
      Group {
        // SO-1: the same "Get help" label and destination (X1) as on Home, drawn as a row (wireframes T1).
        Section {
          GetHelpButton(style: .link, action: store.openHelp)
        }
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
          // SQ-1: → K1 (K1-None offers Start and Join, also signed out and without a partner).
          NavigationLink {
            K1SquadHomeView(store: SquadStore(app: store.app))
          } label: {
            LabeledContent {
              if let value = store.squadEntry.settingsValue { Text(verbatim: value) }
            } label: {
              Text("Squad")
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: store.squadEntry.settingsSpoken))
          }
        }
        Section {
          NavigationLink {
            T7PrivacyView(store: EraseNotesStore(app: store.app))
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
          .foregroundStyle(.secondaryText)
        }
        #if DEBUG
          if store.hasFakes { debugSection }
        #endif
        #if DEBUG || DEBUG_TESTFLIGHT
          testFlightDebugSection
        #endif
      }
      .hearthRows()
    }
    .hearthGround()
    .labeledContentStyle(.readable)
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
        Button {
          Task { await store.scheduleCheckInReminderSoon() }
        } label: {
          Text(verbatim: "Check-in reminder after 2 min")
        }
        .disabled(!store.canScheduleCheckInReminderSoon)
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: store.tokenExpirySummary)
          ForEach(Array(store.tokenExpiryLines().enumerated()), id: \.offset) { _, line in
            Text(verbatim: line)
              .font(.footnote)
              .foregroundStyle(.secondaryText)
          }
        }
        .accessibilityElement(children: .combine)
        // A segmented row (06 Wireframes T1). Inside a Form a segmented Picker hides its label, so the label is
        // drawn above it; VoiceOver still reads the Picker's own (hidden) label, so the visible copy is hidden.
        VStack(alignment: .leading, spacing: Spacing.xs) {
          Text(verbatim: "Block-screen style")
            .accessibilityHidden(true)
          Picker(selection: $store.shieldStyleVariant) {
            ForEach(SettingsStore.shieldStyleOptions, id: \.self) { variant in
              Text(verbatim: SettingsStore.shieldStyleLabel(variant)).tag(variant)
            }
          } label: {
            Text(verbatim: "Block-screen style")
          }
          .pickerStyle(.segmented)
          .labelsHidden()
        }
        NavigationLink {
          ShieldPreviewBoard(variant: store.shieldStyleVariant)
        } label: {
          Text(verbatim: "Preview block screen")
        }
      } header: {
        Text(verbatim: "Debug").foregroundStyle(.secondaryText)
      } footer: {
        Text(
          verbatim:
            "TestFlight only. \"Opens left today = 0\" uses up today's opens of every Pause first module. "
            + "\"Check-in reminder after 2 min\" needs a partner and notifications; leave Loggout closed until it "
            + "arrives (opening it checks in and moves the reminder back to 30 h). Pairing is simulated until the "
            + "partner service ships, so on a TestFlight build this row stays off. \"Token expiries\" counts "
            + "iOS token-expiry messages and how many modules refreshed or need re-picking (no app or site data). "
            + "\"Block-screen style\" changes only the block screens and the block-screen preview, never the app. "
            + "\"Preview block screen\" shows S1–S3 in any style without changing the switch. "
            + "iOS may keep a block screen it has already built until it asks again: reopen the blocked app to see "
            + "the new style."
        )
        .foregroundStyle(.secondaryText)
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
            Text(verbatim: "Simulate: shield second button (Pause first)")
          }
        }
        if store.canSimulateSafariSwitch {
          Button {
            Task { await store.simulateSafariSwitch(on: false) }
          } label: {
            Text(verbatim: "Simulate: Safari list switched off in Settings")
          }
          Button {
            Task { await store.simulateSafariSwitch(on: true) }
          } label: {
            Text(verbatim: "Simulate: Safari list switched on in Settings")
          }
          Button {
            Task { await store.simulateSafariReloadFault() }
          } label: {
            Text(verbatim: "Simulate: Safari list fails to load")
          }
        }
        SwitchRow(isOn: $store.isFakeOffline, title: Text(verbatim: "Fake backend offline"))
      } header: {
        Text(verbatim: "DEBUG · fakes").foregroundStyle(.secondaryText)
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
      Group {
        switch store.phase {
        case .exporting:
          LoadingRow(verb: String(localized: "Collecting what our server holds about you…"))
        case .deleted:
          Section {
            StatusBanner(
              kind: .success, title: String(localized: "Your account is being deleted."),
              message: String(
                localized: "You're signed out. \(AppBrand.name) keeps working on this phone."))
            appleRevokeHint
            PrimaryButton(title: String(localized: "OK"), action: store.acknowledge)
          }
        case .eraseFailed:
          Section {
            StatusBanner(
              kind: .error, title: String(localized: "Your account is being deleted."),
              message: String(
                localized: "Your notes and photos on this phone couldn't be erased. Try again."))
            appleRevokeHint
            PrimaryButton(title: String(localized: "Try again"), action: store.retryErase)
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
                "No account. Nothing is sent to \(AppBrand.name). You only need one to pair with a partner."
              )
              PrimaryButton(title: String(localized: "Sign in to pair"), action: store.signInToPair)
            }
          }
        }
      }
      .hearthRows()
    }
    .hearthGround()
    .labeledContentStyle(.readable)
    .navigationTitle(Text("Account"))
    .navigationBarTitleDisplayMode(.inline)
    // ON-5 (build 8): "Sign in to pair" continues to P3 after the name, as from the Partner tab.
    .sheet(item: $store.sheet, onDismiss: store.sheetDismissed) { sheet in
      switch sheet {
      case .signIn:
        P2SignInView(store: SignInStore(app: store.app), onDone: store.signInFinished).holdsPartnerConsent()
      case .invite:
        P3InviteView(store: InviteStore(app: store.app)).holdsPartnerConsent()
      }
    }
    .sheet(isPresented: $store.isNameEditPresented) {
      P2SignInView(store: SignInStore(app: store.app, phase: .displayName)) {
        store.isNameEditPresented = false
      }
      .holdsPartnerConsent()
    }
    .sheet(isPresented: isDeleteConfirming) {
      deleteConfirm.holdsPartnerConsent()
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
      Text(store.methodLine).foregroundStyle(.secondaryText)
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
      Button(role: .destructive, action: store.askDelete) {
        Text("Delete account").foregroundStyle(Color.errorText)
      }
      .accessibilityLabel(Text("Delete account and data"))
    }
  }

  /// Guideline 5.1.1(v): the Apple sign-in could not be removed, so say how to do it by hand. No button.
  @ViewBuilder private var appleRevokeHint: some View {
    if store.appleRevokeHint {
      Text(AccountStore.appleRevokeHintMessage)
        .font(.subheadline)
        .foregroundStyle(.secondaryText)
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
          .tint(Color.emergencyFill)
          if store.appleSheetClosed {
            // PR-4: the Apple sheet was closed (or iOS could not show it, e.g. no Apple Account on this phone), so
            // there is a second way that skips it; T2-Deleted then says how to remove the Apple sign-in by hand.
            Text(AccountStore.appleSheetClosedMessage)
              .font(.subheadline)
              .foregroundStyle(.secondaryText)
            SecondaryButton(
              title: String(localized: "Delete without Apple confirmation"),
              isEnabled: store.phase != .deleting, role: .destructive
            ) {
              Task { await store.deleteWithoutApple() }
            }
          }
        }
        .padding()
      }
      .hearthGround()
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

/// T4 · Notifications and discreet mode (ON-7, PR-5).
struct T4NotificationsView: View {
  @State private var store: NotificationsStore
  @Environment(\.openURL) private var openURL

  init(store: NotificationsStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      Group {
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
              // A plain HStack, not a `Label`: as a List row's value a `Label` left about 130 pt of blank card under
              // the one row (T4-Allowed).
              HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(StatusTone.ok.graphicColor)
                  .accessibilityHidden(true)
                Text("allowed")
              }
            } label: {
              Text("Notifications")
            }
          }
        }
        Section {
          SwitchRow(isOn: $store.discreet, title: Text("Discreet"))
        } footer: {
          Text(store.previewLine).foregroundStyle(.secondaryText)
        }
      }
      .hearthRows()
    }
    .hearthGround()
    .labeledContentStyle(.readable)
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
      Group {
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
            ForEach(store.failedSteps, id: \.self) { step in Text(verbatim: step) }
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
      .hearthRows()
    }
    .hearthGround()
    .navigationTitle(Text("Protection"))
    .navigationBarTitleDisplayMode(.inline)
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
  }

  @ViewBuilder private var repairCount: some View {
    if let line = store.repairsThisMonthLine {
      Text(line).foregroundStyle(.secondaryText)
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
  /// The phone's light/dark setting, passed into the Get help cover (X2 forces dark inside it).
  @Environment(\.colorScheme) private var colorScheme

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
          GetHelpButton(style: .prominent, action: store.openHelp)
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
    .hearthGround()
    .interactiveDismissDisabled()
    .onAppear { titleFocused = true }
    .fullScreenCover(item: $store.helpContext) { context in
      GetHelpView(store: GetHelpStore(app: store.app, context: context), phoneColorScheme: colorScheme)
        .holdsPartnerConsent()
    }
  }
}

/// T7 · Privacy and about (PR-1, PR-3, PR-4, PR-6, WB-3). The field list comes from `PrivacyFacts`; the erase row
/// runs the one private-journal erase (`EraseNotesStore`, T7-EraseNotes / T7-Erased).
struct T7PrivacyView: View {
  @State private var store: EraseNotesStore
  /// "Exact fields" is open.
  @State private var showsFields = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// PA-8: "Show module kinds to {partner}".
  @State private var kinds: ModuleKindsSwitchStore

  init(store: EraseNotesStore) {
    _store = State(initialValue: store)
    _kinds = State(initialValue: ModuleKindsSwitchStore(app: store.app))
  }

  /// The erase row's id: T7-Erased scrolls it (and the banner and "OK" above it) into view.
  private static let eraseRowID = "t7.erase"

  var body: some View {
    ScrollViewReader { proxy in
      list
        // T7-Erased / T7-EraseFailed appear in the last section, under the fold and behind the tab bar when the
        // sheet closes (Mac walk W-13: "OK" was hidden): bring the section's end into view.
        .onChange(of: store.phase) { _, phase in
          guard phase == .erased || phase == .failed else { return }
          withAnimation { proxy.scrollTo(Self.eraseRowID, anchor: .bottom) }
        }
    }
  }

  private func toggleFields() {
    if reduceMotion {
      showsFields.toggle()
    } else {
      withAnimation { showsFields.toggle() }
    }
  }

  private var list: some View {
    List {
      Group {
        Section {
          Text("Name · module kinds · levels · states · streak counts · times")
          // Our own row, not a `DisclosureGroup`: in a List its chevron accessory was a second, unlabelled button.
          Button(action: toggleFields) {
            HStack {
              Text("Exact fields")
              Spacer()
              Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondaryText)
                .rotationEffect(.degrees(showsFields ? 90 : 0))
                .accessibilityHidden(true)
            }
            // No extra minHeight: a List row is already at least 44 pt, and the frame made this row taller than its
            // siblings.
            .contentShape(Rectangle())
          }
          .foregroundStyle(Color.bodyText)
          .accessibilityValue(showsFields ? Text("Expanded") : Text("Collapsed"))
          if showsFields {
            ForEach(PrivacyFacts.outboundFields, id: \.self) { field in
              Text(verbatim: field).font(.caption.monospaced())
            }
          }
        } header: {
          Text("Leaves this phone (if signed in)").foregroundStyle(.secondaryText)
        }
        Section {
          Text(
            "Apps, sites, your why and its photos and videos, reasons, Custom names, urge answers."
          )
          Text("No ads, no analytics SDKs.")
        } header: {
          Text("Never sent to \(AppBrand.name)").foregroundStyle(.secondaryText)
        }
        if kinds.isVisible { kindsSection }
        Section {
          // R2-3: no placeholder. The row appears once the build carries the policy address (R2-12).
          if let policy = store.privacyPolicy {
            Link(destination: policy) {
              Text("Privacy policy")
            }
          }
          // App Review 1.2 / 1.5: the published contact, for everyone (not only from a squad).
          if let address = AppBrand.contactEmail, let url = URL(string: "mailto:\(address)") {
            Link(destination: url) {
              LabeledContent {
                Text(verbatim: address)
              } label: {
                Text("Contact")
              }
            }
          }
          LabeledContent {
            Text(PrivacyFacts.gamblingListLine())
          } label: {
            Text("Gambling list")
          }
          // The bundled website lists are third-party data with their own notices (MIT; ESBK / Gespa, PF-29).
          NavigationLink {
            LicencesView(store: LicencesStore(app: store.app))
          } label: {
            Text("Licences")
          }
        }
        // T7-Erased sits right at the erase row, where the user is when the sheet closes (the row is the last section,
        // so a banner at the top was off screen, at AX sizes always). The banner announces itself when it appears.
        Section {
          if store.phase == .erased {
            StatusBanner(
              kind: .success, title: String(localized: "Erased from this phone."),
              message: String(localized: "Your why is empty now."))
            PrimaryButton(title: String(localized: "OK"), action: store.acknowledge)
          }
          if store.phase == .failed {
            StatusBanner(kind: .error, title: String(localized: "Couldn't erase it. Try again."))
          }
          Button(role: .destructive, action: store.askErase) {
            // The system's destructive red is only 3.6:1 on white; `errorText` is 6.5:1.
            Text("Erase notes and photos on this phone")
              .foregroundStyle(Color.errorText)
              .frame(minHeight: 44)
          }
          .accessibilityHint(Text("Can't be undone."))
          .id(Self.eraseRowID)
        }
      }
      .hearthRows()
    }
    .hearthGround()
    .labeledContentStyle(.readable)
    .navigationTitle(Text("Privacy"))
    .navigationBarTitleDisplayMode(.inline)
    .sheet(isPresented: isEraseConfirming) {
      eraseConfirm.holdsPartnerConsent()
    }
  }

  /// PA-8: withdraw at once, or agree through P10-Ask.
  private var kindsSection: some View {
    Section {
      Toggle(isOn: isKindsSwitchOn) {
        Text(kinds.title)
      }
      .frame(minHeight: 44)
      .sheet(isPresented: $kinds.isAsking) {
        ModuleKindsAskView(store: ModuleKindsAskStore(app: kinds.app, context: .settings)) {
          kinds.isAsking = false
        }
        .holdsPartnerConsent()
      }
      if let unsaved = kinds.unsavedText {
        StatusBanner(kind: .warning, title: unsaved)
      }
    } footer: {
      Text(kinds.footer).foregroundStyle(.secondaryText)
    }
  }

  /// On while P10-Ask is open, so closing it without an answer visibly moves the switch back.
  private var isKindsSwitchOn: Binding<Bool> {
    Binding(get: { kinds.isAsking || kinds.isOn }, set: { kinds.isOn = $0 })
  }

  private var isEraseConfirming: Binding<Bool> {
    Binding(
      get: { store.phase == .confirming },
      set: { if !$0 { store.cancel() } })
  }

  /// T7-EraseNotes: names what goes and what stays (wireframes T7-EraseNotes).
  private var eraseConfirm: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          Text(
            "This erases from this phone: your why notes, why photos and videos, Commit reasons, urge answers and your weekly squad answer."
          )
          Text("Stays: modules, levels, streaks, your account.")
          Text("This can't be undone.").bold()
          // emergencyFill, not system red: white on #FF3B30 is about 3.5:1 (Controls.swift).
          PrimaryButton(title: String(localized: "Erase"), role: .destructive, action: store.erase)
            .tint(Color.emergencyFill)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .hearthGround()
      .navigationTitle(Text("Erase from this phone?"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(action: store.cancel) { Text("Cancel") }
        }
      }
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("T1-Default") {
    NavigationStack { T1SettingsView(store: SettingsStore(app: PreviewData.model(.protected))) }
  }
  #Preview("T1-Debug-TokenExpiries") {
    NavigationStack { T1SettingsView(store: SettingsStore(app: PreviewData.tokenExpiredModel())) }
  }
  #Preview("T1-Debug-BlockScreenStyleB") {
    NavigationStack {
      T1SettingsView(store: SettingsStore(app: PreviewData.shieldStyleModel(.b)))
    }
  }
  #Preview("T1-Debug-BlockScreenStylePlain") {
    NavigationStack {
      T1SettingsView(store: SettingsStore(app: PreviewData.shieldStyleModel(.plain)))
    }
  }
  #Preview("T1-NoPartner") {
    NavigationStack { T1SettingsView(store: SettingsStore(app: PreviewData.model(.soloSocial))) }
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
  #Preview("T2-DeleteConfirm-AppleSheetClosed") {
    NavigationStack {
      T2AccountView(
        store: AccountStore(
          app: PreviewData.model(.protected), phase: .deleteConfirm, appleSheetClosed: true))
    }
  }
  #Preview("T2-Deleted-AppleHint") {
    NavigationStack {
      T2AccountView(
        store: AccountStore(
          app: PreviewData.model(.soloSocial), phase: .deleted, appleRevokeHint: true))
    }
  }
  #Preview("T2-EraseFailed") {
    NavigationStack {
      T2AccountView(store: AccountStore(app: PreviewData.model(.soloSocial), phase: .eraseFailed))
    }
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
  #Preview("T7-Default") {
    NavigationStack { T7PrivacyView(store: EraseNotesStore(app: PreviewData.model(.protected))) }
  }
  #Preview("T7-EraseNotes") {
    NavigationStack {
      T7PrivacyView(
        store: EraseNotesStore(app: PreviewData.model(.protected), phase: .confirming))
    }
  }
  #Preview("T7-Erased") {
    NavigationStack {
      T7PrivacyView(store: EraseNotesStore(app: PreviewData.model(.protected), phase: .erased))
    }
  }
  #Preview("T7-EraseFailed") {
    NavigationStack {
      T7PrivacyView(store: EraseNotesStore(app: PreviewData.model(.protected), phase: .failed))
    }
  }
#endif
