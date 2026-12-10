import Foundation
import UngoonCore

// The SwiftUI-free half of `ShieldPreview` (06 Wireframes §11, Round 1 Step 5; Hearth 2026-12-06): what goes into the 9 shield
// template slots for one level and debug variant. Kept here so the Linux typecheck and AppTests cover it.
// DEBUG and TestFlight (`DEBUG_TESTFLIGHT`) only, like the debug row that opens it; never in an App Store build.
#if DEBUG || DEBUG_TESTFLIGHT
  /// One block screen as the ShieldConfiguration extension would fill it: the style (colours + mark) from the
  /// **same** `ShieldStyle.resolve(level:variant:)` the extension calls, plus English sample texts.
  ///
  /// The texts mirror the extension's plain (no app-written state) S1–S3 copy for a sample module. They are verbatim
  /// English on purpose: the extension's catalog is not compiled into the app's Simulator build, and this is an
  /// owner-testing screen (like the other debug rows, not translated). The real texts live in
  /// `ShieldConfigurationExtension.title(level:slot:)` and `ShieldCopy` (Extensions/Shared). Which secondary label
  /// and subtitle a level gets is decided by the same `ShieldCopyRules` the extension calls (issue 11).
  nonisolated struct ShieldPreviewContent: Sendable, Equatable {
    let style: ShieldStyleSpec
    let title: String
    let subtitle: String
    /// Primary button ("Close") and the per-level secondary button (`ShieldCopy.secondaryButton`).
    let primaryLabel: String
    let secondaryLabel: String

    var level: Level { style.level }
    var variant: ShieldStyleVariant { style.variant }

    /// `paired` only matters on Lockdown: with a partner "Ask partner to open", without "Open {app}".
    init(level: Level, variant: ShieldStyleVariant, module: String = "Gaming", paired: Bool = true) {
      style = ShieldStyle.resolve(level: level, variant: variant)
      title = Self.title(level: level, module: module)
      subtitle = Self.subtitle(level: level, paired: paired)
      primaryLabel = "Close"
      secondaryLabel = Self.secondaryLabel(
        ShieldCopyRules.secondaryButton(level: level, paired: paired, state: .plain))
    }

    /// The secondary button (same English wording as `ShieldCopy.secondaryButton`).
    static func secondaryLabel(_ copy: ShieldSecondaryButtonCopy) -> String {
      switch copy {
      case .openAfterPause(let seconds): "Open after \(seconds) seconds"
      case .giveReason: "Give a reason to open"
      case .askPartner: "Ask partner to open"
      case .openApp: "Open \(BuildInfo.product)"
      }
    }

    /// S1-Default / S2-Default / S3-Locked titles (same wording as the extension).
    static func title(level: Level, module: String) -> String {
      switch level {
      case .nudge: "\(module): pause first"
      case .commit: "\(module): wait, then say why"
      case .lockdown: "\(module) is locked"
      }
    }

    /// The plain default subtitles (same wording as the extension).
    static func subtitle(level: Level, paired: Bool = true) -> String {
      switch ShieldCopyRules.plainSubtitle(level: level, paired: paired) {
      case .opensAfterPause(let seconds, let minutes):
        "Opens for \(minutes) min after an \(seconds)-second pause."
      case .reasonWhileWaiting(let minutes): "Write a reason while you wait. Then it opens for \(minutes) min."
      case .partnerOnly: "Only your partner can open it."
      case .openAppForHelp: "Open \(BuildInfo.product) for help with the urge."
      }
    }

    /// The grey pill iOS draws behind the secondary button (measured on the device, issue 11 §1). Not a slot of
    /// `ShieldConfiguration`: the preview draws it so the label is judged on what it really sits on.
    static let secondaryPill: BrandRGB = BrandPalette.shieldSecondaryPillMeasured

    /// The short screen name used in the preview board (S1 Nudge, S2 Commit, S3 Lockdown).
    static func screenID(_ level: Level) -> String {
      switch level {
      case .nudge: "S1"
      case .commit: "S2"
      case .lockdown: "S3"
      }
    }

    /// "Hearth", "B", "C", "Plain" (verbatim, owner testing only).
    static func variantLabel(_ variant: ShieldStyleVariant) -> String {
      switch variant {
      case .hearth: "Hearth"
      case .b: "B"
      case .c: "C"
      case .plain: "Plain"
      }
    }
  }
#endif
