import Foundation
import Testing

@testable import UngoonCore

/// 06 Wireframes §2.2 "AccentColor", 03 Tech Architecture §3 box (Step 5, 2026-12-06): the asset-catalog colour sets
/// are generated from the tokens. This test fails when a checked-in `Contents.json` drifts from the tokens.
/// `scripts/gen-colorsets.sh` runs it with `UNGOON_WRITE_COLORSETS=1`, which (re)writes the files first.
@Suite("Generated colour sets")
struct ColorSetAssetTests {
  /// `apps/ios/App/Resources/Assets.xcassets`, found from this file's path (Packages/UngoonCore/Tests/…).
  private static var assetCatalog: URL {
    URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()  // UngoonCoreTests
      .deletingLastPathComponent()  // Tests
      .deletingLastPathComponent()  // UngoonCore
      .deletingLastPathComponent()  // Packages
      .deletingLastPathComponent()  // ios
      .appendingPathComponent("App/Resources/Assets.xcassets")
  }

  @Test("AccentColor is brand.primary (Sage) in all four appearances")
  func accentIsSage() throws {
    #expect(ColorSetAsset.entries == [ColorSetAsset.Entry(name: "AccentColor", token: .brandPrimary)])
    let json = ColorSetAsset.contentsJSON(for: .brandPrimary)
    let object = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
    let colors = try #require(object?["colors"] as? [[String: Any]])
    #expect(colors.count == 4)
    func hex(_ entry: [String: Any]) -> String? {
      guard let color = entry["color"] as? [String: Any], color["color-space"] as? String == "srgb",
        let parts = color["components"] as? [String: String], parts["alpha"] == "1.000"
      else { return nil }
      return ["red", "green", "blue"].compactMap { parts[$0]?.replacingOccurrences(of: "0x", with: "") }
        .joined()
    }
    func appearances(_ entry: [String: Any]) -> [String] {
      ((entry["appearances"] as? [[String: String]]) ?? []).map { "\($0["appearance"]!)=\($0["value"]!)" }
    }
    let byAppearance = Dictionary(uniqueKeysWithValues: colors.map { (appearances($0), hex($0)) })
    #expect(byAppearance[[]] == "2F6B5E")
    #expect(byAppearance[["luminosity=dark"]] == "8CC2B3")
    #expect(byAppearance[["contrast=high"]] == "24564B")
    #expect(byAppearance[["luminosity=dark", "contrast=high"]] == "A6D4C7")
    #expect(colors.allSatisfy { $0["idiom"] as? String == "universal" })
    // The Mac's interim blue accent of build 2 is gone.
    for blue in ["0055CC", "409CFF", "003E99", "8CC4FF"] {
      #expect(!byAppearance.values.contains(blue))
    }
  }

  @Test("Checked-in colour sets match the tokens (run scripts/gen-colorsets.sh after a token change)")
  func checkedInColourSetsMatchTheTokens() throws {
    let write = ProcessInfo.processInfo.environment["UNGOON_WRITE_COLORSETS"] == "1"
    for entry in ColorSetAsset.entries {
      let url = Self.assetCatalog.appendingPathComponent(entry.contentsPath)
      let expected = ColorSetAsset.contentsJSON(for: entry.token)
      if write {
        try FileManager.default.createDirectory(
          at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(expected.utf8).write(to: url, options: .atomic)
      }
      let actual = try String(contentsOf: url, encoding: .utf8)
      #expect(actual == expected, "\(entry.contentsPath) differs from the tokens: run scripts/gen-colorsets.sh")
    }
  }
}
