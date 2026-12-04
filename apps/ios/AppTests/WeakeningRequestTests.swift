import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// LV-11 "Ask partner": the request lives in `AppModel`, not in the M7 sheet. Closing the sheet (or the app) must
/// not orphan it: M2 shows it, re-opening the gate for the same change resumes it, and an answer is applied or
/// shown whenever it arrives.
@MainActor
@Suite("M7-Sent survives closing the sheet (LV-11, FL-06)")
struct WeakeningRequestTests {
  /// `.protected`: paired with Sam, Porn at Lockdown without a lock period.
  private func setUp() throws -> (model: AppModel, fake: FakePartnerService) {
    let model = PreviewData.model(.protected)
    return (model, try #require(model.env.partner as? FakePartnerService))
  }

  private func ask(_ model: AppModel) async throws -> OpenWeakeningRequest {
    let gate = PreviewData.gateStore(model, slot: .porn, to: .commit)
    #expect(gate.variantID == "M7-LockdownChoice")
    await gate.askPartner()
    #expect(gate.variantID == "M7-Sent")
    return try #require(model.weakeningRequests[.porn])
  }

  @Test("Ask, close the sheet: M2 shows the request and the same change re-opens as M7-Sent")
  func requestOutlivesTheSheet() async throws {
    let (model, fake) = try setUp()
    let open = try await ask(model)
    #expect(open.state == .pending && open.sentAt == model.now && !open.isDelete)

    // The sheet's store is gone; M2 reads the model.
    let detail = ModuleDetailStore(app: model, slot: .porn)
    #expect(detail.requestTitle == "Asked Sam at \(Fmt.time(model.now, model.calendar)).")
    #expect(detail.requestMessage == "Porn stays at Lockdown until they answer.")
    #expect(detail.canWithdrawRequest)
    // Another module shows nothing.
    #expect(ModuleDetailStore(app: model, slot: .gaming).requestTitle == nil)

    // M4 → M7 again for the same change: resumed, not asked a second time.
    let before = model.snapshot
    let again = PreviewData.gateStore(model, slot: .porn, to: .commit)
    #expect(again.phase == .sent(requestID: open.id, at: open.sentAt))
    again.start()
    let unchanged = model.snapshot == before
    #expect(unchanged, "resuming M7-Sent writes nothing")
    #expect(fake.sentWeakeningRequests.count == 1)

    // "View" on M2 opens the same state.
    detail.viewRequest()
    guard case .gate(let viewed) = detail.sheet else {
      Issue.record("expected the gate sheet")
      return
    }
    #expect(viewed.variantID == "M7-Sent")

    // A different change to the same module is a new question.
    #expect(PreviewData.gateStore(model, slot: .porn, to: .nudge).variantID == "M7-LockdownChoice")
  }

  @Test("Withdraw (from the resumed M7 or from M2) clears it here and on the backend")
  func withdraw() async throws {
    let (model, fake) = try setUp()
    let first = try await ask(model)
    let resumed = PreviewData.gateStore(model, slot: .porn, to: .commit)
    await resumed.withdraw()
    #expect(resumed.variantID == "M7-LockdownChoice")
    #expect(model.weakeningRequests.isEmpty)
    #expect(try await fake.weakeningRequestStatus(first.id) == .withdrawn)
    #expect(ModuleDetailStore(app: model, slot: .porn).requestTitle == nil)
    #expect(PreviewData.gateStore(model, slot: .porn, to: .commit).variantID == "M7-LockdownChoice")

    let second = try await ask(model)
    let detail = ModuleDetailStore(app: model, slot: .porn)
    await detail.withdrawRequest()
    #expect(model.weakeningRequests.isEmpty)
    #expect(try await fake.weakeningRequestStatus(second.id) == .withdrawn)
    #expect(model.modules[.porn]?.level == .lockdown)
  }

  @Test("An approval that arrives while M7 is closed is applied on the next foreground")
  func approvalAppliesOnRefresh() async throws {
    let (model, fake) = try setUp()
    _ = try await ask(model)
    await model.refresh()
    #expect(model.weakeningRequests[.porn]?.state == .pending)
    #expect(model.modules[.porn]?.level == .lockdown)

    fake.weakeningAnswer = .approved
    await model.refresh()
    #expect(model.modules[.porn]?.level == .commit)
    #expect(model.weakeningRequests.isEmpty)
    // TA-4: the applied weakening is reported once (slot + levels only).
    #expect(fake.sentTamperEvents.count == 1)
  }

  @Test("A denial that arrives while M7 is closed stays on M2 until M7-Denied was seen")
  func denialIsShownOnce() async throws {
    let (model, fake) = try setUp()
    _ = try await ask(model)
    fake.weakeningAnswer = .denied
    await model.refresh()
    #expect(model.weakeningRequests[.porn]?.state == .denied)
    #expect(model.modules[.porn]?.level == .lockdown)

    let detail = ModuleDetailStore(app: model, slot: .porn)
    #expect(detail.requestTitle == "Sam said no. Porn stays at Lockdown.")
    #expect(detail.requestMessage == nil)
    #expect(!detail.canWithdrawRequest)

    detail.viewRequest()
    guard case .gate(let gate) = detail.sheet else {
      Issue.record("expected the gate sheet")
      return
    }
    #expect(gate.variantID == "M7-Denied")
    // Building the store wrote nothing; showing it does.
    #expect(model.weakeningRequests[.porn] != nil)
    gate.start()
    #expect(model.weakeningRequests.isEmpty)
    #expect(detail.requestTitle == nil)
  }

  @Test("Check for an answer: pending leaves a 'checked' time; expiry shows M7-Expired and clears")
  func checkAnswer() async throws {
    let (model, fake) = try setUp()
    _ = try await ask(model)
    let gate = PreviewData.gateStore(model, slot: .porn, to: .commit)
    #expect(gate.checkedAt == nil)
    (model.env.clock as? FixedClock)?.advance(by: 120)
    await gate.checkAnswer()
    #expect(gate.variantID == "M7-Sent")
    #expect(gate.checkedAt == model.now)
    #expect(model.weakeningRequests[.porn]?.state == .pending)

    fake.weakeningAnswer = .expired
    await gate.checkAnswer()
    #expect(gate.variantID == "M7-Expired")
    #expect(model.weakeningRequests.isEmpty)

    // "Ask again" is a new request.
    fake.weakeningAnswer = .pending
    await gate.askAgain()
    #expect(gate.variantID == "M7-Sent")
    #expect(fake.sentWeakeningRequests.count == 2)
    #expect(model.weakeningRequests[.porn]?.state == .pending)
  }

  @Test("Check for an answer applies an approval and closes M7")
  func checkAnswerApproved() async throws {
    let (model, fake) = try setUp()
    _ = try await ask(model)
    let gate = PreviewData.gateStore(model, slot: .porn, to: .commit)
    fake.weakeningAnswer = .approved
    await gate.checkAnswer()
    #expect(gate.phase == .done)
    #expect(model.modules[.porn]?.level == .commit)
    #expect(model.weakeningRequests.isEmpty)
  }

  @Test("'Wait 24 hours instead' withdraws the request; an edit of the module closes it too")
  func replacedByWaitOrEdit() async throws {
    let (model, fake) = try setUp()
    let first = try await ask(model)
    let gate = PreviewData.gateStore(model, slot: .porn, to: .commit)
    await gate.waitInstead()
    #expect(gate.variantID == "M8-Waiting")
    #expect(model.weakeningRequests.isEmpty)
    #expect(model.pending.bySlot[.porn] != nil)
    #expect(try await fake.weakeningRequestStatus(first.id) == .withdrawn)
    await model.cancelPendingChange(.porn)

    // A strengthening edit applies at once; the request was computed against the old settings.
    let second = try await ask(model)
    var stricter = try #require(model.modules[.porn])
    stricter.nudge.openCap = max(1, stricter.nudge.openCap - 1)
    #expect(model.gate(for: stricter) == .applyNow)
    await model.commit(stricter)
    #expect(model.weakeningRequests.isEmpty)
    fake.weakeningAnswer = .approved
    #expect(try await fake.weakeningRequestStatus(second.id) == .withdrawn)
    #expect(model.modules[.porn]?.level == .lockdown)
  }

  @Test("A newer request for the same module replaces the older one")
  func newerReplacesOlder() async throws {
    let (model, fake) = try setUp()
    let first = try await ask(model)
    let other = PreviewData.gateStore(model, slot: .porn, to: .nudge)
    await other.askPartner()
    let current = try #require(model.weakeningRequests[.porn])
    #expect(current.id != first.id && current.proposed.level == .nudge)
    #expect(try await fake.weakeningRequestStatus(first.id) == .withdrawn)
    #expect(PreviewData.gateStore(model, slot: .porn, to: .commit).variantID == "M7-LockdownChoice")
  }

  @Test("Offline while asking: nothing is remembered, the error is shown")
  func askOffline() async throws {
    let (model, fake) = try setUp()
    fake.isOffline = true
    let gate = PreviewData.gateStore(model, slot: .porn, to: .commit)
    await gate.askPartner()
    #expect(gate.variantID == "M7-LockdownChoice")
    #expect(gate.errorText != nil)
    #expect(model.weakeningRequests.isEmpty)
  }

  @Test("Offline on a foreground keeps the request")
  func refreshOfflineKeepsRequest() async throws {
    let (model, fake) = try setUp()
    _ = try await ask(model)
    fake.isOffline = true
    await model.refresh()
    #expect(model.weakeningRequests[.porn]?.state == .pending)
  }

  @Test("The request is part of the device snapshot; older snapshots without it still load")
  func snapshotRoundTrip() async throws {
    let (model, _) = try setUp()
    let open = try await ask(model)
    let data = try JSONEncoder().encode(model.snapshot)
    let decoded = try JSONDecoder().decode(DeviceSnapshot.self, from: data)
    #expect(decoded.weakeningRequests == [.porn: open])

    var object = try #require(
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(DeviceSnapshot()))
        as? [String: Any])
    object.removeValue(forKey: "weakeningRequests")
    let old = try JSONSerialization.data(withJSONObject: object)
    #expect(try JSONDecoder().decode(DeviceSnapshot.self, from: old) == DeviceSnapshot())
  }

  @Test("Relaunch: the request is still open, M7 resumes, and a later approval applies")
  func relaunch() async throws {
    let install = try SimulatedInstall()
    let first = install.launch()
    try await install.onboard(first.model)
    first.partner.account = PreviewData.alex
    first.partner.partnerState = .paired(PreviewData.sam)
    await first.model.refresh()
    let porn = try #require(first.model.modules[.porn])
    #expect(porn.level == .lockdown && !porn.hasActiveLockPeriod(at: first.model.now))
    var proposed = porn
    proposed.level = .commit
    let open = try await first.model.askPartner(current: porn, proposed: proposed)

    let second = install.launch()
    await second.model.launch()
    #expect(second.model.weakeningRequests[.porn] == open)
    let gate = WeakeningGateStore(
      app: second.model,
      request: WeakeningRequest(
        current: porn, proposed: proposed, gate: second.model.gate(for: proposed)))
    #expect(gate.variantID == "M7-Sent")

    second.partner.weakeningAnswer = .approved
    await second.model.refresh()
    #expect(second.model.modules[.porn]?.level == .commit)
    #expect(second.model.weakeningRequests.isEmpty)

    let third = install.launch()
    await third.model.launch()
    #expect(third.model.weakeningRequests.isEmpty)
    #expect(third.model.modules[.porn]?.level == .commit)
  }
}
