import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// SO-3 / PR-2 / PR-4 (Round 1 Step 6): why-media references in the snapshot and the on-device file store.
@Suite("SO-3 why media: snapshot and file store")
struct WhyMediaStoreTests {
  static let created = Date(timeIntervalSince1970: 1_796_000_000)

  static func refs(_ count: Int, caption: String? = nil) -> [WhyMediaRef] {
    let scopes: [WhyMediaScope] = [.general] + ModuleSlot.allCases.map(WhyMediaScope.module)
    return (0..<count).map { index in
      WhyMediaRef(
        kind: index.isMultiple(of: 3) ? .video : .photo, scope: scopes[index % scopes.count],
        createdAt: created + Double(index) * 3600,
        durationSeconds: index.isMultiple(of: 3) ? 59.97 : nil, caption: caption)
    }
  }

  static func scratchRoot() -> URL {
    FileManager.default.temporaryDirectory
      .appending(path: "ungoon-why-media-\(UUID().uuidString)", directoryHint: .isDirectory)
      .appending(path: FileWhyMediaStore.folderName, directoryHint: .isDirectory)
  }

  static func contents(of folder: URL) -> [String] {
    ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
  }

  // MARK: Snapshot

  @Test func snapshotWithoutWhyMediaDecodes() throws {
    var snapshot = DeviceSnapshot()
    snapshot.whyNote = "For the flat."
    snapshot.whyMedia = Self.refs(2)
    var object = try #require(
      try JSONSerialization.jsonObject(with: try JSONEncoder().encode(snapshot)) as? [String: Any])
    #expect(object["whyMedia"] != nil)
    object.removeValue(forKey: "whyMedia")
    let old = try JSONDecoder().decode(
      DeviceSnapshot.self, from: try JSONSerialization.data(withJSONObject: object))
    #expect(old.whyMedia == nil)
    #expect(old.whyNote == "For the flat.")
  }

  @Test func snapshotRoundTripsReferences() throws {
    var snapshot = DeviceSnapshot()
    snapshot.whyMedia = Self.refs(5, caption: "Mila am See")
    let again = try JSONDecoder().decode(
      DeviceSnapshot.self, from: try JSONEncoder().encode(snapshot))
    #expect(again == snapshot)
  }

  @Test func emptySnapshotWritesNoWhyMediaKey() throws {
    let text = String(decoding: try JSONEncoder().encode(DeviceSnapshot()), as: UTF8.self)
    #expect(!text.contains("whyMedia"))
  }

  /// References only: 20 of them, each with a full-length caption, add less than 8 KB to the snapshot.
  @Test func twentyRefsStayUnderEightKilobytes() throws {
    let caption = String(
      String(repeating: "Für Mila und die Sommerabende am Rhein, weil sie es wert sind. ", count: 3)
        .prefix(WhyMediaRules.captionLimit))
    #expect(caption.count == WhyMediaRules.captionLimit)
    var snapshot = DeviceSnapshot()
    let empty = try JSONEncoder().encode(snapshot).count
    snapshot.whyMedia = Self.refs(20, caption: caption)
    let full = try JSONEncoder().encode(snapshot).count
    #expect(full - empty < 8 * 1024, "20 refs take \(full - empty) bytes")
  }

  /// PR-2: never bytes in the snapshot. A reference holds no `Data` and no URL.
  @Test func snapshotHoldsNoMediaBytes() throws {
    let bytes = Data("JPEG-BYTES-0xFFD8".utf8)
    let store = InMemoryWhyMediaStore()
    var snapshot = DeviceSnapshot()
    snapshot.whyMedia = Self.refs(3)
    for ref in snapshot.whyMedia ?? [] {
      try store.write(id: ref.id, kind: ref.kind, original: .data(bytes), thumbnail: bytes)
    }
    let text = String(decoding: try JSONEncoder().encode(snapshot), as: UTF8.self)
    #expect(!text.contains(bytes.base64EncodedString()))
    #expect(!text.contains("JPEG-BYTES"))
    #expect(!text.contains("file:") && !text.contains("WhyMedia/"))
  }

  // MARK: File store

  @Test func fileStoreWritesOriginalAndThumbnailAndRemovesBoth() throws {
    let root = Self.scratchRoot()
    defer { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }
    let store = FileWhyMediaStore(root: root)
    let photo = UUID()
    try store.write(
      id: photo, kind: .photo, original: .data(Data("still".utf8)), thumbnail: Data("thumb".utf8))

    let original = try #require(store.originalURL(for: photo))
    let thumbnail = try #require(store.thumbnailURL(for: photo))
    #expect(original.lastPathComponent == "\(photo.uuidString).jpg")
    #expect(original.deletingLastPathComponent().lastPathComponent == FileWhyMediaStore.folderName)
    #expect(thumbnail.deletingLastPathComponent().lastPathComponent == "thumbs")
    #expect(try Data(contentsOf: original) == Data("still".utf8))
    #expect(store.thumbnailData(for: photo) == Data("thumb".utf8))
    #expect(store.storedIDs() == [photo])

    try store.remove(id: photo)
    #expect(store.originalURL(for: photo) == nil)
    #expect(store.thumbnailURL(for: photo) == nil)
    #expect(store.storedIDs().isEmpty)
    // Removing again is not an error.
    try store.remove(id: photo)
  }

  @Test func fileStoreMovesATemporaryVideoIn() throws {
    let root = Self.scratchRoot()
    defer { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }
    let store = FileWhyMediaStore(root: root)
    let temp = root.deletingLastPathComponent().appending(path: "export.mov")
    try FileManager.default.createDirectory(
      at: temp.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("movie".utf8).write(to: temp)

    let video = UUID()
    try store.write(id: video, kind: .video, original: .file(temp), thumbnail: Data("t".utf8))
    let original = try #require(store.originalURL(for: video))
    #expect(original.pathExtension == "mov")
    #expect(try Data(contentsOf: original) == Data("movie".utf8))
    #expect(!FileManager.default.fileExists(atPath: temp.path))
  }

  @Test func failedMoveLeavesNothingAndKeepsTheSource() throws {
    let root = Self.scratchRoot()
    defer { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }
    let store = FileWhyMediaStore(root: root)
    let missing = root.deletingLastPathComponent().appending(path: "gone.mov")
    let id = UUID()
    #expect(throws: WhyMediaStoreError.writeFailed) {
      try store.write(id: id, kind: .video, original: .file(missing), thumbnail: Data("t".utf8))
    }
    #expect(store.storedIDs().isEmpty)
    #expect(store.thumbnailURL(for: id) == nil)
  }

  @Test func removeAllEmptiesTheFolder() throws {
    let root = Self.scratchRoot()
    defer { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }
    let store = FileWhyMediaStore(root: root)
    for _ in 0..<3 {
      try store.write(
        id: UUID(), kind: .photo, original: .data(Data("p".utf8)), thumbnail: Data("t".utf8))
    }
    #expect(store.storedIDs().count == 3)
    #expect(Self.contents(of: store.thumbnailFolder).count == 3)

    try store.removeAll()
    #expect(store.storedIDs().isEmpty)
    #expect(Self.contents(of: root).isEmpty)
    #expect(Self.contents(of: store.thumbnailFolder).isEmpty)
    // Nothing stored is not an error, and the store works again afterwards.
    try store.removeAll()
    let again = UUID()
    try store.write(
      id: again, kind: .photo, original: .data(Data("p".utf8)), thumbnail: Data("t".utf8))
    #expect(store.storedIDs() == [again])
  }

  @Test func storedIDsIgnoreThumbnailsAndStrangers() throws {
    let root = Self.scratchRoot()
    defer { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }
    let store = FileWhyMediaStore(root: root)
    let id = UUID()
    try store.write(
      id: id, kind: .photo, original: .data(Data("p".utf8)), thumbnail: Data("t".utf8))
    try Data("x".utf8).write(to: root.appending(path: "notes.txt"))
    try Data("x".utf8).write(to: root.appending(path: "not-a-uuid.jpg"))
    #expect(store.storedIDs() == [id])
    // Feeds the launch sweep: a reference without a file goes, the file stays referenced.
    let ref = WhyMediaRef(id: id, kind: .photo, scope: .general, createdAt: Self.created)
    let lost = WhyMediaRef(kind: .photo, scope: .general, createdAt: Self.created)
    let sweep = WhyMediaRules.sweep(refs: [ref, lost], fileIDs: store.storedIDs())
    #expect(sweep.kept == [ref] && sweep.dropped == [lost] && sweep.orphanFileIDs.isEmpty)
  }

  #if canImport(Darwin)
    /// Decision 1 = (a) and Tech Architecture §6.1: `.complete` protection and no backup, on the folders and on
    /// every stored file. Darwin only (Linux has neither).
    @Test func filesAreProtectedAndExcludedFromBackup() throws {
      let root = Self.scratchRoot()
      defer { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }
      let store = FileWhyMediaStore(root: root)
      let temp = root.deletingLastPathComponent().appending(path: "clip.mov")
      try FileManager.default.createDirectory(
        at: temp.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data("movie".utf8).write(to: temp)
      let photo = UUID()
      let video = UUID()
      try store.write(
        id: photo, kind: .photo, original: .data(Data("p".utf8)), thumbnail: Data("t".utf8))
      try store.write(id: video, kind: .video, original: .file(temp), thumbnail: Data("t".utf8))

      let urls = [
        root, store.thumbnailFolder,
        try #require(store.originalURL(for: photo)), try #require(store.thumbnailURL(for: photo)),
        try #require(store.originalURL(for: video)), try #require(store.thumbnailURL(for: video)),
      ]
      for url in urls {
        let values = try url.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true, "\(url.lastPathComponent)")
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        // The Simulator / macOS may report no class at all; where one is reported it must be `.complete`.
        if let protection = attributes[.protectionKey] as? FileProtectionType {
          #expect(protection == .complete, "\(url.lastPathComponent)")
        }
      }
    }
  #endif

  // MARK: Fake

  @Test func inMemoryStoreBehavesLikeTheFileStore() throws {
    let store = InMemoryWhyMediaStore()
    let id = UUID()
    try store.write(
      id: id, kind: .photo, original: .data(Data("p".utf8)), thumbnail: Data("t".utf8))
    #expect(store.storedIDs() == [id])
    #expect(store.thumbnailData(for: id) == Data("t".utf8))
    try store.remove(id: id)
    #expect(store.storedIDs().isEmpty)

    store.failWrites = true
    #expect(throws: WhyMediaStoreError.writeFailed) {
      try store.write(
        id: UUID(), kind: .photo, original: .data(Data("p".utf8)), thumbnail: Data("t".utf8))
    }
    store.failWrites = false
    try store.write(id: id, kind: .video, original: .data(Data("v".utf8)), thumbnail: Data())
    try store.removeAll()
    #expect(store.items.isEmpty)
  }

  @MainActor
  @Test func environmentsWireAStore() {
    #expect(AppEnvironment.fake().media is InMemoryWhyMediaStore)
    let media = InMemoryWhyMediaStore()
    #expect(AppEnvironment.fake(media: media).media as? InMemoryWhyMediaStore === media)
  }

  /// No required-reason APIs in why-media code (Tech Architecture §6.1, PF-34): no file dates, no free-space query.
  @Test func storeUsesNoRequiredReasonAPIs() throws {
    var url = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
    for _ in 0..<2 { url.deleteLastPathComponent() }
    let source = try String(
      contentsOf: url.appending(path: "App/Sources/Environment/WhyMediaStore.swift"),
      encoding: .utf8)
    for symbol in [
      "creationDate", "modificationDate", "contentModificationDate", "creationDateKey",
      "attributesOfItem", "volumeAvailableCapacity", "systemFreeSize", "attributesOfFileSystem",
      "systemSize", "statfs", "fileSize", "UserDefaults", "import " + "SwiftUI",
      "import " + "UIKit",
    ] {
      #expect(!source.contains(symbol), "WhyMediaStore.swift uses \(symbol)")
    }
  }

  /// Why media never reaches the network layer or an extension (D7, PR-2; Tech Architecture §6.1): no file under
  /// `App/Sources/Services/` or `Extensions/` names it.
  @Test func servicesAndExtensionsNeverReferenceWhyMedia() throws {
    var ios = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
    for _ in 0..<2 { ios.deleteLastPathComponent() }
    let folders = [ios.appending(path: "App/Sources/Services"), ios.appending(path: "Extensions")]
    var checked = 0
    for folder in folders {
      let enumerator = try #require(FileManager.default.enumerator(atPath: folder.path))
      for case let name as String in enumerator where name.hasSuffix(".swift") {
        let text = try String(contentsOf: folder.appending(path: name), encoding: .utf8)
        checked += 1
        #expect(
          !text.contains("WhyMedia"), "\(folder.lastPathComponent)/\(name) references why media")
      }
    }
    #expect(checked > 0)
  }
}
