import SwiftUI
import UngoonCore

// The Safari list previews (#Preview only). The states and stores they show are in `PreviewData+SafariStates.swift`.
#if DEBUG
  extension PreviewData {
    static func safariListPreview(_ state: SafariListState) -> some View {
      NavigationStack { M9WebBlockingView(store: safariWebBlockingStore(state)) }
    }

    static func safariSetupPreview(
      _ phase: SafariListStore.SetupPhase, notice: SafariListStore.Notice? = nil
    ) -> some View {
      SafariSetupSheet(store: safariSetupStore(phase, notice: notice))
    }
  }
#endif
