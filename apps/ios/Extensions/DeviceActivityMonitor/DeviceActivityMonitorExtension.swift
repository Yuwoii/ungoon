// Re-shield and the heartbeat (TA-2, G11); schedules and allowances (SC-1, SC-3) after release. Built ONLY by
// project.screentime.yml (UNGOON_FAMILY_CONTROLS, PHASE 1). Records a heartbeat timestamp on every callback; the
// app relays it (extensions never use the network).
// G11 re-shield (Improvement Round 1 Step 1 slice E): an open (`openSession` in the app's real adapter) starts a
// one-off, non-repeating monitor `ungoon.reshield.<slot>` whose interval starts when the open ends (≥ 15 min long,
// `intervalTooShort`, UNVERIFIED forum 783153). `intervalDidStart` for that name re-applies the slot through
// `ShieldApplier` (per-slot store only, never the shared web store), clears `shield.session.<slot>` and records a
// heartbeat. The app's self-check on every foreground is the safety net (PF-18): if this callback is missed, the open
// stays open until Ungoon is next in front.
// UNVERIFIED on a device (Step 1 check 4): that `intervalDidStart` fires on time for a one-off schedule, and the
// forum report that re-calling `startMonitoring` on a live name breaks it (the app stops the name first).
// Every other activity name keeps its previous behaviour (heartbeat only). TODO F5 (after release, R2-4 descope,
// owner 2026-12-13): apply/lift each module's store at schedule interval start/end and on allowance threshold events
// (flows Q10, PRD SC-1/SC-3/SC-5, screen M5). v1.0 blocks every module all day and charges Commit minutes when an
// open starts, so nothing here is needed before release.
#if UNGOON_FAMILY_CONTROLS
  import DeviceActivity
  import Foundation
  import ManagedSettings
  import UngoonCore

  final class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
      super.intervalDidStart(for: activity)
      if let slot = ReshieldSchedule.slot(fromName: activity.rawValue) {
        Self.reshield(slot, now: Date())
      }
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
      // SC-3 (after release, F5): allowance minute marks will be named "allowance.<slot>.<minutes>"; counts only,
      // stored on device. Nothing registers such events in v1.0.
      ShieldSharedState.recordHeartbeat(Date())
    }

    /// G11: bring the block back when the open is over. A newer open of the same slot (its session ends later)
    /// replaced this monitor already, so it is left lifted (`ReshieldDecision`). A module switched off meanwhile is
    /// not re-applied (`ShieldApplier.reapplyStoredSelection` checks the App Group level).
    static func reshield(_ slot: ModuleSlot, now: Date) {
      switch ReshieldDecision.decide(session: ShieldSharedState.session(for: slot), now: now) {
      case .reapply:
        ShieldApplier.reapplyStoredSelection(for: slot)
        ShieldSharedState.removeSession(for: slot)
      case .skipNewerSession:
        break
      }
    }
  }
#endif
