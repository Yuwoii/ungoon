import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Squads K5: the K1 rows and the K2–K6 sheet stores on `FakeSquadService`.
@MainActor
@Suite("Squads K5 · screens' stores")
struct SquadFlowStoreTests {
  /// Signed in, Active squad of Alex (owner) + Jo + Kim.
  static func activeSquad() async throws -> (Harness, SquadStore, jo: UUID) {
    let harness = await SquadStoreTests.signedIn()
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    let jo = harness.squad.debugAddMember(name: "Jo", overall: 30, shareAnswer: true)
    harness.squad.debugAddMember(name: "Kim")
    await store.refresh()
    return (harness, store, jo)
  }

  // MARK: K1

  @Test("K1 rows: forming shows names only; active shows ✓/not yet, hidden mood until I answer, streak or —")
  func rows() async throws {
    let harness = await SquadStoreTests.signedIn()
    let store = SquadStore(app: harness.model)
    #expect(await store.create())
    let forming = try #require(store.rows.first)
    #expect(forming.name == "Alex (owner) · you")
    #expect(forming.checkInText == nil)
    #expect(forming.streakText == nil)
    #expect(store.formingLine == "1 of at least 3 people")
    #expect(store.inviteMoreTitle == "Invite 2 more")

    let jo = harness.squad.debugAddMember(name: "Jo", overall: 30, shareAnswer: true)
    harness.squad.debugAddMember(name: "Kim")
    harness.squad.debugCheckIn(jo, mood: .rough)
    await store.refresh()
    #expect(store.showsCheckInCard)
    let joRow = try #require(store.rows.first { $0.member.displayName == "Jo" })
    #expect(joRow.checkInText == "Checked in")
    #expect(joRow.moodText == "Hidden")
    #expect(joRow.encouragementText == nil)
    #expect(joRow.streakText == "30 d")
    #expect(joRow.accessibilityLabel.contains("answer hidden until you check in"))
    let kimRow = try #require(store.rows.first { $0.member.displayName == "Kim" })
    #expect(kimRow.checkInText == "Not yet")
    #expect(kimRow.streakText == "—")
    #expect(kimRow.accessibilityLabel.contains("no streak shown"))

    #expect(await store.checkIn(.good))
    #expect(store.showsCheckInCard == false)
    let revealed = try #require(store.rows.first { $0.member.displayName == "Jo" })
    #expect(revealed.moodText == "Rough")
    #expect(revealed.encouragementText != nil)
    #expect(
      revealed.accessibilityLabel
        == "Jo, member, checked in this week, rough week, streak 30 days, could use some encouragement this week")
  }

  @Test("K1-WeekComplete: once everyone checked in; Nice hides it for this week")
  func weekComplete() async throws {
    let (harness, store, jo) = try await Self.activeSquad()
    #expect(store.showsWeekComplete == false)
    harness.squad.debugCheckIn(jo, mood: .good)
    let kim = try #require(store.otherMembers.first { $0.displayName == "Kim" })
    harness.squad.debugCheckIn(kim.id, mood: nil)
    #expect(await store.checkIn(.mixed))
    #expect(store.showsWeekComplete)
    #expect(store.weekCompleteLine != nil)
    store.acknowledgeWeekComplete()
    #expect(store.showsWeekComplete == false)
    #expect(SquadStore(app: harness.model, phase: store.phase).showsWeekComplete == false)
  }

  @Test("K1 signed out: K1-None (Start / Join lead to sign-in), never K1-Error")
  func signedOut() async {
    let harness = await Harness.protected(paired: false)
    harness.squad.me = nil  // the service refuses with `.notSignedIn`, as the live one does without a session
    let store = SquadStore(app: harness.model)
    await store.refresh()
    #expect(harness.squad.calls.last == "overview")
    #expect(store.phase == .none)
    #expect(store.lastError == nil)
    #expect(SquadStartStore(squad: store).phase == .needsAccount)
    #expect(SquadJoinStore(squad: store).phase == .needsAccount)
  }

  @Test("K1 signed out after a load: the old squad is dropped, K1-None")
  func signedOutAfterLoad() async throws {
    let (harness, store, _) = try await Self.activeSquad()
    harness.squad.nextError = .notSignedIn
    await store.refresh()
    #expect(store.phase == .none)
    #expect(store.isInSquad == false)
    #expect(store.invite == nil)
  }

  @Test("K1 header and plural lines: Forming count, Invite N more, Active people and weeks")
  func headerLines() async throws {
    let (_, store, _) = try await Self.activeSquad()
    #expect(store.formingLine == nil)
    #expect(store.inviteMoreTitle == nil)
    let line = try #require(store.activeHeaderLine)
    #expect(line.hasPrefix("3 people · Squad streak: "))
    #expect(line.hasSuffix(" weeks"))
    #expect(
      SquadSharedData.spokenList
        == "your name, your Weekly check-in, your answer, if you share it, one streak number, if shared, 4 items")
  }

  @Test("K1: my own row opens no sheet")
  func ownRow() async throws {
    let (_, store, _) = try await Self.activeSquad()
    let me = try #require(store.overview?.me)
    store.openMember(me)
    #expect(store.sheet == nil)
    let other = try #require(store.otherMembers.first)
    store.openMember(other)
    #expect(store.sheet == .member(other))
  }

  // MARK: K2 / join

  @Test("K2: signed out → NeedsAccount; signed in → create → done (Forming)")
  func start() async {
    let harness = await Harness.protected(paired: false)
    let squad = SquadStore(app: harness.model)
    let start = SquadStartStore(squad: squad)
    #expect(start.phase == .needsAccount)
    harness.partner.account = PreviewData.alex
    await harness.model.refresh()
    start.signInFinished()
    #expect(start.phase == .explain)
    await start.start()
    #expect(start.phase == .done)
    #expect(squad.isInSquad)
  }

  @Test("K2: a failure stays on K2 with plain words")
  func startFails() async {
    let harness = await SquadStoreTests.signedIn()
    let start = SquadStartStore(squad: SquadStore(app: harness.model))
    harness.squad.isOffline = true
    await start.start()
    #expect(start.phase == .failed(.offline))
    #expect(start.errorText == "You're offline. Squads need a connection.")
  }

  @Test("Join: squad code → P4-Squad → join; partner code and bad code are told apart")
  func join() async throws {
    let harness = await SquadStoreTests.signedIn()
    let owner = FakeSquadService.Member(
      id: UUID(), name: "Jo", role: .owner, joinedWeek: LocalDay(year: 2026, month: 11, day: 23))
    harness.squad.knownSquadInvites["ABCD2345"] = [owner]
    let squad = SquadStore(app: harness.model)
    await squad.refresh()
    let join = SquadJoinStore(squad: squad)
    #expect(join.phase == .entry)
    join.normaliseInput("k7p2xq9m")
    #expect(join.code == "K7P2-XQ9M")
    await join.continueTapped()
    #expect(join.phase == .partnerCode(inviter: "Alex"))
    join.phase = .entry
    join.normaliseInput("ZZZZ2222")
    await join.continueTapped()
    #expect(join.phase == .failed(.invalidCode))
    join.paste(["abcd-2345"])
    #expect(join.phase == .entry)
    await join.continueTapped()
    #expect(join.phase == .confirm(inviter: "Jo"))
    await join.join()
    #expect(join.phase == .done)
    #expect(squad.isInSquad)
    // P4-InSquad: decided on the phone, no lookup call.
    let again = SquadJoinStore(squad: squad, code: "ABCD2345")
    let calls = harness.squad.calls.count
    await again.continueTapped()
    #expect(again.phase == .inSquad)
    #expect(harness.squad.calls.count == calls)
  }

  // MARK: K3

  @Test("K3: one code per process while valid; expired → New code; full and limit states")
  func invite() async throws {
    let (harness, squad, _) = try await Self.activeSquad()
    let k3 = SquadInviteStore(squad: squad)
    await k3.appear()
    guard case .ready(let first) = k3.phase else {
      Issue.record("expected K3-Ready, got \(k3.phase)")
      return
    }
    #expect(k3.shareText(first).contains(SquadInviteStore.formatted(first.code)))
    #expect(k3.shareText(first).contains("Alex"))
    let reopened = SquadInviteStore(squad: squad)
    await reopened.appear()
    #expect(reopened.phase == .ready(first))
    harness.clock.advance(by: 25 * 3600)
    reopened.checkExpiry()
    #expect(reopened.phase == .expired)
    // 3 members + up to 3 open codes; the limit, then full.
    for _ in 0..<4 { await reopened.create() }
    #expect(reopened.phase == .limit)
    harness.squad.isOffline = true
    await reopened.create()
    #expect(reopened.phase == .offline)
  }

  @Test("K3: after someone joined, a reopened K3 makes a new code (codes work once); New code from Ready")
  func inviteUsed() async throws {
    let (harness, squad, _) = try await Self.activeSquad()
    let k3 = SquadInviteStore(squad: squad)
    await k3.appear()
    guard case .ready(let first) = k3.phase else {
      Issue.record("expected K3-Ready, got \(k3.phase)")
      return
    }
    harness.squad.debugAddMember(name: "Lee")
    let reopened = SquadInviteStore(squad: squad)
    #expect(reopened.phase == .creating)
    await reopened.appear()
    guard case .ready(let second) = reopened.phase else {
      Issue.record("expected K3-Ready, got \(reopened.phase)")
      return
    }
    #expect(second.code != first.code)
    await reopened.create()
    guard case .ready(let third) = reopened.phase else {
      Issue.record("expected K3-Ready, got \(reopened.phase)")
      return
    }
    #expect(third.code != second.code)
  }

  // MARK: K4

  @Test("K4: confirm line from my switches; Done offers sharing once; Yes resends with the mood")
  func checkIn() async throws {
    let (harness, squad, _) = try await Self.activeSquad()
    let k4 = SquadCheckInStore(squad: squad)
    await k4.appear()
    #expect(squad.sharing?.shareAnswer == false)
    k4.choose(.rough)
    #expect(k4.confirmLine(.rough) == "Your squad will see: you checked in this week.")
    #expect(k4.roughLine(.rough) == nil)
    await k4.save()
    #expect(k4.phase == .done(offersShare: true))
    #expect(harness.squad.sentCheckIns.last?.mood == nil)
    await k4.acceptShare()
    #expect(k4.phase == .finished)
    #expect(harness.squad.sentCheckIns.last?.mood == .rough)
    #expect(
      k4.confirmLine(.rough) == "Your squad will see: you checked in, Rough.")
    #expect(k4.roughLine(.rough) != nil)

    // Shown once: after "Not now" another K4 does not offer again.
    #expect(await squad.setShareAnswer(false))
    let again = SquadCheckInStore(squad: squad, phase: .confirm(.good))
    await again.save()
    #expect(again.phase == .done(offersShare: false))
  }

  @Test("K4-Done Yes fails: its own state; Try again shares and resends with the mood")
  func acceptShareFails() async throws {
    let (harness, squad, _) = try await Self.activeSquad()
    let k4 = SquadCheckInStore(squad: squad)
    await k4.appear()
    k4.choose(.rough)
    await k4.save()
    #expect(k4.phase == .done(offersShare: true))
    harness.squad.isOffline = true
    await k4.acceptShare()
    #expect(k4.phase == .shareFailed(.offline))
    #expect(k4.errorText == "You're offline. Squads need a connection.")
    harness.squad.isOffline = false
    await k4.acceptShare()
    #expect(k4.phase == .finished)
    #expect(harness.squad.sentCheckIns.last?.mood == .rough)
  }

  @Test("K4 save with the switches unknown: read first; the app learns the share switch and publishes once")
  func checkInReadsSharing() async throws {
    let (harness, _, _) = try await Self.activeSquad()
    let relaunched = AppModel(environment: harness.model.env, snapshot: harness.model.snapshot)
    relaunched.setSquadMembership(true)
    #expect(relaunched.squadSharesStreak == nil)
    let published = harness.squad.publishedStats.count
    let store = SquadStore(app: relaunched)
    #expect(store.sharing == nil)
    #expect(await store.checkIn(.good))
    #expect(store.sharing != nil)
    #expect(relaunched.squadSharesStreak == true)
    await store.statsUpload?.value
    #expect(harness.squad.publishedStats.count == published + 1)
  }

  @Test("K4: a failed save keeps the answer and the error")
  func checkInFails() async throws {
    let (harness, squad, _) = try await Self.activeSquad()
    let k4 = SquadCheckInStore(squad: squad)
    await k4.appear()
    k4.choose(.good)
    harness.squad.isOffline = true
    await k4.save()
    #expect(k4.phase == .failed(.good, .offline))
    harness.squad.isOffline = false
    await k4.save()
    #expect(k4.phase == .done(offersShare: true))
  }

  // MARK: K5

  @Test("K5: cheer → sent; again → limit; remove only for the owner; block then leave")
  func member() async throws {
    let (harness, squad, joID) = try await Self.activeSquad()
    let jo = try #require(squad.otherMembers.first { $0.id == joID })
    let k5 = SquadMemberStore(squad: squad, member: jo)
    #expect(k5.notice == nil)
    #expect(k5.canRemove)
    await k5.cheer()
    #expect(k5.notice == .cheerSent)
    #expect(k5.noticeText == "Cheer sent. Jo gets it this evening.")
    #expect(k5.canCheer == false)
    let reopened = SquadMemberStore(squad: squad, member: jo)
    #expect(reopened.notice == .cheerLimit)
    #expect(reopened.noticeText == "You already cheered Jo today.")

    k5.askBlock()
    #expect(k5.phase == .confirmBlock)
    await k5.confirmBlock()
    #expect(k5.phase == .blocked)
    #expect(harness.squad.blocked.contains(joID))
    // Leave after a block asks first, with K6's words (the owner hands the squad over).
    await k5.leaveAfterBlock()
    #expect(k5.phase == .blocked)
    k5.askLeave()
    #expect(k5.phase == .confirmLeave)
    #expect(k5.leaveTitle == "Leave your squad?")
    #expect(k5.leaveMessage == "Jo becomes owner.")
    k5.cancelLeave()
    #expect(k5.phase == .blocked)
    k5.askLeave()
    await k5.leaveAfterBlock()
    #expect(k5.phase == .closed)
    #expect(squad.phase == .none)
  }

  @Test("K5: the owner removes a member; a member sees no Remove")
  func remove() async throws {
    let (harness, squad, joID) = try await Self.activeSquad()
    let jo = try #require(squad.otherMembers.first { $0.id == joID })
    let k5 = SquadMemberStore(squad: squad, member: jo)
    k5.askRemove()
    #expect(k5.phase == .confirmRemove)
    await k5.confirmRemove()
    #expect(k5.phase == .closed)
    #expect(harness.squad.members.contains { $0.id == joID } == false)

    let member = SquadStore(
      app: harness.model, phase: .active(PreviewData.activeSquad(answered: false).with(role: .member)))
    let other = try #require(member.otherMembers.first)
    let sheet = SquadMemberStore(squad: member, member: other)
    #expect(sheet.canRemove == false)
    sheet.askRemove()
    #expect(sheet.phase == .actions)
  }

  @Test("Report: a mail to the published contact that carries opaque ids only")
  func report() throws {
    let contact = try #require(AppBrand.contactEmail)
    let (member, reporter) = (UUID(), UUID())
    let url = try #require(SquadReport.mailURL(member: member, reporter: reporter))
    let parts = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
    #expect(parts.scheme == "mailto")
    #expect(parts.path == contact)
    #expect(
      parts.queryItems?.first { $0.name == "body" }?.value
        == "member: \(member.uuidString)\nreporter: \(reporter.uuidString)")
  }

  // MARK: K6

  @Test("K6: switches read first; share streak off/on; leave as member and as owner")
  func settings() async throws {
    let (harness, squad, _) = try await Self.activeSquad()
    let k6 = SquadSettingsStore(squad: squad)
    await k6.appear()
    #expect(k6.shareStreak == true)
    #expect(k6.shareAnswer == false)
    await k6.setShareStreak(false)
    #expect(k6.shareStreak == false)
    #expect(harness.model.squadSharesStreak == false)
    #expect(k6.leaveTitle == "Leave your squad?")
    #expect(k6.leaveMessage == "Jo becomes owner.")
    k6.askLeave()
    await k6.confirmLeave()
    #expect(k6.phase == .left)
    #expect(squad.phase == .none)
    #expect(harness.model.isInSquad == false)
  }

  @Test("K6: a lone owner's squad ends; a member rejoins only with a new code")
  func leaveMessages() async throws {
    let harness = await SquadStoreTests.signedIn()
    let squad = SquadStore(app: harness.model)
    #expect(await squad.create())
    #expect(SquadSettingsStore(squad: squad).leaveMessage == "The squad ends.")
    let member = SquadStore(
      app: harness.model, phase: .active(PreviewData.activeSquad(answered: false).with(role: .member)))
    let k6 = SquadSettingsStore(squad: member)
    #expect(k6.leaveTitle == "Leave Alex's squad?")
    #expect(k6.leaveMessage == "You can rejoin only with a new code.")
  }

  @Test("K6: unknown switches when the read fails (disabled, error shown)")
  func settingsOffline() async throws {
    let (harness, squad, _) = try await Self.activeSquad()
    harness.squad.isOffline = true
    let k6 = SquadSettingsStore(squad: squad)
    await k6.appear()
    #expect(k6.shareStreak == nil)
    #expect(k6.errorText == "You're offline. Squads need a connection.")
  }
}

extension SquadOverview {
  /// Tests: the same squad seen with another own role (the owner row stays Alex).
  func with(role: SquadRole) -> SquadOverview {
    var copy = self
    copy.role = role
    copy.members = members.map { member in
      var row = member
      if row.isMe { row.isMe = false }
      return row
    }
    if role == .member, let index = copy.members.firstIndex(where: { $0.displayName == "Kim" }) {
      copy.members[index].isMe = true
    }
    return copy
  }
}
