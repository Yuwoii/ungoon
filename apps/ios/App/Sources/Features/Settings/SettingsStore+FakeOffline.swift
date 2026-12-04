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

  /// PA-5: the other person ended the pairing: my partner if I have one, else the first person I am partner for.
  /// The next refresh (like a foreground) loads the notice for the Home card (M1-UnpairedCard).
  var canSimulatePartnerUnpaired: Bool { app.hasPartner || !app.friends.isEmpty }

  func simulatePartnerUnpaired() async {
    guard let fake = app.env.fakePartner else { return }
    if app.hasPartner {
      fake.simulatePartnerUnpaired()
    } else if let friend = app.friends.first {
      fake.simulateFriendUnpaired(friend.id)
    }
    await app.refresh()
  }
}
