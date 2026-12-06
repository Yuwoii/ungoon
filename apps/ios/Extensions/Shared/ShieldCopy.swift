// The one block-screen label shared by every level (05 User Flows G3; Improvement Round 1 shared conventions).
// Compiled into the app AND the three extensions, ONLY by project.screentime.yml (flag UNGOON_FAMILY_CONTROLS).
// `String(localized:)` reads the catalog of the bundle it runs in: Extensions/Shared/Localizable.xcstrings in an
// extension, App/Resources/Localizable.xcstrings in the app (both hold "Get help" in EN + DE).
#if UNGOON_FAMILY_CONTROLS
  import Foundation

  nonisolated enum ShieldCopy {
    /// S1–S3 secondary button on every level, and the only way into X1 from a block screen (also the way to open a
    /// Nudge or Commit target on purpose). No submenu (G3).
    static var getHelp: String { String(localized: "Get help") }
  }
#endif
