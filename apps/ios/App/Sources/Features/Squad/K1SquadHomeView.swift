import SwiftUI
import UngoonCore

/// K1 · Squad home: a minimal placeholder until K5 builds the squad screens. It gives `PartnerRoute.squad` (squad
/// push taps) a destination and shows only what K1 may show (SQ-5): display names, plus K1-None, K1-Removed,
/// K1-Offline and K1-Error. Start / Join / Invite, the check-in card, moods, streaks and K6 come with K5.
struct K1SquadHomeView: View {
  @State private var store: SquadStore

  init(store: SquadStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      Group {
        switch store.phase {
        case .loading:
          EmptyView()
        case .none:
          Section {
            Text(
              "A few friends, one small weekly ritual. They see your check-in and one streak number. Never apps, sites or which vice."
            )
          }
        case .removed:
          Section {
            VStack(alignment: .leading, spacing: 12) {
              Text("You're no longer in this squad.")
              PrimaryButton(title: String(localized: "Got it"), action: store.acknowledgeRemoval)
            }
            .padding(.vertical, 4)
          }
        case .forming(let overview):
          offlineBanner
          members(overview)
        case .active(let overview):
          offlineBanner
          members(overview)
        case .failed:
          Section {
            StatusBanner(kind: .error, title: String(localized: "Couldn't load your squad."))
            PrimaryButton(title: String(localized: "Try again")) { Task { await store.refresh() } }
          }
        }
      }
      .hearthRows()
    }
    .hearthGround()
    .navigationTitle(Text("Squad"))
    .overlay(alignment: .top) {
      if store.phase == .loading { ProgressView().padding(.top, 4) }
    }
    .refreshable { await store.refresh() }
    .task { await store.refresh() }
  }

  /// K1-Offline: the last loaded squad stays, with this line on top.
  @ViewBuilder private var offlineBanner: some View {
    if store.lastError == .offline {
      Section {
        StatusBanner(
          kind: .error, title: String(localized: "You're offline. This may be out of date."))
      }
    }
  }

  private func members(_ overview: SquadOverview) -> some View {
    Section {
      ForEach(overview.members) { member in
        Text(verbatim: member.displayName).frame(minHeight: 44, alignment: .leading)
      }
    }
  }
}
