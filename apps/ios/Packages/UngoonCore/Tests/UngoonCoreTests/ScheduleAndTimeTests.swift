import Foundation
import Testing

@testable import UngoonCore

@Suite("SC-1/SC-2 schedules")
struct ScheduleTests {
  // 2026-12-07 is a Monday.
  let night = Schedule.windows([
    ScheduleWindow(weekdays: [.monday], startMinute: 22 * 60, endMinute: 7 * 60)
  ])

  @Test func alwaysIsActiveAnytime() {
    #expect(Schedule.always.isActive(at: TS.date(2026, 12, 7, 3, 33), calendar: TS.cal))
    #expect(Schedule.always.isValid)
  }

  @Test(arguments: [
    ((2026, 12, 7, 21, 59), false),  // Mon before start
    ((2026, 12, 7, 22, 0), true),  // Mon start
    ((2026, 12, 7, 23, 59), true),
    ((2026, 12, 8, 0, 0), true),  // Tue after midnight, carried from Mon
    ((2026, 12, 8, 6, 59), true),
    ((2026, 12, 8, 7, 0), false),  // end is exclusive
    ((2026, 12, 8, 22, 30), false),  // Tue evening: Tue not in set
    ((2026, 12, 7, 1, 0), false),  // Mon early morning: Sunday not in set
  ])
  func windowCrossingMidnight(parts: (Int, Int, Int, Int, Int), active: Bool) {
    let date = TS.date(parts.0, parts.1, parts.2, parts.3, parts.4)
    #expect(night.isActive(at: date, calendar: TS.cal) == active)
  }

  @Test func sameDayWindow() {
    let school = Schedule.windows([
      ScheduleWindow(weekdays: [.monday, .tuesday], startMinute: 8 * 60, endMinute: 12 * 60)
    ])
    #expect(school.isActive(at: TS.date(2026, 12, 8, 8), calendar: TS.cal))
    #expect(!school.isActive(at: TS.date(2026, 12, 8, 12), calendar: TS.cal))
    #expect(!school.isActive(at: TS.date(2026, 12, 9, 9), calendar: TS.cal))
  }

  @Test func endOfDayWindowUses1440() {
    let evening = Schedule.windows([
      ScheduleWindow(weekdays: Weekday.everyDay, startMinute: 20 * 60, endMinute: 1440)
    ])
    #expect(evening.isValid)
    #expect(evening.isActive(at: TS.date(2026, 12, 7, 23, 59, 59), calendar: TS.cal))
    #expect(!evening.isActive(at: TS.date(2026, 12, 8, 0, 0), calendar: TS.cal))
  }

  @Test func windowsKeepWallClockAcrossDST() {
    // 2027-03-28 Zurich: 02:00 → 03:00. Window 01:00–04:00 on Sunday.
    let window = Schedule.windows([
      ScheduleWindow(weekdays: [.sunday], startMinute: 60, endMinute: 240)
    ])
    #expect(window.isActive(at: TS.date(2027, 3, 28, 1, 30), calendar: TS.cal))
    #expect(window.isActive(at: TS.date(2027, 3, 28, 3, 30), calendar: TS.cal))
    #expect(!window.isActive(at: TS.date(2027, 3, 28, 4, 0), calendar: TS.cal))
  }

  @Test(arguments: [
    Schedule.windows([]),
    .windows([ScheduleWindow(weekdays: [], startMinute: 0, endMinute: 60)]),
    .windows([ScheduleWindow(weekdays: [.monday], startMinute: 60, endMinute: 60)]),
    .windows([ScheduleWindow(weekdays: [.monday], startMinute: 1440, endMinute: 60)]),
    .windows([ScheduleWindow(weekdays: [.monday], startMinute: 0, endMinute: 1441)]),
    .windows(
      Array(repeating: ScheduleWindow(weekdays: [.monday], startMinute: 0, endMinute: 60), count: 5)
    ),
  ])
  func invalidSchedules(schedule: Schedule) {
    #expect(!schedule.isValid)
  }

  @Test func fourWindowsAllowed() {
    let windows = (0..<4).map {
      ScheduleWindow(weekdays: [.monday], startMinute: $0 * 60, endMinute: $0 * 60 + 30)
    }
    #expect(Schedule.windows(windows).isValid)
  }

  @Test func coverageComparison() {
    let all = ScheduleWindow(weekdays: Weekday.everyDay, startMinute: 0, endMinute: 1440)
    #expect(Schedule.windows([all]).isCovered(by: .always))
    #expect(Schedule.always.isCovered(by: .windows([all])))
    #expect(!Schedule.always.isCovered(by: night))
    #expect(night.isCovered(by: .always))
    let wider = Schedule.windows([
      ScheduleWindow(weekdays: [.monday], startMinute: 21 * 60, endMinute: 8 * 60)
    ])
    #expect(night.isCovered(by: wider))
    #expect(!wider.isCovered(by: night))
    let twoWindows = Schedule.windows([
      ScheduleWindow(weekdays: [.monday], startMinute: 22 * 60, endMinute: 7 * 60),
      ScheduleWindow(weekdays: [.friday], startMinute: 0, endMinute: 60),
    ])
    #expect(night.isCovered(by: twoWindows))
  }

  @Test func weekdayPrevious() {
    #expect(Weekday.sunday.previous == .saturday)
    #expect(Weekday.monday.previous == .sunday)
  }
}

@Suite("SC-4 local days, SC-6 trusted time")
struct TimeTests {
  @Test func midnightRollover() {
    #expect(
      LocalDay(TS.date(2026, 12, 3, 23, 59, 59), calendar: TS.cal)
        == LocalDay(year: 2026, month: 12, day: 3))
    #expect(
      LocalDay(TS.date(2026, 12, 4, 0, 0, 0), calendar: TS.cal)
        == LocalDay(year: 2026, month: 12, day: 4))
  }

  @Test(arguments: [
    ("Pacific/Honolulu", LocalDay(year: 2026, month: 12, day: 2)),  // UTC−10
    ("UTC", LocalDay(year: 2026, month: 12, day: 3)),
    ("Pacific/Kiritimati", LocalDay(year: 2026, month: 12, day: 3)),  // UTC+14
  ])
  func sameInstantDifferentLocalDays(tz: String, expected: LocalDay) {
    // 09:00 UTC = 23:00 the day before in Honolulu, 23:00 the same day in Kiritimati (24 h apart).
    let instant = TS.date(2026, 12, 3, 9, tz: "UTC")
    #expect(LocalDay(instant, calendar: TS.calendar(tz)) == expected)
  }

  @Test func descriptionIsIsoDay() {
    #expect(LocalDay(year: 2027, month: 3, day: 9).description == "2027-03-09")
  }

  @Test(arguments: [
    (LocalDay(year: 2027, month: 3, day: 27), LocalDay(year: 2027, month: 3, day: 28)),
    (LocalDay(year: 2027, month: 3, day: 28), LocalDay(year: 2027, month: 3, day: 29)),
    (LocalDay(year: 2027, month: 10, day: 31), LocalDay(year: 2027, month: 11, day: 1)),
    (LocalDay(year: 2026, month: 12, day: 31), LocalDay(year: 2027, month: 1, day: 1)),
    (LocalDay(year: 2028, month: 2, day: 28), LocalDay(year: 2028, month: 2, day: 29)),
  ])
  func nextDayAcrossDSTAndYearEnd(day: LocalDay, next: LocalDay) {
    #expect(day.next(in: TS.cal) == next)
  }

  @Test func clockSetBackIsIgnoredWithoutServer() {
    var reference = TimeReference()
    reference.observe(deviceNow: TS.now, uptime: 1_000)
    let back = TS.now - TS.hours(30)
    reference.observe(deviceNow: back, uptime: 1_010)
    #expect(reference.trustedNow(deviceNow: back, uptime: 1_010) == TS.now + 10)
    #expect(reference.trustedNow(deviceNow: TS.now + 60, uptime: 1_060) == TS.now + 60)
  }

  @Test func serverAnchorIgnoresWallClockBothWays() {
    var reference = TimeReference()
    reference.recordServerTime(TS.now, uptime: 1_000)
    let forward = TS.now + TS.hours(24 * 30)
    #expect(reference.trustedNow(deviceNow: forward, uptime: 1_060) == TS.now + 60)
    #expect(reference.trustedNow(deviceNow: TS.now - TS.hours(5), uptime: 1_060) == TS.now + 60)
  }

  /// Blocker regression: forward a year, observe, then back — trusted time must keep moving (never freeze).
  @Test func forwardThenBackWithoutAnchorNeverFreezes() throws {
    var reference = TimeReference()
    reference.observe(deviceNow: TS.now, uptime: 1_000)
    let yearAhead = TS.now + TS.hours(24 * 365)
    reference.observe(deviceNow: yearAhead, uptime: 1_100)
    #expect(reference.trustedNow(deviceNow: yearAhead, uptime: 1_100) == TS.now + 100)
    // Back to the real time: trusted time keeps advancing with the monotonic clock.
    let t1 = reference.trustedNow(deviceNow: TS.now + 200, uptime: 1_200)
    let t2 = reference.trustedNow(
      deviceNow: TS.now + 200 + TS.hours(5), uptime: 1_200 + TS.hours(5))
    #expect(t1 == TS.now + 200)
    #expect(t2 == t1 + TS.hours(5))

    // Everything measured in elapsed time still ends after real elapsed time.
    var social = TS.module(.social)
    social.nudge.openCap = 50
    var runtime = ModuleRuntime(module: social, now: t1, calendar: TS.cal)
    try runtime.recordNudgeOpen(module: social, now: t1)
    let after48h = reference.trustedNow(deviceNow: TS.now, uptime: 1_200 + TS.hours(48))
    #expect(
      UnlockEngine.decide(
        module: social, runtime: runtime,
        context: DecisionContext(now: after48h, calendar: TS.cal, hasPartner: false)
      ).isShielded)

    var grant = try UnlockGrant(slot: .porn, approvedAt: t1, minutes: 15)
    try grant.apply(at: t1)
    #expect(!grant.isActive(at: reference.trustedNow(deviceNow: TS.now, uptime: 1_200 + 15 * 60)))

    var run = CooldownRun(step: 0, duration: 60, startedAt: t1)
    run.resume(at: t1)
    #expect(run.isFinished(at: reference.trustedNow(deviceNow: TS.now - 999, uptime: 1_260)))

    let pending = PendingChange(
      base: TS.module(.gambling), proposed: TS.module(.gambling, level: .commit), requestedAt: t1)
    #expect(
      pending.isMature(
        current: TS.module(.gambling),
        now: reference.trustedNow(deviceNow: TS.now - 999, uptime: 1_200 + TS.hours(24))))
  }

  /// LV-8 regression: no anchor beyond the device itself, clock +30 days → the lock is still active.
  @Test func forwardClockWithoutServerKeepsLockActive() {
    let lock = TS.lock(days: 7)
    let module = TS.module(.porn, lock: lock)
    var reference = TimeReference()
    reference.observe(deviceNow: TS.now, uptime: 1_000)
    let forward = TS.now + TS.hours(24 * 30)
    reference.observe(deviceNow: forward, uptime: 1_060)
    let trusted = reference.trustedNow(deviceNow: forward, uptime: 1_060)
    #expect(module.hasActiveLockPeriod(at: trusted))
    #expect(reference.needsTimeConfirmation(deviceNow: forward, uptime: 1_060))
  }

  /// LV-8: across a reboot a forward jump is not accepted until a trusted time confirms it.
  @Test func rebootDoesNotAcceptForwardJumpUntilConfirmed() {
    let lock = TS.lock(days: 7)
    let module = TS.module(.porn, lock: lock)
    var reference = TimeReference()
    reference.observe(deviceNow: TS.now, uptime: 50_000, bootID: "boot-a")
    let forward = TS.now + TS.hours(24 * 30)
    reference.observe(deviceNow: forward, uptime: 90, bootID: "boot-b")
    let trusted = reference.trustedNow(deviceNow: forward, uptime: 90, bootID: "boot-b")
    #expect(trusted == TS.now + 90)
    #expect(module.hasActiveLockPeriod(at: trusted))
    #expect(reference.needsTimeConfirmation(deviceNow: forward, uptime: 90, bootID: "boot-b"))
    // After the reboot it advances at real speed from the fail-safe value.
    #expect(
      reference.trustedNow(deviceNow: forward, uptime: 190, bootID: "boot-b") == TS.now + 190)
    // A confirmed server time is authoritative (both directions).
    reference.recordServerTime(lock.end + 1, uptime: 200, bootID: "boot-b")
    #expect(
      !module.hasActiveLockPeriod(
        at: reference.trustedNow(deviceNow: forward, uptime: 200, bootID: "boot-b")))
    reference.recordServerTime(TS.now + 300, uptime: 300, bootID: "boot-b")
    #expect(
      reference.trustedNow(deviceNow: forward, uptime: 300, bootID: "boot-b") == TS.now + 300)
  }

  @Test func rebootSetBackStillAdvancesFromAnchor() {
    var reference = TimeReference()
    reference.recordServerTime(TS.now, uptime: 1_000)
    #expect(reference.trustedNow(deviceNow: TS.now - 100, uptime: 5) == TS.now + 5)
    #expect(!reference.needsTimeConfirmation(deviceNow: TS.now - 100, uptime: 5))
  }

  @Test func freshReferenceUsesDeviceTime() {
    #expect(TimeReference().trustedNow(deviceNow: TS.now, uptime: nil) == TS.now)
    #expect(TimeReference().trustedNow(deviceNow: TS.now, uptime: 10) == TS.now)
    var reference = TimeReference()
    reference.observe(deviceNow: TS.now, uptime: 10)
    #expect(reference.anchor?.time == TS.now)
  }

  @Test func timeReferenceRoundTripsThroughCodable() throws {
    var reference = TimeReference()
    reference.observe(deviceNow: TS.now, uptime: 10, bootID: "b")
    let data = try JSONEncoder().encode(reference)
    #expect(try JSONDecoder().decode(TimeReference.self, from: data) == reference)
  }
}
