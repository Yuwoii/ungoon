import SwiftUI
import UngoonCore

/// X3 · Urge check-out (SO-2; Round 1 Step 3 decision 1, replaces the 1–5 score). Two states on `GetHelpStore`:
///
/// - X3-Ask: "Did you get through it?", the optional "The urge now" (weaker / about the same / stronger) **above**
///   the outcome buttons Yes, I did / Not this time (an outcome saves at once), "Only you see this." and Skip;
/// - X3-Saved: "You got through N of M urges this month." (after "Not this time" first a kind line, never shame
///   copy), Done, and "Urge still strong? Get help" back to X1.
///
/// Answers stay on this phone (private journal PR-4; never sent, PR-2, D7).
struct UrgeOutcomeView: View {
  let store: GetHelpStore
  /// GetHelpView's phase header focus: "Did you get through it?" on X3-Ask, the saved line on X3-Saved.
  let headerFocus: AccessibilityFocusState<Bool>.Binding
  let close: () -> Void

  var body: some View {
    if store.phase == .saved {
      saved
    } else {
      ask
    }
  }

  // MARK: X3-Ask

  @ViewBuilder private var ask: some View {
    Text("Did you get through it?").font(.title2.bold()).accessibilityAddTraits(.isHeader)
      .accessibilityFocused(headerFocus)
      .onAppear { headerFocus.wrappedValue = true }
    // The optional feeling comes first: tapping an outcome saves at once, so a row below the outcome buttons would
    // never be reached by someone reading top to bottom (SO-2, wireframes X3-Ask).
    VStack(alignment: .leading, spacing: 8) {
      Text("The urge now (optional):").foregroundStyle(.secondaryText)
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 8) { feelingButtons }
        VStack(alignment: .leading, spacing: 8) { feelingButtons }
      }
    }
    PrimaryButton(title: String(localized: "Yes, I did")) {
      store.answer(outcome: .gotThrough)
    }
    .accessibilityLabel(Text("Yes, I did. I got through the urge."))
    SecondaryButton(title: String(localized: "Not this time")) {
      store.answer(outcome: .notThisTime)
    }
    Text("Only you see this.").foregroundStyle(.secondaryText)
    Button(action: store.skip) {
      Text("Skip").frame(maxWidth: .infinity, minHeight: 44)
    }
  }

  @ViewBuilder private var feelingButtons: some View {
    ForEach(UrgeFeeling.allCases, id: \.self) { feeling in
      let isSelected = store.feeling == feeling
      // Text is always the primary label colour (grey on grey was about 3:1). Selected: a checkmark, semibold text
      // and the accent fill (grey fill otherwise), so the choice does not rely on colour alone (WCAG 1.4.1); VoiceOver
      // gets `.isSelected`.
      Button {
        store.setFeeling(feeling)
      } label: {
        HStack(spacing: 4) {
          if isSelected {
            Image(systemName: "checkmark").accessibilityHidden(true)
          }
          Text(Self.title(feeling))
        }
        .frame(minHeight: 44)
        .foregroundStyle(Color.hearthText)
        .fontWeight(isSelected ? .semibold : .regular)
      }
      .buttonStyle(.bordered)
      .tint(isSelected ? Color.brand(.brandPrimary) : Color.secondaryText)
      .accessibilityLabel(Text("The urge now: \(Self.title(feeling)), optional"))
      // Voice Control matches what is shown ("Tap weaker"), WCAG 2.5.3.
      .accessibilityInputLabels([Text(Self.title(feeling))])
      .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
  }

  private static func title(_ feeling: UrgeFeeling) -> String {
    switch feeling {
    case .weaker: String(localized: "weaker")
    case .same: String(localized: "about the same")
    case .stronger: String(localized: "stronger")
    }
  }

  // MARK: X3-Saved

  @ViewBuilder private var saved: some View {
    if let comfort = store.savedComfort {
      VStack(alignment: .leading, spacing: 8) {
        Text(comfort).font(.title3)
        Text(store.savedLine).foregroundStyle(.secondaryText)
      }
      .accessibilityElement(children: .combine)
      .accessibilityFocused(headerFocus)
      .onAppear { headerFocus.wrappedValue = true }
    } else {
      StatusBanner(kind: .success, title: store.savedLine, focus: headerFocus)
    }
    PrimaryButton(title: String(localized: "Done"), action: close)
    SecondaryButton(
      title: String(localized: "Urge still strong? Get help"), action: store.stillStrong)
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("X3-Ask") { GetHelpView(store: PreviewData.helpStore(.protected, phase: .outcome)) }
  #Preview("X3-Ask-FeelingPicked") {
    let store = PreviewData.helpStore(.protected, phase: .outcome)
    store.setFeeling(.weaker)
    return GetHelpView(store: store)
  }
  #Preview("X3-Saved") { GetHelpView(store: PreviewData.helpStore(.urgesSaved, phase: .saved)) }
  #Preview("X3-Saved-NotThisTime") {
    let store = PreviewData.helpStore(.urgesSaved, phase: .outcome)
    store.answer(outcome: .notThisTime)
    return GetHelpView(store: store)
  }
  #Preview("X3-Saved-Skipped") {
    let store = PreviewData.helpStore(.protected, phase: .outcome)
    store.skip()
    return GetHelpView(store: store)
  }
#endif
