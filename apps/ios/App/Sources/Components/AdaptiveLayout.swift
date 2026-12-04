import SwiftUI

/// Shared reflow helpers (wireframes §10 "Dynamic Type up to AX5: rows wrap", NFR-8). Use these instead of a bare
/// `HStack` whenever a row holds more than one piece of text, so no screen needs its own copy of the rule.

/// Side by side while every part fits on one line; otherwise stacked, leading-aligned. Always stacked at
/// accessibility type sizes, so words are never broken to squeeze parts next to each other.
struct ReflowStack<Content: View>: View {
  var spacing: CGFloat = 8
  var stackedSpacing: CGFloat = 6
  var verticalAlignment: VerticalAlignment = .center
  @ViewBuilder let content: Content
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    if dynamicTypeSize.isAccessibilitySize {
      stacked
    } else {
      ViewThatFits(in: .horizontal) {
        HStack(alignment: verticalAlignment, spacing: spacing) { content }
        stacked
      }
    }
  }

  private var stacked: some View {
    VStack(alignment: .leading, spacing: stackedSpacing) { content }
  }
}

/// A row with a leading and a trailing part ("Level …… COMMIT"): the trailing part sits at the trailing edge while
/// both fit on one line, and moves under the leading part otherwise (and at accessibility type sizes).
struct ReflowRow<Leading: View, Trailing: View>: View {
  var spacing: CGFloat = 8
  var stackedSpacing: CGFloat = 6
  var verticalAlignment: VerticalAlignment = .center
  @ViewBuilder let leading: Leading
  @ViewBuilder let trailing: Trailing
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    Group {
      if dynamicTypeSize.isAccessibilitySize {
        stacked
      } else {
        ViewThatFits(in: .horizontal) {
          HStack(alignment: verticalAlignment, spacing: spacing) {
            leading
            Spacer(minLength: spacing)
            trailing
          }
          stacked
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var stacked: some View {
    VStack(alignment: .leading, spacing: stackedSpacing) {
      leading
      trailing
    }
  }
}

/// Content that is laid out as given while it fits the available height (so `Spacer`s keep working) and scrolls
/// when it doesn't, for example at the largest type sizes or in a half sheet.
struct FitOrScroll<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View {
    ViewThatFits(in: .vertical) {
      content
      ScrollView { content }
    }
  }
}

extension View {
  /// Full-width list separator. A trailing `Label` otherwise moves the separator's start to its own title.
  func fullWidthListSeparator() -> some View {
    alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
  }
}
