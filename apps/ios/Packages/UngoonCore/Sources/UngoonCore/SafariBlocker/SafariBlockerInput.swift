import Foundation

// Step 7 slice 3 (note 09 §6.4, §7.3): what the app feeds the rule builder, what it keeps in the App Group between
// runs, and how it reads the visible "Test now" sheet. Pure: no clock, no I/O. Device-only (D7): none of these types
// is ever sent; `SafariBlockerInput` holds own sites and must never be logged.

/// The rule builder's input, taken from the modules that are on right now (WB-5: the device filter is the union of
/// every enabled module's filter). Two equal inputs build the same bytes (`SafariBlockerRules.build`), so the app
/// rebuilds only when this changes.
public struct SafariBlockerInput: Sendable, Hashable {
  public var categories: Set<SafariBlockerCategory>
  /// Distinct own sites of all enabled modules (≤ `WebFilterPlanner.ownSiteCap`, the edit check keeps it there).
  public var ownSites: Set<String>

  public init(categories: Set<SafariBlockerCategory> = [], ownSites: Set<String> = []) {
    self.categories = categories
    self.ownSites = ownSites
  }

  /// From the stored modules: only enabled modules of a kind with web blocking count (a module switched off through
  /// the M7 gate, or saved "needs access", contributes nothing).
  public init(modules: some Collection<Module>) {
    let filters = modules.filter { $0.isEnabled && $0.id.kind.supportsWebBlocking }.map(\.webFilter)
    self.init(
      categories: SafariBlockerCategory.enabled(by: filters),
      ownSites: WebFilterSetting.combined(filters).customDomains)
  }

  /// `expectedEnabled` (§7.3): Ungoon wants the Safari blocker on.
  public var isNeeded: Bool {
    SafariBlockerRules.isNeeded(categories: categories, ownSites: ownSites)
  }
}

/// What the app keeps in the App Group (`blocker/meta.json`) between runs, so a background run on a locked phone
/// (no device snapshot) can still classify (§7.3). Holds no domain, no category and no list.
public struct SafariBlockerMeta: Sendable, Codable, Hashable {
  /// The classifier's memory.
  public var record: SafariBlockerRecord
  /// Written by the app before any change it makes itself (§7.3).
  public var expectedEnabled: Bool
  /// Review H3: SHA-256 (hex, `SHA256Digest`) of the rule file Safari last reloaded successfully; nil = none yet
  /// (also meta written before H3). Only a digest of the file, no domain (D7). `applyRules` skips a reload only when
  /// this matches.
  public var appliedRulesDigest: String?

  public init(
    record: SafariBlockerRecord = .initial, expectedEnabled: Bool = false,
    appliedRulesDigest: String? = nil
  ) {
    self.record = record
    self.expectedEnabled = expectedEnabled
    self.appliedRulesDigest = appliedRulesDigest
  }

  /// Fresh install (also after delete + reinstall: the App Group goes with the app).
  public static let initial = SafariBlockerMeta()
}

/// One load in the visible "Test now" sheet (§6.4): `didCompleteInitialLoad` true / false, or nil when the sheet
/// could not be shown or timed out.
public enum SafariBlockerTestLoad: Sendable, Hashable {
  case loaded
  case failed
  case noAnswer
}

/// What "Test now" tells the user (§6.4, device test 10: 10/10 on the spike phone; review H2).
public enum SafariBlockerTestResult: Sendable, Hashable {
  /// The built-rules canary was blocked and the control page opened: Safari runs Ungoon's full rule file.
  case blocking
  /// Both canaries opened: no rules are active (switch off, or rules not loaded yet).
  case notBlocking
  /// The built-rules canary opened but the fallback canary was blocked: Safari runs only the extension's backup rules
  /// (`fallback.json`), so no site is blocked yet. Usually right after delete + reinstall; "Try again" rebuilds.
  case backupOnly
  /// Neither result is usable (no connection, the sheet was closed early, no window): nothing is claimed.
  case unknown

  /// The built-rules canary decides; a canary that failed only counts as "blocked" when the control page opened,
  /// otherwise the phone may simply be offline. When the built-rules canary opened, `fallback` (the
  /// `fallbackCanaryURL` load, nil = not loaded) tells "backup rules only" from "no rules".
  public static func from(
    canary: SafariBlockerTestLoad, control: SafariBlockerTestLoad,
    fallback: SafariBlockerTestLoad? = nil
  ) -> Self {
    switch (canary, control) {
    case (.loaded, .loaded): fallback == .failed ? .backupOnly : .notBlocking
    case (.loaded, _): .notBlocking
    case (.failed, .loaded): .blocking
    default: .unknown
    }
  }

  /// "Test now" loads `SafariBlockerRules.fallbackCanaryURL` as a third step only when the built-rules canary opened.
  public static func needsFallbackLoad(canary: SafariBlockerTestLoad) -> Bool { canary == .loaded }
}
