import SwiftUI
import Testing
import UIKit
import UngoonCore

@testable import Ungoon

/// Round 1 Step 5 fix round, cluster "Controls": the paint pairs behind the disabled button style, the StatusBanner
/// action, the Hearth text field, and the status graphics' Increase Contrast colour (06 Wireframes §2.2, NFR-8).
@MainActor
@Suite("Step 5 fix: controls")
struct Step5FixControlsTests {
  private static func rgb(_ token: BrandToken, _ appearance: BrandAppearance) -> BrandRGB {
    BrandPalette.value(token, appearance: appearance)
  }

  private static func ratio(_ foreground: BrandToken, on background: BrandToken, _ look: BrandAppearance) -> Double {
    ContrastMath.ratio(rgb(foreground, look), rgb(background, look))
  }

  @Test("Disabled buttons: both start from body text (the system fades it on its pale pill), primary and secondary")
  func disabledButtonLabel() {
    #expect(HearthPaint.disabledButtonLabel == HearthPaint.text)
    #expect(sameColor(PrimaryButton.labelColor(isEnabled: false), .brand(HearthPaint.disabledButtonLabel)))
    #expect(
      sameColor(
        SecondaryButton.labelColor(isEnabled: false, isDestructive: false), .brand(HearthPaint.disabledButtonLabel)))
  }

  @Test("StatusBanner action: Sage on the opaque card pill is at least 4.5:1 in all four appearances")
  func bannerActionPair() {
    let pair = HearthPaint.bannerAction
    #expect(pair.label == .brandPrimary)
    for appearance in BrandAppearance.allCases {
      #expect(Self.ratio(pair.label, on: pair.fill, appearance) >= 4.5, "\(appearance)")
    }
  }

  @Test("hearthField: text 4.5:1 on the field, boundary 3:1 against the card and the ground, prompt 4.5:1")
  func fieldPairs() {
    for appearance in BrandAppearance.allCases {
      #expect(Self.ratio(HearthPaint.field.label, on: HearthPaint.field.fill, appearance) >= 4.5, "\(appearance)")
      #expect(Self.ratio(HearthPaint.secondaryText, on: HearthPaint.field.fill, appearance) >= 4.5, "\(appearance)")
      for background in [HearthPaint.card, HearthPaint.ground] {
        #expect(
          Self.ratio(HearthPaint.fieldBorder, on: background, appearance) >= 3,
          "border on \(background.rawValue) \(appearance)")
      }
    }
  }

  /// sRGB components of a UIColor resolved for `traits` (alpha composited over `background`).
  private static func resolved(_ color: UIColor, _ traits: UITraitCollection, over background: BrandRGB) -> BrandRGB {
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    var alpha: CGFloat = 0
    color.resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    return mix(BrandRGB(red: red, green: green, blue: blue), over: background, alpha: alpha)
  }

  private static func mix(_ color: BrandRGB, over background: BrandRGB, alpha: Double) -> BrandRGB {
    BrandRGB(
      red: color.red * alpha + background.red * (1 - alpha),
      green: color.green * alpha + background.green * (1 - alpha),
      blue: color.blue * alpha + background.blue * (1 - alpha))
  }

  @Test(
    "Status graphics use the system colour's Increase Contrast variant and reach 3:1 on their own 12 % tint",
    arguments: [StatusTone.ok, .warn, .fault, .neutral])
  func statusGraphicColour(tone: StatusTone) {
    for isDark in [false, true] {
      let traits = UITraitCollection { $0.userInterfaceStyle = isDark ? .dark : .light }
      let highContrast = UITraitCollection {
        $0.userInterfaceStyle = isDark ? .dark : .light
        $0.accessibilityContrast = .high
      }
      let base = UIColor(BrandResolution.system(BrandResolver.statusColor(tone.token)))
      for surface in [HearthPaint.card, HearthPaint.ground] {
        let ground = Self.rgb(surface, isDark ? .dark : .light)
        // The graphic is the IC variant even without Increase Contrast.
        #expect(
          Self.resolved(tone.graphicUIColor, traits, over: ground)
            == Self.resolved(base, highContrast, over: ground), "\(tone) dark=\(isDark)")
        // StatusBanner: the symbol on `tone.color.opacity(0.12)` over the card or the ground.
        let tint = Self.mix(Self.resolved(base, traits, over: ground), over: ground, alpha: 0.12)
        let symbol = Self.resolved(tone.graphicUIColor, traits, over: tint)
        #expect(ContrastMath.ratio(symbol, tint) >= 3, "\(tone) on \(surface.rawValue) dark=\(isDark)")
      }
    }
  }
}
