import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Squads K4: `SquadStore` on `FakeSquadService`, the SQ-16 day-close publisher (`publish_squad_stats`), the push
/// token for a squad-only member and squad push routing.
@MainActor
@Suite("Squads K4 · store, publisher, routing")
struct SquadStoreTests {
  /// Signed in (Alex), unpaired, four modules with runtimes.
  static func signedIn() async -> Harness {
    let harness = await Harness.protected(paired: false)
    harness.partner.account = PreviewData.alex
    await harness.model.refresh()
    harness.model.setUpModules(harness.model.moduleList)
    return harness
  }

  @Test("K1: none → create → Forming → two joins → Active; app membership follows")
  func lifecycle() async throws {
    let harness = await Self.signedIn()
    #expect(harness.model.isInSquad == false)
    let store = SquadStore(app: harness.model)
    await store.refresh()
    #expect(store.phase == .none)
    #expect(await store.create())
    guard case .forming(let forming) = store.phase else {
      Issue.record("expected Forming, got \(store.phase)")
      return
    }
    #expect(forming.membersNeededToActivate == 2)
    #expect(store.isOwner)
    #expect(harness.model.isInSquad == true)
    harness.squad.debugAddMember(name: "Jo")
    harness.squad.debugAddMember(name: "Kim")
    await store.refresh()
    guard case .active(let active) = store.phase else {
      Issue.record("expected Active, got \(store.phase)")
      return
    }
    #expect(active.memberCount == 3)
    #expect(store.otherMembers.map(\.displayName) == ["Jo", "Kim"])
    // In a squad: a second create is refused on the phone, before any call.
    let calls = harness.squad.calls.count
    #expect(await store.create() == false)
    #expect(store.lastError == .alreadyInSquad)
    #expect(harness.squad.calls.count == calls)
  }

  @Test("Leave: K1-None at once, membership false, stats publisher forgotten")
  func leave() async throws {
    let harness = await Self.signedIn()
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    #expect(harness.squad.publishedStats.count == 1)
    #expect(await store.leave())
    #expect(store.phase == .none)
    #expect(harness.model.isInSquad == false)
    // Joining again publishes again (the server dropped my stats with the membership).
    #expect(await store.create())
    #expect(harness.squad.publishedStats.count == 2)
  }

  @Test("Removed by the owner: the next refresh is K1-Removed")
  func removed() async {
    let harness = await Self.signedIn()
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    harness.squad.debugRemoveMe()
    await store.refresh()
    #expect(store.phase == .removed)
    #expect(harness.model.isInSquad == false)
    // Shown once: "Got it" → K1-None, and a new K1 does not show it again.
    store.acknowledgeRemoval()
    #expect(store.phase == .none)
    let again = SquadStore(app: harness.model)
    await again.refresh()
    #expect(again.phase == .none)
  }

  @Test("squad_removed push: a fresh K1 (new process) opens on K1-Removed until Got it")
  func removedFromPush() async {
    let harness = await Self.signedIn()
    #expect(await SquadStore(app: harness.model).create())
    harness.squad.debugRemoveMe()
    // A new process opened from the push: the membership is not known yet.
    let relaunched = AppModel(environment: harness.model.env, snapshot: harness.model.snapshot)
    await relaunched.openPush(PushPayload(type: "squad_removed"))
    #expect(relaunched.partnerPath == [.squad])
    #expect(relaunched.showsSquadRemovalNotice)
    let store = SquadStore(app: relaunched)
    await store.refresh()
    #expect(store.phase == .removed)
    store.acknowledgeRemoval()
    #expect(store.phase == .none)
    #expect(relaunched.showsSquadRemovalNotice == false)
    // Any other squad push of a non-member lands on K1-None.
    await relaunched.openPush(PushPayload(type: "squad_cheer"))
    let other = SquadStore(app: relaunched)
    await other.refresh()
    #expect(other.phase == .none)
  }

  @Test("Join: P4 lookup tells squad from partner codes; join switches to the squad")
  func join() async throws {
    let harness = await Self.signedIn()
    let owner = FakeSquadService.Member(
      id: UUID(), name: "Jo", role: .owner, joinedWeek: LocalDay(year: 2026, month: 11, day: 23))
    harness.squad.knownSquadInvites["ABCD2345"] = [owner]
    let store = SquadStore(app: harness.model)
    #expect(await store.lookUp(code: "abcd-2345") == .squad(inviterName: "Jo"))
    #expect(await store.lookUp(code: "K7P2XQ9M") == .partner(inviterName: "Alex"))
    #expect(await store.join(code: "ABCD2345"))
    #expect(store.isInSquad)
    #expect(store.isOwner == false)
    // Single use.
    #expect(await store.lookUp(code: "ABCD2345") == nil)
    #expect(store.lastError == .invalidCode)
  }

  @Test("K4: the mood leaves only with consent; my own answer stays on the phone")
  func checkIn() async throws {
    let harness = await Self.signedIn()
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    #expect(await store.checkIn(.rough))
    #expect(harness.squad.sentCheckIns.last?.mood == nil)
    #expect(store.answerThisWeek == .rough)
    #expect(store.hasAnsweredThisWeek)
    // K4-Done opt-in: this week's answer goes again, now with its mood.
    #expect(await store.setShareAnswer(true))
    #expect(store.sharing?.shareAnswer == true)
    #expect(await store.resendAnswerAfterOptIn())
    #expect(harness.squad.sentCheckIns.last?.mood == .rough)
    // "Just checking in" never carries a mood.
    #expect(await store.checkIn(.justCheckingIn))
    #expect(harness.squad.sentCheckIns.last?.mood == nil)
    // Next week, last week's answer is not "this week".
    harness.clock.advance(by: 7 * 24 * 3600)
    #expect(store.answerThisWeek == nil)
  }

  @Test("K4: a fresh store reads the opt-in first, so a shared mood is neither dropped nor wiped")
  func checkInReadsTheOptIn() async throws {
    let harness = await Self.signedIn()
    let k6 = SquadStore(app: harness.model)
    #expect(await k6.create())
    #expect(await k6.setShareAnswer(true))
    let fresh = SquadStore(app: harness.model)
    await fresh.refresh()
    #expect(fresh.sharing == nil)
    #expect(await fresh.checkIn(.rough))
    #expect(harness.squad.sentCheckIns.last?.mood == .rough)
    #expect(fresh.sharing?.shareAnswer == true)
    // The opt-in cannot be read: nothing is sent (no guessed "off" that would wipe the shared mood).
    let offline = SquadStore(app: harness.model)
    let sent = harness.squad.sentCheckIns.count
    harness.squad.isOffline = true
    #expect(await offline.checkIn(.good) == false)
    #expect(offline.lastError == .offline)
    #expect(harness.squad.sentCheckIns.count == sent)
  }

  @Test("K5: one cheer per member per day; the second is refused locally, without a call")
  func cheer() async throws {
    let harness = await Self.signedIn()
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    harness.squad.debugAddMember(name: "Jo")
    harness.squad.debugAddMember(name: "Kim")
    await store.refresh()
    let jo = try #require(store.otherMembers.first)
    #expect(store.canCheer(jo))
    #expect(await store.cheer(jo))
    #expect(store.canCheer(jo) == false)
    #expect(await store.cheer(jo) == false)
    #expect(store.lastError == .cheerLimit)
    #expect(harness.squad.sentCheers.count == 1)
    #expect(harness.squad.calls.filter { $0 == "cheer" }.count == 1)
    harness.clock.advance(by: 24 * 3600)
    #expect(store.canCheer(jo))
  }

  @Test("Offline: K1 keeps the last squad and reports the error")
  func offline() async {
    let harness = await Self.signedIn()
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    harness.squad.isOffline = true
    await store.refresh()
    #expect(store.lastError == .offline)
    #expect(store.isInSquad)
    #expect(harness.model.isInSquad == true)
    let fresh = SquadStore(app: harness.model)
    await fresh.refresh()
    #expect(fresh.phase == .failed(.offline))
  }

  // MARK: SQ-16 publisher

  @Test("SQ-16: joining publishes the kind-free overall streak as of the closed day, once")
  func publishOnJoin() async throws {
    let harness = await Self.signedIn()
    #expect(harness.squad.publishedStats.isEmpty)
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    let sent = try #require(harness.squad.publishedStats.last)
    let expected = try SquadStatsPayload(
      summaries: harness.model.moduleList.map { harness.model.streak(for: $0.id) },
      day: LocalDay(harness.model.now, calendar: harness.model.calendar)
        .previous(in: harness.model.calendar))
    #expect(sent == expected)
    await harness.model.refresh()
    await harness.model.publishOnDayClose()
    #expect(harness.squad.publishedStats.count == 1)
  }

  @Test("SQ-16: a day close publishes the new as-of day; not in a squad = nothing")
  func publishOnDayClose() async throws {
    let harness = await Self.signedIn()
    await harness.model.publishOnDayClose()
    #expect(harness.squad.publishedStats.isEmpty)
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    harness.clock.advance(by: 24 * 3600)
    await harness.model.refresh()
    #expect(harness.squad.publishedStats.count == 2)
    let sent = try #require(harness.squad.publishedStats.last)
    #expect(
      sent.asOf
        == LocalDay(harness.model.now, calendar: harness.model.calendar)
        .previous(in: harness.model.calendar).description)
  }

  @Test("SQ-16: a failed upload is retried by the next trigger")
  func publishRetry() async throws {
    let harness = await Self.signedIn()
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    harness.clock.advance(by: 24 * 3600)
    harness.squad.isOffline = true
    // The day closes (the streak counts move to the new day) while the squad backend is unreachable.
    await harness.model.refresh()
    #expect(harness.squad.publishedStats.count == 1)
    harness.squad.isOffline = false
    await harness.model.publishOnDayClose()
    #expect(harness.squad.publishedStats.count == 2)
  }

  @Test("Removed while K1 is closed: a refused upload drops the membership and stops the retries")
  func publishRefusedAfterRemoval() async {
    let harness = await Self.signedIn()
    #expect(await SquadStore(app: harness.model).create())
    harness.squad.debugRemoveMe()
    harness.model.squadStatsPublisher.forget()
    await harness.model.publishSquadStatsIfNeeded()
    #expect(harness.model.isInSquad == false)
    #expect(harness.model.showsSquadRemovalNotice)
    #expect(harness.model.pushTokenContext.hasPushRelationship == false)
    let calls = harness.squad.calls.filter { $0 == "publish_squad_stats" }.count
    await harness.model.publishOnDayClose()
    #expect(harness.squad.calls.filter { $0 == "publish_squad_stats" }.count == calls)
  }

  @Test("Sign-out forgets the squad membership and what was published")
  func signOut() async {
    let harness = await Self.signedIn()
    #expect(await SquadStore(app: harness.model).create())
    #expect(harness.model.isInSquad == true)
    #expect(harness.model.squadStatsPublisher.published != nil)
    await harness.model.signOutAndForget()
    #expect(harness.model.isInSquad == false)
    #expect(harness.model.squadStatsPublisher.published == nil)
    #expect(harness.model.showsSquadRemovalNotice == false)
    #expect(harness.model.pushTokenContext.hasPushRelationship == false)
  }

  @Test("Launch: a squad member is found by the partner refresh and published once")
  func publishOnLaunch() async throws {
    let harness = await Self.signedIn()
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    // A new process: same fake backend, fresh app model.
    let env = harness.model.env
    let relaunched = AppModel(environment: env, snapshot: harness.model.snapshot)
    #expect(relaunched.isInSquad == nil)
    await relaunched.refresh()
    #expect(relaunched.isInSquad == true)
    #expect(harness.squad.publishedStats.count == 2)
  }

  // MARK: Push

  @Test("Push token: a squad-only member keeps a token; unknown membership never deletes")
  func pushToken() async {
    let harness = await Self.signedIn()
    #expect(harness.model.pushTokenContext.hasPushRelationship == false)
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    #expect(harness.model.pushTokenContext.hasPushRelationship)
    #expect(harness.model.pushTokenContext.isPartnerStateKnown)
  }

  @Test("Squad pushes (type squad_* or category SQUAD) open K1")
  func routing() async throws {
    for type in [
      "squad_member_joined", "squad_rough_week", "squad_cheer", "squad_removed",
      "squad_week_complete",
    ] {
      #expect(PushPayload(type: type).destination == .squad)
      let info: [AnyHashable: Any] = [
        "aps": ["alert": ["loc-key": "push.\(type)"], "category": "SQUAD"], "ungoon": ["type": type],
      ]
      let parsed = try #require(PushPayload(userInfo: info))
      #expect(parsed.category == "SQUAD")
      #expect(parsed.destination == .squad)
    }
    #expect(PushPayload(type: "future_kind", category: "SQUAD").destination == .squad)
    #expect(PushPayload(type: "partner_paired").destination != .squad)
    #expect(PushPayload(type: "squad_removed").isSquadRemoval)
    #expect(PushPayload(type: "squad_cheer").isSquadRemoval == false)

    let harness = await Self.signedIn()
    harness.model.selectedTab = .home
    await harness.model.openPush(PushPayload(type: "squad_cheer"))
    #expect(harness.model.selectedTab == .partner)
    #expect(harness.model.partnerPath == [.squad])
  }
}
