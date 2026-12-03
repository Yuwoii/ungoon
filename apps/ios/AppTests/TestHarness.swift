import Foundation
import UngoonCore

@testable import Ungoon

/// A fresh app on fakes with a settable clock. `snapshot` seeds the persisted device state.
@MainActor
struct Harness {
  let clock: FixedClock
  let screenTime: FakeScreenTimeAdapter
  let partner: FakePartnerService
  let notifications: FakeNotificationPermissionClient
  let handoffs: FakeShieldHandoffInbox
  let model: AppModel

  init(
    screenTime: FakeScreenTimeAdapter = FakeScreenTimeAdapter(),
    notifications: FakeNotificationPermissionClient = FakeNotificationPermissionClient(
      current: .allowed),
    snapshot: DeviceSnapshot? = nil
  ) {
    let clock = FixedClock()
    let partner = FakePartnerService()
    let handoffs = FakeShieldHandoffInbox()
    self.handoffs = handoffs
    self.clock = clock
    self.screenTime = screenTime
    self.partner = partner
    self.notifications = notifications
    let env = AppEnvironment.fake(
      screenTime: screenTime, partner: partner, notifications: notifications, clock: clock,
      handoffs: handoffs)
    model = AppModel(environment: env, snapshot: snapshot ?? DeviceSnapshot())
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
  for data in try partner.sentHeartbeats.map({ try encoder.encode($0) })
    + partner.sentTamperEvents.map({ try encoder.encode($0) })
    + partner.sentUnlockRequests.map({ try encoder.encode($0) })
  {
    collect(try JSONSerialization.jsonObject(with: data))
  }
  return keys
}
