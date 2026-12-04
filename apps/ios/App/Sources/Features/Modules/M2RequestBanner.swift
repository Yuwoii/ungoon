import SwiftUI
import UngoonCore

/// M2: the LV-11 "Ask partner" request. It stays visible after M7 was closed, until it is answered (and the
/// answer was seen) or withdrawn. "View" re-opens M7-Sent / M7-Denied / M7-Expired.
struct M2RequestBanner: View {
  let store: ModuleDetailStore

  var body: some View {
    if let title = store.requestTitle {
      Section {
        StatusBanner(kind: .info, title: title, message: store.requestMessage)
        Button {
          store.viewRequest()
        } label: {
          Text("View")
        }
        if store.canWithdrawRequest {
          Button {
            Task { await store.withdrawRequest() }
          } label: {
            Text("Withdraw request")
          }
        }
      }
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("M2-RequestSent") {
    let model = PreviewData.model(.protected)
    if let porn = model.modules[.porn] {
      var proposed = porn
      proposed.level = .commit
      model.debugSeed(
        weakeningRequest: OpenWeakeningRequest(
          id: UUID(), base: porn, proposed: proposed, sentAt: model.now))
    }
    return NavigationStack { M2ModuleDetailView(store: ModuleDetailStore(app: model, slot: .porn)) }
  }
#endif
