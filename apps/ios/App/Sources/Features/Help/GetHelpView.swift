import SwiftUI
import UngoonCore

/// True inside X1 · Get help's own navigation (M2 / M7 pushed from block 0): their GetHelpButton is hidden there,
/// because X1 is one "Back" away and a second help cover must not stack on the first. Spelled out instead of `@Entry`:
/// the app target defaults to MainActor isolation, and an explicitly `nonisolated` key compiles whatever the
/// toolchain makes of the macro's generated key.
nonisolated struct IsInsideGetHelpKey: EnvironmentKey {
  static let defaultValue = false
}

extension EnvironmentValues {
  var isInsideGetHelp: Bool {
    get { self[IsInsideGetHelpKey.self] }
    set { self[IsInsideGetHelpKey.self] = newValue }
  }
}

/// X1 · Get help, the **one** help screen for every entry (SO-1 … SO-5; full-screen cover from the root, T6 presents
/// its own). Title "Get help", one purpose line, then four blocks (wireframes X1, Round 1 Step 3):
///
/// - block 0: the context card, only from a block screen (`X1-Shield-*`) or M7 ("Lower the level");
/// - block 1: "Get through the urge · 10 min" → X2 (`UrgeGuideView`) and X3 (`UrgeOutcomeView`), in place;
/// - block 2: "Remember why" → X4 (pushed);
/// - block 3: "Reach someone": "Message {partner}" with its disclosure (→ X5 `PartnerMessageView`, in place) or
///   "Add a partner", then a `HelplineRow` for every catalog line in context order, then the emergency footer.
///
/// Works offline; only the partner message needs the network. Nothing about this screen leaves the phone (PR-2).
struct GetHelpView: View {
  @State private var store: GetHelpStore
  @State private var helplines: HelplinesStore
  /// Each phase's header (X1 purpose line, X2 countdown, X3 question / saved line, X5 result) takes VoiceOver focus
  /// when it appears: the phases swap in place, so the button just tapped is gone and focus would be lost.
  @AccessibilityFocusState private var phaseHeaderFocused: Bool
  /// Block 2's thumbnail (72 pt at the default size), follows Dynamic Type.
  @ScaledMetric(relativeTo: .body) private var whyThumbnailSize: CGFloat = 72
  @Environment(\.dismiss) private var dismiss
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  /// The phone's light/dark setting, read by the presenter **outside** this cover and passed in. This view never reads
  /// `\.colorScheme` about itself: it overrides that value (X2 forces dark), so its own reading would be the stale
  /// override, not the phone (`UrgeGuideAppearance.isDark`).
  private let phoneColorScheme: ColorScheme

  /// `helplines` nil = the bundled catalog, ordered for this entry (previews pass a missing file to show the
  /// fail-closed state). `phoneColorScheme`: the presenter's `@Environment(\.colorScheme)` (RootView, T6).
  init(store: GetHelpStore, phoneColorScheme: ColorScheme = .light, helplines: HelplinesStore? = nil) {
    _store = State(initialValue: store)
    _helplines = State(initialValue: helplines ?? store.makeHelplinesStore())
    self.phoneColorScheme = phoneColorScheme
  }

  /// Always an explicit value, never nil: X2 → dark, every other phase → the phone's setting as passed in.
  private var coverColorScheme: ColorScheme {
    UrgeGuideAppearance.isDark(isGuide: store.phase == .guide, phoneIsDark: phoneColorScheme == .dark)
      ? .dark : .light
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          switch store.phase {
          case .hub: hub
          case .guide: UrgeGuideView(store: store, headerFocus: $phaseHeaderFocused)
          case .outcome, .saved:
            UrgeOutcomeView(store: store, headerFocus: $phaseHeaderFocused, close: close)
          case .ping:
            PartnerMessageView(store: store, headerFocus: $phaseHeaderFocused, close: close)
          }
        }
        .padding()
      }
      .hearthGround()
      // A stale guide or X3-Ask dropped by the model under this screen (a foreground long after) goes back to X1.
      .onChange(of: store.app.sosTimerStart) { _, _ in store.urgeStateChanged() }
      .onChange(of: store.app.urgeOutcomePendingSince) { _, _ in store.urgeStateChanged() }
      .navigationTitle(Text("Get help"))
      // At accessibility sizes the large title grows under the round close button: the bar's own (capped) title.
      .navigationBarTitleDisplayMode(dynamicTypeSize.isAccessibilitySize ? .inline : .automatic)
      .toolbar {
        if store.showsCloseButton {
          ToolbarItem(placement: .cancellationAction) {
            Button {
              if store.phase == .guide {
                store.stop()
              } else {
                close()
              }
            } label: {
              Image(systemName: "xmark")
            }
            .accessibilityLabel(Text(store.closeButtonLabel))
          }
        }
      }
      .navigationDestination(item: $store.destination) { destination in
        switch destination {
        case .nudgePause(let handoff):
          NudgePauseView(store: NudgePauseStore(app: store.app, handoff: handoff))
        case .commitWait(let handoff):
          CommitReasonView(store: CommitReasonStore(app: store.app, handoff: handoff))
        case .module(let slot):
          M2ModuleDetailView(store: ModuleDetailStore(app: store.app, slot: slot))
        case .why:
          X4WhyView(store: store.makePushedWhyStore())
        case .unlockRequest(let slot):
          UnlockRequestView(store: UnlockRequestStore(app: store.app, slot: slot))
        case .unlockStatus(let slot):
          UnlockStatusView(store: UnlockStatusStore(app: store.app, slot: slot))
        }
      }
    }
    // Block 2's thumbnail → X4-Viewer (Step 6); the viewer carries its own privacy blur. Its video waits for ▶.
    .fullScreenCover(item: Bindable(store.why).viewer, onDismiss: store.why.closeViewer) { _ in
      WhyMediaViewer(store: store.why).holdsPartnerConsent()
    }
    // X2 is always the Hearth dark set (§2.2): the dark ground #1E1916 (`surface.base` dark), Cocoa cards, Oat
    // text, a light-sage breathing circle, in both phone settings; the hub, X3 and X5 keep the phone's setting. The
    // environment line switches SwiftUI's colours at once; `.preferredColorScheme` (below) moves the cover's UIKit
    // traits, so the status bar and the nav bar follow. Both always get an **explicit** value (`coverColorScheme`):
    // withdrawing the preference with nil is an unreliable reset in SwiftUI (the cover could stay dark after X2), and
    // the phone's scheme comes from the presenter, because this view's own `\.colorScheme` is the overridden one.
    // Both presenters (RootView and T6) use `.fullScreenCover`. Mac walk: Step 5 hand-off, light-mode phone, X2 → X3
    // → hub → close to Home.
    .environment(\.colorScheme, coverColorScheme)
    .hearthTypography()
    .environment(\.isInsideGetHelp, true)
    // §10: a full-screen cover is outside RootView's shield; X1 shows the why, Commit reasons and urge answers.
    .privateContentShield()
    .preferredColorScheme(coverColorScheme)
  }

  private func close() {
    store.close()
    dismiss()
  }

  // MARK: X1

  @ViewBuilder private var hub: some View {
    // At accessibility sizes the purpose line alone fills the first screen, so the context card (what the user came
    // for from a block screen) goes first there.
    let cardFirst = dynamicTypeSize.isAccessibilitySize && store.cardTitle != nil
    if cardFirst { liveContextCard }
    Text(
      "A strong urge feels urgent, but it rises and falls. Pick one thing below. You can close this any time."
    )
    .foregroundStyle(.secondaryText)
    .fixedSize(horizontal: false, vertical: true)
    .accessibilityFocused($phaseHeaderFocused)
    .onAppear { phaseHeaderFocused = true }
    if !cardFirst, store.cardTitle != nil { liveContextCard }
    urgeBlock
    whyBlock
    reachSomeoneBlock
  }

  // MARK: Block 0

  /// The card follows the clock: when the open it shows ends while X1 stays on screen, it is drawn again (it kept
  /// saying "Gaming is open until 21:24" after 21:24). The store waits and bumps observed state.
  private var liveContextCard: some View {
    contextCard.task(id: store.cardChangesAt) { await store.followCardClock() }
  }

  @ViewBuilder private var contextCard: some View {
    VStack(alignment: .leading, spacing: 12) {
      // Two elements: the title is the header, the detail plain text (combined, the header's label held both).
      VStack(alignment: .leading, spacing: 4) {
        if let title = store.cardTitle {
          Text(title)
            .font(.title2.bold())
            .accessibilityAddTraits(.isHeader)
        }
        if let detail = store.cardDetail {
          Text(detail).foregroundStyle(.secondaryText)
        }
      }
      if let title = store.cardActionTitle {
        PrimaryButton(
          title: title, isEnabled: store.isCardActionEnabled, isLoading: store.isOpeningToo,
          action: store.performCardAction)
      }
      if let ask = store.secondaryAskTitle {
        // X1-Shield-Commit with today's allowance used and a partner (FL table row 8).
        SecondaryButton(title: ask, action: store.askPartner)
      }
      if let ask = store.gateAskTitle {
        // M7 with a partner: "Ask {partner}" closes Get help and M7 sends the request (LV-11).
        SecondaryButton(title: ask, action: store.askPartnerFromGate)
      }
      if let error = store.openTooErrorText {
        StatusBanner(kind: .error, title: error)
      }
      if let note = store.cardNote {
        Text(note).font(.footnote).foregroundStyle(.secondaryText)
      }
    }
    .hearthCard()
  }

  // MARK: Block 1

  @ViewBuilder private var urgeBlock: some View {
    VStack(alignment: .leading, spacing: 8) {
      PrimaryButton(
        title: String(localized: "Get through the urge · 10 min"), action: store.startGuide)
      Text(
        "Breathe along while the urge rises and falls. You don't have to fight it, just don't act on it yet."
      )
      .font(.subheadline)
      .foregroundStyle(.secondaryText)
      .fixedSize(horizontal: false, vertical: true)
    }
  }

  // MARK: Block 2

  @ViewBuilder private var whyBlock: some View {
    VStack(alignment: .leading, spacing: 8) {
      BlockHeader(title: String(localized: "Remember why"))
      NavigationLink {
        X4WhyView(store: store.makePushedWhyStore())
      } label: {
        HStack(spacing: 8) {
          if let why = store.whyPreview {
            Text(verbatim: Fmt.quoted(why))
              .font(.body.italic())
              .foregroundStyle(Color.bodyText)
              .lineLimit(3)
              .multilineTextAlignment(.leading)
          } else {
            Text("Write your why").foregroundStyle(Color.bodyText)
          }
          Spacer(minLength: 0)
          Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondaryText)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityHint(Text("Opens your why. Never uploaded."))
      if let ref = store.whyThumbnail {
        whyThumbnail(ref)
      }
    }
  }

  /// The **one** thumbnail (the module's own media first, else the general why's; Step 6): a still, never playing
  /// here; tap → X4-Viewer on that item.
  private func whyThumbnail(_ ref: WhyMediaRef) -> some View {
    Button(action: store.openWhyThumbnail) {
      HStack(spacing: 8) {
        WhyMediaThumbnail(store: store.why, ref: ref)
          .frame(width: whyThumbnailSize, height: whyThumbnailSize)
        Spacer(minLength: 0)
        Image(systemName: "chevron.right")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(.secondaryText)
          .accessibilityHidden(true)
      }
      .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: store.whyThumbnailLabel ?? ""))
    .accessibilityHint(Text("Opens it full screen."))
    .accessibilityAddTraits(.isButton)
  }

  // MARK: Block 3

  @ViewBuilder private var reachSomeoneBlock: some View {
    VStack(alignment: .leading, spacing: 12) {
      BlockHeader(title: String(localized: "Reach someone"))
      if store.canPing {
        SecondaryButton(title: store.messageTitle, isEnabled: !store.isPinging) {
          Task { await store.ping() }
        }
        Text(store.messageDisclosure)
          .font(.footnote)
          .foregroundStyle(.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
      } else {
        Button {
          store.addPartner()
          dismiss()
        } label: {
          HStack(spacing: 8) {
            // The same look as "Write your why" above: primary text, grey chevron.
            Text("Add a partner").foregroundStyle(Color.bodyText)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
              .font(.footnote.weight(.semibold))
              .foregroundStyle(.secondaryText)
              .accessibilityHidden(true)
          }
          .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
      // Always shown, for every origin and every module (#13); context order (SO-5).
      HelplinesBlock(store: helplines)
    }
  }
}

/// A block's small header ("Remember why", "Reach someone"): Footnote 13 in quiet text, sentence case, never upper
/// case (Wireframes §2.2 Type).
private struct BlockHeader: View {
  let title: String

  var body: some View {
    Text(title)
      .font(.hearthFootnote.weight(.semibold))
      .foregroundStyle(.secondaryText)
      .padding(.top, 8)
      .accessibilityAddTraits(.isHeader)
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  /// Previews only: hands the canvas's own light/dark setting in as the phone's, as RootView does in the app.
  /// GetHelpView never reads `\.colorScheme` itself, so without this every dark render showed the light set.
  /// Previews that pass `phoneColorScheme` themselves force a scheme on purpose and do not use it.
  private struct GetHelpPreview: View {
    let store: GetHelpStore
    var helplines: HelplinesStore?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
      GetHelpView(store: store, phoneColorScheme: colorScheme, helplines: helplines)
    }
  }

  #Preview("X1-Shield-Nudge") {
    GetHelpPreview(store: PreviewData.getHelpStore(.protected, slot: .social))
  }
  #Preview("X1-Shield-CapReached") {
    GetHelpPreview(store: PreviewData.getHelpStore(.protected, slot: .social, capReached: true))
  }
  #Preview("X1-Shield-Commit") {
    GetHelpPreview(store: PreviewData.getHelpStore(.protected, slot: .gaming))
  }
  #Preview("X1-Shield-Lockdown-Paired") {
    GetHelpPreview(store: PreviewData.getHelpStore(.protected, slot: .porn))
  }
  #Preview("X1-Shield-Lockdown-Solo") {
    GetHelpPreview(store: PreviewData.getHelpStore(.unpairedCard, slot: .porn))
  }
  #Preview("X1-Shield-LockActive") {
    GetHelpPreview(store: PreviewData.getHelpStore(.unpairedCard, slot: .gambling))
  }
  #Preview("X1-Shield-Open") {
    GetHelpPreview(store: PreviewData.getHelpStore(.socialOff, slot: .social))
  }
  #Preview("X1-Shield-OpenToo") {
    GetHelpPreview(store: PreviewData.getHelpStore(.protected, slot: .social, openToo: true))
  }
  #Preview("X1-Shield-Generic") {
    GetHelpPreview(store: PreviewData.getHelpStore(.protected, slot: nil))
  }
  #Preview("X1-Home-Paired") { GetHelpPreview(store: PreviewData.helpStore(.protected)) }
  #Preview("X1-Home-Solo") { GetHelpPreview(store: PreviewData.helpStore(.soloSocial)) }
  #Preview("X1-Home-Paired · Gambling M2") {
    GetHelpPreview(store: PreviewData.helpStore(.protected, origin: .module(.gambling)))
  }
  #Preview("X1-Home-Paired · from M7") {
    GetHelpPreview(store: PreviewData.helpStore(.protected, origin: .weakeningGate(.porn)))
  }
  #Preview("X1-Home-Solo · from M7, lock active") {
    GetHelpPreview(store: PreviewData.helpStore(.unpairedCard, origin: .weakeningGate(.gambling)))
  }
  #Preview("X1-Home · why filled") {
    GetHelpPreview(store: PreviewData.helpStore(.whyFilled))
  }
  #Preview("X1-Home-Paired · why thumbnail") {
    GetHelpPreview(store: PreviewData.helpStore(.whyMedia))
  }
  #Preview("X1-Home-Paired · why thumbnail, AX5") {
    GetHelpPreview(store: PreviewData.helpStore(.whyMedia))
      .dynamicTypeSize(.accessibility5)
  }
  #Preview("X1-Home-Paired · why thumbnail, dark") {
    GetHelpView(store: PreviewData.helpStore(.whyMedia), phoneColorScheme: .dark)
  }
  #Preview("X1-Shield-LockActive · Gambling, own why photo") {
    GetHelpPreview(store: PreviewData.getHelpStore(.whyMedia, slot: .gambling))
  }
  #Preview("X1 · why viewer from the thumbnail") {
    let store = PreviewData.helpStore(.whyMedia)
    let _ = store.openWhyThumbnail()
    WhyMediaViewer(store: store.why)
  }
  #Preview("X1-Home-Paired · AX5") {
    GetHelpPreview(store: PreviewData.helpStore(.protected))
      .dynamicTypeSize(.accessibility5)
  }
  #Preview("X1-Home-Paired · dark") {
    GetHelpView(store: PreviewData.helpStore(.protected), phoneColorScheme: .dark)
  }
  #Preview("X1-Home-Paired · Increase Contrast") {
    GetHelpPreview(store: PreviewData.helpStore(.protected))
      .environment(\._colorSchemeContrast, .increased)
  }
  #Preview("X1-Home-Paired · dark, Increase Contrast") {
    GetHelpView(store: PreviewData.helpStore(.protected), phoneColorScheme: .dark)
      .environment(\._colorSchemeContrast, .increased)
  }
  #Preview("X1-Helplines-Unavailable") {
    let store = PreviewData.helpStore(.protected)
    GetHelpPreview(
      store: store, helplines: HelplinesStore(links: store.app.env.links, data: nil))
  }
  #Preview("X1-Helplines-CannotCall") {
    let store = PreviewData.helpStore(.protected)
    let lines = store.makeHelplinesStore()
    GetHelpPreview(
      store: store,
      helplines: HelplinesStore(
        links: store.app.env.links, notice: lines.helplines.first.map { .cannotCall($0) }))
  }
#endif
