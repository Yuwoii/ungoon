import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Improvement Round 1 Step 2, slice 2C: fixed 36 h check-in (TA-3), the check-in reminder on the phone (TA-3a)
/// and the best-effort background check-in (TA-3b).
@MainActor
@Suite("TA-3a check-in reminder")
struct CheckInReminderTests {
  @Test("A successful heartbeat schedules one reminder at last heartbeat + 30 h")
  func scheduledAtThirtyHours() async {
    let harness = await Harness.protected()
    #expect(harness.partner.sentHeartbeats.count == 1)
    let pending = harness.reminders.pending[CheckInReminder.id]
    #expect(pending?.delay == TimeInterval(30 * 3600))
    #expect(pending?.delay == TimeInterval(RuleConstants.checkInReminderOffsetHours) * 3600)
    #expect(pending?.body == "Open \(AppBrand.name) so Sam knows you're okay.")
  }

  @Test("Each heartbeat replaces the reminder; it is never duplicated")
  func replacedNotDuplicated() async {
    let harness = await Harness.protected()
    harness.clock.advance(by: 3600)
    await harness.model.refresh()
    harness.clock.advance(by: 3600)
    await harness.model.refresh()
    #expect(harness.partner.sentHeartbeats.count == 3)
    #expect(harness.reminders.replaced.count == 3)
    #expect(harness.reminders.pending.count == 1)
    #expect(Set(harness.reminders.replaced.map(\.id)) == [CheckInReminder.id])
  }

  @Test("A failed heartbeat leaves the earlier reminder as it was")
  func failedHeartbeatKeepsReminder() async {
    let harness = await Harness.protected()
    harness.partner.isOffline = true
    harness.clock.advance(by: 3600)
    await harness.model.refresh()
    #expect(harness.partner.sentHeartbeats.count == 1)
    #expect(harness.reminders.replaced.count == 1)
    #expect(harness.reminders.pending[CheckInReminder.id] != nil)
  }

  @Test("No reminder without a partner")
  func noneWhenUnpaired() async {
    let harness = await Harness.protected(paired: false)
    #expect(harness.partner.sentHeartbeats.isEmpty)
    #expect(harness.reminders.replaced.isEmpty)
    #expect(harness.reminders.pending.isEmpty)
  }

  @Test("No reminder when notifications are denied or not asked yet; the heartbeat still goes out")
  func noneWhenPermissionNotAllowed() async {
    for permission in [NotificationPermission.denied, .notDetermined] {
      let harness = await Harness.protected()
      harness.notifications.current = permission
      // A reminder from when notifications were still allowed must not survive either.
      #expect(harness.reminders.pending[CheckInReminder.id] != nil)
      harness.clock.advance(by: 3600)
      await harness.model.refresh()
      #expect(harness.partner.sentHeartbeats.count == 2)
      #expect(harness.reminders.replaced.count == 1)
      #expect(harness.reminders.pending.isEmpty)
    }
  }

  @Test("Unpairing cancels the reminder and the background check-in")
  func cancelledOnUnpair() async throws {
    let harness = await Harness.protected()
    #expect(harness.reminders.pending[CheckInReminder.id] != nil)
    #expect(harness.backgroundRefresh.pending[BackgroundCheckIn.taskIdentifier] != nil)
    try await harness.model.unpair()
    #expect(harness.reminders.pending.isEmpty)
    #expect(harness.backgroundRefresh.pending.isEmpty)
    // The next foreground does not bring them back.
    harness.clock.advance(by: 3600)
    await harness.model.refresh()
    #expect(harness.reminders.pending.isEmpty)
    #expect(harness.backgroundRefresh.pending.isEmpty)
  }

  @Test("Unpaired from the other phone: the next foreground removes the reminder")
  func cancelledWhenPartnerEndsIt() async {
    let harness = await Harness.protected()
    harness.partner.partnerState = .none
    await harness.model.refresh()
    #expect(harness.reminders.pending.isEmpty)
    #expect(harness.backgroundRefresh.pending.isEmpty)
  }

  @Test("Signing out cancels the reminder")
  func cancelledOnSignOut() async {
    let harness = await Harness.protected()
    await harness.model.signOutAndForget()
    #expect(harness.reminders.pending.isEmpty)
    #expect(harness.backgroundRefresh.pending.isEmpty)
  }

  @Test("An offline launch keeps the reminder: no partner loaded is not the same as no partner")
  func offlineLaunchKeepsReminder() async {
    let harness = await Harness.protected()
    var snapshot = harness.model.snapshot
    snapshot.onboardingComplete = true
    // A new process on the same device: partner state is not persisted, the backend is unreachable.
    let relaunched = Harness(snapshot: snapshot)
    relaunched.partner.account = PreviewData.alex
    relaunched.partner.partnerState = .paired(PreviewData.sam)
    relaunched.partner.isOffline = true
    await relaunched.reminders.replace(CheckInReminder.request(partner: "Sam"))
    relaunched.backgroundRefresh.submit(
      identifier: BackgroundCheckIn.taskIdentifier, earliestBegin: relaunched.clock.now)
    await relaunched.model.refresh()
    #expect(relaunched.reminders.cancelCount == 0)
    #expect(relaunched.reminders.pending[CheckInReminder.id] != nil)
    #expect(relaunched.backgroundRefresh.pending[BackgroundCheckIn.taskIdentifier] != nil)
  }

  @Test("The text names no app, site or module (D7), in every module configuration")
  func textHasNoModuleOrAppName() async throws {
    let harness = await Harness.protected()
    let body = try #require(harness.reminders.pending[CheckInReminder.id]?.body)
    let text = body.lowercased()
    var forbidden = ModuleKind.allCases.map { ModuleText.kindName($0).lowercased() }
    forbidden += ModuleSlot.allCases.map { ModuleText.partnerFacingName($0).lowercased() }
    forbidden += harness.model.moduleList.map { ModuleText.name($0).lowercased() }
    forbidden += ModuleSlot.allCases.map(\.rawValue)
    forbidden += Level.allCases.map { ModuleText.levelName($0).lowercased() }
    for word in forbidden {
      #expect(!text.contains(word), "reminder names \(word)")
    }
    // Only the product and the partner's display name.
    #expect(text == "open \(AppBrand.name.lowercased()) so sam knows you're okay.")
  }

  @Test("Debug row: the same reminder in 2 min, under the same rules")
  func debugReminderSoon() async {
    let harness = await Harness.protected()
    await harness.model.debugScheduleCheckInReminderSoon()
    #expect(harness.reminders.pending[CheckInReminder.id]?.delay == 120)
    #expect(harness.reminders.pending.count == 1)
    let store = SettingsStore(app: harness.model)
    #expect(store.canScheduleCheckInReminderSoon)

    let solo = await Harness.protected(paired: false)
    #expect(!SettingsStore(app: solo.model).canScheduleCheckInReminderSoon)
    await solo.model.debugScheduleCheckInReminderSoon()
    #expect(solo.reminders.pending.isEmpty)
  }
}

@MainActor
@Suite("TA-3b background check-in")
struct BackgroundCheckInTests {
  @Test("Each foreground asks for a background check-in no earlier than now + 8 h")
  func requestedAtEightHoursOnForeground() async {
    let harness = await Harness.protected()
    let first = harness.backgroundRefresh.pending[BackgroundCheckIn.taskIdentifier]
    #expect(first == harness.clock.now.addingTimeInterval(8 * 3600))
    harness.clock.advance(by: 2 * 3600)
    await harness.model.refresh()
    #expect(
      harness.backgroundRefresh.pending[BackgroundCheckIn.taskIdentifier]
        == harness.clock.now.addingTimeInterval(8 * 3600))
    #expect(harness.backgroundRefresh.pending.count == 1)
    #expect(BackgroundCheckIn.taskIdentifier == "ch.phish.ungoon.heartbeat")
  }

  @Test("The background run sends a heartbeat, moves the reminder and asks for the next run")
  func backgroundRunChecksIn() async {
    let harness = await Harness.protected()
    harness.clock.advance(by: 9 * 3600)
    await harness.model.backgroundCheckIn()
    #expect(harness.partner.sentHeartbeats.count == 2)
    #expect(harness.reminders.replaced.count == 2)
    #expect(
      harness.backgroundRefresh.pending[BackgroundCheckIn.taskIdentifier]
        == harness.clock.now.addingTimeInterval(8 * 3600))
  }

  @Test("A cold background launch loads the partner before deciding")
  func coldBackgroundLaunch() async {
    let first = await Harness.protected()
    let relaunched = Harness(snapshot: first.model.snapshot)
    relaunched.partner.account = PreviewData.alex
    relaunched.partner.partnerState = .paired(PreviewData.sam)
    await relaunched.model.backgroundCheckIn()
    #expect(relaunched.partner.sentHeartbeats.count == 1)
    // Same device: the stored per-install ID, never a new one.
    #expect(
      relaunched.partner.sentHeartbeats.first?.deviceID
        == first.partner.sentHeartbeats.first?.deviceID)
    #expect(relaunched.reminders.pending[CheckInReminder.id] != nil)
  }

  @Test("A locked device (stored state unreadable) sends nothing in the background")
  func lockedDeviceSendsNothing() async {
    let storage = ScriptedStateStorage(answer: .unreadable)
    let partner = FakePartnerService()
    partner.account = PreviewData.alex
    partner.partnerState = .paired(PreviewData.sam)
    let reminders = FakeLocalNotificationScheduler()
    let background = FakeBackgroundRefreshScheduler()
    var env = AppEnvironment.fake(
      partner: partner, reminders: reminders, backgroundRefresh: background)
    env.storage = storage
    let model = AppModel(environment: env)
    await model.backgroundCheckIn()
    #expect(partner.sentHeartbeats.isEmpty)
    #expect(reminders.replaced.isEmpty)
    #expect(storage.saved.isEmpty)
    // The used-up request is asked for again, so one locked run does not end the background check-ins.
    #expect(background.pending[BackgroundCheckIn.taskIdentifier] != nil)
  }

  @Test(
    "A locked device with the heartbeat context checks in with the stored device ID, without touching the snapshot"
  )
  func lockedDeviceUsesHeartbeatContext() async throws {
    let first = await Harness.protected()
    let foreground = try #require(first.partner.sentHeartbeats.last)
    let memory = try #require(first.model.env.storage as? InMemoryLocalStateStorage)
    let context = try #require(
      memory.heartbeatContext, "persist() writes the context next to the snapshot")
    #expect(context.deviceID == foreground.deviceID)
    #expect(context.hasPartner)

    let storage = ScriptedStateStorage(answer: .unreadable, heartbeatContext: context)
    let partner = FakePartnerService()
    partner.account = PreviewData.alex
    partner.partnerState = .paired(PreviewData.sam)
    let reminders = FakeLocalNotificationScheduler()
    let background = FakeBackgroundRefreshScheduler()
    var env = AppEnvironment.fake(
      partner: partner, reminders: reminders, backgroundRefresh: background)
    env.storage = storage
    let model = AppModel(environment: env)
    #expect(model.isStoredStateUnreadable)
    await model.backgroundCheckIn()
    #expect(partner.sentHeartbeats.count == 1)
    let sent = try #require(partner.sentHeartbeats.first)
    #expect(sent.deviceID == foreground.deviceID, "the stored per-install ID, never a new one")
    #expect(reminders.calendarReplaceCount == 0, "SQ-6: the squad reminders are not touched while the state is unread")
    #expect(sent.enabledNudgeCount == foreground.enabledNudgeCount)
    #expect(sent.enabledCommitCount == foreground.enabledCommitCount)
    #expect(sent.enabledLockdownCount == foreground.enabledLockdownCount)
    #expect(sent.shieldsExpectedCount == foreground.shieldsExpectedCount)
    #expect(storage.saved.isEmpty, "the main snapshot is never written while unreadable")
    #expect(storage.savedContexts.isEmpty)
    #expect(background.pending[BackgroundCheckIn.taskIdentifier] != nil)
  }

  @Test("A locked device whose context says 'no partner' sends nothing and asks for the next run")
  func lockedDeviceUnpairedContext() async {
    let context = HeartbeatContext(
      deviceID: UUID(), hasPartner: false, enabled: LevelCounts(nudge: 1), shieldCounts: nil)
    let storage = ScriptedStateStorage(answer: .unreadable, heartbeatContext: context)
    let partner = FakePartnerService()
    partner.account = PreviewData.alex
    partner.partnerState = .paired(PreviewData.sam)
    let background = FakeBackgroundRefreshScheduler()
    var env = AppEnvironment.fake(partner: partner, backgroundRefresh: background)
    env.storage = storage
    let model = AppModel(environment: env)
    await model.backgroundCheckIn()
    #expect(partner.sentHeartbeats.isEmpty)
    #expect(background.pending[BackgroundCheckIn.taskIdentifier] != nil)
  }

  @Test("The heartbeat context holds no module names, labels, targets or journal (D7)")
  func heartbeatContextHoldsNothingPrivate() async throws {
    let harness = await Harness.protected()
    let memory = try #require(harness.model.env.storage as? InMemoryLocalStateStorage)
    let context = try #require(memory.heartbeatContext)
    let json = try #require(
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(context)) as? [String: Any])
    #expect(Set(json.keys).isSubset(of: ["deviceID", "hasPartner", "enabled", "shieldCounts"]))
  }

  @Test("A cold background launch reports the stored self-check counts, not 0 / 0")
  func coldBackgroundKeepsShieldCounts() async throws {
    let first = await Harness.protected()
    let foreground = try #require(first.partner.sentHeartbeats.last)
    #expect(foreground.shieldsExpectedCount > 0)
    let relaunched = Harness(snapshot: first.model.snapshot)
    relaunched.partner.account = PreviewData.alex
    relaunched.partner.partnerState = .paired(PreviewData.sam)
    #expect(relaunched.model.lastCheck == nil)
    await relaunched.model.backgroundCheckIn()
    let background = try #require(relaunched.partner.sentHeartbeats.last)
    #expect(background.shieldsExpectedCount == foreground.shieldsExpectedCount)
    #expect(background.shieldsAppliedCount == foreground.shieldsAppliedCount)
  }

  @Test("No reminder with 0 enabled modules (decision 3a: the partner is never alerted then)")
  func noneWithZeroEnabledModules() async {
    let harness = Harness()
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = true
    snapshot.modules = PreviewData.standardModules(
      now: harness.clock.now, calendar: harness.clock.calendar
    ).map { module in
      var off = module
      off.isEnabled = false
      return off
    }
    let seeded = Harness(snapshot: snapshot)
    seeded.partner.account = PreviewData.alex
    seeded.partner.partnerState = .paired(PreviewData.sam)
    await seeded.model.refresh()
    #expect(seeded.partner.sentHeartbeats.count == 1, "the heartbeat itself still goes out")
    #expect(seeded.reminders.replaced.isEmpty)
    #expect(seeded.reminders.pending.isEmpty)
  }
}

@MainActor
@Suite("Supporters never check in (TA-3b, ON-8)")
struct SupporterCheckInTests {
  @Test(
    "Someone who only supports a friend sends no heartbeat, no reminder and no background request")
  func supporterSendsNothing() async {
    let harness = Harness()
    harness.partner.account = PreviewData.alex
    harness.partner.friendList = [PreviewData.friendJo]
    await harness.model.refresh()
    #expect(!harness.model.friends.isEmpty)
    #expect(!harness.model.hasPartner)
    #expect(harness.partner.sentHeartbeats.isEmpty)
    #expect(harness.reminders.replaced.isEmpty)
    #expect(harness.backgroundRefresh.submitCount == 0)
    await harness.model.backgroundCheckIn()
    #expect(harness.partner.sentHeartbeats.isEmpty)
    #expect(harness.backgroundRefresh.submitCount == 0)
  }
}

@MainActor
@Suite("TA-3 fixed 36 h on the device")
struct FixedThresholdSnapshotTests {
  /// A snapshot written while T3 existed, with the threshold raised to 72 h.
  private func legacySnapshotData(threshold: Int) throws -> Data {
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.whyNote = "For the flat."
    let data = try JSONEncoder().encode(snapshot)
    var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    var settings = try #require(object["settings"] as? [String: Any])
    settings["heartbeatThresholdHours"] = threshold
    object["settings"] = settings
    return try JSONSerialization.data(withJSONObject: object)
  }

  @Test("An old snapshot with heartbeatThresholdHours = 72 still decodes; the value is ignored")
  func oldSnapshotWith72Decodes() throws {
    let data = try legacySnapshotData(threshold: 72)
    let snapshot = try JSONDecoder().decode(DeviceSnapshot.self, from: data)
    #expect(snapshot.onboardingComplete)
    #expect(snapshot.whyNote == "For the flat.")
    #expect(snapshot.settings.heartbeatThresholdHours == 36)

    let url = try scratchDirectory().appending(path: "state.json")
    try data.write(to: url)
    let storage = FileLocalStateStorage(url: url)
    guard case .loaded(let loaded) = storage.load() else {
      Issue.record("an old snapshot must load, not be set aside")
      return
    }
    #expect(loaded.settings.heartbeatThresholdHours == 36)
  }

  @Test("A snapshot without the field (or with any old value) decodes the same")
  func missingOrOtherValues() throws {
    for threshold in [24, 36, 48] {
      let snapshot = try JSONDecoder().decode(
        DeviceSnapshot.self, from: try legacySnapshotData(threshold: threshold))
      #expect(snapshot.settings == UserSettings())
    }
    var object = try #require(
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(DeviceSnapshot()))
        as? [String: Any])
    var settings = try #require(object["settings"] as? [String: Any])
    settings["heartbeatThresholdHours"] = nil
    object["settings"] = settings
    let decoded = try JSONDecoder().decode(
      DeviceSnapshot.self, from: try JSONSerialization.data(withJSONObject: object))
    #expect(decoded.settings.heartbeatThresholdHours == 36)
  }

  @Test("The threshold is still written (an older build can read a newer snapshot)")
  func stillEncoded() throws {
    let data = try JSONEncoder().encode(DeviceSnapshot())
    let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let settings = try #require(object["settings"] as? [String: Any])
    #expect(settings["heartbeatThresholdHours"] as? Int == 36)
  }

  @Test("Nothing the client sends carries the threshold")
  func neverSent() async throws {
    let harness = await Harness.protected()
    let keys = try outboundKeys(harness.partner)
    #expect(!keys.contains { $0.contains("threshold") })
    #expect(!OutboundPayloadKeys.allowlist.contains { $0.contains("threshold") })
  }
}
