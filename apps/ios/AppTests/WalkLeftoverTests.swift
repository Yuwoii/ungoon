import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Small findings from the 2026-12-04 Simulator walk: each is a store rule, so each has a test here.
@MainActor
@Suite("Walk leftovers (M1, M2, M3, M7, T5)")
struct WalkLeftoverTests {
  @Test("M7 Commit: the wait line turns to 'ready' when the cooldown is over (LV-10)")
  func commitGateBecomesReady() {
    let model = PreviewData.model(.protected)
    let store = PreviewData.gateStore(model, slot: .gaming, to: .nudge)
    store.start()
    let left = store.secondsLeft(at: model.now)
    #expect(left > 0)
    #expect(!store.isReady(at: model.now))
    (model.env.clock as? FixedClock)?.advance(by: TimeInterval(left - 1))
    #expect(!store.isReady(at: model.now))
    (model.env.clock as? FixedClock)?.advance(by: 1)
    #expect(store.isReady(at: model.now))
    // Ready is about the wait only: Confirm still needs the typed reason.
    #expect(!store.canConfirm(at: model.now))
    store.reason = "Trying a lighter setup this week."
    #expect(store.canConfirm(at: model.now))
  }

  @Test("M7 Nudge: ready after the pause; other gates are never 'ready'")
  func readyOnlyForTimedGates() {
    let model = PreviewData.model(.protected)
    let nudge = PreviewData.gateStore(model, slot: .social, to: nil, openCap: 20)
    #expect(!nudge.isReady(at: model.now))
    let lockdown = PreviewData.gateStore(model, slot: .porn, to: .commit)
    let locked = PreviewData.gateStore(model, slot: .gambling, to: .commit)
    (model.env.clock as? FixedClock)?.advance(by: TimeInterval(nudge.secondsLeft(at: model.now)))
    #expect(nudge.isReady(at: model.now))
    #expect(!lockdown.isReady(at: model.now))
    #expect(!locked.isReady(at: model.now))
  }

  @Test("M2-Locked: delete inside a lock period opens M7-LockActive, no second banner (FL-06 2c)")
  func deleteOnLockedModule() async {
    let model = PreviewData.model(.protected)
    let store = ModuleDetailStore(app: model, slot: .gambling)
    #expect(store.variant == .locked)
    await store.requestDelete()
    guard case .gate(let gate) = store.sheet else {
      Issue.record("expected the M7 sheet")
      return
    }
    #expect(gate.variantID == "M7-LockActive")
    #expect(gate.request.action == .delete)
    #expect(store.infoText == nil)
    #expect(!store.isDeleteConfirming)
    // The sheet cannot delete anything: no gate is passed inside a lock period.
    await gate.confirm()
    #expect(model.modules[.gambling] != nil)
    #expect(gate.variantID == "M7-LockActive")
  }

  @Test("M1 partner card: no 'add a partner' hint once an invite is out or a partner is paired")
  func partnerHint() {
    #expect(HomeStore(app: PreviewData.model(.soloSocial)).partnerHint != nil)
    #expect(HomeStore(app: PreviewData.model(.invitePending)).partnerHint == nil)
    #expect(HomeStore(app: PreviewData.model(.protected)).partnerHint == nil)
  }

  @Test("T5: the repair count stays after a later clean check (TA-5)")
  func repairCountOutlivesTheNextCheck() async {
    let model = PreviewData.model(.repaired)
    let store = ProtectionStatusStore(app: model)
    #expect(store.variant == .repaired)
    // The seeded fake still has Gaming's shield missing, so the first check repairs it (and counts it).
    await store.checkNow()
    #expect(store.variant == .repaired)
    let line = store.repairsThisMonthLine
    #expect(line != nil)
    // The second check finds nothing to repair: T5-OK, and the count is still shown.
    await store.checkNow()
    #expect(store.variant == .ok)
    #expect(store.repairsThisMonthLine == line)
    // Nothing repaired this month: no line at all.
    #expect(ProtectionStatusStore(app: PreviewData.model(.protected)).repairsThisMonthLine == nil)
  }

  @Test("M3: the cap count is the fullest type, not the sum (brief F2, MO-3)")
  func capCountsPerType() {
    let mixed = TargetPickerStore(
      moduleName: "Gaming",
      targets: ShieldTargetSet(counts: TargetCounts(applications: 6, categories: 1)))
    #expect(mixed.largestTypeCount == 6)
    #expect(mixed.variant == .picking)
    // 39 + 39 is 78 picks, yet no type is near its own cap of 50.
    let spread = TargetPickerStore(
      moduleName: "Gaming",
      targets: ShieldTargetSet(counts: TargetCounts(applications: 39, categories: 39)))
    #expect(spread.largestTypeCount == 39)
    #expect(spread.variant == .picking)
    let near = TargetPickerStore(
      moduleName: "Gaming",
      targets: ShieldTargetSet(counts: TargetCounts(applications: 2, categories: 40)))
    #expect(near.largestTypeCount == 40)
    #expect(near.variant == .nearCap)
  }
}
