// S1–S3 shield UI (ManagedSettingsUI). Built ONLY by project.screentime.yml (UNGOON_FAMILY_CONTROLS, PHASE 1).
// 05 User Flows S1/S2/S3 and G3 (Improvement Round 1 Step 1): one state per level, primary "Close", secondary
// `ShieldCopy.getHelp` on every level, no submenu. Titles start with the module (kind or "Custom n"), never the app
// name: "{Module}: pause first" / "{Module}: wait, then say why" (never "Pause" on Commit) / "{Module} is locked".
// The subtitle may show app-written state, read-only from `shield.subtitleState.<slot>` (S1-CapReached,
// S2-AllowanceUsed, S3-LockedUntil, S3-RequestPending); day- and date-bound states expire by themselves. This extension never writes the App Group (writes from here are reportedly
// dropped, UNVERIFIED). Shield text can stay stale until iOS asks again (forum 716340 / 766643, UNVERIFIED): numbers
// the user relies on live in X1.
// D7: the app/site name Apple passes in is never read, stored or sent anywhere.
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
      return Self.configuration(slot: slot)
    }

    override func configuration(shielding application: Application, in category: ActivityCategory)
      -> ShieldConfiguration
    {
      let slot = category.token.flatMap { token in
        ShieldSharedState.slot { $0.categoryTokens.contains(token) }
      }
      return Self.configuration(slot: slot)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
      let slot = webDomain.token.flatMap { token in
        ShieldSharedState.slot { $0.webDomainTokens.contains(token) }
      }
      return Self.configuration(slot: slot)
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory)
      -> ShieldConfiguration
    {
      let slot = category.token.flatMap { token in
        ShieldSharedState.slot { $0.categoryTokens.contains(token) }
      }
      return Self.configuration(slot: slot)
    }

    /// Two buttons max (G3: no live timers, no text input on a shield).
    static func configuration(slot: ModuleSlot?) -> ShieldConfiguration {
      // Unknown slot (PF-09): the Nudge copy with a neutral title; "Get help" still opens X1-Shield-Generic.
      let level = slot.flatMap(ShieldSharedState.level(for:)) ?? .nudge
      // Self-expiring (LV-3): "No opens left today" after midnight, or a lock end that has passed, reads as plain.
      // This extension cannot rewrite the App Group, so the app's next foreground is not waited for.
      let state = (slot.map(ShieldSharedState.subtitleState(for:)) ?? .plain).effective(at: Date())
      return ShieldConfiguration(
        backgroundBlurStyle: .systemThickMaterial,
        backgroundColor: nil,
        icon: icon(for: level),
        title: ShieldConfiguration.Label(text: title(level: level, slot: slot), color: .label),
        subtitle: ShieldConfiguration.Label(
          text: subtitle(level: level, state: state), color: .secondaryLabel),
        primaryButtonLabel: ShieldConfiguration.Label(
          text: String(localized: "Close"), color: .white),
        primaryButtonBackgroundColor: .systemBlue,
        secondaryButtonLabel: ShieldConfiguration.Label(
          text: ShieldCopy.getHelp, color: .systemBlue))
    }

    /// S1-Default / S2-Default / S3-Locked titles (≤ 32 characters, wireframes W-Q6).
    static func title(level: Level, slot: ModuleSlot?) -> String {
      guard let slot else { return String(localized: "Blocked by \(BuildInfo.product)") }
      let module = moduleName(slot)
      switch level {
      case .nudge: return String(localized: "\(module): pause first")
      case .commit: return String(localized: "\(module): wait, then say why")
      case .lockdown: return String(localized: "\(module) is locked")
      }
    }

    /// The subtitle: app-written state first (read only), otherwise the level's default line (≤ 90 characters).
    static func subtitle(level: Level, state: ShieldSubtitleState) -> String {
      switch state {
      case .capReached:
        return String(localized: "No opens left today.")
      case .allowanceUsed:
        return String(localized: "Today's minutes are used.")
      case .lockedUntil(let end):
        let date = end.formatted(.dateTime.day().month(.abbreviated).hour().minute())
        return String(localized: "Locked until \(date).")
      case .requestPending(let sentAt):
        let time = sentAt.formatted(date: .omitted, time: .shortened)
        return String(localized: "Request sent at \(time).")
      case .plain:
        let app = BuildInfo.product
        switch level {
        case .nudge: return String(localized: "Take a moment. Get help opens a pause in \(app).")
        case .commit: return String(localized: "Get help starts the wait in \(app).")
        case .lockdown: return String(localized: "Get help has tools for the urge.")
        }
      }
    }

    /// Module kind, or "Custom 1…3" (the device-only custom label is not in the App Group, so the shield cannot show
    /// it; same names as the app's `ModuleText.partnerFacingName`).
    static func moduleName(_ slot: ModuleSlot) -> String {
      switch slot {
      case .social: String(localized: "Social")
      case .gaming: String(localized: "Gaming")
      case .gambling: String(localized: "Gambling")
      case .porn: String(localized: "Porn")
      case .custom1: String(localized: "Custom 1")
      case .custom2: String(localized: "Custom 2")
      case .custom3: String(localized: "Custom 3")
      }
    }

    /// Interim icon (feedback #1, Step 1): a fixed-colour SF Symbol drawn into a bitmap and returned as
    /// `.alwaysOriginal`, so iOS cannot re-tint it and it does not depend on light/dark (forum 720771). No asset: the
    /// extension bundle needs nothing extra. Step 5c swaps only this drawing for the brand mark.
    /// Colours follow the current level tints (Nudge blue, Commit orange, Lockdown red) until Step 5 replaces them.
    /// UNVERIFIED on a device: the icon's rendered size and whether the shield scales the bitmap.
    static func icon(for level: Level) -> UIImage? {
      let color: UIColor =
        switch level {
        case .nudge: .systemBlue
        case .commit: .systemOrange
        case .lockdown: .systemRed
        }
      // Resolve the dynamic system colour once, in light appearance, so it is the same fixed colour everywhere.
      let fixed = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
      let configuration = UIImage.SymbolConfiguration(pointSize: 56, weight: .semibold)
      guard
        let symbol = UIImage(
          systemName: "shield.lefthalf.filled", withConfiguration: configuration)?
          .withTintColor(fixed, renderingMode: .alwaysOriginal)
      else { return nil }
      let drawn = UIGraphicsImageRenderer(size: symbol.size).image { _ in
        symbol.draw(at: .zero)
      }
      return drawn.withRenderingMode(.alwaysOriginal)
    }
  }
#endif
