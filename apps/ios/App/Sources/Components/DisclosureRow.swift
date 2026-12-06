import SwiftUI

/// The one look of a row that opens another screen (M2 "Level", "Lock period", "Targets", "Web blocking"): the
/// title in the primary text colour, the value in `secondaryText`, then a grey chevron. Use it as a `Button`'s
/// label. Rows that only show a value (`LabeledContent`) have no chevron, so the chevron alone says "opens".
/// The value moves under the title when both do not fit on one line (`ReflowRow`).
struct DisclosureRow<Value: View>: View {
  let title: String
  @ViewBuilder let value: Value

  var body: some View {
    HStack(spacing: 6) {
      ReflowRow {
        Text(title).foregroundStyle(Color.hearthText).multilineTextAlignment(.leading)
      } trailing: {
        value.foregroundStyle(.secondaryText).multilineTextAlignment(.leading)
      }
      Image(systemName: "chevron.right")
        .font(.footnote.weight(.semibold))
        // The system's chevron grey. `.tertiary` inside a Button is a shade of the accent (a pale blue chevron).
        .foregroundStyle(Color(uiColor: .tertiaryLabel))
        .accessibilityHidden(true)
    }
    .frame(minHeight: 44)
    .contentShape(Rectangle())
  }
}
