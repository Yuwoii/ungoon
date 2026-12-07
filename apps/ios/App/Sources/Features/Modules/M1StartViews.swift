import SwiftUI
import UngoonCore

/// M1-Start (ON-1, ON-6): three cards. "Protect your first app" is on top (FL-01b), "Add a partner" opens P1,
/// "Supporting a friend? Enter a code" starts the supporter path (FL-09b, `SupporterOnboardingView`).
struct M1StartCards: View {
  let store: HomeStore

  var body: some View {
    Section {
      VStack(alignment: .leading, spacing: 8) {
        Text("Protect your first app").font(.headline).accessibilityAddTraits(.isHeader)
        Text("Pick a vice and what to block.").foregroundStyle(.secondaryText)
        PrimaryButton(title: String(localized: "Start"), action: store.addModule)
          .accessibilityHint(Text("Protect your first app"))
      }
      .padding(.vertical, 4)
    }
    .hearthRows()
    Section {
      Button(action: store.addPartner) {
        StartCardRow(
          title: String(localized: "Add a partner"),
          detail: String(localized: "With a partner, Gambling and Porn need no lock period."))
      }
      .buttonStyle(.plain)
    }
    .hearthRows()
    Section {
      Button(action: store.enterCode) {
        StartCardRow(
          title: String(localized: "Supporting a friend?"),
          detail: String(localized: "Enter a code"))
      }
      .buttonStyle(.plain)
    }
    .hearthRows()
  }
}

/// A tappable card line: title, one sentence, a chevron. One VoiceOver element.
private struct StartCardRow: View {
  let title: String
  let detail: String

  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        Text(title).font(.headline)
        Text(detail).font(.subheadline).foregroundStyle(.secondaryText)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      Image(systemName: "chevron.right")
        .foregroundStyle(.tertiary)
        .accessibilityHidden(true)
    }
    .frame(minHeight: 44)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }
}

/// M1-Supporter (ON-8): the friends (P5 summary), open requests (P6) and "Want help for yourself too? Set up ›".
/// No Screen Time banner, no module list.
struct M1SupporterSection: View {
  let store: HomeStore

  var body: some View {
    Section {
      ForEach(store.supporterRows) { row in
        // By value, like every push from M1: the model owns Home's path (`AppModel.showHome`).
        NavigationLink(value: HomeRoute.friend(row.friend)) {
          SupporterFriendRowView(row: row)
        }
      }
    } header: {
      Text("You're supporting").foregroundStyle(.secondaryText)
    }
    .hearthRows()
    if !store.openRequests.isEmpty {
      Section {
        ForEach(store.openRequests) { request in
          Button {
            store.openRequest = request
          } label: {
            Label {
              Text(store.requestLine(request))
            } icon: {
              Image(systemName: "hourglass")
            }
            .frame(minHeight: 44)
          }
        }
      } header: {
        Text("Open requests").foregroundStyle(.secondaryText)
      }
      .hearthRows()
    }
    Section {
      Button(action: store.addModule) {
        StartCardRow(
          title: String(localized: "Want help for yourself too?"),
          detail: String(localized: "Set up"))
      }
      .buttonStyle(.plain)
    }
    .hearthRows()
  }
}

/// "Jo  ✓ ok  Last check-in 2 hours ago / You're alerted if there's no check-in for 36 h": one VoiceOver element.
struct SupporterFriendRowView: View {
  let row: SupporterFriendRow

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      ReflowRow {
        Text(verbatim: row.friend.displayName).font(.headline)
      } trailing: {
        Label {
          Text(row.stateText)
        } icon: {
          Image(systemName: row.hasAlert ? "exclamationmark.triangle.fill" : "checkmark.circle")
            .foregroundStyle(row.hasAlert ? StatusTone.warn.graphicColor : StatusTone.ok.graphicColor)
        }
        .font(.subheadline)
      }
      if let lastCheckIn = row.lastCheckInText {
        Text(lastCheckIn).font(.subheadline)
      }
      // TA-3: the fixed 36 h alert as information only.
      if let thresholdText = row.thresholdText {
        Text(thresholdText).font(.footnote).foregroundStyle(.secondaryText)
      }
    }
    .frame(minHeight: 44)
    // The trailing state `Label` otherwise starts the separator at "ok" / "1 alert", not under the name.
    .fullWidthListSeparator()
    .accessibilityElement(children: .combine)
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("M1-StartCards") {
    NavigationStack {
      List { M1StartCards(store: HomeStore(app: PreviewData.model(.start))) }
    }
  }

  #Preview("M1-SupporterSection") {
    let store = HomeStore(app: PreviewData.model(.supporter))
    return NavigationStack {
      List { M1SupporterSection(store: store) }
        .task { await store.load() }
    }
  }
#endif
