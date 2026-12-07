import Foundation
import Testing

@testable import UngoonCore

/// 06 Wireframes §2.2 "App icon" (Step 5 slice 5.4, 2026-12-06): the app icon is generated from `BrandMarkGeometry`,
/// Sage on Oat, with Any / Dark / Tinted appearances. This suite fails when the checked-in `Contents.json` drifts.
/// `scripts/gen-appicon.sh` runs it with `UNGOON_WRITE_APPICON=1` (rewrites `Contents.json`) and
/// `UNGOON_APPICON_PLAN=<path>` (writes the drawing plan the PNG rasteriser reads).
@Suite("Generated app icon")
struct AppIconAssetTests {
  private static var assetCatalog: URL {
    URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()  // UngoonCoreTests
      .deletingLastPathComponent()  // Tests
      .deletingLastPathComponent()  // UngoonCore
      .deletingLastPathComponent()  // Packages
      .deletingLastPathComponent()  // ios
      .appendingPathComponent("App/Resources/Assets.xcassets")
  }

  private static func approx(_ a: Double, _ b: Double, tolerance: Double = 1e-9) -> Bool {
    abs(a - b) <= tolerance
  }

  @Test("Any is an opaque Sage-on-Oat square; Dark and Tinted have a transparent ground")
  func variantColours() {
    #expect(AppIconAsset.Variant.allCases == [.any, .dark, .tinted])
    #expect(AppIconAsset.Variant.any.ground == Hearth.oat)
    #expect(AppIconAsset.Variant.any.mark == Hearth.sage)
    #expect(AppIconAsset.Variant.dark.ground == nil)
    #expect(AppIconAsset.Variant.dark.mark == Hearth.lightSage)
    #expect(AppIconAsset.Variant.tinted.ground == nil)
    let white = AppIconAsset.Variant.tinted.mark
    #expect(white.red == white.green && white.green == white.blue, "the tinted mark is greyscale")
    #expect(AppIconAsset.hex(Hearth.sage) == "#2F6B5E")
    #expect(AppIconAsset.hex(Hearth.oat) == "#FBF6F0")
  }

  @Test("The mark stands out of its ground (≥ 3:1, a graphic) in Any and on a dark ground")
  func markContrast() {
    #expect(ContrastMath.ratio(Hearth.sage, Hearth.oat) >= 3)
    #expect(ContrastMath.ratio(Hearth.lightSage, Hearth.night) >= 3)
  }

  @Test(
    "The plan draws the same geometry as BrandMarkRenderer: centred, 9 % stroke, 300° ring, dot in the gap"
  )
  func planMatchesGeometry() {
    for variant in AppIconAsset.Variant.allCases {
      let plan = AppIconAsset.plan(variant)
      #expect(plan.side == 1024)
      #expect(Self.approx(plan.centre.x, 512) && Self.approx(plan.centre.y, 512))
      #expect(Self.approx(plan.strokeWidth / plan.side, BrandMarkGeometry.iconStrokeRatio))
      #expect(Self.approx(plan.strokeWidth / plan.side, 0.09, tolerance: 0.005))
      #expect(Self.approx(plan.arcEndDegrees - plan.arcStartDegrees, 300))
      #expect(Self.approx(plan.dotDiameter, plan.strokeWidth))
      // The dot sits on the ring's centre line at 12 o'clock.
      #expect(Self.approx(plan.dotCentre.x, plan.centre.x))
      #expect(Self.approx(plan.centre.y - plan.dotCentre.y, plan.ringRadius))
      // The mark's outer edge stays inside the icon with the 20 % margin on each side.
      #expect(
        Self.approx(
          plan.ringRadius + plan.strokeWidth / 2,
          plan.side * BrandMarkGeometry.iconMarkSideRatio / 2))
    }
    #expect(AppIconAsset.plan(.any) != AppIconAsset.plan(.dark))
  }

  @Test("Contents.json lists one 1024 px image per appearance (Any, Dark, Tinted)")
  func contentsShape() throws {
    let object =
      try JSONSerialization.jsonObject(with: Data(AppIconAsset.contentsJSON().utf8))
      as? [String: Any]
    let images = try #require(object?["images"] as? [[String: Any]])
    #expect(images.count == 3)
    let luminosity = images.map { image -> String in
      ((image["appearances"] as? [[String: String]])?.first?["value"]) ?? "any"
    }
    #expect(luminosity == ["any", "dark", "tinted"])
    #expect(
      images.allSatisfy {
        $0["size"] as? String == "1024x1024" && $0["platform"] as? String == "ios"
      })
    #expect(
      images.map { $0["filename"] as? String } == AppIconAsset.Variant.allCases.map(\.filename))
    #expect(images.first?["filename"] as? String == "AppIcon-1024.png")
  }

  @Test("The plan JSON parses and carries every variant")
  func planJSONParses() throws {
    let object =
      try JSONSerialization.jsonObject(with: Data(AppIconAsset.planJSON().utf8)) as? [String: Any]
    let variants = try #require(object?["variants"] as? [[String: Any]])
    #expect(variants.map { $0["variant"] as? String } == ["any", "dark", "tinted"])
    #expect(variants.first?["ground"] as? String == "#FBF6F0")
    #expect(variants[1]["ground"] is NSNull)
  }

  @Test(
    "Checked-in AppIcon Contents.json matches the spec (run scripts/gen-appicon.sh after a change)")
  func checkedInContentsMatch() throws {
    let environment = ProcessInfo.processInfo.environment
    let url = Self.assetCatalog.appendingPathComponent("\(AppIconAsset.folder)/Contents.json")
    let expected = AppIconAsset.contentsJSON()
    if environment["UNGOON_WRITE_APPICON"] == "1" {
      try Data(expected.utf8).write(to: url, options: .atomic)
    }
    if let planPath = environment["UNGOON_APPICON_PLAN"], !planPath.isEmpty {
      try Data(AppIconAsset.planJSON().utf8).write(
        to: URL(fileURLWithPath: planPath), options: .atomic)
    }
    let actual = try String(contentsOf: url, encoding: .utf8)
    #expect(actual == expected, "AppIcon Contents.json differs: run scripts/gen-appicon.sh")
    for variant in AppIconAsset.Variant.allCases {
      let png = Self.assetCatalog.appendingPathComponent(
        "\(AppIconAsset.folder)/\(variant.filename)")
      #expect(FileManager.default.fileExists(atPath: png.path), "\(variant.filename) is missing")
    }
  }
}
