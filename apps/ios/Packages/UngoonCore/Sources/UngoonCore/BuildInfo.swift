// Tooling stub: proves the package builds and tests on both hosts. Real rules land via swift-core-engineer.
public enum BuildInfo {
  /// Working name (brief D1); user-facing copy uses the `{{APP}}` token in specs.
  public static let product = "Loggout"
  /// Bundle ID prefix, final since 2026-12-03 (brief D1). Extensions are `<prefix>.<ExtensionName>`, the App Group
  /// is `group.<prefix>`.
  public static let bundleIDPrefix = "ch.phish.ungoon"
  /// 1 = Apple Developer account active (2026-12-03): Simulator keeps FakeScreenTimeAdapter, device builds use
  /// project.screentime.yml (CLAUDE.md `PHASE:` line).
  public static let phase = 1
}
