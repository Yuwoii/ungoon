import SwiftUI
import UngoonCore

/// P5 · Friend overview. Never on this screen: app or site names, Custom labels, reasons, minutes used.
struct P5FriendOverviewView: View {
  @State private var store: FriendOverviewStore
  @Environment(\.dismiss) private var dismiss

  init(store: FriendOverviewStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      Group {
        switch store.phase {
        case .loading:
          LoadingRow(verb: String(localized: "Loading…"))
        case .offline:
          StatusBanner(
            kind: .error,
            title: String(localized: "You're offline. Partner features need a connection."))
        case .error:
          StatusBanner(
            kind: .error, title: String(localized: "That didn't work. Try again in a moment."))
        case .loaded(let overview):
          loaded(overview)
        }
        // Also offline or after an error: the way out never depends on the overview (App Review 1.2).
        if store.phase != .loading { leaveSection }
      }
      .hearthRows()
    }
    .hearthGround()
    .navigationTitle(Text(verbatim: store.friend.displayName))
    .navigationBarTitleDisplayMode(.inline)
    .task {
      if store.phase == .loading { await store.load() }
    }
    .refreshable { await store.load() }
    .onChange(of: store.didStop) { _, didStop in
      if didStop { dismiss() }
    }
    .sheet(item: $store.openRequest) { request in
      P6RequestDecisionView(store: RequestDecisionStore(app: store.app, request: request))
        .holdsPartnerConsent()
    }
    .background {
      // P10-Ask before the PA-7 request goes out (its own anchor: two sheets on one view).
      Color.clear.sheet(isPresented: $store.isAskingKinds) {
        ModuleKindsAskView(
          store: ModuleKindsAskStore(
            app: store.app, context: .askBack(name: store.friend.displayName))
        ) {
          store.isAskingKinds = false
          Task { await store.askBack() }
        }
        .holdsPartnerConsent()
      }
    }
  }

  /// PA-5 from the supporting side, and Report.
  private var leaveSection: some View {
    Section {
      if let error = store.stopError { StatusBanner(kind: .error, title: error) }
      if store.reportURL != nil {
        Button {
          Task { await store.report() }
        } label: {
          Text("Report a problem").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
      }
      Button(role: .destructive, action: store.stopTapped) {
        Text(verbatim: store.stopTitle)
          .foregroundStyle(Color.errorText)
          .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
      }
      .disabled(store.isStopping)
      .confirmationDialog(
        Text(verbatim: store.stopTitle), isPresented: $store.isConfirmingStop, titleVisibility: .visible
      ) {
        Button(role: .destructive) {
          Task { await store.stop() }
        } label: {
          Text("Unpair")
        }
      } message: {
        Text(verbatim: store.stopMessage)
      }
    }
  }

  @ViewBuilder private func loaded(_ overview: FriendOverview) -> some View {
    let name = store.friend.displayName
    Section {
      if store.variant == .stale {
        StatusBanner(
          kind: .warning,
          title: String(localized: "No check-in for \(String(store.silentHours)) h."),
          message: String(localized: "The app may have been removed, or the phone is off."))
      }
      Text(store.lastCheckInText(overview))
      // TA-3: the fixed 36 h alert, shown as information only (nothing to change, no timing promised). Hidden
      // with no module on: then no alert is ever sent (decision 3a), and the section below says so.
      if overview.hasEnabledModules {
        Text("You're alerted if there's no check-in for \(String(overview.thresholdHours)) h")
          .foregroundStyle(.secondaryText)
      }
    }
    switch overview.sharing {
    case .overallOnly(let isProtected, let modulesOn, let best):
      Section {
        ProtectionDot(status: isProtected ? .protected : .notProtected)
        Text("\(modulesOn) modules on · best streak \(String(best)) d")
        Text("\(name) shares only an overall state.").foregroundStyle(.secondaryText)
      }
    case .perModule(let rows):
      Section {
        if store.variant == .empty {
          Text("\(name) hasn't turned on any modules yet.")
        } else {
          ForEach(rows) { row in
            // P5-Stale "greyed": the row text in `secondaryText` (4.5:1 or more on the card), never an opacity,
            // which took it to 4.0:1 and the "until" line to 2.1:1, past what Increase Contrast can fix. The level
            // badge keeps its own tokens; the header says the state is the last known one.
            FriendModuleRow(row: row, calendar: store.app.calendar)
              .foregroundStyle(store.variant == .stale ? Color.secondaryText : Color.bodyText)
          }
        }
      } header: {
        if store.variant == .stale {
          Text("Last known state").foregroundStyle(.secondaryText)
        }
      }
    }
    // PA-7: "Ask {name} to be my partner too" (also on P1), or the waiting line once asked.
    if store.offersPartnerBack || store.askedBackDetail != nil || store.askBackError != nil {
      Section {
        if let waiting = store.askedBackDetail {
          Text(waiting).foregroundStyle(.secondaryText)
        } else if store.offersPartnerBack {
          SecondaryButton(title: store.askBackTitle, action: store.askBackTapped)
        }
        if let error = store.askBackError {
          StatusBanner(kind: .error, title: error)
        }
      }
    }
    if let request = overview.openRequest {
      Section {
        Button {
          store.openRequest = request
        } label: {
          Label {
            Text(PartnerRequestText.line(request))
          } icon: {
            Image(systemName: "hourglass")
          }
          .frame(minHeight: 44)
        }
      }
    }
    Section {
      NavigationLink {
        P7AlertsView(store: AlertsStore(app: store.app, friend: store.friend))
      } label: {
        Text("Alerts")
      }
      Text(
        """
        30 days: requests \(String(overview.counts30Days.requests)) · approved \
        \(String(overview.counts30Days.approvals)) · denied \(String(overview.counts30Days.denials))
        """
      )
      Text("Hard moments \(String(overview.hardMoments30Days))")
      ShareLink(item: store.messageText) {
        Text("Message \(name)").frame(minHeight: 44)
      }
    }
  }
}

/// "Gambling  LOCKDOWN  41 d (41)  until 3 Mar 2027": one VoiceOver element.
struct FriendModuleRow: View {
  let row: FriendModuleState
  let calendar: Calendar

  var body: some View {
    ReflowRow {
      VStack(alignment: .leading, spacing: 4) {
        ReflowStack(stackedSpacing: 4) {
          Text(ModuleText.partnerFacingName(row.id)).font(.headline)
          if row.isEnabled {
            LevelBadge(level: row.level)
          } else {
            Text("off").foregroundStyle(.secondaryText)
          }
        }
        if row.isEnabled { LevelDescription(level: row.level) }
        if let until = row.lockedUntil {
          Text("until \(Fmt.day(until, calendar))").font(.subheadline).foregroundStyle(
            .secondaryText)
        }
      }
    } trailing: {
      if row.isEnabled {
        Text("\(String(row.streak.current)) d (\(String(row.streak.best)))").monospacedDigit()
      }
    }
    .frame(minHeight: 44)
    .accessibilityElement(children: .combine)
  }
}

/// P6 · Request decision (partner side).
struct P6RequestDecisionView: View {
  @State private var store: RequestDecisionStore
  @Environment(\.dismiss) private var dismiss

  init(store: RequestDecisionStore) {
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
            Text("Close")
          }
        }
      }
    }
  }

  /// PA-8: the friend doesn't share module kinds. The whole request as one sentence, and what that means.
  @ViewBuilder private func undisclosed(_ sentence: String) -> some View {
    Text(sentence).font(.title3.bold())
    Text(store.undisclosedNote).foregroundStyle(.secondaryText)
  }

  private var title: Text {
    store.isWeakening ? Text("Change request") : Text("Unlock request")
  }

  @ViewBuilder private var content: some View {
    let name = store.request.requesterName
    switch store.phase {
    case .open, .sending, .error:
      switch store.request.kind {
      case .unlock(let minutes, _):
        if let sentence = store.undisclosedSentence {
          undisclosed(sentence)
        } else {
          Text("\(name) asks to unlock").font(.headline)
          if let reason = store.reasonText {
            Text("\(store.moduleName) for \(String(minutes)) min · \(reason)").font(.title3.bold())
          } else {
            Text("\(store.moduleName) for \(String(minutes)) min").font(.title3.bold())
          }
        }
        Text(store.sentText).foregroundStyle(.secondaryText)
        TimelineView(.periodic(from: .now, by: 60)) { _ in
          let left = Int(store.request.expiresAt.timeIntervalSince(store.app.now))
          Text("\(Fmt.duration(seconds: left)) left to answer").foregroundStyle(.secondaryText)
        }
        PrimaryButton(
          title: String(localized: "Approve \(String(minutes)) min"),
          isLoading: store.phase == .sending
        ) {
          Task { await store.approve() }
        }
        Menu {
          ForEach(RuleConstants.unlockDurationsMinutes, id: \.self) { value in
            Button {
              Task { await store.approve(minutes: value) }
            } label: {
              Text("\(String(value)) min")
            }
          }
        } label: {
          Text("Approve for…").frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityLabel(Text("Approve for, menu, 5, 15, 30 or 60 minutes"))
        SecondaryButton(title: String(localized: "Deny"), role: .destructive) {
          Task { await store.deny() }
        }
        Text("You'll never see which app.").font(.footnote).foregroundStyle(.secondaryText)
      case .weakening(let change, let from, let to):
        if let sentence = store.undisclosedSentence {
          undisclosed(sentence)
        } else if let from, let to {
          Text("\(name) wants to make \(store.moduleName) less strict:").font(.headline)
          ReflowStack {
            LevelBadge(level: from)
            Image(systemName: "arrow.right").accessibilityLabel(Text("to"))
            LevelBadge(level: to)
          }
          // Issue 11 §4: what the level they are asking for means, under its name.
          LevelDescription(level: to)
        } else {
          // No target level (every kind but `lower_level`): the kind of change only, never its target.
          Text(store.weakeningSentence(change: change)).font(.headline)
          if let from { LevelBadge(level: from) }
        }
        PrimaryButton(title: String(localized: "Approve"), isLoading: store.phase == .sending) {
          Task { await store.approve() }
        }
        SecondaryButton(title: String(localized: "Deny"), role: .destructive) {
          Task { await store.deny() }
        }
        Text("If you don't answer, nothing changes.").font(.footnote).foregroundStyle(
          .secondaryText)
      }
      if case .error(let message) = store.phase {
        StatusBanner(kind: .error, title: message)
      }
    case .answered(let message):
      StatusBanner(kind: .success, title: message)
    case .expired:
      Text(
        """
        This request expired at \(Fmt.time(store.request.expiresAt, store.app.calendar)) or was \
        withdrawn. Nothing to do.
        """
      )
    }
  }
}

/// P7 · Alerts feed.
struct P7AlertsView: View {
  @State private var store: AlertsStore

  init(store: AlertsStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      Group {
        if let error = store.errorText {
          StatusBanner(kind: .error, title: error)
        }
        if store.alerts.isEmpty, !store.isLoading {
          Text("No alerts. Quiet is good.").foregroundStyle(.secondaryText)
        }
        ForEach(store.alerts) { alert in
          VStack(alignment: .leading, spacing: 8) {
            // The timestamp sits beside the sentence only while both fit on one line; otherwise under it.
            ReflowRow(verticalAlignment: .top) {
              HStack(alignment: .top) {
                Image(systemName: store.symbol(alert)).accessibilityHidden(true)
                Text(store.sentence(alert))
              }
            } trailing: {
              Text(Fmt.dayTime(alert.at, store.app.calendar)).font(.caption).foregroundStyle(
                .secondaryText)
            }
            .accessibilityElement(children: .combine)
            if store.messageIsPrimary(alert) {
              // P7-SOS: `[[ Message Alex ]]`, the primary button, as P3's "Share invite".
              ShareLink(item: store.messageText) {
                Text("Message \(alert.friendName)")
                  .foregroundStyle(PrimaryButton.labelColor(isEnabled: true))
                  .frame(maxWidth: .infinity, minHeight: 44)
              }
              .buttonStyle(.borderedProminent)
              // `brand.onPrimary` on Sage, as `PrimaryButton` (6.2:1 or more in every appearance, §2.2).
              .tint(Color.brand(HearthPaint.primaryButton.fill))
            } else if store.offersMessage(alert) {
              ShareLink(item: store.messageText) {
                Text("Message \(alert.friendName)").frame(minHeight: 44)
              }
              .buttonStyle(.bordered)
            }
          }
        }
      }
      .hearthRows()
    }
    .hearthGround()
    .navigationTitle(Text("Alerts"))
    .navigationBarTitleDisplayMode(.inline)
    .task { if store.alerts.isEmpty { await store.load() } }
    .refreshable { await store.load() }
  }
}

/// P8 · Unpair.
struct P8UnpairView: View {
  @State private var store: UnpairStore
  @Environment(\.dismiss) private var dismiss
  /// P8-Done's "Invite a partner": the presenter swaps this sheet for the invite (P1). Nil: a plain "Done".
  let onInvite: (() -> Void)?

  init(store: UnpairStore, onInvite: (() -> Void)? = nil) {
    _store = State(initialValue: store)
    self.onInvite = onInvite
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) { content }
          .padding()
      }
      .hearthGround()
      // P8-Done: the question is answered and there is nothing left to cancel (06 Wireframes header "Partner").
      .navigationTitle(
        store.phase == .done ? Text("Partner") : Text("Unpair from \(store.partnerName)?")
      )
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        if store.phase == .done {
          if onInvite != nil {
            ToolbarItem(placement: .confirmationAction) {
              Button {
                dismiss()
              } label: {
                Text("Done")
              }
            }
          }
        } else {
          ToolbarItem(placement: .cancellationAction) {
            Button {
              dismiss()
            } label: {
              Text("Cancel")
            }
          }
        }
      }
    }
  }

  @ViewBuilder private var content: some View {
    switch store.phase {
    case .confirm, .working, .error:
      Text(
        """
        \(store.partnerName) will be told that you unpaired. They won't get your requests or alerts any \
        more. You can pair again later.
        """
      )
      lockdownNotice
      if store.phase == .error {
        StatusBanner(kind: .error, title: String(localized: "Couldn't unpair. Try again."))
      }
      PrimaryButton(
        title: String(localized: "Unpair"), isLoading: store.phase == .working, role: .destructive
      ) {
        Task { await store.unpair() }
      }
      .accessibilityLabel(Text("Unpair from \(store.partnerName)"))
    case .done:
      StatusBanner(
        kind: .success,
        title: String(
          localized: "You're no longer paired with \(store.partnerName). They were told."))
      lockdownNotice
      if let onInvite {
        PrimaryButton(title: String(localized: "Invite a partner"), action: onInvite)
      } else {
        PrimaryButton(title: String(localized: "Done")) { dismiss() }
      }
    }
  }

  /// LV-12: what unpairing leaves as it is. Information, not a gate. As drawn in P8-Lockdown (build 8): the
  /// Lockdown notice with its full explanation first, then the pending-change line.
  @ViewBuilder private var lockdownNotice: some View {
    if let notice = store.lockdownNotice {
      StatusBanner(kind: .info, title: notice, message: store.lockdownExplanation)
    }
    if let pending = store.pendingNotice {
      StatusBanner(kind: .info, title: pending)
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("P5-Loaded") {
    PreviewData.overviewPreview(.loaded)
  }

  #Preview("P5-Stale") {
    PreviewData.overviewPreview(.stale)
  }

  #Preview("P5-OverallOnly") {
    PreviewData.overviewPreview(.overallOnly)
  }

  #Preview("P5-Empty") {
    PreviewData.overviewPreview(.empty)
  }

  #Preview("P6-Unlock") {
    P6RequestDecisionView(
      store: RequestDecisionStore(
        app: PreviewData.model(.partnerFor), request: PreviewData.unlockRequest))
  }

  #Preview("P6-Weakening") {
    P6RequestDecisionView(
      store: RequestDecisionStore(
        app: PreviewData.model(.partnerFor), request: PreviewData.weakeningRequest))
  }

  #Preview("P6-Weakening-Kind") {
    P6RequestDecisionView(
      store: RequestDecisionStore(
        app: PreviewData.model(.partnerFor), request: PreviewData.weakeningKindRequest))
  }

  #Preview("P6-Unlock · no consent") {
    P6RequestDecisionView(
      store: RequestDecisionStore(
        app: PreviewData.model(.partnerFor),
        request: PreviewData.undisclosed(PreviewData.unlockRequest)))
  }

  #Preview("P6-Weakening · no consent") {
    P6RequestDecisionView(
      store: RequestDecisionStore(
        app: PreviewData.model(.partnerFor),
        request: PreviewData.undisclosed(PreviewData.weakeningRequest)))
  }

  #Preview("P6-Answered") {
    P6RequestDecisionView(
      store: RequestDecisionStore(
        app: PreviewData.model(.partnerFor), request: PreviewData.unlockRequest,
        phase: .answered("You approved 15 min at 14:04.")))
  }

  #Preview("P6-Expired") {
    P6RequestDecisionView(
      store: RequestDecisionStore(
        app: PreviewData.model(.partnerFor), request: PreviewData.unlockRequest, phase: .expired))
  }

  #Preview("P7-Revoked") { PreviewData.alertsPreview(.revoked) }
  #Preview("P7-Silent") { PreviewData.alertsPreview(.silent(hours: 36)) }
  #Preview("P7-BackOnline") { PreviewData.alertsPreview(.backOnline) }
  #Preview("P7-WebBlockerOff") { PreviewData.alertsPreview(.webBlockerOff) }
  #Preview("P7-Restored") { PreviewData.alertsPreview(.restored) }
  #Preview("P7-Weakened") {
    PreviewData.alertsPreview(.weakened(slot: .gambling, from: .lockdown, to: .commit))
  }
  #Preview("P7-WeakeningStarted") {
    PreviewData.alertsPreview(
      .weakeningStarted(
        slot: .porn, from: .lockdown, to: .commit, appliesAt: FixedClock.reference + 86_400))
  }
  #Preview("P7-Weakened · no consent") { PreviewData.alertsPreview(.weakenedUndisclosed) }
  #Preview("P7-SOS") { PreviewData.alertsPreview(.sos) }
  #Preview("P7-Unpaired") { PreviewData.alertsPreview(.unpaired) }
  #Preview("P7-Empty") { PreviewData.alertsPreview(nil) }

  #Preview("P8-Immediate") {
    P8UnpairView(store: UnpairStore(app: PreviewData.model(.pairedNoLockdown)))
  }

  #Preview("P8-Lockdown") {
    P8UnpairView(store: UnpairStore(app: PreviewData.model(.protected)))
  }

  #Preview("P8-Error") {
    P8UnpairView(store: UnpairStore(app: PreviewData.model(.pairedNoLockdown), phase: .error))
  }

  #Preview("P8-Done") {
    P8UnpairView(store: UnpairStore(app: PreviewData.model(.protected), phase: .done), onInvite: {})
  }
#endif
