import UngoonCore

/// The product name shown in copy (brief D1). Specs use the `{{APP}}` token; the app resolves it here only, so a
/// rename is one change. The bundle ID prefix is PROVISIONAL (brief D1) and shown in debug builds only (T1).
nonisolated enum AppBrand {
  static let name = BuildInfo.product
  static let provisionalBundleID = BuildInfo.provisionalBundleIDPrefix
  /// Placeholder invite-link host (wireframes W-Q7): no domain has been bought.
  static let inviteLinkHost = "ungoon.app"
}
