import Foundation
import UngoonCore

// Squads K4 (vault "11 Squads" §3 SQ-16, §9): the app-wide squad state the rest of the app needs (push token,
// push routing, the day-close hook). Screens hold their own `SquadStore`, which reports membership changes here.
extension AppModel {
  /// `squad_overview()`: in a squad or not. A failure (offline) leaves the last known answer, so an offline launch
  /// neither drops the push token nor stops the stats upload.
  func refreshSquadMembership() async {
    guard account != nil else {
      applySquadMembership(false)
      return
    }
    do {
      let overview = try await env.squad.overview()
      // In a squad before, gone now, and not by leaving here (`SquadStore.leave` clears the flag first): removed.
      if isInSquad == true, overview == nil { setSquadRemovalNotice(true) }
      await squadMembershipLoaded(overview != nil)
    } catch {
      if error == .notSignedIn { applySquadMembership(false) }
    }
  }

  /// A squad screen learned the membership (create, join, leave, a refresh, a removal): records it, publishes the
  /// stats right after joining (SQ-16) and brings the push token in line.
  func squadMembershipChanged(_ inSquad: Bool) async {
    let changed = isInSquad != inSquad
    await squadMembershipLoaded(inSquad)
    if changed { await syncPushRegistration() }
  }

  /// SQ-16: "after joining and once per launch": the first time this process learns I am in a squad, and after every
  /// create / join, the stats go at once (then on every day close).
  private func squadMembershipLoaded(_ inSquad: Bool) async {
    let wasInSquad = isInSquad == true
    applySquadMembership(inSquad)
    if inSquad, !wasInSquad { await publishSquadStatsIfNeeded() }
  }

  /// No squad (left, removed, signed out): the next membership publishes everything again.
  func applySquadMembership(_ inSquad: Bool) {
    if !inSquad {
      squadStatsPublisher.forget()
      // A next membership starts with the server default (on) or is read again.
      setSquadSharesStreak(nil)
      setSquadShareOfferShown(false)
      setSquadCelebratedWeek(nil)
    }
    setSquadMembership(inSquad)
  }

  /// K2 / P4-Squad: a create or join just succeeded. The new `squad_members` row starts with `share_streak` on
  /// (SQ-13, D14), so the upload right after joining needs no read first.
  func squadMembershipStarted() {
    setSquadSharesStreak(true)
  }

  /// K6 / K4: the sharing switches as the server just returned them (a read or a change). Owner decision
  /// 2026-12-15 (batch 2 item 6): while "Share my streak" is off nothing is uploaded; switching it back on publishes
  /// at once, even when the number did not change (the server's row went stale while it was off).
  ///
  /// Records the switch at once and returns whether the stats should be published now. The caller starts that upload
  /// on its own task (`publishSquadStatsIfNeeded`), so K4 Save and K6 never wait for a network upload.
  @discardableResult
  func squadSharingLoaded(_ sharing: SquadSharing) -> Bool {
    let was = squadSharesStreak
    setSquadSharesStreak(sharing.shareStreak)
    guard sharing.shareStreak, was != true, isInSquad == true else { return false }
    if was == false { squadStatsPublisher.forget() }
    return true
  }

  /// SQ-16 / D7: the kind-free overall streak (max current over ALL modules, no kind, no slot, no count of modules),
  /// as of the newest closed day. Only while I am in a squad (the server refuses it otherwise). Sent only when it
  /// differs from what the server last accepted; a failure is retried by the next trigger.
  ///
  /// `UG_NOT_FOUND` (`.notInSquad`) means the owner removed me while K1 was closed: the membership drops at once, so
  /// the day close stops retrying a refused call and a squad-only user's push token goes (SQ-11).
  ///
  /// Owner decision 2026-12-15 (batch 2 item 6): nothing is uploaded while "Share my streak" is off (SQ-13). When the
  /// switch is not known in this process (a relaunch) it is read first (`set_sharing` without flags); if that read
  /// fails, nothing is sent and the next trigger tries again (never a guessed "on").
  func publishSquadStatsIfNeeded() async {
    guard isInSquad == true else { return }
    if squadSharesStreak == nil {
      do throws(SquadError) {
        let sharing = try await env.squad.setSharing(shareStreak: nil, shareAnswer: nil)
        setSquadSharesStreak(sharing.shareStreak)
      } catch {
        if error == .notInSquad, isInSquad == true {
          setSquadRemovalNotice(true)
          await squadMembershipChanged(false)
        }
        return
      }
    }
    var removed = false
    await squadStatsPublisher.publishIfNeeded(
      eligible: { isInSquad == true && squadSharesStreak == true && !removed },
      current: { squadStatsSnapshot },
      send: { payload in
        guard let payload else { return }
        do throws(SquadError) {
          try await env.squad.publishStats(payload)
        } catch {
          if error == .notInSquad { removed = true }
          throw error
        }
      })
    guard removed, isInSquad == true else { return }
    setSquadRemovalNotice(true)
    await squadMembershipChanged(false)
  }

  /// The payload `publishSquadStatsIfNeeded` sends: the same calculator and the same "as of" day as the per-kind
  /// streak counts (`streakCountSnapshot`), folded to one number pair. nil when it would be refused: a count out of
  /// range, or an "as of" day the server window (today − 2 … today + 1) does not accept (days not closed yet).
  var squadStatsSnapshot: SquadStatsPayload? {
    let today = LocalDay(now, calendar: calendar)
    let entries = streakCountSnapshot.entries
    let asOf = entries.map(\.day).max() ?? today.previous(in: calendar)
    guard asOf.days(until: today) <= 2, today.days(until: asOf) <= 1 else { return nil }
    return try? SquadStatsPayload(summaries: entries.map(\.summary), day: asOf)
  }
}
