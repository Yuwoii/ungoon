import UngoonCore

/// The product name shown in copy (brief D1; "Loggout", owner 2026-12-16). Code, targets, bundle IDs and the repo keep
/// the working name "Ungoon" on purpose. Specs use the `{{APP}}` token; the app resolves it here only, so a
/// rename is one change. The bundle ID prefix is final (brief D1, 2026-12-03) and shown in debug builds only (T1).
nonisolated enum AppBrand {
  static let name = BuildInfo.product
  static let bundleID = BuildInfo.bundleIDPrefix
  /// Invite-link host (wireframes W-Q7; the owner holds it since 2026-12-10). Nothing answers there yet (R2-6).
  static let inviteLinkHost = "loggout.com"
  /// Whether invite links are shown and shared. **false** until the invite page and the universal links answer on
  /// the host (R2-6): a dead link must not be sent to a friend. While false, P3 and the share text carry the
  /// code only; P4 still reads a code out of a pasted link.
  static let isInviteLinkLive = false
  /// The published contact for Report (SQ-12, App Review 1.2; legal pack {{CONTACT_EMAIL}}; owner
  /// 2026-12-16). **No build may be uploaded before a test mail to this address arrives** (loggout.com has to move to
  /// Cloudflare Email Routing first). nil would hide the squad Report buttons.
  static let contactEmail: String? = "support@loggout.com"
}
