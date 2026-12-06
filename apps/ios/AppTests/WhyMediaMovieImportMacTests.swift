// Mac / iOS Simulator only (CoreTransferable, AVFoundation): the Linux typecheck compiles this file to nothing.
// PENDING MAC (Round 1 Step 6 review): not yet run, the Mac was offline when it was written.
#if canImport(CoreTransferable) && canImport(AVFoundation) && canImport(PhotosUI)
  import Foundation
  import Testing
  import UniformTypeIdentifiers
  import UngoonCore

  @testable import Ungoon

  /// Finds the fixtures copied into the test bundle (`AppTests/Fixtures/*.mov`, Copy Bundle Resources via
  /// `project.yml` `sources: [AppTests]`).
  private final class MovieFixtureToken {}

  /// PF-34: a picked movie is copied **inside** the importing closure (the picker's temporary file is only
  /// guaranteed there), and the 60-second limit is decided there before anything is copied.
  @Suite("Why-media movie import (CoreTransferable, Mac only)")
  struct WhyMediaMovieImportMacTests {
    static func fixture(_ name: String) throws -> URL {
      try #require(
        Bundle(for: MovieFixtureToken.self).url(forResource: name, withExtension: "mov"),
        "\(name).mov is missing from the test bundle")
    }

    /// The source file goes through `NSItemProvider` like a picked item: the provider hands the importing closure a
    /// temporary copy of its own and removes it once the closure has returned.
    static func loadThroughProvider(_ source: URL) async throws -> WhyMediaMovie {
      let provider = try #require(NSItemProvider(contentsOf: source))
      return try await withCheckedThrowingContinuation { continuation in
        _ = provider.loadTransferable(type: WhyMediaMovie.self) { result in
          continuation.resume(with: result)
        }
      }
    }

    @Test(
      "The movie is copied into the import scratch folder inside the importing closure, bytes intact"
    )
    func copiedInsideTheClosure() async throws {
      let source = try Self.fixture("why-movie-1s")
      let movie = try await Self.loadThroughProvider(source)
      guard case .copied(let copy) = movie.outcome else {
        Issue.record("expected .copied, got \(movie.outcome)")
        return
      }
      defer { WhyMediaScratch().remove(copy) }
      let folder = WhyMediaScratch().folder.standardizedFileURL.resolvingSymlinksInPath().path
      let copied = copy.standardizedFileURL.resolvingSymlinksInPath().path
      #expect(copied.hasPrefix(folder + "/"), "the copy is in WhyMediaScratch().folder")
      // By now the provider's own temporary file is gone; the copy must still be there, with the source's bytes.
      #expect(FileManager.default.fileExists(atPath: copy.path))
      #expect(try Data(contentsOf: copy) == Data(contentsOf: source))
    }

    @Test("A movie over 60 s is refused in the closure and never copied")
    func tooLongIsNotCopied() async throws {
      let source = try Self.fixture("why-movie-61s")
      let scratch = WhyMediaScratch(
        folder: FileManager.default.temporaryDirectory.appending(
          path: "WhyMediaMovieImportMacTests-\(UUID().uuidString)", directoryHint: .isDirectory))
      defer { scratch.removeAll() }
      let movie = await WhyMediaMovie.imported(from: source, scratch: scratch)
      #expect(movie.outcome == .tooLong)
      #expect(scratch.leftovers.isEmpty)
    }

    @Test(
      "A copy that cannot be written is .writeFailed (not thrown, so never \"still in iCloud\")")
    func copyFailureIsWriteFailed() async throws {
      let source = try Self.fixture("why-movie-1s")
      // A scratch "folder" that is a file: creating the directory fails.
      let blocker = FileManager.default.temporaryDirectory.appending(
        path: "WhyMediaMovieImportMacTests-file-\(UUID().uuidString)")
      try Data([0]).write(to: blocker)
      defer { try? FileManager.default.removeItem(at: blocker) }
      let movie = await WhyMediaMovie.imported(
        from: source, scratch: WhyMediaScratch(folder: blocker))
      #expect(movie.outcome == .writeFailed)
    }
  }
#endif
