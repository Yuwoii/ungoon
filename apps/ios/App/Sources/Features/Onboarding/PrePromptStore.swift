import Foundation
import Observation
import UngoonCore

/// O7 Notification pre-prompt (ON-7): one reason line per trigger, then the system prompt.
@Observable
final class PrePromptStore {
  let trigger: PrePromptTrigger
  let app: AppModel

  init(trigger: PrePromptTrigger, app: AppModel) {
    self.trigger = trigger
    self.app = app
  }

  private var partner: String { app.partnerName ?? String(localized: "your partner") }

  /// O7-Partner names the person who just made the user their partner (the newest friend).
  private var newestFriend: String { app.friends.last?.displayName ?? partner }

  var title: String {
    switch trigger {
    case .pairing: String(localized: "Know when \(partner) answers")
    case .partner: String(localized: "\(newestFriend) counts on you")
    case .allowance: String(localized: "Get a heads-up")
    // Unreachable on iOS 26.5+ (O7-ShieldHandoff dropped 2026-12-05): kept only for Round 1 slice F (26.0–26.4).
    case .shieldHandoff: String(localized: "Shields need a way back here")
    }
  }

  var message: String {
    switch trigger {
    case .pairing:
      String(localized: "Turn on notifications to hear back on unlock requests right away.")
    case .partner:
      String(localized: "Unlock requests and alerts only reach you in time with notifications on.")
    case .allowance:
      String(localized: "We'll tell you when 5 minutes of your allowance are left.")
    case .shieldHandoff:
      String(
        localized:
          "A shield can't open \(AppBrand.name). It sends you a notification instead, to type a reason or ask for help."
      )
    }
  }

  func turnOn() async { await app.requestNotifications() }
}
