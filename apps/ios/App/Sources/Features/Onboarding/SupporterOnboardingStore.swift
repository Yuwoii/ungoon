import Foundation
import Observation
import UngoonCore

/// FL-09b · Supporter path (ON-8), started from M1-Start "Supporting a friend? Enter a code":
/// P4-Entry (code field + system Paste + "I don't have a code yet") → P2 sign in (only when signed out) →
/// P4-Confirm "Be {name}'s partner?" → the sheet closes → O7-Partner (one "Continue", queued, shown by the root
/// once the sheet is gone) → M1-Supporter.
///
/// Reuses P4's and P2's stores and views. Never touches Screen Time: no authorization request, no O2-PreAlert, no
/// module UI and no T6 (ON-8). A supporter sends no heartbeats unless they have a partner of their own
/// (`AppModel.hasPartner`, TA-2). Until Step 2D the partner service is the fake one.
@Observable
final class SupporterOnboardingStore: Identifiable {
  enum Step: Equatable {
    /// P4-Entry, P4-Confirm and P4's errors (the P4 view, driven by `invite`).
    case code
    /// P2 sign in, between P4-Entry and P4-Confirm.
    case signIn
    /// "I don't have a code yet": how to get one, then back to Home.
    case noCode
  }

  /// How the path ended (nil while it runs).
  enum Outcome: Equatable {
    case paired(friend: String)
    case noCode
  }

  let id = UUID()
  let app: AppModel
  /// P4 (entry, confirm, errors).
  let invite: AcceptInviteStore
  /// P2, created when the path reaches it.
  private(set) var signIn: SignInStore?
  private(set) var step: Step = .code
  private(set) var outcome: Outcome?

  init(app: AppModel, code: String = "") {
    self.app = app
    invite = AcceptInviteStore(app: app, code: code, prePrompt: .supporter)
    invite.onSignInNeeded = { [weak self] in self?.goToSignIn() }
    invite.onNoCode = { [weak self] in self?.showNoCode() }
    invite.onAccepted = { [weak self] friend in self?.paired(with: friend) }
  }

  /// "P4-Entry", "P2-Choose", "P4-Confirm", "FL-09b-NoCode", …
  var variantID: String {
    switch step {
    case .code: invite.variantID
    case .signIn: signIn?.variantID ?? "P2-Choose"
    case .noCode: "FL-09b-NoCode"
    }
  }

  /// The hint on the "no code yet" step (P4-Entry wireframe note).
  var noCodeHint: String {
    String(localized: "Ask your friend to send you their code from \(AppBrand.name) › Partner.")
  }

  // MARK: Steps

  private func goToSignIn() {
    signIn = SignInStore(app: app)
    step = .signIn
  }

  private func showNoCode() {
    step = .noCode
    outcome = .noCode
  }

  /// P2 finished: back to P4 and on to P4-Confirm with the code typed before (FL-09b step 2 → 3).
  func signInFinished() async {
    step = .code
    await invite.lookUp()
  }

  /// "Back" on the no-code step: P4-Entry again (the code field keeps what was typed).
  func backToEntry() {
    step = .code
    outcome = nil
  }

  /// Accepted (FL-09b step 4): every first-run outcome records itself (FL-01), this one as "support". Lands on
  /// Home, which is M1-Supporter now (no modules, partner for someone).
  private func paired(with friend: FriendSummary) {
    app.selectedTab = .home
    app.completeOnboarding(intent: .support)
    outcome = .paired(friend: friend.displayName)
  }
}
