import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Squads: the ways into K1 (P1, T1, reminder tap), what survives a relaunch, the server's week-complete signal, the
/// next owner and the Sunday reminder (SQ-1, SQ-6, SQ-7, SQ-10).
@MainActor
@Suite("Squads · entry points, persistence, week complete, reminder")
struct SquadEntryTests {
  static let monday = LocalDay(year: 2026, month: 11, day: 30)
  static let sunday = LocalDay(year: 2026, month: 12, day: 6)
  static let day: TimeInterval = 24 * 3600

  /// A new process on the same phone and backend.
  static func relaunch(_ harness: Harness) throws -> AppModel {
    let data = try JSONEncoder().encode(harness.model.snapshot)
    return AppModel(
      environment: harness.model.env, snapshot: try JSONDecoder().decode(DeviceSnapshot.self, from: data))
  }

  // MARK: Entry points

  @Test("P1 / T1: no squad, no partner → Start and Join; in a squad → owner and people")
  func entryTexts() async {
    let harness = await SquadStoreTests.signedIn()
    let hub = PartnerHubStore(app: harness.model)
    let settings = SettingsStore(app: harness.model)
    #expect(hub.variant == .noPartner)
    #expect(hub.squadEntry == .none)
    #expect(hub.squadEntry.hubRowTitle == nil)
    #expect(settings.squadEntry.settingsValue == "Start or join")
    #expect(settings.squadEntry.settingsSpoken == "Squad, start or join")

    #expect(await SquadStore(app: harness.model).create())
    harness.squad.debugAddMember(name: "Jo")
    await hub.refresh()
    #expect(hub.squadEntry.hubRowTitle == "Alex's squad · 2 people")
    #expect(settings.squadEntry.settingsValue == "Alex's squad")
    #expect(settings.squadEntry.settingsSpoken == "Squad, Alex's squad, 2 people")

    harness.squad.debugRemoveMe()
    await hub.refresh()
    #expect(hub.squadEntry == .none)
  }

  @Test("Signed out: Start leads to K1-None and K2 asks for the sign-in")
  func signedOut() async {
    let harness = await Harness.protected(paired: false)
    harness.squad.me = nil
    let hub = PartnerHubStore(app: harness.model)
    #expect(hub.squadEntry == .none)
    hub.startSquad()
    #expect(harness.model.selectedTab == .partner)
    #expect(harness.model.partnerPath == [.squad])
    let k1 = SquadStore(app: harness.model, takesEntryRequests: true)
    await k1.refresh()
    #expect(k1.phase == .none)
    #expect(k1.sheet == .start)
    #expect(SquadStartStore(squad: k1).phase == .needsAccount)
    // Asked for once: the next load opens nothing.
    k1.sheet = nil
    await k1.refresh()
    #expect(k1.sheet == nil)
    hub.joinSquad()
    k1.openRequestedEntry()
    #expect(k1.sheet == .join)
  }

  @Test("Offline launch: a plain Squad row; a request that no longer fits is dropped")
  func unknownEntry() async throws {
    let harness = await SquadStoreTests.signedIn()
    #expect(await SquadStore(app: harness.model).create())
    harness.squad.isOffline = true
    let relaunched = try Self.relaunch(harness)
    await relaunched.refresh()
    #expect(relaunched.squadEntry == .unknown)
    #expect(relaunched.squadEntry.hubRowTitle == "Squad")
    #expect(relaunched.squadEntry.settingsValue == nil)
    relaunched.openSquad(.start)
    // A K1 under Settings never takes the Partner tab's request.
    let settingsK1 = SquadStore(app: relaunched)
    await settingsK1.refresh()
    #expect(relaunched.squadEntryRequest == .start)
    let k1 = SquadStore(app: relaunched, takesEntryRequests: true)
    await k1.refresh()
    #expect(k1.sheet == nil)
    #expect(relaunched.squadEntryRequest == nil)
  }

  // MARK: Persistence

  @Test("My answer, the dismissed card and the share offer survive a relaunch; leaving clears them")
  func survivesRelaunch() async throws {
    let (harness, store, _) = try await SquadFlowStoreTests.activeSquad()
    #expect(await store.checkIn(.rough))
    harness.model.updateSquadLocal {
      $0.celebratedWeek = Self.monday
      $0.shareOfferShown = true
    }
    let relaunched = try Self.relaunch(harness)
    let k1 = SquadStore(app: relaunched)
    #expect(k1.answerThisWeek == .rough)
    await relaunched.refresh()
    #expect(relaunched.squadLocal.celebratedWeek == Self.monday)
    #expect(relaunched.squadLocal.shareOfferShown)
    #expect(k1.answerThisWeek == .rough)
    // The save reached the stored file, not only memory.
    guard case .loaded(let stored) = harness.model.env.storage.load() else {
      Issue.record("nothing stored")
      return
    }
    #expect(stored.squad?.answer == .init(week: Self.monday, answer: .rough))

    await k1.refresh()
    #expect(await k1.leave())
    #expect(relaunched.squadLocal == SquadLocalState())
    #expect(relaunched.snapshot.squad == nil)
  }

  @Test("Offline keeps it; sign-out and removal clear it")
  func clearing() async throws {
    let (harness, store, _) = try await SquadFlowStoreTests.activeSquad()
    #expect(await store.checkIn(.good))
    harness.squad.isOffline = true
    await harness.model.refresh()
    #expect(harness.model.squadLocal.answer?.answer == .good)
    harness.squad.isOffline = false
    let signedOut = try Self.relaunch(harness)
    await signedOut.signOutAndForget()
    #expect(signedOut.squadLocal == SquadLocalState())

    harness.squad.debugRemoveMe()
    await harness.model.refreshSquadMembership()
    #expect(harness.model.squadLocal == SquadLocalState())
    #expect(harness.model.showsSquadRemovalNotice)
  }

  @Test("Snapshots from before the field decode; an unreadable value is dropped, not the snapshot")
  func oldSnapshots() async throws {
    let (harness, store, _) = try await SquadFlowStoreTests.activeSquad()
    #expect(await store.checkIn(.mixed))
    let data = try JSONEncoder().encode(harness.model.snapshot)
    var json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    var squad = try #require(json["squad"] as? [String: Any])
    json["squad"] = nil
    let old = try JSONDecoder().decode(DeviceSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
    #expect(old.squad == nil)
    #expect(old.modules == harness.model.snapshot.modules)

    var answer = try #require(squad["answer"] as? [String: Any])
    answer["answer"] = "from-a-newer-build"
    squad["answer"] = answer
    squad["shareOfferShown"] = nil
    json["squad"] = squad
    let newer = try JSONDecoder().decode(DeviceSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
    #expect(newer.squad?.answer == nil)
    #expect(newer.squad?.shareOfferShown == false)
    #expect(newer.squad?.isActive == true)
  }

  @Test("The server says not checked in (left and rejoined elsewhere): the stored answer of that week goes")
  func serverOverrulesAnswer() {
    var state = SquadLocalState()
    let now = FixedClock.reference
    state.answer = .init(week: Self.monday, answer: .good)
    state.apply(PreviewData.activeSquad(answered: true), now: now)
    #expect(state.answer != nil && state.answeredWeeks == [Self.monday] && state.isActive)
    state.apply(PreviewData.activeSquad(answered: false), now: now)
    #expect(state.answer == nil && state.answeredWeeks.isEmpty)
  }

  // MARK: Week complete and next owner

  @Test("K1-WeekComplete follows the server: a member who joined this week does not delay it")
  func exemptJoiner() async throws {
    let (harness, store, jo) = try await SquadFlowStoreTests.activeSquad()
    let kim = try #require(store.otherMembers.first { $0.displayName == "Kim" })
    harness.clock.advance(by: 7 * Self.day)
    harness.squad.debugAddMember(name: "Lou")
    harness.squad.debugCheckIn(jo, mood: .good)
    harness.squad.debugCheckIn(kim.id, mood: nil)
    #expect(await store.checkIn(.good))
    #expect(store.rows.contains { $0.member.displayName == "Lou" && $0.member.checkedIn == false })
    #expect(store.showsWeekComplete)
    // Not dismissed: still there on Monday, when the push about it arrives, also after a relaunch.
    harness.clock.advance(by: 4 * Self.day)
    let relaunched = SquadStore(app: try Self.relaunch(harness))
    await relaunched.refresh()
    #expect(relaunched.showsWeekComplete)
    relaunched.acknowledgeWeekComplete()
    #expect(relaunched.showsWeekComplete == false)
    let again = SquadStore(app: relaunched.app)
    await again.refresh()
    #expect(again.showsWeekComplete == false)
    // Two weeks later it is no longer reported at all.
    harness.clock.advance(by: 7 * Self.day)
    await again.refresh()
    #expect(again.overview?.lastCompleteWeek == nil)
  }

  @Test("Next owner: named for the owner, never for a member; the old words without the field")
  func nextOwner() async throws {
    let (harness, store, _) = try await SquadFlowStoreTests.activeSquad()
    #expect(store.leaveMessage == "Jo becomes owner.")
    var older = try #require(store.overview)
    older.nextOwnerID = nil
    #expect(
      SquadStore(app: harness.model, phase: .active(older)).leaveMessage
        == "The member who joined first becomes owner.")
    var member = older
    member.role = .member
    #expect(
      SquadStore(app: harness.model, phase: .active(member)).leaveMessage
        == "You can rejoin only with a new code.")
  }

  // MARK: Reminder (SQ-6)

  @Test("Reminder: not while Forming; Sundays 18:00 once Active; this week is left out after the answer")
  func reminderFollowsSquadAndAnswer() async throws {
    let harness = await SquadStoreTests.signedIn()
    #expect(harness.reminders.calendar.isEmpty)
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    #expect(harness.reminders.calendar.isEmpty)
    let jo = harness.squad.debugAddMember(name: "Jo")
    harness.squad.debugAddMember(name: "Kim")
    await store.refresh()
    let pending = harness.reminders.calendar
    #expect(pending.map(\.day) == [0, 7, 14, 21].map { Self.sunday.adding(days: $0) })
    #expect(pending.allSatisfy { $0.hour == 18 && $0.type == "squad_checkin_reminder" })
    #expect(Set(pending.map(\.id)).count == pending.count)
    // Nothing changed: the notification center is left alone.
    let calls = harness.reminders.calendarReplaceCount
    await store.refresh()
    await harness.model.refresh()
    #expect(harness.reminders.calendarReplaceCount == calls)

    #expect(await store.checkIn(.good))
    #expect(harness.reminders.calendar.first?.day == Self.sunday.adding(days: 7))
    #expect(harness.reminders.lastClearsDelivered == true)

    // Below 3 again: Forming, no reminder.
    let member = try #require(store.otherMembers.first { $0.id == jo })
    #expect(await store.remove(member))
    #expect(harness.reminders.calendar.isEmpty)
  }

  @Test("Reminder: Sunday evening keeps the shown one; Monday clears it and plans the new week")
  func reminderOverTheWeekend() async throws {
    let (harness, _, _) = try await SquadFlowStoreTests.activeSquad()
    // Thursday 14:02 → Sunday 18:02.
    harness.clock.advance(by: 3 * Self.day + 4 * 3600)
    await harness.model.refresh()
    #expect(harness.reminders.calendar.first?.day == Self.sunday.adding(days: 7))
    #expect(harness.reminders.lastClearsDelivered == false)
    harness.clock.advance(by: Self.day)
    await harness.model.refresh()
    #expect(harness.reminders.calendar.first?.day == Self.sunday.adding(days: 7))
    #expect(harness.reminders.lastClearsDelivered == true)
  }

  @Test("Reminder: permission, discreet wording, an offline relaunch, leaving and sign-out")
  func reminderFollowsSettings() async throws {
    let (harness, _, _) = try await SquadFlowStoreTests.activeSquad()
    let discreet = try #require(harness.reminders.calendar.first?.body)
    #expect(discreet == "You have a weekly reminder in \(AppBrand.name).")
    await harness.model.setDiscreetNotifications(false).value
    #expect(harness.reminders.calendar.first?.body.contains("squad") == true)
    harness.notifications.current = .denied
    await harness.model.refreshNotifications()
    #expect(harness.reminders.calendar.isEmpty)
    harness.notifications.current = .allowed
    await harness.model.refreshNotifications()
    #expect(harness.reminders.calendar.count == 4)

    harness.squad.isOffline = true
    let relaunched = try Self.relaunch(harness)
    await relaunched.refresh()
    #expect(relaunched.isInSquad == nil)
    #expect(harness.reminders.calendar.count == 4)
    harness.squad.isOffline = false
    await relaunched.signOutAndForget()
    #expect(harness.reminders.calendar.isEmpty)

    let (other, otherStore, _) = try await SquadFlowStoreTests.activeSquad()
    #expect(other.reminders.calendar.count == 4)
    #expect(await otherStore.leave())
    #expect(other.reminders.calendar.isEmpty)
  }

  @Test("Reminder: a new time zone schedules the same Sundays again; a refused request is tried again")
  func reminderReschedules() async throws {
    let (harness, _, _) = try await SquadFlowStoreTests.activeSquad()
    let days = harness.reminders.calendar.map(\.day)
    let calls = harness.reminders.calendarReplaceCount
    harness.clock.calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
    harness.reminders.failsNextCalendarReplace = true
    await harness.model.refreshNotifications()
    #expect(harness.reminders.calendarReplaceCount == calls + 1)
    await harness.model.refreshNotifications()
    #expect(harness.reminders.calendarReplaceCount == calls + 2)
    #expect(harness.reminders.calendar.map(\.day) == days)
    await harness.model.refreshNotifications()
    #expect(harness.reminders.calendarReplaceCount == calls + 2)
  }

  // MARK: Local week and the server's week (Zurich)

  @Test("New York, Sunday evening: my answer counts although the server is already in the next week")
  func answerWestOfZurich() async throws {
    let (harness, store, _) = try await SquadFlowStoreTests.activeSquad()
    harness.clock.calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
    // Thursday 13:02 UTC → Sunday 18:30 in New York = Monday 00:30 in Zurich.
    harness.clock.advance(by: 3 * Self.day + 10 * 3600 + 28 * 60)
    await store.refresh()
    #expect(store.showsCheckInCard)
    #expect(await store.checkIn(.good))
    await store.refresh()
    #expect(store.overview?.me?.checkedIn == false, "the server's new week")
    #expect(store.hasAnsweredThisWeek && !store.showsCheckInCard)
    #expect(store.answerThisWeek == .good)
    let mine = try #require(store.rows.first { $0.member.isMe })
    #expect(mine.hasCheckedIn == true)
    // The reveal gate stays the server's.
    #expect(store.rows.allSatisfy { !$0.viewerAnswered })
    #expect(harness.reminders.calendar.first?.day == Self.sunday.adding(days: 7))
  }

  @Test("Auckland, Monday morning: last week's check-in does not hide the new week's card")
  func answerEastOfZurich() async throws {
    let (harness, store, _) = try await SquadFlowStoreTests.activeSquad()
    harness.clock.calendar.timeZone = try #require(TimeZone(identifier: "Pacific/Auckland"))
    #expect(await store.setShareAnswer(true))
    #expect(await store.checkIn(.good))
    #expect(!store.showsCheckInCard)
    // Thursday 13:02 UTC → Monday 08:00 in Auckland = Sunday 20:00 in Zurich.
    harness.clock.advance(by: 3 * Self.day + 5 * 3600 + 58 * 60)
    #expect(store.showsCheckInCard, "K1 left open over the weekend")
    await store.refresh()
    #expect(store.overview?.me?.checkedIn == true, "the server's old week")
    #expect(store.showsCheckInCard)
    let mine = try #require(store.rows.first { $0.member.isMe })
    #expect(mine.hasCheckedIn == false && mine.moodText == nil)
    #expect(await store.checkIn(.mixed))
    #expect(!store.showsCheckInCard)
    #expect(store.answerThisWeek == .mixed)
  }

  @Test("An answer from another phone is kept when the server moves on to its next week")
  func otherPhonesAnswerFarWest() {
    var state = SquadLocalState()
    let now = FixedClock.reference
    state.apply(PreviewData.activeSquad(answered: true), now: now)
    #expect(state.answeredWeeks == [Self.monday])
    // Sunday 16:00 in Los Angeles = Monday 01:00 in Zurich.
    state.apply(PreviewData.activeSquad(answered: false), now: now.addingTimeInterval(3 * Self.day + 11 * 3600))
    #expect(state.answeredWeeks == [Self.monday])
  }

  @Test("An overview asked for before my answer does not erase it")
  func lateOverview() async throws {
    let (harness, store, _) = try await SquadFlowStoreTests.activeSquad()
    let old = try #require(store.overview)
    let answersSeen = harness.model.squadAnswerCount
    #expect(await store.checkIn(.good))
    await harness.model.squadMembershipChanged(old, answersSeen: answersSeen)
    #expect(harness.model.squadLocal.answer?.answer == .good)
    #expect(harness.reminders.calendar.first?.day == Self.sunday.adding(days: 7))
    // Asked for afterwards: the server wins.
    await harness.model.squadMembershipChanged(old, answersSeen: harness.model.squadAnswerCount)
    #expect(harness.model.squadLocal.answer == nil)
  }

  @Test("Erase notes and photos: the weekly answer goes, the week stays answered")
  func eraseJournal() async throws {
    let (harness, store, _) = try await SquadFlowStoreTests.activeSquad()
    #expect(await store.checkIn(.rough))
    #expect(harness.model.erasePrivateJournal())
    #expect(harness.model.snapshot.squad?.answer == nil)
    #expect(store.answerThisWeek == nil)
    #expect(harness.model.squadLocal.answeredWeeks == [Self.monday])
    await harness.model.refreshNotifications()
    #expect(harness.reminders.calendar.first?.day == Self.sunday.adding(days: 7))
  }

  @Test("Reminder tap on an open K1 that could not load: it reloads and opens the Weekly check-in")
  func reminderTapOnOpenK1() async throws {
    let (harness, _, _) = try await SquadFlowStoreTests.activeSquad()
    let k1 = SquadStore(app: harness.model, takesEntryRequests: true)
    harness.squad.isOffline = true
    await k1.refresh()
    #expect(k1.phase == .failed(.offline))
    harness.squad.isOffline = false
    let opened = harness.model.squadOpenCount
    let payload = try #require(PushPayload(userInfo: ["ungoon": ["type": SquadReminderPlan.type]]))
    await harness.model.openPush(payload)
    // What K1 observes; its `onChange` runs `refresh()`.
    #expect(harness.model.squadOpenCount == opened + 1)
    await k1.refresh()
    #expect(k1.sheet == .checkIn)
    // A push without an entry reloads an open K1 too.
    await harness.model.openPush(PushPayload(type: "squad_cheer"))
    #expect(harness.model.squadOpenCount == opened + 2)
  }

  @Test("Reminder tap: K1 with the Weekly check-in open, also after a cold start; nothing when removed")
  func reminderTap() async throws {
    let (harness, _, _) = try await SquadFlowStoreTests.activeSquad()
    let payload = try #require(PushPayload(userInfo: ["ungoon": ["type": SquadReminderPlan.type]]))
    #expect(payload.isSquadCheckInReminder && payload.destination == .squad)
    let relaunched = try Self.relaunch(harness)
    await relaunched.openPush(payload)
    // The permission was not read before the tap: the pending reminders stay.
    #expect(harness.reminders.calendar.count == 4)
    #expect(relaunched.selectedTab == .partner)
    #expect(relaunched.partnerPath == [.squad])
    let k1 = SquadStore(app: relaunched, takesEntryRequests: true)
    k1.openRequestedEntry()
    #expect(k1.sheet == nil, "waits for the first load")
    await k1.refresh()
    #expect(k1.sheet == .checkIn)

    // Any other squad push opens plain K1.
    await relaunched.openPush(PushPayload(type: "squad_cheer"))
    #expect(relaunched.squadEntryRequest == nil)
    harness.squad.debugRemoveMe()
    await relaunched.openPush(payload)
    let gone = SquadStore(app: relaunched, takesEntryRequests: true)
    await gone.refresh()
    #expect(gone.sheet == nil)
    #expect(gone.phase == .removed)
  }
}
