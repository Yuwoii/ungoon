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
/// T6 (protection off takeover) and X1 (Get help, the SOS hub until Step 3) are full-screen covers reachable from
/// anywhere. X1 is one cover for every entry (`AppModel.helpPresentation`).
struct RootView: View {
  @Bindable private var model: AppModel
  @State private var screens: RootScreens
  @Environment(\.scenePhase) private var scenePhase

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
    .fullScreenCover(isPresented: $model.isTakeoverPresented) {
      T6TakeoverView(store: screens.takeover)
    }
    .fullScreenCover(item: $model.helpPresentation) { context in
      switch context.origin {
      case .shield:
        GetHelpView(store: GetHelpStore(app: model, context: context))
      case .sos(let sos):
        SOSFlowView(store: SOSStore(app: model, context: sos))
      }
    }
    .sheet(item: $model.prePrompt) { trigger in
      O7PrePromptView(store: PrePromptStore(trigger: trigger, app: model))
    }
    .task { await model.launch() }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active { Task { await model.refresh() } }
      if phase == .background { model.noteBackgrounded() }
    }
  }
}

/// Home · Partner · Settings (wireframes §1, W-Q4). SOS is a pill on Home, not a tab.
struct MainTabView: View {
  @Bindable var model: AppModel
  let screens: RootScreens

  var body: some View {
    TabView(selection: $model.selectedTab) {
      Tab("Home", systemImage: "shield.lefthalf.filled", value: AppTab.home) {
        NavigationStack { M1HomeView(store: screens.home) }
      }
      Tab("Partner", systemImage: "person.2", value: AppTab.partner) {
        NavigationStack { P1PartnerHubView(store: screens.partnerHub) }
      }
      Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
        NavigationStack { T1SettingsView(store: screens.settings) }
      }
    }
  }
}
