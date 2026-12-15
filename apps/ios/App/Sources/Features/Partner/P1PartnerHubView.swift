import SwiftUI
import UIKit
import UngoonCore

/// P1 · Partner hub.
struct P1PartnerHubView: View {
  @State private var store: PartnerHubStore
  @Environment(\.openURL) private var openURL

  init(store: PartnerHubStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      Group {
        if store.showsNotificationsWarning {
          Section {
            StatusBanner(
              kind: .error,
              title: String(localized: "Notifications are off."),
              message: String(localized: "Unlock requests and alerts won't reach you in time."),
              actionTitle: String(localized: "Open Settings"), action: openSettings)
          }
        }
        if let error = store.errorText {
          Section { StatusBanner(kind: .error, title: error) }
        }
        // UR-7: "Requests (n)" at the top of every state while a request can exist.
        if store.showsRequestsRow {
          Section {
            NavigationLink(value: PartnerRoute.requests) {
              Text(store.requestsRowTitle).frame(minHeight: 44, alignment: .leading)
            }
          }
        }
        Section {
          myPartner
          askedBack
        } header: {
          Text("My partner").foregroundStyle(.secondaryText)
        }
        Section {
          if store.app.friends.isEmpty {
            Text("Nobody yet.").foregroundStyle(.secondaryText)
          }
          ForEach(store.app.friends) { friend in
            NavigationLink {
              P5FriendOverviewView(store: FriendOverviewStore(app: store.app, friend: friend))
            } label: {
              FriendRow(friend: friend)
            }
          }
          if store.showsCodeInFriendsSection {
            Button(action: store.enterCode) { Text("I have a code") }
          }
          if store.variant == .mutual {
            Text("You look out for each other.").font(.footnote).foregroundStyle(.secondaryText)
          }
        } header: {
          Text("I'm partner for").foregroundStyle(.secondaryText)
        }
        squadSection
        if store.app.hasPartner {
          Section {
            Button(role: .destructive, action: store.unpair) {
              Text("Unpair").foregroundStyle(Color.errorText)
            }
          }
        }
      }
      .hearthRows()
    }
    .hearthGround()
    .navigationTitle(Text("Partner"))
    .overlay(alignment: .top) {
      if store.isLoading { ProgressView().padding(.top, 4) }
    }
    .refreshable { await store.refresh() }
    .task { await store.refresh() }
    .navigationDestination(for: PartnerRoute.self) { route in
      switch route {
      case .requests: P9RequestsView(store: RequestsStore(app: store.app))
      case .squad: K1SquadHomeView(store: SquadStore(app: store.app, takesEntryRequests: true))
      }
    }
    .sheet(item: $store.sheet, onDismiss: store.sheetDismissed) { sheet in
      Group {
        switch sheet {
        case .signInThenInvite, .signInThenCode:
          P2SignInView(store: SignInStore(app: store.app), onDone: store.signInFinished)
        case .askKinds:
          ModuleKindsAskView(store: ModuleKindsAskStore(app: store.app, context: .invite)) {
            Task { await store.kindsAnswered() }
          }
        case .askKindsBack:
          ModuleKindsAskView(
            store: ModuleKindsAskStore(
              app: store.app, context: .askBack(name: store.askBackFriend?.displayName ?? ""))
          ) {
            Task { await store.kindsAnswered() }
          }
        case .invite:
          P3InviteView(store: InviteStore(app: store.app))
        case .enterCode:
          P4AcceptInviteView(store: AcceptInviteStore(app: store.app))
        case .unpair:
          // P8-Done's "Invite a partner" swaps this sheet for P3 (or P2 first), as P2 hands over to P3.
          P8UnpairView(store: UnpairStore(app: store.app), onInvite: store.invite)
        }
      }
      .holdsPartnerConsent()
    }
  }

  /// Below the two partner sections in every state (wireframes P1): my squad, or the two ways into one.
  @ViewBuilder private var squadSection: some View {
    Section {
      if let title = store.squadEntry.hubRowTitle {
        NavigationLink(value: PartnerRoute.squad) {
          Text(verbatim: title).frame(minHeight: 44, alignment: .leading)
        }
      } else {
        Button(action: store.startSquad) {
          Text("Start a squad").frame(minHeight: 44, alignment: .leading)
        }
        Button(action: store.joinSquad) {
          Text("Join with a code").frame(minHeight: 44, alignment: .leading)
        }
      }
    } header: {
      Text("Squad").foregroundStyle(.secondaryText)
    }
  }

  @ViewBuilder private var myPartner: some View {
    switch store.variant {
    case .noPartner:
      if store.isSupporterVariant {
        // Supporter variant (ON-8): the friends are listed below; the card only offers a partner of their own.
        VStack(alignment: .leading, spacing: 12) {
          Text(store.supportingLine).font(.headline)
          Text("Want a partner for yourself?")
          SecondaryButton(title: String(localized: "Invite a partner"), action: store.invite)
        }
        .padding(.vertical, 4)
      } else {
        VStack(alignment: .leading, spacing: 12) {
          Text("Someone in your corner.").font(.headline)
          Text(
            "A partner approves unlocks and hears if protection goes off. They never see apps or sites."
          )
          PrimaryButton(title: String(localized: "Invite a partner"), action: store.invite)
          SecondaryButton(title: String(localized: "I have a code"), action: store.enterCode)
        }
        .padding(.vertical, 4)
      }
    case .invitePending:
      if let invite = store.pendingInvite, let shareText = store.pendingInviteShareText {
        VStack(alignment: .leading, spacing: 8) {
          Text("Invite sent · \(invite.formattedCode)").font(.headline)
          Text("Expires \(Fmt.dayTime(invite.expiresAt, store.app.calendar))").foregroundStyle(
            .secondaryText)
          ReflowStack {
            ShareLink(item: shareText) {
              Text("Share again").frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
            Button {
              Task { await store.cancelInvite() }
            } label: {
              Text("Cancel").frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
          }
        }
      }
    case .paired, .mutual:
      if let link = store.app.myPartner.partner {
        VStack(alignment: .leading, spacing: 4) {
          if link.isMutual {
            Text("\(link.displayName) · mutual").font(.headline)
          } else {
            Text("\(link.displayName) · since \(Fmt.day(link.since, store.app.calendar))").font(
              .headline)
          }
          Text(store.partnerSeesLine).foregroundStyle(.secondaryText)
        }
        .accessibilityElement(children: .combine)
      }
    }
  }

  /// PA-7 (P1-AskedBack): "Ask {name} to be my partner too" while I support someone and have no partner of my own;
  /// after asking, the waiting line with "Cancel request"; after a decline or expiry, one plain line.
  @ViewBuilder private var askedBack: some View {
    if let line = store.askedBackLine {
      VStack(alignment: .leading, spacing: 8) {
        Text(line).font(.headline)
        if let detail = store.askedBackDetail {
          Text(detail).foregroundStyle(.secondaryText)
        }
        SecondaryButton(title: String(localized: "Cancel request"), isEnabled: !store.isAskingBack) {
          Task { await store.cancelAskBack() }
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      .padding(.vertical, 4)
    } else {
      if let ended = store.askedBackEndedText {
        Text(ended).foregroundStyle(.secondaryText)
      }
      ForEach(store.partnerBackFriends) { friend in
        SecondaryButton(title: store.askBackTitle(friend), isEnabled: !store.isAskingBack) {
          store.askBackTapped(friend)
        }
      }
    }
    if let error = store.askBackError {
      StatusBanner(kind: .error, title: error)
    }
  }

  private func openSettings() {
    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
  }
}

/// "Jo · 2 modules · ✓ ok" / "Kim · ! 1 alert".
struct FriendRow: View {
  let friend: FriendSummary

  var body: some View {
    ReflowRow {
      HStack {
        Text(verbatim: friend.displayName).font(.headline)
        if friend.isMutual {
          Image(systemName: "arrow.left.arrow.right").accessibilityLabel(Text("mutual"))
        }
      }
    } trailing: {
      if friend.openAlerts > 0 {
        Label {
          Text("\(friend.openAlerts) alerts")
        } icon: {
          Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(StatusTone.warn.graphicColor)
        }
      } else {
        Text("\(friend.modulesOn) modules · ok").foregroundStyle(.secondaryText)
      }
    }
    .frame(minHeight: 44)
    .fullWidthListSeparator()
    .accessibilityElement(children: .combine)
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("P1-NoPartner") {
    NavigationStack {
      P1PartnerHubView(store: PartnerHubStore(app: PreviewData.model(.soloSocial)))
    }
  }

  #Preview("P1-NoPartner-Supporter") {
    NavigationStack {
      P1PartnerHubView(store: PartnerHubStore(app: PreviewData.model(.supporter)))
    }
  }

  #Preview("P1-InvitePending") {
    NavigationStack {
      P1PartnerHubView(store: PartnerHubStore(app: PreviewData.model(.invitePending)))
    }
  }

  #Preview("P1-Paired") {
    NavigationStack {
      P1PartnerHubView(store: PartnerHubStore(app: PreviewData.model(.partnerFor)))
    }
  }

  #Preview("P1-Mutual") {
    NavigationStack { P1PartnerHubView(store: PartnerHubStore(app: PreviewData.model(.mutual))) }
  }

  #Preview("P1 · in a squad") {
    NavigationStack {
      P1PartnerHubView(store: PartnerHubStore(app: PreviewData.squadMemberModel()))
    }
  }

  #Preview("P1-AskedBack") {
    NavigationStack {
      P1PartnerHubView(store: PartnerHubStore(app: PreviewData.askedBackModel()))
    }
  }

  #Preview("P1-AskedBack · declined") {
    NavigationStack {
      P1PartnerHubView(
        store: PartnerHubStore(app: PreviewData.askedBackModel(ended: .declined(name: "Jo"))))
    }
  }

  #Preview("P1-NotificationsOff") {
    NavigationStack {
      P1PartnerHubView(store: PartnerHubStore(app: PreviewData.model(.notificationsOff)))
    }
  }
#endif
