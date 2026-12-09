import Foundation
import UngoonCore

// Step 7 (note 09 §7.3, ADR-0003): the classifier's memory and `expectedEnabled`, kept in the App Group
// (`blocker/meta.json`) so a background run on a locked phone, which cannot read the device snapshot, can still
// classify and fill the heartbeat's `web_blocker_state`. Holds no domain, no category and no list (D7).

/// Where the Safari blocker's App Group files live. Shared by the real adapter and the meta store; the extension
/// repeats the same two names (it does not link the app's code).
nonisolated enum SafariBlockerFiles {
  static let appGroupID = "group.ch.phish.ungoon"
  /// `<App Group>/blocker/`. Created by the app on the first write; the extension never relies on it (§9.1).
  static let folderName = "blocker"
  static let rulesName = "rules.json"
  static let rulesTempName = "rules.json.tmp"
  static let metaName = "meta.json"
}

/// Reads and writes `SafariBlockerMeta`.
protocol SafariBlockerMetaStore {
  /// nil = nothing stored yet (fresh install) or unreadable.
  func load() -> SafariBlockerMeta?
  func save(_ meta: SafariBlockerMeta)
}

/// Previews, tests and the Simulator build (no App Group there).
final class InMemorySafariBlockerMetaStore: SafariBlockerMetaStore {
  private(set) var stored: SafariBlockerMeta?
  private(set) var saveCount = 0

  init(stored: SafariBlockerMeta? = nil) { self.stored = stored }

  func load() -> SafariBlockerMeta? { stored }

  func save(_ meta: SafariBlockerMeta) {
    stored = meta
    saveCount += 1
  }
}

#if UNGOON_FAMILY_CONTROLS
  /// The device build: `<App Group>/blocker/meta.json`, readable after the first unlock (background runs on a locked
  /// phone read it, §7.3).
  struct AppGroupSafariBlockerMetaStore: SafariBlockerMetaStore {
    private var url: URL? {
      FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: SafariBlockerFiles.appGroupID)?
        .appendingPathComponent(SafariBlockerFiles.folderName, isDirectory: true)
        .appendingPathComponent(SafariBlockerFiles.metaName, isDirectory: false)
    }

    func load() -> SafariBlockerMeta? {
      guard let url, let data = try? Data(contentsOf: url) else { return nil }
      return try? JSONDecoder().decode(SafariBlockerMeta.self, from: data)
    }

    func save(_ meta: SafariBlockerMeta) {
      guard let url, let data = try? JSONEncoder().encode(meta) else { return }
      try? FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try? data.write(
        to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
  }
#endif
