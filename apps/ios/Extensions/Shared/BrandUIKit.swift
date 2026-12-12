// UIKit adapter for the brand tokens on the block screen (06 Wireframes §6 shared shield rules, §2.2; AR-13; Round 1
// Step 5, Hearth 2026-12-06). Compiled into the app AND the three extensions, ONLY by project.screentime.yml (flag
// UNGOON_FAMILY_CONTROLS), like every file in Extensions/Shared. UIKit only: no SwiftUI, no assets, no SF Symbols.
// Brand colours here are FIXED (non-dynamic): the shield is built once and may keep its appearance (forum 720771,
// UNVERIFIED on iOS 27), so no brand value depends on light / dark (PF-33). The one exception is deliberate: since
// build 8 the second button's label is the named system colour `.label`
// (`ShieldStyle.secondaryButtonLabel`), because iOS draws that button's pill itself and it follows the appearance
// (light on an iPhone SE in light mode, dark grey in dark mode; phone test 2026-12-11). Plain also keeps Step 1's
// named system colours. A named system colour archives by name, so it resolves in the shield's own process.
// Compiled on the Mac 2026-12-05 (Xcode 27.2, device spec, Debug + TestFlight): no warnings; the Hearth mark and
// blur (2026-12-06) were written on the NUC and are NOT compiled yet. Runtime UNVERIFIED
// until the device check (PF-33): which thread the shield extension calls this on, and the rendered icon.
#if UNGOON_FAMILY_CONTROLS
  import UIKit
  import UngoonCore

  extension UIColor {
    /// A fixed sRGB colour from a token value (never a dynamic provider).
    nonisolated convenience init(_ rgb: BrandRGB) {
      self.init(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
    }

    /// One block-screen colour slot: a brand value (fixed) or one of the system colours Step 1's Plain style keeps.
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
    /// `ShieldBlurKind` → UIKit (Plain: Step 1's `.systemThickMaterial`; Hearth: a light material, fixed whatever
    /// the phone's setting; B / C: `.dark`).
    nonisolated init(_ kind: ShieldBlurKind) {
      switch kind {
      case .systemThickMaterial: self = .systemThickMaterial
      case .lightMaterial: self = .systemMaterialLight
      case .dark: self = .dark
      }
    }
  }

  /// Draws the {{APP}} mark (an open ring with a dot, on a disk) as a small bitmap for `ShieldConfiguration.icon`
  /// (`BrandMarkGeometry`, the same numbers as `ShieldPreview` and the app icon). The same mark for every level
  /// (Hearth, 2026-12-06): the level is in the title words. Full colour, `.alwaysOriginal` so iOS cannot re-tint it,
  /// no asset (forums 734995 / 762306: an image the extension cannot load silently falls back to the default shield).
  /// Drawn at about the displayed size (`BrandMarkGeometry.defaultPointSize`, 270 px) and cached per (colours, size),
  /// so a burst of shield requests (app, category and web-domain shields) reuses one bitmap. `NSCache` is
  /// thread-safe and drops entries under memory pressure, which suits the extension's small, undocumented memory
  /// budget. Mac build pending: redrawn on the NUC (2026-12-06), not compiled yet.
  nonisolated enum BrandMarkRenderer {
    private nonisolated(unsafe) static let cache: NSCache<NSString, UIImage> = {
      let cache = NSCache<NSString, UIImage>()
      // One mark per block-screen style (Hearth, B, C; Plain shares Hearth's colours).
      cache.countLimit = 4
      return cache
    }()

    static func image(
      disk: BrandRGB, ring: BrandRGB, size: CGFloat = CGFloat(BrandMarkGeometry.defaultPointSize)
    ) -> UIImage {
      let key =
        "\(disk.red),\(disk.green),\(disk.blue)|\(ring.red),\(ring.green),\(ring.blue)|\(Double(size))"
        as NSString
      if let cached = cache.object(forKey: key) { return cached }
      let image = draw(disk: disk, ring: ring, size: size)
      cache.setObject(image, forKey: key)
      return image
    }

    private static func draw(disk: BrandRGB, ring: BrandRGB, size: CGFloat) -> UIImage {
      // Fixed traits: a light, @3x, standard-range format whatever the device's current appearance, so the bitmap
      // never depends on the trait collection it is built in.
      let format = UIGraphicsImageRendererFormat(for: UITraitCollection(userInterfaceStyle: .light))
      format.scale = CGFloat(BrandMarkGeometry.renderScale)
      format.opaque = false
      format.preferredRange = .standard

      let iconRect = CGRect(x: 0, y: 0, width: size, height: size)
      let drawn = UIGraphicsImageRenderer(bounds: iconRect, format: format).image { context in
        let cg = context.cgContext

        // Disk.
        let diskSide = size * CGFloat(BrandMarkGeometry.diskDiameterRatio)
        cg.setFillColor(UIColor(disk).cgColor)
        cg.fillEllipse(
          in: CGRect(
            x: iconRect.midX - diskSide / 2, y: iconRect.midY - diskSide / 2, width: diskSide,
            height: diskSide))

        // The mark's square inside the disk.
        let frame = BrandMarkGeometry.markFrame(iconSide: Double(size))
        let side = CGFloat(frame.side)
        func point(_ unit: (x: Double, y: Double)) -> CGPoint {
          CGPoint(x: CGFloat(frame.x) + CGFloat(unit.x) * side, y: CGFloat(frame.y) + CGFloat(unit.y) * side)
        }

        // Open ring: 300°, clockwise on screen from the gap's right end around the bottom (UIKit's y axis points
        // down, so `clockwise: true` runs clockwise on screen).
        let arc = UIBezierPath(
          arcCenter: point(BrandMarkGeometry.centre),
          radius: side * CGFloat(BrandMarkGeometry.ringRadiusRatio),
          startAngle: CGFloat(BrandMarkGeometry.arcStartDegrees * .pi / 180),
          endAngle: CGFloat(BrandMarkGeometry.arcEndDegrees * .pi / 180), clockwise: true)
        arc.lineWidth = side * CGFloat(BrandMarkGeometry.strokeRatio)
        arc.lineCapStyle = BrandMarkGeometry.roundCaps ? .round : .butt
        UIColor(ring).setStroke()
        arc.stroke()

        // The dot in the gap.
        let dot = point(BrandMarkGeometry.dotCentre)
        let diameter = side * CGFloat(BrandMarkGeometry.dotDiameterRatio)
        cg.setFillColor(UIColor(ring).cgColor)
        cg.fillEllipse(
          in: CGRect(x: dot.x - diameter / 2, y: dot.y - diameter / 2, width: diameter, height: diameter))
      }
      return drawn.withRenderingMode(.alwaysOriginal)
    }

    /// The mark for one resolved block-screen style (the same for every level).
    static func image(for style: ShieldStyleSpec) -> UIImage {
      image(disk: style.palette.markDisk, ring: style.palette.markRing)
    }
  }
#endif
