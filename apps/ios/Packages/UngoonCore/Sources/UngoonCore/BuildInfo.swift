// Tooling stub (PHASE 0): proves the package builds and tests on both hosts. Real rules land via swift-core-engineer.
public enum BuildInfo {
  /// Working name (brief D1); user-facing copy uses the `{{APP}}` token in specs.
  public static let product = "Ungoon"
  /// PROVISIONAL bundle ID prefix (brief D1): confirm when the Apple Developer account exists.
  public static let provisionalBundleIDPrefix = "ch.phish.ungoon"
  /// 0 = no Apple Developer account: Simulator + FakeScreenTimeAdapter only (CLAUDE.md `PHASE:` line).
  public static let phase = 0
}
