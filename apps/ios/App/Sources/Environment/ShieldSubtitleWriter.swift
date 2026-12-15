import Foundation
import UngoonCore

/// Writes the block-screen subtitle state `shield.subtitleState.<slot>` (03 Tech Architecture §6.1): "No opens left
/// today", "Today's minutes are used", "Locked until …", "Request sent at …". Day- and date-bound states carry their
/// end, so the extension shows them as plain once they are stale. The app writes; the ShieldConfiguration extension only reads.
/// Device-only (App Group), never uploaded (D7).
protocol ShieldSubtitleWriter {
  func write(_ state: ShieldSubtitleState, for slot: ModuleSlot)

  /// Issue 11: `shield.paired`, **one boolean** (no name, no id) so the Lockdown block screen can say "Ask partner
  /// to open". `nil` = not known → the key is removed and the block screen says "Open {app}".
  func writePaired(_ paired: Bool?)

  /// TestFlight Settings › Debug "Block-screen style" (Round 1 Step 5; 06 Wireframes §2.2 "Debug switch"): writes
  /// `debug.shieldStyleVariant` (`"B"`, `"C"`, `"off"` = Plain; Hearth removes the key). The ShieldConfiguration
  /// extension only reads it. App Group only, never sent to the backend (D7). Removed before the first App Store
  /// build: DEBUG and TestFlight (`DEBUG_TESTFLIGHT`) builds only (R2-3).
  #if DEBUG || DEBUG_TESTFLIGHT
    func writeDebugShieldStyleVariant(_ variant: ShieldStyleVariant)
    /// Reads the key back; missing, `"A"` or unknown = Hearth.
    func debugShieldStyleVariant() -> ShieldStyleVariant
  #endif
}

/// Simulator, previews and tests: remembers the last state per slot (`.plain` removes the entry, like the key).
final class FakeShieldSubtitleWriter: ShieldSubtitleWriter {
  private(set) var states: [ModuleSlot: ShieldSubtitleState] = [:]
  /// How many writes happened (for tests).
  private(set) var writeCount = 0

  init() {}

  func write(_ state: ShieldSubtitleState, for slot: ModuleSlot) {
    writeCount += 1
    if state == .plain {
      states.removeValue(forKey: slot)
    } else {
      states[slot] = state
    }
  }

  func state(for slot: ModuleSlot) -> ShieldSubtitleState { states[slot] ?? .plain }

  /// `shield.paired` as the App Group would hold it (`nil` = key missing).
  private(set) var storedPaired: Bool?
  private(set) var pairedWriteCount = 0

  func writePaired(_ paired: Bool?) {
    pairedWriteCount += 1
    storedPaired = paired
  }

  #if DEBUG || DEBUG_TESTFLIGHT
    /// The raw `debug.shieldStyleVariant` string as the App Group would hold it (`nil` = key removed). Tests may set
    /// an unknown value to check that it reads back as Hearth.
    var storedDebugShieldStyleValue: String?

    func writeDebugShieldStyleVariant(_ variant: ShieldStyleVariant) {
      storedDebugShieldStyleValue = variant.appGroupValue
    }

    func debugShieldStyleVariant() -> ShieldStyleVariant {
      ShieldStyleVariant(appGroupValue: storedDebugShieldStyleValue)
    }
  #endif
}

#if UNGOON_FAMILY_CONTROLS
  /// Writes `ShieldSharedState`'s `shield.subtitleState.<slot>` key in the App Group.
  struct AppGroupShieldSubtitleWriter: ShieldSubtitleWriter {
    func write(_ state: ShieldSubtitleState, for slot: ModuleSlot) {
      ShieldSharedState.writeSubtitleState(state, for: slot)
    }

    func writePaired(_ paired: Bool?) {
      ShieldSharedState.writePaired(paired)
    }

    #if DEBUG || DEBUG_TESTFLIGHT
      func writeDebugShieldStyleVariant(_ variant: ShieldStyleVariant) {
        ShieldSharedState.writeDebugShieldStyleVariant(variant)
      }

      func debugShieldStyleVariant() -> ShieldStyleVariant {
        ShieldSharedState.debugShieldStyleVariant()
      }
    #endif
  }
#endif
