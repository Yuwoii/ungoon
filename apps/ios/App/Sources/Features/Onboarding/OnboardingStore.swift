import Foundation
import Observation
import UngoonCore

/// FL-01 · first run (Round 1 Step 2, decision 1 = B): O1's two intro pages, then Home. No network call (ON-4), no
/// account, no Screen Time prompt (ON-1), no module and no lock-period timer. Screen Time is asked just in time by
/// `ScreenTimeAccessGate` (FL-01b); modules are added one at a time from Home (`AddModuleFlowStore`), which also owns
/// O3 (as a sheet), O3-Resume and O6 (per module, `FirstProtectionApplyStore`). O5 is not on the first-run path.
@Observable
final class OnboardingStore {
  /// The first-run path has one step: O1, page 0 (what it does) or page 1 (privacy + "Continue"). Every exit goes
  /// to Home (`finishIntro`).
  enum Step: Equatable {
    case explainer(page: Int)
  }

  /// How the user left the intro. Each one ends the first run (FL-01 step 3).
  enum Exit: Equatable {
    /// "Continue" on the last page.
    case finished
    /// "Skip" on either page.
    case skipped
    /// The supporter entry ("Supporting a friend? Enter a code", FL-09b).
    case supporter

    var intent: FirstRunIntent {
      switch self {
      case .finished: .cutBack
      case .skipped: .skipped
      case .supporter: .support
      }
    }
  }

  let app: AppModel
  /// O1's current page (0-based); the page view binds to it.
  var page = 0

  /// O1 has two pages since 2026-12-05; the old page 3 (honesty text) is `O2-PreAlert` now.
  static let pageCount = 2

  init(app: AppModel) {
    self.app = app
  }

  var step: Step { .explainer(page: page) }

  var isLastPage: Bool { page >= Self.pageCount - 1 }

  /// "O1-Page1", "O1-Page2".
  var variantID: String { "O1-Page\(page + 1)" }

  // MARK: Intents

  /// "Next" on page 1, "Continue" on the last page (→ Home).
  func next() {
    if isLastPage { finishIntro(.finished) } else { page = min(page + 1, Self.pageCount - 1) }
  }

  /// The back control on page 2: page 1 again.
  func back() { page = max(page - 1, 0) }

  /// "Skip": straight to Home. Nothing on the intro pages needs to be read before Home (the honesty text is shown
  /// before Apple's prompt, on O2-PreAlert).
  func skip() { finishIntro(.skipped) }

  /// FL-01 step 3: **every** exit sets `onboardingComplete = true` and stores `firstRunIntent` (device only), and
  /// lands on Home (M1-Start for a fresh user). Never asks for Screen Time (ON-1).
  func finishIntro(_ exit: Exit = .finished) {
    app.selectedTab = .home
    app.completeOnboarding(intent: exit.intent)
  }
}
