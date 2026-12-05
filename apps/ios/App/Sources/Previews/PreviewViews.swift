import SwiftUI
import UngoonCore

// Canned scenarios for #Preview and AppTests only (AppTests build Debug): never in Release builds.
#if DEBUG
  /// View helpers for previews whose store needs canned partner-side data.
  extension PreviewData {
    static func overviewPreview(_ variant: FriendOverviewStore.Variant) -> some View {
      NavigationStack { P5FriendOverviewView(store: overviewStore(variant)) }
    }

    static func alertsPreview(_ kind: PartnerAlertKind?) -> some View {
      NavigationStack { P7AlertsView(store: alertsStore(kind)) }
    }

    /// M9 · Web blocking in `state`, pushed as from M2.
    static func webBlockingPreview(_ state: WebBlockingState) -> some View {
      NavigationStack { M9WebBlockingView(store: webBlockingStore(state)) }
    }
  }
#endif
