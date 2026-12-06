// Shield buttons (S1–S3). Built ONLY by project.screentime.yml (UNGOON_FAMILY_CONTROLS, PHASE 1).
// 05 User Flows G2 / G3, FL-03/04/05 (Improvement Round 1 Step 1): every level shows "Close" and "Get help".
// - primary ("Close") → `.close`;
// - secondary ("Get help") → write the v2 hand-off record into the App Group FIRST, synchronously (id, optional slot,
//   the tapped token as opaque bytes), then `.openParentalControlsApp` (iOS 26.5+, PF-10). The app takes the queue
//   at launch and on every foreground (AppModel.takeShieldHandoffsNow) and routes by id. A token that matches no
//   module (slot nil, PF-09) still hands off → X1-Shield-Generic;
// - the three secondary-submenu cases (iOS 26.4, PF-12; not iOS 27) → `.close`: we never configure a submenu.
// The outcome comes from UngoonCore's `ShieldButtonPolicy`. No notification (slice F dropped: minimum iOS 26.5), no
// network here, ever (the app sends everything, D7).
// UNVERIFIED until the device check (Step 1 check 2, PF-10): `.openParentalControlsApp` under `.individual`
// authorization (Apple's docs say "parental controls app"); whether Ungoon cold-starts or resumes; what happens to
// the shielded app. If it fails, slice F (notification path) is the designed fallback.
#if UNGOON_FAMILY_CONTROLS
  import Foundation
  import ManagedSettings
  import UngoonCore

  final class ShieldActionExtension: ShieldActionDelegate {
    override func handle(
      action: ShieldAction, for application: ApplicationToken,
      completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
      completionHandler(
        Self.respond(to: action) {
          ShieldSharedState.Handoff(
            slot: ShieldSharedState.slot { $0.applicationTokens.contains(application) },
            target: ShieldTargetToken.application(application).encoded(), at: Date())
        })
    }

    override func handle(
      action: ShieldAction, for webDomain: WebDomainToken,
      completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
      completionHandler(
        Self.respond(to: action) {
          ShieldSharedState.Handoff(
            slot: ShieldSharedState.slot { $0.webDomainTokens.contains(webDomain) },
            target: ShieldTargetToken.webDomain(webDomain).encoded(), at: Date())
        })
    }

    override func handle(
      action: ShieldAction, for category: ActivityCategoryToken,
      completionHandler: @escaping (ShieldActionResponse) -> Void
    ) {
      completionHandler(
        Self.respond(to: action) {
          ShieldSharedState.Handoff(
            slot: ShieldSharedState.slot { $0.categoryTokens.contains(category) },
            target: ShieldTargetToken.category(category).encoded(), at: Date())
        })
    }

    /// The deployment target is iOS 26.5 (project.yml, inherited by every target of project.screentime.yml), so the
    /// direct open is always available; an `if #available(iOS 26.5, *)` here would only add an "unnecessary check"
    /// warning. Keep this constant and the policy input in step if the minimum ever drops below 26.5 (slice F).
    static let directOpenAvailable = true

    /// `makeHandoff` runs only when the policy says a hand-off is needed (a "Get help" press), and its record is
    /// written before the response is returned (G2: synchronous, before `completionHandler`).
    static func respond(
      to action: ShieldAction, makeHandoff: () -> ShieldSharedState.Handoff
    ) -> ShieldActionResponse {
      let outcome = ShieldButtonPolicy.outcome(
        for: press(for: action), directOpenAvailable: directOpenAvailable)
      if ShieldButtonPolicy.writesHandoff(outcome) {
        ShieldSharedState.appendHandoff(makeHandoff())
      }
      return response(for: outcome)
    }

    /// ManagedSettings → UngoonCore. All five `ShieldAction` cases of the iOS 27.2 SDK (checked on the Mac
    /// 2026-12-05): the two buttons and the three iOS 26.4 `first/second/thirdSecondarySubmenuItemPressed`.
    static func press(for action: ShieldAction) -> ShieldButtonPress {
      switch action {
      case .primaryButtonPressed: .primary
      case .secondaryButtonPressed: .secondary
      case .firstSecondarySubmenuItemPressed, .secondSecondarySubmenuItemPressed,
        .thirdSecondarySubmenuItemPressed:
        .submenu
      @unknown default: .unknown
      }
    }

    /// UngoonCore → ManagedSettings (1:1, `ShieldButtonOutcome` docs).
    static func response(for outcome: ShieldButtonOutcome) -> ShieldActionResponse {
      switch outcome {
      case .close: .close
      case .openApp: .openParentalControlsApp
      // Slice F is dropped (minimum iOS 26.5): unreachable while `directOpenAvailable` is true. The hand-off is
      // already written, so the app still routes it at its next foreground.
      case .notifyThenClose: .close
      // Reserved for Step 1b (on-shield pause); no press maps to it in Step 1.
      case .redraw: .defer
      }
    }
  }
#endif
