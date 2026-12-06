import Foundation

/// WCAG 2 contrast and the colour helpers the design-token tests need (06 Wireframes §2.2, NFR-8). Pure maths on
/// sRGB values; no UI framework.
public enum ContrastMath {
  /// WCAG 2 relative luminance (0 = black, 1 = white).
  public static func relativeLuminance(_ color: BrandRGB) -> Double {
    0.2126 * linearised(color.red) + 0.7152 * linearised(color.green) + 0.0722 * linearised(color.blue)
  }

  /// WCAG 2 contrast ratio, 1…21; symmetric (the lighter colour is always the numerator).
  public static func ratio(_ first: BrandRGB, _ second: BrandRGB) -> Double {
    let a = relativeLuminance(first)
    let b = relativeLuminance(second)
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)
  }

  /// Perceived lightness in greyscale: CIE L* (0 = black, 100 = white) from the relative luminance. Used to check
  /// that neighbouring level steps stay apart when colour is not seen (NFR-8, §10 greyscale check).
  public static func greyscaleLightness(_ color: BrandRGB) -> Double {
    let y = relativeLuminance(color)
    let epsilon = 216.0 / 24389.0
    let kappa = 24389.0 / 27.0
    return y > epsilon ? 116 * pow(y, 1.0 / 3.0) - 16 : y * kappa
  }

  /// Minimum L* gap between neighbouring `level.*` steps (Nudge ↔ Commit ↔ Lockdown) in one appearance. 10 keeps the
  /// §2.2 interim dark ramp (Commit #8CC7BF, Lockdown #B9E3DD: about 11 apart) and still separates the steps.
  public static let minimumNeighbourLightnessGap: Double = 10

  /// HSL hue in degrees, 0..<360; `nil` for an achromatic colour (grey, black, white).
  public static func hue(_ color: BrandRGB) -> Double? {
    let maxValue = max(color.red, color.green, color.blue)
    let minValue = min(color.red, color.green, color.blue)
    let delta = maxValue - minValue
    guard delta > 1e-9 else { return nil }
    let raw: Double =
      if maxValue == color.red {
        ((color.green - color.blue) / delta).truncatingRemainder(dividingBy: 6)
      } else if maxValue == color.green {
        (color.blue - color.red) / delta + 2
      } else {
        (color.red - color.green) / delta + 4
      }
    let degrees = raw * 60
    return degrees < 0 ? degrees + 360 : degrees
  }

  /// HSL saturation, 0…1.
  public static func saturation(_ color: BrandRGB) -> Double {
    let maxValue = max(color.red, color.green, color.blue)
    let minValue = min(color.red, color.green, color.blue)
    let delta = maxValue - minValue
    guard delta > 1e-9 else { return 0 }
    let lightness = (maxValue + minValue) / 2
    return delta / (1 - abs(2 * lightness - 1))
  }

  /// The red band (hue 345°…360° or 0°…12°, saturation ≥ 0.3). Only `status.fault` may sit in it: levels, brand
  /// surfaces and "Get help" are never red (§2, decision 5.2). The upper bound stays below the accessible system
  /// orange (#C93400, about 15°), so `status.warn` reads as orange, not as a fault.
  public static let redBandLowerBound: Double = 345
  public static let redBandUpperBound: Double = 12
  public static let redBandMinimumSaturation: Double = 0.3

  public static func isInRedBand(_ color: BrandRGB) -> Bool {
    guard let hue = hue(color), saturation(color) >= redBandMinimumSaturation else { return false }
    return hue >= redBandLowerBound || hue <= redBandUpperBound
  }

  private static func linearised(_ channel: Double) -> Double {
    channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
  }
}
