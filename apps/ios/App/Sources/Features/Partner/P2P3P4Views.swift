import AuthenticationServices
import SwiftUI
import UIKit
import UngoonCore

/// P2 · Sign in at pairing.
struct P2SignInView: View {
  @State private var store: SignInStore
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  let onDone: () -> Void
  /// The nav title: "Sign in to pair" from Partner; the squad sheets pass their own (K2, Join).
  let title: String
  /// What the account is for: the data sentence must be true for it (App Review 5.1.1(ii)).
  let purpose: Purpose

  enum Purpose { case partner, squad }

  init(
    store: SignInStore, title: String = String(localized: "Sign in to pair"), purpose: Purpose = .partner,
    onDone: @escaping () -> Void
  ) {
    _store = State(initialValue: store)
    self.title = title
    self.purpose = purpose
    self.onDone = onDone
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) { content }
          .padding()
      }
      .hearthGround()
      .navigationTitle(Text(verbatim: title))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button {
            dismiss()
          } label: {
            Text("Cancel")
          }
        }
      }
      .onChange(of: store.phase) { _, phase in
        if phase == .done { onDone() }
      }
    }
  }

  /// Verbatim on purpose: a localized-key `Text` turns an email address into a link and draws it in the tint
  /// colour, so the empty field looked filled in. The string still comes from the catalog.
  private var emailPrompt: Text {
    Text(verbatim: String(localized: "you@example.com")).fieldPrompt()
  }

  /// Apple's own button (HIG: system artwork, white in dark mode). It is drawn only: the tap goes to
  /// `store.continueWithApple()`, which runs the request through the service (`AppleSignInCoordinator` live) with
  /// its nonce, so the button's own request handlers stay empty.
  /// Build 7: the label is a clear, hit-testable shape with Apple's artwork as a non-interactive overlay. Build 6 used
  /// the artwork itself as the label with hit testing off, so the label had no hit area and taps did nothing
  /// (VoiceOver still worked). Checked with real taps in the Simulator: old 0 of 3, this 3 of 3.
  private var appleButton: some View {
    Button {
      Task { await store.continueWithApple() }
    } label: {
      Color.clear
        .frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50)
        .contentShape(Rectangle())
        .overlay {
          SignInWithAppleButton(.continue, onRequest: { _ in }, onCompletion: { _ in })
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .allowsHitTesting(false)
        }
    }
    .buttonStyle(.plain)
    .disabled(store.phase == .working)
    .opacity(store.phase == .working ? 0.6 : 1)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("Continue with Apple"))
    .accessibilityAddTraits(.isButton)
  }

  @ViewBuilder private var content: some View {
    switch store.phase {
    case .choose, .working:
      switch purpose {
      case .partner:
        Text("Pairing needs an account so your partner can reach you.")
        Text(
          "Our server stores your name, your sign-in, an ID for this phone and what pairing needs: module kinds, levels, protection states, requests, streaks and check-in times. Never which apps or sites."
        )
        .foregroundStyle(.secondaryText)
      case .squad:
        Text("A squad needs an account, so your friends can find you.")
        Text(
          "Our server stores your name, your sign-in, an ID for this phone and what your squad needs: weekly check-ins, cheers and, if shared, your streak. Never which apps or sites."
        )
        .foregroundStyle(.secondaryText)
      }
      appleButton
      if store.supportsEmailSignIn {
        Text("or").foregroundStyle(.secondaryText).frame(maxWidth: .infinity)
        TextField(text: $store.email, prompt: emailPrompt) { Text("Email") }
          .textContentType(.emailAddress)
          .keyboardType(.emailAddress)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .hearthField()
          .fieldTapTarget()
          .accessibilityLabel(Text("Email"))
        SecondaryButton(
          title: String(localized: "Email me a link"), isEnabled: store.isEmailValid
        ) {
          Task { await store.sendLink() }
        }
      }
    case .emailSent(let email):
      // The address without automatic hyphens (it broke as "example.-com" at AX5); VoiceOver reads the plain one.
      Text(
        "We sent a link to \(SignInStore.unhyphenatedEmail(email)). Open it on this iPhone. It works once, for 1 hour."
      )
      .accessibilityLabel(
        Text("We sent a link to \(email). Open it on this iPhone. It works once, for 1 hour."))
      TimelineView(.periodic(from: .now, by: 1)) { _ in
        let now = store.app.now
        SecondaryButton(
          title: store.resendTitle(at: now), isEnabled: store.resendWait(at: now) == 0
        ) {
          Task { await store.sendLink() }
        }
      }
      Button {
        store.phase = .choose
      } label: {
        Text("Wrong address? Change it").frame(minHeight: 44)
      }
      #if DEBUG
        if store.app.env.fakePartner != nil {
          Button {
            store.simulateLinkOpened()
          } label: {
            Text(verbatim: "DEBUG · Open the link").frame(minHeight: 44)
          }
        }
      #endif
    case .linkExpired:
      StatusBanner(
        kind: .error, title: String(localized: "That link has expired or was already used."))
      PrimaryButton(title: String(localized: "Send a new link")) { Task { await store.sendLink() } }
    case .displayName:
      switch purpose {
      case .partner: Text("What should your partner see?").font(.headline)
      case .squad: Text("What should your squad see?").font(.headline)
      }
      TextField(text: $store.displayName, prompt: Text("Alex").fieldPrompt()) { Text("Your name") }
        .textContentType(.nickname)
        .hearthField()
        .fieldTapTarget()
        .accessibilityLabel(Text("Your name"))
      Text("\(String(store.trimmedName.count))/\(String(Account.displayNameLength.upperBound))")
        .font(.caption.monospacedDigit())
        .frame(maxWidth: .infinity, alignment: .trailing)
      if let error = store.nameError { StatusBanner(kind: .error, title: error) }
      Text("This is the name others see. Use a nickname if you like.").foregroundStyle(.secondaryText)
      PrimaryButton(title: String(localized: "Continue"), isEnabled: store.isNameValid) {
        Task { await store.saveName() }
      }
    case .error:
      StatusBanner(
        kind: .error,
        title: String(localized: "Couldn't sign in. Check your connection and try again."))
      PrimaryButton(title: String(localized: "Try again")) { store.phase = .choose }
    case .done:
      ProgressView()
    }
  }
}

/// P3 · Invite.
struct P3InviteView: View {
  @State private var store: InviteStore
  @Environment(\.dismiss) private var dismiss

  init(store: InviteStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) { content }
          .padding()
      }
      .hearthGround()
      .navigationTitle(Text("Invite a partner"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button {
            dismiss()
          } label: {
            Text("Done")
          }
        }
      }
      .task {
        if store.phase == .creating, store.createsOnAppear { await store.create() }
      }
    }
  }

  @ViewBuilder private var content: some View {
    switch store.phase {
    case .creating:
      LoadingRow(verb: String(localized: "Making your invite…"))
    case .ready(let invite):
      Text("Send this to someone you trust:")
      ReflowRow {
        // One line always: the code scales down before it would wrap in the middle.
        Text(verbatim: invite.formattedCode)
          .font(.largeTitle.monospaced().bold())
          .lineLimit(1)
          .minimumScaleFactor(0.4)
          .accessibilityLabel(Text(verbatim: invite.code.map(String.init).joined(separator: ", ")))
      } trailing: {
        Button {
          UIPasteboard.general.string = invite.formattedCode
          store.didCopy = true
        } label: {
          Image(systemName: store.didCopy ? "checkmark" : "doc.on.doc").frame(
            minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(Text("Copy code"))
      }
      // Only once the link's host is owned and live (`AppBrand.isInviteLinkLive`); until then the code alone.
      if AppBrand.isInviteLinkLive {
        Text("or the link: \(invite.link.absoluteString)").font(.footnote).textSelection(.enabled)
      }
      Text(store.expiryText(invite)).foregroundStyle(.secondaryText)
      ShareLink(item: store.shareText(invite)) {
        Text("Share invite")
          .foregroundStyle(PrimaryButton.labelColor(isEnabled: true))
          .frame(maxWidth: .infinity, minHeight: 44)
      }
      .buttonStyle(.borderedProminent)
      // `brand.onPrimary` on Sage, as `PrimaryButton` (6.2:1 or more in every appearance, §2.2).
      .tint(Color.brand(HearthPaint.primaryButton.fill))
      Text("A new invite cancels this one.").font(.footnote).foregroundStyle(.secondaryText)
    case .expired:
      Text("This invite expired.")
      PrimaryButton(title: String(localized: "Make a new invite")) { Task { await store.create() } }
    case .offline, .error:
      StatusBanner(kind: .error, title: store.errorTitle ?? "")
      PrimaryButton(title: String(localized: "Try again")) { Task { await store.create() } }
    }
  }
}

/// P4 · Accept invite. One generic error for every bad-code case (PA-2).
struct P4AcceptInviteView: View {
  @State private var store: AcceptInviteStore
  @Environment(\.dismiss) private var dismiss

  init(store: AcceptInviteStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) { content }
          .padding()
      }
      .hearthGround()
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button {
            dismiss()
          } label: {
            Text("Cancel")
          }
        }
      }
      .onChange(of: store.phase) { _, phase in
        if phase == .done { dismiss() }
      }
    }
  }

  private var title: Text {
    if case .confirm(let inviter) = store.phase { return Text("Be \(inviter)'s partner?") }
    return Text("Enter a code")
  }

  @ViewBuilder private var content: some View {
    switch store.phase {
    case .entry, .checking, .failed:
      Text("Got a code from a friend?")
      ReflowRow {
        TextField(text: $store.code, prompt: Text(verbatim: "K7P2-XQ9M").fieldPrompt()) {
          Text("Invite code")
        }
        .font(.title2.monospaced())
        .textInputAutocapitalization(.characters)
        .autocorrectionDisabled()
        .hearthField()
        .fieldTapTarget()
        .accessibilityLabel(Text("Invite code, 8 characters"))
        .onChange(of: store.code) { _, value in store.normaliseInput(value) }
      } trailing: {
        // The system Paste button (ON-8): the pasteboard is read only on this tap, never on appear, so iOS shows
        // no paste alert (verified for UIPasteControl; UNVERIFIED for SwiftUI, Mac device check).
        // `onPaste` is a plain nonisolated closure that SwiftUI may call off the main thread after loading the
        // Transferable values. Written as-is in a view body it would be inferred @MainActor and Swift 6 would trap
        // on the isolation check, so it is explicitly @Sendable (nonisolated) and hops to the main actor inside.
        let invite = store
        PasteButton(payloadType: String.self) { @Sendable items in
          Task { @MainActor in invite.paste(items) }
        }
        .buttonBorderShape(.capsule)
        // Light-mode Sage in both schemes, so the white label keeps 4.5:1 in dark mode too (`PasteButtonTint`).
        .pasteButtonTint()
        // The system control is 34 pt high and takes no other size (`controlSize` does not change it, re-walk
        // R2-10); the 44 pt row around it is layout only.
        .frame(minHeight: 44)
      }
      if store.offersNoCode {
        Button(action: store.noCodeTapped) {
          Text("I don't have a code yet").frame(minHeight: 44)
        }
      }
      if case .failed = store.phase {
        StatusBanner(kind: .error, title: store.errorText)
      }
      PrimaryButton(
        title: String(localized: "Continue"), isEnabled: store.canContinue,
        isLoading: store.phase == .checking
      ) {
        Task { await store.continueTapped() }
      }
    case .confirm(let inviter), .accepting(let inviter):
      Text(
        """
        You'll get \(inviter)'s unlock requests, hard-moment messages and alerts if protection goes off. \
        You'll see levels, streaks and states. Never apps, sites or screenshots.
        """
      )
      PrimaryButton(title: String(localized: "Yes, I'm in"), isLoading: store.isAccepting) {
        Task { await store.accept() }
      }
      SecondaryButton(title: String(localized: "No"), action: store.decline)
    case .done:
      ProgressView()
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("P2-Choose") {
    P2SignInView(store: SignInStore(app: PreviewData.model(.soloSocial)), onDone: {})
  }

  #Preview("P2-EmailSent") {
    P2SignInView(
      store: SignInStore(app: PreviewData.model(.soloSocial), phase: .emailSent("you@example.com")),
      onDone: {})
  }

  #Preview("P2-LinkExpired") {
    P2SignInView(
      store: SignInStore(app: PreviewData.model(.soloSocial), phase: .linkExpired), onDone: {})
  }

  #Preview("P2-DisplayName") {
    let store = SignInStore(app: PreviewData.model(.soloSocial), phase: .displayName)
    store.displayName = "Alex"
    return P2SignInView(store: store, onDone: {})
  }

  #Preview("P2-Error") {
    P2SignInView(store: SignInStore(app: PreviewData.model(.soloSocial), phase: .error), onDone: {})
  }

  #Preview("P3-Creating") {
    P3InviteView(store: InviteStore(app: PreviewData.model(.soloSocial), createsOnAppear: false))
  }

  #Preview("P3-Ready") {
    P3InviteView(
      store: InviteStore(app: PreviewData.model(.soloSocial), phase: .ready(PreviewData.invite)))
  }

  #Preview("P3-Error") {
    P3InviteView(store: InviteStore(app: PreviewData.model(.soloSocial), phase: .error))
  }

  #Preview("P3-Expired") {
    P3InviteView(store: InviteStore(app: PreviewData.model(.soloSocial), phase: .expired))
  }

  #Preview("P3-Offline") {
    P3InviteView(store: InviteStore(app: PreviewData.model(.soloSocial), phase: .offline))
  }

  #Preview("P4-Entry") {
    P4AcceptInviteView(
      store: AcceptInviteStore(app: PreviewData.model(.soloSocial), code: "K7P2-XQ"))
  }

  #Preview("P4-Confirm") {
    P4AcceptInviteView(
      store: AcceptInviteStore(
        app: PreviewData.model(.soloSocial), phase: .confirm(inviter: "Alex")))
  }

  #Preview("P4-Error") {
    P4AcceptInviteView(
      store: AcceptInviteStore(app: PreviewData.model(.soloSocial), phase: .failed(.invalidCode)))
  }

  #Preview("P4-RateLimited") {
    P4AcceptInviteView(
      store: AcceptInviteStore(
        app: PreviewData.model(.soloSocial),
        phase: .failed(.rateLimited(retryAt: FixedClock.reference + 1080))))
  }

  #Preview("P4-Self") {
    P4AcceptInviteView(
      store: AcceptInviteStore(app: PreviewData.model(.soloSocial), phase: .failed(.ownInvite)))
  }

  #Preview("P4-AlreadyPaired") {
    P4AcceptInviteView(
      store: AcceptInviteStore(
        app: PreviewData.model(.soloSocial), phase: .failed(.alreadyPaired(name: "Alex"))))
  }

  #Preview("P4-PartnerCap") {
    P4AcceptInviteView(
      store: AcceptInviteStore(app: PreviewData.model(.soloSocial), phase: .failed(.partnerCap)))
  }
#endif
