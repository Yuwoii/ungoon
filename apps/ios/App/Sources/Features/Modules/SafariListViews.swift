import SwiftUI
import UngoonCore

/// M9 · the "Safari list" sections (plan 09 §6.4): one status row with its one button, then the limits block with
/// the list's version and date. Every word and state comes from `SafariListStore`; the view decides nothing.
struct SafariListSection: View {
  let store: SafariListStore

  var body: some View {
    Section {
      SafariListStatusRow(store: store)
      if let detail = store.detail {
        Text(detail)
          .font(.subheadline)
          .foregroundStyle(.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
      }
      if let busy = store.busyText {
        LoadingRow(verb: busy)
      } else if let title = store.testResultTitle {
        // StatusBanner announces itself, so the result is spoken as well as shown.
        StatusBanner(kind: store.testResultKind, title: title, message: store.testResultMessage)
      }
      if let notice = store.noticeText {
        StatusBanner(kind: .info, title: notice)
      }
      if let title = store.actionTitle {
        actionButton(title)
      }
      if let title = store.extensionSettingsTitle {
        SecondaryButton(title: title, isEnabled: !store.isBusy) {
          Task { await store.openSettings() }
        }
      }
    } header: {
      Text("Safari").foregroundStyle(.secondaryText)
    } footer: {
      VStack(alignment: .leading, spacing: 6) {
        Text(store.limitsText)
        if let partner = store.partnerText { Text(partner) }
        Text(store.listLine)
      }
      .font(.footnote)
      // Explicit: the system's footer grey is 3.3:1 on the Hearth ground.
      .foregroundStyle(.secondaryText)
      .fixedSize(horizontal: false, vertical: true)
    }
  }

  @ViewBuilder private func actionButton(_ title: String) -> some View {
    if store.isActionPrimary {
      PrimaryButton(title: title, isEnabled: !store.isBusy) { Task { await store.act() } }
    } else {
      SecondaryButton(title: title, isEnabled: !store.isBusy) { Task { await store.act() } }
    }
  }
}

/// "Safari list (~46,000 sites) …… ✓ On": one VoiceOver element, the state as its value.
struct SafariListStatusRow: View {
  let store: SafariListStore

  var body: some View {
    ReflowRow {
      Text(store.title)
        .fixedSize(horizontal: false, vertical: true)
    } trailing: {
      HStack(spacing: 6) {
        Image(systemName: store.statusSymbol)
          // The Increase Contrast variant of the status colour: 3:1 or more on the card (as StatusBanner).
          .foregroundStyle(store.statusTone.graphicColor)
          .accessibilityHidden(true)
        Text(store.statusText)
          .foregroundStyle(.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .frame(minHeight: 44)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(store.title))
    .accessibilityValue(Text(store.statusText))
  }
}

/// The setup sheet (plan 09 §6.4): two lines, "Open Safari settings", what to switch on, and after the return the
/// result of the one check. Shown just in time from M9 or a Porn / Gambling module, never during onboarding.
struct SafariSetupSheet: View {
  let store: SafariListStore
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) { content }
          .padding()
      }
      .hearthGround()
      .navigationTitle(Text("Safari list"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button {
            dismiss()
          } label: {
            if store.setupPhase == .intro || store.setupPhase == .stillOff {
              Text("Not now")
            } else {
              Text("Close")
            }
          }
        }
      }
    }
    .hearthTypography()
    // Not while Safari's own sheet is about to show on top of this one.
    .interactiveDismissDisabled(store.setupPhase == .checking)
  }

  @ViewBuilder private var content: some View {
    switch store.setupPhase {
    case .intro, .stillOff:
      HeroSymbol(name: "safari")
      Text(store.setupTitle).font(.title2.bold()).accessibilityAddTraits(.isHeader)
      ForEach(store.setupLines, id: \.self) { line in
        Text(line).fixedSize(horizontal: false, vertical: true)
      }
      if store.setupPhase == .stillOff {
        StatusBanner(
          kind: .warning, title: store.setupStillOffTitle, message: store.setupStillOffMessage)
      }
      if let notice = store.noticeText {
        StatusBanner(kind: .info, title: notice)
      }
      PrimaryButton(title: SafariListText.openSettings) { Task { await store.openSettings() } }
      Text(store.setupSteps)
        .font(.subheadline)
        .foregroundStyle(.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
    case .checking:
      Text(store.setupTitle).font(.title2.bold()).accessibilityAddTraits(.isHeader)
      LoadingRow(verb: SafariListText.checking)
    case .done, .notWorking:
      StatusBanner(
        kind: store.setupDoneKind, title: store.setupDoneTitle, message: store.setupDoneMessage)
      Text(store.limitsText)
        .font(.subheadline)
        .foregroundStyle(.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
      if let partner = store.partnerText {
        Text(partner)
          .font(.subheadline)
          .foregroundStyle(.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
      }
      if store.setupCanRetry {
        PrimaryButton(title: String(localized: "Try again")) { Task { await store.tryAgain() } }
        SecondaryButton(title: String(localized: "Close")) { dismiss() }
      } else {
        PrimaryButton(title: String(localized: "Done")) { dismiss() }
      }
    }
  }
}

/// M2 · "Safari list  Not set up ›" on a Porn or Gambling module: the state in one word. A tap opens the setup sheet
/// while the list was never set up, M9 with the full row otherwise (`ModuleDetailStore.openSafariList`).
struct M2SafariListRow: View {
  let store: ModuleDetailStore

  var body: some View {
    Button(action: store.openSafariList) {
      DisclosureRow(title: String(localized: "Safari list")) { Text(store.safari.statusText) }
    }
    // On the button itself, as M2's other rows: one label and one value.
    .accessibilityLabel(Text("Safari list"))
    .accessibilityValue(Text(store.safari.statusText))
    .accessibilityHint(Text(store.safariListHint))
  }
}

/// M2 · the other-browser tip (plan 09 §13 answer 1): one line and "Pick browsers", which opens the module's app
/// picker. Optional: nothing changes when it is ignored.
struct M2BrowserTip: View {
  let tip: String
  let action: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(tip)
        .font(.subheadline)
        .foregroundStyle(.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
      Button(action: action) {
        Text("Pick browsers").tapTarget(alignment: .leading)
      }
      .buttonStyle(.bordered)
      .accessibilityHint(Text("Opens the app picker"))
    }
  }
}

extension View {
  /// What a screen with the Safari list row needs around it: the setup sheet, the first read of the list's version
  /// and state, and a new read of the switch when the app comes back from Settings.
  func safariListFlow(_ store: SafariListStore) -> some View {
    modifier(SafariListFlow(store: store))
  }
}

private struct SafariListFlow: ViewModifier {
  @Bindable var store: SafariListStore
  @Environment(\.scenePhase) private var scenePhase

  func body(content: Content) -> some View {
    content
      .sheet(isPresented: $store.isSetupPresented) {
        SafariSetupSheet(store: store).holdsPartnerConsent()
      }
      .task { await store.load() }
      .onChange(of: scenePhase) { _, phase in
        if phase == .active { Task { await store.returnedFromSettings() } }
      }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("M9-Safari-Off") { PreviewData.safariListPreview(.off) }
  #Preview("M9-Safari-NotSetUp") { PreviewData.safariListPreview(.notSetUp) }
  #Preview("M9-Safari-NotSetUp · dark") {
    PreviewData.safariListPreview(.notSetUp).preferredColorScheme(.dark)
  }
  #Preview("M9-Safari-On") { PreviewData.safariListPreview(.on) }
  #Preview("M9-Safari-On · dark") { PreviewData.safariListPreview(.on).preferredColorScheme(.dark) }
  #Preview("M9-Safari-On · AX5") {
    PreviewData.safariListPreview(.on).dynamicTypeSize(.accessibility5)
  }
  #Preview("M9-Safari-SwitchedOff") { PreviewData.safariListPreview(.switchedOff) }
  #Preview("M9-Safari-SwitchedOff · AX5") {
    PreviewData.safariListPreview(.switchedOff).dynamicTypeSize(.accessibility5)
  }
  #Preview("M9-Safari-NotWorking") { PreviewData.safariListPreview(.notWorking) }
  #Preview("M9-Safari-Checking") { PreviewData.safariListPreview(.checking) }
  #Preview("M9-Safari-TestWorking") { PreviewData.safariListPreview(.testWorking) }
  #Preview("M9-Safari-TestNotActive") { PreviewData.safariListPreview(.testNotActive) }
  #Preview("M9-Safari-TestInconclusive") { PreviewData.safariListPreview(.testInconclusive) }
  #Preview("M9-Safari-Wait") { PreviewData.safariListPreview(.wait) }
  #Preview("M9-Safari-SettingsUnavailable") {
    PreviewData.safariListPreview(.settingsUnavailable)
  }

  #Preview("SafariSetup-Intro") { PreviewData.safariSetupPreview(.intro) }
  #Preview("SafariSetup-Intro · dark") {
    PreviewData.safariSetupPreview(.intro).preferredColorScheme(.dark)
  }
  #Preview("SafariSetup-Intro · AX5") {
    PreviewData.safariSetupPreview(.intro).dynamicTypeSize(.accessibility5)
  }
  #Preview("SafariSetup-Wait") { PreviewData.safariSetupPreview(.intro, notice: .wait) }
  #Preview("SafariSetup-StillOff") { PreviewData.safariSetupPreview(.stillOff) }
  #Preview("SafariSetup-Checking") { PreviewData.safariSetupPreview(.checking) }
  #Preview("SafariSetup-Done-Working") { PreviewData.safariSetupPreview(.done(.working)) }
  #Preview("SafariSetup-Done-NotActive") {
    PreviewData.safariSetupPreview(.done(.rulesNotActive))
  }
  #Preview("SafariSetup-Done-Inconclusive") {
    PreviewData.safariSetupPreview(.done(.inconclusive))
  }
  #Preview("SafariSetup-NotWorking") { PreviewData.safariSetupPreview(.notWorking) }
#endif
