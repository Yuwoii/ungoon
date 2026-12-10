import SwiftUI
import UngoonCore

/// S9 · Unlock status (06 Wireframes S9-Waiting, -Approved, -Active, -Ended, -Denied, -NoAnswer, -ApprovalStale):
/// a status header, the timeline line(s) and the actions of the state. State changes are announced to VoiceOver.
/// Pushed inside X1 (after S8, or from X1's card) or on Home's stack (a push tap, `HomeRoute.unlockStatus`).
struct UnlockStatusView: View {
  @State private var store: UnlockStatusStore
  @Environment(\.dismiss) private var dismiss
  @Environment(\.isInsideGetHelp) private var isInsideGetHelp

  init(store: UnlockStatusStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        header
        if let error = store.errorText {
          StatusBanner(kind: .warning, title: error)
        }
        actions
      }
      .padding()
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .hearthGround()
    .navigationTitle(Text(verbatim: store.navigationTitle))
    .navigationBarTitleDisplayMode(.inline)
    .task { await store.load() }
    .task(id: store.nextChangeAt) { await store.followClock() }
    .onChange(of: store.variantID) { _, _ in
      AccessibilityNotification.Announcement(store.announcement).post()
    }
    .navigationDestination(item: $store.destination) { destination in
      switch destination {
      case .askAgain:
        if let compose = store.makeAskAgainStore() { UnlockRequestView(store: compose) }
      case .why:
        X4WhyView(store: WhyStore(app: store.app, autoplaysVideos: false))
      case .module:
        if let slot = store.slot {
          M2ModuleDetailView(store: ModuleDetailStore(app: store.app, slot: slot))
        }
      }
    }
  }

  private var header: some View {
    VStack(alignment: .leading, spacing: 8) {
      if store.showsProgress {
        ProgressView().frame(maxWidth: .infinity).accessibilityHidden(true)
      }
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        if case .active = store.phase {
          Image(systemName: "checkmark.circle.fill")
            .foregroundStyle(Color.brand(.brandPrimary))
            .accessibilityHidden(true)
        }
        Text(verbatim: store.headline)
          .font(.title2.bold())
          .fixedSize(horizontal: false, vertical: true)
      }
      .accessibilityAddTraits(.isHeader)
      ForEach(store.detailLines, id: \.self) { line in
        Text(verbatim: line).foregroundStyle(.secondaryText)
      }
    }
    .accessibilityElement(children: .combine)
    .hearthCard()
  }

  @ViewBuilder private var actions: some View {
    if store.canWithdraw {
      SecondaryButton(title: String(localized: "Withdraw"), isEnabled: !store.isWorking) {
        Task { await store.withdraw() }
      }
    }
    if store.offersRetryApply {
      PrimaryButton(title: String(localized: "Try again")) { Task { await store.retryApply() } }
    }
    if store.offersGetHelp {
      // Prominent where the request ended without an opening (S9-Denied, S9-NoAnswer); a link while waiting.
      GetHelpButton(style: store.canWithdraw ? .link : .prominent, action: getHelp)
    }
    if store.offersWhy {
      SecondaryButton(title: String(localized: "Read your why"), action: store.readWhy)
    }
    if let lower = store.lowerLevelTitle {
      SecondaryButton(title: lower, action: store.lowerLevel)
    }
    if store.offersAskAgain {
      PrimaryButton(title: String(localized: "Ask again"), action: store.askAgain)
    }
    if store.offersOK {
      PrimaryButton(title: String(localized: "OK")) {
        store.acknowledge()
        dismiss()
      }
    }
  }

  /// Inside X1 "Get help" goes back to X1's tools; from Home it opens X1 for the module.
  private func getHelp() {
    if isInsideGetHelp {
      dismiss()
    } else {
      store.openGetHelp()
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("S9-Waiting") {
    NavigationStack { UnlockStatusView(store: PreviewData.unlockStatusStore(.waiting)) }
  }
  #Preview("S9-Approved") {
    NavigationStack { UnlockStatusView(store: PreviewData.unlockStatusStore(.approved)) }
  }
  #Preview("S9-Active") {
    NavigationStack { UnlockStatusView(store: PreviewData.unlockStatusStore(.active)) }
  }
  #Preview("S9-Ended") {
    NavigationStack { UnlockStatusView(store: PreviewData.unlockStatusStore(.ended)) }
  }
  #Preview("S9-Denied") {
    NavigationStack { UnlockStatusView(store: PreviewData.unlockStatusStore(.denied)) }
  }
  #Preview("S9-NoAnswer") {
    NavigationStack { UnlockStatusView(store: PreviewData.unlockStatusStore(.noAnswer)) }
  }
  #Preview("S9-ApprovalStale") {
    NavigationStack { UnlockStatusView(store: PreviewData.unlockStatusStore(.approvalStale)) }
  }
#endif
