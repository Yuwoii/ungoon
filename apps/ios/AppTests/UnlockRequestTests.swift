import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// S8 · Unlock request and S9 · Unlock status (build 6 WP-D; UR-1 … UR-5, FL-05), plus the live X1 "Ask {partner}"
/// cards (FL table row 8) and S3-RequestPending. Every state of both stores is reached through the real model and the
/// fake backend; the shield is lifted only through the (fake) ScreenTimeAdapter.
@MainActor
@Suite("S8 / S9 · Unlock requests")
struct UnlockRequestTests {
  /// Protected, paired with Sam; S8 for Porn (Lockdown, no lock period).
  private func composer(_ harness: Harness, _ slot: ModuleSlot = .porn) -> UnlockRequestStore {
    UnlockRequestStore(app: harness.model, slot: slot)
  }

  private func sent(_ harness: Harness, minutes: Int = 15) async throws -> UnlockStatusStore {
    let store = composer(harness)
    store.selectMinutes(minutes)
    await store.send()
    return try #require(store.status)
  }

  private func subtitle(_ harness: Harness, _ slot: ModuleSlot) -> ShieldSubtitleState? {
    harness.model.env.fakeShieldSubtitles?.state(for: slot)
  }

  // MARK: S8

  @Test("S8-Compose: 15 min by default, optional preset reason, the partner preview never names an app")
  func composeDefaults() async {
    let harness = await Harness.protected()
    let store = composer(harness)
    #expect(store.previewText == "Sam sees: “Alex asks to unlock a module for 15 min”.", "no consent (PA-8)")
    await ModuleKindsAskStore(app: harness.model, context: .settings).show()
    await harness.model.partnerConsentSave?.value
    #expect(store.variantID == "S8-Compose")
    #expect(store.minutes == 15)
    #expect(store.durations == [5, 15, 30, 60])
    #expect(store.title == "Ask Sam to unlock")
    #expect(store.durationQuestion == "Porn, for how long?")
    #expect(store.previewText == "Sam sees: “Alex asks to unlock Porn for 15 min”.")
    store.toggleReason(.work)
    store.selectMinutes(30)
    #expect(store.previewText == "Sam sees: “Alex asks to unlock Porn for 30 min · Work”.")
    // VoiceOver: the plain name; "selected" comes from the `.isSelected` trait (UnlockRequestView).
    #expect(store.isSelected(.work))
    #expect(!store.isSelected(.other))
    store.toggleReason(.work)
    #expect(!store.isSelected(.work))
    store.selectMinutes(7)
    #expect(store.minutes == 30)
    #expect(store.canSend)
  }

  @Test("S8 → S9-Waiting: only slot, level, minutes and reason code are sent; the block screen says 'Request sent'")
  func sendWaits() async throws {
    let harness = await Harness.protected()
    let store = composer(harness)
    store.toggleReason(.talkingToSomeone)
    await store.send()
    #expect(store.phase == .sent)
    #expect(store.variantID == "S9-Waiting")
    let payload = try #require(harness.partner.unlocks.sentPayloads.first)
    #expect(payload.slot == .porn)
    #expect(payload.level == .lockdown)
    #expect(payload.requestedMinutes == 15)
    #expect(payload.reasonCode == .talkingToSomeone)
    #expect(try outboundKeys(harness.partner).isSubset(of: OutboundPayloadKeys.allowlist))
    let request = try #require(harness.model.unlockRequests[.porn])
    #expect(subtitle(harness, .porn) == .requestPending(sentAt: request.sentAt))
    let status = try #require(store.status)
    #expect(status.headline == "Waiting for Sam")
    #expect(status.canWithdraw)
    #expect(status.offersGetHelp)
    #expect(status.detailLines.count == 2)
  }

  @Test("S8-LimitReached: 10 min between requests, with the next allowed time")
  func gapLimit() async throws {
    let harness = await Harness.protected()
    _ = try await sent(harness)
    let sentAt = try #require(harness.model.unlockRequests[.porn]?.sentAt)
    harness.clock.advance(by: 4 * 60)
    let store = composer(harness, .gaming)
    #expect(store.variantID == "S8-LimitReached")
    #expect(store.phase == .limitReached(.tooSoon(retryAt: sentAt + 10 * 60)))
    #expect(store.limitDetail == "(10 min between unlock requests)")
    #expect(store.offersGetHelp)
    #expect(!store.canSend)
    await store.send()
    #expect(harness.partner.unlocks.sentPayloads.count == 1)
  }

  @Test("S8-LimitReached: 6 in a rolling 24 h, free again when the oldest leaves the window")
  func dailyLimit() async throws {
    let harness = await Harness.protected()
    let first = harness.model.now
    for _ in 0..<6 {
      _ = try await sent(harness)
      harness.clock.advance(by: 11 * 60)
    }
    let store = composer(harness)
    #expect(store.phase == .limitReached(.dailyLimit(retryAt: first + 24 * 3600)))
    #expect(store.limitTitle?.hasPrefix("That's 6 in 24 hours. You can ask again at ") == true)
    #expect(store.limitTitle?.hasSuffix(" tomorrow.") == true)
  }

  @Test("S8-LimitReached from the backend (429): its retry time wins")
  func serverLimit() async {
    let harness = await Harness.protected()
    let retryAt = harness.model.now + 3 * 3600
    harness.partner.nextError = .rateLimited(retryAt: retryAt)
    let store = composer(harness)
    await store.send()
    #expect(store.phase == .limitReached(.dailyLimit(retryAt: retryAt)))
    #expect(harness.model.unlockRequests[.porn] == nil)
  }

  @Test("S8-Offline: nothing is queued; 'Try again' sends once back online")
  func offline() async {
    let harness = await Harness.protected()
    harness.partner.isOffline = true
    let store = composer(harness)
    await store.send()
    #expect(store.variantID == "S8-Offline")
    #expect(store.offlineTitle == "Sam can't be reached right now. You're offline.")
    #expect(store.offersGetHelp && store.offersTryAgain)
    #expect(harness.partner.unlocks.sentPayloads.isEmpty)
    #expect(harness.model.unlockRequests.isEmpty)
    harness.partner.isOffline = false
    await store.send()
    #expect(store.phase == .sent)
  }

  @Test("S8-Error: the backend failed; 'Try again' is offered")
  func error() async {
    let harness = await Harness.protected()
    harness.partner.nextError = .server
    let store = composer(harness)
    await store.send()
    #expect(store.variantID == "S8-Error")
    #expect(store.errorTitle == "That didn't send. Try again in a moment.")
    #expect(store.offersTryAgain)
  }

  // MARK: S9

  @Test("S9-Approved → S9-Active: re-read from the backend, lifted through the adapter for the approved minutes")
  func approvedAppliesAndEnds() async throws {
    let harness = await Harness.protected()
    let status = try await sent(harness)
    harness.clock.advance(by: 60)
    harness.partner.unlocks.answer = .approve(minutes: 30)
    await status.refresh()
    let appliedAt = harness.model.now
    #expect(status.variantID == "S9-Active")
    #expect(status.phase == .active(until: appliedAt + 30 * 60, minutes: 30))
    #expect(status.detailLines.first == "Sam approved 30 min.")
    let session = try #require(await harness.screenTime.sessions[.porn])
    #expect(session.kind == .partnerGrant)
    #expect(session.target == nil)
    #expect(session.until == appliedAt + 30 * 60)
    let porn = try #require(harness.module(.porn))
    #expect(harness.model.decision(for: porn) == .open(until: appliedAt + 30 * 60, reason: .partnerGrant))
    #expect(harness.model.runtime(for: .porn).usage.approvedUnlocks == 1)
    #expect(subtitle(harness, .porn) == .plain)
    // A second check never applies it twice.
    await status.refresh()
    #expect(harness.model.runtime(for: .porn).usage.approvedUnlocks == 1)
    harness.clock.advance(by: 30 * 60)
    #expect(status.variantID == "S9-Ended")
    #expect(status.offersOK)
    status.acknowledge()
    #expect(harness.model.unlockRequests[.porn] == nil)
  }

  @Test("S9-Approved: a failed lift keeps the approval and 'Try again' applies it within the 10 min")
  func approvedLiftFails() async throws {
    let harness = await Harness.protected()
    let status = try await sent(harness)
    harness.partner.unlocks.answer = .approve(minutes: nil)
    await harness.screenTime.simulateRevocation()
    await status.refresh()
    #expect(status.variantID == "S9-Approved")
    #expect(status.headline == "Sam said yes. Opening Porn…")
    #expect(status.errorText == "Couldn't open Porn. Try again.")
    #expect(status.offersRetryApply)
    #expect(harness.model.runtime(for: .porn).grant == nil)
    await harness.screenTime.simulateApprovalInSettings()
    await status.retryApply()
    #expect(status.variantID == "S9-Active")
    #expect(status.errorText == nil)
  }

  @Test("S9-ApprovalStale: approved but not applied within 10 min; nothing lifts; 'Ask again'")
  func approvalStale() async throws {
    let harness = await Harness.protected()
    let status = try await sent(harness)
    let id = try #require(harness.model.unlockRequests[.porn]?.id)
    harness.partner.unlocks.rows[id]?.status = .approved
    harness.partner.unlocks.rows[id]?.respondedAt = harness.model.now - 11 * 60
    await status.refresh()
    #expect(status.variantID == "S9-ApprovalStale")
    #expect(await harness.screenTime.sessions[.porn] == nil)
    #expect(harness.model.runtime(for: .porn).grant == nil)
    #expect(status.offersAskAgain)
    status.askAgain()
    #expect(status.destination == .askAgain)
  }

  @Test("S9-Denied: the shield stays; Get help and 'Read your why'; counted for UR-6")
  func denied() async throws {
    let harness = await Harness.protected()
    let status = try await sent(harness)
    harness.partner.unlocks.answer = .deny
    await status.refresh()
    #expect(status.variantID == "S9-Denied")
    #expect(status.headline == "Sam said no this time.")
    #expect(status.detailLines == ["Porn stays locked."])
    #expect(status.offersGetHelp && status.offersWhy)
    #expect(await harness.screenTime.sessions[.porn] == nil)
    #expect(subtitle(harness, .porn) == .plain)
    let counts = UnlockRequestPolicy.counts(
      harness.model.unlockHistory, lastDays: 7, now: harness.model.now)
    #expect(counts[.porn] == UnlockCounts(requests: 1, approvals: 0, denials: 1))
  }

  @Test("S9-NoAnswer after 30 min: Get help and the 24 h path, hidden during a lock period (UR-5)")
  func noAnswer() async throws {
    let harness = await Harness.protected()
    let status = try await sent(harness)
    harness.clock.advance(by: 30 * 60)
    #expect(status.variantID == "S9-NoAnswer")
    await status.refresh()
    #expect(harness.model.unlockRequests[.porn]?.status == .expired)
    #expect(status.headline == "No answer from Sam in 30 min.")
    #expect(status.lowerLevelTitle == "Lower the level: 24 h wait")
    status.lowerLevel()
    #expect(status.destination == .module)

    // Gambling has an active lock period: no 24 h row.
    harness.clock.advance(by: 11 * 60)
    let gambling = UnlockRequestStore(app: harness.model, slot: .gambling)
    await gambling.send()
    let locked = try #require(gambling.status)
    harness.clock.advance(by: 30 * 60)
    #expect(locked.variantID == "S9-NoAnswer")
    #expect(locked.lowerLevelTitle == nil)
  }

  @Test("S9-Waiting 'Withdraw': the backend cancels it and the block screen line goes")
  func withdraw() async throws {
    let harness = await Harness.protected()
    let status = try await sent(harness)
    let id = try #require(harness.model.unlockRequests[.porn]?.id)
    await status.withdraw()
    #expect(status.phase == .withdrawn)
    #expect(harness.partner.unlocks.withdrawn == [id])
    #expect(subtitle(harness, .porn) == .plain)
    #expect(status.offersOK)
  }

  @Test("S9 'Withdraw' offline keeps the request and says so")
  func withdrawOffline() async throws {
    let harness = await Harness.protected()
    let status = try await sent(harness)
    harness.partner.isOffline = true
    await status.withdraw()
    #expect(status.variantID == "S9-Waiting")
    #expect(status.errorText == "You're offline. The request is still open.")
  }

  @Test("Push entry (WP-C): S9 by request id, also for a request this phone has not stored")
  func pushEntry() async throws {
    let harness = await Harness.protected()
    _ = try await sent(harness)
    let id = try #require(harness.model.unlockRequests[.porn]?.id)
    harness.partner.unlocks.answer = .deny
    let known = UnlockStatusStore(app: harness.model, requestID: id)
    await known.load()
    #expect(known.slot == .porn)
    #expect(known.variantID == "S9-Denied")

    // A request the backend has but this phone forgot (reinstall): taken over from the backend.
    let other = UUID()
    harness.partner.unlocks.rows[other] = OutgoingUnlockRequest(
      id: other, slot: .gaming, requestedMinutes: 5, reason: nil, sentAt: harness.model.now,
      status: .denied, respondedAt: harness.model.now)
    let adopted = UnlockStatusStore(app: harness.model, requestID: other)
    #expect(adopted.variantID == "S9-Loading")
    await adopted.load()
    #expect(adopted.slot == .gaming)
    #expect(adopted.variantID == "S9-Denied")

    let unknown = UnlockStatusStore(app: harness.model, requestID: UUID())
    await unknown.load()
    #expect(unknown.isUnknown)
    #expect(unknown.offersOK)
  }

  @Test("A foreground applies an approval that arrived while the app was closed (UR-3)")
  func foregroundApplies() async throws {
    let harness = await Harness.protected()
    _ = try await sent(harness)
    harness.partner.unlocks.answer = .approve(minutes: nil)
    await harness.model.refresh()
    #expect(harness.model.unlockRequests[.porn]?.phase(at: harness.model.now).stateID == "S9-Active")
    #expect(await harness.screenTime.sessions[.porn]?.kind == .partnerGrant)
  }

  @Test("Unpairing cancels a waiting request (PA-5)")
  func unpairCancels() async throws {
    let harness = await Harness.protected()
    let status = try await sent(harness)
    try await harness.model.unpair()
    #expect(status.phase == .withdrawn)
    #expect(subtitle(harness, .porn) == .plain)
  }

  @Test("The request survives a relaunch (device snapshot)")
  func persisted() async throws {
    let harness = await Harness.protected()
    _ = try await sent(harness)
    let snapshot = harness.model.snapshot
    let data = try JSONEncoder().encode(snapshot)
    let decoded = try JSONDecoder().decode(DeviceSnapshot.self, from: data)
    #expect(decoded.unlockRequests?[.porn] == harness.model.unlockRequests[.porn])
  }

  // MARK: X1 cards (FL table row 8)

  private func help(_ harness: Harness, _ slot: ModuleSlot) -> GetHelpStore {
    GetHelpStore(
      app: harness.model,
      context: HelpContext(origin: .shield(ShieldHandoff(slot: slot, at: harness.model.now))))
  }

  @Test("X1-Shield-Lockdown-Paired leads to S9 while the request is in flight")
  func lockdownCardFollowsTheRequest() async throws {
    let harness = await Harness.protected()
    _ = try await sent(harness)
    let store = help(harness, .porn)
    #expect(store.cardActionTitle == "See your request")
    store.performCardAction()
    #expect(store.destination == .unlockStatus(.porn))
  }

  @Test("X1-Shield-LockActive with a partner: a timed unlock may still be asked for (brief D5)")
  func lockActiveWithPartner() async {
    let harness = await Harness.protected()
    let store = help(harness, .gambling)
    #expect(store.variantID == "X1-Shield-Lockdown-Paired")
    #expect(store.cardAction == .askPartner)
    #expect(store.isCardActionEnabled)
  }

  @Test("X1-Shield-CapReached with a partner: 'Ask Sam to open it' joins the card")
  func capReachedAsks() async {
    let harness = await Harness.protected()
    harness.model.debugUseAllNudgeOpensToday()
    let store = help(harness, .social)
    #expect(store.variantID == "X1-Shield-CapReached")
    #expect(store.cardAction == .askPartner)
    #expect(store.cardActionTitle == "Ask Sam to open it")
    store.performCardAction()
    #expect(store.destination == .unlockRequest(.social))
  }

  @Test("X1-Shield-CapReached without a partner: no ask")
  func capReachedSolo() async {
    let harness = await Harness.protected(paired: false)
    harness.model.debugUseAllNudgeOpensToday()
    let store = help(harness, .social)
    #expect(store.variantID == "X1-Shield-CapReached")
    #expect(store.cardAction == nil)
  }

  @Test("X1-Shield-Commit with the allowance used: 'Ask Sam' as a second button; not before")
  func commitAllowanceUsedAsks() async throws {
    let harness = await Harness.protected()
    let before = help(harness, .gaming)
    #expect(before.variantID == "X1-Shield-Commit")
    #expect(before.secondaryAskTitle == nil)
    var gaming = try #require(harness.module(.gaming))
    gaming.commit.allowanceMinutes = 0
    harness.model.setUpModules([gaming])
    let store = help(harness, .gaming)
    #expect(store.cardAction == .startCommitWait)
    #expect(store.secondaryAskTitle == "Ask Sam to open it")
    store.askPartner()
    #expect(store.destination == .unlockRequest(.gaming))
  }
}

/// Build 6 follow-up: the M1 banner for an own unlock request (S9 "reached as an M1 banner while a request is
/// active") and the live "Ask {partner}" on X1's M7 card (LV-11).
@MainActor
@Suite("M1 unlock banner · X1 from M7 'Ask'")
struct UnlockBannerAndGateAskTests {
  @Test("M1: no banner without a request; one per request while waiting, opening or open; none once finished")
  func homeBanner() async throws {
    let harness = await Harness.protected()
    let home = HomeStore(app: harness.model)
    #expect(home.unlockBanners.isEmpty)
    #expect(home.unlockBannersChangeAt == nil)

    let composer = UnlockRequestStore(app: harness.model, slot: .porn)
    await composer.send()
    let request = try #require(harness.model.unlockRequests[.porn])
    let waiting = try #require(home.unlockBanners.first)
    #expect(home.unlockBanners.count == 1)
    #expect(waiting.id == request.id)
    #expect(waiting.stateID == "S9-Waiting")
    #expect(waiting.kind == .info)
    #expect(waiting.title == "Waiting for Sam")
    #expect(waiting.message == "Porn · 15 min · sent \(Fmt.time(request.sentAt, harness.model.calendar))")
    #expect(home.unlockBannersChangeAt == request.expiresAt)

    home.openUnlockStatus(waiting.id)
    #expect(harness.model.homePath.last == .unlockStatus(requestID: request.id))

    harness.partner.unlocks.answer = .approve(minutes: nil)
    _ = try await harness.model.checkUnlockRequest(.porn)
    let open = try #require(home.unlockBanners.first)
    let until = harness.model.now + 15 * 60
    #expect(open.stateID == "S9-Active")
    #expect(open.kind == .success)
    #expect(open.title == "Porn is open until \(Fmt.time(until, harness.model.calendar)).")
    #expect(open.message == "Sam approved 15 min.")
    #expect(home.unlockBannersChangeAt == until)

    harness.clock.advance(by: 15 * 60)
    home.clockDidPass()
    #expect(home.unlockBanners.isEmpty)
  }

  @Test("M1: a denied or unanswered request shows no banner")
  func finishedShowNoBanner() async throws {
    let harness = await Harness.protected()
    let home = HomeStore(app: harness.model)
    await UnlockRequestStore(app: harness.model, slot: .porn).send()
    harness.partner.unlocks.answer = .deny
    _ = try await harness.model.checkUnlockRequest(.porn)
    #expect(home.unlockBanners.isEmpty)

    harness.clock.advance(by: 11 * 60)
    await UnlockRequestStore(app: harness.model, slot: .gaming).send()
    #expect(home.unlockBanners.count == 1)
    harness.clock.advance(by: 30 * 60)
    #expect(home.unlockBanners.isEmpty)
  }

  @Test("X1 from M7 'Ask Sam': Get help closes and M7 sends the weakening request once")
  func gateAskSendsFromM7() async throws {
    let model = PreviewData.model(.protected)
    let fake = try #require(model.env.partner as? FakePartnerService)
    let gate = PreviewData.gateStore(model, slot: .porn, to: .commit)
    #expect(gate.variantID == "M7-LockdownChoice")
    gate.openHelp()
    let help = try #require(model.helpPresentation)
    let store = GetHelpStore(app: model, context: help)
    store.askPartnerFromGate()
    #expect(model.helpPresentation == nil)
    await gate.takeAskFromHelp()
    #expect(gate.variantID == "M7-Sent")
    #expect(fake.sentWeakeningRequests.count == 1)
    #expect(model.gateAskRequest == nil)
    // Taken once: a second call sends nothing.
    await gate.takeAskFromHelp()
    #expect(fake.sentWeakeningRequests.count == 1)
  }

  @Test("X1 from M7 'Ask' for another module, or while a request is already sent, sends nothing")
  func gateAskIgnoredElsewhere() async throws {
    let model = PreviewData.model(.protected)
    let fake = try #require(model.env.partner as? FakePartnerService)
    let gate = PreviewData.gateStore(model, slot: .porn, to: .commit)
    model.requestGateAsk(.gambling)
    await gate.takeAskFromHelp()
    #expect(fake.sentWeakeningRequests.isEmpty)
    #expect(model.gateAskRequest == .gambling)

    await gate.askPartner()
    model.requestGateAsk(.porn)
    await gate.takeAskFromHelp()
    #expect(fake.sentWeakeningRequests.count == 1)
  }
}
