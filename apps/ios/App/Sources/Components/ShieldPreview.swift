import SwiftUI
import UIKit
import UngoonCore

// In-app block-screen preview (06 Wireframes §11; Round 1 Step 5, Hearth 2026-12-06). Mimics the 9 ShieldConfiguration
// template slots (blur, background, icon, title, subtitle, primary label + colour, secondary label; no submenu; the
// secondary button sits on the grey pill iOS draws, measured on the device, issue 11) from the SAME
// `ShieldStyleSpec` the ShieldConfiguration extension uses (`ShieldStyle.resolve(level:variant:)`). Opened from
// Settings › Debug ("Preview block screen"). DEBUG and TestFlight (`DEBUG_TESTFLIGHT`) only.
// The real block screen is laid out by iOS: fonts, sizes and spacing here are an approximation (PF-33).
// Mac build pending (written on the NUC 2026-12-05, Hearth mark + blur 2026-12-06): not compiled yet.
#if DEBUG || DEBUG_TESTFLIGHT
  extension Color {
    /// One block-screen colour slot: a fixed brand value, or one of Step 1's system colours (Plain style).
    nonisolated init(_ paint: ShieldPaint) {
      switch paint {
      case .brand(_, let rgb): self.init(rgb)
      case .system(.label): self.init(uiColor: .label)
      case .system(.secondaryLabel): self.init(uiColor: .secondaryLabel)
      case .system(.systemBlue): self.init(uiColor: .systemBlue)
      case .system(.white): self = .white
      }
    }
  }

  /// The block-screen icon: the mark on its disk, the same for every level. In the Screen Time build
  /// (`UNGOON_FAMILY_CONTROLS`, where Extensions/Shared is compiled into the app) this is the real
  /// `BrandMarkRenderer` bitmap the block screen gets; in the Simulator build it is the same geometry drawn with
  /// `BrandMarkShape`.
  struct ShieldMarkView: View {
    let style: ShieldStyleSpec
    var size: CGFloat = 64

    var body: some View {
      mark
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var mark: some View {
      #if UNGOON_FAMILY_CONTROLS
        Image(uiImage: BrandMarkRenderer.image(for: style))
          .resizable()
          .interpolation(.high)
      #else
        let frame = BrandMarkGeometry.markFrame(iconSide: Double(size))
        ZStack {
          Circle().fill(Color(style.palette.markDisk))
          BrandMarkShape()
            .fill(Color(style.palette.markRing))
            .frame(width: CGFloat(frame.side), height: CGFloat(frame.side))
        }
      #endif
    }
  }

  /// One block screen, filled like the extension fills it.
  struct ShieldPreview: View {
    let content: ShieldPreviewContent

    var body: some View {
      let palette = content.style.palette
      VStack(spacing: Spacing.m) {
        Spacer(minLength: Spacing.xl)
        ShieldMarkView(style: content.style)
        VStack(spacing: Spacing.xs) {
          Text(verbatim: content.title)
            .font(.title3.bold())
            .foregroundStyle(Color(palette.title))
            .fixedSize(horizontal: false, vertical: true)
          Text(verbatim: content.subtitle)
            .font(.subheadline)
            .foregroundStyle(Color(palette.subtitle))
            .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        // The words get their room before the two Spacers: at AX5 the subtitle was cut short while
        // the Spacers held empty space. No ScrollView: the real block screen does not scroll either.
        .layoutPriority(1)
        Spacer()
        VStack(spacing: Spacing.s) {
          Text(verbatim: content.primaryLabel)
            .font(.headline)
            .foregroundStyle(Color(palette.buttonLabel))
            .padding(.vertical, Spacing.s)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(
              Color(palette.button),
              in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
          // iOS draws the second button as a dark grey pill, not as a text link (device, iOS 27.2.1).
          Text(verbatim: content.secondaryLabel)
            .font(.headline)
            .foregroundStyle(Color(palette.secondaryLabel))
            .padding(.vertical, Spacing.s)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(
              Color(ShieldPreviewContent.secondaryPill),
              in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
        }
      }
      .padding(Spacing.l)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      // A preview of a fixed, non-scrolling screen: capped at AX2 so the title, subtitle and both buttons all fit
      // (at AX5 one of them was cut). Debug only (Settings › Debug); the real block screen is drawn by the system.
      .dynamicTypeSize(...DynamicTypeSize.accessibility2)
      .background { ShieldPreviewBackground(palette: palette) }
      .accessibilityElement(children: .combine)
    }
  }

  /// The blur over a stand-in for the blocked app, then the opaque surface (Hearth, B, C; not Plain).
  private struct ShieldPreviewBackground: View {
    let palette: ShieldPalette

    var body: some View {
      ZStack {
        // Stand-in for the blocked app's content behind the blur.
        LinearGradient(
          colors: [.orange, .pink, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing)
        switch palette.blur {
        case .systemThickMaterial:
          Rectangle().fill(.thickMaterial)
        case .lightMaterial:
          Rectangle().fill(.regularMaterial).environment(\.colorScheme, .light)
        case .dark:
          Rectangle().fill(.ultraThickMaterial).environment(\.colorScheme, .dark)
        }
        if let surface = palette.surface {
          Color(surface)
        }
      }
      .ignoresSafeArea()
    }
  }

  /// Settings › Debug › "Preview block screen": S1–S3 under Hearth · B · C · Plain. Starts on the variant the debug
  /// switch holds; switching here does NOT write the App Group (only the debug row does).
  struct ShieldPreviewBoard: View {
    @State private var variant: ShieldStyleVariant
    @State private var level: Level = .nudge

    init(variant: ShieldStyleVariant) {
      _variant = State(initialValue: variant)
    }

    var body: some View {
      ShieldPreview(content: ShieldPreviewContent(level: level, variant: variant))
        .safeAreaInset(edge: .top) {
          VStack(spacing: Spacing.xs) {
            Picker(selection: $level) {
              ForEach([Level.nudge, .commit, .lockdown], id: \.self) { level in
                Text(verbatim: ShieldPreviewContent.screenID(level)).tag(level)
              }
            } label: {
              Text(verbatim: "Screen")
            }
            Picker(selection: $variant) {
              ForEach(ShieldStyleVariant.allCases, id: \.self) { variant in
                Text(verbatim: ShieldPreviewContent.variantLabel(variant)).tag(variant)
              }
            } label: {
              Text(verbatim: "Style")
            }
          }
          .pickerStyle(.segmented)
          .padding(.horizontal, Spacing.m)
          .padding(.vertical, Spacing.xs)
          .background(.bar)
        }
        .navigationTitle(Text(verbatim: "Block-screen preview"))
        .navigationBarTitleDisplayMode(.inline)
    }
  }
#endif

#if DEBUG
  #Preview("S1 · Hearth") {
    ShieldPreview(content: ShieldPreviewContent(level: .nudge, variant: .hearth))
  }
  #Preview("S1 · Hearth · phone in dark mode") {
    ShieldPreview(content: ShieldPreviewContent(level: .nudge, variant: .hearth)).preferredColorScheme(.dark)
  }
  #Preview("S1 · Plain") {
    ShieldPreview(content: ShieldPreviewContent(level: .nudge, variant: .plain))
  }
  #Preview("S1 · Plain · dark") {
    ShieldPreview(content: ShieldPreviewContent(level: .nudge, variant: .plain)).preferredColorScheme(.dark)
  }
  #Preview("S1 · B") { ShieldPreview(content: ShieldPreviewContent(level: .nudge, variant: .b)) }
  #Preview("S1 · C") { ShieldPreview(content: ShieldPreviewContent(level: .nudge, variant: .c)) }
  #Preview("S2 · Hearth") {
    ShieldPreview(content: ShieldPreviewContent(level: .commit, variant: .hearth))
  }
  #Preview("S3 · Hearth · paired") {
    ShieldPreview(content: ShieldPreviewContent(level: .lockdown, variant: .hearth))
  }
  #Preview("S3 · Hearth · solo") {
    ShieldPreview(content: ShieldPreviewContent(level: .lockdown, variant: .hearth, paired: false))
  }
  #Preview("S3 · Hearth · AX5") {
    ShieldPreview(content: ShieldPreviewContent(level: .lockdown, variant: .hearth))
      .dynamicTypeSize(.accessibility5)
  }
  #Preview("S3 · B") { ShieldPreview(content: ShieldPreviewContent(level: .lockdown, variant: .b)) }
  #Preview("S3 · C") { ShieldPreview(content: ShieldPreviewContent(level: .lockdown, variant: .c)) }
  #Preview("Mark") {
    HStack(spacing: Spacing.l) {
      ForEach(ShieldStyleVariant.allCases, id: \.self) { variant in
        ShieldMarkView(style: ShieldStyle.resolve(level: .nudge, variant: variant), size: 90)
      }
    }
    .padding()
  }
  #Preview("Board") { NavigationStack { ShieldPreviewBoard(variant: .hearth) } }
#endif
