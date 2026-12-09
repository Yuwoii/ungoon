import Foundation
import UngoonCore

/// "Test now" (plan 09 §6.4): the two page loads that tell whether Safari really enforces the rules. On the device
/// they run in a **visible** Safari sheet (`SafariViewProbeClient`); the Simulator, previews and tests ask the fake
/// content blocker instead. No Apple type crosses this seam, so stores and views stay testable.
///
/// Only ever started by the user's tap on "Test now" or once right after setup, never silently (owner decision 2,
/// 2026-12-08). The addresses are fixed (`SafariBlockerRules.canaryURL`, `.controlURL`, `.fallbackCanaryURL`): a
/// reserved example domain and neutral tokens, no user data and no app name.
protocol SafariBlockerProbeClient {
  /// Loads the canary and the control address once each, and the fallback canary when both loaded
  /// (`SafariBlockerSelfTest.needsFallbackLoad`), and reports what happened.
  func run() async -> SafariBlockerProbe
}

/// Simulator, previews and tests: what Safari would see, read from the fake content blocker. Nothing is shown and
/// nothing is loaded.
final class FakeSafariBlockerProbeClient: SafariBlockerProbeClient {
  private let adapter: FakeSafariBlockerAdapter
  /// False plays "no connection": neither page loads.
  var isOnline = true
  /// When set, the next runs answer this instead of asking the fake adapter.
  var scripted: SafariBlockerProbe?
  private(set) var runCount = 0

  init(adapter: FakeSafariBlockerAdapter) {
    self.adapter = adapter
  }

  func run() async -> SafariBlockerProbe {
    runCount += 1
    if let scripted { return scripted }
    return await adapter.probe(online: isOnline)
  }
}
