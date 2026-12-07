// App entry (PHASE 0: no Apple Developer account). The dependency container is built once here and injected into
// the environment; Screen Time goes through ScreenTimeAdapter only (ADR-0001), the backend through PartnerService.
import SwiftUI
import UngoonCore

@main
struct UngoonApp: App {
  @State private var model = AppModel(environment: .live())

  var body: some Scene {
    WindowGroup {
      RootView(model: model)
        .environment(model)
    }
    // TA-3b: best-effort background check-in. Requested by `AppModel` after each foreground (no earlier than
    // now + 8 h); iOS decides whether and when it runs. The identifier is listed in Info.plist
    // `BGTaskSchedulerPermittedIdentifiers` (project.yml, project.screentime.yml).
    .backgroundTask(.appRefresh(BackgroundCheckIn.taskIdentifier)) { [model] in
      await model.backgroundCheckIn()
      #if UNGOON_SAFARI_SPIKE
        // Spike test 9: also runs whenever iOS grants the real heartbeat background run.
        await SafariSpikeSystem.runBackgroundTest(label: "HEARTBEAT-BG")
      #endif
    }
    #if UNGOON_SAFARI_SPIKE
      // Step 7 slice 0 spike, test 9: state + reload inside a background run.
      .backgroundTask(.appRefresh(SafariSpikeSystem.backgroundTaskID)) {
        await SafariSpikeSystem.runBackgroundTest()
      }
    #endif
  }
}
