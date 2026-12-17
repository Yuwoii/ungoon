import Foundation
import Testing

@testable import UngoonCore

// Areas of the shared vectors: opening, editing, waits, clocks and lock periods (see `VectorHarnessTests`).

/// Moments and zones where date arithmetic goes wrong.
enum VectorTime {
  static let second = 1000
  static let minute = 60 * second
  static let hour = 60 * minute
  static let day = 24 * hour
  static func utc(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Int {
    TS.date(y, m, d, h, min, tz: "UTC").json.asInt
  }
  /// 2026-12-03 10:00 Zurich.
  static let now = utc(2026, 12, 3, 9)

  /// Zone → the moments its clocks change (both directions). Cairo, Beirut and Santiago change at midnight, so one
  /// day a year has no 00:00; Lord Howe moves by 30 min, Troll by 2 h.
  static let zones: [(name: String, changes: [Int])] = [
    ("Europe/Zurich", [utc(2026, 10, 25, 1), utc(2027, 3, 28, 1)]),
    ("America/New_York", [utc(2026, 11, 1, 6), utc(2027, 3, 14, 7)]),
    ("Africa/Cairo", [utc(2026, 10, 29, 21), utc(2027, 4, 29, 22)]),
    ("America/Santiago", [utc(2026, 9, 6, 4), utc(2027, 4, 4, 3)]),
    ("Asia/Beirut", [utc(2026, 10, 24, 21), utc(2027, 3, 27, 22)]),
    ("Australia/Lord_Howe", [utc(2026, 10, 3, 15, 30), utc(2027, 4, 3, 15)]),
    ("Antarctica/Troll", [utc(2026, 10, 25, 1), utc(2027, 3, 28, 1)]),
    ("Pacific/Honolulu", []), ("Pacific/Pago_Pago", []), ("Pacific/Kiritimati", []),
    ("Pacific/Chatham", [utc(2026, 9, 26, 14), utc(2027, 4, 3, 14)]), ("Asia/Kolkata", []),
    ("UTC", []),
  ]

  /// Around a clock change when the zone has one, else anywhere in a year.
  static func moment(_ random: inout VectorRandom) -> (zone: String, at: Int) {
    let zone = random.pick(zones)
    guard let change = zone.changes.isEmpty ? nil : random.pick(zone.changes), random.chance(70)
    else { return (zone.name, now + random.int(-200 * 1440...200 * 1440) * minute) }
    return (zone.name, change + random.int(-3 * 1440...3 * 1440) * minute)
  }

  /// Seconds, sometimes with a fraction a Double holds exactly.
  static func span(_ random: inout VectorRandom, _ seconds: ClosedRange<Int>) -> Int {
    random.int(seconds) * second + (random.chance(25) ? random.int(1...7) * 125 : 0)
  }
}

/// Valid, odd and wrong modules.
enum VectorModules {
  static let slots = ModuleSlot.allCases
  static let levels = Level.allCases

  static func make(
    _ slot: ModuleSlot, _ level: Level, lock: LockPeriod? = nil,
    _ change: (inout Module) -> Void = { _ in }
  ) -> Module {
    var module = TS.module(slot, level: level, lock: lock, targets: targets(1, 3, 1, 0))
    module.webFilter = .off
    change(&module)
    return module
  }

  static func targets(_ tag: UInt8, _ apps: Int, _ categories: Int, _ sites: Int) -> ShieldTargetSet
  {
    ShieldTargetSet(
      opaque: Data([tag]),
      counts: TargetCounts(applications: apps, categories: categories, webDomains: sites))
  }

  static func lock(_ start: Int, _ end: Int) -> LockPeriod {
    J.arr([.int(start), .int(end)]).asLock!
  }

  static func window(_ days: Set<Weekday>, _ from: Int, _ to: Int) -> ScheduleWindow {
    ScheduleWindow(weekdays: days, startMinute: from, endMinute: to)
  }

  static func schedule(_ random: inout VectorRandom) -> Schedule {
    if random.chance(30) { return .always }
    let windows = (0..<random.int(1...3)).map { _ in
      let days = Weekday.allCases.filter { _ in random.chance(60) }
      let from = random.int(0...95) * 15
      let to = random.int(0...96) * 15
      return window(days.isEmpty ? [.monday] : Set(days), from, to == from ? (from + 15) : to)
    }
    return .windows(windows)
  }

  static func random(_ random: inout VectorRandom, now: Int, schedules: Int = 15) -> Module {
    let level = random.pick(levels)
    var module = make(random.pick(slots), level)
    module.isEnabled = !random.chance(8)
    if random.chance(schedules) { module.schedule = schedule(&random) }
    if random.chance(40) {
      module.nudge = NudgeSettings(pauseSeconds: random.int(3...30), openCap: random.int(1...50))
      module.commit = CommitSettings(
        allowanceMinutes: random.int(0...24) * 5, cooldownBaseSeconds: random.int(15...300),
        cooldownCapSeconds: random.int(300...3600))
    }
    if random.chance(35) {
      let start = now - random.int(0...40) * VectorTime.day
      module.lockPeriod = lock(start, start + random.int(1...80) * VectorTime.day)
    }
    return module
  }

  static func edit(_ module: inout Module, _ random: inout VectorRandom, now: Int) {
    switch random.int(0...14) {
    case 0: module.level = random.pick(levels)
    case 1: module.isEnabled.toggle()
    case 2:
      module.targets = targets(UInt8(random.int(1...3)), random.int(0...5), random.int(0...2), 0)
    case 3: module.commit.allowanceMinutes += random.pick([-5, 5, 30, 1])
    case 4: module.nudge.openCap += random.pick([-1, 1, 10])
    case 5: module.schedule = schedule(&random)
    case 6: module.nudge.pauseSeconds += random.pick([-1, 1, 20])
    case 7: module.commit.cooldownBaseSeconds += random.pick([-10, 10])
    case 8: module.commit.cooldownCapSeconds += random.pick([-60, 60])
    case 9: module.webFilter.adultFilter.toggle()
    case 10: module.webFilter.gamblingList.toggle()
    case 11:
      module.webFilter.customDomains.formSymmetricDifference([
        random.pick(["a.example", "b.example"])
      ])
    case 12:
      let start =
        module.lockPeriod?.start.json.asInt ?? now - random.pick([0, 0, 299, 301, -1]) * 1000
      module.lockPeriod = lock(start, max(now, start) + random.int(1...400) * VectorTime.day)
    case 13: module.lockPeriod = nil
    default: if module.kind == .custom { module.customLabel = random.pick(["Reels", "  ", "x"]) }
    }
  }

  static func grant(_ slot: ModuleSlot, approved: Int, minutes: Int, applied: Int? = nil) -> J {
    .of([
      "slot": .str(slot.rawValue), "approved": .int(approved), "minutes": .int(minutes),
      "applied": applied.map(J.int),
    ])
  }

  /// Today's counters in some state; `now` lies inside the day.
  static func state(_ random: inout VectorRandom, _ module: Module, now: Int, zone: String) -> J {
    var usage = DayUsage(
      day: LocalDay(J.int(now).asDate, calendar: TS.calendar(zone)), level: module.level,
      enabled: true)
    usage.nudgeOpens = random.pick([
      0, 1, module.nudge.openCap - 1, module.nudge.openCap, module.nudge.openCap + 2,
    ])
    usage.commitOpens = random.int(0...8)
    usage.allowanceUsedMinutes = random.pick([
      0, 10, module.commit.allowanceMinutes, module.commit.allowanceMinutes + 5,
    ])
    guard case .obj(var fields) = J(usage) else { return .null }
    if random.chance(30) { fields["session"] = .int(now + random.pick([-1000, 0, 1000, 300_000])) }
    if random.chance(60) {
      let duration = random.pick([30, 60, 120])
      let runs = random.chance(70)
      fields["wait"] = .of([
        "step": .int(random.chance(85) ? usage.commitOpens : usage.commitOpens + 1),
        "duration": .int(duration),
        "waited": random.chance(50) ? .int(random.int(0...160) * 125) : nil,
        "since": runs ? .int(now - VectorTime.span(&random, 0...130)) : nil,
        "left": runs ? nil : .int(now - random.int(0...900) * 1000),
      ])
    }
    if random.chance(25) {
      let applied = random.chance(70) ? now - random.int(-1...70) * VectorTime.minute : nil
      fields["grant"] = grant(
        module.id, approved: (applied ?? now) - random.int(0...11) * VectorTime.minute,
        minutes: random.pick([5, 15, 30, 60]), applied: applied)
    }
    return .obj(fields)
  }
}

extension VectorAreas {
  // MARK: Opening

  /// `{now, zone, partner, modules: [{module, state}]}` → one decision per module, and who wins.
  static var unlock: VectorArea {
    VectorArea(name: "unlock", seed: 2101) { random in
      var cases: [VectorCase] = []
      let now = VectorTime.now
      func add(
        _ name: String, partner: Bool, zone: String = TS.zurich, at: Int = now,
        _ entries: [(Module, J)]
      ) {
        let modules = entries.map { J.of(["module": J($0.0), "state": $0.1]) }
        cases.append(
          VectorCase(
            name: name,
            input: [
              "now": .int(at), "zone": .str(zone), "partner": .bool(partner),
              "modules": .arr(modules),
            ]))
      }
      func state(_ level: Level, _ extra: [String: J] = [:]) -> J {
        .obj(["day": "2026-12-03", "strictest": .str(level.rawValue)].merging(extra) { $1 })
      }
      let minute = VectorTime.minute
      let grants: [(String, J)] = [
        ("waiting", VectorModules.grant(.porn, approved: now, minutes: 5)),
        (
          "active",
          VectorModules.grant(.porn, approved: now - minute, minutes: 5, applied: now - minute)
        ),
        ("starts", VectorModules.grant(.porn, approved: now, minutes: 15, applied: now)),
        ("future", VectorModules.grant(.porn, approved: now, minutes: 15, applied: now + 1000)),
        (
          "last",
          VectorModules.grant(
            .porn, approved: now - 5 * minute, minutes: 5, applied: now - 5 * minute + 125)
        ),
        (
          "ended",
          VectorModules.grant(
            .porn, approved: now - 5 * minute, minutes: 5, applied: now - 5 * minute)
        ),
      ]
      let states: [(String, [String: J])] =
        [
          ("fresh", [:]), ("session", ["session": .int(now + 1000)]),
          ("session-over", ["session": .int(now)]),
          ("cap-1", ["nudgeOpens": 9]), ("cap", ["nudgeOpens": 10]),
          ("over-cap", ["nudgeOpens": 11]),
          ("step3", ["commitOpens": 3]), ("step9", ["commitOpens": 9]),
          ("used-25", ["allowanceUsed": 25]), ("used-30", ["allowanceUsed": 30]),
          ("used-35", ["allowanceUsed": 35]),
          ("waiting", ["wait": ["step": 0, "duration": 30, "since": .int(now - 10_125)]]),
          ("waited", ["wait": ["step": 0, "duration": 30, "since": .int(now - 30_000)]]),
          ("almost", ["wait": ["step": 0, "duration": 30, "since": .int(now - 29_875)]]),
          (
            "away",
            ["wait": ["step": 0, "duration": 30, "waited": 20000, "left": .int(now - 5000)]]
          ),
          (
            "old-step",
            ["commitOpens": 1, "wait": ["step": 0, "duration": 30, "since": .int(now - 30_000)]]
          ),
          (
            "waited-used",
            [
              "allowanceUsed": 30,
              "wait": ["step": 0, "duration": 30, "since": .int(now - 30_000)],
            ]
          ),
        ] + grants.map { ("grant-\($0.0)", ["grant": $0.1]) }
      let locks: [(String, LockPeriod?)] = [
        ("", nil), ("/locked", VectorModules.lock(now - VectorTime.day, now + VectorTime.day)),
        ("/lock-over", VectorModules.lock(now - 2 * VectorTime.day, now)),
      ]
      for level in VectorModules.levels {
        for partner in [true, false] {
          let who = partner ? "partner" : "alone"
          for (name, extra) in states {
            add(
              "\(level.rawValue)/\(who)/\(name)", partner: partner,
              [(VectorModules.make(.porn, level), state(level, extra))])
          }
          for (name, lock) in locks.dropFirst() {
            add(
              "\(level.rawValue)/\(who)\(name)", partner: partner,
              [(VectorModules.make(.porn, level, lock: lock), state(level))])
            add(
              "\(level.rawValue)/\(who)\(name)/grant", partner: partner,
              [(VectorModules.make(.porn, level, lock: lock), state(level, ["grant": grants[1].1]))]
            )
          }
          add(
            "\(level.rawValue)/\(who)/off", partner: partner,
            [(VectorModules.make(.porn, level) { $0.isEnabled = false }, state(level))])
        }
      }
      // A wait of no length (never valid in a module, but a rule must not depend on that).
      add(
        "commit/no-wait", partner: true,
        [
          (
            VectorModules.make(.gaming, .commit) { $0.commit.cooldownBaseSeconds = 0 },
            state(.commit)
          )
        ])
      add("nobody", partner: true, [])
      for index in 1...200 {
        let (zone, at) = VectorTime.moment(&random)
        let module = VectorModules.random(&random, now: at, schedules: 40)
        add(
          "random/\(index)", partner: random.chance(50), zone: zone, at: at,
          [(module, VectorModules.state(&random, module, now: at, zone: zone))])
      }
      for index in 1...200 {
        let (zone, at) = VectorTime.moment(&random)
        var slots = VectorModules.slots
        let entries = (0..<random.int(2...4)).map { _ -> (Module, J) in
          var module = VectorModules.random(&random, now: at, schedules: 10)
          module.id = slots.remove(at: random.int(0...(slots.count - 1)))
          return (module, VectorModules.state(&random, module, now: at, zone: zone))
        }
        add("overlap/\(index)", partner: random.chance(50), zone: zone, at: at, entries)
      }
      return cases
    } answer: { input in
      let context = DecisionContext(
        now: input.date("now"), calendar: input.calendar, hasPartner: input.bool("partner"))
      let entries = input.arr("modules").map {
        (module: $0.req("module").asModule, runtime: $0.req("state").asRuntime)
      }
      let winner = UnlockEngine.decide(overlapping: entries, context: context)
      let exempt = entries.map { $0.runtime.exemptUntil(at: context.now)?.json ?? .null }
      let each = entries.map {
        J(UnlockEngine.decide(module: $0.module, runtime: $0.runtime, context: context))
      }
      return .of([
        "each": .arr(each), "exempt": exempt.contains { $0 != .null } ? .arr(exempt) : nil,
        "winner": winner.map { shown in
          // The place in the list: the screen must show that module's own decision.
          let place = entries.firstIndex { $0.module.id == shown.slot }!
          #expect(each[place] == J(shown.decision))
          return .int(place)
        },
      ])
    }
  }

  // MARK: Editing

  /// `{now, zone, partner, opens, from, to, removed?}` (`to` holds only what differs from `from`) → the gate, the classification and the gate for deleting
  /// `from` (asked with `delete`). Vectors use Apple's cap of 50 targets per type; Android has none (`TokenLimit`).
  static var gate: VectorArea {
    VectorArea(name: "gate", seed: 2102) { random in
      let now = VectorTime.now
      let day = VectorTime.day
      var cases: [VectorCase] = []
      func add(
        _ name: String, _ from: Module, _ to: Module, partner: Bool, opens: Int = 0,
        removed: Int? = nil,
        zone: String = TS.zurich, at: Int = now
      ) {
        cases.append(
          VectorCase(
            name: name,
            input: .of([
              "now": .int(at), "zone": .str(zone), "partner": .bool(partner),
              "opens": opens == 0 ? nil : .int(opens), "from": J(from),
              "to": J(to).changes(from: J(from)),
              "removed": removed.map(J.int), "delete": from == to ? true : nil,
            ])))
      }
      typealias Edit = (name: String, removed: Int?, change: (inout Module) -> Void)
      let sites = { (count: Int) in Set((0..<count).map { "s\($0).example" }) }
      let edits: [Edit] = [
        ("same", nil, { _ in }),
        ("to-nudge", nil, { $0.level = .nudge }), ("to-commit", nil, { $0.level = .commit }),
        ("to-lockdown", nil, { $0.level = .lockdown }), ("off", nil, { $0.isEnabled = false }),
        ("other-apps", nil, { $0.targets = VectorModules.targets(2, 3, 1, 0) }),
        ("apps-added", 0, { $0.targets = VectorModules.targets(2, 5, 1, 0) }),
        ("apps-swapped", 1, { $0.targets = VectorModules.targets(2, 5, 1, 0) }),
        ("apps-fewer", 0, { $0.targets = VectorModules.targets(2, 2, 1, 0) }),
        ("apps-for-category", 0, { $0.targets = VectorModules.targets(2, 9, 0, 0) }),
        ("apps-50", 0, { $0.targets = VectorModules.targets(2, 50, 1, 0) }),
        ("apps-51", 0, { $0.targets = VectorModules.targets(2, 51, 52, 50) }),
        ("allowance-up", nil, { $0.commit.allowanceMinutes = 35 }),
        ("allowance-down", nil, { $0.commit.allowanceMinutes = 25 }),
        ("allowance-480", nil, { $0.commit.allowanceMinutes = 480 }),
        ("allowance-485", nil, { $0.commit.allowanceMinutes = 485 }),
        ("allowance-minus", nil, { $0.commit.allowanceMinutes = -5 }),
        ("allowance-31", nil, { $0.commit.allowanceMinutes = 31 }),
        ("cap-up", nil, { $0.nudge.openCap = 11 }), ("cap-down", nil, { $0.nudge.openCap = 9 }),
        ("cap-0", nil, { $0.nudge.openCap = 0 }), ("cap-51", nil, { $0.nudge.openCap = 51 }),
        ("pause-up", nil, { $0.nudge.pauseSeconds = 9 }),
        ("pause-down", nil, { $0.nudge.pauseSeconds = 7 }),
        ("pause-2", nil, { $0.nudge.pauseSeconds = 2 }),
        ("pause-31", nil, { $0.nudge.pauseSeconds = 31 }),
        ("wait-up", nil, { $0.commit.cooldownBaseSeconds = 31 }),
        ("wait-down", nil, { $0.commit.cooldownBaseSeconds = 29 }),
        ("wait-14", nil, { $0.commit.cooldownBaseSeconds = 14 }),
        ("wait-301", nil, { $0.commit.cooldownBaseSeconds = 301 }),
        ("wait-cap-up", nil, { $0.commit.cooldownCapSeconds = 901 }),
        ("wait-cap-down", nil, { $0.commit.cooldownCapSeconds = 899 }),
        ("wait-cap-3601", nil, { $0.commit.cooldownCapSeconds = 3601 }),
        (
          "wait-over-cap", nil,
          {
            $0.commit = CommitSettings(
              allowanceMinutes: 30, cooldownBaseSeconds: 120, cooldownCapSeconds: 119)
          }
        ),
        (
          "wait-both", nil,
          {
            $0.commit = CommitSettings(
              allowanceMinutes: 30, cooldownBaseSeconds: 20, cooldownCapSeconds: 1000)
          }
        ),
        (
          "schedule", nil,
          { $0.schedule = .windows([VectorModules.window(Weekday.everyDay, 0, 1439)]) }
        ),
        (
          "schedule-full", nil,
          { $0.schedule = .windows([VectorModules.window(Weekday.everyDay, 0, 1440)]) }
        ),
        ("schedule-none", nil, { $0.schedule = .windows([]) }),
        (
          "schedule-5", nil,
          {
            $0.schedule = .windows(
              Array(repeating: VectorModules.window(Weekday.everyDay, 0, 1440), count: 5))
          }
        ),
        (
          "schedule-empty", nil,
          { $0.schedule = .windows([VectorModules.window(Weekday.everyDay, 60, 60)]) }
        ),
        ("adult-on", nil, { $0.webFilter.adultFilter = true }),
        ("gambling-on", nil, { $0.webFilter.gamblingList = true }),
        ("site-added", nil, { $0.webFilter.customDomains = ["a.example"] }),
        ("sites-10", nil, { $0.webFilter.customDomains = sites(10) }),
        ("sites-11", nil, { $0.webFilter.customDomains = sites(11) }),
        ("site-bad", nil, { $0.webFilter.customDomains = sites(11).union(["A.example"]) }),
        ("label", nil, { $0.customLabel = "Reels" }),
        ("other-slot", nil, { $0.id = .social }),
        (
          "two-wrongs", nil,
          {
            $0.nudge.openCap = 0
            $0.nudge.pauseSeconds = 0
            $0.schedule = .windows([])
          }
        ),
        ("lock-1d", nil, { $0.lockPeriod = VectorModules.lock(now, now + day) }),
        ("lock-short", nil, { $0.lockPeriod = VectorModules.lock(now, now + day - 1000) }),
        ("lock-365d", nil, { $0.lockPeriod = VectorModules.lock(now, now + 365 * day) }),
        ("lock-long", nil, { $0.lockPeriod = VectorModules.lock(now, now + 365 * day + 1000) }),
        (
          "lock-5min-ago", nil, { $0.lockPeriod = VectorModules.lock(now - 300_000, now + 2 * day) }
        ),
        ("lock-earlier", nil, { $0.lockPeriod = VectorModules.lock(now - 300_125, now + 2 * day) }),
        ("lock-later", nil, { $0.lockPeriod = VectorModules.lock(now + 125, now + 2 * day) }),
        (
          "lock-start-kept-365d", nil,
          { $0.lockPeriod = VectorModules.lock(now - 300_000, now + 365 * day) }
        ),
        ("lock-none", nil, { $0.lockPeriod = nil }),
        (
          "lock-none-to-commit", nil,
          {
            $0.lockPeriod = nil
            $0.level = .commit
          }
        ),
        (
          "lock-extended", nil, { $0.lockPeriod = VectorModules.lock(now - 3 * day, now + 9 * day) }
        ),
        (
          "lock-shortened", nil,
          { $0.lockPeriod = VectorModules.lock(now - 3 * day, now + 2 * day) }
        ),
        (
          "lock-extended-365d", nil,
          { $0.lockPeriod = VectorModules.lock(now - 3 * day, now + 365 * day) }
        ),
        (
          "lock-extended-too-far", nil,
          { $0.lockPeriod = VectorModules.lock(now - 3 * day, now + 365 * day + 125) }
        ),
        (
          "lock-extended-and-lower", nil,
          {
            $0.lockPeriod = VectorModules.lock(now - 3 * day, now + 9 * day)
            $0.level = .nudge
          }
        ),
      ]
      let bases: [(String, Module)] =
        [
          ("nudge", VectorModules.make(.porn, .nudge)),
          ("commit", VectorModules.make(.porn, .commit)),
          ("lockdown", VectorModules.make(.porn, .lockdown)),
          (
            "locked",
            VectorModules.make(
              .porn, .lockdown, lock: VectorModules.lock(now - 3 * day, now + 4 * day))
          ),
          (
            "lock-over",
            VectorModules.make(.porn, .lockdown, lock: VectorModules.lock(now - 3 * day, now))
          ),
          (
            "nudge-with-lock",
            VectorModules.make(
              .porn, .nudge, lock: VectorModules.lock(now - 3 * day, now + 4 * day))
          ),
        ]
      for (name, base) in bases {
        for partner in [true, false] {
          for edit in edits {
            var to = base
            edit.change(&to)
            add(
              "\(name)/\(partner ? "partner" : "alone")/\(edit.name)", base, to, partner: partner,
              opens: 2, removed: edit.removed)
          }
        }
      }
      // Undoing what the list above adds: the other half of the 11 codes.
      let full = VectorModules.make(.custom2, .commit) {
        $0.webFilter = WebFilterSetting(
          adultFilter: true, gamblingList: true, customDomains: ["a.example", "b.example"])
        $0.schedule = .windows([VectorModules.window([.monday, .tuesday], 1320, 360)])
        $0.customLabel = "Reels"
      }
      let undo: [Edit] = [
        ("adult-off", nil, { $0.webFilter.adultFilter = false }),
        ("gambling-off", nil, { $0.webFilter.gamblingList = false }),
        (
          "web-swapped", nil,
          {
            $0.webFilter = WebFilterSetting(
              adultFilter: true, customDomains: ["a.example", "c.example"])
          }
        ),
        ("site-removed", nil, { $0.webFilter.customDomains = ["a.example"] }),
        ("always", nil, { $0.schedule = .always }),
        (
          "window-longer", nil,
          { $0.schedule = .windows([VectorModules.window([.monday, .tuesday], 1320, 361)]) }
        ),
        (
          "window-moved", nil,
          { $0.schedule = .windows([VectorModules.window([.monday, .wednesday], 1320, 360)]) }
        ),
        (
          "window-split", nil,
          {
            $0.schedule = .windows([
              VectorModules.window([.monday, .tuesday], 1320, 1440),
              VectorModules.window([.tuesday, .wednesday], 0, 360),
            ])
          }
        ),
        ("renamed", nil, { $0.customLabel = "Shorts" }), ("unnamed", nil, { $0.customLabel = nil }),
        ("blank-name", nil, { $0.customLabel = " \n" }),
        ("name-24", nil, { $0.customLabel = " " + String(repeating: "x", count: 24) }),
        ("name-25", nil, { $0.customLabel = String(repeating: "x", count: 25) }),
        (
          "all", nil,
          {
            $0 = VectorModules.make(.custom2, .nudge) {
              $0.isEnabled = false
              $0.targets = VectorModules.targets(3, 1, 0, 0)
              $0.commit = CommitSettings(
                allowanceMinutes: 60, cooldownBaseSeconds: 15, cooldownCapSeconds: 60)
              $0.nudge = NudgeSettings(pauseSeconds: 3, openCap: 50)
              $0.schedule = .windows([VectorModules.window([.monday], 1320, 360)])
            }
          }
        ),
      ]
      for edit in undo {
        var to = full
        edit.change(&to)
        add("full/\(edit.name)", full, to, partner: true, opens: 20, removed: edit.removed)
      }
      for index in 1...200 {
        let (zone, at) = VectorTime.moment(&random)
        let from = VectorModules.random(&random, now: at, schedules: 10)
        var to = from
        for _ in 0..<random.int(1...3) { VectorModules.edit(&to, &random, now: at) }
        add(
          "random/\(index)", from, to, partner: random.chance(50), opens: random.int(0...9),
          removed: random.pick([nil, 0, 1]), zone: zone, at: at)
      }
      return cases
    } answer: { input in
      let from = input.req("from").asModule
      let to = input.req("from").applying(input.req("to")).asModule
      let now = input.date("now")
      let calendar = input.calendar
      let partner = input.bool("partner")
      let removed = input["removed"]?.asInt
      let runtime = J.of([
        "day": "2026-12-03", "strictest": .str(from.level.rawValue), "commitOpens": input["opens"],
      ]).asRuntime
      let left = ChangePolicy.lockdownSlotsLeftByUnpair(modules: [from, to], now: now)
      return .of([
        "gate": J(
          ChangePolicy.gate(
            from: from, to: to, hasPartner: partner, runtime: runtime, targetsRemoved: removed,
            now: now,
            calendar: calendar)),
        "delete": input["delete"] == nil
          ? nil
          : J(
            ChangePolicy.deleteGate(
              from, hasPartner: partner, runtime: runtime, now: now, calendar: calendar)),
        "changes": J(ModuleEditClassifier.classify(from: from, to: to, targetsRemoved: removed)),
        "unpairLeaves": left.isEmpty ? nil : .arr(left.map { .str($0.rawValue) }),
      ])
    }
  }

  /// `{now, partner, known, changes: [{base, to, at, live?}]}` → what applies, drops and waits. `to` and `live` (the
  /// module as it is now; missing = deleted) are written as changes of `base`.
  static var pending: VectorArea {
    VectorArea(name: "pending", seed: 2103) { random in
      numbered("random", 200) { _ in
        let now = VectorTime.now
        var changes: [J] = []
        for slot in VectorModules.slots where random.chance(40) {
          var base = VectorModules.random(&random, now: now, schedules: 0)
          base.id = slot
          var to = base
          VectorModules.edit(&to, &random, now: now)
          let age = random.pick([0, 12 * 3600, 86_399, 86_400, 100_000])
          let stored = J(base)
          if random.chance(20) { VectorModules.edit(&base, &random, now: now) }
          changes.append(
            .of([
              "base": stored, "to": J(to).changes(from: stored), "at": .int(now - age * 1000),
              "live": random.chance(8) ? nil : J(base).changes(from: stored),
            ]))
        }
        return [
          "now": .int(now), "partner": .bool(random.chance(50)), "known": .bool(random.chance(70)),
          "changes": .arr(changes),
        ]
      }
    } answer: { input in
      let now = input.date("now")
      let partner = input.bool("partner")
      var pending = PendingChanges()
      for change in input.arr("changes") {
        pending.submit(
          PendingChange(
            base: change.req("base").asModule,
            proposed: change.req("base").applying(change.req("to")).asModule,
            requestedAt: change.date("at")))
      }
      let modules = input.arr("changes").compactMap { change in
        change["live"].map { change.req("base").applying($0).asModule }
      }
      let live = Dictionary(uniqueKeysWithValues: modules.map { ($0.id, $0) })
      let approvals = pending.bySlot.keys.sorted().map { slot -> J in
        var copy = pending
        return .attempt {
          guard let current = live[slot] else { return "gone" }
          return J(try copy.approve(slot, current: current, hasPartner: partner, now: now))
        }
      }
      let result = pending.takeMatured(
        current: live, hasPartner: partner, isPartnerStateKnown: input.bool("known"), now: now)
      return [
        "apply": .arr(result.apply.map { .str($0.slot.rawValue) }),
        "dropped": .arr(
          result.dropped.map { entry in
            let why: J =
              switch entry.reason {
              case .moduleMissing: "missing"
              case .moduleChanged: "changed"
              case .noLongerValid(let error): J(error)
              }
            return [.str(entry.change.slot.rawValue), why]
          }),
        "waiting": .arr(
          pending.bySlot.keys.sorted().map {
            [.str($0.rawValue), pending.bySlot[$0]!.appliesAt.json]
          }),
        "approved": .arr(approvals),
      ]
    }
  }

  // MARK: Waits

  /// `{index, base, cap}` → seconds; or `{step, duration, start, ops: [[op, at]]}` → the wait after every step.
  static var cooldown: VectorArea {
    VectorArea(name: "cooldown", seed: 2104) { random in
      var cases: [VectorCase] = []
      for index in [-1, 0, 1, 2, 3, 4, 5, 6, 12, 39, 40, 41, 1000] {
        for (base, cap) in [
          (30, 900), (15, 60), (300, 300), (300, 3600), (17, 3599), (0, 900), (-5, 900),
        ] {
          cases.append(
            VectorCase(
              name: "length/\(index)/\(base)/\(cap)",
              input: ["index": .int(index), "base": .int(base), "cap": .int(cap)]))
        }
      }
      let start = VectorTime.now
      func run(_ name: String, _ ops: [(String, Int)]) {
        cases.append(
          VectorCase(
            name: name,
            input: [
              "step": 2, "duration": 120, "start": .int(start),
              "ops": .arr(ops.map { [.str($0.0), .int(start + $0.1)] }),
            ]))
      }
      for away in [599_875, 600_000, 600_125, 3_600_000, -1000] {
        run(
          "away/\(away)",
          [
            ("look", 30_000), ("leave", 50_000), ("look", 60_000), ("resume", 50_000 + away),
            ("look", 90_000 + away), ("look", 900_000 + away),
          ])
      }
      run(
        "end",
        [
          ("look", 119_000), ("look", 119_125), ("look", 119_875), ("look", 120_000),
          ("look", 121_000),
        ])
      run(
        "clock-back",
        [("look", -5000), ("leave", -5000), ("look", 0), ("resume", 1000), ("look", 121_000)])
      run(
        "twice",
        [
          ("resume", 10_000), ("leave", 20_000), ("leave", 30_000), ("resume", 630_125),
          ("resume", 640_000), ("look", 650_000),
        ])
      cases += numbered("random", 200) { _ in
        var at = start
        let ops = (0..<random.int(3...8)).map { _ -> J in
          at +=
            random.chance(8)
            ? -VectorTime.span(&random, 1...20)
            : VectorTime.span(&random, 0...(random.chance(25) ? 1300 : 70))
          return [.str(random.pick(["look", "leave", "resume"])), .int(at)]
        }
        return [
          "step": .int(random.int(0...6)),
          "duration": .int(random.pick([15, 30, 60, 120, 240, 480, 900])), "start": .int(start),
          "ops": .arr(ops),
        ]
      }
      return cases
    } answer: { input in
      if let index = input["index"] {
        return .int(
          CommitCooldown.cooldown(
            forOpenIndex: index.asInt, base: input.int("base"), cap: input.int("cap")))
      }
      var run = CooldownRun(
        step: input.int("step"), duration: input.int("duration"), startedAt: input.date("start"))
      return .steps(
        input.arr("ops").map { op in
          let now = op.asArr[1].asDate
          switch op.asArr[0].asStr {
          case "leave": run.leave(at: now)
          case "resume": run.resume(at: now)
          default: break
          }
          return [
            "run": J(run), "elapsed": .int(Int((run.elapsed(at: now) * 1000).rounded())),
            "left": .int(run.remainingSeconds(at: now)), "finished": .bool(run.isFinished(at: now)),
            "restarts": .bool(run.restartsOnReturn(at: now)),
            "ready": run.readyAt(ifInFrontFrom: now).json,
          ]
        })
    }
  }

  // MARK: Clocks

  /// `{ops: [{op: look | observe | server, wall, up?, boot?}]}` → trusted time and anchor after every step.
  static var time: VectorArea {
    VectorArea(name: "time", seed: 2105) { random in
      let now = VectorTime.now
      let hour = VectorTime.hour
      func op(_ name: String, _ wall: Int, _ up: Int?, _ boot: String?) -> J {
        .of(["op": .str(name), "wall": .int(wall), "up": up.map(J.int), "boot": boot.map(J.str)])
      }
      let first = op("observe", now, hour, "a")
      var cases: [VectorCase] = []
      func add(_ name: String, _ ops: [J]) {
        cases.append(VectorCase(name: name, input: ["ops": .arr(ops)]))
      }
      add(
        "first-start", [op("look", now, hour, "a"), first, op("look", now + hour, 2 * hour, "a")])
      add(
        "clock-forward",
        [
          first, op("look", now + 48 * hour, 2 * hour, "a"),
          op("observe", now + 48 * hour, 2 * hour, "a"),
        ])
      add(
        "clock-back",
        [
          first, op("look", now - 48 * hour, 2 * hour, "a"),
          op("observe", now - 48 * hour, 2 * hour, "a"),
        ])
      add(
        "tolerance",
        [
          first, op("look", now + hour + 120_000, 2 * hour, "a"),
          op("look", now + hour + 120_125, 2 * hour, "a"),
        ])
      add(
        "reboot",
        [
          first, op("observe", now + 5 * hour, 60_000, "b"),
          op("look", now + 6 * hour, 60_000 + hour, "b"),
          op("server", now + 6 * hour, 60_000 + hour, "b"),
          op("look", now + 7 * hour, 60_000 + 2 * hour, "b"),
        ])
      add(
        "reboot-longer-uptime",
        [
          first, op("observe", now + 5 * hour, 3 * hour, "b"),
          op("look", now + 6 * hour, 4 * hour, "b"),
        ])
      add(
        "reboot-no-id",
        [first, op("observe", now + 5 * hour, 60_000, nil), op("look", now + 6 * hour, hour, nil)])
      add(
        "id-appears",
        [
          op("observe", now, hour, nil), op("look", now, 2 * hour, "a"),
          op("look", now, 2 * hour, nil),
        ])
      add("same-uptime", [first, op("look", now, hour, "a"), op("look", now, hour - 125, "a")])
      add(
        "no-uptime",
        [
          op("observe", now, nil, nil), first, op("look", now + 9 * hour, nil, "a"),
          op("observe", now + 9 * hour, nil, "a"),
        ])
      add(
        "server-back",
        [
          first, op("server", now - 24 * hour, 2 * hour, "a"),
          op("look", now + hour, 3 * hour, "a"),
        ])
      add(
        "two-reboots",
        [
          first, op("observe", now + 5 * hour, 1000, "b"),
          op("observe", now + 50 * hour, 2000, "c"), op("look", now + 50 * hour, 2000, "c"),
        ])
      cases += numbered("random", 200) { _ in
        var up = random.int(0...1_000_000) * 125
        var wall = now
        var boot = 0
        let ops = (0..<random.int(3...8)).map { _ -> J in
          let step = VectorTime.span(&random, 0...(random.chance(30) ? 200_000 : 300))
          wall += step
          up += step
          if random.chance(20) {
            boot += 1
            up = VectorTime.span(&random, 0...4000)
          }
          if random.chance(25) { wall += random.int(-100_000...100_000) * 1000 }
          return op(
            random.pick(["look", "look", "observe", "observe", "server"]), wall, up,
            random.chance(10) ? nil : "boot\(boot)")
        }
        return ["ops": .arr(ops)]
      }
      return cases
    } answer: { input in
      var reference = TimeReference()
      return .steps(
        input.arr("ops").map { op in
          let wall = op.date("wall")
          let uptime = op["up"].map { Double($0.asInt) / 1000 }
          let boot = op["boot"]?.asStr
          switch op.str("op") {
          case "observe": reference.observe(deviceNow: wall, uptime: uptime, bootID: boot)
          case "server": reference.recordServerTime(wall, uptime: uptime!, bootID: boot)
          default: break
          }
          let anchor = reference.anchor.map { anchor -> J in
            .of([
              "time": anchor.time.json, "up": .int(Int((anchor.uptime * 1000).rounded())),
              "boot": anchor.bootID.map(J.str), "server": .bool(anchor.isServerTime),
            ])
          }
          return .of([
            "trusted": reference.trustedNow(deviceNow: wall, uptime: uptime, bootID: boot).json,
            "ahead": .int(
              Int(
                (reference.deviceClockOffset(deviceNow: wall, uptime: uptime, bootID: boot) * 1000)
                  .rounded())),
            "confirm": .bool(
              reference.needsTimeConfirmation(deviceNow: wall, uptime: uptime, bootID: boot)),
            "anchor": anchor,
          ])
        })
    }
  }

  /// `{module, start, zone, ops: [{op, at, zone?, …}]}` → errors, closed days and the state after every step.
  static var runtime: VectorArea {
    VectorArea(name: "runtime", seed: 2106) { random in
      let day = VectorTime.day
      let hour = VectorTime.hour
      var cases: [VectorCase] = []
      func roll(_ at: Int, _ zone: String? = nil) -> J {
        .of(["op": "roll", "at": .int(at), "zone": zone.map(J.str)])
      }
      func add(
        _ name: String, _ module: Module, _ start: Int, _ zone: String, _ ops: [J],
        calendarless: Bool = false
      ) {
        cases.append(
          VectorCase(
            name: name,
            input: .of([
              "module": J(module), "start": .int(start), "zone": .str(zone), "ops": .arr(ops),
              "calendarless": calendarless ? true : nil,
            ])))
      }
      let nudge = VectorModules.make(.social, .nudge)
      // Every zone around its clock changes: the day before, the day of the change and the day after.
      for zone in VectorTime.zones {
        for (index, change) in (zone.changes.isEmpty ? [VectorTime.now] : zone.changes).enumerated()
        {
          let start = change - 30 * hour
          add(
            "days/\(zone.name)/\(index)", nudge, start, zone.name,
            (1...14).map { roll(start + $0 * 6 * hour) })
          add(
            "no-calendar/\(zone.name)/\(index)", nudge, start, zone.name,
            (1...5).map { roll(start + $0 * 12 * hour) }, calendarless: true)
        }
      }
      // Flying: the zone changes under the running day, in every direction.
      for from in ["Pacific/Honolulu", "Europe/Zurich", "Pacific/Kiritimati", "Pacific/Pago_Pago"] {
        for to in ["Pacific/Honolulu", "Europe/Zurich", "Pacific/Kiritimati", "Asia/Kolkata"]
        where from != to {
          for at in [2, 13, 22] {
            let start = VectorTime.now + at * hour
            add(
              "flight/\(from)/\(to)/\(at)", nudge, start, from,
              [roll(start + hour, to)] + (1...6).map { roll(start + $0 * 8 * hour, to) } + [
                roll(start + 60 * hour, from)
              ])
          }
        }
      }
      let start = VectorTime.now
      add(
        "clock/back", nudge, start, TS.zurich,
        [roll(start - 5 * day), roll(start), roll(start + day)])
      add(
        "clock/forward-and-back", nudge, start, TS.zurich,
        [roll(start + 30 * day), roll(start), roll(start + 30 * day + 15 * hour)])
      for days in [1, 2, 3, 366, 367, 368, 800] {
        add("gap/\(days)", nudge, start, TS.zurich, [roll(start + days * day)])
      }
      add(
        "gap/off", VectorModules.make(.porn, .lockdown) { $0.isEnabled = false }, start, TS.zurich,
        [roll(start + 4 * day)])

      let reasons = [
        "Waiting for a message", "Fourteen chars", "   fifteen chars..   ", "",
        "             x            ",
      ]
      cases += numbered("random", 200) { _ in
        let (zone, begin) = VectorTime.moment(&random)
        var module = VectorModules.random(&random, now: begin, schedules: 0)
        module.level = random.pick([.nudge, .commit, .commit, .lockdown])
        if random.chance(60) {
          module.nudge.openCap = random.int(1...3)
          module.commit = CommitSettings(
            allowanceMinutes: random.pick([0, 5, 15, 20]), cooldownBaseSeconds: 15,
            cooldownCapSeconds: 60)
        }
        var at = begin
        let names =
          module.level == .nudge
          ? [
            "open", "open", "open", "close", "roll", "grant", "apply", "revoked", "strict",
            "useAll",
          ]
          : module.level == .commit
            ? [
              "wait", "wait", "complete", "complete", "complete", "leave", "weaken", "roll", "used",
              "grant", "apply", "strict", "open",
            ]
            : [
              "grant", "apply", "apply", "bypass", "roll", "revoked", "open", "complete", "strict",
            ]
        let ops = (0..<random.int(5...12)).map { _ -> J in
          let name = random.pick(names)
          at += VectorTime.span(&random, 0...random.pick([20, 90, 90, 700, 60_000]))
          var op: [String: J] = ["op": .str(name), "at": .int(at)]
          switch name {
          case "complete", "weaken":
            op["reason"] = .str(random.chance(75) ? reasons[0] : random.pick(reasons))
          case "used": op["minutes"] = .int(random.int(0...40))
          case "grant":
            op["grant"] = VectorModules.grant(
              random.chance(90) ? module.id : .social,
              approved: at - random.pick([0, 60, 600, 601, -120, -121]) * 1000,
              minutes: random.pick([5, 15, 30, 60]))
          case "roll":
            if random.chance(25) { op["zone"] = .str(random.pick(VectorTime.zones).name) }
          case "strict": op["level"] = .str(random.pick(VectorModules.levels).rawValue)
          default: break
          }
          return .obj(op)
        }
        return ["module": J(module), "start": .int(begin), "zone": .str(zone), "ops": .arr(ops)]
      }
      return cases
    } answer: { input in
      let module = input.req("module").asModule
      let start = input.date("start")
      var runtime =
        input.flag("calendarless")
        ? ModuleRuntime(
          day: LocalDay(start, calendar: input.calendar), level: module.level,
          enabled: module.isEnabled)
        : ModuleRuntime(module: module, now: start, calendar: input.calendar)
      let begun = J(runtime)
      let steps = input.arr("ops").map { op -> J in
        let now = op.date("at")
        let reason = op["reason"]?.asStr ?? ""
        var closed: [DayUsage] = []
        var blockers: J?
        let outcome = J.attempt {
          switch op.str("op") {
          case "roll":
            closed = runtime.rollOver(
              module: module, now: now, calendar: TS.calendar(op["zone"]?.asStr ?? input.zoneName))
          case "open": try runtime.recordNudgeOpen(module: module, now: now)
          case "close": runtime.recordNudgeClose()
          case "useAll": runtime.useAllNudgeOpens(module: module)
          case "wait": runtime.startCommitCooldown(module: module, now: now)
          case "leave": runtime.leaveCommitCooldown(now: now)
          case "complete":
            blockers = .arr(
              runtime.commitOpenBlockers(reason: reason, now: now).map { blocker in
                switch blocker {
                case .waitNotStarted: "notStarted"
                case .waitRunning(let left): "running:\(left)"
                case .reasonTooShort(let minimum): "reason:\(minimum)"
                }
              })
            try runtime.completeCommitOpen(module: module, reason: reason, now: now)
          case "weaken":
            try runtime.completeWeakeningCooldown(module: module, reason: reason, now: now)
          case "used": runtime.recordAllowanceUsed(minutes: op.int("minutes"))
          case "revoked": runtime.noteAuthorizationRevoked()
          case "bypass": runtime.noteLockdownBypass()
          case "strict":
            var other = module
            other.level = op.req("level").asLevel
            runtime.noteModuleState(other)
          case "grant": try runtime.receiveGrant(op.req("grant").asGrant, for: module)
          case "apply": try runtime.applyGrant(module: module, now: now)
          default: fatalError("unknown op")
          }
          return .null
        }
        return .of([
          "refused": outcome == .null ? nil : outcome.req("error"), "blockers": blockers,
          "state": J(runtime),
          "keepsReason": runtime.keepsCommitReasonDraft(forStep: runtime.usage.commitOpens, at: now)
            ? true : nil,
          // All closed days up to 4, then only how many and the last one.
          "closed": closed.isEmpty ? nil : .arr(closed.prefix(4).map(J.init)),
          "closedCount": closed.isEmpty ? nil : .int(closed.count),
          "closedLast": closed.last.map(J.init),
        ])
      }
      return ["begun": begun, "steps": .steps(steps)]
    }
  }

  // MARK: Lock periods

  /// `{zone, now, start, days?, end?, extendTo?}` → make, validateNew, extended, and whether the end still locks.
  static var lock: VectorArea {
    VectorArea(name: "lock", seed: 2107) { random in
      var cases: [VectorCase] = []
      for zone in VectorTime.zones {
        for (index, change) in (zone.changes.isEmpty ? [VectorTime.now] : zone.changes).enumerated()
        {
          for before in [0, 1, 23, 24, 25, 36] {
            for days in before == 0 ? [0, 1, 2, 365, 366] : [1, 365] {
              let start = change - before * VectorTime.hour
              let input: J = [
                "zone": .str(zone.name), "start": .int(start), "now": .int(start),
                "days": .int(days),
              ]
              cases.append(
                VectorCase(
                  name: "days/\(zone.name)/\(index)/\(before)/\(days)", input: input))
            }
          }
        }
      }
      cases += numbered("random", 200) { _ in
        let (zone, start) = VectorTime.moment(&random)
        let calendar = TS.calendar(zone)
        func later(_ days: Int) -> Int {
          calendar.date(byAdding: .day, value: days, to: J.int(start).asDate)!.json.asInt
        }
        let edge = random.pick([-1000, -125, 0, 125, 1000])
        let end =
          random.chance(50) ? later(random.pick([1, 365])) + edge : later(random.int(2...364))
        let now = start + random.pick([0, 0, 125, 300_000, 300_125, -125, 3_600_000])
        let to =
          random.chance(50)
          ? end + edge
          : calendar.date(byAdding: .day, value: 365, to: J.int(now).asDate)!.json.asInt + edge
        return [
          "zone": .str(zone), "start": .int(start), "now": .int(now), "end": .int(end),
          "extendTo": .int(to),
        ]
      }
      return cases
    } answer: { input in
      let calendar = input.calendar
      let start = input.date("start")
      let now = input.date("now")
      var made: LockPeriod?
      let outcome = J.attempt {
        let period =
          try input["days"].map {
            try LockPeriod.make(start: start, days: $0.asInt, calendar: calendar)
          }
          ?? LockPeriod.make(start: start, end: input.date("end"), calendar: calendar)
        made = period
        return period.end.json
      }
      guard let made else { return ["made": outcome] }
      return .of([
        "made": outcome, "plausible": .bool(made.hasPlausibleLength),
        "new": .attempt {
          try made.validateNew(now: now, calendar: calendar)
          return "ok"
        },
        "extended": input["extendTo"].map { to in
          .attempt { try made.extended(to: to.asDate, now: now, calendar: calendar).end.json }
        },
        "locks": .arr(
          [0, 125, -125].map {
            .bool(made.isActive(at: made.end.addingTimeInterval(Double($0) / 1000)))
          }),
      ])
    } android: { input in
      let calendar = input.calendar
      let start = input.date("start")
      let made =
        input["days"].map { try? LockPeriod.make(start: start, days: $0.asInt, calendar: calendar) }
        ?? (try? LockPeriod.make(start: start, end: input.date("end"), calendar: calendar))
      guard let made, !made.hasPlausibleLength else { return nil }
      return (
        ["made": ["error": "invalidLockPeriod"]],
        "A calendar day of 22 h: Swift hands the period out and the gate refuses it, Kotlin refuses at once."
      )
    }
  }

  /// `{zone, at, plus, windows?}` → everything that turns a moment into a local day and back.
  static var days: VectorArea {
    VectorArea(name: "days", seed: 2108) { random in
      var cases: [VectorCase] = []
      for zone in VectorTime.zones {
        for (index, change) in (zone.changes.isEmpty ? [VectorTime.now] : zone.changes).enumerated()
        {
          for offset in [-86_400, -3601, -3600, -1800, -1, 0, 1, 1800, 3599, 3600, 7200, 86_400] {
            cases.append(
              VectorCase(
                name: "around/\(zone.name)/\(index)/\(offset)",
                input: [
                  "zone": .str(zone.name), "at": .int(change + offset * 1000),
                  "plus": .int(offset < 0 ? 1 : -1),
                ]))
          }
        }
      }
      cases += numbered("random", 200) { _ in
        let (zone, at) = VectorTime.moment(&random)
        guard
          case .obj(let schedule) = J(
            VectorModules.make(.social, .nudge) { $0.schedule = VectorModules.schedule(&random) })
        else { return .null }
        return .of([
          "zone": .str(zone), "at": .int(at), "plus": .int(random.int(-400...400)),
          "windows": schedule["windows"],
        ])
      }
      return cases
    } answer: { input in
      let calendar = input.calendar
      let at = input.date("at")
      let day = LocalDay(at, calendar: calendar)
      let parts = calendar.dateComponents([.weekday, .hour, .minute], from: at)
      return [
        "day": day.json, "start": day.start(in: calendar)!.json,
        "next": day.next(in: calendar).json,
        "nextStart": day.next(in: calendar).start(in: calendar)!.json,
        "previous": day.previous(in: calendar).json,
        "moved": day.adding(days: input.int("plus"), in: calendar).json,
        "later": calendar.date(byAdding: .day, value: input.int("plus"), to: at)!.json,
        "weekday": .int(parts.weekday!), "minute": .int(parts.hour! * 60 + parts.minute!),
        "active": .bool(
          (input["windows"]?.asSchedule ?? .always).isActive(at: at, calendar: calendar)),
        "covered": .int(
          (input["windows"]?.asSchedule ?? .always).weeklyCoverage.filter { $0 }.count),
      ]
    }
  }
}
