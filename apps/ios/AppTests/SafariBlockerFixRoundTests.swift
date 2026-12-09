import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Step 7, review round after build 5 wave 2 (plan 09 §7.2, §7.3): schedule edges are not Ungoon's own change, the
/// state read is bounded, a forced reload is never dropped, and the row only says "your partner was told" when the
/// partner was told.
@MainActor
@Suite("Safari blocker: review fixes (schedule, bounded read, forced reload, partner line)")
struct SafariBlockerFixRoundTests {
  typealias Fixture = SafariFixture

  /// Porn, on, 18:00 to 23:00 every day. The test clock starts at 14:02 (Zurich), outside that window.
  static func evening() -> Module {
    var module = Fixture.module(.porn, own: ["own.example"])
    module.schedule = .windows([
      ScheduleWindow(weekdays: Weekday.everyDay, startMinute: 18 * 60, endMinute: 23 * 60)
    ])
    return module
  }

  static func scheduled() async -> Fixture {
    await Fixture.launched(modules: [evening()], safari: FakeSafariBlockerAdapter(state: .on))
  }

  static func advance(_ fixture: Fixture, hours: Double) {
    (fixture.model.env.clock as? FixedClock)?.advance(by: hours * 3600)
  }

  // MARK: Schedule (review finding 1)

  @Test("Outside its schedule a module adds nothing to the rules, and the list is still wanted")
  func wantedOutsideTheSchedule() async {
    let fixture = await Self.scheduled()
    let inputs = fixture.model.safariBlockerInputs
    #expect(inputs.categories.isEmpty)
    #expect(inputs.ownSites.isEmpty)
    #expect(inputs.isWantedOutsideSchedule)
    #expect(inputs.expectedEnabled)
    #expect(await fixture.safari.storedRules == SafariBlockerRules.canaryOnly)
    #expect(fixture.meta.meta?.expectedEnabled == true)
    #expect(fixture.meta.meta?.seenOnSinceExpected == true, "the alert is armed")
    // The row shows the switch as it is, not "Off".
    #expect(fixture.model.safariBlocker.rowStatus == .on)

    // A module that is switched off wants nothing, at any hour.
    var off = Self.evening()
    off.isEnabled = false
    let quiet = await Fixture.launched(
      modules: [off], safari: FakeSafariBlockerAdapter(state: .on))
    #expect(!quiet.model.safariBlockerInputs.expectedEnabled)
    #expect(quiet.model.safariBlocker.rowStatus == .off)
    // Inside the schedule nothing is "outside" and the inputs are what they were before.
    let always = await Fixture.launched(modules: [Fixture.module(.gambling)])
    #expect(always.model.safariBlockerInputs == SafariBlockerInputs(categories: [.gambling]))
  }

  @Test(
    "Switched off outside the schedule: the partner is told once the schedule is active again"
  )
  func switchOffOutsideTheScheduleIsReported() async {
    // 14:02: the app is opened outside the window, the switch is on.
    let fixture = await Self.scheduled()
    // 14:07: "Allow Extension" goes off in Settings. Ungoon is not opened.
    await fixture.safari.setSwitch(on: false)
    // 19:02: inside the window, the app is opened.
    Self.advance(fixture, hours: 5)
    await fixture.model.refresh()
    #expect(fixture.model.safariBlockerInputs.categories == [.porn])
    #expect(fixture.webBlockerOffReports.count == 1)
    #expect(fixture.lastHeartbeatState == .off)
    #expect(fixture.model.safariBlocker.rowStatus == .switchedOff)
    #expect(fixture.model.safariBlocker.isSwitchOffReported)
  }

  @Test("Switched off outside the schedule: a run that sees it there tells the partner at that run")
  func switchOffIsToldAtTheRunThatSeesIt() async {
    let fixture = await Self.scheduled()
    await fixture.safari.setSwitch(on: false)
    await fixture.model.backgroundCheckIn()
    #expect(fixture.webBlockerOffReports.count == 1)
    #expect(fixture.lastHeartbeatState == .off)
    // The schedule begins: still the same episode, no second report.
    Self.advance(fixture, hours: 5)
    await fixture.model.refresh()
    #expect(fixture.webBlockerOffReports.count == 1)
  }

  @Test("Schedule edges load and unload the sites without touching the alert baseline")
  func scheduleEdgesKeepTheBaseline() async {
    let fixture = await Self.scheduled()
    let saves = fixture.meta.meta
    Self.advance(fixture, hours: 5)
    await fixture.model.refresh()
    #expect(
      await fixture.safari.loadedRules == Fixture.rules([.porn], ownSites: ["own.example"]))
    #expect(fixture.meta.meta?.expectedEnabled == saves?.expectedEnabled)
    #expect(fixture.meta.meta?.seenOnSinceExpected == true)
    // 00:02: the window is over, the sites are unloaded, the list is still wanted.
    Self.advance(fixture, hours: 5)
    await fixture.model.refresh()
    #expect(await fixture.safari.loadedRules == SafariBlockerRules.canaryOnly)
    #expect(fixture.meta.meta?.seenOnSinceExpected == true)
    #expect(fixture.webBlockerOffReports.isEmpty)
    await fixture.safari.setSwitch(on: false)
    await fixture.model.refresh()
    #expect(fixture.webBlockerOffReports.count == 1)
  }

  // MARK: Bounded state read (review finding 2)

  @Test("FirstAnswer: the answer when it comes in time, the fallback when it does not")
  func firstAnswer() async {
    #expect(await FirstAnswer.value(within: 5, otherwise: 0) { 7 } == 7)
    let fake = FakeSafariBlockerAdapter(state: .on)
    let gate = GatedSafariBlockerAdapter(fake: fake)
    await gate.hold(.state)
    let late = await FirstAnswer.value(
      within: 0.05, otherwise: SafariBlockerState.fault(.stateUnavailable)
    ) { await gate.state() }
    #expect(late == .fault(.stateUnavailable))
    // The call answers after all: nothing waits for it any more, and nothing breaks.
    await gate.release(.state)
    #expect(await gate.state() == .on)
  }

  @Test(
    "Background check-in: a state call that never answers costs neither the heartbeat nor the next run"
  )
  func hangingStateCallDoesNotCostTheHeartbeat() async throws {
    let fake = FakeSafariBlockerAdapter(state: .on)
    let gate = GatedSafariBlockerAdapter(fake: fake)
    let fixture = await Fixture.launched(
      modules: [Fixture.module(.porn)], safari: fake, through: gate)
    let refresh = try #require(
      fixture.model.env.backgroundRefresh as? FakeBackgroundRefreshScheduler)
    let heartbeats = fixture.partner.sentHeartbeats.count
    let submits = refresh.submitCount
    let reports = fixture.partner.sentTamperEvents.count

    await gate.hold(.state)
    fixture.model.safariBlocker.stateReadTimeout = 0.05
    await fixture.model.backgroundCheckIn()
    #expect(fixture.partner.sentHeartbeats.count == heartbeats + 1)
    #expect(fixture.lastHeartbeatState == .fault, "not known is a fault, never \"off\"")
    #expect(fixture.partner.sentTamperEvents.count == reports, "and never a partner alert")
    #expect(refresh.submitCount == submits + 1)
    #expect(fixture.meta.meta?.switchedOffReported == false)
    await gate.release(.state)
  }

  @Test(
    "Background check-in: the next run is asked for before the Safari read, readable and locked"
  )
  func nextRunIsAskedForFirst() async throws {
    let fake = FakeSafariBlockerAdapter(state: .on)
    let gate = GatedSafariBlockerAdapter(fake: fake)
    let fixture = await Fixture.launched(
      modules: [Fixture.module(.porn)], safari: fake, through: gate)
    let refresh = try #require(
      fixture.model.env.backgroundRefresh as? FakeBackgroundRefreshScheduler)
    let submits = refresh.submitCount
    let heartbeats = fixture.partner.sentHeartbeats.count
    await gate.hold(.state)
    let run = Task { await fixture.model.backgroundCheckIn() }
    #expect(await gate.waitForCaller(in: .state))
    #expect(refresh.submitCount == submits + 1, "already asked for while the read is under way")
    #expect(fixture.partner.sentHeartbeats.count == heartbeats)
    await gate.release(.state)
    await run.value
    #expect(fixture.partner.sentHeartbeats.count == heartbeats + 1)
    #expect(fixture.lastHeartbeatState == .on)

    // A new process on a locked phone: the snapshot cannot be read, the heartbeat context and the meta can.
    let memory = try #require(fixture.model.env.storage as? InMemoryLocalStateStorage)
    #expect(memory.heartbeatContext != nil)
    let storage = ScriptedStateStorage(
      answer: .unreadable, heartbeatContext: memory.heartbeatContext)
    let lockedFake = FakeSafariBlockerAdapter(state: .on)
    let lockedGate = GatedSafariBlockerAdapter(fake: lockedFake)
    let locked = Fixture.stored(
      modules: [], safari: lockedFake,
      meta: InMemorySafariBlockerMetaStore(meta: fixture.meta.meta),
      storage: storage, through: lockedGate)
    let lockedRefresh = try #require(
      locked.model.env.backgroundRefresh as? FakeBackgroundRefreshScheduler)
    await lockedGate.hold(.state)
    let lockedRun = Task { await locked.model.backgroundCheckIn() }
    #expect(await lockedGate.waitForCaller(in: .state))
    #expect(lockedRefresh.submitCount == 1)
    #expect(locked.partner.sentHeartbeats.isEmpty)
    await lockedGate.release(.state)
    await lockedRun.value
    #expect(locked.partner.sentHeartbeats.count == 1)
    #expect(lockedRefresh.submitCount == 1, "asked for once")
  }

  // MARK: Forced reload (review finding 3)

  @Test(
    "\"Try again\" that arrives while a sync checks the rule file reloads in that sync and leaves nothing over"
  )
  func forcedReloadDuringASyncIsNotDropped() async {
    let fake = FakeSafariBlockerAdapter(state: .on)
    let gate = GatedSafariBlockerAdapter(fake: fake)
    let fixture = await Fixture.launched(
      modules: [Fixture.module(.porn)], safari: fake, through: gate)
    let model = fixture.model
    let reloads = await fake.applyCallCount
    #expect(reloads == 1)

    // A plain sync with nothing changed (the return from Settings starts one) is waiting for the file check …
    await gate.hold(.hasStoredRules)
    model.startSafariBlockerSync()
    #expect(await gate.waitForCaller(in: .hasStoredRules))
    // … when the forced one is asked for.
    model.startSafariBlockerSync(force: true)
    await gate.release(.hasStoredRules)
    await model.safariBlocker.waitUntilIdle()
    #expect(await fake.applyCallCount == reloads + 1, "the forced reload ran")

    // Nothing is left over: the next sync with unchanged rules does not reload.
    model.startSafariBlockerSync()
    await model.safariBlocker.waitUntilIdle()
    #expect(await fake.applyCallCount == reloads + 1)
    #expect(model.safariBlocker.reloadFault == nil)
  }

  // MARK: "Your partner was told" (review finding 4)

  @Test(
    "Off while nothing was on the list, then wanted again: nobody was told, and the row does not say so"
  )
  func partnerLineOnlyWhenThePartnerWasTold() async throws {
    let fixture = await Fixture.launched(
      modules: [Fixture.module(.porn)], safari: FakeSafariBlockerAdapter(state: .on))
    let model = fixture.model
    let original = try #require(model.modules[.porn])
    // The filter goes off through its gate; then Safari's switch goes off; then the filter comes back.
    var without = original
    without.webFilter.adultFilter = false
    await model.commit(without)
    await model.safariBlocker.waitUntilIdle()
    await fixture.safari.setSwitch(on: false)
    await model.refresh()
    await model.commit(original)
    await model.refresh()

    let store = SafariListStore(app: model)
    await store.load()
    #expect(store.status == .switchedOff)
    #expect(fixture.webBlockerOffReports.isEmpty)
    #expect(fixture.lastHeartbeatState == .notSetUp)
    #expect(!model.safariBlocker.isSwitchOffReported)
    #expect(store.detail == "The listed sites open in Safari again.")

    // A switch-off that was reported keeps the sentence.
    let told = await Fixture.launched(
      modules: [Fixture.module(.porn)], safari: FakeSafariBlockerAdapter(state: .on))
    await told.safari.setSwitch(on: false)
    await told.model.refresh()
    let toldStore = SafariListStore(app: told.model)
    await toldStore.load()
    #expect(told.webBlockerOffReports.count == 1)
    #expect(
      toldStore.detail
        == "The listed sites open in Safari again. Your partner was told that it is off.")
  }
}
