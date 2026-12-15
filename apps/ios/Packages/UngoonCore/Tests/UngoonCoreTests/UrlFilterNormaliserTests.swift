import Foundation
import Testing

@testable import UngoonCore

/// Lane U2 (plan 08 §5 step 3, §14): Punycode, host canonicalisation, the Public Suffix List, the key rules and the
/// domain walk. The vectors are shared with the Python pipeline (`scripts/url-filter/testdata/`), so both sides
/// make the same keys.
@Suite("URL filter normaliser (plan 08 §5)")
struct UrlFilterNormaliserTests {
  static let testdata: URL = {
    let tests = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
    var root = tests
    for _ in 0..<7 { root = root.deletingLastPathComponent() }  // …/UngoonCoreTests → repo root
    return root.appending(path: "scripts/url-filter")
  }()

  static func text(_ name: String) throws -> String {
    try String(contentsOf: testdata.appending(path: name), encoding: .utf8)
  }

  static func rows(_ name: String) throws -> [[String]] {
    try text(name).split(separator: "\n", omittingEmptySubsequences: false)
      .filter { !$0.isEmpty && !$0.hasPrefix("#") }
      .map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
  }

  static let psl: PublicSuffixList = {
    let text = (try? Self.text("testdata/psl-excerpt.dat")) ?? ""
    return PublicSuffixList(text: text)
  }()

  // MARK: Punycode

  @Test func punycode_sharedVectors() throws {
    let rows = try Self.rows("testdata/punycode-vectors.tsv")
    #expect(rows.count >= 10)
    for row in rows {
      #expect(Punycode.encode(row[0]) == row[1], "\(row[0])")
      #expect(Punycode.decode(row[1]) == row[0], "\(row[1])")
    }
  }

  @Test func punycode_rejectsGarbage() {
    #expect(Punycode.decode("999999999999") == nil)
    #expect(Punycode.decode("zz9zz9zz9zz9") == nil)
    #expect(Punycode.decode("ab!c") == nil)
    #expect(Punycode.decode("bücher") == nil)
  }

  // MARK: Hosts and keys (shared with the pipeline)

  @Test func keys_sharedVectorsAgreeWithThePipeline() throws {
    let rows = try Self.rows("testdata/host-vectors.tsv")
    #expect(rows.count > 40)
    let reasons: [String: UrlFilterHostRejection] = [
      "invalid": .invalid, "idna-ambiguous": .idnaAmbiguous, "unknown-tld": .unknownTld,
      "public-suffix": .publicSuffix,
    ]
    for row in rows {
      let result = UrlFilterKeys.key(forListEntry: row[0], psl: Self.psl)
      if row[1].hasPrefix("!") {
        #expect(result == .failure(reasons[String(row[1].dropFirst())]!), "\(row[0])")
      } else {
        #expect(result == .success(row[1]), "\(row[0])")
      }
    }
  }

  @Test func host_badEncodedLabels_areRefused() {
    #expect(UrlFilterHost.canonical("xn--abc.com") == .failure(.invalid))
    #expect(UrlFilterHost.canonical("xn--999999999999.com") == .failure(.invalid))
    #expect(UrlFilterHost.canonical("xn--se-sha.com") == .failure(.invalid))  // "se×": not a letter
    #expect(UrlFilterHost.canonical("xn--zca.com") == .failure(.idnaAmbiguous))  // ß
    #expect(UrlFilterHost.canonical("xn--bcher-kva.de") == .success("xn--bcher-kva.de"))
  }

  @Test func host_refusesSymbolsEmojiAndLeadingMarks() {
    #expect(UrlFilterHost.canonical("i❤.com") == .failure(.invalid))
    #expect(UrlFilterHost.canonical("\u{0301}abc.com") == .failure(.invalid))
    #expect(UrlFilterHost.canonical("ab\u{200D}c.com") == .failure(.idnaAmbiguous))
    // Lowercasing Σ gives σ or the deviation ς depending on context and platform: refused, never guessed.
    #expect(UrlFilterHost.canonical("ΣΑΣ.gr") == .failure(.idnaAmbiguous))
    #expect(UrlFilterHost.canonical("σας.gr") == .failure(.idnaAmbiguous))
    #expect(UrlFilterHost.canonical("σασ.gr") == .success("xn--mxa9ab.gr"))
    #expect(UrlFilterHost.canonical("ΑΒΓ.gr") == .success("xn--mxacd.gr"))
  }

  @Test func hostPart_stripsSchemePortPathAndUserInfo() {
    #expect(UrlFilterHost.hostPart(of: "https://user:pw@Bücher.de:443/x?y#z") == "Bücher.de")
    #expect(UrlFilterHost.hostPart(of: "//example.com/a") == "example.com")
    #expect(UrlFilterHost.hostPart(of: "example.com") == "example.com")
    #expect(UrlFilterHost.hostPart(of: "http://[::1]:8080/") == nil)
    #expect(UrlFilterHost.hostPart(of: "https:///x") == nil)
  }

  // MARK: Public Suffix List

  @Test func psl_parsesTheExcerpt() {
    let psl = Self.psl
    #expect(psl.skippedRules == 0)
    #expect(psl.rules.contains("co.uk"))
    #expect(psl.rules.contains("xn--p1ai"))
    #expect(psl.rules.contains("xn--55qx5d.cn"))
    #expect(psl.wildcards == ["kawasaki.jp", "ck"])
    #expect(psl.exceptions == ["city.kawasaki.jp", "www.ck"])
    #expect(psl.icannTLDs.contains("uk"))
    #expect(!psl.icannTLDs.contains("github"))
    #expect(!psl.rules.contains("//"))
  }

  @Test func psl_registrableDomain() {
    let psl = Self.psl
    #expect(psl.registrableDomain(of: "a.b.example.co.uk") == "example.co.uk")
    #expect(psl.registrableDomain(of: "example.com") == "example.com")
    #expect(psl.registrableDomain(of: "co.uk") == nil)
    #expect(psl.registrableDomain(of: "x.y.foo.github.io") == "foo.github.io")
    #expect(psl.registrableDomain(of: "a.b.kawasaki.jp") == "a.b.kawasaki.jp")
    #expect(psl.registrableDomain(of: "b.kawasaki.jp") == nil)
    #expect(psl.registrableDomain(of: "x.city.kawasaki.jp") == "city.kawasaki.jp")
    #expect(psl.registrableDomain(of: "www.ck") == "www.ck")
    #expect(psl.registrableDomain(of: "foo.unknown") == "foo.unknown")  // implicit "*" rule
    #expect(psl.publicSuffix(of: "a.example.co.uk") == "co.uk")
    #expect(psl.publicSuffix(of: "a.foo.ck") == "foo.ck")
  }

  @Test func psl_withoutMarkers_isAllICANN() {
    let psl = PublicSuffixList(text: "com\n*.bd\n!www.bd\n")
    #expect(psl.icannTLDs == ["com", "bd"])
    #expect(psl.isPublicSuffix("anything.bd"))
    #expect(!psl.isPublicSuffix("www.bd"))
  }

  // MARK: Domain walk and matching (device side)

  @Test func lookupCandidates_walkDownToTheRegistrableDomain() {
    let psl = Self.psl
    #expect(
      UrlFilterKeys.lookupCandidates(forLink: "https://m.bet365.co.uk/x", psl: psl)
        == ["m.bet365.co.uk", "bet365.co.uk"])
    #expect(
      UrlFilterKeys.lookupCandidates(forLink: "WWW.Bücher.de", psl: psl)
        == ["www.xn--bcher-kva.de", "xn--bcher-kva.de"])
    #expect(UrlFilterKeys.lookupCandidates(forLink: "https://co.uk/", psl: psl).isEmpty)
    #expect(UrlFilterKeys.lookupCandidates(forLink: "http://10.0.0.1/", psl: psl).isEmpty)
    #expect(UrlFilterKeys.lookupCandidates(forLink: "", psl: psl).isEmpty)
  }

  @Test func matcher_findsTheCoveringList() {
    let matcher = UrlFilterMatcher(
      keys: [.gambling: ["bet365.com", "loro.ch"], .porn: ["example.co.uk"]], psl: Self.psl)
    #expect(matcher.categories(forLink: "https://www.bet365.com/en") == [.gambling])
    #expect(matcher.categories(forLink: "jeux.loro.ch") == [.gambling])
    #expect(matcher.categories(forLink: "a.example.co.uk") == [.porn])
    #expect(matcher.categories(forLink: "co.uk").isEmpty)
    #expect(matcher.categories(forLink: "bet365.com.evil.de").isEmpty)
    #expect(matcher.categories(forLink: "notbet365.com").isEmpty)
  }

  @Test func coveredKeys_findsKeysUnderAListedParent() {
    let keys: Set<String> = [
      "loro.ch", "jeux.loro.ch", "a.b.example.com", "example.com", "other.com",
    ]
    #expect(UrlFilterKeys.coveredKeys(in: keys) == ["jeux.loro.ch", "a.b.example.com"])
  }

  @Test func category_followsTheSafariList() {
    #expect(
      SafariBlockerCategory.allCases.map { UrlFilterCategory($0).rawValue }
        == SafariBlockerCategory.allCases.map(\.rawValue))
  }

  @Test func canaries_matchThePipeline() throws {
    let file = try Self.text("canary.txt").split(separator: "\n").map(String.init)
    #expect(UrlFilterKeys.canaries == file)
  }

  // MARK: Optional: a real dataset built by scripts/url-filter/build-dataset.py

  /// `UNGOON_URL_FILTER_DATASET=/mnt/data/ungoon/url-filter/<date>/out swift test --filter UrlFilterNormaliser`:
  /// the bundled PSL snapshot parses without a skipped rule and every key of both Bloom inputs is its own
  /// Swift key, so the device and the pipeline agree on the real list.
  static var dataset: URL? {
    ProcessInfo.processInfo.environment["UNGOON_URL_FILTER_DATASET"].map {
      URL(fileURLWithPath: $0)
    }
  }

  @Test(.enabled(if: dataset != nil))
  func realDataset_keysAreSwiftKeys() throws {
    let out = try #require(Self.dataset)
    let psl = PublicSuffixList(
      text: try String(
        contentsOf: out.appending(path: "device/public_suffix_list.dat"), encoding: .utf8))
    #expect(psl.skippedRules == 0)
    #expect(psl.rules.count > 5000)
    for category in UrlFilterCategory.allCases {
      let keys = try String(
        contentsOf: out.appending(path: "bloom/\(category.rawValue).txt"), encoding: .utf8
      ).split(separator: "\n").map(String.init)
      #expect(keys.count > 1000)
      var mismatches = 0
      for key in keys where !UrlFilterKeys.canaries.contains(key) {
        if UrlFilterKeys.key(forListEntry: key, psl: psl) != .success(key) { mismatches += 1 }
      }
      #expect(mismatches == 0, "\(category)")
    }
  }
}
