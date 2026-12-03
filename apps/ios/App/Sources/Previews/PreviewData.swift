import Foundation
import UngoonCore

// Canned scenarios for #Preview and AppTests only (AppTests build Debug): never in Release builds.
#if DEBUG
/// Canned app states for `#Preview`s and AppTests. Everything runs on fakes with a fixed clock
/// (Wed 3 Dec 2026, 14:02 Europe/Zurich). Names (Alex, Sam, Jo, Kim) are invented; no real data.
enum PreviewData {
  enum Scenario: Hashable {
    /// O1–O3: first launch, Screen Time not asked yet.
    case fresh
    /// O3-Resume … O6: approved, nothing set up yet.
    case freshApproved
    /// M1-Empty.
    case empty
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
    case mutual
    case notificationsOff
    case pairedNoLockdown
    case sosRunning
    case sosResumed
    case sosDone
    case whyFilled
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
  static let jo = FriendSummary(
    id: joID, displayName: "Jo", isMutual: false, modulesOn: 2, openAlerts: 0)
  static let kim = FriendSummary(
    id: kimID, displayName: "Kim", isMutual: false, modulesOn: 3, openAlerts: 1)

  static var invite: Invite {
    Invite(
      code: "Q4ZK8M2T",
      link: URL(string: "https://\(AppBrand.inviteLinkHost)/i/Q4ZK8M2T") ?? URL(filePath: "/"),
      expiresAt: clockNow + day)
  }

  // MARK: Model

  static func model(_ scenario: Scenario) -> AppModel {
    let clock = FixedClock()
    let calendar = clock.calendar
    let now = clock.now
    var snapshot = DeviceSnapshot()
    var authorization: ScreenTimeAuthorization = .approved
    var partner: MyPartnerState = .none
    var account: Account?
    var friends: [FriendSummary] = []
    var notifications: NotificationPermission = .allowed
    var modules: [Module] = []
    var applied: ((ExpectedShield) -> AppliedShield?) = { shield in
      AppliedShield(
        slot: shield.slot, counts: shield.targets.counts,
        webFilterApplied: shield.webFilter.isActive)
    }
    var appliedBefore: ((ExpectedShield) -> AppliedShield?)?
    var appliedChange: PendingChange?
    var sosStart: Date?
    var sosResumed = false
    var takeover: TakeoverPhase?
    var isChecking = false

    snapshot.onboardingComplete = true
    snapshot.everApproved = true

    func standard() {
      modules = standardModules(now: now, calendar: calendar)
      partner = .paired(sam)
      account = alex
    }

    switch scenario {
    case .fresh:
      snapshot.onboardingComplete = false
      snapshot.everApproved = false
      authorization = .notDetermined
      notifications = .notDetermined
    case .freshApproved:
      snapshot.onboardingComplete = false
      notifications = .notDetermined
    case .empty:
      break
    case .protected:
      standard()
    case .repaired:
      standard()
      appliedBefore = { $0.slot == .gaming ? nil : applied($0) }
      snapshot.repairNotice = RepairNotice(slots: [.gaming], at: now - 3600)
      snapshot.repairsThisMonth = [now - 9 * day, now - 3600]
    case .notProtected:
      standard()
      applied = { shield in
        shield.slot == .gaming
          ? nil
          : AppliedShield(
            slot: shield.slot, counts: shield.targets.counts,
            webFilterApplied: shield.webFilter.isActive)
      }
    case .needsRepick:
      standard()
      applied = { shield in
        AppliedShield(
          slot: shield.slot,
          counts: shield.slot == .gaming ? TargetCounts(applications: 1) : shield.targets.counts,
          webFilterApplied: shield.webFilter.isActive)
      }
    case .noAccess:
      standard()
      authorization = .denied
      snapshot.revokedAt = now - 2 * 3600
    case .gamingEmpty:
      standard()
      modules = modules.map { module in
        var copy = module
        if copy.id == .gaming { copy.targets = .empty }
        return copy
      }
    case .pendingChange:
      standard()
      if let porn = modules.first(where: { $0.id == .porn }) {
        var proposed = porn
        proposed.level = .commit
        snapshot.pending.submit(
          PendingChange(base: porn, proposed: proposed, requestedAt: now - 5 * 3600 - 20 * 60))
      }
    case .pendingApplied:
      standard()
      modules = modules.map { module in
        var copy = module
        if copy.id == .porn { copy.level = .commit }
        return copy
      }
      if let porn = modules.first(where: { $0.id == .porn }) {
        var before = porn
        before.level = .lockdown
        appliedChange = PendingChange(base: before, proposed: porn, requestedAt: now - day - 600)
      }
    case .socialOff:
      standard()
      modules = modules.map { module in
        var copy = module
        if copy.id == .social { copy.isEnabled = false }
        return copy
      }
    case .soloSocial:
      modules = standardModules(now: now, calendar: calendar).filter { $0.id == .social }
    case .lockEnded:
      standard()
      modules = modules.map { module in
        var copy = module
        if copy.id == .gambling {
          copy.lockPeriod = try? LockPeriod.make(
            start: now - 40 * day, days: 30, calendar: calendar)
        }
        return copy
      }
    case .partnerFor:
      standard()
      friends = [jo, kim]
    case .invitePending:
      modules = standardModules(now: now, calendar: calendar).filter { $0.id == .social }
      account = alex
      partner = .invitePending(invite)
    case .mutual:
      standard()
      var link = sam
      link.isMutual = true
      partner = .paired(link)
      friends = [
        FriendSummary(id: samID, displayName: "Sam", isMutual: true, modulesOn: 2, openAlerts: 0)
      ]
    case .notificationsOff:
      standard()
      friends = [jo, kim]
      notifications = .denied
    case .pairedNoLockdown:
      standard()
      modules = modules.filter { $0.level != .lockdown }
    case .sosRunning:
      standard()
      sosStart = now - 138
    case .sosResumed:
      standard()
      sosStart = now - 350
      sosResumed = true
    case .sosDone:
      standard()
      sosStart = now - TimeInterval(AppModel.urgeTimerSeconds) - 1
    case .whyFilled:
      standard()
      snapshot.whyNote = "I lost 600 francs in March. I want to save for the flat instead."
      snapshot.moduleWhy = [.gambling: "Every bet is a week of rent."]
    case .checking:
      standard()
      isChecking = true
    case .takeover(let phase):
      standard()
      takeover = phase
      authorization = phase == .restored ? .approved : .denied
    }

    snapshot.modules = modules
    snapshot.runtimes = runtimes(for: modules, now: now, calendar: calendar)
    snapshot.streakDays = streaks(for: modules, now: now, calendar: calendar)

    let screenTime = FakeScreenTimeAdapter(status: authorization, authorizationResponse: .approved)
    let service = FakePartnerService()
    service.account = account
    service.partnerState = partner
    service.friendList = friends
    let env = AppEnvironment.fake(
      screenTime: screenTime, partner: service,
      notifications: FakeNotificationPermissionClient(current: notifications), clock: clock)
    let model = AppModel(environment: env, snapshot: snapshot)
    model.setAccount(account)
    model.setMyPartner(partner)
    for friend in friends { model.addFriend(friend) }

    var lastCheck: SelfCheckResult?
    if authorization == .approved, !modules.isEmpty {
      let expected = ShieldSelfCheck.expectedShields(
        modules: modules, runtimes: snapshot.runtimes, now: now, calendar: calendar)
      func report(_ map: (ExpectedShield) -> AppliedShield?) -> SelfCheckReport {
        var shields: [ModuleSlot: AppliedShield] = [:]
        for (slot, shield) in expected { shields[slot] = map(shield) }
        return ShieldSelfCheck.check(
          expected: expected, applied: shields, authorization: authorization)
      }
      let after = report(applied)
      lastCheck = SelfCheckResult(
        at: now - 60, before: appliedBefore.map(report) ?? after, after: after)
    }
    model.debugSeed(
      authorization: authorization, lastCheck: lastCheck, notificationPermission: notifications,
      appliedChange: appliedChange, sosTimerStart: sosStart, sosTimerResumed: sosResumed,
      takeoverPhase: takeover,
      isChecking: isChecking)
    return model
  }

  /// The four presets with Phase 0 fake picks (FakeSelection), at the brief's default levels (D5).
  static func standardModules(now: Date, calendar: Calendar) -> [Module] {
    func targets(apps: [String], categories: [String] = [], sites: [String] = []) -> ShieldTargetSet
    {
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
  static func runtimes(for modules: [Module], now: Date, calendar: Calendar) -> [ModuleSlot:
    ModuleRuntime]
  {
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
  static func streaks(for modules: [Module], now: Date, calendar: Calendar) -> [ModuleSlot:
    [StreakDay]]
  {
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
        guard let date = calendar.date(byAdding: .day, value: -offset, to: now) else { return nil }
        return StreakDay(day: LocalDay(date, calendar: calendar), outcome: .clean)
      }
    }
    return result
  }

  // MARK: Stores

  /// M7: a weakening of `slot` (to a lower level and/or a higher Nudge open cap), gated by ChangePolicy.
  static func gateStore(_ model: AppModel, slot: ModuleSlot, to level: Level?, openCap: Int? = nil)
    -> WeakeningGateStore
  {
    let current = model.modules[slot] ?? .withDefaults(slot)
    var proposed = current
    if let level { proposed.level = level }
    if let openCap { proposed.nudge.openCap = openCap }
    let request = WeakeningRequest(
      current: current, proposed: proposed, gate: model.gate(for: proposed))
    return WeakeningGateStore(app: model, request: request)
  }

  // MARK: Partner side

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
      slot: .gambling, kind: .weakening(from: .lockdown, to: .commit), sentAt: clockNow - 600,
      expiresAt: clockNow - 600 + RuleConstants.lockdownWeakeningDelaySeconds)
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
      friend: jo, lastCheckIn: variant == .stale ? clockNow - 40 * 3600 : clockNow - 2 * 3600,
      thresholdHours: 36,
      sharing: sharing, openRequest: variant == .loaded ? unlockRequest : nil,
      counts30Days: UnlockCounts(requests: 4, approvals: 3, denials: 1), sosSessions30Days: 2)
  }

  static func overviewStore(_ variant: FriendOverviewStore.Variant) -> FriendOverviewStore {
    FriendOverviewStore(app: model(.partnerFor), friend: jo, phase: .loaded(overview(variant)))
  }

  static func alertsStore(_ kind: PartnerAlertKind?) -> AlertsStore {
    let alerts =
      kind.map { [PartnerAlert(id: UUID(), friendName: "Jo", kind: $0, at: clockNow - 3600)] } ?? []
    return AlertsStore(app: model(.partnerFor), friend: jo, alerts: alerts)
  }
}
#endif
