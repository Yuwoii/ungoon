// App entry (PHASE 0: no Apple Developer account). The dependency container is built once here and injected into
// the environment; Screen Time goes through ScreenTimeAdapter only (ADR-0001), the backend through PartnerService.
import SwiftUI
import UngoonCore

@main
struct UngoonApp: App {
  @State private var model = UngoonApp.makeModel()
  /// §8.3: APNs token and push taps (`Services/Live/PushRegistration.swift`).
  @UIApplicationDelegateAdaptor(PushAppDelegate.self) private var pushDelegate

  var body: some Scene {
    WindowGroup {
      RootView(model: model)
        .environment(model)
        .onAppear { pushDelegate.attach(model) }
    }
    // TA-3b: best-effort background check-in. Requested by `AppModel` after each foreground (no earlier than
    // now + 8 h); iOS decides whether and when it runs. The identifier is listed in Info.plist
    // `BGTaskSchedulerPermittedIdentifiers` (project.yml, project.screentime.yml).
    .backgroundTask(.appRefresh(BackgroundCheckIn.taskIdentifier)) { [model] in
      await model.backgroundCheckIn()
    }
  }

  /// The app's one model. The push token store keeps its install ID in UserDefaults (§8.3), attached before the
  /// first launch so the first sync already uses it.
  private static func makeModel() -> AppModel {
    let model = AppModel(environment: .live())
    model.attachPush(
      tokens: PushTokenStore(defaults: UserDefaults.standard), registrar: UIKitRemotePushRegistrar()
    )
    return model
  }
}
