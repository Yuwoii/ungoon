import SwiftUI

/// The project's 44 pt rule in one place: `tapTarget()` for a button label in content, `TapTargetToolbarItem`
/// for a button in a navigation bar or sheet toolbar.
enum TapTarget {
  static let minimumSide: CGFloat = 44
}

extension View {
  /// On a button's **label**: at least 44 × 44 pt, all of it tappable and reported to assistive technology
  /// (without the content shape a text button reports only its glyphs, 20 pt high).
  func tapTarget(alignment: Alignment = .center) -> some View {
    frame(minWidth: TapTarget.minimumSide, minHeight: TapTarget.minimumSide, alignment: alignment)
      .contentShape(Rectangle())
  }
}

/// Navigation-bar and sheet toolbar buttons with a real 44 pt target.
///
/// Why this exists (measured on iOS 26.3, 2026-12-04): a system toolbar button draws a 44 pt glass capsule, but
/// its tappable area is only the 36 pt label host inside it. A `frame(minHeight: 44)` on the label or the button
/// changes the frame VoiceOver reports, not the area that takes the touch. Only an item that opts out of the
/// bar's shared glass background is laid out at its own height, so the item draws the same glass itself.
///
/// Use `TapTargetToolbarItem` instead of `ToolbarItem` for every bar button and menu; the system bar stays.
struct TapTargetToolbarItem<Content: View>: ToolbarContent {
  /// Where the item sits. The confirming action (Done, Save) is the tinted one, as in the system bar.
  enum Slot {
    case cancellation, confirmation, primary

    var placement: ToolbarItemPlacement {
      switch self {
      case .cancellation: .cancellationAction
      case .confirmation: .confirmationAction
      case .primary: .primaryAction
      }
    }
  }

  let slot: Slot
  @ViewBuilder let content: Content

  init(_ slot: Slot, @ViewBuilder content: () -> Content) {
    self.slot = slot
    self.content = content()
  }

  var body: some ToolbarContent {
    ToolbarItem(placement: slot.placement) {
      content
        .menuStyle(.button)
        .buttonStyle(ToolbarTapTargetStyle(isProminent: slot == .confirmation))
    }
    .sharedBackgroundVisibility(.hidden)
  }
}

/// The look of a system bar button (glass capsule, tinted for the confirming action) on a label that is at least
/// 44 × 44 pt, all of it tappable.
struct ToolbarTapTargetStyle: ButtonStyle {
  var isProminent = false
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(isProminent ? .body.weight(.semibold) : .body.weight(.medium))
      .foregroundStyle(foreground)
      .lineLimit(1)
      // Like the system bar: its buttons stop growing with Dynamic Type so the bar keeps its height.
      .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
      .padding(.horizontal, 12)
      .frame(minWidth: TapTarget.minimumSide, minHeight: TapTarget.minimumSide)
      // The bar offers a text item less than it needs; without this the label is cut to the 44 pt minimum.
      .fixedSize()
      .contentShape(Capsule())
      .glassEffect(glass, in: .capsule)
  }

  private var foreground: AnyShapeStyle {
    if !isEnabled { return AnyShapeStyle(.tertiary) }
    return isProminent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary)
  }

  private var glass: Glass {
    guard isEnabled else { return .regular }
    return isProminent ? .regular.tint(.accentColor).interactive() : .regular.interactive()
  }
}
