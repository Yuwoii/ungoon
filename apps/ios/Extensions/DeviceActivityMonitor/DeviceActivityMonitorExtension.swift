// Schedules, allowances and the heartbeat (SC-1, SC-3, TA-2). Built ONLY by project.screentime.yml
// (UNGOON_FAMILY_CONTROLS, PHASE 1). Skeleton: records a heartbeat timestamp on every callback; the app relays it
// (extensions never use the network). TODO Phase 1: apply/lift each module's ManagedSettingsStore at schedule
// interval start/end and on allowance threshold events (flows Q10: DeviceActivity intervals of ≥ 15 min, UNVERIFIED).
#if UNGOON_FAMILY_CONTROLS
  import DeviceActivity
  import Foundation
  import ManagedSettings
  import UngoonCore

  final class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
      super.intervalDidStart(for: activity)
      ShieldSharedState.recordHeartbeat(Date())
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
      super.intervalDidEnd(for: activity)
      ShieldSharedState.recordHeartbeat(Date())
    }

    override func eventDidReachThreshold(
      _ event: DeviceActivityEvent.Name, activity: DeviceActivityName
    ) {
      super.eventDidReachThreshold(event, activity: activity)
      // SC-3: allowance minute marks are named "allowance.<slot>.<minutes>"; counts only, stored on device.
      ShieldSharedState.recordHeartbeat(Date())
    }
  }
#endif
