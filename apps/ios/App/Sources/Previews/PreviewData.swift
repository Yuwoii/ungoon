import Foundation
import UngoonCore

// Canned scenarios for #Preview and AppTests only (AppTests build Debug): never in Release builds.
#if DEBUG
  /// Canned app states for `#Preview`s and AppTests. Everything runs on fakes with a fixed clock
  /// (Wed 3 Dec 2026, 14:02 Europe/Zurich). Names (Alex, Sam, Jo, Kim) are invented; no real data.
  enum PreviewData {
    enum Scenario: Hashable {
      /// O1: first launch, intro not finished, Screen Time not asked.
      case fresh
      /// M1-Start: onboarded, no modules, supporting nobody, Screen Time never asked.
      case start
      /// M1-Supporter: no modules, account Alex, partner for Jo (open request) and Kim; Screen Time never
      /// asked.
      case supporter
      /// M1-NeedsAccess: Gambling saved off at Lockdown ("needs access"), Screen Time never approved.
      case needsAccess
      /// M1-NoAccess without modules: approved once, revoked since (red only after a revoke).
      case revokedStart
      /// Social Nudge, Gaming Commit, Gambling Lockdown (locked 30 d), Porn Lockdown; partner Sam.
      case protected
      case repaired
      case notProtected
      case needsRepick
      case noAccess
      case gamingEmpty
      case pendingChange
      case pendingApplied
      case socialOff
      /// Social Nudge only, no partner, no account.
      case soloSocial
      case lockEnded
      /// Protected + "I'm partner for" Jo and Kim.
      case partnerFor
      case invitePending
      /// M1-UnpairedCard: the four presets, account Alex, no partner any more; Sam unpaired this morning.
      case unpairedCard
      case mutual
      case notificationsOff
      case pairedNoLockdown
      case sosRunning
      case sosResumed
      case sosDone
      /// X3-Saved: four urge sessions this month, three answered: "You got through 2 of 3 urges this month."
      case urgesSaved
      case whyFilled
      /// X4-Media: `whyFilled` plus two photos and a 24-s video on the general why (one with a caption) and one
      /// photo on Gambling's why (in-memory files, see `PreviewData+WhyMedia.swift`).
      case whyMedia
      case checking
      case takeover(TakeoverPhase)
    }

    static let clockNow = FixedClock.reference
    static let day: TimeInterval = 86_400

    static let samID = UUID(uuidString: "6F1C2B9E-2D41-4D2A-9C8B-1A2B3C4D5E01") ?? UUID()
    static let joID = UUID(uuidString: "6F1C2B9E-2D41-4D2A-9C8B-1A2B3C4D5E02") ?? UUID()
    static let kimID = UUID(uuidString: "6F1C2B9E-2D41-4D2A-9C8B-1A2B3C4D5E03") ?? UUID()

    static let alex = Account(displayName: "Alex", method: .apple)
    static let sam = PartnerLink(displayName: "Sam", since: clockNow - 40 * day, isMutual: false)
    static let friendJo = FriendSummary(
      id: joID, displayName: "Jo", isMutual: false, modulesOn: 2, openAlerts: 0)
    static let kim = FriendSummary(
      id: kimID, displayName: "Kim", isMutual: false, modulesOn: 3, openAlerts: 1)

    static let samUnpairedNoticeID =
      UUID(uuidString: "6F1C2B9E-2D41-4D2A-9C8B-1A2B3C4D5E04") ?? UUID()

    /// M1-Supporter: Jo (2 modules on) checked in 2 h ago and has an open 15-minute request; Kim's overview is the
    /// fake default (no module on yet, so no 36 h alert line).
    static var supporterOverviews: [UUID: FriendOverview] {
      [
        joID: FriendOverview(
          friend: friendJo, lastCheckIn: clockNow - 2 * 3600,
          thresholdHours: RuleConstants.heartbeatThresholdHours,
          sharing: .perModule([
            FriendModuleState(
              id: .social, isEnabled: true, level: .nudge, lockedUntil: nil,
              streak: StreakSummary(current: 12, best: 20)),
            FriendModuleState(
              id: .gaming, isEnabled: true, level: .commit, lockedUntil: nil,
              streak: StreakSummary(current: 4, best: 9)),
          ]), openRequest: unlockRequest,
          counts30Days: UnlockCounts(requests: 1, approvals: 0, denials: 0), hardMoments30Days: 0)
      ]
    }
    /// Today 10:15 (the clock reads 14:02).
    static let samUnpairedNotice = PartnerNotice(
      id: samUnpairedNoticeID, counterpartName: "Sam", occurredAt: clockNow - (3 * 3600 + 47 * 60))

    static var invite: Invite {
      Invite(
        code: "Q4ZK8M2T",
        link: URL(string: "https://\(AppBrand.inviteLinkHost)/i/Q4ZK8M2T") ?? URL(filePath: "/"),
        expiresAt: clockNow + day)
    }

    // MARK: Model

    static func model(_ scenario: Scenario, safari: SafariBlockerClients = .fake()) -> AppModel {
      model(scenario, safari: safari) { _, _, _ in }
    }

    /// `model(_:)` with a last change to the stored snapshot (`adjust(&snapshot, now, calendar)`) before the model
    /// reads it.
    static func model(
      _ scenario: Scenario, safari: SafariBlockerClients = .fake(),
      adjust: (inout DeviceSnapshot, Date, Calendar) -> Void
    ) -> AppModel {
      let clock = FixedClock()
      var seed = PreviewSeed(now: clock.now, calendar: clock.calendar)
      seed.apply(scenario)
      seed.snapshot.modules = seed.modules
      seed.snapshot.runtimes = runtimes(for: seed.modules, now: seed.now, calendar: seed.calendar)
      seed.snapshot.streakDays = streaks(for: seed.modules, now: seed.now, calendar: seed.calendar)
      adjust(&seed.snapshot, seed.now, seed.calendar)

      let screenTime = FakeScreenTimeAdapter(
        status: seed.authorization, authorizationResponse: .approved)
      let service = FakePartnerService()
      service.account = seed.account
      service.partnerState = seed.partner
      service.friendList = seed.friends
      service.noticeRows = seed.notices.map { FakePartnerNoticeRow(notice: $0) }
      service.overviews = seed.overviews
      let env = AppEnvironment.fake(
        screenTime: screenTime, partner: service,
        notifications: FakeNotificationPermissionClient(current: seed.notifications), clock: clock,
        media: InMemoryWhyMediaStore(items: seed.media), safari: safari)
      let model = AppModel(environment: env, snapshot: seed.snapshot)
      model.setAccount(seed.account)
      model.setMyPartner(seed.partner)
      for friend in seed.friends { model.addFriend(friend) }

      model.debugSeed(
        authorization: seed.authorization, lastCheck: seed.lastCheck(),
        notificationPermission: seed.notifications, appliedChange: seed.appliedChange,
        sosTimerStart: seed.sosStart, sosTimerResumed: seed.sosResumed,
        takeoverPhase: seed.takeover, isChecking: seed.isChecking, partnerNotices: seed.notices)
      return model
    }

    /// M10-Loaded (R2-5): the protected modules, with 60 days of Gaming history (2 broken days, one of them with
    /// protection off, 2 assisted, 5 off, the rest clean, 2 extensions), two Commit reasons and two unlock requests.
    /// `empty`: no closed day at all (M10-Empty, an install from before any day closed).
    static func streakHistoryModel(empty: Bool = false) -> AppModel {
      model(.protected) { snapshot, now, calendar in
        if empty {
          snapshot.streakDays = [:]
          return
        }
        let today = LocalDay(now, calendar: calendar)
        let days = StreakHistoryBuilder.window(openDay: today, calendar: calendar, length: 60)
        snapshot.streakDays[.gaming] = days.enumerated().map { index, day in
          let back = days.count - index
          switch back {
          case 4: return StreakDay(day: day, outcome: .broken, detail: DayDetail(extensions: 1))
          case 19: return StreakDay(day: day, outcome: .assisted, detail: DayDetail(approvedUnlocks: 1))
          case 26: return StreakDay(day: day, outcome: .broken, detail: DayDetail(protectionOff: true))
          case 27: return StreakDay(day: day, outcome: .assisted, detail: DayDetail(approvedUnlocks: 1))
          case 40...44: return StreakDay(day: day, outcome: .frozen, detail: DayDetail())
          case 12: return StreakDay(day: day, outcome: .broken, detail: DayDetail(extensions: 1))
          default: return StreakDay(day: day, outcome: .clean, detail: DayDetail())
          }
        }
        snapshot.commitReasons = [
          CommitReasonRecord(
            slot: .gaming, text: "finishing a ranked match with Tim", at: now - 1 * Self.day - 3 * 3600,
            isExtension: false),
          CommitReasonRecord(
            slot: .gaming, text: "one more round before dinner, then done", at: now - 4 * Self.day,
            isExtension: true),
        ]
        snapshot.unlockHistory = [
          UnlockRequestRecord(
            slot: .gaming, requestedMinutes: 15, sentAt: now - 2 * Self.day, status: .approved),
          UnlockRequestRecord(
            slot: .gaming, requestedMinutes: 30, sentAt: now - 12 * Self.day, status: .denied),
        ]
      }
    }

    /// B1 previews: the protected Home after iOS expired tokens. Gaming's refresh failed (M1-NeedsRepick through
    /// MO-7), and the TestFlight Debug row shows three expiry messages (counts and dates only).
    static func tokenExpiredModel() -> AppModel {
      let model = model(.protected)
      let at = model.now
      model.debugSeed(
        tokenRepickSlots: [.gaming],
        tokenExpiryLog: TokenExpiryLog(entries: [
          .init(at: at - 6 * 86_400, refreshed: 4, needsRepick: 0),
          .init(at: at - 2 * 86_400, refreshed: 4, needsRepick: 0),
          .init(at: at - 3600, refreshed: 3, needsRepick: 1),
        ]))
      return model
    }

    /// T1 Debug "Block-screen style" set to `variant` (Step 5, Hearth · B · C · Plain; written to the fake App Group key).
    static func shieldStyleModel(_ variant: ShieldStyleVariant) -> AppModel {
      let model = model(.protected)
      model.debugShieldStyleVariant = variant
      return model
    }

    /// The four presets with Phase 0 fake picks (FakeSelection), at the brief's default levels (D5).
    static func standardModules(now: Date, calendar: Calendar) -> [Module] {
      func targets(
        apps: [String], categories: [String] = [], sites: [String] = []
      ) -> ShieldTargetSet {
        var selection = FakeSelection()
        selection.apps = Set(apps)
        selection.categories = Set(categories)
        selection.sites = Set(sites)
        return ShieldTargetSet(opaque: selection.opaque, counts: selection.counts)
      }
      let names = FakeSelection.appNames
      return [
        Module(
          id: .social, targets: targets(apps: Array(names.prefix(5)), categories: ["Category 1"])),
        Module(id: .gaming, targets: targets(apps: Array(names.suffix(4)))),
        Module(
          id: .gambling, targets: targets(apps: Array(names.prefix(2))),
          lockPeriod: try? LockPeriod.make(start: now - 11 * day, days: 30, calendar: calendar)),
        Module(id: .porn, targets: targets(apps: [], sites: FakeSelection.siteNames)),
      ]
    }

    /// Today's counters: 4 Nudge opens on Social (sessions long over), 12 Commit minutes on Gaming.
    static func runtimes(
      for modules: [Module], now: Date, calendar: Calendar
    ) -> [ModuleSlot: ModuleRuntime] {
      var result: [ModuleSlot: ModuleRuntime] = [:]
      for module in modules {
        var runtime = ModuleRuntime(module: module, now: now, calendar: calendar)
        switch module.level {
        case .nudge:
          for minutesAgo in [300, 240, 180, 120] {
            try? runtime.recordNudgeOpen(module: module, now: now - TimeInterval(minutesAgo * 60))
          }
        case .commit:
          runtime.recordAllowanceUsed(minutes: 12)
        case .lockdown:
          break
        }
        result[module.id] = runtime
      }
      return result
    }

    /// Closed clean days per module (Gambling 41, Porn 23, Gaming 12, Social 5).
    static func streaks(
      for modules: [Module], now: Date, calendar: Calendar
    ) -> [ModuleSlot: [StreakDay]] {
      var result: [ModuleSlot: [StreakDay]] = [:]
      for module in modules {
        let count: Int
        switch module.id {
        case .gambling: count = 41
        case .porn: count = 23
        case .gaming: count = 12
        default: count = 5
        }
        result[module.id] = (1...count).compactMap { offset in
          guard let date = calendar.date(byAdding: .day, value: -offset, to: now) else {
            return nil
          }
          return StreakDay(day: LocalDay(date, calendar: calendar), outcome: .clean)
        }
      }
      return result
    }

    // MARK: Stores

    /// M7: a weakening of `slot` (to a lower level and/or a higher Nudge open cap), gated by ChangePolicy.
    static func gateStore(
      _ model: AppModel, slot: ModuleSlot, to level: Level?, openCap: Int? = nil
    ) -> WeakeningGateStore {
      let current = model.modules[slot] ?? .withDefaults(slot)
      var proposed = current
      if let level { proposed.level = level }
      if let openCap { proposed.nudge.openCap = openCap }
      let request = WeakeningRequest(
        current: current, proposed: proposed, gate: model.gate(for: proposed))
      return WeakeningGateStore(app: model, request: request)
    }

    /// X1-Shield-*: Get help for a fresh "Get help" hand-off from `slot`'s block screen (nil = no slot, PF-09).
    /// `capReached` lowers the Nudge module's daily cap to today's opens (X1-Shield-CapReached).
    static func getHelpStore(
      _ scenario: Scenario, slot: ModuleSlot?, capReached: Bool = false, openToo: Bool = false
    ) -> GetHelpStore {
      let model = model(scenario)
      if capReached, let slot, var module = model.modules[slot] {
        module.nudge.openCap = max(1, model.runtime(for: slot).usage.nudgeOpens)
        model.setUpModules([module])
      }
      // X1-Shield-OpenToo: another app of the module was opened; this hand-off's app is still blocked.
      if openToo, let slot { model.debugSeedNudgeOpen(slot, target: Data([0x01])) }
      let handoff = ShieldHandoff(slot: slot, target: openToo ? Data([0x02]) : nil, at: model.now)
      return GetHelpStore(app: model, context: HelpContext(origin: .shield(handoff)))
    }

    /// X1-Home-* (and X2, X3, X5): Get help from Home, Settings, M2 or M7 (`origin`), on `phase` (nil = X1, or X2
    /// when the scenario has a running urge guide).
    static func helpStore(
      _ scenario: Scenario, origin: HelpOrigin = .home, phase: GetHelpStore.Phase? = nil
    ) -> GetHelpStore {
      GetHelpStore(app: model(scenario), context: HelpContext(origin: origin), phase: phase)
    }

    enum NudgePauseState: Hashable { case breathing, ready, done }

    /// S10 for Social (Nudge) in the protected scenario. `.ready` moves the preview clock past the pause.
    static func nudgePauseStore(_ state: NudgePauseState) -> NudgePauseStore {
      let model = model(.protected)
      let handoff = ShieldHandoff(slot: .social, at: model.now)
      switch state {
      case .breathing:
        return NudgePauseStore(app: model, handoff: handoff)
      case .ready:
        let store = NudgePauseStore(app: model, handoff: handoff)
        (model.env.clock as? FixedClock)?.advance(by: TimeInterval(store.pauseSeconds))
        return store
      case .done:
        let session = OpenedSession(
          slot: .social, kind: .nudge,
          until: model.now + TimeInterval(RuleConstants.nudgeSessionMinutes * 60))
        return NudgePauseStore(app: model, handoff: handoff, phase: .done(session))
      }
    }

    enum CommitReasonState: Hashable {
      case cooling, coolingTyping, coolingReady, coolingTooShort, entry, tooShort, done,
        allowanceUsed
    }

    /// S6 for Gaming (Commit) in the protected scenario. The wait is started (and, past S6-Cooling, over).
    static func commitReasonStore(_ state: CommitReasonState) -> CommitReasonStore {
      let model = model(.protected)
      let handoff = ShieldHandoff(slot: .gaming, at: model.now)
      model.startCommitWait(.gaming)
      let clock = model.env.clock as? FixedClock
      func waitOut() {
        let left = model.runtime(for: .gaming).cooldown?.remainingSeconds(at: model.now) ?? 0
        clock?.advance(by: TimeInterval(left))
      }
      switch state {
      case .cooling:
        clock?.advance(by: 12)
        return CommitReasonStore(app: model, handoff: handoff)
      case .coolingTyping:
        // Issue 11 §3: the field is editable while the wait runs.
        clock?.advance(by: 12)
        return CommitReasonStore(app: model, handoff: handoff, reason: "ranked")
      case .coolingReady:
        // The reason is long enough, only the wait is missing: the button is still off.
        clock?.advance(by: 12)
        return CommitReasonStore(
          app: model, handoff: handoff, reason: "ranked match with Tim, then bed")
      case .coolingTooShort:
        clock?.advance(by: 12)
        let store = CommitReasonStore(app: model, handoff: handoff, reason: "bored")
        store.reasonFieldLostFocus()
        return store
      case .entry:
        waitOut()
        return CommitReasonStore(
          app: model, handoff: handoff, reason: "ranked match with Tim, then bed")
      case .tooShort:
        waitOut()
        let store = CommitReasonStore(app: model, handoff: handoff, reason: "bored")
        // S6-TooShort shows only after the field lost focus (never while typing).
        store.reasonFieldLostFocus()
        return store
      case .done, .allowanceUsed:
        let extended = state == .allowanceUsed
        let minutes =
          extended ? RuleConstants.commitExtensionMinutes : RuleConstants.commitSessionMaxMinutes
        let session = OpenedSession(
          slot: .gaming, kind: .commit, until: model.now + TimeInterval(minutes * 60),
          isExtension: extended)
        return CommitReasonStore(app: model, handoff: handoff, phase: .done(session))
      }
    }

  }

  // MARK: Partner side

  extension PreviewData {
    static var unlockRequest: PartnerRequest {
      PartnerRequest(
        id: UUID(uuidString: "0B5C6E7F-1111-4A2A-8C8B-1A2B3C4D5E10") ?? UUID(), requesterName: "Jo",
        slot: .gaming,
        kind: .unlock(minutes: 15, reason: .work), sentAt: clockNow - 120,
        expiresAt: clockNow - 120 + RuleConstants.unlockRequestExpirySeconds)
    }

    static var weakeningRequest: PartnerRequest {
      PartnerRequest(
        id: UUID(uuidString: "0B5C6E7F-2222-4A2A-8C8B-1A2B3C4D5E11") ?? UUID(), requesterName: "Jo",
        slot: .gambling, kind: .weakening(change: .lowerLevel, from: .lockdown, to: .commit),
        sentAt: clockNow - 600,
        expiresAt: clockNow - 600 + RuleConstants.lockdownWeakeningDelaySeconds)
    }

    /// P6-Weakening without a target level: shown by the KIND of change only.
    static var weakeningKindRequest: PartnerRequest {
      var request = weakeningRequest
      request.kind = .weakening(change: .removeTargets, from: .lockdown, to: nil)
      return request
    }

    /// PA-8: a request of a friend who does not share module kinds.
    static func undisclosed(_ request: PartnerRequest) -> PartnerRequest {
      var request = request
      request.slot = nil
      if case .weakening = request.kind { request.kind = .weakening(change: nil, from: nil, to: nil) }
      return request
    }

    static func overview(_ variant: FriendOverviewStore.Variant) -> FriendOverview {
      let rows = [
        FriendModuleState(
          id: .social, isEnabled: variant != .empty, level: .nudge, lockedUntil: nil,
          streak: StreakSummary(current: 12, best: 20)),
        FriendModuleState(
          id: .gambling, isEnabled: variant != .empty, level: .lockdown,
          lockedUntil: clockNow + 90 * day,
          streak: StreakSummary(current: 41, best: 41)),
        FriendModuleState(
          id: .custom1, isEnabled: variant != .empty, level: .commit, lockedUntil: nil,
          streak: StreakSummary(current: 3, best: 9)),
      ]
      let sharing: FriendSharing =
        variant == .overallOnly
        ? .overallOnly(isProtected: true, modulesOn: 3, bestStreak: 41) : .perModule(rows)
      return FriendOverview(
        friend: friendJo,
        lastCheckIn: variant == .stale ? clockNow - 40 * 3600 : clockNow - 2 * 3600,
        thresholdHours: RuleConstants.heartbeatThresholdHours,
        sharing: sharing, openRequest: variant == .loaded ? unlockRequest : nil,
        counts30Days: UnlockCounts(requests: 4, approvals: 3, denials: 1), hardMoments30Days: 2)
    }

    static func overviewStore(_ variant: FriendOverviewStore.Variant) -> FriendOverviewStore {
      FriendOverviewStore(
        app: model(.partnerFor), friend: friendJo, phase: .loaded(overview(variant)))
    }

    static func alertsStore(_ kind: PartnerAlertKind?) -> AlertsStore {
      let alerts =
        kind.map { [PartnerAlert(id: UUID(), friendName: "Jo", kind: $0, at: clockNow - 3600)] }
        ?? []
      return AlertsStore(app: model(.partnerFor), friend: friendJo, alerts: alerts)
    }

    // MARK: M9 · Web blocking

    enum WebBlockingState: String, CaseIterable, Hashable {
      case defaultPorn, defaultGambling, defaultCustom, listCapped, invalidDomain, ownSitesFull
      case noAccessRevoked, noAccessNever
    }

    /// A bundled-list stand-in: `count` fake domains, List v1 checked 5 Dec 2026 (the real file is read on the Mac).
    static func gamblingList(count: Int = 40) -> BundledGamblingList.Loaded {
      let domains = (1...max(1, count)).map { "casino\($0).example" }
      return BundledGamblingList.Loaded(
        domains: domains,
        summary: GamblingListSummary(
          version: 1, checked: "2026-12-05", count: min(count, WebFilterPlanner.gamblingDomainCap)),
        problem: nil)
    }

    /// M9 in each state. Own sites are invented `.example` names (never real data).
    static func webBlockingStore(_ state: WebBlockingState) -> WebBlockingStore {
      switch state {
      case .defaultPorn:
        return WebBlockingStore(app: model(.protected), slot: .porn, gamblingList: gamblingList())
      case .defaultGambling:
        let app = model(.protected)
        if var gambling = app.modules[.gambling] {
          gambling.webFilter.customDomains = ["bet-example.com"]
          app.setUpModules([gambling])
        }
        return WebBlockingStore(app: app, slot: .gambling, gamblingList: gamblingList())
      case .defaultCustom:
        let app = model(.protected)
        var custom = Module.withDefaults(.custom1)
        custom.customLabel = "Shopping"
        custom.level = .commit
        custom.webFilter.customDomains = ["shop-example.com", "deals.example"]
        app.setUpModules([custom])
        return WebBlockingStore(app: app, slot: .custom1, gamblingList: gamblingList())
      case .listCapped:
        return WebBlockingStore(
          app: model(.protected), slot: .gambling, gamblingList: gamblingList(count: 62))
      case .invalidDomain:
        let draft = "https://example.com/poker"
        return WebBlockingStore(
          app: model(.protected), slot: .porn, gamblingList: gamblingList(), draft: draft,
          addError: .invalid(suggestion: DomainValidator.suggestion(for: draft)))
      case .ownSitesFull:
        // Step 7: the shared cap is 500 (the first 10 in Screen Time, the rest in the Safari list only).
        let app = model(.protected)
        app.updateOwnSites { list in
          for index in 1...SafariBlockerRules.ownSiteCap {
            list.append("site\(index).example", to: .porn)
          }
        }
        return WebBlockingStore(app: app, slot: .porn, gamblingList: gamblingList())
      case .noAccessRevoked:
        return WebBlockingStore(app: model(.noAccess), slot: .porn, gamblingList: gamblingList())
      case .noAccessNever:
        return WebBlockingStore(
          app: model(.needsAccess), slot: .gambling, gamblingList: gamblingList())
      }
    }
  }
#endif
