import Foundation

/// App Group `blocker/meta.json` (plan 09 §4): what the app remembers about the Safari list between runs.
/// Device-only. It holds versions, flags and one timestamp; the fingerprint is a digest of the rule file, not a
/// site. It is never sent anywhere.
public struct SafariBlockerMeta: Sendable, Hashable, Codable {
  public static let currentSchema = 1

  public var schema: Int
  /// `manifest.json` version the stored rules were built from.
  public var listVersion: Int?
  /// SHA-256 (hex) of the rule bytes last handed to `apply` successfully. Cleared before every reload
  /// (`recordingReloadStarted`), so a reload that failed or never finished (process killed between writing the
  /// file and the reload) is never taken for "unchanged" by the next sync.
  public var rulesFingerprint: String?
  /// Ungoon wants the list on (a category is on or an own site exists). Written **before** any change the app
  /// makes itself (§7.3), through `expecting(_:)`.
  public var expectedEnabled: Bool
  /// The switch was seen on at least once: tells "switched off" from "not set up".
  public var everSeenOn: Bool
  /// The switch was seen on while the list was wanted, since Ungoon's last own change. Kept for the file format;
  /// since the owner decision of 2026-12-09 it no longer arms the partner alert (`everSeenOn` does).
  public var seenOnSinceExpected: Bool
  /// A switch-off was reported to the partner and not yet restored (one open episode).
  public var switchedOffReported: Bool
  /// Last call of `openSettings` that reached the system (`SafariBlockerSettingsThrottle`).
  public var lastSettingsOpenAt: Date?

  public init(
    listVersion: Int? = nil, rulesFingerprint: String? = nil, expectedEnabled: Bool = false,
    everSeenOn: Bool = false, seenOnSinceExpected: Bool = false,
    switchedOffReported: Bool = false, lastSettingsOpenAt: Date? = nil
  ) {
    self.schema = Self.currentSchema
    self.listVersion = listVersion
    self.rulesFingerprint = rulesFingerprint
    self.expectedEnabled = expectedEnabled
    self.everSeenOn = everSeenOn
    self.seenOnSinceExpected = seenOnSinceExpected
    self.switchedOffReported = switchedOffReported
    self.lastSettingsOpenAt = lastSettingsOpenAt
  }

  /// A fresh install: nothing wanted, nothing seen, no rules written.
  public static let initial = SafariBlockerMeta()

  public init(from decoder: Decoder) throws {
    let box = try decoder.container(keyedBy: CodingKeys.self)
    schema = try box.decodeIfPresent(Int.self, forKey: .schema) ?? Self.currentSchema
    listVersion = try box.decodeIfPresent(Int.self, forKey: .listVersion)
    rulesFingerprint = try box.decodeIfPresent(String.self, forKey: .rulesFingerprint)
    expectedEnabled = try box.decodeIfPresent(Bool.self, forKey: .expectedEnabled) ?? false
    everSeenOn = try box.decodeIfPresent(Bool.self, forKey: .everSeenOn) ?? false
    seenOnSinceExpected =
      try box.decodeIfPresent(Bool.self, forKey: .seenOnSinceExpected) ?? false
    switchedOffReported =
      try box.decodeIfPresent(Bool.self, forKey: .switchedOffReported) ?? false
    lastSettingsOpenAt = try box.decodeIfPresent(Date.self, forKey: .lastSettingsOpenAt)
  }

  /// Ungoon's own change (§7.2): the list is wanted or no longer wanted.
  ///
  /// Owner decisions 2026-12-09: when the list is no longer wanted, an open switch-off episode ends quietly (the
  /// heartbeat then says `not_set_up`, and the server closes the episode without a push). When it is wanted again
  /// while the switch is still off, the next read tells the partner again (`SafariBlockerTamperClassifier`).
  public func expecting(_ expected: Bool) -> SafariBlockerMeta {
    guard expected != expectedEnabled else { return self }
    var copy = self
    copy.expectedEnabled = expected
    copy.seenOnSinceExpected = false
    if !expected { copy.switchedOffReported = false }
    return copy
  }

  /// Right before the rules are written and reloaded: what was applied is no longer known until the reload
  /// worked (`recordingApplied`). A failed reload, or a process killed between the write and the reload, is then
  /// planned again by the next sync (`SafariBlockerSync.plan`, `.firstLaunch`).
  public func recordingReloadStarted() -> SafariBlockerMeta {
    var copy = self
    copy.rulesFingerprint = nil
    return copy
  }

  /// After `apply` succeeded with rules of this fingerprint, built from this list version.
  public func recordingApplied(fingerprint: String, listVersion: Int) -> SafariBlockerMeta {
    var copy = self
    copy.rulesFingerprint = fingerprint
    copy.listVersion = listVersion
    return copy
  }

  /// After every `openSettings` call that reached the system: a success, and also a rate-limited failure (the
  /// system's own window is then evidently still running).
  public func recordingSettingsOpen(at now: Date) -> SafariBlockerMeta {
    var copy = self
    copy.lastSettingsOpenAt = now
    return copy
  }

  /// Stable bytes (sorted keys) for `blocker/meta.json`.
  public func encoded() throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    encoder.dateEncodingStrategy = .secondsSince1970
    return try encoder.encode(self)
  }

  /// Tolerant: a missing or unreadable file is `initial`. That errs on the quiet side: nothing was "ever seen
  /// on", so a switch that is off reads "not set up" and no partner alert is raised from a broken file.
  public static func decode(_ data: Data?) -> SafariBlockerMeta {
    guard let data else { return .initial }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .secondsSince1970
    return (try? decoder.decode(SafariBlockerMeta.self, from: data)) ?? .initial
  }
}
