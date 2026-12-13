import Foundation
import Testing

@testable import UngoonCore

/// Plan 09 §5.1 step 7 / §5.2: the bundled list files (`porn.txt`, `gambling.txt`, `manifest.json`).
@Suite("Safari blocker lists (plan 09 §5.1, §5.2)")
struct SafariBlockerListsTests {
  static func data(_ text: String) -> Data { Data(text.utf8) }

  static func manifestJSON(
    version: Int = 4, date: String = "2026-12-09", gambling: String, porn: String
  ) -> Data {
    let gamblingData = data(gambling)
    let pornData = data(porn)
    let text = """
      {"version": \(version), "date": "\(date)", "lists": {
        "gambling": {"file": "gambling.txt", "count": \(gambling.split(separator: "\n").count),
          "sha256": "\(SafariBlockerDigest.sha256Hex(gamblingData))"},
        "porn": {"file": "porn.txt", "count": \(porn.split(separator: "\n").count),
          "sha256": "\(SafariBlockerDigest.sha256Hex(pornData))"}},
        "sources": ["https://example.org/list"]}
      """
    return data(text)
  }

  // MARK: Line parser

  @Test func parse_canonicalFile_keepsEveryLine() {
    let parsed = SafariBlockerLists.parse(
      Self.data("a.example\nb.example\nxn--bcher-kva.example\n"))
    #expect(parsed.domains == ["a.example", "b.example", "xn--bcher-kva.example"])
    #expect(parsed.skipped == 0)
  }

  @Test func parse_isTolerant_blankLinesCommentsCRLFCaseAndOrder() {
    let text = "# header\r\n\r\nB.Example\r\n  a.example  \nb.example\n\nc.example."
    let parsed = SafariBlockerLists.parse(Self.data(text))
    #expect(parsed.domains == ["a.example", "b.example", "c.example"])
    #expect(parsed.skipped == 0)
  }

  @Test func parse_dropsWhatWebKitWouldReject_andCountsIt() {
    let text = "ok.example\nbücher.example\nhas space.example\nnodot\n-bad.example\n1.2.3.4\n"
    let parsed = SafariBlockerLists.parse(Self.data(text))
    #expect(parsed.domains == ["ok.example"])
    #expect(parsed.skipped == 5)
  }

  @Test func parse_emptyAndGarbageInput_givesNoDomains() {
    #expect(SafariBlockerLists.parse(Data()).domains.isEmpty)
    #expect(SafariBlockerLists.parse(Self.data("\n\n\n")).domains.isEmpty)
    let garbage = SafariBlockerLists.parse(Data([0xFF, 0xFE, 0x00, 0x0A, 0x80]))
    #expect(garbage.domains.isEmpty)
    #expect(garbage.skipped == 2)
  }

  /// Valid and invalid spellings around every rule of `DomainValidator.normalise`.
  static let candidates: [String] = {
    var list = ["a.example", "xn--bcher-kva.example", "a-b.c-d.example", "0.example"]
    list += ["a.b.c.d.e.example", "A.example", "a.example.", " a.example", "a.example "]
    list += ["a..example", ".example", "example", "-a.example", "a-.example", "a.1", "1.2.3.4"]
    list += ["a_b.example", "bücher.example", "a.example\r", "", ".", "a.b-", "a.b-c", "a.-b"]
    // Label length 63 / 64 and total length 252 / 257.
    list.append(String(repeating: "a", count: 63) + ".example")
    list.append(String(repeating: "a", count: 64) + ".example")
    for length in [49, 50] {
      let label = String(repeating: "a", count: length)
      list.append(Array(repeating: label, count: 5).joined(separator: ".") + ".ch")
    }
    return list
  }()

  @Test(arguments: candidates)
  func fastCheck_agreesWithDomainValidator(candidate: String) {
    // The parser's byte check is only a fast path for `DomainValidator.normalise`: both must agree.
    let fast = Array(candidate.utf8).withUnsafeBufferPointer { DomainValidator.isNormalised($0) }
    #expect(fast == (DomainValidator.normalise(candidate) == candidate), "\(candidate)")
  }

  // MARK: Lists

  @Test func lists_initNormalisesSortsAndDeduplicates() {
    let lists = SafariBlockerLists(
      version: 2, date: "2026-12-09",
      domains: [.porn: ["b.example", "A.example", "b.example", "bad domain"]])
    #expect(lists.domains(for: .porn) == ["a.example", "b.example"])
    #expect(lists.domains(for: .gambling).isEmpty)
    #expect(lists.count(for: [.porn, .gambling]) == 2)
    #expect(SafariBlockerLists.empty.count(for: [.porn, .gambling]) == 0)
    #expect(SafariBlockerLists.empty.version == 0)
  }

  // MARK: Manifest

  @Test func manifest_decodesTheFixedFormat() throws {
    let manifest = try SafariBlockerManifest.decode(
      Self.manifestJSON(gambling: "bet.example\n", porn: "a.example\nb.example\n"))
    #expect(manifest.version == 4)
    #expect(manifest.date == "2026-12-09")
    #expect(manifest.sources == ["https://example.org/list"])
    #expect(manifest.entry(for: .gambling)?.file == "gambling.txt")
    #expect(manifest.entry(for: .gambling)?.count == 1)
    #expect(manifest.entry(for: .porn)?.file == "porn.txt")
    #expect(manifest.entry(for: .porn)?.count == 2)
    #expect(manifest.entry(for: .porn)?.sha256.count == 64)
    #expect(manifest.fileNames == ["gambling.txt", "porn.txt"])
  }

  @Test func manifest_rejectsABadHeader() {
    #expect(throws: SafariBlockerListError.unreadableManifest) {
      try SafariBlockerManifest.decode(Self.data("not json"))
    }
    #expect(throws: SafariBlockerListError.invalidVersion) {
      try SafariBlockerManifest.decode(
        Self.manifestJSON(version: 0, gambling: "a.example\n", porn: ""))
    }
    #expect(throws: SafariBlockerListError.invalidDate) {
      try SafariBlockerManifest.decode(
        Self.manifestJSON(date: "2026-13-40", gambling: "a.example\n", porn: ""))
    }
    #expect(throws: SafariBlockerListError.missingList) {
      try SafariBlockerManifest.decode(
        Self.data(#"{"version":1,"date":"2026-12-09","lists":{},"sources":[]}"#))
    }
  }

  @Test func load_buildsTheListsFromManifestAndFiles() throws {
    let gambling = "bet.example\ncasino.example\n"
    let porn = "adult.example\n"
    let manifest = try SafariBlockerManifest.decode(
      Self.manifestJSON(gambling: gambling, porn: porn))
    let files = ["gambling.txt": Self.data(gambling), "porn.txt": Self.data(porn)]
    let lists = SafariBlockerLists.load(manifest: manifest, files: files)
    #expect(lists.version == 4)
    #expect(lists.date == "2026-12-09")
    #expect(lists.domains(for: .gambling) == ["bet.example", "casino.example"])
    #expect(lists.domains(for: .porn) == ["adult.example"])
    #expect(SafariBlockerLists.issues(manifest: manifest, files: files).isEmpty)
  }

  @Test func issues_nameMissingFilesCountAndDigestMismatches() throws {
    let gambling = "bet.example\ncasino.example\n"
    let manifest = try SafariBlockerManifest.decode(
      Self.manifestJSON(gambling: gambling, porn: "adult.example\n"))
    // porn.txt is missing; gambling.txt lost a line.
    let files = ["gambling.txt": Self.data("bet.example\n")]
    let issues = SafariBlockerLists.issues(manifest: manifest, files: files)
    #expect(issues.contains(.missingFile(.porn)))
    #expect(issues.contains(.countMismatch(.gambling, expected: 2, found: 1)))
    #expect(issues.contains(.digestMismatch(.gambling)))
    // A missing file is an empty list, never a crash.
    let lists = SafariBlockerLists.load(manifest: manifest, files: files)
    #expect(lists.domains(for: .porn).isEmpty)
    #expect(lists.domains(for: .gambling) == ["bet.example"])
  }

  @Test func issues_flagAFileThatIsNotInTheFixedFormat() throws {
    // Same domains, but unsorted and with a blank line: the bytes are not what the pipeline promises.
    let messy = "casino.example\n\nbet.example\n"
    let manifest = try SafariBlockerManifest.decode(
      Self.manifestJSON(gambling: messy, porn: "adult.example\n"))
    let files = ["gambling.txt": Self.data(messy), "porn.txt": Self.data("adult.example\n")]
    #expect(
      SafariBlockerLists.issues(manifest: manifest, files: files) == [.notCanonical(.gambling)])
  }

  // MARK: Digest

  @Test func sha256_matchesTheStandardVectors() {
    #expect(
      SafariBlockerDigest.sha256Hex(Data())
        == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    #expect(
      SafariBlockerDigest.sha256Hex(Self.data("abc"))
        == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    #expect(
      SafariBlockerDigest.sha256Hex(
        Self.data("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"))
        == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
    // One million "a": many blocks, and the padding of a length that is a multiple of 64.
    #expect(
      SafariBlockerDigest.sha256Hex(Data(repeating: 0x61, count: 1_000_000))
        == "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0")
  }

  @Test func sha256_paddingBoundaries() {
    // 55, 56, 63 and 64 bytes cross the one-block / two-block padding edge.
    #expect(
      SafariBlockerDigest.sha256Hex(Data(repeating: 0x61, count: 55))
        == "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318")
    #expect(
      SafariBlockerDigest.sha256Hex(Data(repeating: 0x61, count: 56))
        == "b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a")
    #expect(
      SafariBlockerDigest.sha256Hex(Data(repeating: 0x61, count: 64))
        == "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb")
  }

  // MARK: Bundled files (written by the list pipeline, plan 09 §5.1)

  static let bundleFolder: URL = {
    let tests = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
    let ios = tests.deletingLastPathComponent()  // UngoonCoreTests
      .deletingLastPathComponent()  // Tests
      .deletingLastPathComponent()  // UngoonCore
      .deletingLastPathComponent()  // Packages
      .deletingLastPathComponent()  // ios
    return ios.appending(path: "App/Resources/blocker")
  }()

  static var hasBundledManifest: Bool {
    FileManager.default.fileExists(atPath: bundleFolder.appending(path: "manifest.json").path)
  }

  /// Skipped until the pipeline has written the lists into the app bundle folder.
  @Test(.enabled(if: hasBundledManifest))
  func bundledLists_matchTheirManifest_andAreInTheFixedFormat() throws {
    let folder = Self.bundleFolder
    let manifest = try SafariBlockerManifest.decode(
      Data(contentsOf: folder.appending(path: SafariBlockerFiles.manifestFile)))
    var files: [String: Data] = [:]
    for name in manifest.fileNames {
      files[name] = try Data(contentsOf: folder.appending(path: name))
    }
    #expect(SafariBlockerLists.issues(manifest: manifest, files: files).isEmpty)
    let lists = SafariBlockerLists.load(manifest: manifest, files: files)
    for category in SafariBlockerCategory.allCases {
      #expect(!lists.domains(for: category).isEmpty, "\(category)")
    }
    let set = SafariBlockerRules.ruleSet(
      categories: Set(SafariBlockerCategory.allCases), ownSites: [], lists: lists)
    #expect(set.ruleCount <= SafariBlockerRules.maxRules)
    // Counts only, never a domain.
    print(
      "SafariBlocker bundled lists v\(lists.version): \(set.domainCount) domains,"
        + " \(set.ruleCount) rules, \(set.data.count) bytes")
    #expect(try JSONSerialization.jsonObject(with: set.data) is [Any])
  }
}
