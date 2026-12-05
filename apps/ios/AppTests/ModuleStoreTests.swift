import Foundation
import Testing
import UngoonCore

@testable import Ungoon

@MainActor
@Suite("Module stores (M1–M8)")
struct ModuleStoreTests {
  @Test(
    "M1 variants from the preview scenarios",
    arguments: [
      (PreviewData.Scenario.start, HomeStore.Variant.start),
      (.supporter, .supporter),
      (.needsAccess, .needsAccess),
      (.revokedStart, .noAccess),
      (.protected, .protected),
      (.repaired, .repaired),
      (.notProtected, .notProtected),
      (.needsRepick, .needsRepick),
      (.noAccess, .noAccess),
    ])
  func homeVariants(scenario: PreviewData.Scenario, expected: HomeStore.Variant) {
    #expect(HomeStore(app: PreviewData.model(scenario)).variant == expected)
  }

  @Test("M1 rows: one per module, Lockdown before Commit before Nudge")
  func homeRows() {
    let rows = HomeStore(app: PreviewData.model(.protected)).rows
    #expect(rows.map(\.id) == [.gambling, .porn, .gaming, .social])
    #expect(rows.first?.streakDays == 41)
  }

  @Test(
    "M2 variants",
    arguments: [
      (PreviewData.Scenario.gamingEmpty, ModuleSlot.gaming, ModuleDetailStore.Variant.empty),
      (.protected, .gaming, .loaded),
      (.notProtected, .gaming, .error),
      (.protected, .gambling, .locked),
      (.pendingChange, .porn, .pendingChange),
      (.socialOff, .social, .off),
    ])
  func detailVariants(
    scenario: PreviewData.Scenario, slot: ModuleSlot, expected: ModuleDetailStore.Variant
  ) {
    #expect(ModuleDetailStore(app: PreviewData.model(scenario), slot: slot).variant == expected)
  }

  @Test(
    "M4: stricter applies now; weaker routes to the gate; Lockdown without partner needs a lock period"
  )
  func levelOutcomes() async {
    let model = PreviewData.model(.protected)
    let gaming = model.modules[.gaming] ?? .withDefaults(.gaming)
    #expect(
      LevelPickerStore(app: model, module: gaming, selected: .lockdown).outcome == .stricterNow)
    let weaker = LevelPickerStore(app: model, module: gaming, selected: .nudge)
    #expect(weaker.variant == .weakening)
    #expect(weaker.weakeningRequest != nil)

    let solo = PreviewData.model(.soloSocial)
    let social = solo.modules[.social] ?? .withDefaults(.social)
    #expect(
      LevelPickerStore(app: solo, module: social, selected: .lockdown).outcome == .needsLockPeriod)

    let stricter = LevelPickerStore(app: model, module: gaming, selected: .lockdown)
    await stricter.applyStricter()
    #expect(model.modules[.gaming]?.level == .lockdown)
  }

  @Test("M4: an active lock period blocks lowering")
  func lockedLevel() {
    let model = PreviewData.model(.protected)
    let gambling = model.modules[.gambling] ?? .withDefaults(.gambling)
    let store = LevelPickerStore(app: model, module: gambling, selected: .commit)
    if case .weakening(.rejected(.lockPeriodActive)) = store.outcome {
    } else if case .blocked = store.outcome {
    } else {
      Issue.record("expected a lock-period block, got \(store.outcome)")
    }
  }

  @Test("M7 Commit: needs the wait and a 15-character reason")
  func commitGate() async {
    let model = PreviewData.model(.protected)
    let clock = model.env.clock as? FixedClock
    let store = PreviewData.gateStore(model, slot: .gaming, to: .nudge)
    guard case .commit = store.phase else {
      Issue.record("expected the Commit gate, got \(store.phase)")
      return
    }
    // M7 starts the cooldown run when it appears (never from the store's init).
    store.start()
    #expect(!store.canConfirm(at: model.now))
    clock?.advance(by: 3600)
    #expect(!store.canConfirm(at: model.now))
    store.reason = "  short  "
    #expect(!store.isReasonValid)
    store.reason = "I finished my work for today"
    #expect(store.canConfirm(at: model.now))
    await store.confirm()
    #expect(store.phase == .done)
    #expect(model.modules[.gaming]?.level == .nudge)
  }

  @Test("M7 Nudge: a pause, then confirm")
  func nudgeGate() async {
    let model = PreviewData.model(.protected)
    let store = PreviewData.gateStore(model, slot: .social, to: nil, openCap: 20)
    #expect(store.variantID == "M7-Nudge")
    (model.env.clock as? FixedClock)?.advance(by: 30)
    await store.confirm()
    #expect(model.modules[.social]?.nudge.openCap == 20)
  }

  @Test("M7 Lockdown: ask partner → approved applies the change; slot + levels only")
  func lockdownAskApproved() async {
    let model = PreviewData.model(.protected)
    let service = model.env.fakePartner
    let store = PreviewData.gateStore(model, slot: .porn, to: .commit)
    #expect(store.variantID == "M7-LockdownChoice")
    await store.askPartner()
    #expect(store.variantID == "M7-Sent")
    #expect(service?.sentWeakeningRequests.first?.slot == .porn)
    service?.weakeningAnswer = .approved
    await store.checkAnswer()
    #expect(store.phase == .done)
    #expect(model.modules[.porn]?.level == .commit)
  }

  @Test("M7 Lockdown: denied keeps the level; waiting schedules M8")
  func lockdownDeniedThenWait() async {
    let model = PreviewData.model(.protected)
    let store = PreviewData.gateStore(model, slot: .porn, to: .commit)
    await store.askPartner()
    model.env.fakePartner?.weakeningAnswer = .denied
    await store.checkAnswer()
    #expect(store.phase == .denied)
    #expect(model.modules[.porn]?.level == .lockdown)
    await store.waitInstead()
    #expect(store.variantID == "M8-Waiting")
    #expect(PendingChangeStore(app: model, slot: .porn).variant == .waiting)
  }

  @Test("M7 Lockdown inside a lock period is refused")
  func lockActive() {
    let model = PreviewData.model(.protected)
    #expect(PreviewData.gateStore(model, slot: .gambling, to: .commit).variantID == "M7-LockActive")
  }

  @Test("M8: cancel and applied variants")
  func pendingVariants() async {
    let waiting = PendingChangeStore(app: PreviewData.model(.pendingChange), slot: .porn)
    #expect(waiting.variant == .waiting)
    await waiting.cancel()
    #expect(waiting.variant == .cancelled)
    #expect(
      PendingChangeStore(app: PreviewData.model(.pendingApplied), slot: .porn).variant == .applied)
  }

  @Test("M6: presets lock; an active lock can only be extended")
  func lockPeriods() async {
    let solo = PreviewData.model(.soloSocial)
    let store = LockPeriodStore(app: solo, slot: .social, makesLockdown: true)
    #expect(store.variant == .choose)
    store.choice = .days(7)
    #expect(await store.lock())
    #expect(solo.modules[.social]?.level == .lockdown)
    #expect(solo.modules[.social]?.hasActiveLockPeriod(at: solo.now) == true)

    let model = PreviewData.model(.protected)
    let active = LockPeriodStore(app: model, slot: .gambling)
    #expect(active.variant == .active)
    let before = model.modules[.gambling]?.lockPeriod?.end
    active.extendChoice = .days(7)
    #expect(await active.extend())
    let after = model.modules[.gambling]?.lockPeriod?.end
    #expect(after != nil && before != nil && after! > before!)
    #expect(LockPeriodStore(app: PreviewData.model(.lockEnded), slot: .gambling).variant == .ended)
  }

  @Test("M3: near and over the 50-token cap")
  func pickerCap() {
    let near = TargetPickerStore(
      moduleName: "Social", targets: ShieldTargetSet(counts: TargetCounts(applications: 43)))
    #expect(near.variant == .nearCap)
    let over = TargetPickerStore(
      moduleName: "Social", targets: ShieldTargetSet(counts: TargetCounts(applications: 54)))
    #expect(over.variant == .overCap)
    #expect(!over.canSave)
    #expect(over.overCapExcess == 4)
  }

  @Test("M3 copy: the cap is exactly 50 per kind, never \"~\" or \"about\" (MO-3, PF-07)")
  func pickerCapCopy() {
    func store(_ counts: TargetCounts) -> TargetPickerStore {
      TargetPickerStore(moduleName: "Social", targets: ShieldTargetSet(counts: counts))
    }
    let picking = store(TargetCounts(applications: 6, categories: 1))
    #expect(picking.capLine == "6 of 50 apps")
    #expect(picking.mostOfOneKindLine == "Most of one kind: 6 of 50 apps")
    #expect(store(.zero).capLine == "0 of 50 apps")
    // The fullest kind is the one counted, never the sum.
    #expect(store(TargetCounts(applications: 2, categories: 40)).capLine == "40 of 50 categories")
    #expect(store(TargetCounts(applications: 2, webDomains: 7)).capLine == "7 of 50 sites")
    let near = store(TargetCounts(applications: 43))
    #expect(near.nearCapTitle == "43 of 50 apps. iOS stops shielding past the limit.")
    let over = store(TargetCounts(applications: 54))
    #expect(over.overCapTitle == "54 apps. Remove 4 to save.")
    #expect(TargetText.capRule == "iOS can shield at most 50 of each kind per module.")
    let both = store(TargetCounts(applications: 54, categories: 3, webDomains: 52))
    #expect(both.overCapTitle == "54 apps · 52 sites. Remove 6 to save.")
    #expect(picking.overCapTitle.isEmpty)
    let gate = RuleErrorText.message(.tokenLimitExceeded([.applications: 4]), calendar: .current)
    #expect(gate == TargetText.capRule)
    var all = [picking.capLine, picking.mostOfOneKindLine, near.nearCapTitle, over.overCapTitle]
    all += [both.overCapTitle, TargetText.capRule]
    for line in all {
      #expect(!line.contains("~") && !line.localizedCaseInsensitiveContains("about"))
    }
  }

  @Test("M2: removing picks routes to the gate, adding applies now")
  func picks() async {
    let model = PreviewData.model(.protected)
    let store = ModuleDetailStore(app: model, slot: .gaming)
    var more = FakeSelection(opaque: model.modules[.gaming]?.targets.opaque ?? Data())
    more.apps.insert("App A")
    await store.savePicked(PickerSelection(opaque: more.opaque, counts: more.counts, removed: 0))
    #expect(store.savedCounts == more.counts)
    #expect(store.savedBannerCounts == more.counts)
    // The banner must not outlive its truth: once the picks differ from what it says, it is gone.
    if var changed = model.modules[.gaming] {
      changed.targets = ShieldTargetSet(counts: TargetCounts(applications: 1))
      await model.commit(changed)
    }
    #expect(store.savedBannerCounts == nil)
    if var restored = model.modules[.gaming] {
      restored.targets = ShieldTargetSet(opaque: more.opaque, counts: more.counts)
      await model.commit(restored)
    }
    var fewer = more
    fewer.apps.removeAll()
    await store.savePicked(
      PickerSelection(opaque: fewer.opaque, counts: fewer.counts, removed: more.apps.count))
    if case .gate = store.sheet {} else { Issue.record("expected M7 for a removal") }
  }

  @Test("M1 add module: Lockdown without a partner stops at M4-NeedsLockPeriod and saves nothing")
  func addLockdownSolo() async {
    let solo = PreviewData.model(.soloSocial)
    let home = HomeStore(app: solo)
    home.addModule()
    home.flow.choose(.porn)
    #expect(home.flow.levelStore?.variant == .needsLockPeriod)
    #expect(solo.modules[.porn] == nil)
  }
}
