import SwiftUI
import UngoonCore

/// The root-level screen stores, created once per scene instead of on every RootView / MainTabView body pass
/// (a tab switch or an onboarding change re-evaluates those bodies; the children keep only their first store anyway).
final class RootScreens {
  let app: AppModel

  init(app: AppModel) { self.app = app }

  private(set) lazy var onboarding = OnboardingStore(app: app)
  private(set) lazy var home = HomeStore(app: app)
  private(set) lazy var partnerHub = PartnerHubStore(app: app)
  private(set) lazy var settings = SettingsStore(app: app)
  private(set) lazy var takeover = TakeoverStore(app: app)
}

/// Root navigation: the first run (O1, two intro pages; FL-01) until it is finished, then the three-tab bar
/// (M1 · P1 · T1) on Home (M1-Start for a fresh user). Nothing here asks for Screen Time (ON-1): that happens just in
/// time from Home (FL-01b, `ScreenTimeAccessGate`).
/// T6 (protection off takeover) and X1 (Get help) are full-screen covers reachable from
/// anywhere. X1 is one cover for every entry (`AppModel.helpPresentation`).
struct RootView: View {
  @Bindable private var model: AppModel
  @State private var screens: RootScreens
  @Environment(\.scenePhase) private var scenePhase
  /// The phone's light/dark setting, read here outside the Get help cover and passed in (X2 forces dark inside it).
  @Environment(\.colorScheme) private var colorScheme

  init(model: AppModel) {
    self.model = model
    _screens = State(initialValue: RootScreens(app: model))
  }

  var body: some View {
    Group {
      if model.onboardingComplete {
        MainTabView(model: model, screens: screens)
      } else {
        OnboardingFlowView(store: screens.onboarding)
      }
    }
    // Hearth (§2.2): SF Pro Rounded everywhere. Covers and sheets set it again inside their own root.
    .hearthTypography()
    // §10: private content is hidden in the app switcher. Covers and sheets apply it again inside their own root.
    .privateContentShield()
    .fullScreenCover(isPresented: $model.isTakeoverPresented, onDismiss: model.offerPartnerConsent) {
      T6TakeoverView(store: screens.takeover).hearthTypography()
    }
    .fullScreenCover(item: $model.helpPresentation, onDismiss: model.offerPartnerConsent) { context in
      // GetHelpView sets the rounded design itself (it also forces X2 dark, from the phone's scheme passed in here).
      GetHelpView(store: GetHelpStore(app: model, context: context), phoneColorScheme: colorScheme)
    }
    .sheet(item: $model.prePrompt, onDismiss: model.offerPartnerConsent) { trigger in
      O7PrePromptView(store: PrePromptStore(trigger: trigger, app: model)).hearthTypography()
    }
    .sheet(item: $model.partnerConsentPrompt, onDismiss: model.partnerConsentPromptDismissed) { prompt in
      PartnerConsentPromptView(model: model, prompt: prompt).hearthTypography()
    }
    // For `holdsPartnerConsent()`, inside every sheet and cover too.
    .environment(model)
    .task { await model.launch() }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active { Task { await model.refresh() } }
      if phase == .background { model.noteBackgrounded() }
    }
  }
}

/// Home · Partner · Settings (wireframes §1, W-Q4). Get help is a pill on Home, not a tab.
struct MainTabView: View {
  @Bindable var model: AppModel
  let screens: RootScreens

  var body: some View {
    TabView(selection: $model.selectedTab) {
      Tab("Home", systemImage: "shield.lefthalf.filled", value: AppTab.home) {
        NavigationStack(path: $model.homePath) { M1HomeView(store: screens.home) }
      }
      Tab("Partner", systemImage: "person.2", value: AppTab.partner) {
        NavigationStack(path: $model.partnerPath) { P1PartnerHubView(store: screens.partnerHub) }
      }
      // UR-7: open items I must answer (incoming unlock, weakening and partner-back requests); 0 shows none.
      .badge(model.requestsToAnswerCount)
      Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
        NavigationStack { T1SettingsView(store: screens.settings) }
      }
    }
  }
}
