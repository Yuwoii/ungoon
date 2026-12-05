import SwiftUI

/// X6 · Helplines (SO-5): the bundled entries (SOS Spielsucht in the Gambling context, Die Dargebotene Hand 143 for
/// everyone). Calls and links open from this device only.
struct X6HelplinesView: View {
  @State private var store: HelplinesStore

  init(store: HelplinesStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      switch store.state {
      case .loaded(let lines):
        ForEach(lines) { line in
          Section { rows(line) }
        }
      case .unavailable:
        Section {
          StatusBanner(
            kind: .warning,
            title: String(localized: "Helpline details aren't available right now."),
            message: String(localized: "Updating the app usually fixes this."))
        }
      }
      if store.isGambling {
        Section {
          Text("Swiss casino self-exclusion (Spielsperre) guide: coming in a later version.")
            .foregroundStyle(.secondary)
        }
      }
    }
    .navigationTitle(Text("Talk to someone"))
  }

  /// One helpline: details, Call, then its websites. Each part is its own list row (one card, no separators),
  /// so the card can grow past a screen at the largest type sizes without squeezing its text.
  @ViewBuilder private func rows(_ line: Helpline) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(verbatim: line.name).font(.headline).accessibilityAddTraits(.isHeader)
      phoneText(line)
        .font(.title2.monospacedDigit())
        .textSelection(.enabled)
      Text(store.availabilityLine(line))
        .foregroundStyle(.secondary)
        .accessibilityLabel(Text(store.availabilityAccessibilityLabel(line)))
    }
    .listRowSeparator(.hidden)
    if let title = store.noticeTitle {
      StatusBanner(kind: .info, title: title, message: store.noticeMessage)
        .listRowSeparator(.hidden)
    }
    PrimaryButton(title: store.callTitle(line)) {
      Task { await store.call(line) }
    }
    // "Call SOS Spielsucht, 0800 040 080", the number digit by digit.
    .accessibilityLabel(Text("Call \(line.name), \(phoneText(line))"))
    .listRowSeparator(.hidden)
    ForEach(line.websites) { site in
      SecondaryButton(title: store.websiteTitle(site)) {
        Task { await store.open(site) }
      }
      .accessibilityLabel(Text(store.websiteAccessibilityLabel(site)))
      .listRowSeparator(.hidden)
    }
  }

  /// The number, read by VoiceOver as a phone number (digit by digit) instead of as "eight hundred".
  private func phoneText(_ line: Helpline) -> Text {
    Text(verbatim: line.phoneDisplay).speechSpellsOutCharacters()
  }
}

#if DEBUG
  #Preview("X6-Default") {
    NavigationStack { X6HelplinesView(store: HelplinesStore(links: FakeExternalLinkClient())) }
  }
  #Preview("X6-CannotCall") {
    let store = HelplinesStore(links: FakeExternalLinkClient())
    NavigationStack {
      X6HelplinesView(
        store: HelplinesStore(
          links: FakeExternalLinkClient(), notice: store.helplines.first.map { .cannotCall($0) }))
    }
  }
  #Preview("X6-CannotOpen") {
    let site = HelplinesStore(links: FakeExternalLinkClient()).helplines.first?.websites.first
    NavigationStack {
      X6HelplinesView(
        store: HelplinesStore(links: FakeExternalLinkClient(), notice: site.map { .cannotOpen($0) })
      )
    }
  }
  #Preview("X6-Default (not Gambling)") {
    NavigationStack {
      X6HelplinesView(store: HelplinesStore(links: FakeExternalLinkClient(), fromGambling: false))
    }
  }
  #Preview("X6-Unavailable") {
    NavigationStack {
      X6HelplinesView(store: HelplinesStore(links: FakeExternalLinkClient(), data: nil))
    }
  }
#endif
