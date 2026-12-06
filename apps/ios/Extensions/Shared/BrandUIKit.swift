// UIKit adapter for the brand tokens on the block screen (06 Wireframes §6 shared shield rules, §2.2; AR-13; Round 1
// Step 5c prep). Compiled into the app AND the three extensions, ONLY by project.screentime.yml (flag
// UNGOON_FAMILY_CONTROLS), like every file in Extensions/Shared. UIKit only: no SwiftUI, no assets, no SF Symbols.
// Every colour here is FIXED (non-dynamic): the shield is built once and may keep its appearance (forum 720771,
// UNVERIFIED on iOS 27), so nothing may depend on light / dark (PF-33).
// Compiled on the Mac 2026-12-05 (Xcode 27.2, device spec, Debug + TestFlight): no warnings. Runtime UNVERIFIED
// until the device check (PF-33): which thread the shield extension calls this on, and the rendered icon.
#if UNGOON_FAMILY_CONTROLS
  import UIKit
  import UngoonCore

  extension UIColor {
    /// A fixed sRGB colour from a token value (never a dynamic provider).
    nonisolated convenience init(_ rgb: BrandRGB) {
      self.init(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
    }

    /// One block-screen colour slot: a brand value (fixed) or one of the system colours Step 1's Off style keeps.
    /// A factory, not a convenience init, so a system slot returns the named system colour ITSELF (`.label`, …),
    /// exactly the object Step 1 passed to `ShieldConfiguration`. A named system colour archives by name across the
    /// process boundary; a `UIColor(dynamicProvider:)` wrapper would carry a closure that cannot cross it (it may
    /// arrive as one fixed resolution or fail to decode, and iOS then shows the default shield, forums 734995 / 762306).
    nonisolated static func shield(_ paint: ShieldPaint) -> UIColor {
      switch paint {
      case .brand(_, let rgb): UIColor(rgb)
      case .system(.label): .label
      case .system(.secondaryLabel): .secondaryLabel
      case .system(.systemBlue): .systemBlue
      case .system(.white): .white
      }
    }
  }

  extension UIBlurEffect.Style {
    /// `ShieldBlurKind` → UIKit (Off: Step 1's `.systemThickMaterial`; brand directions: `.dark`).
    nonisolated init(_ kind: ShieldBlurKind) {
      switch kind {
      case .systemThickMaterial: self = .systemThickMaterial
      case .dark: self = .dark
      }
    }
  }

  /// Draws the ring mark (disk + level glyph) as a small bitmap for `ShieldConfiguration.icon`
  /// (`BrandMarkGeometry` + `LevelGlyphSpec`, the same numbers as the app's `LevelGlyph` and `ShieldPreview`).
  /// Full colour, `.alwaysOriginal` so iOS cannot re-tint it, no asset (forums 734995 / 762306: an image the
  /// extension cannot load silently falls back to the default shield). Drawn at about the displayed size
  /// (`BrandMarkGeometry.defaultPointSize`, 270 px) and cached per (level, colours, size), so a burst of shield
  /// requests (app, category and web-domain shields) reuses one bitmap. `NSCache` is thread-safe and drops entries
  /// under memory pressure, which suits the extension's small, undocumented memory budget.
  nonisolated enum BrandMarkRenderer {
    private nonisolated(unsafe) static let cache: NSCache<NSString, UIImage> = {
      let cache = NSCache<NSString, UIImage>()
      // 3 levels × 4 block-screen styles.
      cache.countLimit = 12
      return cache
    }()

    static func image(
      level: Level, disk: BrandRGB, ring: BrandRGB,
      size: CGFloat = CGFloat(BrandMarkGeometry.defaultPointSize)
    ) -> UIImage {
      let key =
        "\(level)|\(disk.red),\(disk.green),\(disk.blue)|\(ring.red),\(ring.green),\(ring.blue)|\(Double(size))"
        as NSString
      if let cached = cache.object(forKey: key) { return cached }
      let image = draw(level: level, disk: disk, ring: ring, size: size)
      cache.setObject(image, forKey: key)
      return image
    }

    private static func draw(level: Level, disk: BrandRGB, ring: BrandRGB, size: CGFloat) -> UIImage
    {
      let spec = LevelGlyphSpec.spec(for: level)
      // Fixed traits: a light, @3x, standard-range format whatever the device's current appearance, so the bitmap
      // never depends on the trait collection it is built in.
      let format = UIGraphicsImageRendererFormat(for: UITraitCollection(userInterfaceStyle: .light))
      format.scale = CGFloat(BrandMarkGeometry.renderScale)
      format.opaque = false
      format.preferredRange = .standard

      let markRect = CGRect(x: 0, y: 0, width: size, height: size)
      let diskColor = UIColor(disk).cgColor
      let ringColor = UIColor(ring).cgColor
      let trackColor = UIColor(ring).withAlphaComponent(CGFloat(LevelGlyphSpec.trackOpacity))
        .cgColor

      let drawn = UIGraphicsImageRenderer(bounds: markRect, format: format).image { context in
        let cg = context.cgContext

        // Disk.
        let diskSide = size * CGFloat(BrandMarkGeometry.diskDiameterRatio)
        cg.setFillColor(diskColor)
        cg.fillEllipse(
          in: CGRect(
            x: markRect.midX - diskSide / 2, y: markRect.midY - diskSide / 2, width: diskSide,
            height: diskSide))

        // Glyph frame inside the disk.
        let frame = BrandMarkGeometry.glyphFrame(markSide: Double(size))
        let side = CGFloat(frame.side)
        let centre = CGPoint(
          x: CGFloat(frame.x) + CGFloat(LevelGlyphSpec.opticalCentreX) * side,
          y: CGFloat(frame.y) + CGFloat(LevelGlyphSpec.opticalCentreY) * side)
        let radius = side * CGFloat(LevelGlyphSpec.ringRadiusRatio)
        let lineWidth = side * CGFloat(LevelGlyphSpec.strokeRatio)
        let ringBox = CGRect(
          x: centre.x - radius, y: centre.y - radius, width: 2 * radius, height: 2 * radius)

        cg.setLineWidth(lineWidth)

        // Track: the unfilled rest of the ring, in the ring colour at reduced opacity (none for a closed ring).
        if !spec.isClosedRing {
          cg.setStrokeColor(trackColor)
          cg.strokeEllipse(in: ringBox)
        }

        // Level arc (Nudge ⅓, Commit ⅔) or closed ring (Lockdown).
        cg.setStrokeColor(ringColor)
        if spec.isClosedRing {
          cg.strokeEllipse(in: ringBox)
        } else {
          // UIKit's y axis points down: `clockwise: true` runs clockwise on screen, from 12 o'clock.
          let arc = UIBezierPath(
            arcCenter: centre, radius: radius,
            startAngle: CGFloat(LevelGlyphSpec.startAngleDegrees * .pi / 180),
            endAngle: CGFloat(spec.endAngleDegrees * .pi / 180), clockwise: true)
          arc.lineWidth = lineWidth
          arc.lineCapStyle = LevelGlyphSpec.roundCaps ? .round : .butt
          UIColor(ring).setStroke()
          arc.stroke()
        }

        // Sealed centre (Lockdown).
        if spec.fillsCentre {
          let diameter = side * CGFloat(spec.centreDiameterRatio)
          cg.setFillColor(ringColor)
          cg.fillEllipse(
            in: CGRect(
              x: centre.x - diameter / 2, y: centre.y - diameter / 2, width: diameter,
              height: diameter))
        }
      }
      return drawn.withRenderingMode(.alwaysOriginal)
    }

    /// The mark for one resolved block-screen style.
    static func image(for style: ShieldStyleSpec) -> UIImage {
      image(level: style.level, disk: style.palette.markDisk, ring: style.palette.markRing)
    }
  }
#endif
