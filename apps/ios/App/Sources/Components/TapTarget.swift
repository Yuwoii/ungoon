import SwiftUI

/// The project's 44 pt rule for button labels in content: `tapTarget()`.
///
/// Navigation-bar and sheet toolbar buttons are plain system `ToolbarItem` + `Button` (owner decision 2026-12-05):
/// they follow the system's styling and hit area and are not redrawn by the app.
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

/// A text field whose 44 pt row is all tappable: `.fieldTapTarget()`.
private struct FieldTapTarget: ViewModifier {
  @FocusState private var isFocused: Bool

  func body(content: Content) -> some View {
    content
      .focused($isFocused)
      .frame(minHeight: TapTarget.minimumSide)
      .contentShape(Rectangle())
      .onTapGesture { isFocused = true }
  }
}

extension View {
  /// On a one-line `TextField` (a `.roundedBorder` field is only 34 pt high): the field sits in a 44 pt row and a
  /// tap anywhere in that row starts typing.
  func fieldTapTarget() -> some View { modifier(FieldTapTarget()) }
}
