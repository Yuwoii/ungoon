import Foundation
import Synchronization
import UngoonCore

// SO-3 / PR-2 / PR-4 (Round 1 Step 6): the on-device file store for why media. Foundation only (no SwiftUI / UIKit),
// so the Linux typecheck covers it.
//
// Rules (Tech Architecture §6.1):
// - files live in the app's own sandbox, `Application Support/WhyMedia/` (originals) and `WhyMedia/thumbs/`
//   (thumbnails); **never** the App Group, so no extension or widget can ever reach them;
// - every write is `[.atomic, .completeFileProtection]`; moved files and both folders get `FileProtectionType.complete`;
// - decision 1 = (a): the folder is excluded from backup, and the flag is set again after every write (Apple: the
//   flag is advisory and can be reset);
// - no required-reason APIs: no creation / modification dates, no free-space query. A full disk shows up as a write
//   error (`WhyMediaStoreError.writeFailed`), which the importer turns into X4-ImportFailed.
// - nothing here is ever logged or sent: not the bytes, not the ids, not a count or size (PR-2).

/// What to store as an item's original.
nonisolated enum WhyMediaOriginal: Sendable {
  /// Encoded bytes (a re-encoded still).
  case data(Data)
  /// A temporary file (an exported video) that is **moved** into the store. The caller still owns it when the write
  /// fails and deletes it then.
  case file(URL)
}

nonisolated enum WhyMediaStoreError: Error, Sendable, Equatable {
  /// The item could not be written completely (disk full, protection or backup flag not set …). Nothing of it is
  /// left in the store.
  case writeFailed
  /// An item's files could not be removed.
  case removeFailed
}

/// The why-media files. Sendable and nonisolated so the importer can write from background work.
nonisolated protocol WhyMediaStore: Sendable {
  /// Stores the original and its thumbnail (JPEG) under `id`, replacing anything stored under that id. All or
  /// nothing: on failure nothing of this id is left.
  func write(id: UUID, kind: WhyMediaKind, original: WhyMediaOriginal, thumbnail: Data) throws
  /// The stored original, or nil when there is none (or the store keeps no files, like the in-memory fake).
  func originalURL(for id: UUID) -> URL?
  /// The stored thumbnail, or nil when there is none.
  func thumbnailURL(for id: UUID) -> URL?
  /// The thumbnail's bytes (nil when missing or unreadable, e.g. while the phone is locked).
  func thumbnailData(for id: UUID) -> Data?
  /// Removes the original and the thumbnail. Removing an id that is not stored is not an error.
  func remove(id: UUID) throws
  /// Removes every item (the private-journal erase, PR-4).
  func removeAll() throws
  /// The ids that have a stored original (input of `WhyMediaRules.sweep`).
  func storedIDs() -> Set<UUID>
}

/// The real store in `Application Support/WhyMedia/`.
nonisolated struct FileWhyMediaStore: WhyMediaStore {
  static let folderName = "WhyMedia"
  static let thumbnailFolderName = "thumbs"

  let root: URL

  init(
    root: URL = URL.applicationSupportDirectory.appending(
      path: FileWhyMediaStore.folderName, directoryHint: .isDirectory)
  ) {
    self.root = root
  }

  var thumbnailFolder: URL {
    root.appending(path: Self.thumbnailFolderName, directoryHint: .isDirectory)
  }

  static func fileExtension(for kind: WhyMediaKind) -> String {
    switch kind {
    case .photo: "jpg"
    case .video: "mov"
    }
  }

  func originalFileURL(id: UUID, kind: WhyMediaKind) -> URL {
    root.appending(path: "\(id.uuidString).\(Self.fileExtension(for: kind))")
  }

  func thumbnailFileURL(id: UUID) -> URL {
    thumbnailFolder.appending(path: "\(id.uuidString).jpg")
  }

  // MARK: Writing

  func write(id: UUID, kind: WhyMediaKind, original: WhyMediaOriginal, thumbnail: Data) throws {
    let files = FileManager.default
    let target = originalFileURL(id: id, kind: kind)
    let thumb = thumbnailFileURL(id: id)
    do {
      try prepareFolders()
      // Fresh ids in practice; an older copy under this id (possibly of the other kind) goes first.
      try remove(id: id)
      // Original first, thumbnail second: a crash in between leaves an original without a reference, which the
      // launch sweep removes. A thumbnail is never left without its original.
      switch original {
      case .data(let data):
        try data.write(to: target, options: [.atomic, .completeFileProtection])
      case .file(let source):
        try files.moveItem(at: source, to: target)
        try protect(target)
      }
      try thumbnail.write(to: thumb, options: [.atomic, .completeFileProtection])
      // Decision 1 = (a): set again after every write, on the folders and on both new files.
      for url in [root, thumbnailFolder, target, thumb] { try excludeFromBackup(url) }
    } catch {
      try? files.removeItem(at: thumb)
      if case .file(let source) = original, !files.fileExists(atPath: source.path),
        files.fileExists(atPath: target.path)
      {
        // The move went through but a later step failed: hand the file back so the caller still owns (and
        // deletes) it, as documented on `WhyMediaOriginal.file`.
        if (try? files.moveItem(at: target, to: source)) == nil {
          try? files.removeItem(at: target)
        }
      } else {
        try? files.removeItem(at: target)
      }
      throw WhyMediaStoreError.writeFailed
    }
  }

  /// Creates both folders (if needed) with `.complete` protection and the backup exclusion.
  private func prepareFolders() throws {
    let files = FileManager.default
    try files.createDirectory(at: thumbnailFolder, withIntermediateDirectories: true)
    try protect(root)
    try protect(thumbnailFolder)
  }

  /// `FileProtectionType.complete` (unreadable while the phone is locked). Darwin only: Linux (NUC typecheck) has
  /// no data-protection classes.
  private func protect(_ url: URL) throws {
    #if canImport(Darwin)
      try FileManager.default.setAttributes(
        [.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
    #endif
  }

  /// Decision 1 = (a): not in the iCloud / computer backup. Darwin only.
  private func excludeFromBackup(_ url: URL) throws {
    #if canImport(Darwin)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      var target = url
      try target.setResourceValues(values)
    #endif
  }

  // MARK: Reading

  func originalURL(for id: UUID) -> URL? {
    WhyMediaKind.allCases.lazy.map { originalFileURL(id: id, kind: $0) }
      .first { FileManager.default.fileExists(atPath: $0.path) }
  }

  func thumbnailURL(for id: UUID) -> URL? {
    let url = thumbnailFileURL(id: id)
    return FileManager.default.fileExists(atPath: url.path) ? url : nil
  }

  func thumbnailData(for id: UUID) -> Data? {
    try? Data(contentsOf: thumbnailFileURL(id: id))
  }

  func storedIDs() -> Set<UUID> {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
    let extensions = Set(WhyMediaKind.allCases.map(Self.fileExtension(for:)))
    return Set(
      names.compactMap { name -> UUID? in
        let url = URL(fileURLWithPath: name)
        guard extensions.contains(url.pathExtension) else { return nil }
        return UUID(uuidString: url.deletingPathExtension().lastPathComponent)
      })
  }

  // MARK: Removing

  func remove(id: UUID) throws {
    // Thumbnail first, original last (see `write`).
    let urls =
      [thumbnailFileURL(id: id)] + WhyMediaKind.allCases.map { originalFileURL(id: id, kind: $0) }
    var failed = false
    for url in urls where FileManager.default.fileExists(atPath: url.path) {
      if (try? FileManager.default.removeItem(at: url)) == nil { failed = true }
    }
    if failed { throw WhyMediaStoreError.removeFailed }
  }

  func removeAll() throws {
    guard FileManager.default.fileExists(atPath: root.path) else { return }
    do {
      try FileManager.default.removeItem(at: root)
    } catch {
      throw WhyMediaStoreError.removeFailed
    }
  }
}

/// Previews, tests and the fake environment: keeps everything in memory, writes no file.
nonisolated final class InMemoryWhyMediaStore: WhyMediaStore {
  struct Item: Sendable, Equatable {
    var kind: WhyMediaKind
    var original: Data
    var thumbnail: Data
  }

  private struct State {
    var items: [UUID: Item] = [:]
    var failWrites = false
  }

  private let state: Mutex<State>

  init(items: [UUID: Item] = [:]) { state = Mutex(State(items: items)) }

  /// Test seam: the next writes fail with `.writeFailed` (disk full, protection error).
  var failWrites: Bool {
    get { state.withLock { $0.failWrites } }
    set { state.withLock { $0.failWrites = newValue } }
  }

  var items: [UUID: Item] { state.withLock { $0.items } }

  func write(id: UUID, kind: WhyMediaKind, original: WhyMediaOriginal, thumbnail: Data) throws {
    let bytes: Data
    switch original {
    case .data(let data): bytes = data
    case .file(let url):
      guard let data = try? Data(contentsOf: url) else { throw WhyMediaStoreError.writeFailed }
      bytes = data
    }
    try state.withLock { state in
      if state.failWrites { throw WhyMediaStoreError.writeFailed }
      state.items[id] = Item(kind: kind, original: bytes, thumbnail: thumbnail)
    }
    // Like the real store, a moved file is no longer at its temporary place.
    if case .file(let url) = original { try? FileManager.default.removeItem(at: url) }
  }

  func originalURL(for id: UUID) -> URL? { nil }
  func thumbnailURL(for id: UUID) -> URL? { nil }
  func thumbnailData(for id: UUID) -> Data? { state.withLock { $0.items[id]?.thumbnail } }
  func remove(id: UUID) throws { state.withLock { _ = $0.items.removeValue(forKey: id) } }
  func removeAll() throws { state.withLock { $0.items.removeAll() } }
  func storedIDs() -> Set<UUID> { state.withLock { Set($0.items.keys) } }
}
