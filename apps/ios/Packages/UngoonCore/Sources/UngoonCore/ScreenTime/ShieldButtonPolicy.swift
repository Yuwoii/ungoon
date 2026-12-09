import Foundation

/// A press on a block screen (S1–S3), in Ungoon terms (no ManagedSettings types cross into UngoonCore, ADR-0001).
///
/// The ShieldAction extension maps `ShieldAction.primaryButtonPressed` → `.primary`,
/// `.secondaryButtonPressed` → `.secondary`, the iOS 26.4 secondary-submenu cases → `.submenu`, and anything an
/// SDK adds later → `.unknown` (05 User Flows G3; PF-12: submenus are iOS **26.4**, not 27).
public enum ShieldButtonPress: Sendable, Hashable, CaseIterable {
  /// "Close" on every level.
  case primary
  /// The per-level second button (`ShieldCopyRules.secondaryButton`; "Get help" before issue 11).
  case secondary
  /// A secondary-submenu item. Our shields never configure submenus, so this should never arrive.
  case submenu
  /// A future `ShieldAction` case.
  case unknown
}

/// What the ShieldAction extension answers for a press (G2). Maps 1:1 onto `ShieldActionResponse`.
public enum ShieldButtonOutcome: Sendable, Hashable, CaseIterable {
  /// `.close`: close the blocked app or site.
  case close
  /// Write the hand-off record first (synchronously), then `.openParentalControlsApp` (iOS 26.5+, PF-10).
  case openApp
  /// **Slice F only** (iOS 26.0–26.4, or the fallback if `.openParentalControlsApp` fails under individual
  /// authorization): write the hand-off, post a notification carrying only the hand-off id, wait for `add()`, then
  /// `.close`. With the minimum iOS at 26.5 (03 Tech Architecture §4.5) this is reachable only from the
  /// "direct open not available" branch, which a 26.5+ device never takes.
  case notifyThenClose
  /// `.defer`: ask the configuration extension for a fresh shield. Reserved for Step 1b (on-shield pause spike);
  /// no press maps to it in Step 1.
  case redraw
}

/// G2 / G3: the pure button policy of the ShieldAction extension. Testable on Linux.
///
/// - Primary ("Close") always closes.
/// - Secondary (per-level label, `ShieldCopyRules`) opens Ungoon when the platform can open it directly (iOS 26.5+); a hand-off is written
///   whether or not the token matched a module (slot nil → X1-Shield-Generic, PF-09).
/// - Submenu and unknown presses close: we never configure them.
public enum ShieldButtonPolicy {
  public static func outcome(for press: ShieldButtonPress, directOpenAvailable: Bool)
    -> ShieldButtonOutcome
  {
    switch press {
    case .primary: .close
    case .secondary: directOpenAvailable ? .openApp : .notifyThenClose
    case .submenu, .unknown: .close
    }
  }

  /// Whether an outcome needs a hand-off record in the App Group before answering.
  public static func writesHandoff(_ outcome: ShieldButtonOutcome) -> Bool {
    switch outcome {
    case .openApp, .notifyThenClose: true
    case .close, .redraw: false
    }
  }
}
