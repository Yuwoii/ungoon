import Foundation
import Testing

@testable import UngoonCore

/// Step 7 slice 3 (note 09 §6.2, §6.3, §6.4, §7.3): the builder input from modules, the App Group meta, the
/// "Test now" reading and the extension files the device spec ships.
@Suite("Step 7 slice 3 Safari blocker input, meta, Test now, extension files")
struct SafariBlockerInputTests {
  @Test func inputTakesOnlyEnabledWebModules() {
    var porn = Module.withDefaults(.porn)
    porn.webFilter.customDomains = ["a.example"]
    var gambling = Module.withDefaults(.gambling)
    gambling.isEnabled = false
    gambling.webFilter.customDomains = ["b.example"]
    var custom = Module.withDefaults(.custom1)
    custom.webFilter.customDomains = ["c.example", "a.example"]
    let input = SafariBlockerInput(modules: [porn, gambling, custom, .withDefaults(.social)])
    #expect(input.categories == SafariBlockerCategory.enabled(by: [porn.webFilter]))
    #expect(!input.categories.contains(.gambling))
    #expect(input.ownSites == ["a.example", "c.example"])
    #expect(input.isNeeded)
  }

  @Test func noWebModuleMeansNotNeeded() {
    let input = SafariBlockerInput(modules: [Module.withDefaults(.social)])
    #expect(input == SafariBlockerInput())
    #expect(!input.isNeeded)
    // Nothing wanted builds the built-canary-only file (review H2: never the fallback's bytes).
    let rules = try? SafariBlockerRules.build(
      categories: input.categories, ownSites: input.ownSites, lists: SafariBlockerLists())
    #expect(rules?.data == Data(("[" + SafariBlockerRules.canaryRuleJSON + "]").utf8))
    #expect(rules?.data != SafariBlockerRules.fallbackRules)
  }

  /// Review H3: meta written before the digest existed still decodes (no digest = reload once).
  @Test func H3_metaWithoutDigestDecodes() throws {
    let old = #"{"record":{"lastKnown":{"on":{}},"partnerAlertOpen":false},"expectedEnabled":true}"#
    let meta = try JSONDecoder().decode(SafariBlockerMeta.self, from: Data(old.utf8))
    #expect(meta.expectedEnabled)
    #expect(meta.record.lastKnown == .on)
    #expect(meta.appliedRulesDigest == nil)
    var next = meta
    next.appliedRulesDigest = SHA256Digest.hex(Data("[1]".utf8))
    #expect(try JSONDecoder().decode(SafariBlockerMeta.self, from: JSONEncoder().encode(next)) == next)
  }

  @Test func metaRoundTripsAndHoldsNoSite() throws {
    let meta = SafariBlockerMeta(
      record: SafariBlockerRecord(lastKnown: .off, partnerAlertOpen: true), expectedEnabled: true)
    let data = try JSONEncoder().encode(meta)
    #expect(try JSONDecoder().decode(SafariBlockerMeta.self, from: data) == meta)
    let text = String(decoding: data, as: UTF8.self)
    #expect(!text.contains("example"))
    #expect(SafariBlockerMeta.initial.record == .initial)
    #expect(!SafariBlockerMeta.initial.expectedEnabled)
  }

  @Test(
    arguments: [
      (
        SafariBlockerTestLoad.failed, SafariBlockerTestLoad.loaded, SafariBlockerTestResult.blocking
      ),
      (.loaded, .loaded, .notBlocking),
      (.loaded, .failed, .notBlocking),
      (.failed, .failed, .unknown),
      (.failed, .noAnswer, .unknown),
      (.noAnswer, .loaded, .unknown),
    ])
  func testNowReading(
    canary: SafariBlockerTestLoad, control: SafariBlockerTestLoad, expected: SafariBlockerTestResult
  ) {
    #expect(SafariBlockerTestResult.from(canary: canary, control: control) == expected)
  }

  /// Review H2: the built canary opened; the fallback canary tells "backup rules only" from "no rules".
  @Test(
    arguments: [
      (SafariBlockerTestLoad.failed, SafariBlockerTestResult.backupOnly),
      (.loaded, .notBlocking),
      (.noAnswer, .notBlocking),
    ])
  func H2_fallbackCanaryDetectsBackupOnly(
    fallback: SafariBlockerTestLoad, expected: SafariBlockerTestResult
  ) {
    #expect(SafariBlockerTestResult.needsFallbackLoad(canary: .loaded))
    #expect(!SafariBlockerTestResult.needsFallbackLoad(canary: .failed))
    #expect(
      SafariBlockerTestResult.from(canary: .loaded, control: .loaded, fallback: fallback)
        == expected)
    // A blocked built canary wins whatever the fallback says.
    #expect(
      SafariBlockerTestResult.from(canary: .failed, control: .loaded, fallback: .failed)
        == .blocking)
  }

  // MARK: Extension files (§6.2, §6.3)

  private static var iosRoot: URL {
    URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()  // UngoonCoreTests
      .deletingLastPathComponent()  // Tests
      .deletingLastPathComponent()  // UngoonCore
      .deletingLastPathComponent()  // Packages
      .deletingLastPathComponent()  // ios
  }

  private static func text(_ path: String) throws -> String {
    try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
  }

  @Test("the extension's bundled fallback.json is exactly the fallback-canary-only ruleset")
  func fallbackFileMatchesTheBuilder() throws {
    let data = try Data(
      contentsOf: Self.iosRoot.appendingPathComponent("Extensions/SafariBlocker/fallback.json"))
    let trimmed = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
    #expect(trimmed == SafariBlockerRules.fallbackJSON)
    #expect(!trimmed.lowercased().contains("ungoon"))  // owner decision 3: no app name in the canary
  }

  @Test("the content-blocker target is in the device spec only")
  func targetOnlyInTheDeviceSpec() throws {
    let simulator = try Self.text("project.yml")
    let device = try Self.text("project.screentime.yml")
    #expect(!simulator.contains("SafariBlocker"))
    #expect(!simulator.contains("com.apple.Safari.content-blocker"))
    #expect(device.contains("ch.phish.ungoon.SafariBlocker"))
    #expect(device.contains("com.apple.Safari.content-blocker"))
    #expect(device.contains("Entitlements/SafariBlocker.entitlements"))
  }

  @Test("the extension's entitlements hold the App Group and nothing else")
  func extensionEntitlements() throws {
    let plist = try Self.text("Entitlements/SafariBlocker.entitlements")
    #expect(plist.contains("group.ch.phish.ungoon"))
    #expect(!plist.contains("family-controls"))
    #expect(!plist.contains("networking"))
  }
}
