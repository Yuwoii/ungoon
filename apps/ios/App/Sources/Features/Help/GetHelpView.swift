import SwiftUI
import UngoonCore

/// X1 · Get help from a block screen (X1-Shield-*, full-screen cover from the root). The top card matches the block;
/// the urge timer (X2), the why (X4) and the helplines (X6) are pushed. Works offline.
struct GetHelpView: View {
  @State private var store: GetHelpStore
  @Environment(\.dismiss) private var dismiss

  init(store: GetHelpStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          topCard
          rows
        }
        .padding()
      }
      .navigationTitle(Text("Get help"))
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(action: close) {
            Image(systemName: "xmark")
          }
          .accessibilityLabel(Text("Close Get help"))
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
        }
      }
    }
  }

  private func close() {
    store.close()
    dismiss()
  }

  // MARK: Top card

  @ViewBuilder private var topCard: some View {
    VStack(alignment: .leading, spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        Text(store.cardTitle)
          .font(.title2.bold())
          .accessibilityAddTraits(.isHeader)
        if let detail = store.cardDetail {
          Text(detail).foregroundStyle(.secondary)
        }
      }
      .accessibilityElement(children: .combine)
      if let title = store.cardActionTitle {
        PrimaryButton(
          title: title, isEnabled: store.isCardActionEnabled, isLoading: store.isOpeningToo,
          action: store.performCardAction)
      }
      if let error = store.openTooErrorText {
        StatusBanner(kind: .error, title: error)
      }
      if let note = store.cardNote {
        Text(note).font(.footnote).foregroundStyle(.secondary)
      }
    }
    .padding()
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
  }

  // MARK: Rows

  @ViewBuilder private var rows: some View {
    NavigationLink {
      SOSFlowContent(store: store.makeUrgeStore())
    } label: {
      Text("Get through the urge (10 min)").frame(maxWidth: .infinity, minHeight: 44)
    }
    .buttonStyle(.bordered)
    .controlSize(.large)
    NavigationLink {
      X4WhyView(store: WhyStore(app: store.app))
    } label: {
      Text("Read my why").frame(maxWidth: .infinity, minHeight: 44)
    }
    .buttonStyle(.bordered)
    .controlSize(.large)
    if store.showsHelplines {
      NavigationLink {
        X6HelplinesView(
          store: HelplinesStore(links: store.app.env.links, fromGambling: store.isGambling))
      } label: {
        Text("Talk to someone (helplines)").frame(maxWidth: .infinity, minHeight: 44)
      }
      .buttonStyle(.bordered)
      .controlSize(.large)
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("X1-Shield-Nudge") {
    GetHelpView(store: PreviewData.getHelpStore(.protected, slot: .social))
  }
  #Preview("X1-Shield-CapReached") {
    GetHelpView(store: PreviewData.getHelpStore(.protected, slot: .social, capReached: true))
  }
  #Preview("X1-Shield-Commit") {
    GetHelpView(store: PreviewData.getHelpStore(.protected, slot: .gaming))
  }
  #Preview("X1-Shield-Lockdown-Paired") {
    GetHelpView(store: PreviewData.getHelpStore(.protected, slot: .porn))
  }
  #Preview("X1-Shield-Lockdown-Solo") {
    GetHelpView(store: PreviewData.getHelpStore(.unpairedCard, slot: .porn))
  }
  #Preview("X1-Shield-LockActive") {
    GetHelpView(store: PreviewData.getHelpStore(.unpairedCard, slot: .gambling))
  }
  #Preview("X1-Shield-Open") {
    GetHelpView(store: PreviewData.getHelpStore(.socialOff, slot: .social))
  }
  #Preview("X1-Shield-OpenToo") {
    GetHelpView(store: PreviewData.getHelpStore(.protected, slot: .social, openToo: true))
  }
  #Preview("X1-Shield-Generic") {
    GetHelpView(store: PreviewData.getHelpStore(.protected, slot: nil))
  }
#endif
