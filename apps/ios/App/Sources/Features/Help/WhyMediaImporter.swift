import AVFoundation
import CoreTransferable
import ImageIO
import PhotosUI
import SwiftUI
import UIKit
import UngoonCore
import UniformTypeIdentifiers

// SO-3 / PF-34 (Round 1 Step 6, slice C): the Apple-only half of the why-media import. Mac / iPhone only (PhotosUI,
// ImageIO, AVFoundation): the Linux typecheck skips this file; every decision (limits, error mapping, temporary files,
// adding the reference) is in `WhyMediaImport.swift`.
//
// Rules (PF-34, verified 2026-12-05):
// - `PhotosPicker` **without** a `photoLibrary:` argument: the picker runs out of process, no "Allow access to Photos"
//   prompt, no `NSPhotoLibrary*` key. No camera, no microphone, no new Info.plist key or entitlement.
// - A movie's temporary file is only guaranteed **inside** the importing closure: it is copied there, after the
//   60-second check (a longer clip is never copied).
// - Stills are downscaled to 2048 px and re-encoded as JPEG with **no** metadata (no EXIF, no GPS).
// - Videos: ≤ 60 s, exported at 1280×720 as `.mov` with location / user metadata removed.
// - No required-reason APIs: no file dates, no free-space queries (a full disk is a write error).

// MARK: Picker

/// X4 "Add photo or video": Apple's photo picker, photos and videos, as many as still fit.
struct WhyMediaAddTile<Label: View>: View {
  let maxSelection: Int
  let onPick: ([any WhyMediaSource]) -> Void
  @ViewBuilder let label: Label
  @State private var selection: [PhotosPickerItem] = []
  @State private var isPickerPresented = false

  var body: some View {
    // A Button + the .photosPicker modifier instead of PhotosPicker's label closure: that closure is @Sendable in the
    // iOS 27 SDK and cannot capture the MainActor-isolated generic label without a Swift 6 warning.
    Button {
      isPickerPresented = true
    } label: {
      label
    }
    .photosPicker(
      isPresented: $isPickerPresented,
      selection: $selection,
      maxSelectionCount: maxSelection,
      matching: .any(of: [.images, .videos]),
      preferredItemEncoding: .current
    )
    .holdsPartnerConsent(while: isPickerPresented)
    .onChange(of: selection) { _, items in
      guard !items.isEmpty else { return }
      selection = []
      onPick(items.map { PhotosPickerWhyMediaSource(item: $0) })
    }
  }
}

/// One `PhotosPickerItem` as a `WhyMediaSource`. A load error (iCloud original without network) becomes
/// `.notDownloaded(isVideo:)`, nil becomes `.unsupported` (mapped in `WhyMediaImportStore`). A movie that is too long
/// or could not be copied throws `.tooLong` / `.writeFailed` itself (`WhyMediaImportStore.mapped` keeps them).
///
/// TODO(Mac, PF-34, **UNVERIFIED**): check on the device which errors `loadTransferable` really throws for an
/// iCloud-only original without network; if it can also throw for an item that is already on the phone, map only the
/// iCloud ones to `.notDownloaded` here and throw `.unsupported` / `.writeFailed` for the rest.
nonisolated struct PhotosPickerWhyMediaSource: WhyMediaSource {
  let item: PhotosPickerItem

  var isVideo: Bool { item.supportedContentTypes.contains { $0.conforms(to: .movie) } }

  func load(into scratch: WhyMediaScratch) async throws -> PickedWhyMedia? {
    if isVideo {
      // The movie lands in `WhyMediaScratch()` (the default folder, the same one the import store clears).
      // Only an error thrown by `loadTransferable` itself (the iCloud download) becomes `.notDownloaded`; what the
      // importing closure decided (too long, copy failed) comes back as an outcome and is thrown as it is.
      guard let movie = try await item.loadTransferable(type: WhyMediaMovie.self) else {
        return nil
      }
      switch movie.outcome {
      case .copied(let url): return .video(url)
      case .tooLong: throw WhyMediaImportError.tooLong
      case .writeFailed: throw WhyMediaImportError.writeFailed
      }
    }
    guard item.supportedContentTypes.contains(where: { $0.conforms(to: .image) }) else {
      return nil
    }
    guard let data = try await item.loadTransferable(type: Data.self) else { return nil }
    return .still(data)
  }
}

/// A picked movie, copied into the import scratch folder **inside** the importing closure (Apple engineer, forum
/// 708061: `received.file` is only guaranteed there; an async copy later silently loses the video).
///
/// The 60-second limit is decided there too, **before** the copy: a 10-minute 4K clip (several GB) is refused at once
/// instead of being copied first. A failed copy (disk full, the app suspended mid-copy) is `.writeFailed`, never thrown
/// out of `loadTransferable` (where it would read as "still in iCloud").
nonisolated struct WhyMediaMovie: Transferable {
  enum Outcome: Sendable, Equatable {
    /// The movie's copy in the scratch folder.
    case copied(URL)
    case tooLong
    case writeFailed
  }

  let outcome: Outcome

  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(importedContentType: .movie) { received in
      await imported(from: received.file)
    }
  }

  /// The importing closure's work, callable with any file (Mac tests). `scratch` defaults to the folder the import
  /// store clears. An unreadable duration is not refused here: the copy goes ahead and `WhyMediaImportStore` checks
  /// the length again (`.unsupported`).
  static func imported(from source: URL, scratch: WhyMediaScratch = WhyMediaScratch()) async
    -> WhyMediaMovie
  {
    let seconds = (try? await AVURLAsset(url: source).load(.duration).seconds) ?? .nan
    if WhyMediaRules.validateVideo(duration: seconds) == .tooLong {
      return WhyMediaMovie(outcome: .tooLong)
    }
    let fileExtension = source.pathExtension.isEmpty ? "mov" : source.pathExtension
    var copy: URL?
    do {
      let target = try scratch.makeFileURL(extension: fileExtension)
      copy = target
      try FileManager.default.copyItem(at: source, to: target)
      return WhyMediaMovie(outcome: .copied(target))
    } catch {
      // A half-written copy is not left behind.
      if let copy { scratch.remove(copy) }
      return WhyMediaMovie(outcome: .writeFailed)
    }
  }
}

// MARK: Background time

/// `UIApplication.beginBackgroundTask` for the import (`BackgroundTimeClient`): switching apps or locking the phone
/// mid-export gives the export the system's extra time instead of cutting it off at once.
struct SystemBackgroundTimeClient: BackgroundTimeClient {
  func begin(name: String) -> () -> Void {
    let task = BackgroundTaskHandle()
    // The expiry handler runs on the main thread (UIKit); `assumeIsolated` holds whichever way the SDK annotates it.
    task.id = UIApplication.shared.beginBackgroundTask(withName: name) {
      MainActor.assumeIsolated { task.end() }
    }
    return { task.end() }
  }
}

/// One background task; ended once, by the import or by the system's expiry, whichever comes first.
@MainActor
private final class BackgroundTaskHandle {
  var id = UIBackgroundTaskIdentifier.invalid

  func end() {
    guard id != .invalid else { return }
    UIApplication.shared.endBackgroundTask(id)
    id = .invalid
  }
}

// MARK: Transcoder

/// ImageIO + AVFoundation. The heavy work runs off the main actor (`@concurrent` helpers).
nonisolated struct SystemMediaTranscoder: MediaTranscoder {
  /// Long side of a thumbnail, in pixels (square tiles of about 80 pt at 3x, plus room).
  static let thumbnailPixels = 360
  static let stillQuality = 0.85
  static let thumbnailQuality = 0.8

  func prepareStill(_ data: Data) async throws -> PreparedStill {
    try await Self.prepare(still: data)
  }

  func videoDuration(of url: URL) async throws -> Double {
    try await Self.duration(of: url)
  }

  func exportVideo(
    from input: URL, to output: URL, progress: @escaping @Sendable (Double) -> Void
  ) async throws {
    try await Self.export(from: input, to: output, progress: progress)
  }

  func videoThumbnail(of url: URL) async throws -> Data {
    try await Self.thumbnail(ofVideo: url)
  }

  // MARK: Stills

  @concurrent
  private static func prepare(still data: Data) async throws -> PreparedStill {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      CGImageSourceGetCount(source) > 0,
      let large = Self.downscaled(source, maxPixels: WhyMediaRules.maxStillPixels),
      let small = Self.downscaled(source, maxPixels: thumbnailPixels),
      // Bound under other names: a local `jpeg` would shadow `Self.jpeg` for the next line ("cannot call value of
      // non-function type").
      let stillJPEG = Self.jpeg(large, quality: stillQuality),
      let thumbJPEG = Self.jpeg(small, quality: thumbnailQuality)
    else { throw WhyMediaImportError.unsupported }
    return PreparedStill(jpeg: stillJPEG, thumbnail: thumbJPEG)
  }

  /// Decodes at most `maxPixels` on the long side (never upscales), with the EXIF orientation applied. The result is
  /// a bare bitmap: none of the source's metadata comes along.
  static func downscaled(_ source: CGImageSource, maxPixels: Int) -> CGImage? {
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: maxPixels,
      kCGImageSourceShouldCacheImmediately: true,
    ]
    return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
  }

  /// JPEG with only the compression quality set: no EXIF, no GPS, no TIFF dictionary (nothing is copied from the
  /// source; `WhyMediaTranscoderMacTests` checks it).
  static func jpeg(_ image: CGImage, quality: Double) -> Data? {
    let output = NSMutableData()
    guard
      let destination = CGImageDestinationCreateWithData(
        output as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil)
    else { return nil }
    let properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
    CGImageDestinationAddImage(destination, image, properties as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { return nil }
    return output as Data
  }

  // MARK: Videos

  @concurrent
  private static func duration(of url: URL) async throws -> Double {
    let asset = AVURLAsset(url: url)
    return try await asset.load(.duration).seconds
  }

  /// 1280×720 (fit, portrait stays portrait) `.mov`; location and user metadata removed.
  ///
  /// TODO(Mac, PF-34, sizes **UNVERIFIED**): if a 60-s clip comes out above about 25 MB on the device checks, switch
  /// to `AVAssetWriter` with an explicit video bitrate (e.g. 2.5 Mbit/s H.264 + 128 kbit/s AAC).
  @concurrent
  private static func export(
    from input: URL, to output: URL, progress: @escaping @Sendable (Double) -> Void
  ) async throws {
    let asset = AVURLAsset(url: input)
    guard
      let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPreset1280x720)
    else { throw WhyMediaImportError.unsupported }
    session.shouldOptimizeForNetworkUse = false
    session.metadata = []
    session.metadataItemFilter = .forSharing()
    // AVAssetExportSession is not Sendable; the watcher only reads its state stream.
    nonisolated(unsafe) let watched = session
    let watcher = Task {
      for await state in watched.states(updateInterval: 0.2) {
        if case .exporting(let exportProgress) = state {
          progress(exportProgress.fractionCompleted)
        }
      }
    }
    defer { watcher.cancel() }
    do {
      try await session.export(to: output, as: .mov)
    } catch is CancellationError {
      throw WhyMediaImportError.writeFailed
    } catch let error as AVError where error.code == .operationInterrupted {
      // The app was suspended mid-export (left or locked past its background time): the clip itself is fine, so
      // "Couldn't save it. Try again.", not "This file type can't be used.".
      throw WhyMediaImportError.writeFailed
    }
    progress(1)
  }

  @concurrent
  private static func thumbnail(ofVideo url: URL) async throws -> Data {
    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = CGSize(width: thumbnailPixels, height: thumbnailPixels)
    let (image, _) = try await generator.image(at: .zero)
    guard let data = Self.jpeg(image, quality: thumbnailQuality) else {
      throw WhyMediaImportError.unsupported
    }
    return data
  }
}
