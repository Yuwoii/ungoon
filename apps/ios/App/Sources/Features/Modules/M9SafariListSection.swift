import SwiftUI
import UngoonCore

/// M9 · "Safari list" section (Step 7, note 09 §6.4): one status row (Off · Not set up · On · Switched off in
/// Settings · Not working) with its action, "Test now" while on, the honest limits block and the list's date. The
/// view decides nothing (`SafariListStore`).
struct M9SafariListSection: View {
  @Bindable var store: SafariListStore

  var body: some View {
    Section {
      ReflowRow {
        Text(store.title)
          .fixedSize(horizontal: false, vertical: true)
      } trailing: {
        Text(store.statusText)
          .foregroundStyle(.secondaryText)
      }
      .frame(minHeight: 44)
      .accessibilityElement(children: .combine)
      if let kind = store.bannerKind, let actionTitle = store.actionTitle {
        StatusBanner(
          kind: kind, title: store.statusText, message: store.statusDetail,
          actionTitle: actionTitle, action: { Task { await store.performAction() } })
      } else {
        Text(store.statusDetail)
          .font(.subheadline)
          .foregroundStyle(.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
      }
      if store.status == .on {
        SecondaryButton(title: store.testButtonTitle, isEnabled: store.canTest) {
          Task { await store.runTest() }
        }
        .accessibilityHint(Text(store.testHint))
        if let result = store.testResultText {
          Text(result)
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.updatesFrequently)
        }
      }
      Text(store.limitsText)
        .font(.footnote)
        .foregroundStyle(.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
      if let version = store.versionText {
        Text(version)
          .font(.footnote)
          .foregroundStyle(.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .sheet(isPresented: $store.isSetupPresented) {
      SafariBlockerSetupSheet(store: store)
    }
    .onChange(of: store.testResultText) { _, text in
      guard let text, !store.isTesting else { return }
      AccessibilityNotification.Announcement(text).post()
    }
  }
}

/// The just-in-time setup sheet (§6.4): two lines and one button that opens Settings on the extension's page. A
/// rate-limited tap says "wait a few seconds" instead of doing nothing (§9.1). Never shown during onboarding.
struct SafariBlockerSetupSheet: View {
  @Bindable var store: SafariListStore
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    FitOrScroll { content.padding() }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .hearthGround()
      .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium])
  }

  private var content: some View {
    VStack(alignment: .leading, spacing: 16) {
      Image(systemName: "safari")
        .font(.largeTitle)
        .foregroundStyle(.tint)
        .accessibilityHidden(true)
      Text(store.setupTitle).font(.title3.bold()).accessibilityAddTraits(.isHeader)
      ForEach(store.setupLines, id: \.self) { line in
        Text(line).fixedSize(horizontal: false, vertical: true)
      }
      PrimaryButton(title: store.openSettingsTitle, isLoading: store.isOpeningSettings) {
        Task { await store.openSettings() }
      }
      if let message = store.settingsMessageText {
        StatusBanner(kind: .warning, title: message)
      }
      SecondaryButton(title: String(localized: "Not now")) {
        store.isSetupPresented = false
      }
    }
  }
}

/// M9, Porn and Gambling (§13 answer 1): the Safari list does not cover other browsers; an optional tip with a
/// "Pick browsers" button that opens the module's app picker. Not forced.
struct M9BrowserTipSection: View {
  let store: WebBlockingStore

  var body: some View {
    Section {
      Text(store.browserTip)
        .font(.subheadline)
        .fixedSize(horizontal: false, vertical: true)
      if store.onPickBrowsers != nil {
        SecondaryButton(title: store.pickBrowsersTitle) { store.pickBrowsers() }
      }
    }
  }
}

#if DEBUG
  #Preview("M9-Safari · off") {
    let app = AppModel(environment: .fake())
    return List { M9SafariListSection(store: SafariListStore(app: app)) }
  }

  #Preview("M9-Safari · setup sheet · AX5") {
    let app = AppModel(environment: .fake())
    return SafariBlockerSetupSheet(store: SafariListStore(app: app))
      .dynamicTypeSize(.accessibility5)
  }
#endif
