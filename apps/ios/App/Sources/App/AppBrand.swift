import UngoonCore

/// The product name shown in copy (brief D1). Specs use the `{{APP}}` token; the app resolves it here only, so a
/// rename is one change. The bundle ID prefix is final (brief D1, 2026-12-03) and shown in debug builds only (T1).
nonisolated enum AppBrand {
  static let name = BuildInfo.product
  static let bundleID = BuildInfo.bundleIDPrefix
  /// Placeholder invite-link host (wireframes W-Q7): no domain has been bought.
  static let inviteLinkHost = "ungoon.app"
}
