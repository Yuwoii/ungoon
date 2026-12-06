import SwiftUI
import UngoonCore

/// FL-09b · Supporter path (ON-8): one sheet over M1-Start. Each step reuses the existing screen: P4 (entry with
/// the system Paste button, confirm, errors) and P2 (sign in). Closing the sheet after "Yes, I'm in" hands over to
/// O7-Partner (queued, presented by the root) and leaves Home on M1-Supporter. Nothing here touches Screen Time.
struct SupporterOnboardingView: View {
  @State private var store: SupporterOnboardingStore

  init(store: SupporterOnboardingStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    switch store.step {
    case .code:
      P4AcceptInviteView(store: store.invite)
    case .signIn:
      if let signIn = store.signIn {
        P2SignInView(store: signIn, onDone: { Task { await store.signInFinished() } })
      }
    case .noCode:
      SupporterNoCodeView(store: store)
    }
  }
}

/// "I don't have a code yet": how to get one, then back to Home (or back to the code field).
struct SupporterNoCodeView: View {
  let store: SupporterOnboardingStore
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          Image(systemName: "person.2.wave.2")
            .font(.largeTitle)
            .foregroundStyle(.tint)
            .accessibilityHidden(true)
          Text("No code yet?").font(.title3.bold()).accessibilityAddTraits(.isHeader)
          Text(store.noCodeHint)
          Text("The code has 8 characters and works for 24 hours.").foregroundStyle(.secondaryText)
          PrimaryButton(title: String(localized: "Back to Home")) { dismiss() }
          SecondaryButton(title: String(localized: "I have a code now"), action: store.backToEntry)
        }
        .padding()
      }
      .hearthGround()
      .navigationTitle(Text("Enter a code"))
      .navigationBarTitleDisplayMode(.inline)
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("P4-Entry-Paste") {
    SupporterOnboardingView(
      store: SupporterOnboardingStore(app: PreviewData.model(.start), code: "K7P2-XQ"))
  }

  #Preview("P4-Entry-Paste-Error") {
    let store = SupporterOnboardingStore(app: PreviewData.model(.start), code: "ZZZZ-ZZZZ")
    store.invite.phase = .failed(.invalidCode)
    return SupporterOnboardingView(store: store)
  }

  #Preview("FL-09b-NoCode") {
    let store = SupporterOnboardingStore(app: PreviewData.model(.start))
    store.invite.noCodeTapped()
    return SupporterOnboardingView(store: store)
  }

  #Preview("FL-09b-Confirm") {
    let store = SupporterOnboardingStore(app: PreviewData.model(.start), code: "K7P2-XQ9M")
    store.invite.phase = .confirm(inviter: "Alex")
    return SupporterOnboardingView(store: store)
  }
#endif
