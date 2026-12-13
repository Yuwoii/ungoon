// The block-screen texts that depend on the level (issue 11, owner decisions 2026-12-09; replaces the one constant
// "Get help"). WHICH text is shown is decided in UngoonCore (`ShieldCopyRules`, tested on Linux); this file only
// turns that choice into words. Compiled into the app AND the three extensions, ONLY by project.screentime.yml
// (flag UNGOON_FAMILY_CONTROLS); only the ShieldConfiguration extension calls it.
// `String(localized:)` reads the catalog of the bundle it runs in: Extensions/Shared/Localizable.xcstrings in an
// extension (EN + DE). X1 keeps its own title "Get help" in the app's catalog.
#if UNGOON_FAMILY_CONTROLS
  import Foundation
  import UngoonCore

  nonisolated enum ShieldCopy {
    /// S1–S3 secondary button: says what the tap leads to. Every press still opens X1 (ShieldAction is unchanged).
    static func secondaryButton(_ copy: ShieldSecondaryButtonCopy) -> String {
      switch copy {
      case .openAfterPause(let seconds): String(localized: "Open after \(seconds) seconds")
      case .giveReason: String(localized: "Give a reason to open")
      case .askPartner: String(localized: "Ask partner to open")
      case .openApp: String(localized: "Open \(BuildInfo.product)")
      }
    }

    /// The subtitle when the app wrote no state for the module (≤ 90 characters).
    static func plainSubtitle(_ copy: ShieldPlainSubtitleCopy) -> String {
      switch copy {
      case .opensAfterPause(let seconds, let minutes):
        String(localized: "Opens for \(minutes) min after an \(seconds)-second pause.")
      case .reasonWhileWaiting(let minutes):
        String(localized: "Write a reason while you wait. Then it opens for \(minutes) min.")
      case .partnerOnly: String(localized: "Only your partner can open it.")
      case .openAppForHelp: String(localized: "Open \(BuildInfo.product) for help with the urge.")
      }
    }
  }
#endif
