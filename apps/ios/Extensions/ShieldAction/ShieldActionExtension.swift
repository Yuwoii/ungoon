// Shield buttons (S1–S3, S5). Built ONLY by project.screentime.yml (UNGOON_FAMILY_CONTROLS, PHASE 1).
// Skeleton (flows FL-03/04/05): primary = Close; secondary = record a hand-off in the App Group (Nudge → pause,
// Commit → reason, Lockdown → help), post a local notification (S5) whose text matches the button, and close. The
// app takes the queue on every foreground (AppModel.takeShieldHandoffs). No network here, ever (the app sends
// everything, D7).
// TODO Phase 1 (flows Q4, UNVERIFIED): whether this extension may lift a ManagedSettingsStore itself for a Nudge
// "Open anyway"; until verified the open goes through the app.
#if UNGOON_FAMILY_CONTROLS
  import Foundation
  import ManagedSettings
  import UngoonCore
  import UserNotifications

  final class ShieldActionExtension: ShieldActionDelegate {
    override func handle(
      action: ShieldAction, for application: ApplicationToken,
      completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
      let slot = ShieldSharedState.slot { $0.applicationTokens.contains(application) }
      completionHandler(Self.respond(to: action, slot: slot))
    }

    override func handle(
      action: ShieldAction, for webDomain: WebDomainToken,
      completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
      let slot = ShieldSharedState.slot { $0.webDomainTokens.contains(webDomain) }
      completionHandler(Self.respond(to: action, slot: slot))
    }

    override func handle(
      action: ShieldAction, for category: ActivityCategoryToken,
      completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
      let slot = ShieldSharedState.slot { $0.categoryTokens.contains(category) }
      completionHandler(Self.respond(to: action, slot: slot))
    }

    static func respond(to action: ShieldAction, slot: ModuleSlot?) -> ShieldActionResponse {
      switch action {
      case .primaryButtonPressed:
        return .close
      case .secondaryButtonPressed:
        guard let slot else { return .close }
        let kind = handoffKind(for: ShieldSharedState.level(for: slot) ?? .nudge)
        ShieldSharedState.appendHandoff(.init(slot: slot, kind: kind, at: Date()))
        postHandoffNotification(kind: kind)
        return .close
      default:
        // Our shields show two buttons only. The iOS 27 SDK adds secondary-submenu cases we never configure;
        // a plain default covers them and anything later without an availability check per case.
        return .close
      }
    }

    /// The secondary button of each level's shield (ShieldConfigurationExtension) and the hand-off it starts:
    /// Nudge "Pause, then choose" → pause in the app; Commit "Start the wait" → S6 reason; Lockdown "Get help" → S7.
    static func handoffKind(for level: Level) -> ShieldSharedState.HandoffKind {
      switch level {
      case .nudge: .nudgePause
      case .commit: .commitReason
      case .lockdown: .help
      }
    }

    /// S5: discreet text only; the module kind, never an app or site (PR-5).
    static func postHandoffNotification(kind: ShieldSharedState.HandoffKind) {
      let content = UNMutableNotificationContent()
      switch kind {
      case .nudgePause:
        content.title = String(localized: "Take your pause")
        content.body = String(localized: "Tap to pause, then choose to open or close.")
      case .commitReason:
        content.title = String(localized: "Ready when you are")
        content.body = String(localized: "Tap to give your reason.")
      case .help:
        content.title = String(localized: "You're not alone")
        content.body = String(localized: "Tap for help: your partner, SOS, your why.")
      }
      let request = UNNotificationRequest(
        identifier: "ungoon.handoff", content: content, trigger: nil)
      UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }
  }
#endif
