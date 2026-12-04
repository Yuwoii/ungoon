import SwiftUI
import UngoonCore

/// O1–O6 as one full-screen flow (no tab bar, no account).
struct OnboardingFlowView: View {
  @State private var store: OnboardingStore
  @Environment(\.scenePhase) private var scenePhase

  init(store: OnboardingStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    NavigationStack {
      Group {
        switch store.step {
        case .explainer: O1ExplainerView(store: store)
        case .authorization:
          O2AuthorizationView(store: AuthorizationStore(app: store.app)) { status in
            store.authorizationFinished(status)
          }
        case .denied, .resume: O3ScreenTimeOffView(store: store)
        case .modules: O4ModuleSetupView(store: store)
        case .why: O5WhyView(store: store)
        case .applying, .result: O6ApplyingView(store: store)
        }
      }
      .sheet(item: $store.pickerItem) { item in
        M3TargetPickerView(
          store: TargetPickerStore(
            moduleName: store.name(item.slot), targets: store.drafts[item.slot]?.targets ?? .empty),
          onCancel: { store.pickerItem = nil },
          onDone: { selection in
            store.savePick(selection)
            if store.step == .result { Task { await store.retryFailed() } }
          })
      }
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active { Task { await store.recheckAccess() } }
    }
  }
}

// MARK: O1

struct O1ExplainerView: View {
  let store: OnboardingStore

  var body: some View {
    @Bindable var store = store
    VStack(spacing: 16) {
      TabView(selection: $store.page) {
        page(
          symbol: "shield.lefthalf.filled",
          title: String(localized: "A pause before the apps that pull you in."),
          text: String(
            localized:
              """
              \(AppBrand.name) puts a pause, a wait or a lock in front of the apps and sites you \
              pick. You choose how strict, separately for social, gaming, gambling and porn.
              """
          )
        )
        .tag(0)
        page(
          symbol: "lock.shield", title: String(localized: "What you pick stays here."),
          text: String(
            localized:
              """
              Apple hands \(AppBrand.name) sealed tokens, not app names. Which apps and sites you \
              block never leave this phone. A partner, if you add one, sees levels, streaks and \
              states. No apps, no sites, no screenshots.
              """
          )
        )
        .tag(1)
        page(
          symbol: "hands.clap", title: String(localized: "You can switch this off."),
          text: String(
            localized:
              """
              Apple lets you turn off Screen Time access in Settings at any time. \
              \(AppBrand.name) can't stop that. If you have a partner, they'll be told. That's \
              the deal. Next, Apple asks you to allow Screen Time access with Face ID or your \
              passcode.
              """
          )
        )
        .tag(2)
      }
      .tabViewStyle(.page(indexDisplayMode: .always))
      .indexViewStyle(.page(backgroundDisplayMode: .always))
      if store.page == OnboardingStore.pageCount - 1 {
        PrimaryButton(title: String(localized: "Continue"), action: store.next)
      } else {
        PrimaryButton(title: String(localized: "Next"), action: store.next)
      }
    }
    .padding()
    .toolbar {
      if store.page < OnboardingStore.pageCount - 1 {
        ToolbarItem(placement: .primaryAction) {
          Button(action: store.skip) { Text("Skip") }
            .accessibilityLabel(Text("Skip to the last page"))
        }
      }
    }
  }

  private func page(symbol: String, title: String, text: String) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        HeroSymbol(name: symbol)
        Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
        Text(text)
      }
      .padding(.bottom, 48)
    }
  }
}

// MARK: O3

struct O3ScreenTimeOffView: View {
  let store: OnboardingStore

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        if store.step == .resume {
          StatusBanner(kind: .success, title: String(localized: "Screen Time access is on."))
          Text("You turned it on in Settings. Let's pick what to block.")
          PrimaryButton(title: String(localized: "Resume setup")) { store.step = .modules }
          Button {
            store.app.completeOnboarding()
          } label: {
            Text("Not now").frame(maxWidth: .infinity, minHeight: 44)
          }
        } else {
          Text("Screen Time is off.").font(.title2.bold()).accessibilityAddTraits(.isHeader)
          Text("Without it, \(AppBrand.name) can't put anything in front of your apps.")
          Text("Still works without it:").font(.headline)
          VStack(alignment: .leading, spacing: 6) {
            Label {
              Text("SOS and the urge timer")
            } icon: {
              Image(systemName: "lifepreserver")
            }
            Label {
              Text("Your why note")
            } icon: {
              Image(systemName: "heart.text.square")
            }
            Label {
              Text("A partner and pings")
            } icon: {
              Image(systemName: "person.2")
            }
          }
          DisclosureGroup {
            Text(
              "Open Settings › Screen Time and allow \(AppBrand.name) under apps with Screen Time access."
            )
            .font(.subheadline)
          } label: {
            Text("How to turn it on in Settings")
          }
          PrimaryButton(title: String(localized: "Try again"), action: store.retryAuthorization)
          SecondaryButton(
            title: String(localized: "Continue without blocking"),
            action: store.continueWithoutBlocking)
        }
      }
      .padding()
    }
  }
}

// MARK: O4

struct O4ModuleSetupView: View {
  let store: OnboardingStore

  var body: some View {
    @Bindable var store = store
    VStack(spacing: 0) {
      List {
        Section {
          Text("What do you want help with?").font(.title2.bold()).accessibilityAddTraits(.isHeader)
          Text("Levels are suggestions; change them any time.").foregroundStyle(.secondary)
        }
        if !store.hasAccess {
          Section {
            StatusBanner(
              kind: .warning, title: String(localized: "Needs Screen Time access."),
              message: String(localized: "Levels can't be set yet."),
              actionTitle: String(localized: "Turn on Screen Time access"),
              action: store.retryAuthorization)
          }
        }
        Section {
          ForEach(store.orderedSlots, id: \.self) { slot in
            if let module = store.drafts[slot] { row(module) }
          }
          if store.hasAccess, store.canAddCustom {
            Button {
              store.isAddingCustom = true
            } label: {
              Label {
                Text("Custom")
              } icon: {
                Image(systemName: "plus")
              }.frame(minHeight: 44)
            }
          }
        }
        if store.hasAccess, store.orderedSlots.contains(where: store.needsLockPeriod) {
          Section {
            Text("Or add a partner later: they approve unlocks instead.")
              .font(.footnote)
              .foregroundStyle(.secondary)
          }
        }
      }
      PrimaryButton(title: store.protectTitle, isEnabled: store.canProtect, action: store.protect)
        .padding()
    }
    .alert(Text("Custom module"), isPresented: $store.isAddingCustom) {
      TextField(text: $store.customLabel, prompt: Text("e.g. Shopping")) { Text("Name") }
        .accessibilityLabel(Text("Name"))
      Button {
        store.addCustom()
      } label: {
        Text("Add")
      }
      Button(role: .cancel) {
      } label: {
        Text("Cancel")
      }
    } message: {
      Text("The name stays on this phone. Your partner sees “Custom 1”.")
    }
    .confirmationDialog(
      Text("Lock period"), isPresented: $store.isLockDialogPresented, titleVisibility: .visible,
      presenting: store.lockItem
    ) { item in
      ForEach(RuleConstants.lockPeriodPresetDays, id: \.self) { days in
        Button {
          store.setLockPeriod(item.slot, days: days)
        } label: {
          Text("\(days) days")
        }
      }
    } message: { _ in
      Text("You can't shorten or end it early.")
    }
  }

  @ViewBuilder private func row(_ module: Module) -> some View {
    @Bindable var store = store
    let slot = module.id
    VStack(alignment: .leading, spacing: 8) {
      // Explicit key-path member call: a Binding to a computed subscript, no hand-written Binding closures.
      SwitchRow(
        isOn: $store[dynamicMember: \OnboardingStore.[enabled: slot]],
        accessibilityLabel: Text(
          "\(ModuleText.name(module)), \(ModuleText.levelName(module.level))")
      ) {
        ReflowStack {
          Text(ModuleText.name(module)).font(.headline)
          if store.hasAccess {
            LevelBadge(level: module.level)
          } else {
            Text("needs access").font(.caption).foregroundStyle(.secondary)
          }
        }
      }
      .disabled(!store.hasAccess)
      if module.isEnabled, store.hasAccess {
        Button {
          store.pickerItem = SlotItem(slot: slot)
        } label: {
          Text(store.targetsLine(module)).tapTarget()
        }
        if store.needsLockPeriod(slot) {
          StatusBanner(
            kind: .warning,
            title: String(localized: "Lockdown without a partner needs a lock period."))
          ReflowStack {
            Button {
              store.askLockPeriod(slot)
            } label: {
              Text("Set lock period").tapTarget()
            }
            .buttonStyle(.bordered)
            Button {
              store.lower(slot)
            } label: {
              Text("Lower").tapTarget()
            }
            .buttonStyle(.bordered)
          }
        }
      }
    }
  }
}

// MARK: O5

struct O5WhyView: View {
  let store: OnboardingStore

  var body: some View {
    @Bindable var store = store
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text("Why are you doing this?").font(.title2.bold()).accessibilityAddTraits(.isHeader)
        Text("Future you will read this in a weak moment. Stays on this phone.").foregroundStyle(
          .secondary)
        TextField(
          text: $store.whyDraft,
          prompt: Text("e.g. “I want my evenings back for Lea and climbing.”"),
          axis: .vertical
        ) {
          Text("Your why")
        }
        .lineLimit(4...10)
        .textFieldStyle(.roundedBorder)
        .accessibilityLabel(Text("Your why"))
        .accessibilityLabel(Text("Your why. Stays on this phone."))
        Text("\(String(store.whyCount))/\(String(AppModel.whyLimit))")
          .font(.caption.monospacedDigit())
          .foregroundStyle(store.isWhyTooLong ? Color.red : Color.secondary)
          .frame(maxWidth: .infinity, alignment: .trailing)
        if store.isWhyTooLong {
          Text("That's over 1,000 characters.").foregroundStyle(.red).font(.footnote)
        } else if !store.whyDraft.isEmpty {
          Label {
            Text("Never uploaded, never shown to your partner.")
          } icon: {
            Image(systemName: "checkmark.seal")
          }
          .font(.footnote)
        }
        PrimaryButton(
          title: String(localized: "Save"),
          isEnabled: !store.whyDraft.isEmpty && !store.isWhyTooLong
        ) {
          Task { await store.saveWhy() }
        }
      }
      .padding()
    }
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button {
          Task { await store.skipWhy() }
        } label: {
          Text("Skip")
        }
      }
    }
  }
}

// MARK: O6

struct O6ApplyingView: View {
  let store: OnboardingStore

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        if store.isApplying {
          Text("Applying protection…").font(.title2.bold()).accessibilityAddTraits(.isHeader)
          rows
          Text("Checking that iOS really put the shields in place.").foregroundStyle(.secondary)
        } else if store.showsProtectedResult {
          HeroSymbol(name: "checkmark.shield")
          Text("You're protected.").font(.title2.bold()).accessibilityAddTraits(.isHeader)
          Text(
            "\(store.enabledDrafts.count) modules are on. Try opening one of your picked apps to see the shield."
          )
          PrimaryButton(title: String(localized: "Go to Home"), action: store.finish)
          Text("Add a partner later in the Partner tab.").font(.footnote).foregroundStyle(
            .secondary)
        } else {
          StatusBanner(
            kind: .warning,
            title: String(localized: "\(store.unprotectedSlots.count) modules aren't protected.")
          )
          rows
          if let first = store.failedSlots.first {
            Text("iOS didn't apply \(store.name(first))'s shield. Re-pick its apps, or try again.")
            PrimaryButton(title: String(localized: "Try again")) {
              Task { await store.retryFailed() }
            }
            SecondaryButton(
              title: String(localized: "Re-pick \(store.name(first)) apps"),
              action: store.repickFailed)
          }
          if let first = store.unpickedSlots.first {
            Text(
              "Nothing is picked for \(store.name(first)) yet. Pick its apps now, or later from Home."
            )
            if store.failedSlots.isEmpty {
              PrimaryButton(
                title: String(localized: "Pick \(store.name(first)) apps"),
                action: store.pickUnpicked)
            } else {
              SecondaryButton(
                title: String(localized: "Pick \(store.name(first)) apps"),
                action: store.pickUnpicked)
            }
          }
          SecondaryButton(title: String(localized: "Continue anyway (Home)"), action: store.finish)
        }
      }
      .padding()
    }
  }

  private var rows: some View {
    VStack(alignment: .leading, spacing: 8) {
      ForEach(store.enabledDrafts) { module in
        let state = store.applyStates[module.id] ?? .waiting
        ReflowRow {
          HStack {
            stateIcon(state)
            Text(ModuleText.name(module))
          }
        } trailing: {
          Text(stateText(state)).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(ModuleText.name(module)) \(stateText(state))"))
      }
    }
  }

  @ViewBuilder private func stateIcon(_ state: OnboardingStore.ApplyState) -> some View {
    switch state {
    case .waiting: Image(systemName: "circle").foregroundStyle(.secondary)
    case .checking: ProgressView()
    case .applied: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
    case .failed: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
    case .needsTargets: Image(systemName: "minus.circle").foregroundStyle(.secondary)
    }
  }

  private func stateText(_ state: OnboardingStore.ApplyState) -> String {
    switch state {
    case .waiting: String(localized: "waiting")
    case .checking: String(localized: "checking")
    case .applied: String(localized: "protected")
    case .failed: String(localized: "not protected")
    case .needsTargets: String(localized: "no targets yet")
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("O1-Page1") {
    NavigationStack { O1ExplainerView(store: OnboardingStore(app: PreviewData.model(.fresh))) }
  }

  #Preview("O1-Page2") {
    let store = OnboardingStore(app: PreviewData.model(.fresh))
    store.page = 1
    return NavigationStack { O1ExplainerView(store: store) }
  }

  #Preview("O1-Page3") {
    let store = OnboardingStore(app: PreviewData.model(.fresh))
    store.page = 2
    return NavigationStack { O1ExplainerView(store: store) }
  }

  #Preview("O3-Denied") {
    O3ScreenTimeOffView(store: OnboardingStore(app: PreviewData.model(.fresh), step: .denied))
  }

  #Preview("O3-Resume") {
    O3ScreenTimeOffView(
      store: OnboardingStore(app: PreviewData.model(.freshApproved), step: .resume))
  }

  #Preview("O4-Default") {
    let store = OnboardingStore(app: PreviewData.model(.freshApproved), step: .modules)
    store.setEnabled(.social, true)
    store.setEnabled(.gaming, true)
    return NavigationStack { O4ModuleSetupView(store: store) }
  }

  #Preview("O4-NeedsLockPeriod") {
    let store = OnboardingStore(app: PreviewData.model(.freshApproved), step: .modules)
    store.setEnabled(.porn, true)
    return NavigationStack { O4ModuleSetupView(store: store) }
  }

  #Preview("O4-NoAccess") {
    NavigationStack {
      O4ModuleSetupView(store: OnboardingStore(app: PreviewData.model(.fresh), step: .modules))
    }
  }

  #Preview("O5-Empty") {
    NavigationStack {
      O5WhyView(store: OnboardingStore(app: PreviewData.model(.freshApproved), step: .why))
    }
  }

  #Preview("O5-Filled") {
    let store = OnboardingStore(app: PreviewData.model(.freshApproved), step: .why)
    store.whyDraft = "I lost 600 francs in March. I want to save for the flat instead."
    return NavigationStack { O5WhyView(store: store) }
  }

  #Preview("O6-Applying") {
    let store = OnboardingStore(app: PreviewData.model(.freshApproved), step: .applying)
    store.setEnabled(.social, true)
    store.setEnabled(.gaming, true)
    store.applyStates = [.social: .applied, .gaming: .checking]
    return O6ApplyingView(store: store)
  }

  #Preview("O6-Protected") {
    let store = OnboardingStore(app: PreviewData.model(.freshApproved), step: .result)
    store.setEnabled(.social, true)
    store.applyStates = [.social: .applied]
    return O6ApplyingView(store: store)
  }

  #Preview("O6-Partial") {
    let store = OnboardingStore(app: PreviewData.model(.freshApproved), step: .result)
    store.setEnabled(.social, true)
    store.setEnabled(.gaming, true)
    store.applyStates = [.social: .applied, .gaming: .failed]
    return O6ApplyingView(store: store)
  }

  #Preview("O6-Partial-NoTargets") {
    let store = OnboardingStore(app: PreviewData.model(.freshApproved), step: .result)
    store.setEnabled(.social, true)
    store.setEnabled(.gaming, true)
    store.applyStates = [.social: .applied, .gaming: .needsTargets]
    return O6ApplyingView(store: store)
  }
#endif
