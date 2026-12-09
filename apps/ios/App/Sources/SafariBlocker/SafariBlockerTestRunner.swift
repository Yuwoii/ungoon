import Foundation
import UngoonCore

// Step 7 "Test now" (note 09 §6.4): loads one address in a VISIBLE Safari sheet and reports whether the first load
// completed. A hidden sheet does not work (every load timed out on the spike phone), so the real runner
// (`SafariViewTestRunner`, device build) shows Safari for about a second. Runs only on the user's tap and once right
// after setup, never silently on launch (owner decision 2, 2026-12-08). The addresses are the reserved
// `SafariBlockerRules.canaryURL` / `controlURL` (no app name, no user data, owner decision 3).

protocol SafariBlockerTestRunner {
  /// One load; `.noAnswer` when the sheet could not be shown or timed out.
  func load(_ address: URL) async -> SafariBlockerTestLoad
}

/// Simulator, previews and tests: answers like Safari would with the fake blocker (a canary is blocked while the
/// fake's switch is on and the rules Safari runs hold that canary's rule; the control page always opens).
final class FakeSafariBlockerTestRunner: SafariBlockerTestRunner {
  private let adapter: FakeSafariBlockerAdapter
  private(set) var loads: [URL] = []

  init(adapter: FakeSafariBlockerAdapter) { self.adapter = adapter }

  func load(_ address: URL) async -> SafariBlockerTestLoad {
    loads.append(address)
    // Review H2: the built-rules canary and the fallback canary are told apart, like Safari does on the device.
    return await adapter.blocks(address.absoluteString) ? .failed : .loaded
  }
}
