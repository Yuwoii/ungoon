import Foundation
import Testing

@testable import UngoonCore

/// SO-3 / PR-2 (Round 1 Step 6): why-media references and limits.
@Suite("SO-3 why media")
struct WhyMediaTests {
  static func ref(
    _ scope: WhyMediaScope, kind: WhyMediaKind = .photo, id: UUID = UUID(),
    duration: Double? = nil, caption: String? = nil
  ) -> WhyMediaRef {
    WhyMediaRef(
      id: id, kind: kind, scope: scope, createdAt: TS.now, durationSeconds: duration,
      caption: caption)
  }

  static func refs(_ count: Int, _ scope: WhyMediaScope) -> [WhyMediaRef] {
    (0..<count).map { _ in ref(scope) }
  }

  @Test func limitsAreSixGeneralAndThreePerModule() {
    #expect(WhyMediaRules.limit(for: .general) == 6)
    for slot in ModuleSlot.allCases { #expect(WhyMediaRules.limit(for: .module(slot)) == 3) }

    #expect(WhyMediaRules.canAdd(scope: .general, existing: Self.refs(5, .general)))
    #expect(!WhyMediaRules.canAdd(scope: .general, existing: Self.refs(6, .general)))
    #expect(WhyMediaRules.canAdd(scope: .module(.porn), existing: Self.refs(2, .module(.porn))))
    #expect(!WhyMediaRules.canAdd(scope: .module(.porn), existing: Self.refs(3, .module(.porn))))
  }

  @Test func limitsAreCountedPerScope() {
    let existing =
      Self.refs(6, .general) + Self.refs(3, .module(.social)) + Self.refs(1, .module(.gaming))
    #expect(!WhyMediaRules.canAdd(scope: .general, existing: existing))
    #expect(!WhyMediaRules.canAdd(scope: .module(.social), existing: existing))
    #expect(WhyMediaRules.remaining(scope: .module(.gaming), existing: existing) == 2)
    #expect(WhyMediaRules.remaining(scope: .module(.custom1), existing: existing) == 3)
    // Over the limit (written by another build): never negative.
    #expect(WhyMediaRules.remaining(scope: .general, existing: Self.refs(9, .general)) == 0)
  }

  @Test(arguments: [1.0, 30.0, 59.99, 60.0, 60.04, 60.49])
  func videosUpToSixtySecondsAreAccepted(duration: Double) {
    #expect(WhyMediaRules.validateVideo(duration: duration) == nil)
  }

  @Test(arguments: [60.5, 61.0, 90.0, 3600.0])
  func longerVideosAreRejected(duration: Double) {
    #expect(WhyMediaRules.validateVideo(duration: duration) == .tooLong)
  }

  @Test(arguments: [0.0, -1.0, Double.nan, Double.infinity])
  func unreadableDurationsAreUnsupported(duration: Double) {
    #expect(WhyMediaRules.validateVideo(duration: duration) == .unsupported)
  }

  @Test func otherLimits() {
    #expect(WhyMediaRules.maxVideoSeconds == 60)
    #expect(WhyMediaRules.captionLimit == 120)
    #expect(WhyMediaRules.maxStillPixels == 2048)
    #expect(WhyMediaRules.maxVideoPixels == 1280)
  }

  @Test func captionIsClampedToOneHundredTwentyCharacters() throws {
    let long = String(repeating: "ä", count: 200)
    #expect(WhyMediaRules.clampCaption(long)?.count == 120)
    // Grapheme clusters, not bytes or UTF-16 units: an emoji family counts as one character.
    let family = String(repeating: "👨‍👩‍👧", count: 130)
    #expect(WhyMediaRules.clampCaption(family) == String(repeating: "👨‍👩‍👧", count: 120))
    #expect(WhyMediaRules.clampCaption("  Mila am See \n") == "Mila am See")
    #expect(WhyMediaRules.clampCaption("   \n ") == nil)
    #expect(WhyMediaRules.clampCaption(nil) == nil)
    #expect(WhyMediaRules.clampCaption(String(repeating: "a", count: 120))?.count == 120)

    var ref = Self.ref(.general, caption: long)
    #expect(ref.caption?.count == 120)
    ref.caption = String(repeating: "b", count: 121)
    #expect(ref.caption == String(repeating: "b", count: 120))
    ref.caption = "  "
    #expect(ref.caption == nil)

    // A too-long caption in stored JSON is clamped on read, not a decoding failure.
    let json = try JSONEncoder().encode(Self.ref(.general))
    var object = try #require(try JSONSerialization.jsonObject(with: json) as? [String: Any])
    object["caption"] = long
    let decoded = try JSONDecoder().decode(
      WhyMediaRef.self, from: try JSONSerialization.data(withJSONObject: object))
    #expect(decoded.caption?.count == 120)
  }

  @Test func durationIsKeptForVideosOnly() {
    #expect(Self.ref(.general, kind: .video, duration: 12).durationSeconds == 12)
    #expect(Self.ref(.general, kind: .photo, duration: 12).durationSeconds == nil)
  }

  @Test func sweepDropsRefsWithoutFilesAndReportsOrphanFiles() {
    let a = Self.ref(.general)
    let b = Self.ref(.module(.gambling), kind: .video, duration: 20)
    let c = Self.ref(.module(.social))
    let orphan = UUID()
    let result = WhyMediaRules.sweep(refs: [a, b, c], fileIDs: [a.id, c.id, orphan])
    #expect(result.kept == [a, c])
    #expect(result.dropped == [b])
    #expect(result.orphanFileIDs == [orphan])
    #expect(result.changedReferences)

    let clean = WhyMediaRules.sweep(refs: [a, c], fileIDs: [a.id, c.id])
    #expect(clean.kept == [a, c] && clean.orphanFileIDs.isEmpty && !clean.changedReferences)
  }

  @Test func sweepDropsDuplicateIDs() {
    let a = Self.ref(.general)
    var copy = a
    copy.scope = .module(.porn)
    let result = WhyMediaRules.sweep(refs: [a, copy], fileIDs: [a.id])
    #expect(result.kept == [a])
    #expect(result.dropped == [copy])
    #expect(result.orphanFileIDs.isEmpty)
  }

  @Test func sweepWithNoRefsMarksEveryFileAnOrphan() {
    // Why the caller runs it only after a successful `.loaded` (Tech Architecture §6.1).
    let files: Set<UUID> = [UUID(), UUID()]
    #expect(WhyMediaRules.sweep(refs: [], fileIDs: files).orphanFileIDs == files)
  }

  /// PR-2: a reference carries no bytes, URL, path or photo-library identifier.
  @Test func refCarriesNoBytesOrLocation() throws {
    let ref = Self.ref(.module(.custom2), kind: .video, duration: 42, caption: "Lea")
    for child in Mirror(reflecting: ref).children {
      let type = String(describing: Swift.type(of: child.value))
      #expect(!type.contains("Data") && !type.contains("URL"), "\(child.label ?? "?"): \(type)")
      let label = (child.label ?? "").lowercased()
      for word in ["url", "path", "asset", "identifier", "local", "data", "bytes", "file"] {
        #expect(!label.contains(word), "\(label)")
      }
    }
    let data = try JSONEncoder().encode(ref)
    let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(
      Set(object.keys) == ["id", "kind", "scope", "createdAt", "durationSeconds", "caption"])
    #expect(object["scope"] as? String == "custom_2")
    #expect(try JSONDecoder().decode(WhyMediaRef.self, from: data) == ref)
  }

  @Test func scopeRoundTripsAsPlainString() throws {
    let scopes: [WhyMediaScope] = [.general] + ModuleSlot.allCases.map(WhyMediaScope.module)
    let data = try JSONEncoder().encode(scopes)
    #expect(try JSONDecoder().decode([WhyMediaScope].self, from: data) == scopes)
    #expect(
      String(decoding: try JSONEncoder().encode(WhyMediaScope.general), as: UTF8.self)
        == #""general""#)
    #expect(throws: (any Error).self) {
      try JSONDecoder().decode(WhyMediaScope.self, from: Data(#""custom_9""#.utf8))
    }
  }
}
