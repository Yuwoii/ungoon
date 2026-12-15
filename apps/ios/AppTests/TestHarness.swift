import Foundation
import UngoonCore

@testable import Ungoon

/// A fresh app on fakes with a settable clock. `snapshot` seeds the persisted device state.
@MainActor
struct Harness {
  let clock: FixedClock
  let screenTime: FakeScreenTimeAdapter
  let partner: FakePartnerService
  /// Squads K4: the in-memory squad backend.
  let squad: FakeSquadService
  let notifications: FakeNotificationPermissionClient
  let handoffs: FakeShieldHandoffInbox
  let reminders: FakeLocalNotificationScheduler
  let backgroundRefresh: FakeBackgroundRefreshScheduler
  /// SO-3: the why-media files (in memory).
  let media: InMemoryWhyMediaStore
  let model: AppModel

  init(
    screenTime: FakeScreenTimeAdapter = FakeScreenTimeAdapter(),
    notifications: FakeNotificationPermissionClient = FakeNotificationPermissionClient(
      current: .allowed),
    snapshot: DeviceSnapshot? = nil,
    media: InMemoryWhyMediaStore = InMemoryWhyMediaStore()
  ) {
    let clock = FixedClock()
    let partner = FakePartnerService()
    let squad = FakeSquadService()
    let handoffs = FakeShieldHandoffInbox()
    let reminders = FakeLocalNotificationScheduler()
    let backgroundRefresh = FakeBackgroundRefreshScheduler()
    self.handoffs = handoffs
    self.reminders = reminders
    self.backgroundRefresh = backgroundRefresh
    self.clock = clock
    self.screenTime = screenTime
    self.partner = partner
    self.squad = squad
    self.notifications = notifications
    self.media = media
    let env = AppEnvironment.fake(
      screenTime: screenTime, partner: partner, squad: squad, notifications: notifications,
      reminders: reminders, backgroundRefresh: backgroundRefresh, clock: clock, handoffs: handoffs,
      media: media)
    model = AppModel(environment: env, snapshot: snapshot ?? DeviceSnapshot())
    model.partnerViewRetryDelays = []  // PA-8: tests retry by hand
  }

  /// Onboarded, approved, four standard modules applied, partner Sam paired (account Alex).
  static func protected(paired: Bool = true) async -> Harness {
    let harness = Harness()
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = true
    let now = harness.clock.now
    snapshot.modules = PreviewData.standardModules(now: now, calendar: harness.clock.calendar)
    let seeded = Harness(snapshot: snapshot)
    if paired {
      seeded.partner.account = PreviewData.alex
      seeded.partner.partnerState = .paired(PreviewData.sam)
    }
    await seeded.model.refresh()
    // The first foreground ran the once-a-day token refresh (B1 fallback); tests start from a clean record.
    await seeded.screenTime.clearRefreshRecord()
    return seeded
  }

  func module(_ slot: ModuleSlot) -> Module? { model.modules[slot] }
}

/// Every JSON key the fake backend received is on UngoonCore's PR-1 allowlist (brief D7).
@MainActor
func outboundKeys(_ partner: FakePartnerService) throws -> Set<String> {
  let encoder = OutboundPayloadKeys.encoder()
  var keys = Set<String>()
  func collect(_ value: Any) {
    if let dict = value as? [String: Any] {
      for (key, nested) in dict {
        keys.insert(key)
        collect(nested)
      }
    } else if let array = value as? [Any] {
      array.forEach(collect)
    }
  }
  let payloads =
    try partner.sentHeartbeats.map({ try encoder.encode($0) })
    + partner.sentTamperEvents.map({ try encoder.encode($0) })
    + partner.sentUnlockRequests.map({ try encoder.encode($0) })
    + partner.unlocks.sentPayloads.map({ try encoder.encode($0) })
    + partner.publishedModuleStates.map({ try encoder.encode($0) })
    // R2-2: the live service adds the session's user id; any id gives the same keys.
    + partner.publishedStreakCounts.map({ try encoder.encode($0.payloads(userID: UUID())) })
  for data in payloads {
    collect(try JSONSerialization.jsonObject(with: data))
  }
  return keys
}

/// Forwards to a fake, but can hold one module's `applyShield` until released (a slow platform call).
actor GatedScreenTimeAdapter: ScreenTimeAdapter {
  private let fake: FakeScreenTimeAdapter
  private var heldSlot: ModuleSlot?
  private var held: [CheckedContinuation<Void, Never>] = []
  private var watchers: [CheckedContinuation<Void, Never>] = []

  init(fake: FakeScreenTimeAdapter) { self.fake = fake }

  func hold(_ slot: ModuleSlot) { heldSlot = slot }

  func release() {
    heldSlot = nil
    for continuation in held { continuation.resume() }
    held = []
  }

  /// Returns once an `applyShield` call is being held.
  func waitUntilHeld() async {
    guard held.isEmpty else { return }
    await withCheckedContinuation { watchers.append($0) }
  }

  func authorizationStatus() async -> ScreenTimeAuthorization { await fake.authorizationStatus() }

  func settledAuthorizationStatus() async -> ScreenTimeAuthorization {
    await fake.settledAuthorizationStatus()
  }

  func requestAuthorization() async throws(ScreenTimeError) -> ScreenTimeAuthorization {
    try await fake.requestAuthorization()
  }

  func applyShield(_ request: ShieldRequest) async throws(ScreenTimeError) {
    if request.slot == heldSlot {
      await withCheckedContinuation { continuation in
        held.append(continuation)
        for watcher in watchers { watcher.resume() }
        watchers = []
      }
    }
    try await fake.applyShield(request)
  }

  func clearShield(for slot: ModuleSlot) async throws(ScreenTimeError) {
    try await fake.clearShield(for: slot)
  }

  func appliedShields() async -> [ModuleSlot: AppliedShield] { await fake.appliedShields() }

  func openSession(_ request: SessionRequest) async throws(ScreenTimeError) {
    try await fake.openSession(request)
  }

  func endSession(for slot: ModuleSlot) async { await fake.endSession(for: slot) }

  func openSessions() async -> [ModuleSlot: SessionRequest] { await fake.openSessions() }

  func reconcileWebPlan() async { await fake.reconcileWebPlan() }

  func tokenExpiries() async -> AsyncStream<TokenExpiryEvent> { await fake.tokenExpiries() }

  func refreshTokens(slot: ModuleSlot) async -> TokenRefreshResult {
    await fake.refreshTokens(slot: slot)
  }
}
