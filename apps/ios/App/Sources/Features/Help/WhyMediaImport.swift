import Foundation
import Observation
import Synchronization
import UngoonCore

// SO-3 / PR-2 (Round 1 Step 6, slice C): the import pipeline for why photos and videos, Foundation only so the Linux
// typecheck covers every decision (limits, error mapping, temporary files, adding the reference). The Apple-only
// parts (PhotosPicker, ImageIO, AVFoundation) sit behind `WhyMediaSource` and `MediaTranscoder` in
// `WhyMediaImporter.swift` (Mac only).
//
// Nothing here is logged or sent: not the bytes, not the ids, not a count or size (PR-2, D7).

/// Why one picked item was not added (X4-ImportFailed). Nothing of a failed item is left on the phone.
nonisolated enum WhyMediaImportError: Error, Sendable, Hashable {
  /// The original is only in iCloud and could not be downloaded (no network). `isVideo` picks "photo" or "video".
  case notDownloaded(isVideo: Bool)
  /// Not a photo or video the app can read.
  case unsupported
  /// A video over 60 seconds (no trimming screen).
  case tooLong
  /// The why already holds `limit` items (6 general, 3 per module).
  case limitReached(limit: Int)
  /// The prepared item could not be saved (disk full, protection error), or its preparation was interrupted (the
  /// app was suspended mid-export).
  case writeFailed

  init(_ rejection: WhyMediaRejection, scope: WhyMediaScope) {
    switch rejection {
    case .tooLong: self = .tooLong
    case .unsupported: self = .unsupported
    case .limitReached: self = .limitReached(limit: WhyMediaRules.limit(for: scope))
    }
  }

  /// The one X4-ImportFailed message for this reason (wireframes X4-ImportFailed).
  var message: String {
    switch self {
    case .notDownloaded(let isVideo):
      isVideo
        ? String(localized: "This video is still in iCloud. Try again with internet.")
        : String(localized: "This photo is still in iCloud. Try again with internet.")
    case .unsupported: String(localized: "This file type can't be used.")
    case .tooLong: String(localized: "Videos can be up to 60 seconds.")
    case .limitReached(let limit): String(localized: "You can add \(limit) here. Remove one first.")
    case .writeFailed: String(localized: "Couldn't save it. Try again.")
    }
  }
}

/// A picked item after loading, before it is prepared.
nonisolated enum PickedWhyMedia: Sendable {
  /// The still's encoded bytes (HEIC, JPEG, PNG …) as the picker delivered them.
  case still(Data)
  /// A movie already copied into the import scratch folder. The importer deletes it on every path.
  case video(URL)
}

/// One item picked in Apple's photo picker (a `PhotosPickerItem` on the phone, a fake in tests).
nonisolated protocol WhyMediaSource: Sendable {
  /// True when the picker says it is a movie (only used for the "Preparing video" label).
  var isVideo: Bool { get }
  /// Loads the item. A thrown `WhyMediaImportError` is shown as it is (a movie refused or not copied inside the
  /// picker's importing closure); any **other** thrown error means it could not be loaded (an iCloud-only original
  /// without network: `.notDownloaded(isVideo:)`); **nil** means it is not a photo or video the app can use (`.unsupported`). A movie is copied
  /// into `scratch` before this returns (the picker's own file is only guaranteed inside its importing closure).
  func load(into scratch: WhyMediaScratch) async throws -> PickedWhyMedia?
}

/// A still, prepared: at most `WhyMediaRules.maxStillPixels` on the long side, JPEG without EXIF / GPS, plus its
/// thumbnail (JPEG).
nonisolated struct PreparedStill: Sendable, Equatable {
  var jpeg: Data
  var thumbnail: Data
}

/// Downscaling, re-encoding and thumbnails (ImageIO / AVFoundation on the phone, `FakeMediaTranscoder` elsewhere).
/// Any thrown error that is not a `WhyMediaImportError` is shown as `.unsupported`, except a `CancellationError`
/// (`.writeFailed`). An interrupted export (the app suspended) throws `.writeFailed` itself.
nonisolated protocol MediaTranscoder: Sendable {
  /// Downscales a still to `WhyMediaRules.maxStillPixels`, re-encodes it as JPEG with no metadata (no EXIF, no GPS)
  /// and makes its thumbnail.
  func prepareStill(_ data: Data) async throws -> PreparedStill
  /// The clip's length in seconds (`.nan` or 0 when it cannot be read).
  func videoDuration(of url: URL) async throws -> Double
  /// Exports the clip to `output` as a `.mov` at most `WhyMediaRules.maxVideoPixels` on the long side, reporting
  /// progress from 0 to 1.
  func exportVideo(
    from input: URL, to output: URL, progress: @escaping @Sendable (Double) -> Void
  ) async throws
  /// A JPEG thumbnail of the clip's first frame.
  func videoThumbnail(of url: URL) async throws -> Data
}

/// The import's temporary folder (`tmp/WhyMediaImport/`). Everything in it is deleted after each item and again at
/// the start and end of every import, so a crash leaves nothing behind for long. That is safe only because there is
/// **one** importer for the whole app (`AppModel.whyMediaImporter`) and it runs one import at a time: the picker's
/// importing closure (`WhyMediaMovie`) always copies into this default folder. No dates or sizes are read (no
/// required-reason APIs, PF-34).
nonisolated struct WhyMediaScratch: Sendable {
  static let folderName = "WhyMediaImport"

  let folder: URL

  init(
    folder: URL = FileManager.default.temporaryDirectory.appending(
      path: WhyMediaScratch.folderName, directoryHint: .isDirectory)
  ) {
    self.folder = folder
  }

  /// A fresh, unused file URL in the folder (the folder is created if needed).
  func makeFileURL(extension fileExtension: String) throws -> URL {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder.appending(path: "\(UUID().uuidString).\(fileExtension)")
  }

  func remove(_ url: URL) {
    if FileManager.default.fileExists(atPath: url.path) {
      try? FileManager.default.removeItem(at: url)
    }
  }

  func removeAll() {
    if FileManager.default.fileExists(atPath: folder.path) {
      try? FileManager.default.removeItem(at: folder)
    }
  }

  /// The names still in the folder (tests: must be empty after every import).
  var leftovers: [String] {
    (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
  }
}

/// Asks the system for a little extra time when the app leaves the screen mid-import (a 60-s clip takes seconds to
/// export), so switching apps does not cut the export off. `UIApplication.beginBackgroundTask` on the phone
/// (`SystemBackgroundTimeClient`, Mac only); `FakeBackgroundTimeClient` elsewhere. Main actor, like UIKit.
protocol BackgroundTimeClient {
  /// Starts a request and returns the closure that ends it (safe to call more than once; the system's expiry ends
  /// it too).
  func begin(name: String) -> () -> Void
}

/// Tests and previews: counts the requests and how many are still open.
final class FakeBackgroundTimeClient: BackgroundTimeClient {
  private(set) var begun = 0
  private(set) var open = 0

  func begin(name: String) -> () -> Void {
    begun += 1
    open += 1
    var ended = false
    return { [weak self] in
      guard !ended else { return }
      ended = true
      self?.open -= 1
    }
  }
}

/// Drives one import from the photo picker into a why: `X4-Importing` while it runs, `X4-ImportFailed` when an item
/// could not be added. One import at a time **for the whole app**: `AppModel.whyMediaImporter` is the one instance
/// every X4 uses (Home, Settings, Get help), so a newly opened X4 shows the running import, and two imports can never
/// share the scratch folder. An erase of the private journal while an item is being prepared wins: the item is
/// thrown away (`AppModel.privateJournalGeneration`).
@Observable
final class WhyMediaImportStore {
  struct Progress: Equatable {
    var scope: WhyMediaScope
    /// Items in this import (after the limit cut).
    var total: Int
    /// Items already finished (added or failed).
    var finished: Int
    /// The current item's own progress, 0 … 1 (videos only; stills jump).
    var current: Double
    var currentIsVideo: Bool

    /// The whole import, 0 … 1.
    var fraction: Double {
      guard total > 0 else { return 0 }
      return min(1, (Double(finished) + min(1, max(0, current))) / Double(total))
    }
  }

  enum Phase: Equatable {
    case idle
    case importing(Progress)
    case failed(WhyMediaImportError, scope: WhyMediaScope)
  }

  /// Strong on purpose: the app's importer is owned by the `AppModel` it points to, and both live as long as the
  /// process.
  let app: AppModel
  private let transcoder: any MediaTranscoder
  private let scratch: WhyMediaScratch
  private let backgroundTime: any BackgroundTimeClient
  private(set) var phase: Phase = .idle

  init(
    app: AppModel, transcoder: (any MediaTranscoder)? = nil,
    scratch: WhyMediaScratch = WhyMediaScratch(),
    backgroundTime: (any BackgroundTimeClient)? = nil
  ) {
    self.app = app
    self.transcoder = transcoder ?? app.env.transcoder
    self.scratch = scratch
    self.backgroundTime = backgroundTime ?? app.env.backgroundTime
  }

  var isImporting: Bool {
    if case .importing = phase { return true }
    return false
  }

  var progress: Progress? {
    if case .importing(let progress) = phase { return progress }
    return nil
  }

  var failure: WhyMediaImportError? {
    if case .failed(let error, _) = phase { return error }
    return nil
  }

  var failureMessage: String? { failure?.message }

  /// How many more items `scope` takes (the picker's `maxSelectionCount`).
  func remaining(for scope: WhyMediaScope) -> Int {
    WhyMediaRules.remaining(scope: scope, existing: app.whyMedia)
  }

  /// X4-ImportFailed "OK".
  func dismissFailure() {
    if case .failed = phase { phase = .idle }
  }

  /// Imports the picked items into `scope`, in picker order. The limit is checked **before** any work: a full why
  /// loads nothing; items over the remaining room are not loaded and show "You can add N here". Every item is
  /// prepared, stored in `env.media` and only then referenced (`AppModel.addWhyMedia`). Returns the added
  /// references. The first failure is shown (`X4-ImportFailed`); the other items are still imported. The import
  /// holds a background-time request while it runs. An erase of the private journal meanwhile (T7, Delete account)
  /// stops it: nothing prepared after the erase is kept, and no failure is shown.
  @discardableResult
  func importItems(_ items: [any WhyMediaSource], into scope: WhyMediaScope) async -> [WhyMediaRef] {
    guard !isImporting, !items.isEmpty else { return [] }
    let room = remaining(for: scope)
    guard room > 0 else {
      phase = .failed(.limitReached(limit: WhyMediaRules.limit(for: scope)), scope: scope)
      return []
    }
    let batch = Array(items.prefix(room))
    let generation = app.privateJournalGeneration
    let endBackgroundTime = backgroundTime.begin(name: "WhyMediaImport")
    // Only this importer uses the folder and it runs one import at a time, so clearing it here only removes a crash's
    // leftovers.
    scratch.removeAll()
    defer {
      scratch.removeAll()
      endBackgroundTime()
    }
    var added: [WhyMediaRef] = []
    var firstError: WhyMediaImportError?
    for (index, item) in batch.enumerated() {
      guard app.privateJournalGeneration == generation else { break }
      phase = .importing(
        Progress(
          scope: scope, total: batch.count, finished: index, current: 0,
          currentIsVideo: item.isVideo))
      do {
        if let ref = try await importOne(item, into: scope, index: index, generation: generation) {
          added.append(ref)
        }
      } catch {
        if firstError == nil { firstError = error }
      }
    }
    guard app.privateJournalGeneration == generation else {
      // Erased meanwhile: whatever was added before the erase went with it.
      phase = .idle
      return []
    }
    if firstError == nil, items.count > batch.count {
      firstError = .limitReached(limit: WhyMediaRules.limit(for: scope))
    }
    phase = firstError.map { .failed($0, scope: scope) } ?? .idle
    return added
  }

  // MARK: One item

  /// nil = nothing to add any more (the module was deleted, or the private journal erased, while its item was
  /// prepared).
  private func importOne(
    _ item: any WhyMediaSource, into scope: WhyMediaScope, index: Int, generation: Int
  ) async throws(WhyMediaImportError) -> WhyMediaRef? {
    var temporaryFiles: [URL] = []
    defer { temporaryFiles.forEach(scratch.remove) }

    let picked: PickedWhyMedia?
    do {
      picked = try await item.load(into: scratch)
    } catch {
      throw Self.mapped(error, otherwise: .notDownloaded(isVideo: item.isVideo))
    }
    guard let picked else { throw .unsupported }

    let id = UUID()
    let ref: WhyMediaRef
    switch picked {
    case .still(let data):
      let still: PreparedStill
      do {
        still = try await transcoder.prepareStill(data)
      } catch {
        throw Self.mapped(error, otherwise: .unsupported)
      }
      try await Self.store(
        app.env.media, id: id, kind: .photo, original: .data(still.jpeg), thumbnail: still.thumbnail)
      ref = WhyMediaRef(id: id, kind: .photo, scope: scope, createdAt: app.now)

    case .video(let input):
      temporaryFiles.append(input)
      let duration = (try? await transcoder.videoDuration(of: input)) ?? .nan
      if let rejection = WhyMediaRules.validateVideo(duration: duration) {
        throw WhyMediaImportError(rejection, scope: scope)
      }
      let output: URL
      do {
        output = try scratch.makeFileURL(extension: "mov")
      } catch {
        throw .writeFailed
      }
      temporaryFiles.append(output)
      let thumbnail: Data
      do {
        try await transcoder.exportVideo(from: input, to: output, progress: progressHandler(index))
        thumbnail = try await transcoder.videoThumbnail(of: output)
      } catch {
        throw Self.mapped(error, otherwise: .unsupported)
      }
      try await Self.store(
        app.env.media, id: id, kind: .video, original: .file(output), thumbnail: thumbnail)
      ref = WhyMediaRef(
        id: id, kind: .video, scope: scope, createdAt: app.now, durationSeconds: duration)
    }

    // An erase of the private journal while the item was prepared (PR-4: "Your why is empty now.") and a module
    // deleted meanwhile (MO-5) both take the item with them: nothing is left behind.
    if app.privateJournalGeneration != generation {
      try? app.env.media.remove(id: id)
      return nil
    }
    if case .module(let slot) = scope, app.modules[slot] == nil {
      try? app.env.media.remove(id: id)
      return nil
    }
    do {
      // Refused only when the scope filled up meanwhile; addWhyMedia then removes the stored files itself.
      try app.addWhyMedia(ref: ref)
    } catch {
      throw WhyMediaImportError(error, scope: scope)
    }
    return ref
  }

  /// Video export progress for item `index`, applied on the main actor (stale reports are ignored).
  private func progressHandler(_ index: Int) -> @Sendable (Double) -> Void {
    { [weak self] value in
      Task { @MainActor in self?.setCurrentProgress(value, index: index) }
    }
  }

  private func setCurrentProgress(_ value: Double, index: Int) {
    guard case .importing(var progress) = phase, progress.finished == index else { return }
    progress.current = value
    phase = .importing(progress)
  }

  /// Writes off the main actor (a still is a few MB; a video is moved).
  @concurrent
  nonisolated private static func store(
    _ media: any WhyMediaStore, id: UUID, kind: WhyMediaKind, original: WhyMediaOriginal,
    thumbnail: Data
  ) async throws(WhyMediaImportError) {
    do {
      try media.write(id: id, kind: kind, original: original, thumbnail: thumbnail)
    } catch {
      throw .writeFailed
    }
  }

  /// A `WhyMediaImportError` as it is; a cancellation (the app suspended, the task cancelled) is "Couldn't save it.
  /// Try again." (the item itself is fine); anything else is `fallback`.
  nonisolated static func mapped(
    _ error: any Error, otherwise fallback: WhyMediaImportError
  ) -> WhyMediaImportError {
    if let error = error as? WhyMediaImportError { return error }
    if error is CancellationError { return .writeFailed }
    return fallback
  }

  #if DEBUG
    /// Previews only: shows X4-Importing / X4-ImportFailed without a picker.
    func debugSetPhase(_ phase: Phase) { self.phase = phase }
  #endif
}

/// Previews, tests and the Simulator build without a picker: "prepares" by copying bytes, records its calls.
nonisolated final class FakeMediaTranscoder: MediaTranscoder {
  struct Calls: Sendable, Equatable {
    var prepareStill = 0
    var videoDuration = 0
    var exportVideo = 0
    var videoThumbnail = 0

    var total: Int { prepareStill + videoDuration + exportVideo + videoThumbnail }
  }

  private struct State {
    var duration: Double = 24
    var failStill = false
    var failExport = false
    var interruptExport = false
    var duringExport: (@Sendable () async -> Void)?
    var calls = Calls()
  }

  private let state = Mutex(State())

  init(duration: Double = 24) { state.withLock { $0.duration = duration } }

  /// The length `videoDuration(of:)` reports.
  var duration: Double {
    get { state.withLock { $0.duration } }
    set { state.withLock { $0.duration = newValue } }
  }

  /// The still cannot be decoded.
  var failStill: Bool {
    get { state.withLock { $0.failStill } }
    set { state.withLock { $0.failStill = newValue } }
  }

  /// The video export fails.
  var failExport: Bool {
    get { state.withLock { $0.failExport } }
    set { state.withLock { $0.failExport = newValue } }
  }

  /// The video export is interrupted (throws `CancellationError`, like a suspended app's export).
  var interruptExport: Bool {
    get { state.withLock { $0.interruptExport } }
    set { state.withLock { $0.interruptExport = newValue } }
  }

  var calls: Calls { state.withLock { $0.calls } }

  /// Tests: runs inside `exportVideo` before it copies (e.g. to erase the journal mid-import).
  var duringExport: (@Sendable () async -> Void)? {
    get { state.withLock { $0.duringExport } }
    set { state.withLock { $0.duringExport = newValue } }
  }

  struct Failure: Error {}

  static let stillThumbnail = Data("fake-still-thumb".utf8)
  static let videoThumbnailData = Data("fake-video-thumb".utf8)

  func prepareStill(_ data: Data) async throws -> PreparedStill {
    let fail = state.withLock { state in
      state.calls.prepareStill += 1
      return state.failStill
    }
    if fail { throw Failure() }
    return PreparedStill(jpeg: data, thumbnail: Self.stillThumbnail)
  }

  func videoDuration(of url: URL) async throws -> Double {
    state.withLock { state in
      state.calls.videoDuration += 1
      return state.duration
    }
  }

  func exportVideo(
    from input: URL, to output: URL, progress: @escaping @Sendable (Double) -> Void
  ) async throws {
    let (fail, interrupt) = state.withLock { state in
      state.calls.exportVideo += 1
      return (state.failExport, state.interruptExport)
    }
    if fail { throw Failure() }
    if interrupt { throw CancellationError() }
    progress(0.5)
    if let hook = duringExport { await hook() }
    try FileManager.default.copyItem(at: input, to: output)
    progress(1)
  }

  func videoThumbnail(of url: URL) async throws -> Data {
    state.withLock { $0.calls.videoThumbnail += 1 }
    return Self.videoThumbnailData
  }
}
