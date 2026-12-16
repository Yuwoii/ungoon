import SwiftUI
import UngoonCore

/// X1 block 3's helplines (SO-5; replaces the retired X6 screen): one `HelplineRow` per catalog line in context
/// order (Gambling → SOS Spielsucht first, everything else → 143 first), then the emergency footer. Fails closed:
/// when the bundled file is missing or damaged only "Helplines couldn't load." and the footer show.
struct HelplinesBlock: View {
  let store: HelplinesStore

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      switch store.state {
      case .loaded:
        ForEach(store.helplines) { line in
          HelplineRow(store: store, line: line)
        }
      case .unavailable:
        StatusBanner(
          kind: .warning, title: store.unavailableTitle, message: store.unavailableMessage)
      }
      EmergencyFooter(store: store)
    }
  }
}

/// One helpline: name and number, what it is for, hours, then its Call / Chat / WhatsApp / Write buttons. Every
/// button opens Phone, Safari, WhatsApp or Mail on this device (`tel:`, `mailto:`, https); no backend event, nothing
/// logged (PF-30, D7).
struct HelplineRow: View {
  let store: HelplinesStore
  let line: Helpline

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      VStack(alignment: .leading, spacing: 4) {
        Text(verbatim: title)
          .font(.headline)
          .accessibilityAddTraits(.isHeader)
          .accessibilityLabel(titleForSpeech)
        if let audience = store.audienceNote(line) {
          Text(audience).font(.subheadline.weight(.semibold))
        }
        Text(store.purpose(line))
          .fixedSize(horizontal: false, vertical: true)
        Text(store.availabilityLine(line))
          .font(.subheadline)
          .foregroundStyle(.secondaryText)
          .accessibilityLabel(Text(store.availabilityAccessibilityLabel(line)))
      }
      if store.noticeBelongs(to: line), let title = store.noticeTitle {
        StatusBanner(kind: .info, title: title, message: store.noticeMessage)
      }
      buttons
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// "SOS Spielsucht · 0800 040 080"; a line without a number, or whose name ends in it ("Pro Juventute 147"),
  /// shows its name only.
  private var title: String { store.title(line) }

  /// The number is read digit by digit ("zero eight zero zero …"), not as "eight hundred".
  private var titleForSpeech: Text {
    guard store.showsNumberInTitle(line) else { return Text(verbatim: line.name) }
    let number = Text(verbatim: line.phoneDisplay).speechSpellsOutCharacters()
    return Text("\(line.name), \(number)")
  }

  /// Side by side when they fit; stacked (full width) at large type sizes.
  @ViewBuilder private var buttons: some View {
    let items = store.buttons(for: line)
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 8) { buttonViews(items, fill: false) }
      VStack(alignment: .leading, spacing: 8) { buttonViews(items, fill: true) }
    }
  }

  @ViewBuilder private func buttonViews(_ items: [HelplineButton], fill: Bool) -> some View {
    ForEach(items) { item in
      Button {
        Task { await store.tap(item, of: line) }
      } label: {
        Text(item.title)
          .lineLimit(fill ? nil : 1)
          .frame(maxWidth: fill ? .infinity : nil, minHeight: 44)
          .padding(.horizontal, 4)
      }
      .buttonStyle(.bordered)
      .accessibilityLabel(accessibilityLabel(item))
      // Voice Control matches what is shown ("Tap Website (German)", "Tap WhatsApp"), WCAG 2.5.3; VoiceOver keeps
      // the fuller label above.
      .accessibilityInputLabels([Text(item.title)])
    }
  }

  /// Phone buttons spell their number out ("Call SOS Spielsucht, zero eight zero zero …"); the others read the
  /// store's label as is.
  private func accessibilityLabel(_ item: HelplineButton) -> Text {
    guard item.channel.kind == .phone, let number = item.channel.phoneDisplay else {
      return Text(item.accessibilityLabel)
    }
    let spelled = Text(verbatim: number).speechSpellsOutCharacters()
    if item.channel == line.first(.phone) {
      // "Call Pro Juventute 147": the name already ends in the number.
      guard store.showsNumberInTitle(line) else { return Text("Call \(line.name)") }
      return Text("Call \(line.name), \(spelled)")
    }
    return Text("\(item.title), \(spelled)")
  }
}

/// "{{APP}} isn't a crisis service. …" (Swiss numbers named as Swiss, App Review 1.4) plus a call button per emergency number.
/// Always shown, also when the helplines couldn't load.
private struct EmergencyFooter: View {
  let store: HelplinesStore

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Divider()
      Text(
        "\(AppBrand.name) isn't a crisis service. In danger right now? In Switzerland, call 144 or 112. Elsewhere, call your local emergency number."
      )
      .font(.footnote)
      .foregroundStyle(.secondaryText)
      .fixedSize(horizontal: false, vertical: true)
      if store.isEmergencyNotice, let title = store.noticeTitle {
        StatusBanner(kind: .info, title: title, message: store.noticeMessage)
      }
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 8) { callButtons }
        VStack(alignment: .leading, spacing: 8) { callButtons }
      }
    }
  }

  @ViewBuilder private var callButtons: some View {
    ForEach(store.emergency) { channel in
      Button {
        Task { await store.callEmergency(channel) }
      } label: {
        Text(store.emergencyCallTitle(channel))
          .fontWeight(.semibold)
          .foregroundStyle(.white)
          .frame(minHeight: 44)
          .padding(.horizontal, 4)
      }
      // White on dark red (≥ 4.5:1 in every mode); the life-safety buttons must stay readable.
      .buttonStyle(.borderedProminent)
      .tint(Color.emergencyFill)
    }
  }
}

#if DEBUG
  #Preview("HelplineRow · SOS Spielsucht") {
    let store = HelplinesStore(links: FakeExternalLinkClient(), module: .gambling)
    ScrollView {
      if let line = store.helplines.first { HelplineRow(store: store, line: line).padding() }
    }
  }
  #Preview("HelplinesBlock · Unavailable") {
    ScrollView {
      HelplinesBlock(store: HelplinesStore(links: FakeExternalLinkClient(), data: nil)).padding()
    }
  }
#endif
