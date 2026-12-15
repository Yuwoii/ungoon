import SwiftUI
import UngoonCore

/// P9 · Requests (UR-7, PA-7, build 8). Two sections, "To answer" and "Mine"; partner-back requests have Accept /
/// Decline inline. Every word comes from `RequestsStore`; the view decides nothing.
struct P9RequestsView: View {
  @State private var store: RequestsStore

  init(store: RequestsStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      Group {
        if store.variant == .offline {
          Section { StatusBanner(kind: .error, title: store.offlineText) }
        }
        if let error = store.errorText {
          Section { StatusBanner(kind: .error, title: error) }
        }
        if store.variant == .empty {
          Section {
            Text(store.emptyText).foregroundStyle(.secondaryText)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        if store.hasToAnswer {
          Section {
            ForEach(store.incomingPartnerBack) { request in
              partnerBackCard(request)
            }
            ForEach(store.toAnswer) { request in
              Button {
                store.open(request)
              } label: {
                twoLineRow(title: store.title(request), detail: store.detail(request))
              }
              .accessibilityLabel(Text(store.accessibilityText(request)))
            }
          } header: {
            Text("To answer").foregroundStyle(.secondaryText)
          }
        }
        if store.hasMine {
          Section {
            ForEach(store.myUnlockRequests) { request in
              NavigationLink {
                UnlockStatusView(store: UnlockStatusStore(app: store.app, requestID: request.id))
              } label: {
                twoLineRow(title: store.title(request), detail: store.detail(request))
              }
            }
            ForEach(store.myWeakeningRequests, id: \.id) { request in
              Button {
                store.openWeakening(request)
              } label: {
                twoLineRow(title: store.title(request), detail: store.detail(request))
              }
            }
            if let request = store.myPartnerBack {
              VStack(alignment: .leading, spacing: 8) {
                twoLineRow(title: store.title(request), detail: store.detail(request))
                SecondaryButton(
                  title: String(localized: "Cancel request"), isEnabled: !store.isWorking(request.id)
                ) {
                  Task { await store.cancelPartnerBack() }
                }
              }
              .padding(.vertical, 4)
            }
          } header: {
            Text("Mine").foregroundStyle(.secondaryText)
          }
        }
      }
      .hearthRows()
    }
    .hearthGround()
    .navigationTitle(Text("Requests"))
    .navigationBarTitleDisplayMode(.inline)
    .overlay(alignment: .top) {
      if store.isLoading { ProgressView().padding(.top, 4) }
    }
    .refreshable { await store.refresh() }
    .task { await store.refresh() }
    .sheet(item: $store.openRequest, onDismiss: store.requestSheetDismissed) { request in
      P6RequestDecisionView(store: RequestDecisionStore(app: store.app, request: request))
        .holdsPartnerConsent()
    }
  }

  private func twoLineRow(title: String, detail: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title).font(.headline)
      Text(detail).foregroundStyle(.secondaryText)
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }

  /// P9-PartnerBack: who asks, what it means, Accept / Decline.
  private func partnerBackCard(_ request: PartnerBackRequest) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(store.partnerBackTitle(request)).font(.headline)
      Text(store.partnerBackDetail).foregroundStyle(.secondaryText)
      PrimaryButton(
        title: String(localized: "Accept"), isEnabled: !store.isWorking(request.id),
        isLoading: store.isWorking(request.id)
      ) {
        Task { await store.answer(request, accept: true) }
      }
      SecondaryButton(title: String(localized: "Decline"), isEnabled: !store.isWorking(request.id)) {
        Task { await store.answer(request, accept: false) }
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .padding(.vertical, 4)
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("P9-List") {
    NavigationStack { P9RequestsView(store: PreviewData.requestsStore(.list)) }
  }

  #Preview("P9-PartnerBack") {
    NavigationStack { P9RequestsView(store: PreviewData.requestsStore(.partnerBack)) }
  }

  #Preview("P9-Empty") {
    NavigationStack { P9RequestsView(store: PreviewData.requestsStore(.empty)) }
  }

  #Preview("P9-Offline") {
    NavigationStack { P9RequestsView(store: PreviewData.requestsStore(.offline)) }
  }

  #Preview("P9-List · AX5") {
    NavigationStack { P9RequestsView(store: PreviewData.requestsStore(.list)) }
      .dynamicTypeSize(.accessibility5)
  }
#endif
