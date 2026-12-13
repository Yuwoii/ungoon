import Foundation
import UngoonCore

// Canned S8 / S9 states for #Preview and AppTests only (AppTests build Debug): never in Release builds.
#if DEBUG
  extension PreviewData {
    enum UnlockRequestState: Hashable {
      case compose, composeWithReason, sending, limitGap, limitDaily, offline, error
    }

    /// S8 for Porn (Lockdown, no lock period) in the protected scenario: partner Sam, account Alex, 14:02.
    static func unlockRequestStore(_ state: UnlockRequestState) -> UnlockRequestStore {
      let model = model(.protected)
      let now = model.now
      switch state {
      case .compose:
        return UnlockRequestStore(app: model, slot: .porn, phase: .compose)
      case .composeWithReason:
        let store = UnlockRequestStore(app: model, slot: .porn, phase: .compose)
        store.toggleReason(.work)
        return store
      case .sending:
        return UnlockRequestStore(app: model, slot: .porn, phase: .sending)
      case .limitGap:
        return UnlockRequestStore(
          app: model, slot: .porn, phase: .limitReached(.tooSoon(retryAt: now + 10 * 60)))
      case .limitDaily:
        // 08:40 tomorrow.
        return UnlockRequestStore(
          app: model, slot: .porn,
          phase: .limitReached(.dailyLimit(retryAt: now + 18 * 3600 + 38 * 60)))
      case .offline:
        return UnlockRequestStore(app: model, slot: .porn, phase: .offline)
      case .error:
        return UnlockRequestStore(app: model, slot: .porn, phase: .error)
      }
    }

    enum UnlockStatusState: Hashable {
      case waiting, approved, active, ended, denied, noAnswer, approvalStale
    }

    /// S9 for Porn's request in the protected scenario (clock 14:02). The state is seeded, not read from the fake
    /// backend (`followsBackend: false`).
    static func unlockStatusStore(_ state: UnlockStatusState) -> UnlockStatusStore {
      let base = model(.protected)
      let request = unlockRequest(state, now: base.now)
      let model = modelWithUnlockRequest(request, from: base)
      return UnlockStatusStore(app: model, slot: .porn, followsBackend: false)
    }

    /// Porn's request in `state` at `now` (14:02): sent 13:58 and waiting; approved 14:01; open since 14:01 for
    /// 15 min; open 13:30–13:45; denied 13:55; unanswered since 13:20; approved 13:45 and never applied.
    static func unlockRequest(_ state: UnlockStatusState, now: Date) -> OutgoingUnlockRequest {
      let minute: TimeInterval = 60
      func request(sent: TimeInterval, status: UnlockRequestStatus, answered: TimeInterval? = nil)
        -> OutgoingUnlockRequest
      {
        OutgoingUnlockRequest(
          id: UUID(uuidString: "6F1C2B9E-2D41-4D2A-9C8B-1A2B3C4D5E10") ?? UUID(), slot: .porn,
          requestedMinutes: 15, reason: .work, sentAt: now - sent * minute, status: status,
          respondedAt: answered.map { now - $0 * minute })
      }
      func applied(sent: TimeInterval, answered: TimeInterval, applied: TimeInterval)
        -> OutgoingUnlockRequest
      {
        var value = request(sent: sent, status: .approved, answered: answered)
        if var grant = try? UnlockGrant(
          slot: .porn, approvedAt: now - answered * minute, minutes: 15)
        {
          try? grant.apply(at: now - applied * minute)
          try? value.recordApplied(grant)
        }
        return value
      }
      switch state {
      case .waiting: return request(sent: 4, status: .pending)
      case .approved: return request(sent: 4, status: .approved, answered: 1)
      case .active: return applied(sent: 4, answered: 2, applied: 1)
      case .ended: return applied(sent: 35, answered: 33, applied: 32)
      case .denied: return request(sent: 12, status: .denied, answered: 7)
      case .noAnswer: return request(sent: 42, status: .pending)
      case .approvalStale: return request(sent: 22, status: .approved, answered: 17)
      }
    }

    /// M1-Protected with Porn's unlock request in `state` (the S9 banner; waiting, approved and active show one).
    static func homeStore(unlock state: UnlockStatusState) -> HomeStore {
      let base = model(.protected)
      return HomeStore(
        app: modelWithUnlockRequest(unlockRequest(state, now: base.now), from: base))
    }

    /// `base` again, with `request` as the module's stored unlock request (through the device snapshot, like a
    /// relaunch would restore it), on the same fake environment.
    static func modelWithUnlockRequest(_ request: OutgoingUnlockRequest, from base: AppModel)
      -> AppModel
    {
      var snapshot = base.snapshot
      snapshot.unlockRequests = [request.slot: request]
      snapshot.unlockHistory = [request.historyRecord]
      // The fake backend knows the request too, so a backend read keeps the state shown.
      (base.env.partner as? FakePartnerService)?.unlocks.rows[request.id] = request
      let model = AppModel(environment: base.env, snapshot: snapshot)
      model.setAccount(base.account)
      model.setMyPartner(base.myPartner)
      model.debugSeed(
        authorization: base.authorization, lastCheck: base.lastCheck,
        notificationPermission: base.notificationPermission)
      return model
    }
  }
#endif
