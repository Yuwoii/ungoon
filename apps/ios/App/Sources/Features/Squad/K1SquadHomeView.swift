import SwiftUI
import UngoonCore

/// K1 · Squad home (vault 06 Wireframes §7a): K1-None, -Forming, -Active, -WeekComplete, -Removed, -Offline, -Error.
/// Shows display names, roles, Weekly check-in states, revealed moods, kind-free streak numbers and the squad streak
/// in weeks only (SQ-5). Live: loads on every open and pull to refresh (✅ owner 2026-12-15).
struct K1SquadHomeView: View {
  @State private var store: SquadStore

  init(store: SquadStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      Group { content }
        .hearthRows()
    }
    .hearthGround()
    .navigationTitle(Text(verbatim: store.title))
    .toolbar {
      if store.isInSquad {
        ToolbarItem(placement: .primaryAction) {
          NavigationLink {
            K6SquadSettingsView(store: SquadSettingsStore(squad: store))
          } label: {
            Image(systemName: "gearshape").frame(minWidth: 44, minHeight: 44)
          }
          .accessibilityLabel(Text("Squad settings"))
        }
      }
    }
    .refreshable { await store.refresh() }
    .task { if store.loadsOnAppear { await store.refresh() } }
    // A push or reminder tap while K1 is already open: `.task` does not run again (`refresh` also opens the check-in).
    .onChange(of: store.app.squadOpenCount) { Task { await store.refresh() } }
    // K3 is a sheet here, not pushed as the wireframe's nav line says (06 §7a): a deliberate deviation, so K3 sits
    // with P3 (also a sheet) and closes back onto K1 with one "Done". Logged for the docs.
    .sheet(item: $store.sheet, onDismiss: store.sheetDismissed) { sheet in
      Group {
        switch sheet {
        case .start: K2StartSquadView(store: SquadStartStore(squad: store))
        case .join: SquadJoinView(store: SquadJoinStore(squad: store))
        case .invite: K3SquadInviteView(store: SquadInviteStore(squad: store))
        case .checkIn: K4WeeklyCheckInView(store: SquadCheckInStore(squad: store))
        case .member(let member): K5MemberSheetView(store: SquadMemberStore(squad: store, member: member))
        }
      }
      .holdsPartnerConsent()
    }
  }

  @ViewBuilder private var content: some View {
    switch store.phase {
    case .loading:
      Section { LoadingRow(verb: String(localized: "Loading your squad…")) }
    case .none:
      Section {
        VStack(alignment: .leading, spacing: 12) {
          Text(
            "A few friends, one small weekly ritual. They see your check-in and one streak number. Never apps, sites or which vice."
          )
          PrimaryButton(title: String(localized: "Start a squad")) { store.sheet = .start }
          SecondaryButton(title: String(localized: "Join with a code")) { store.sheet = .join }
        }
        .padding(.vertical, 4)
      }
    case .removed:
      Section {
        VStack(alignment: .leading, spacing: 12) {
          Text("You're no longer in this squad.")
          PrimaryButton(title: String(localized: "Got it"), action: store.acknowledgeRemoval)
        }
        .padding(.vertical, 4)
      }
    case .forming:
      offlineBanner
      Section {
        ForEach(store.rows) { row in memberRow(row) }
      } header: {
        if let line = store.formingLine { Text(verbatim: line).foregroundStyle(.secondaryText) }
      }
      Section {
        VStack(alignment: .leading, spacing: 12) {
          Text("Your squad starts at 3.")
          if let title = store.inviteMoreTitle {
            PrimaryButton(title: title) { store.sheet = .invite }
          }
        }
        .padding(.vertical, 4)
      }
    case .active:
      offlineBanner
      if store.showsWeekComplete { weekComplete }
      if store.showsCheckInCard {
        Section {
          Button {
            store.sheet = .checkIn
          } label: {
            HStack {
              Text("Do your Weekly check-in").font(.headline)
              Spacer(minLength: 8)
              Image(systemName: "chevron.right").foregroundStyle(.secondaryText).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
      }
      Section {
        ForEach(store.rows) { row in memberRow(row) }
      } header: {
        if let line = store.activeHeaderLine { Text(verbatim: line).foregroundStyle(.secondaryText) }
      }
      Section {
        SecondaryButton(title: String(localized: "Invite")) { store.sheet = .invite }
      }
    case .failed(let error):
      Section {
        StatusBanner(
          kind: .error,
          title: error == .offline
            ? String(localized: "You're offline.")
            : String(localized: "Couldn't load your squad."))
        PrimaryButton(title: String(localized: "Try again")) { Task { await store.refresh() } }
      }
    }
  }

  /// K1-Offline: the last loaded squad stays, with this line on top.
  @ViewBuilder private var offlineBanner: some View {
    if store.isShowingStaleSquad {
      Section {
        StatusBanner(
          kind: .error, title: String(localized: "You're offline. This may be out of date."))
      }
    }
  }

  /// K1-WeekComplete (SQ-7). No animation at all, so Reduce Motion has nothing to turn off.
  @ViewBuilder private var weekComplete: some View {
    Section {
      VStack(alignment: .leading, spacing: 12) {
        Label {
          VStack(alignment: .leading, spacing: 4) {
            Text("Everyone checked in.").font(.headline)
            if let line = store.weekCompleteLine { Text(verbatim: line) }
          }
        } icon: {
          Image(systemName: "checkmark.seal").accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        PrimaryButton(title: String(localized: "Nice"), action: store.acknowledgeWeekComplete)
      }
      .padding(.vertical, 4)
    }
  }

  @ViewBuilder private func memberRow(_ row: SquadMemberRowText) -> some View {
    let label = SquadMemberRow(row: row)
    if row.member.isMe {
      label
    } else {
      Button {
        store.openMember(row.member)
      } label: {
        label.contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityHint(Text("Opens cheer, report and block"))
    }
  }
}

/// One K1 row. Check-in state is a symbol plus words, the mood a word, the streak a number or "—" (never colour
/// alone). One VoiceOver element with the full sentence.
struct SquadMemberRow: View {
  let row: SquadMemberRowText

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      ViewThatFits(in: .horizontal) {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text(verbatim: row.name)
          Spacer(minLength: 8)
          details
        }
        VStack(alignment: .leading, spacing: 4) {
          Text(verbatim: row.name)
          details
        }
      }
      if let line = row.encouragementText {
        Text(verbatim: line).font(.footnote).foregroundStyle(.secondaryText)
      }
    }
    .frame(minHeight: 44, alignment: .leading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: row.accessibilityLabel))
  }

  @ViewBuilder private var details: some View {
    HStack(spacing: 6) {
      if let checked = row.hasCheckedIn {
        Image(systemName: checked ? "checkmark.circle" : "circle.dashed")
        Text(verbatim: row.moodText ?? (row.checkInText ?? ""))
      }
      if let streak = row.streakText {
        Text(verbatim: "· \(streak)")
      }
    }
    .foregroundStyle(.secondaryText)
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("K1-Loading") { NavigationStack { K1SquadHomeView(store: PreviewData.squadStore(.loading)) } }
  #Preview("K1-None") { NavigationStack { K1SquadHomeView(store: PreviewData.squadStore(.none)) } }
  #Preview("K1-Forming") { NavigationStack { K1SquadHomeView(store: PreviewData.squadStore(.forming)) } }
  #Preview("K1-Active") { NavigationStack { K1SquadHomeView(store: PreviewData.squadStore(.active)) } }
  #Preview("K1-Active-Answered") {
    NavigationStack { K1SquadHomeView(store: PreviewData.squadStore(.activeAnswered)) }
  }
  #Preview("K1-WeekComplete") {
    NavigationStack { K1SquadHomeView(store: PreviewData.squadStore(.weekComplete)) }
  }
  #Preview("K1-Removed") { NavigationStack { K1SquadHomeView(store: PreviewData.squadStore(.removed)) } }
  #Preview("K1-Offline") { NavigationStack { K1SquadHomeView(store: PreviewData.squadStore(.offline)) } }
  #Preview("K1-Error") { NavigationStack { K1SquadHomeView(store: PreviewData.squadStore(.error)) } }
#endif
