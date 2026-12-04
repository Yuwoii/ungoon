import Foundation
import Observation
import Testing
import UngoonCore

@testable import Ungoon

/// A switch reads its VoiceOver value from the store, so every switch-backed property must be observed.
@MainActor
@Suite("Switch values are observed")
struct SwitchValueTests {
  final class Flag { var changed = false }

  @Test("T1 DEBUG: Fake backend offline")
  func fakeOffline() async {
    let harness = await Harness.protected()
    let store = SettingsStore(app: harness.model)
    let flag = Flag()
    withObservationTracking {
      #expect(!store.isFakeOffline)
    } onChange: {
      MainActor.assumeIsolated { flag.changed = true }
    }
    store.isFakeOffline = true
    #expect(flag.changed)
    #expect(store.isFakeOffline)
    #expect(harness.partner.isOffline)
  }
}
