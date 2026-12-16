import SwiftUI
import UIKit
import UngoonCore

// Squads K5 views (vault 06 Wireframes §7a): K2 Start a squad, Join with a code (P4-Squad / P4-InSquad),
// K3 Squad invite, K4 Weekly check-in, K5 Member sheet. State and words come from `SquadFlowStores.swift`.

/// "What your squad sees" (same allowlist as T7, SQ-5). VoiceOver reads it as one list ("…, 4 items").
/// `title: nil` drops the heading (K6, where the disclosure row already says it).
struct SquadSharedDataList: View {
  var title: String? = String(localized: "Your squad sees")

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      if let title { Text(verbatim: title).font(.headline).accessibilityAddTraits(.isHeader) }
      VStack(alignment: .leading, spacing: 4) {
        ForEach(SquadSharedData.items, id: \.self) { item in
          Text(verbatim: "· \(item)")
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: SquadSharedData.spokenList))
      Text(verbatim: SquadSharedData.never).font(.subheadline.bold())
    }
  }
}

// MARK: - K2

/// K2 · Start a squad: K2-Explain, K2-NeedsAccount, K2-Creating (+ failure).
struct K2StartSquadView: View {
  @State private var store: SquadStartStore
  @State private var showsSignIn = false
  @Environment(\.dismiss) private var dismiss

  init(store: SquadStartStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) { content }.padding()
      }
      .hearthGround()
      .navigationTitle(Text("Start a squad"))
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
      .sheet(isPresented: $showsSignIn, onDismiss: store.signInFinished) {
        P2SignInView(
          store: SignInStore(app: store.squad.app), title: String(localized: "Sign in to continue"), purpose: .squad) {
          showsSignIn = false
        }
        .holdsPartnerConsent()
      }
    }
  }

  @ViewBuilder private var content: some View {
    switch store.phase {
    case .explain, .failed:
      SquadSharedDataList()
      Text(verbatim: SquadSharedData.knowsYouUseApp)
      Text(verbatim: SquadSharedData.relapseLine)
      Text(verbatim: SquadSharedData.sharedByDefaultLine)
      if let error = store.errorText { StatusBanner(kind: .error, title: error) }
      PrimaryButton(title: String(localized: "Start a squad")) { Task { await store.start() } }
    case .needsAccount:
      Text("A squad needs an account, so your friends can find you.")
      PrimaryButton(title: String(localized: "Sign in to continue")) { showsSignIn = true }
    case .creating, .done:
      LoadingRow(verb: String(localized: "Starting your squad…"))
    }
  }
}

// MARK: - Join

/// Join with a code from K1-None: P4-Entry, P4-Squad, P4-InSquad, P4-Error (one generic error, D13).
struct SquadJoinView: View {
  @State private var store: SquadJoinStore
  @State private var showsSignIn = false
  @Environment(\.dismiss) private var dismiss

  init(store: SquadJoinStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) { content }.padding()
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
      .sheet(isPresented: $showsSignIn, onDismiss: store.signInFinished) {
        P2SignInView(
          store: SignInStore(app: store.squad.app), title: String(localized: "Sign in to continue"), purpose: .squad) {
          showsSignIn = false
        }
        .holdsPartnerConsent()
      }
    }
  }

  private var title: Text {
    switch store.phase {
    case .confirm, .joining: Text("Join a squad?")
    default: Text("Join with a code")
    }
  }

  @ViewBuilder private var content: some View {
    switch store.phase {
    case .needsAccount:
      Text("A squad needs an account, so your friends can find you.")
      PrimaryButton(title: String(localized: "Sign in to continue")) { showsSignIn = true }
    case .entry, .checking, .failed:
      Text("Got a squad code from a friend?")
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
        // As P4: the pasteboard is read only on this tap (ON-8); the closure is @Sendable and hops to the main actor.
        let join = store
        PasteButton(payloadType: String.self) { @Sendable items in
          Task { @MainActor in join.paste(items) }
        }
        .buttonBorderShape(.capsule)
        // As P4: light-mode Sage in both schemes, so the white label keeps 4.5:1 in dark mode (NFR-8).
        .pasteButtonTint()
        .frame(minHeight: 44)
      }
      if let error = store.errorText { StatusBanner(kind: .error, title: error) }
      PrimaryButton(
        title: String(localized: "Continue"), isEnabled: store.canContinue,
        isLoading: store.phase == .checking
      ) {
        Task { await store.continueTapped() }
      }
    case .confirm(let inviter), .joining(let inviter):
      Text("\(inviter) invites you to their squad.").font(.headline)
      SquadSharedDataList(title: String(localized: "Your squad will see"))
      Text(verbatim: SquadSharedData.knowsYouUseApp)
      Text(verbatim: SquadSharedData.relapseLine)
      Text(verbatim: SquadSharedData.sharedByDefaultLine)
      PrimaryButton(
        title: String(localized: "Join"), isLoading: store.phase == .joining(inviter: inviter)
      ) {
        Task { await store.join() }
      }
      SecondaryButton(title: String(localized: "No"), action: store.decline)
    case .inSquad:
      StatusBanner(
        kind: .error, title: String(localized: "You're already in a squad. Leave it first to join another."))
    case .partnerCode(let inviter):
      StatusBanner(
        kind: .info,
        title: String(localized: "This is a partner code from \(inviter)."),
        message: String(localized: "Open it in Partner with “I have a code”."))
    case .done:
      ProgressView()
    }
  }
}

// MARK: - K3

/// K3 · Squad invite (a clone of P3): K3-Ready, -Expired, -Full, -Offline, -Error, plus the 3-open-codes limit.
struct K3SquadInviteView: View {
  @State private var store: SquadInviteStore
  @Environment(\.dismiss) private var dismiss

  init(store: SquadInviteStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) { content }.padding()
      }
      .hearthGround()
      .navigationTitle(Text("Invite to the squad"))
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
      .task { await store.appear() }
      .task(id: store.phase) { await store.waitForExpiry() }
    }
  }

  @ViewBuilder private var content: some View {
    switch store.phase {
    case .creating:
      LoadingRow(verb: String(localized: "Making your invite…"))
    case .ready(let invite):
      let code = SquadInviteStore.formatted(invite.code)
      ReflowRow {
        Text(verbatim: code)
          .font(.largeTitle.monospaced().bold())
          .lineLimit(1)
          .minimumScaleFactor(0.4)
          .accessibilityLabel(Text(verbatim: invite.code.map(String.init).joined(separator: ", ")))
      } trailing: {
        Button {
          UIPasteboard.general.string = code
          store.didCopy = true
          AccessibilityNotification.Announcement(String(localized: "Copied")).post()
        } label: {
          Image(systemName: store.didCopy ? "checkmark" : "doc.on.doc").frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(Text("Copy code"))
      }
      Text(store.expiryText(invite)).foregroundStyle(.secondaryText)
      ShareLink(item: store.shareText(invite)) {
        Text("Share")
          .foregroundStyle(PrimaryButton.labelColor(isEnabled: true))
          .frame(maxWidth: .infinity, minHeight: 44)
      }
      .buttonStyle(.borderedProminent)
      .tint(Color.brand(HearthPaint.primaryButton.fill))
      // Wireframe K3 Components: a fresh code (e.g. when this one was already used; codes work once, SQ-2).
      SecondaryButton(title: String(localized: "New code")) { Task { await store.create() } }
    case .expired:
      Text(store.message ?? "")
      PrimaryButton(title: String(localized: "New code")) { Task { await store.create() } }
    case .full, .limit:
      Text(store.message ?? "")
    case .offline, .error:
      StatusBanner(kind: .error, title: store.message ?? "")
      PrimaryButton(title: String(localized: "Try again")) { Task { await store.create() } }
    }
  }
}

// MARK: - K4

/// K4 · Weekly check-in sheet: K4-Ask, K4-Confirm, K4-Done (one-time share offer, D5). Always "Weekly check-in".
struct K4WeeklyCheckInView: View {
  @State private var store: SquadCheckInStore
  @Environment(\.dismiss) private var dismiss

  init(store: SquadCheckInStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) { content }.padding()
      }
      .hearthGround()
      .navigationTitle(Text("Weekly check-in"))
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
      .task { await store.appear() }
      .onChange(of: store.phase) { _, phase in
        if phase == .finished { dismiss() }
      }
    }
  }

  @ViewBuilder private var content: some View {
    switch store.phase {
    case .ask:
      Text("How was your week?").font(.title3.bold()).accessibilityAddTraits(.isHeader)
      ForEach(SquadCheckInAnswer.allCases, id: \.self) { answer in
        SecondaryButton(title: SquadCheckInStore.answerTitle(answer)) { store.choose(answer) }
          .accessibilityLabel(Text(verbatim: SquadCheckInStore.answerSpoken(answer)))
      }
    case .confirm(let answer), .saving(let answer), .failed(let answer, _):
      Text(verbatim: SquadCheckInStore.answerTitle(answer)).font(.title3.bold())
      // Read before Save (wireframes K4 VoiceOver).
      Text(store.confirmLine(answer))
      if let line = store.roughLine(answer) { Text(line).foregroundStyle(.secondaryText) }
      if let error = store.errorText { StatusBanner(kind: .error, title: error) }
      PrimaryButton(
        title: String(localized: "Save"), isLoading: store.phase == .saving(answer)
      ) {
        Task { await store.save() }
      }
      SecondaryButton(title: String(localized: "Change answer"), action: store.back)
    case .done(let offersShare):
      StatusBanner(kind: .success, title: String(localized: "Done for this week."))
      if offersShare {
        Text("Let your squad see how your week went?")
        PrimaryButton(title: String(localized: "Yes")) { Task { await store.acceptShare() } }
        SecondaryButton(title: String(localized: "Not now"), action: store.finish)
      } else {
        PrimaryButton(title: String(localized: "Done"), action: store.finish)
      }
    case .shareFailed:
      StatusBanner(kind: .success, title: String(localized: "Done for this week."))
      if let error = store.errorText { StatusBanner(kind: .error, title: error) }
      PrimaryButton(title: String(localized: "Try again"), isLoading: store.squad.isWorking) {
        Task { await store.acceptShare() }
      }
      SecondaryButton(title: String(localized: "Not now"), action: store.finish)
    case .finished:
      ProgressView()
    }
  }
}

// MARK: - K5

/// K5 · Member sheet: K5-Default (Cheer · Report · Block; Remove for the owner), -CheerSent, -CheerLimit,
/// -ConfirmRemove, -ConfirmBlock, then "Leave the squad" after a block. My own row opens no sheet.
struct K5MemberSheetView: View {
  @State private var store: SquadMemberStore
  @Environment(\.dismiss) private var dismiss

  init(store: SquadMemberStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) { content }.padding()
      }
      .hearthGround()
      .navigationTitle(Text(verbatim: title))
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
      .onChange(of: store.phase) { _, phase in
        if phase == .closed { dismiss() }
      }
    }
    .presentationDetents([.medium, .large])
  }

  private var title: String {
    switch store.phase {
    case .confirmRemove: store.removeTitle
    case .confirmBlock: store.blockTitle
    case .confirmLeave: store.leaveTitle
    default: store.name
    }
  }

  @ViewBuilder private var content: some View {
    switch store.phase {
    case .actions:
      if let notice = store.noticeText {
        StatusBanner(kind: store.notice == .cheerSent ? .success : .info, title: notice)
      }
      PrimaryButton(
        title: String(localized: "Cheer"), isEnabled: store.canCheer, isLoading: store.squad.isWorking
      ) {
        Task { await store.cheer() }
      }
      if store.reportURL != nil {
        SecondaryButton(title: String(localized: "Report")) { Task { await store.report() } }
      }
      SecondaryButton(title: String(localized: "Block"), role: .destructive, action: store.askBlock)
      if store.canRemove {
        SecondaryButton(title: String(localized: "Remove"), role: .destructive, action: store.askRemove)
      }
    case .confirmRemove:
      Text(verbatim: store.removeMessage)
      PrimaryButton(title: String(localized: "Remove"), isLoading: store.squad.isWorking, role: .destructive) {
        Task { await store.confirmRemove() }
      }
      SecondaryButton(title: String(localized: "Cancel"), action: store.cancelConfirm)
    case .confirmBlock:
      Text(verbatim: store.blockMessage)
      PrimaryButton(title: String(localized: "Block"), isLoading: store.squad.isWorking, role: .destructive) {
        Task { await store.confirmBlock() }
      }
      SecondaryButton(title: String(localized: "Cancel"), action: store.cancelConfirm)
    case .blocked:
      StatusBanner(kind: .info, title: store.blockedMessage)
      if let notice = store.noticeText { StatusBanner(kind: .error, title: notice) }
      SecondaryButton(title: String(localized: "Leave the squad"), role: .destructive, action: store.askLeave)
    case .confirmLeave:
      Text(verbatim: store.leaveMessage)
      if let notice = store.noticeText { StatusBanner(kind: .error, title: notice) }
      PrimaryButton(title: String(localized: "Leave"), isLoading: store.squad.isWorking, role: .destructive) {
        Task { await store.leaveAfterBlock() }
      }
      SecondaryButton(title: String(localized: "Cancel"), action: store.cancelLeave)
    case .closed:
      ProgressView()
    }
  }
}

#if DEBUG
  #Preview("K2-Explain") {
    K2StartSquadView(store: SquadStartStore(squad: PreviewData.squadStore(.none), phase: .explain))
  }
  #Preview("K2-NeedsAccount") {
    K2StartSquadView(store: SquadStartStore(squad: PreviewData.squadStore(.none), phase: .needsAccount))
  }
  #Preview("K2-Creating") {
    K2StartSquadView(store: SquadStartStore(squad: PreviewData.squadStore(.none), phase: .creating))
  }
  #Preview("Join-Entry") {
    SquadJoinView(store: SquadJoinStore(squad: PreviewData.squadStore(.none), phase: .entry, code: "K7P2-XQ"))
  }
  #Preview("P4-Squad") {
    SquadJoinView(
      store: SquadJoinStore(squad: PreviewData.squadStore(.none), phase: .confirm(inviter: "Jo")))
  }
  #Preview("P4-InSquad") {
    SquadJoinView(store: SquadJoinStore(squad: PreviewData.squadStore(.none), phase: .inSquad))
  }
  #Preview("P4-Error") {
    SquadJoinView(
      store: SquadJoinStore(
        squad: PreviewData.squadStore(.none), phase: .failed(.invalidCode), code: "K7P2-XQ9M"))
  }
  #Preview("K3-Ready") {
    K3SquadInviteView(
      store: SquadInviteStore(squad: PreviewData.squadStore(.forming), phase: .ready(PreviewData.squadInvite)))
  }
  #Preview("K3-Expired") {
    K3SquadInviteView(store: SquadInviteStore(squad: PreviewData.squadStore(.forming), phase: .expired))
  }
  #Preview("K3-Full") {
    K3SquadInviteView(store: SquadInviteStore(squad: PreviewData.squadStore(.active), phase: .full))
  }
  #Preview("K3-Offline") {
    K3SquadInviteView(store: SquadInviteStore(squad: PreviewData.squadStore(.active), phase: .offline))
  }
  #Preview("K3-Error") {
    K3SquadInviteView(store: SquadInviteStore(squad: PreviewData.squadStore(.active), phase: .error))
  }
  #Preview("K4-Ask") {
    K4WeeklyCheckInView(store: SquadCheckInStore(squad: PreviewData.squadStore(.active)))
  }
  #Preview("K4-Confirm") {
    K4WeeklyCheckInView(
      store: SquadCheckInStore(squad: PreviewData.squadStore(.activeAnswered), phase: .confirm(.rough)))
  }
  #Preview("K4-Done") {
    K4WeeklyCheckInView(
      store: SquadCheckInStore(squad: PreviewData.squadStore(.active), phase: .done(offersShare: true)))
  }
  #Preview("K5-Default") {
    let squad = PreviewData.squadStore(.activeAnswered)
    return K5MemberSheetView(store: SquadMemberStore(squad: squad, member: squad.otherMembers[0]))
  }
  #Preview("K5-CheerSent") {
    let squad = PreviewData.squadStore(.activeAnswered)
    return K5MemberSheetView(
      store: SquadMemberStore(squad: squad, member: squad.otherMembers[0], notice: .cheerSent))
  }
  #Preview("K5-CheerLimit") {
    let squad = PreviewData.squadStore(.activeAnswered)
    return K5MemberSheetView(
      store: SquadMemberStore(squad: squad, member: squad.otherMembers[0], notice: .cheerLimit))
  }
  #Preview("K5-ConfirmRemove") {
    let squad = PreviewData.squadStore(.activeAnswered)
    return K5MemberSheetView(
      store: SquadMemberStore(squad: squad, member: squad.otherMembers[0], phase: .confirmRemove))
  }
  #Preview("K5-ConfirmBlock") {
    let squad = PreviewData.squadStore(.activeAnswered)
    return K5MemberSheetView(
      store: SquadMemberStore(squad: squad, member: squad.otherMembers[0], phase: .confirmBlock))
  }
#endif
