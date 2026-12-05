import Foundation
import UngoonCore

// Canned scenarios for #Preview and AppTests only (AppTests build Debug): never in Release builds.
#if DEBUG
  /// The inputs of one canned scenario: `apply(_:)` fills them, `PreviewData.model(_:)` turns them
  /// into an `AppModel` on fakes.
  struct PreviewSeed {
    typealias ShieldMap = (ExpectedShield) -> AppliedShield?

    let now: Date
    let calendar: Calendar
    var snapshot = DeviceSnapshot()
    var authorization: ScreenTimeAuthorization = .approved
    var partner: MyPartnerState = .none
    var account: Account?
    var friends: [FriendSummary] = []
    var notices: [PartnerNotice] = []
    var overviews: [UUID: FriendOverview] = [:]
    var notifications: NotificationPermission = .allowed
    var modules: [Module] = []
    var applied: ShieldMap = PreviewSeed.fullyApplied
    var appliedBefore: ShieldMap?
    var appliedChange: PendingChange?
    var sosStart: Date?
    var sosResumed = false
    var takeover: TakeoverPhase?
    var isChecking = false
    /// SO-3: the why-media files (in memory) for `snapshot.whyMedia`.
    var media: [UUID: InMemoryWhyMediaStore.Item] = [:]

    init(now: Date, calendar: Calendar) {
      self.now = now
      self.calendar = calendar
      snapshot.onboardingComplete = true
      snapshot.everApproved = true
    }

    /// Every expected shield is applied exactly as expected.
    nonisolated static func fullyApplied(_ shield: ExpectedShield) -> AppliedShield? {
      AppliedShield(
        slot: shield.slot, counts: shield.targets.counts,
        webFilterApplied: shield.webFilter.isActive)
    }

    mutating func apply(_ scenario: PreviewData.Scenario) {
      switch scenario {
      case .fresh, .start, .supporter, .needsAccess, .revokedStart, .soloSocial,
        .invitePending, .unpairedCard:
        applyWithoutPartner(scenario)
      case .protected, .repaired, .notProtected, .needsRepick, .noAccess, .checking, .takeover:
        standard()
        applyShieldState(scenario)
      case .gamingEmpty, .pendingChange, .pendingApplied, .socialOff, .lockEnded,
        .pairedNoLockdown:
        standard()
        applyModuleEdit(scenario)
      case .partnerFor, .mutual, .notificationsOff, .sosRunning, .sosResumed, .sosDone, .urgesSaved,
        .whyFilled, .whyMedia:
        standard()
        applyPartnerOrSOS(scenario)
      }
    }

    /// The four presets, partner Sam, account Alex.
    private mutating func standard() {
      modules = PreviewData.standardModules(now: now, calendar: calendar)
      partner = .paired(PreviewData.sam)
      account = PreviewData.alex
    }

    private mutating func applyWithoutPartner(_ scenario: PreviewData.Scenario) {
      switch scenario {
      case .fresh:
        snapshot.onboardingComplete = false
        snapshot.everApproved = false
        authorization = .notDetermined
        notifications = .notDetermined
      case .start:
        snapshot.everApproved = false
        authorization = .notDetermined
        notifications = .notDetermined
      case .supporter:
        snapshot.everApproved = false
        authorization = .notDetermined
        account = PreviewData.alex
        friends = [PreviewData.friendJo, PreviewData.kim]
        overviews = PreviewData.supporterOverviews
      case .needsAccess:
        snapshot.everApproved = false
        authorization = .notDetermined
        var gambling = Module.withDefaults(.gambling)
        gambling.isEnabled = false
        modules = [gambling]
        snapshot.awaitingAccessSlots = [.gambling]
      case .revokedStart:
        authorization = .denied
        snapshot.revokedAt = now - 2 * 3600
      case .soloSocial:
        modules = socialOnly()
      case .invitePending:
        modules = socialOnly()
        account = PreviewData.alex
        partner = .invitePending(PreviewData.invite)
      case .unpairedCard:
        modules = PreviewData.standardModules(now: now, calendar: calendar)
        account = PreviewData.alex
        notices = [PreviewData.samUnpairedNotice]
      default:
        break
      }
    }

    private mutating func applyShieldState(_ scenario: PreviewData.Scenario) {
      switch scenario {
      case .repaired:
        appliedBefore = { $0.slot == .gaming ? nil : PreviewSeed.fullyApplied($0) }
        snapshot.repairNotice = RepairNotice(slots: [.gaming], at: now - 3600)
        snapshot.repairsThisMonth = [now - 9 * PreviewData.day, now - 3600]
      case .notProtected:
        applied = { $0.slot == .gaming ? nil : PreviewSeed.fullyApplied($0) }
      case .needsRepick:
        applied = { shield in
          AppliedShield(
            slot: shield.slot,
            counts: shield.slot == .gaming ? TargetCounts(applications: 1) : shield.targets.counts,
            webFilterApplied: shield.webFilter.isActive)
        }
      case .noAccess:
        authorization = .denied
        snapshot.revokedAt = now - 2 * 3600
      case .checking:
        isChecking = true
      case .takeover(let phase):
        takeover = phase
        authorization = phase == .restored ? .approved : .denied
      default:
        break
      }
    }

    private mutating func applyModuleEdit(_ scenario: PreviewData.Scenario) {
      switch scenario {
      case .gamingEmpty:
        edit(.gaming) { $0.targets = .empty }
      case .pendingChange:
        if let porn = modules.first(where: { $0.id == .porn }) {
          var proposed = porn
          proposed.level = .commit
          snapshot.pending.submit(
            PendingChange(base: porn, proposed: proposed, requestedAt: now - 5 * 3600 - 20 * 60))
        }
      case .pendingApplied:
        edit(.porn) { $0.level = .commit }
        if let porn = modules.first(where: { $0.id == .porn }) {
          var before = porn
          before.level = .lockdown
          appliedChange = PendingChange(
            base: before, proposed: porn, requestedAt: now - PreviewData.day - 600)
        }
      case .socialOff:
        edit(.social) { $0.isEnabled = false }
      case .lockEnded:
        let start = now - 40 * PreviewData.day
        let ended = try? LockPeriod.make(start: start, days: 30, calendar: calendar)
        edit(.gambling) { $0.lockPeriod = ended }
      case .pairedNoLockdown:
        modules = modules.filter { $0.level != .lockdown }
      default:
        break
      }
    }

    private mutating func applyPartnerOrSOS(_ scenario: PreviewData.Scenario) {
      switch scenario {
      case .partnerFor:
        friends = [PreviewData.friendJo, PreviewData.kim]
      case .mutual:
        var link = PreviewData.sam
        link.isMutual = true
        partner = .paired(link)
        friends = [
          FriendSummary(
            id: PreviewData.samID, displayName: "Sam", isMutual: true, modulesOn: 2, openAlerts: 0)
        ]
      case .notificationsOff:
        friends = [PreviewData.friendJo, PreviewData.kim]
        notifications = .denied
      case .sosRunning:
        sosStart = now - 138
      case .sosResumed:
        sosStart = now - 350
        sosResumed = true
      case .sosDone:
        sosStart = now - TimeInterval(AppModel.urgeTimerSeconds) - 1
      case .urgesSaved:
        // Three answered (two got through), one skipped: "You got through 2 of 3 urges this month."
        snapshot.urgeRecords = [
          UrgeRecord(endedAt: now - 2 * PreviewData.day, outcome: .gotThrough, feeling: .weaker),
          UrgeRecord(endedAt: now - PreviewData.day, outcome: .notThisTime, feeling: .stronger),
          UrgeRecord(endedAt: now - 10_800),
          UrgeRecord(endedAt: now - 5, outcome: .gotThrough),
        ]
      case .whyFilled:
        snapshot.whyNote = "I lost 600 francs in March. I want to save for the flat instead."
        snapshot.moduleWhy = [.gambling: "Every bet is a week of rent."]
      case .whyMedia:
        snapshot.whyNote = "I lost 600 francs in March. I want to save for the flat instead."
        snapshot.moduleWhy = [.gambling: "Every bet is a week of rent."]
        let seeded = PreviewData.whyMediaSeed(now: now)
        snapshot.whyMedia = seeded.refs
        media = seeded.items
      default:
        break
      }
    }

    private func socialOnly() -> [Module] {
      PreviewData.standardModules(now: now, calendar: calendar).filter { $0.id == .social }
    }

    private mutating func edit(_ slot: ModuleSlot, _ change: (inout Module) -> Void) {
      modules = modules.map { module in
        var copy = module
        if copy.id == slot { change(&copy) }
        return copy
      }
    }

    /// The last self-check the model is seeded with: `nil` without access or without modules.
    func lastCheck() -> SelfCheckResult? {
      guard authorization == .approved, !modules.isEmpty else { return nil }
      let expected = ShieldSelfCheck.expectedShields(
        modules: modules, runtimes: snapshot.runtimes, now: now, calendar: calendar)
      func report(_ map: ShieldMap) -> SelfCheckReport {
        var shields: [ModuleSlot: AppliedShield] = [:]
        for (slot, shield) in expected { shields[slot] = map(shield) }
        return ShieldSelfCheck.check(
          expected: expected, applied: shields, authorization: authorization)
      }
      let after = report(applied)
      return SelfCheckResult(at: now - 60, before: appliedBefore.map(report) ?? after, after: after)
    }
  }
#endif
