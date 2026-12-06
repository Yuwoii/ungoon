import SwiftUI
import UngoonCore

/// X5 · Message partner result (SO-4; was "SOS ping"): sent, queued (offline) or throttled, then "Back to help" and
/// "Close". The disclosure repeats exactly what the partner gets: "{name} is having a hard moment." Nothing else
/// (`PartnerService.sendSOSPing`: sender and time only; no outcome, feeling, origin or module).
struct PartnerMessageView: View {
  let store: GetHelpStore
  /// GetHelpView's phase header focus: the result banner's title.
  let headerFocus: AccessibilityFocusState<Bool>.Binding
  let close: () -> Void

  var body: some View {
    if case .ping(let result) = store.phase {
      StatusBanner(
        kind: result == .sent ? .success : .warning, title: store.pingMessage, focus: headerFocus)
      if result != .sent {
        Text(store.messageDisclosure)
          .font(.footnote)
          .foregroundStyle(.secondaryText)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    PrimaryButton(title: String(localized: "Back to help"), action: store.backToHub)
    SecondaryButton(title: String(localized: "Close"), action: close)
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("X5-Sent") {
    GetHelpView(store: PreviewData.helpStore(.protected, phase: .ping(.sent)))
  }
  #Preview("X5-Queued") {
    GetHelpView(store: PreviewData.helpStore(.protected, phase: .ping(.queued)))
  }
  #Preview("X5-Throttled") {
    GetHelpView(
      store: PreviewData.helpStore(
        .protected, phase: .ping(.throttled(retryAt: FixedClock.reference + 540))))
  }
#endif
