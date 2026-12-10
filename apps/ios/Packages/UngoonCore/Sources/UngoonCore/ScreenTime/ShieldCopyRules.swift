import Foundation

/// What the **secondary** block-screen button says (issue 11, owner decisions 2026-12-09): each level names exactly
/// what the tap leads to. The texts (EN + DE) live in the extension's String Catalog (`ShieldCopy`); this is only
/// the choice. "Close" (primary) is the same on every level.
public enum ShieldSecondaryButtonCopy: Sendable, Hashable {
  /// Pause first (code name `nudge`): "Open after 8 seconds".
  case openAfterPause(seconds: Int)
  /// Commit: "Give a reason to open".
  case giveReason
  /// Lockdown with a partner: "Ask partner to open".
  case askPartner
  /// Everything else (Lockdown solo, a lock period, a pending request, no opens or minutes left, unknown slot):
  /// "Open {app}".
  case openApp
}

/// The subtitle of a block screen without app-written state (`ShieldSubtitleState.plain`).
public enum ShieldPlainSubtitleCopy: Sendable, Hashable {
  /// "Opens for 10 min after an 8-second pause."
  case opensAfterPause(seconds: Int, sessionMinutes: Int)
  /// "Write a reason while you wait. Then it opens for 10 min."
  case reasonWhileWaiting(sessionMinutes: Int)
  /// "Only your partner can open it."
  case partnerOnly
  /// Lockdown solo without a lock period, or an unknown slot: a neutral line that names the app.
  case openAppForHelp
}

/// Issue 11 §2: which label and subtitle a block screen shows for level + paired + state. Pure, Linux-testable.
///
/// - `level == nil` is an unknown slot (PF-09: the token matched no module) → "Open {app}".
/// - `paired` is the App Group boolean `shield.paired` (`ShieldPairedFlag`); missing or unreadable counts as `false`.
/// - Only a `.plain` state gets the level's own label. With app-written state ("No opens left today", "Today's
///   minutes are used", "Locked until …", "Request sent at …") the level label would promise something that does
///   not happen, so the button is "Open {app}" and the subtitle keeps the state text.
/// - The numbers come from `RuleConstants`. No "opens left" count: shield text can be stale (the count lives in X1).
public enum ShieldCopyRules {
  public static func secondaryButton(level: Level?, paired: Bool, state: ShieldSubtitleState)
    -> ShieldSecondaryButtonCopy
  {
    guard state == .plain, let level else { return .openApp }
    switch level {
    case .nudge: return .openAfterPause(seconds: RuleConstants.nudgePauseDefaultSeconds)
    case .commit: return .giveReason
    case .lockdown: return paired ? .askPartner : .openApp
    }
  }

  public static func plainSubtitle(level: Level?, paired: Bool) -> ShieldPlainSubtitleCopy {
    guard let level else { return .openAppForHelp }
    switch level {
    case .nudge:
      return .opensAfterPause(
        seconds: RuleConstants.nudgePauseDefaultSeconds, sessionMinutes: RuleConstants.nudgeSessionMinutes)
    case .commit: return .reasonWhileWaiting(sessionMinutes: RuleConstants.commitSessionMaxMinutes)
    case .lockdown: return paired ? .partnerOnly : .openAppForHelp
    }
  }
}

/// `shield.paired` in the App Group: whether the user has an accountability partner, as **one boolean** (no name, no
/// id, nothing else about the partner). The app writes it at launch and whenever the pairing changes; the
/// ShieldConfiguration extension only reads it. Device-only, never uploaded (D7).
public enum ShieldPairedFlag {
  /// `true` only for a stored boolean `true`. Missing key, wrong type or anything else → `false` ("not sure" →
  /// "Open {app}").
  public static func stored(in defaults: UserDefaults) -> Bool {
    (defaults.object(forKey: ShieldAppGroupKeys.paired) as? Bool) == true
  }

  /// `nil` (pairing state not known) removes the key.
  public static func store(_ paired: Bool?, in defaults: UserDefaults) {
    if let paired {
      defaults.set(paired, forKey: ShieldAppGroupKeys.paired)
    } else {
      defaults.removeObject(forKey: ShieldAppGroupKeys.paired)
    }
  }
}
