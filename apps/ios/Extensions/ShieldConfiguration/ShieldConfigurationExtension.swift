// S1–S3 shield UI (ManagedSettingsUI). Built ONLY by project.screentime.yml (UNGOON_FAMILY_CONTROLS, PHASE 1).
// Skeleton: one static screen per level. Shields can't show live timers or text fields (flows Q1); multi-step
// states (S1-Waiting, S2-Cooling …) are drawn from App Group state the action extension writes — TODO Phase 1.
// D7: the app/site name Apple passes in is never stored or sent anywhere.
#if UNGOON_FAMILY_CONTROLS
  import ManagedSettings
  import ManagedSettingsUI
  import UIKit
  import UngoonCore

  final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
      let slot = application.token.flatMap { token in
        ShieldSharedState.slot { $0.applicationTokens.contains(token) }
      }
      return Self.configuration(level: slot.flatMap(ShieldSharedState.level(for:)), slot: slot)
    }

    override func configuration(shielding application: Application, in category: ActivityCategory)
      -> ShieldConfiguration
    {
      let slot = category.token.flatMap { token in
        ShieldSharedState.slot { $0.categoryTokens.contains(token) }
      }
      return Self.configuration(level: slot.flatMap(ShieldSharedState.level(for:)), slot: slot)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
      let slot = webDomain.token.flatMap { token in
        ShieldSharedState.slot { $0.webDomainTokens.contains(token) }
      }
      return Self.configuration(level: slot.flatMap(ShieldSharedState.level(for:)), slot: slot)
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory)
      -> ShieldConfiguration
    {
      let slot = category.token.flatMap { token in
        ShieldSharedState.slot { $0.categoryTokens.contains(token) }
      }
      return Self.configuration(level: slot.flatMap(ShieldSharedState.level(for:)), slot: slot)
    }

    /// Two buttons max (flows ⚙: no live timers, no text input on a shield).
    static func configuration(level: Level?, slot: ModuleSlot?) -> ShieldConfiguration {
      let title: String
      let subtitle: String
      let primary: String
      let secondary: String?
      switch level ?? .nudge {
      case .nudge:
        title = String(localized: "Take a breath")
        subtitle = String(localized: "Is this what you want right now?")
        primary = String(localized: "Close")
        secondary = String(localized: "Pause, then choose")
      case .commit:
        title = String(localized: "Wait first")
        subtitle = String(localized: "Start the wait, then give a reason in the app.")
        primary = String(localized: "Close")
        secondary = String(localized: "Start the wait")
      case .lockdown:
        title = String(localized: "Locked")
        subtitle = String(localized: "Only your partner or the end of your lock period opens this.")
        primary = String(localized: "Close")
        secondary = String(localized: "Get help")
      }
      return ShieldConfiguration(
        backgroundBlurStyle: .systemThickMaterial,
        backgroundColor: nil,
        icon: UIImage(systemName: "shield.lefthalf.filled"),
        title: ShieldConfiguration.Label(text: title, color: .label),
        subtitle: ShieldConfiguration.Label(text: subtitle, color: .secondaryLabel),
        primaryButtonLabel: ShieldConfiguration.Label(text: primary, color: .white),
        primaryButtonBackgroundColor: .systemBlue,
        secondaryButtonLabel: secondary.map {
          ShieldConfiguration.Label(text: $0, color: .systemBlue)
        })
    }
  }
#endif
