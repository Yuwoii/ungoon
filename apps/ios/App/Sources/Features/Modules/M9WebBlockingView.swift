import SwiftUI
import UngoonCore

/// M9 · Web blocking (WB-1 … WB-5; wireframes M9, Improvement Round 1 Step 4). Pushed from M2's "Web blocking" row.
/// Every state comes from `WebBlockingStore.variant`: M9-Default (Porn, Gambling, Custom), M9-ListCapped,
/// M9-InvalidDomain, M9-OwnSitesFull, M9-NoAccess. The view decides nothing: adding applies at once, removing a site
/// or turning a filter off opens M7 through the store (LV-9, LV-10).
///
/// Step 7 (plan 09 §6.4): the "Safari list" row with its limits block (`SafariListSection`), and own sites past the
/// first 10, each marked with where it is blocked.
///
/// A blocked website shows Safari's own page, not a {{APP}} block screen (S4-Filter), so nothing here promises
/// "Get help" for websites. Own sites are shown only in this on-device UI (D7, WB-4).
struct M9WebBlockingView: View {
  @State private var store: WebBlockingStore
  @FocusState private var isFieldFocused: Bool
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  init(store: WebBlockingStore) {
    _store = State(initialValue: store)
  }

  /// The add row's scroll anchor.
  private static let addRowID = "m9.addField"

  var body: some View {
    ScrollViewReader { proxy in
      list
        // With the keyboard up, a new row pushed the still-focused field and "Add" under the keyboard and the list
        // did not follow: the next site was typed blind. Also on focus, when the field starts below the keyboard.
        .onChange(of: store.ownSites.count) { _, _ in
          if isFieldFocused { showAddRow(proxy) }
        }
        .onChange(of: isFieldFocused) { _, focused in
          if focused { showAddRow(proxy) }
        }
    }
  }

  /// After the list has laid out the new row (and the keyboard inset), so the target is the row's new place.
  private func showAddRow(_ proxy: ScrollViewProxy) {
    Task {
      try? await Task.sleep(for: .milliseconds(350))
      withAnimation(reduceMotion ? nil : .default) {
        proxy.scrollTo(Self.addRowID, anchor: .center)
      }
    }
  }

  private var list: some View {
    List {
      Group {
        if store.variant == .noAccess {
          noAccessSection
        } else {
          if store.showsFilterToggle {
            filterSection
          }
          SafariListSection(store: store.safari)
          ownSitesSection
          Section {
            Text(store.footer)
              .font(.footnote)
              .foregroundStyle(.secondaryText)
          }
        }
      }
      .hearthRows()
    }
    .hearthGround()
    .navigationTitle(Text("Web blocking"))
    .navigationBarTitleDisplayMode(.inline)
    // The Safari list's setup sheet, its first read and the read after the return from Settings.
    .safariListFlow(store.safari)
    .sheet(item: $store.sheet) { sheet in
      Group {
        switch sheet {
        case .access:
          ScreenTimeAccessGateView(gate: store.gate)
        case .gate(let gate):
          M7WeakeningGateView(store: gate)
        }
      }
      .holdsPartnerConsent()
    }
    // InlineError (wireframes §4): the error line under the field is announced, not only drawn. The full-list banner
    // (StatusBanner) announces itself.
    .onChange(of: store.addError) { _, error in
      guard let error, error != .full, let text = store.addErrorText else { return }
      AccessibilityNotification.Announcement(text).post()
    }
  }

  // MARK: Filter (Porn: Apple's adult filter, WB-1 · Gambling: the bundled list, WB-2, WB-3)

  private var filterSection: some View {
    Section {
      SwitchRow(isOn: filterBinding, accessibilityLabel: Text(filterTitle)) {
        Text(filterTitle)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(minHeight: 44)
      Text(store.filterDetail)
        .font(.subheadline)
        .foregroundStyle(.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
      // M9-ListCapped: why only the top 40 of the bundled list are applied.
      if let note = store.listCappedNote {
        StatusBanner(kind: .warning, title: note)
      }
    }
  }

  /// "Swiss gambling sites + top foreign casinos" (+ " · Top 40" when capped) or "Apple adult filter": a neutral
  /// name, since VoiceOver reads it with the switch's on/off value.
  private var filterTitle: String {
    guard let capped = store.listCappedTitle else { return store.filterTitle }
    return "\(store.filterTitle) · \(capped)"
  }

  /// On applies at once; off asks the store, which opens M7, so the switch snaps back until the gate allows it.
  private var filterBinding: Binding<Bool> {
    Binding(
      get: { store.isFilterOn },
      set: { on in Task { await store.setFilter(on) } })
  }

  // MARK: Your own sites (WB-4)

  private var ownSitesSection: some View {
    Section {
      ForEach(store.ownSites, id: \.self) { domain in
        ownSiteRow(domain)
      }
      addField
      if store.variant == .ownSitesFull, let full = store.addErrorText {
        // M9-OwnSitesFull: the add field is off; removing one goes through M7 first.
        StatusBanner(kind: .warning, title: full)
      } else if let error = store.addErrorText {
        // Primary text with a red symbol: plain `.red` footnote text is about 3.5:1 on the grouped background, below
        // the 4.5:1 rule; the symbol is decorative (3:1 is enough for it) and the text is announced by `onChange`.
        Label {
          Text(error)
            .foregroundStyle(.primary)
            .fixedSize(horizontal: false, vertical: true)
        } icon: {
          Image(systemName: "xmark.octagon.fill")
            .foregroundStyle(Color.errorText)
            .accessibilityHidden(true)
        }
        .font(.footnote)
      }
      // M9-InvalidDomain: "Use example.com" fills the field with the site read from the text.
      if let suggestion = store.suggestionButtonTitle {
        Button {
          store.useSuggestion()
          isFieldFocused = true
        } label: {
          Text(suggestion).tapTarget(alignment: .leading)
        }
        .buttonStyle(.bordered)
      }
      // Step 7: the rules refused the removal of a Safari-only site; and Safari-only sites while the list is off.
      if let notice = store.removeNotice {
        StatusBanner(kind: .info, title: notice)
      }
      if let warning = store.safariOnlyWarning {
        StatusBanner(kind: .warning, title: warning)
      }
    } header: {
      ReflowRow {
        Text(store.ownSitesTitle)
      } trailing: {
        Text(store.ownSitesCount).monospacedDigit()
      }
      // Explicit: the system's header grey is 3.3:1 on the grouped background (as every header and footer here).
      .foregroundStyle(.secondaryText)
      .accessibilityElement(children: .combine)
    } footer: {
      // Step 7: which sites Screen Time blocks everywhere and which only Safari does.
      Text(store.ownSitesRule)
        .font(.footnote)
        .foregroundStyle(.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  private func ownSiteRow(_ domain: String) -> some View {
    HStack(spacing: 12) {
      // A domain is never hyphenated or broken inside a label ("shop-exa / mple.com" read as another site at the
      // largest text sizes): it may break only after a dot (`unhyphenated`), on at most one line per label. A label
      // too wide for its line would need an extra line, so the text shrinks instead of breaking inside it. Long
      // domains fill each line ("shop-example.verylongsubdomain. / co.uk"), not one label per line.
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: store.unhyphenated(domain))
          .lineLimit(store.labelCount(domain))
          .minimumScaleFactor(0.5)
          .accessibilityLabel(Text(verbatim: domain))
        // Step 7: "Every browser and app" (one of the first 10, Screen Time) or "Safari only".
        Text(store.coverage(domain))
          .font(.caption)
          .foregroundStyle(.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
      Button {
        Task { await store.removeSite(domain) }
      } label: {
        // Quiet `secondaryText` (5.9:1 light, 8.3:1 dark on the card), not red: removing a site is a weakening that
        // goes to M7, not a fault (§2.2 "red only for faults").
        Image(systemName: "minus.circle.fill")
          .foregroundStyle(Color.secondaryText)
          .tapTarget()
      }
      .buttonStyle(.borderless)
      // wireframes M9 VoiceOver: "(−)" reads "Remove example.com".
      .accessibilityLabel(Text(store.removeLabel(domain)))
      .accessibilityHint(
        Text("Goes through the same check as other changes that make it less strict."))
    }
    // No `.destructive` role: removing is a weakening that goes to M7 first, so the row must not animate away.
    .swipeActions(edge: .trailing) {
      Button {
        Task { await store.removeSite(domain) }
      } label: {
        Label {
          Text(store.removeLabel(domain))
        } icon: {
          Image(systemName: "minus.circle")
        }
      }
      // A removal: the fault red (`status.fault`), never a brand colour.
      .tint(StatusTone.fault.color)
    }
  }

  /// One `TextField` for the whole life of the row. `ReflowRow` (`ViewThatFits`) built a second field once the typed
  /// text no longer fitted beside "Add", and that one had no focus: typing stopped at about 30 characters. The layout
  /// only follows the type size, never the text. At accessibility sizes the hint is a line above the field (it
  /// wraps there; as the field's prompt it was shrunk to fit one line) and the prompt is only the example.
  private var addField: some View {
    let isLarge = dynamicTypeSize.isAccessibilitySize
    let layout =
      isLarge
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
      : AnyLayout(HStackLayout(spacing: 8))
    return layout {
      if isLarge {
        Text(store.addPlaceholder)
          .foregroundStyle(.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityHidden(true)
      }
      TextField(
        text: $store.draft,
        // `fieldPrompt()`: the system placeholder grey was 1.7:1 on the card.
        prompt: (isLarge
          ? Text(verbatim: WebBlockingStore.exampleSite) : Text(store.addPrompt)).fieldPrompt()
      ) {
        Text(store.addPlaceholder)
      }
      .focused($isFieldFocused)
      .textInputAutocapitalization(.never)
      .autocorrectionDisabled()
      .keyboardType(.URL)
      .textContentType(.URL)
      .submitLabel(.done)
      .onSubmit { Task { await store.addSite() } }
      .disabled(!store.canAdd)
      .frame(maxWidth: .infinity, alignment: .leading)
      // The Hearth input box (as M7, S6, X4, P2/P4): without it the empty field read as caption text. The whole box
      // starts typing, not only the text line (simultaneous, so taps inside the text still place the cursor).
      .hearthField()
      .contentShape(Rectangle())
      .simultaneousGesture(TapGesture().onEnded { if store.canAdd { isFieldFocused = true } })
      // Explicit: with a prompt, the field's own label closure is not what VoiceOver reads.
      .accessibilityLabel(Text(store.addPlaceholder))
      .accessibilityValue(Text(verbatim: store.draft))
      let isAddOff = !store.canAdd || store.draft.trimmingCharacters(in: .whitespaces).isEmpty
      Button {
        Task { await store.addSite() }
      } label: {
        // Disabled: the disabled-button label of `PrimaryButton` / `SecondaryButton` (body text, which the system
        // fades on its pill: quiet text came out at 3.0:1, the system's own disabled label under 2:1).
        Text("Add")
          .foregroundStyle(isAddOff ? Color.brand(HearthPaint.disabledButtonLabel) : Color.accentColor)
          .tapTarget()
      }
      .buttonStyle(.bordered)
      .disabled(isAddOff)
      .accessibilityHint(Text("Blocks this site right away."))
    }
    // A `TextField` is no separator anchor: without this the line under the row started at "Add".
    .fullWidthListSeparator()
    .id(Self.addRowID)
  }

  // MARK: M9-NoAccess

  private var noAccessSection: some View {
    Section {
      StatusBanner(kind: store.noAccessBannerKind, title: store.noAccessMessage)
      PrimaryButton(title: store.noAccessButtonTitle) {
        Task { await store.resolveAccess() }
      }
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("M9-Default-Gambling") { PreviewData.webBlockingPreview(.defaultGambling) }
  #Preview("M9-Default-Gambling · dark") {
    PreviewData.webBlockingPreview(.defaultGambling).preferredColorScheme(.dark)
  }
  #Preview("M9-Default-Gambling · AX5") {
    PreviewData.webBlockingPreview(.defaultGambling).dynamicTypeSize(.accessibility5)
  }

  #Preview("M9-Default-Porn") { PreviewData.webBlockingPreview(.defaultPorn) }
  #Preview("M9-Default-Porn · dark") {
    PreviewData.webBlockingPreview(.defaultPorn).preferredColorScheme(.dark)
  }
  #Preview("M9-Default-Porn · AX5") {
    PreviewData.webBlockingPreview(.defaultPorn).dynamicTypeSize(.accessibility5)
  }

  #Preview("M9-Default-Custom") { PreviewData.webBlockingPreview(.defaultCustom) }
  #Preview("M9-Default-Custom · dark") {
    PreviewData.webBlockingPreview(.defaultCustom).preferredColorScheme(.dark)
  }
  #Preview("M9-Default-Custom · AX5") {
    PreviewData.webBlockingPreview(.defaultCustom).dynamicTypeSize(.accessibility5)
  }

  #Preview("M9-ListCapped") { PreviewData.webBlockingPreview(.listCapped) }
  #Preview("M9-ListCapped · dark") {
    PreviewData.webBlockingPreview(.listCapped).preferredColorScheme(.dark)
  }
  #Preview("M9-ListCapped · AX5") {
    PreviewData.webBlockingPreview(.listCapped).dynamicTypeSize(.accessibility5)
  }

  #Preview("M9-InvalidDomain") { PreviewData.webBlockingPreview(.invalidDomain) }
  #Preview("M9-InvalidDomain · dark") {
    PreviewData.webBlockingPreview(.invalidDomain).preferredColorScheme(.dark)
  }
  #Preview("M9-InvalidDomain · AX5") {
    PreviewData.webBlockingPreview(.invalidDomain).dynamicTypeSize(.accessibility5)
  }

  #Preview("M9-OwnSitesFull") { PreviewData.webBlockingPreview(.ownSitesFull) }
  #Preview("M9-OwnSitesFull · dark") {
    PreviewData.webBlockingPreview(.ownSitesFull).preferredColorScheme(.dark)
  }
  #Preview("M9-OwnSitesFull · AX5") {
    PreviewData.webBlockingPreview(.ownSitesFull).dynamicTypeSize(.accessibility5)
  }

  #Preview("M9-OwnSites-PastTen") {
    NavigationStack { M9WebBlockingView(store: PreviewData.manyOwnSitesStore()) }
  }
  #Preview("M9-OwnSites-PastTen · AX5") {
    NavigationStack { M9WebBlockingView(store: PreviewData.manyOwnSitesStore()) }
      .dynamicTypeSize(.accessibility5)
  }
  #Preview("M9-OwnSites-PastTen · Safari list off") {
    NavigationStack {
      M9WebBlockingView(store: PreviewData.manyOwnSitesStore(safari: .switchedOff))
    }
  }

  #Preview("M9-NoAccess · revoked") { PreviewData.webBlockingPreview(.noAccessRevoked) }
  #Preview("M9-NoAccess · revoked · dark") {
    PreviewData.webBlockingPreview(.noAccessRevoked).preferredColorScheme(.dark)
  }
  #Preview("M9-NoAccess · revoked · AX5") {
    PreviewData.webBlockingPreview(.noAccessRevoked).dynamicTypeSize(.accessibility5)
  }

  #Preview("M9-NoAccess · never approved") { PreviewData.webBlockingPreview(.noAccessNever) }
  #Preview("M9-NoAccess · never approved · dark") {
    PreviewData.webBlockingPreview(.noAccessNever).preferredColorScheme(.dark)
  }
  #Preview("M9-NoAccess · never approved · AX5") {
    PreviewData.webBlockingPreview(.noAccessNever).dynamicTypeSize(.accessibility5)
  }
#endif
