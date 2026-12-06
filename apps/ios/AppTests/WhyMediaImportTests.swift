import Foundation
import Synchronization
import Testing
import UngoonCore

@testable import Ungoon

/// A picked item for tests: a still, a movie (written into the scratch folder like the real Transferable does), a
/// load failure (iCloud original without network) or nil (not a usable type). Counts its loads.
nonisolated struct FakeWhyMediaSource: WhyMediaSource {
  enum Behavior: Sendable {
    case still(Data)
    case video(Data)
    case failLoad
    case failLoadVideo
    /// A movie the picker's importing closure refused or could not copy (`PhotosPickerWhyMediaSource` throws it).
    case refusedVideo(WhyMediaImportError)
    case unsupported
  }

  final class LoadLog: Sendable {
    private let count = Mutex(0)
    var loads: Int { count.withLock { $0 } }
    func record() { count.withLock { $0 += 1 } }
  }

  let behavior: Behavior
  var log = LoadLog()

  var isVideo: Bool {
    switch behavior {
    case .video, .failLoadVideo, .refusedVideo: true
    default: false
    }
  }

  func load(into scratch: WhyMediaScratch) async throws -> PickedWhyMedia? {
    log.record()
    switch behavior {
    case .still(let data):
      return .still(data)
    case .video(let data):
      let url = try scratch.makeFileURL(extension: "mov")
      try data.write(to: url)
      return .video(url)
    case .failLoad, .failLoadVideo:
      throw URLError(.notConnectedToInternet)
    case .refusedVideo(let error):
      throw error
    case .unsupported:
      return nil
    }
  }
}

/// Round 1 Step 6 slice C: the import pipeline (`WhyMediaImportStore`) on the fake transcoder and the in-memory
/// media store: limits before any work, the five X4-ImportFailed reasons and their messages, temporary files removed
/// on every path, and a successful import adding the reference and its files.
@MainActor
@Suite("Why media import (SO-3, X4-Importing, X4-ImportFailed)")
struct WhyMediaImportTests {
  static let stillBytes = Data("PRIVATE-STILL-BYTES".utf8)
  static let videoBytes = Data("PRIVATE-VIDEO-BYTES".utf8)

  struct Fixture {
    let harness: Harness
    let transcoder: FakeMediaTranscoder
    let scratch: WhyMediaScratch
    let backgroundTime: FakeBackgroundTimeClient
    let store: WhyMediaImportStore

    var model: AppModel { harness.model }
    var media: InMemoryWhyMediaStore { harness.media }
  }

  static func fixture(duration: Double = 24) async -> Fixture {
    let harness = await Harness.protected()
    let transcoder = FakeMediaTranscoder(duration: duration)
    let scratch = WhyMediaScratch(
      folder: FileManager.default.temporaryDirectory.appending(
        path: "WhyMediaImportTests-\(UUID().uuidString)", directoryHint: .isDirectory))
    let backgroundTime = FakeBackgroundTimeClient()
    let store = WhyMediaImportStore(
      app: harness.model, transcoder: transcoder, scratch: scratch, backgroundTime: backgroundTime)
    return Fixture(
      harness: harness, transcoder: transcoder, scratch: scratch, backgroundTime: backgroundTime,
      store: store)
  }

  /// Fills `scope` to `count` items (files stored, references added).
  static func fill(_ fixture: Fixture, scope: WhyMediaScope, count: Int) throws {
    for _ in 0..<count {
      let ref = WhyMediaRef(kind: .photo, scope: scope, createdAt: fixture.harness.clock.now)
      try fixture.media.write(
        id: ref.id, kind: .photo, original: .data(Data([1])), thumbnail: Data([2]))
      try fixture.model.addWhyMedia(ref: ref)
    }
  }

  // MARK: Limits

  @Test("A full general why refuses before any work: nothing loaded, prepared or stored")
  func limitReachedBeforeWork() async throws {
    let fixture = await Self.fixture()
    try Self.fill(fixture, scope: .general, count: WhyMediaRules.generalLimit)
    let source = FakeWhyMediaSource(behavior: .still(Self.stillBytes))
    let added = await fixture.store.importItems([source], into: .general)
    #expect(added.isEmpty)
    #expect(source.log.loads == 0)
    #expect(fixture.transcoder.calls.total == 0)
    #expect(fixture.store.failure == .limitReached(limit: 6))
    #expect(fixture.store.failureMessage == "You can add 6 here. Remove one first.")
    #expect(fixture.model.media(for: .general).count == 6)
    #expect(fixture.media.items.count == 6)
    #expect(fixture.scratch.leftovers.isEmpty)
  }

  @Test("A full module why says 3")
  func moduleLimitMessage() async throws {
    let fixture = await Self.fixture()
    try Self.fill(fixture, scope: .module(.gambling), count: WhyMediaRules.moduleLimit)
    await fixture.store.importItems(
      [FakeWhyMediaSource(behavior: .still(Self.stillBytes))], into: .module(.gambling))
    #expect(fixture.store.failureMessage == "You can add 3 here. Remove one first.")
    #expect(fixture.transcoder.calls.total == 0)
  }

  @Test("More picked than fit: only the room is imported, the rest is never loaded and the limit is shown")
  func overflowCut() async throws {
    let fixture = await Self.fixture()
    try Self.fill(fixture, scope: .general, count: 4)
    let sources = (0..<3).map { _ in FakeWhyMediaSource(behavior: .still(Self.stillBytes)) }
    let added = await fixture.store.importItems(sources, into: .general)
    #expect(added.count == 2)
    #expect(sources.map(\.log.loads) == [1, 1, 0])
    #expect(fixture.model.media(for: .general).count == 6)
    #expect(fixture.store.failure == .limitReached(limit: 6))
  }

  // MARK: Failures

  @Test("A video over 60 s is refused with \"Videos can be up to 60 seconds.\" and never exported")
  func tooLong() async {
    let fixture = await Self.fixture(duration: 61)
    let added = await fixture.store.importItems(
      [FakeWhyMediaSource(behavior: .video(Self.videoBytes))], into: .general)
    #expect(added.isEmpty)
    #expect(fixture.store.failure == .tooLong)
    #expect(fixture.store.failureMessage == "Videos can be up to 60 seconds.")
    #expect(fixture.transcoder.calls.exportVideo == 0)
    #expect(fixture.model.whyMedia.isEmpty)
    #expect(fixture.media.items.isEmpty)
    #expect(fixture.scratch.leftovers.isEmpty)
  }

  @Test("A clip measured at 60.04 s still counts as one minute")
  func oneMinuteClip() async {
    let fixture = await Self.fixture(duration: 60.04)
    let added = await fixture.store.importItems(
      [FakeWhyMediaSource(behavior: .video(Self.videoBytes))], into: .general)
    #expect(added.count == 1)
    #expect(fixture.store.phase == .idle)
  }

  @Test("Nothing usable (nil), an undecodable still or an unreadable length → \"This file type can't be used.\"")
  func unsupported() async {
    let message = "This file type can't be used."
    let nilLoad = await Self.fixture()
    await nilLoad.store.importItems([FakeWhyMediaSource(behavior: .unsupported)], into: .general)
    #expect(nilLoad.store.failure == .unsupported)
    #expect(nilLoad.store.failureMessage == message)

    let badStill = await Self.fixture()
    badStill.transcoder.failStill = true
    await badStill.store.importItems(
      [FakeWhyMediaSource(behavior: .still(Self.stillBytes))], into: .general)
    #expect(badStill.store.failure == .unsupported)
    #expect(badStill.media.items.isEmpty)

    let noLength = await Self.fixture(duration: .nan)
    await noLength.store.importItems(
      [FakeWhyMediaSource(behavior: .video(Self.videoBytes))], into: .general)
    #expect(noLength.store.failure == .unsupported)
    #expect(noLength.scratch.leftovers.isEmpty)

    let badExport = await Self.fixture()
    badExport.transcoder.failExport = true
    await badExport.store.importItems(
      [FakeWhyMediaSource(behavior: .video(Self.videoBytes))], into: .general)
    #expect(badExport.store.failure == .unsupported)
    #expect(badExport.scratch.leftovers.isEmpty)
    #expect(badExport.model.whyMedia.isEmpty)
  }

  @Test("A load failure (iCloud original, no network) → \"This photo/video is still in iCloud. Try again with internet.\"")
  func notDownloaded() async {
    let fixture = await Self.fixture()
    await fixture.store.importItems([FakeWhyMediaSource(behavior: .failLoad)], into: .general)
    #expect(fixture.store.failure == .notDownloaded(isVideo: false))
    #expect(
      fixture.store.failureMessage == "This photo is still in iCloud. Try again with internet.")
    #expect(fixture.transcoder.calls.total == 0)
    #expect(fixture.model.whyMedia.isEmpty)

    let video = await Self.fixture()
    await video.store.importItems([FakeWhyMediaSource(behavior: .failLoadVideo)], into: .general)
    #expect(video.store.failure == .notDownloaded(isVideo: true))
    #expect(
      video.store.failureMessage == "This video is still in iCloud. Try again with internet.")
    #expect(video.scratch.leftovers.isEmpty)
  }

  @Test("A movie refused or not copied in the importing closure keeps its reason (never \"still in iCloud\")")
  func refusedInImportingClosure() async {
    for (reason, message) in [
      (WhyMediaImportError.tooLong, "Videos can be up to 60 seconds."),
      (.writeFailed, "Couldn't save it. Try again."),
    ] {
      let fixture = await Self.fixture()
      await fixture.store.importItems(
        [FakeWhyMediaSource(behavior: .refusedVideo(reason))], into: .general)
      #expect(fixture.store.failure == reason)
      #expect(fixture.store.failureMessage == message)
      #expect(fixture.transcoder.calls.total == 0)
      #expect(fixture.model.whyMedia.isEmpty)
      #expect(fixture.scratch.leftovers.isEmpty)
    }
  }

  @Test("An interrupted export (app suspended) → \"Couldn't save it. Try again.\", not \"can't be used\"")
  func interruptedExport() async {
    let fixture = await Self.fixture()
    fixture.transcoder.interruptExport = true
    await fixture.store.importItems(
      [FakeWhyMediaSource(behavior: .video(Self.videoBytes))], into: .general)
    #expect(fixture.store.failure == .writeFailed)
    #expect(fixture.store.failureMessage == "Couldn't save it. Try again.")
    #expect(fixture.model.whyMedia.isEmpty)
    #expect(fixture.media.items.isEmpty)
    #expect(fixture.scratch.leftovers.isEmpty)
    #expect(WhyMediaImportStore.mapped(CancellationError(), otherwise: .unsupported) == .writeFailed)
  }

  @Test("The import holds one background-time request and always ends it")
  func backgroundTime() async {
    let fixture = await Self.fixture()
    await fixture.store.importItems(
      [FakeWhyMediaSource(behavior: .video(Self.videoBytes))], into: .general)
    #expect(fixture.backgroundTime.begun == 1)
    #expect(fixture.backgroundTime.open == 0)
    fixture.transcoder.failExport = true
    await fixture.store.importItems(
      [FakeWhyMediaSource(behavior: .video(Self.videoBytes))], into: .general)
    #expect(fixture.backgroundTime.begun == 2)
    #expect(fixture.backgroundTime.open == 0)
  }

  @Test("A write failure → \"Couldn't save it. Try again.\", nothing referenced, temporary files gone")
  func writeFailed() async {
    let fixture = await Self.fixture()
    fixture.media.failWrites = true
    await fixture.store.importItems(
      [
        FakeWhyMediaSource(behavior: .video(Self.videoBytes)),
        FakeWhyMediaSource(behavior: .still(Self.stillBytes)),
      ], into: .general)
    #expect(fixture.store.failure == .writeFailed)
    #expect(fixture.store.failureMessage == "Couldn't save it. Try again.")
    #expect(fixture.model.whyMedia.isEmpty)
    #expect(fixture.media.items.isEmpty)
    #expect(fixture.scratch.leftovers.isEmpty)
  }

  @Test("The first failure is shown, the other items are still added; OK clears it")
  func firstFailureShown() async {
    let fixture = await Self.fixture()
    let added = await fixture.store.importItems(
      [
        FakeWhyMediaSource(behavior: .failLoad),
        FakeWhyMediaSource(behavior: .still(Self.stillBytes)),
        FakeWhyMediaSource(behavior: .unsupported),
      ], into: .general)
    #expect(added.count == 1)
    #expect(fixture.store.failure == .notDownloaded(isVideo: false))
    fixture.store.dismissFailure()
    #expect(fixture.store.phase == .idle)
  }

  // MARK: Success

  @Test("A still is prepared, stored and referenced; nothing left in the scratch folder")
  func stillSuccess() async throws {
    let fixture = await Self.fixture()
    let added = await fixture.store.importItems(
      [FakeWhyMediaSource(behavior: .still(Self.stillBytes))], into: .module(.gambling))
    let ref = try #require(added.first)
    #expect(ref.kind == .photo)
    #expect(ref.scope == .module(.gambling))
    #expect(ref.durationSeconds == nil)
    #expect(ref.createdAt == fixture.harness.clock.now)
    #expect(fixture.model.media(for: .module(.gambling)) == [ref])
    let item = try #require(fixture.media.items[ref.id])
    #expect(item.kind == .photo)
    #expect(item.original == Self.stillBytes)
    #expect(item.thumbnail == FakeMediaTranscoder.stillThumbnail)
    #expect(fixture.model.snapshot.whyMedia == [ref])
    #expect(fixture.store.phase == .idle)
    #expect(fixture.scratch.leftovers.isEmpty)
  }

  @Test("A video is exported, stored with its thumbnail and length; the picked copy and the export are removed")
  func videoSuccess() async throws {
    let fixture = await Self.fixture(duration: 24.2)
    let added = await fixture.store.importItems(
      [FakeWhyMediaSource(behavior: .video(Self.videoBytes))], into: .general)
    let ref = try #require(added.first)
    #expect(ref.kind == .video)
    #expect(ref.durationSeconds == 24.2)
    let item = try #require(fixture.media.items[ref.id])
    #expect(item.kind == .video)
    #expect(item.original == Self.videoBytes)
    #expect(item.thumbnail == FakeMediaTranscoder.videoThumbnailData)
    #expect(fixture.transcoder.calls.exportVideo == 1)
    #expect(fixture.scratch.leftovers.isEmpty)
  }

  @Test("Leftovers from an earlier crash are cleared when the next import starts")
  func crashLeftoversCleared() async throws {
    let fixture = await Self.fixture()
    let stale = try fixture.scratch.makeFileURL(extension: "mov")
    try Self.videoBytes.write(to: stale)
    #expect(!fixture.scratch.leftovers.isEmpty)
    await fixture.store.importItems(
      [FakeWhyMediaSource(behavior: .still(Self.stillBytes))], into: .general)
    #expect(fixture.scratch.leftovers.isEmpty)
  }

  // MARK: One importer, erase while importing

  /// Holds the fake export until `release()`; `started` turns true when the export is reached.
  final class ExportGate: Sendable {
    private let state = Mutex((started: false, released: false))
    var started: Bool { state.withLock { $0.started } }
    func release() { state.withLock { $0.released = true } }
    func wait() async {
      state.withLock { $0.started = true }
      while !state.withLock({ $0.released }) { await Task.yield() }
    }
  }

  static func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<10_000 where !condition() { await Task.yield() }
  }

  @Test("Every X4 uses the app's one importer")
  func oneImporterPerApp() {
    let model = PreviewData.model(.whyMedia)
    let home = WhyStore(app: model)
    let settings = WhyStore(app: model)
    let help = GetHelpStore(app: model, context: HelpContext(origin: .home))
    #expect(home.importer === model.whyMediaImporter)
    #expect(settings.importer === model.whyMediaImporter)
    #expect(help.why.importer === model.whyMediaImporter)
    #expect(help.makePushedWhyStore().importer === model.whyMediaImporter)
  }

  @Test("A second X4 during an import sees it running and cannot start another; the first finishes intact")
  func twoStoresOneImport() async throws {
    let fixture = await Self.fixture()
    let gate = ExportGate()
    fixture.transcoder.duringExport = { await gate.wait() }
    let first = WhyStore(app: fixture.model, importer: fixture.store)
    let second = WhyStore(app: fixture.model, importer: fixture.store)
    let running = Task {
      await first.importer.importItems(
        [FakeWhyMediaSource(behavior: .video(Self.videoBytes))], into: .general)
    }
    await Self.waitUntil { gate.started }
    #expect(gate.started)
    // The second X4 (e.g. opened from Settings after leaving Home's) shows the running import, no add tile.
    #expect(second.isImporting(into: .general))
    #expect(!second.canAddMedia(to: .general))
    let refused = await second.importer.importItems(
      [FakeWhyMediaSource(behavior: .still(Self.stillBytes))], into: .general)
    #expect(refused.isEmpty)
    #expect(!fixture.scratch.leftovers.isEmpty)  // the first import's picked movie is still there
    gate.release()
    let added = await running.value
    #expect(added.count == 1)
    #expect(fixture.store.phase == .idle)
    #expect(fixture.model.media(for: .general).count == 1)
    #expect(fixture.scratch.leftovers.isEmpty)
  }

  @Test("Erasing the journal while a video is prepared: nothing is added afterwards, no files, no failure")
  func eraseDuringImport() async {
    let fixture = await Self.fixture()
    let gate = ExportGate()
    fixture.transcoder.duringExport = { await gate.wait() }
    let running = Task {
      await fixture.store.importItems(
        [
          FakeWhyMediaSource(behavior: .video(Self.videoBytes)),
          FakeWhyMediaSource(behavior: .still(Self.stillBytes)),
        ], into: .general)
    }
    await Self.waitUntil { gate.started }
    #expect(gate.started)
    fixture.model.erasePrivateJournal()
    gate.release()
    let added = await running.value
    #expect(added.isEmpty)
    #expect(fixture.model.whyMedia.isEmpty)
    #expect(fixture.model.snapshot.whyMedia == nil)
    #expect(fixture.media.items.isEmpty)
    #expect(fixture.transcoder.calls.prepareStill == 0)
    #expect(fixture.store.phase == .idle)
    #expect(fixture.scratch.leftovers.isEmpty)
    #expect(fixture.backgroundTime.open == 0)
  }

  @Test("Progress: the fraction covers finished items plus the current one")
  func progressFraction() {
    let progress = WhyMediaImportStore.Progress(
      scope: .general, total: 4, finished: 1, current: 0.5, currentIsVideo: true)
    #expect(progress.fraction == 0.375)
    let done = WhyMediaImportStore.Progress(
      scope: .general, total: 2, finished: 2, current: 3, currentIsVideo: false)
    #expect(done.fraction == 1)
  }

  // MARK: Static guards (PF-34)

  /// The importer's folder, read from the checkout.
  static func helpFolder() -> URL {
    var ios = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
    for _ in 0..<2 { ios.deleteLastPathComponent() }
    return ios.appending(path: "App/Sources/Features/Help")
  }

  /// Code lines only (comments dropped), so the rules can be quoted in comments.
  static func code(_ url: URL) throws -> String {
    try String(contentsOf: url, encoding: .utf8)
      .split(separator: "\n", omittingEmptySubsequences: false)
      .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
      .joined(separator: "\n")
  }

  @Test("PhotosPicker has no photoLibrary: argument; no camera, microphone or library key in either spec")
  func noLibraryAccess() throws {
    let help = Self.helpFolder()
    let importer = try Self.code(help.appending(path: "WhyMediaImporter.swift"))
    #expect(importer.contains(".photosPicker("))
    #expect(!importer.contains("photoLibrary:"))
    #expect(!importer.contains("PHPhotoLibrary"))
    #expect(!importer.contains("AVCaptureDevice"))
    let ios = help.deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    for spec in ["project.yml", "project.screentime.yml"] {
      let text = try String(contentsOf: ios.appending(path: spec), encoding: .utf8)
      for key in ["NSPhotoLibrary", "NSCamera", "NSMicrophone"] {
        #expect(!text.contains(key), "\(spec) has \(key)")
      }
    }
  }

  @Test("No required-reason API (file dates, free space) in the why-media import code")
  func noRequiredReasonAPIs() throws {
    let help = Self.helpFolder()
    let names = try FileManager.default.contentsOfDirectory(atPath: help.path)
      .filter { $0.hasPrefix("WhyMedia") && $0.hasSuffix(".swift") }
    #expect(names.count >= 4)
    for name in names {
      let code = try Self.code(help.appending(path: name))
      for symbol in [
        "creationDate", "modificationDate", "contentModificationDate", "attributesOfItem",
        "volumeAvailableCapacity", "systemFreeSize", "attributesOfFileSystem", "statfs",
        "fileSize", "UserDefaults", "systemUptime",
      ] {
        #expect(!code.contains(symbol), "\(name) uses \(symbol)")
      }
    }
  }
}

/// X4's store with media: variants (`X4-Empty` only without text **and** media), the strip, captions, the viewer and
/// the VoiceOver labels.
@MainActor
@Suite("X4 Your why with media (variants, strip, viewer)")
struct WhyStoreMediaTests {
  static func photo(_ scope: WhyMediaScope = .general, caption: String? = nil) -> WhyMediaRef {
    WhyMediaRef(kind: .photo, scope: scope, createdAt: FixedClock.reference, caption: caption)
  }

  static func add(_ ref: WhyMediaRef, to model: AppModel) throws {
    try model.env.media.write(
      id: ref.id, kind: ref.kind, original: .data(Data([1])), thumbnail: Data([2]))
    try model.addWhyMedia(ref: ref)
  }

  @Test("X4-Empty needs no text and no media; media only is X4-Media; text only is X4-View")
  func variants() throws {
    let model = PreviewData.model(.protected)
    let store = WhyStore(app: model)
    #expect(store.variant == .empty)
    try Self.add(Self.photo(), to: model)
    #expect(store.variant == .media)
    model.removeWhyMedia(model.whyMedia[0].id)
    #expect(store.variant == .empty)
    model.setWhy("For the flat.")
    #expect(store.variant == .view)
    try Self.add(Self.photo(.module(.gambling)), to: model)
    #expect(store.variant == .media)
    #expect(store.variant.rawValue == "X4-Media")
  }

  @Test("Importing, failed and viewer variants")
  func transientVariants() {
    let importing = PreviewData.whyStore(.importing)
    #expect(importing.variant == .importing)
    #expect(importing.isImporting(into: .general))
    #expect(!importing.canAddMedia(to: .general))
    #expect(importing.importingTitle == "Preparing video")
    #expect(importing.importingFraction == 0.6)
    let failed = PreviewData.whyStore(.importFailed)
    #expect(failed.variant == .importFailed)
    #expect(
      failed.failureMessage(for: .general)
        == "This photo is still in iCloud. Try again with internet.")
    #expect(failed.failureMessage(for: .module(.gambling)) == nil)
    let viewer = PreviewData.whyStore(.viewerVideo)
    #expect(viewer.variant == .viewer)
    #expect(viewer.viewerPositionText == "3 of 3")
    #expect(PreviewData.whyStore(.media).variant == .media)
  }

  @Test("The preview seed has decodable picture bytes for every item")
  func previewSeed() {
    let model = PreviewData.model(.whyMedia)
    #expect(model.whyMedia.count == 4)
    for ref in model.whyMedia {
      let data = model.env.media.thumbnailData(for: ref.id)
      #expect(data.map { $0.starts(with: [0x89, 0x50, 0x4E, 0x47]) } == true)
    }
  }

  @Test("Strip: count \"3 of 6\", the add tile hides at the limit and for a deleted module")
  func strip() throws {
    let store = PreviewData.whyStore(.media)
    #expect(store.mediaCountText(for: .general) == "3 of 6")
    #expect(store.mediaCountText(for: .module(.gambling)) == "1 of 3")
    #expect(store.mediaCountText(for: .module(.porn)) == nil)
    #expect(store.canAddMedia(to: .general))
    #expect(store.pickerLimit(for: .general) == 3)
    for _ in 0..<3 { try Self.add(Self.photo(), to: store.app) }
    #expect(!store.canAddMedia(to: .general))
    #expect(!store.canAddMedia(to: .module(.custom1)))
  }

  @Test("Module sections: a module with media but no note still gets its section")
  func moduleSections() throws {
    let model = PreviewData.model(.protected)
    let store = WhyStore(app: model)
    try Self.add(Self.photo(.module(.gaming)), to: model)
    model.setModuleWhy("Rent.", for: .gambling)
    #expect(store.moduleSections.map(\.slot) == [.gaming, .gambling].sorted())
    #expect(store.moduleSections.first { $0.slot == .gaming }?.text == nil)
    #expect(!store.modulesWithoutNote.contains { $0.id == .gaming || $0.id == .gambling })
    #expect(store.moduleNotes.map(\.slot) == [.gambling])
  }

  @Test("VoiceOver: \"Photo 2 of 4, {caption}\" / \"Video 3 of 4, 24 seconds, {caption}\"")
  func labels() {
    let photo = Self.photo(caption: "Our first flat")
    #expect(
      WhyStore.accessibilityLabel(for: photo, position: 2, total: 4)
        == "Photo 2 of 4, Our first flat")
    #expect(
      WhyStore.accessibilityLabel(for: Self.photo(), position: 1, total: 1) == "Photo 1 of 1")
    let video = WhyMediaRef(
      kind: .video, scope: .general, createdAt: FixedClock.reference, durationSeconds: 23.6,
      caption: "Beach")
    #expect(
      WhyStore.accessibilityLabel(for: video, position: 3, total: 4)
        == "Video 3 of 4, 24 seconds, Beach")
    #expect(WhyStore.durationText(24) == "0:24")
    #expect(WhyStore.durationText(60) == "1:00")
    #expect(WhyStore.durationText(nil) == "0:00")
    let store = PreviewData.whyStore(.media)
    let items = store.media(for: .general)
    #expect(store.accessibilityLabel(for: items[0], in: items) == "Photo 1 of 3, Our first flat, March")
    #expect(store.accessibilityLabel(for: items[2], in: items) == "Video 3 of 3, 24 seconds")
    // No length known (or under half a second): the length is left out, never "0 seconds".
    let unknown = WhyMediaRef(kind: .video, scope: .general, createdAt: FixedClock.reference)
    #expect(WhyStore.accessibilityLabel(for: unknown, position: 1, total: 2) == "Video 1 of 2")
    let tiny = WhyMediaRef(
      kind: .video, scope: .general, createdAt: FixedClock.reference, durationSeconds: 0.3)
    #expect(WhyStore.accessibilityLabel(for: tiny, position: 2, total: 2) == "Video 2 of 2")
    // The visible "…" menu.
    #expect(store.moreLabel(for: items[1], in: items) == "More for photo 2 of 3")
    #expect(store.moreLabel(for: items[2], in: items) == "More for video 3 of 3")
  }

  @Test("Caption: clamped to 120, over 120 cannot be saved, empty removes it")
  func caption() throws {
    let store = PreviewData.whyStore(.caption)
    let id = try #require(store.captionItem?.id)
    #expect(store.captionDraft == "Our first flat, March")
    store.captionDraft = String(repeating: "a", count: 121)
    #expect(store.isCaptionTooLong)
    store.saveCaption()
    #expect(store.app.whyMedia.first { $0.id == id }?.caption == "Our first flat, March")
    store.captionDraft = "  Sunset  "
    store.saveCaption()
    #expect(store.captionItem == nil)
    #expect(store.app.whyMedia.first { $0.id == id }?.caption == "Sunset")
    store.beginCaption(try #require(store.app.whyMedia.first { $0.id == id }))
    store.captionDraft = "   "
    store.saveCaption()
    #expect(store.app.whyMedia.first { $0.id == id }?.caption == nil)
  }

  @Test("Viewer: muted at start and on every page; deleting pages back or closes")
  func viewer() throws {
    let store = PreviewData.whyStore(.viewerPhoto)
    #expect(store.viewer?.index == 0)
    #expect(!store.isSoundOn)
    #expect(store.soundToggleLabel == "Sound")
    #expect(store.soundToggleValue == "Off")
    let audio = try #require(store.audio as? FakeWhyMediaAudioSession)
    #expect(audio.events == [.muted])
    store.showPage(2)
    store.toggleSound()
    #expect(store.isSoundOn)
    #expect(store.soundToggleLabel == "Sound")
    #expect(store.soundToggleValue == "On")
    #expect(audio.events == [.muted, .sound])
    // The player's own mute control writes back; an unchanged value does nothing.
    store.setSound(on: false)
    #expect(!store.isSoundOn)
    store.setSound(on: false)
    #expect(audio.events == [.muted, .sound, .muted])
    store.toggleSound()
    store.showPage(1)
    #expect(!store.isSoundOn)
    #expect(audio.events == [.muted, .sound, .muted, .sound, .muted])
    store.showPage(7)
    #expect(store.viewer?.index == 1)
    let items = try #require(store.viewer?.items)
    store.delete(items[2])
    #expect(store.viewer?.items.count == 2)
    #expect(store.viewer?.index == 1)
    #expect(store.app.media(for: .general).count == 2)
    store.delete(items[1])
    store.delete(items[0])
    #expect(store.viewer == nil)
    #expect(store.app.media(for: .general).isEmpty)
    #expect(audio.events.last == .end)
  }
}
