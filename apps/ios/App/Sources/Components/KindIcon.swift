import SwiftUI
import UngoonCore

/// KindIcon (06 Wireframes §2.1, Round 1 Step 5): the module kind's SF Symbol in `brand.primary` (Sage) on a
/// `surface.tint` (Mist) rounded tile, as on the Hearth board. Medium weight, close to the board's rounded 2 pt
/// strokes. 40 pt on M1 rows, 56 pt on the M2 header (`KindIconSize`); both grow with the text. Decorative and hidden
/// from VoiceOver: the row or header names the module. Mac build pending: written on the NUC (2026-12-06).
struct KindIcon: View {
  let kind: ModuleKind
  let size: KindIconSize
  @ScaledMetric private var side: CGFloat

  init(kind: ModuleKind, size: KindIconSize = .row) {
    self.kind = kind
    self.size = size
    _side = ScaledMetric(wrappedValue: size.side, relativeTo: size == .header ? .title : .body)
  }

  var body: some View {
    Image(systemName: ModuleText.symbol(kind))
      .font(.system(size: side / 2, weight: .medium))
      .symbolRenderingMode(.monochrome)
      .foregroundStyle(BrandColor(HearthPaint.iconTile.label))
      .frame(width: side, height: side)
      .background(
        BrandColor(HearthPaint.iconTile.fill),
        in: RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous)
      )
      .accessibilityHidden(true)
  }
}

#if DEBUG
  private struct KindIconPreviewBoard: View {
    var body: some View {
      VStack(alignment: .leading, spacing: Spacing.m) {
        HStack(spacing: Spacing.s) {
          ForEach([ModuleKind.social, .gaming, .gambling, .porn, .custom], id: \.self) { kind in
            KindIcon(kind: kind)
          }
        }
        HStack(spacing: Spacing.s) {
          ForEach([ModuleKind.social, .gaming, .gambling], id: \.self) { kind in
            KindIcon(kind: kind, size: .header)
          }
        }
      }
      .padding()
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(BrandColor(.surfaceBase))
    }
  }

  #Preview("KindIcon") { KindIconPreviewBoard() }
  #Preview("KindIcon · dark") { KindIconPreviewBoard().preferredColorScheme(.dark) }
  #Preview("KindIcon · AX5") { KindIconPreviewBoard().dynamicTypeSize(.accessibility5) }
#endif
