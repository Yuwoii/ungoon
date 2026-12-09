import Foundation
import Testing

@testable import UngoonCore

/// Plan 09 §10 / hand-off WP1: how long the phone-side work takes for the planned 47k list and for 100k.
/// The times are printed (test log) and bounded generously: the bound catches an accidental quadratic step,
/// not a slow machine.
@Suite("Safari blocker build time (plan 09 §5.2)", .serialized)
struct SafariBlockerBuildTimeTests {
  /// A list file in the fixed format: `count` distinct domains, sorted bytewise, LF-terminated. Deterministic.
  static func listFile(_ count: Int, tag: String) -> Data {
    var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
    var domains = Set<String>()
    domains.reserveCapacity(count)
    let tlds = ["com", "net", "org", "ch", "xyz", "bet", "casino"]
    while domains.count < count {
      seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      let name = String(seed >> 24, radix: 36)
      domains.insert("\(tag)\(name.prefix(9)).\(tlds[Int(seed >> 60) % tlds.count])")
    }
    return Data((domains.sorted().joined(separator: "\n") + "\n").utf8)
  }

  static func milliseconds(_ duration: Duration) -> Double {
    Double(duration.components.seconds) * 1_000
      + Double(duration.components.attoseconds) / 1_000_000_000_000_000
  }

  struct Timing {
    var parse: Double
    var build: Double
    var digest: Double
    var bytes: Int
    var rules: Int
    var total: Double { parse + build + digest }
  }

  /// Parse two list files, build the rules with 200 own sites, fingerprint them: one foreground sync.
  static func measure(porn: Int, gambling: Int) -> Timing {
    let pornFile = listFile(porn, tag: "p")
    let gamblingFile = listFile(gambling, tag: "g")
    let ownSites = (0..<200).map { "own\($0).example" }
    let clock = ContinuousClock()
    var lists = SafariBlockerLists.empty
    let parse = clock.measure {
      let pornList = SafariBlockerLists.parse(pornFile)
      let gamblingList = SafariBlockerLists.parse(gamblingFile)
      lists = SafariBlockerLists(
        version: 1, date: "2026-12-09", parsed: [.porn: pornList, .gambling: gamblingList])
    }
    var set = SafariBlockerRules.ruleSet(categories: [], ownSites: [], lists: .empty)
    let build = clock.measure {
      set = SafariBlockerRules.ruleSet(
        categories: [.porn, .gambling], ownSites: ownSites, lists: lists)
    }
    var fingerprint = ""
    let digest = clock.measure { fingerprint = set.fingerprint }
    #expect(fingerprint.count == 64)
    #expect(set.domainCount == porn + gambling + 200)
    return Timing(
      parse: milliseconds(parse), build: milliseconds(build), digest: milliseconds(digest),
      bytes: set.data.count, rules: set.ruleCount)
  }

  /// One decimal, without `String(format:)`.
  static func tenths(_ value: Double) -> String { "\((value * 10).rounded() / 10)" }

  static func report(_ label: String, _ timing: Timing) {
    print(
      "SafariBlocker timing \(label): parse \(tenths(timing.parse)) ms,"
        + " build \(tenths(timing.build)) ms, sha256 \(tenths(timing.digest)) ms,"
        + " total \(tenths(timing.total)) ms (\(timing.rules) rules, \(timing.bytes) bytes)")
  }

  @Test func build47kDomains_isMeasured_andFast() {
    // The planned v1 size: ~42k porn + ~4.8k gambling.
    let timing = Self.measure(porn: 42_180, gambling: 4_820)
    Self.report("47k", timing)
    #expect(timing.rules == 11)
    #expect(timing.total < 5_000)
  }

  @Test func build100kDomains_isMeasured_andFast() {
    let timing = Self.measure(porn: 90_000, gambling: 10_000)
    Self.report("100k", timing)
    #expect(timing.rules == 22)
    #expect(timing.total < 10_000)
  }

  @Test func parse47k_fastPathVersusDomainValidatorAlone() {
    // Why the parser has a byte check in front of `DomainValidator.normalise`: the same 47k lines through the
    // validator alone, for comparison. Printed, not asserted against each other.
    let file = Self.listFile(47_000, tag: "p")
    let clock = ContinuousClock()
    var fast: [String] = []
    let fastTime = clock.measure { fast = SafariBlockerLists.parse(file).domains }
    var slow: [String] = []
    let slowTime = clock.measure {
      let text = String(bytes: file, encoding: .utf8) ?? ""
      slow = text.split(separator: "\n").compactMap { DomainValidator.normalise(String($0)) }
    }
    #expect(fast == slow)
    print(
      "SafariBlocker timing parse 47k: byte check \(Self.tenths(Self.milliseconds(fastTime))) ms,"
        + " DomainValidator alone \(Self.tenths(Self.milliseconds(slowTime))) ms")
  }
}
