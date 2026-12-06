import Foundation
import Observation
import UngoonCore

/// O7 Notification pre-prompt (ON-7): one reason line per trigger, then the system prompt. Exactly **one** button,
/// "Continue" (HIG Privacy, same rule as O2-PreAlert, 2026-12-05); swiping the sheet away returns without the system
/// prompt. O7-ShieldHandoff is deleted (minimum iOS 26.5).
@Observable
final class PrePromptStore {
  let trigger: PrePromptTrigger
  let app: AppModel

  init(trigger: PrePromptTrigger, app: AppModel) {
    self.trigger = trigger
    self.app = app
  }

  var variantID: String { trigger.variantID }

  private var partner: String { app.partnerName ?? String(localized: "your partner") }

  /// O7-Partner names the person who just made the user their partner (the newest friend).
  private var newestFriend: String { app.friends.last?.displayName ?? partner }

  var title: String {
    switch trigger {
    case .pairing: String(localized: "Know when \(partner) answers")
    case .partner, .supporter: String(localized: "\(newestFriend) counts on you")
    case .allowance: String(localized: "Get a heads-up")
    }
  }

  var message: String {
    switch trigger {
    case .pairing:
      String(localized: "Turn on notifications to hear back on unlock requests right away.")
    case .partner, .supporter:
      String(localized: "Unlock requests and alerts only reach you in time with notifications on.")
    case .allowance:
      String(localized: "We'll tell you when 5 minutes of your allowance are left.")
    }
  }

  /// HIG Privacy: "Include only one button", titled like "Continue". The view draws exactly these.
  var actions: [String] { [String(localized: "Continue")] }

  /// "Continue": the system notification prompt.
  func continueTapped() async { await app.requestNotifications() }
}
