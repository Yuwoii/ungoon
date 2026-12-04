import Foundation
import Observation

extension SettingsStore {
  /// T1 DEBUG row: toggles the fake backend's offline mode (X5-Queued, P3-Offline …).
  /// Observed (the fake itself is not), so the switch and its VoiceOver value follow the change.
  var isFakeOffline: Bool {
    get {
      access(keyPath: \.isFakeOffline)
      return app.env.fakePartner?.isOffline ?? false
    }
    set {
      withMutation(keyPath: \.isFakeOffline) { app.env.fakePartner?.isOffline = newValue }
    }
  }
}
