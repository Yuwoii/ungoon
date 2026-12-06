import Foundation

/// The app icon, generated from `BrandMarkGeometry` (06 Wireframes §2.2 "App icon", Round 1 Step 5 slice 5.4).
/// **Decided 2026-12-06 (orchestrator, from the Hearth board — owner may overturn):** the mark (open ring with a dot)
/// in Sage on Oat, no text, with the three iOS 18+ appearances of an asset-catalog icon:
/// - **Any**: Sage mark on an opaque Oat square (the App Store icon must have no alpha);
/// - **Dark**: light sage mark on a transparent ground, so iOS draws its own dark ground behind it;
/// - **Tinted**: a white (greyscale) mark on a transparent ground, which iOS tints.
///
/// `scripts/gen-appicon.sh` writes `Contents.json` and a drawing plan from this type, then rasterises the plan into
/// the three 1024 px PNGs (`scripts/gen-appicon.py`, Pillow). `AppIconAssetTests` fails when the checked-in
/// `Contents.json` drifts; `gen-appicon.py --check` fails when a checked-in PNG differs from the plan.
public enum AppIconAsset {
  /// The icon's side in pixels (one 1024 px image per appearance; Xcode derives every other size).
  public static let side = 1024

  /// Folder under `apps/ios/App/Resources/Assets.xcassets`.
  public static let folder = "AppIcon.appiconset"

  /// One appearance of the icon.
  public enum Variant: String, CaseIterable, Sendable {
    case any
    case dark
    case tinted

    /// File name inside `AppIcon.appiconset`. Any keeps the old name so the catalog entry stays stable.
    public var filename: String {
      switch self {
      case .any: "AppIcon-1024.png"
      case .dark: "AppIcon-1024-dark.png"
      case .tinted: "AppIcon-1024-tinted.png"
      }
    }

    /// The `luminosity` appearance value in `Contents.json`; `nil` for Any.
    public var luminosity: String? {
      switch self {
      case .any: nil
      case .dark: "dark"
      case .tinted: "tinted"
      }
    }

    /// The square's ground; `nil` = transparent (Dark and Tinted, where iOS supplies the ground).
    public var ground: BrandRGB? {
      switch self {
      case .any: Hearth.oat
      case .dark, .tinted: nil
      }
    }

    /// The mark's colour.
    public var mark: BrandRGB {
      switch self {
      case .any: Hearth.sage
      case .dark: Hearth.lightSage
      case .tinted: BrandRGB(hex: 0xFFFFFF)
      }
    }
  }

  /// Everything a rasteriser needs to draw one variant, in pixels of a `side` × `side` image (origin top-left,
  /// y down; angles in degrees from 3 o'clock, clockwise on screen — the same convention as `BrandMarkGeometry`).
  public struct DrawPlan: Sendable, Equatable {
    public let variant: Variant
    public let side: Double
    public let ground: BrandRGB?
    public let mark: BrandRGB
    public let centre: (x: Double, y: Double)
    /// Radius of the ring's stroke centre line.
    public let ringRadius: Double
    public let strokeWidth: Double
    public let arcStartDegrees: Double
    public let arcEndDegrees: Double
    public let roundCaps: Bool
    public let dotCentre: (x: Double, y: Double)
    public let dotDiameter: Double

    public static func == (lhs: DrawPlan, rhs: DrawPlan) -> Bool {
      lhs.variant == rhs.variant && lhs.side == rhs.side && lhs.ground == rhs.ground
        && lhs.mark == rhs.mark
        && lhs.centre == rhs.centre && lhs.ringRadius == rhs.ringRadius
        && lhs.strokeWidth == rhs.strokeWidth
        && lhs.arcStartDegrees == rhs.arcStartDegrees && lhs.arcEndDegrees == rhs.arcEndDegrees
        && lhs.roundCaps == rhs.roundCaps && lhs.dotCentre == rhs.dotCentre
        && lhs.dotDiameter == rhs.dotDiameter
    }
  }

  /// The drawing plan of `variant` at `side` pixels: the mark centred at `BrandMarkGeometry.iconMarkSideRatio`.
  public static func plan(_ variant: Variant, side: Int = side) -> DrawPlan {
    let frame = BrandMarkGeometry.markFrame(iconSide: Double(side))
    func point(_ unit: (x: Double, y: Double)) -> (x: Double, y: Double) {
      (frame.x + unit.x * frame.side, frame.y + unit.y * frame.side)
    }
    return DrawPlan(
      variant: variant,
      side: Double(side),
      ground: variant.ground,
      mark: variant.mark,
      centre: point(BrandMarkGeometry.centre),
      ringRadius: frame.side * BrandMarkGeometry.ringRadiusRatio,
      strokeWidth: frame.side * BrandMarkGeometry.strokeRatio,
      arcStartDegrees: BrandMarkGeometry.arcStartDegrees,
      arcEndDegrees: BrandMarkGeometry.arcEndDegrees,
      roundCaps: BrandMarkGeometry.roundCaps,
      dotCentre: point(BrandMarkGeometry.dotCentre),
      dotDiameter: frame.side * BrandMarkGeometry.dotDiameterRatio)
  }

  /// The plans of all three variants as JSON for `scripts/gen-appicon.py`. Deterministic, ends with a newline.
  /// Colours as `"#RRGGBB"`, `null` ground = transparent.
  public static func planJSON(side: Int = side) -> String {
    let entries = Variant.allCases.map { variant -> String in
      let plan = plan(variant, side: side)
      let ground = plan.ground.map { "\"\(hex($0))\"" } ?? "null"
      return [
        "    {",
        "      \"variant\" : \"\(variant.rawValue)\",",
        "      \"filename\" : \"\(variant.filename)\",",
        "      \"side\" : \(number(plan.side)),",
        "      \"ground\" : \(ground),",
        "      \"mark\" : \"\(hex(plan.mark))\",",
        "      \"centre\" : [\(number(plan.centre.x)), \(number(plan.centre.y))],",
        "      \"ringRadius\" : \(number(plan.ringRadius)),",
        "      \"strokeWidth\" : \(number(plan.strokeWidth)),",
        "      \"arcStartDegrees\" : \(number(plan.arcStartDegrees)),",
        "      \"arcEndDegrees\" : \(number(plan.arcEndDegrees)),",
        "      \"roundCaps\" : \(plan.roundCaps),",
        "      \"dotCentre\" : [\(number(plan.dotCentre.x)), \(number(plan.dotCentre.y))],",
        "      \"dotDiameter\" : \(number(plan.dotDiameter))",
        "    }",
      ].joined(separator: "\n")
    }
    return """
      {
        "variants" : [
      \(entries.joined(separator: ",\n"))
        ]
      }

      """
  }

  /// Xcode's `Contents.json` for `AppIcon.appiconset`: one universal 1024 px iOS image per appearance (Xcode 16+
  /// format). Deterministic, ends with a newline.
  public static func contentsJSON() -> String {
    let images = Variant.allCases.map { variant -> String in
      var lines = ["    {"]
      if let luminosity = variant.luminosity {
        lines += [
          "      \"appearances\" : [",
          "        {",
          "          \"appearance\" : \"luminosity\",",
          "          \"value\" : \"\(luminosity)\"",
          "        }",
          "      ],",
        ]
      }
      lines += [
        "      \"filename\" : \"\(variant.filename)\",",
        "      \"idiom\" : \"universal\",",
        "      \"platform\" : \"ios\",",
        "      \"size\" : \"\(side)x\(side)\"",
        "    }",
      ]
      return lines.joined(separator: "\n")
    }
    return """
      {
        "images" : [
      \(images.joined(separator: ",\n"))
        ],
        "info" : {
          "author" : "xcode",
          "version" : 1
        }
      }

      """
  }

  static func hex(_ rgb: BrandRGB) -> String {
    func byte(_ value: Double) -> String { String(format: "%02X", Int((value * 255).rounded())) }
    return "#" + byte(rgb.red) + byte(rgb.green) + byte(rgb.blue)
  }

  /// Fixed 4-decimal notation, so the plan is byte-stable across platforms.
  static func number(_ value: Double) -> String { String(format: "%.4f", value) }
}
