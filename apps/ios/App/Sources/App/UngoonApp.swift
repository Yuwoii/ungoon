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
  }
}
