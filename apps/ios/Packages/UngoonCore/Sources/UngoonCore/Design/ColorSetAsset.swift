import Foundation

/// Asset-catalog colour sets generated from the tokens (06 Wireframes §2.2 "AccentColor", 03 Tech Architecture §3
/// box "Design tokens"), so code and assets never drift. `scripts/gen-colorsets.sh` writes the files;
/// `ColorSetAssetTests` fails when a checked-in file differs from what the tokens give.
public enum ColorSetAsset {
  /// One generated colour set: its folder under `Assets.xcassets` and the token it holds.
  public struct Entry: Sendable, Equatable {
    public let name: String
    public let token: BrandToken

    /// Path of `Contents.json` relative to `apps/ios/App/Resources/Assets.xcassets`.
    public var contentsPath: String { "\(name).colorset/Contents.json" }
  }

  /// Every generated colour set. AccentColor = `brand.primary` (Sage): the app's tint, toggles, the selected tab.
  public static let entries: [Entry] = [Entry(name: "AccentColor", token: .brandPrimary)]

  /// Xcode's `Contents.json` for `token`: any (light), dark, light + Increase Contrast, dark + Increase Contrast,
  /// 8-bit sRGB components written as `0xRR`. Deterministic, ends with a newline.
  public static func contentsJSON(for token: BrandToken) -> String {
    let variants: [(BrandAppearance, [String])] = [
      (.light, []),
      (.dark, [luminosityDark]),
      (.lightHighContrast, [contrastHigh]),
      (.darkHighContrast, [luminosityDark, contrastHigh]),
    ]
    let colors = variants.map { appearance, appearances in
      colorEntry(BrandPalette.value(token, appearance: appearance), appearances: appearances)
    }
    return """
      {
        "colors" : [
      \(colors.joined(separator: ",\n"))
        ],
        "info" : {
          "author" : "xcode",
          "version" : 1
        }
      }

      """
  }

  private static let luminosityDark = appearance("luminosity", "dark")
  private static let contrastHigh = appearance("contrast", "high")

  private static func appearance(_ kind: String, _ value: String) -> String {
    [
      "        {",
      "          \"appearance\" : \"\(kind)\",",
      "          \"value\" : \"\(value)\"",
      "        }",
    ].joined(separator: "\n")
  }

  private static func colorEntry(_ rgb: BrandRGB, appearances: [String]) -> String {
    func component(_ value: Double) -> String {
      "0x" + String(format: "%02X", Int((value * 255).rounded()))
    }
    var lines = [
      "    {",
      "      \"color\" : {",
      "        \"color-space\" : \"srgb\",",
      "        \"components\" : {",
      "          \"alpha\" : \"1.000\",",
      "          \"blue\" : \"\(component(rgb.blue))\",",
      "          \"green\" : \"\(component(rgb.green))\",",
      "          \"red\" : \"\(component(rgb.red))\"",
      "        }",
      "      },",
    ]
    if appearances.isEmpty {
      lines.append("      \"idiom\" : \"universal\"")
    } else {
      lines.append("      \"appearances\" : [")
      lines.append(appearances.joined(separator: ",\n"))
      lines.append("      ],")
      lines.append("      \"idiom\" : \"universal\"")
    }
    lines.append("    }")
    return lines.joined(separator: "\n")
  }
}
