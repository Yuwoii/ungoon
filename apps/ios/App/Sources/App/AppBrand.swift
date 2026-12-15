import UngoonCore

/// The product name shown in copy (brief D1). Specs use the `{{APP}}` token; the app resolves it here only, so a
/// rename is one change. The bundle ID prefix is final (brief D1, 2026-12-03) and shown in debug builds only (T1).
nonisolated enum AppBrand {
  static let name = BuildInfo.product
  static let bundleID = BuildInfo.bundleIDPrefix
  /// Placeholder invite-link host (wireframes W-Q7): no domain has been bought.
  static let inviteLinkHost = "ungoon.app"
  /// Whether invite links are shown and shared. **false** until the owner owns the host and it answers: a link on
  /// a domain nobody controls must not be sent to a friend (it is dead today and could be someone else's page
  /// tomorrow). While false, P3 and the share text carry the code only; P4 still reads a code out of a pasted link.
  static let isInviteLinkLive = false
  /// The published contact for Report (SQ-12, App Review 1.2; legal pack {{CONTACT_EMAIL}}). nil until the owner
  /// publishes one: while nil, the squad Report buttons are hidden (a mail to nobody must not be offered).
  static let contactEmail: String? = nil
}
