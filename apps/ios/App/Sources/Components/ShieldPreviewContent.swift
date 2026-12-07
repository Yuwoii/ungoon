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
  /// `ShieldConfigurationExtension.title(level:slot:)` / `subtitle(level:state:)`.
  nonisolated struct ShieldPreviewContent: Sendable, Equatable {
    let style: ShieldStyleSpec
    let title: String
    let subtitle: String
    /// Primary button ("Close") and secondary button (`ShieldCopy.getHelp`).
    let primaryLabel: String
    let secondaryLabel: String

    var level: Level { style.level }
    var variant: ShieldStyleVariant { style.variant }

    init(level: Level, variant: ShieldStyleVariant, module: String = "Gaming") {
      style = ShieldStyle.resolve(level: level, variant: variant)
      title = Self.title(level: level, module: module)
      subtitle = Self.subtitle(level: level)
      primaryLabel = "Close"
      secondaryLabel = "Get help"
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
    static func subtitle(level: Level) -> String {
      let app = BuildInfo.product
      return switch level {
      case .nudge: "Take a moment. Get help opens a pause in \(app)."
      case .commit: "Get help starts the wait in \(app)."
      case .lockdown: "Get help has tools for the urge."
      }
    }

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
