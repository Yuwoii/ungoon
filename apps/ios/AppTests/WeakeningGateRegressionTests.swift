import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Regression: presenting M7 for a Commit module hung the app. The sheet's content closure built the store on
/// every evaluation and the store's init started the cooldown run: a write to observed AppModel state (plus a
/// save) from inside a view body, which invalidated the views reading that state, which evaluated the closure
/// again, without end.
@MainActor
@Suite("M7 weakening gate: no side effects while a view body runs")
struct WeakeningGateRegressionTests {
  @Test("Creating the Commit gate store changes nothing in AppModel (LV-10)")
  func creatingTheStoreHasNoSideEffects() {
    let model = PreviewData.model(.protected)
    let before = model.snapshot
    let store = PreviewData.gateStore(model, slot: .gaming, to: .nudge)
    #expect(store.variantID == "M7-Commit")
    let unchanged = model.snapshot == before
    #expect(unchanged, "building the store must not write AppModel state")
    #expect(model.runtime(for: .gaming).cooldown == nil)
  }

  @Test("start() begins the cooldown run once; a second call changes nothing")
  func startIsIdempotent() {
    let model = PreviewData.model(.protected)
    let store = PreviewData.gateStore(model, slot: .gaming, to: .nudge)
    store.start()
    let run = model.runtime(for: .gaming).cooldown
    #expect(run != nil)
    #expect(store.secondsLeft(at: model.now) == run?.remainingSeconds(at: model.now))
    (model.env.clock as? FixedClock)?.advance(by: 10)
    let afterFirst = model.snapshot
    store.start()
    let unchanged = model.snapshot == afterFirst
    #expect(unchanged)
  }

  @Test("start() does nothing for gates other than Commit")
  func startOnlyTouchesCommit() {
    let model = PreviewData.model(.protected)
    let before = model.snapshot
    PreviewData.gateStore(model, slot: .social, to: nil, openCap: 20).start()
    PreviewData.gateStore(model, slot: .porn, to: .commit).start()
    PreviewData.gateStore(model, slot: .gambling, to: .commit).start()
    let unchanged = model.snapshot == before
    #expect(unchanged)
  }

  @Test("M2 makes the gate store once, in the intent (Commit → Nudge)")
  func detailOwnsTheGateStore() async {
    let model = PreviewData.model(.protected)
    let detail = ModuleDetailStore(app: model, slot: .gaming)
    var proposed = model.modules[.gaming] ?? .withDefaults(.gaming)
    proposed.level = .nudge
    let before = model.snapshot
    detail.showGate(
      WeakeningRequest(
        current: model.modules[.gaming] ?? .withDefaults(.gaming), proposed: proposed,
        gate: model.gate(for: proposed)))
    guard case .gate(let first) = detail.sheet, case .gate(let second) = detail.sheet else {
      Issue.record("expected the gate sheet")
      return
    }
    #expect(first === second, "the sheet content reads one store, however often it is evaluated")
    #expect(first.variantID == "M7-Commit")
    let unchanged = model.snapshot == before
    #expect(unchanged)

    first.start()
    (model.env.clock as? FixedClock)?.advance(by: 3600)
    first.reason = "I finished my work for today"
    await first.confirm()
    #expect(first.phase == .done)
    #expect(model.modules[.gaming]?.level == .nudge)
    // LV-10: passing the gate counts as an open.
    #expect(model.runtime(for: .gaming).usage.commitOpens == 1)
  }

  @Test("M2 Turn off for a Commit module goes through the Commit gate and then turns it off")
  func turnOffCommitModule() async {
    let model = PreviewData.model(.protected)
    let detail = ModuleDetailStore(app: model, slot: .gaming)
    await detail.turnOff()
    guard case .gate(let gate) = detail.sheet else {
      Issue.record("expected the gate sheet")
      return
    }
    #expect(gate.variantID == "M7-Commit")
    #expect(model.modules[.gaming]?.isEnabled == true)
    gate.start()
    #expect(!gate.canConfirm(at: model.now))
    (model.env.clock as? FixedClock)?.advance(by: 3600)
    gate.reason = "Taking a planned break from it"
    #expect(gate.canConfirm(at: model.now))
    await gate.confirm()
    #expect(gate.phase == .done)
    #expect(model.modules[.gaming]?.isEnabled == false)
  }

  @Test("Confirming without the cooldown run is refused")
  func confirmNeedsTheRun() async {
    let model = PreviewData.model(.protected)
    let store = PreviewData.gateStore(model, slot: .gaming, to: .nudge)
    (model.env.clock as? FixedClock)?.advance(by: 3600)
    store.reason = "I finished my work for today"
    await store.confirm()
    #expect(store.phase != .done)
    #expect(store.errorText != nil)
    #expect(model.modules[.gaming]?.level == .commit)
  }
}
