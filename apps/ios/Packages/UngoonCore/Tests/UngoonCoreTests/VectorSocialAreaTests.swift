import Foundation

@testable import UngoonCore

// Areas of the shared vectors: partner, streaks, squads, payloads and the rest (see `VectorHarnessTests`).

/// People in the vectors are small numbers.
func vectorUser(_ number: Int) -> UUID {
  UUID(uuidString: "0000ABCD-0000-4000-8000-00000000000" + String(number, radix: 16))!
}

/// A copy of the app's `InviteCode`, which this package cannot import. `VectorInviteSourceTests` compares it with
/// the app's source line by line, so it cannot drift.
enum VectorInviteCode {
  static let alphabet = Set("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
  static let length = 8

  static func normalise(_ input: String) -> String {
    String(input.uppercased().filter { alphabet.contains($0) }.prefix(length))
  }

  static func extract(_ input: String) -> String {
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    let compact = text.filter { $0 != "-" && !$0.isWhitespace }
    if compact.count == length, compact.allSatisfy(alphabet.contains) { return compact }
    let words = text.split { !($0.isLetter || $0.isNumber || $0 == "-") }.map(String.init)
    for word in words {
      let halves = word.split(separator: "-", omittingEmptySubsequences: false)
      if halves.count == 2, halves.allSatisfy({ $0.count == length / 2 }),
        halves.joined().allSatisfy(alphabet.contains)
      {
        return halves.joined()
      }
    }
    for (index, word) in words.enumerated().dropLast() where word == "I" {
      let next = words[index + 1]
      if next.count == length, next.allSatisfy(alphabet.contains) { return next }
    }
    return normalise(text)
  }
}

private func kinds(_ set: Set<ModuleKind>) -> J {
  .arr(ModuleKind.allCases.filter(set.contains).map { .str($0.rawValue) })
}
private func randomKinds(_ random: inout VectorRandom, percent: Int = 40) -> J {
  .arr(ModuleKind.allCases.filter { _ in random.chance(percent) }.map { .str($0.rawValue) })
}

extension VectorAreas {
  // MARK: Asking the partner

  /// `{now, slot, minutes, partner, kind?, history, server?, lastDays}` → validate, limits, replacing, counts.
  static var requests: VectorArea {
    VectorArea(name: "requests", seed: 2109) { random in
      let now = VectorTime.now
      let second = 1000
      let minute = VectorTime.minute
      let day = VectorTime.day
      var cases: [VectorCase] = []
      func record(
        _ ago: Int, slot: ModuleSlot = .porn, _ status: UnlockRequestStatus = .denied,
        weakening: Bool = false
      ) -> J {
        [
          .str(slot.rawValue), .int(now - ago), .str(status.rawValue),
          weakening ? "weakening" : "unlock",
        ]
      }
      func add(
        _ name: String, _ history: [J], minutes: Int = 15, partner: Bool = true,
        weakening: Bool = false, server: Int? = nil, lastDays: Int = 30
      ) {
        cases.append(
          VectorCase(
            name: name,
            input: .of([
              "now": .int(now), "slot": "porn", "minutes": .int(minutes), "partner": .bool(partner),
              "kind": weakening ? "weakening" : nil, "history": .arr(history),
              "server": server.map { .int(now + $0) },
              "lastDays": .int(lastDays),
            ])))
      }
      for minutes in [-5, 0, 4, 5, 10, 15, 30, 45, 60, 61] {
        add("minutes/\(minutes)", [], minutes: minutes)
      }
      add("no-partner", [], partner: false)
      add("no-partner/bad-minutes", [], minutes: 7, partner: false)
      for gap in [-1000, 0, 1000, 10 * minute - 125, 10 * minute, 10 * minute + 125] {
        for weakening in [false, true] {
          add(
            "gap/\(gap)/\(weakening ? "weakening" : "unlock")", [record(gap)], weakening: weakening)
          add(
            "gap-after-weakening/\(gap)/\(weakening ? "weakening" : "unlock")",
            [record(gap, weakening: true)], weakening: weakening)
        }
      }
      let six = { (last: Int) in
        (1...5).map { record($0 * 60 * minute, $0 == 2 ? .cancelled : .denied) } + [record(last)]
      }
      for last in [day - second, day, day + 125, 6 * 60 * minute] {
        add("window/\(last)", six(last))
        add("window/\(last)/weakening", six(last), weakening: true)
      }
      add("window/gap-later", (0...5).map { record(day - minute - $0) } + [record(minute)])
      add("window/gap-sooner", (1...5).map { record($0 * 60 * minute) } + [record(minute)])
      add("window/eight", (1...8).map { record($0 * 60 * minute) })
      for server in [-1, 5 * minute, 10 * minute, 10 * minute + 125, 3 * 60 * minute] {
        for weakening in [false, true] {
          add(
            "server/\(server)/\(weakening ? "weakening" : "unlock")", [], weakening: weakening,
            server: server)
          add(
            "server-window/\(server)/\(weakening ? "weakening" : "unlock")", six(20 * 60 * minute),
            weakening: weakening, server: server)
        }
      }
      for ago in [0, 30 * minute - 125, 30 * minute, 30 * minute + 125] {
        for status in UnlockRequestStatus.allCases {
          add("expiry/\(ago)/\(status.rawValue)", [record(ago, status)])
        }
      }
      cases += numbered("random", 200) { _ in
        let history = (0..<random.int(0...9)).map { _ in
          record(
            random.chance(50)
              ? random.int(-5...90) * minute + random.int(0...2) * 125
              : random.int(0...48 * 60) * minute,
            slot: random.pick([.porn, .porn, .social, .custom3]),
            random.pick(UnlockRequestStatus.allCases),
            weakening: random.chance(25))
        }
        return .of([
          "now": .int(now), "slot": "porn", "minutes": .int(random.pick([5, 15, 30, 60, 60, 20])),
          "partner": .bool(random.chance(95)), "kind": random.chance(25) ? "weakening" : nil,
          "history": .arr(history),
          "server": random.chance(50) ? .int(now + random.int(-10...1500) * minute) : nil,
          "lastDays": .int(random.pick([1, 2, 7, 30])),
        ])
      }
      return cases
    } answer: { input in
      let now = input.date("now")
      let history = input.arr("history").map(\.asRecord)
      let kind = input["kind"].map { PartnerRequestKind(rawValue: $0.asStr)! } ?? .unlock
      let slot = input.req("slot").asSlot
      func limit(_ limit: UnlockRequestLimit) -> J {
        switch limit {
        case .tooSoon(let at): ["is": "tooSoon", "at": at.json]
        case .dailyLimit(let at): ["is": "dailyLimit", "at": at.json]
        }
      }
      let new = UnlockRequestRecord(
        slot: slot, requestedMinutes: input.int("minutes"), sentAt: now, kind: kind)
      let replaced = UnlockRequestPolicy.replacing(history, with: new, now: now)
      func places(_ flags: [Bool]) -> J? {
        let found = flags.indices.filter { flags[$0] }
        return found.isEmpty ? nil : .arr(found.map(J.int))
      }
      let counts = UnlockRequestPolicy.counts(history, lastDays: input.int("lastDays"), now: now)
      return .of([
        "check": .attempt {
          try UnlockRequestPolicy.validate(
            slot: slot, minutes: input.int("minutes"), hasPartner: input.bool("partner"),
            history: history, now: now,
            calendar: TS.cal, kind: kind)
          return "ok"
        },
        "limit": UnlockRequestPolicy.limit(history: history, now: now, kind: kind).map(limit),
        "serverLimit": input["server"].map {
          limit(
            UnlockRequestPolicy.limit(
              history: history, now: now, serverRetryAt: $0.asDate, kind: kind))
        },
        // Places in the history: seen as expired now, and withdrawn by the new request.
        "expired": places(
          history.map { $0.status != .expired && $0.effectiveStatus(at: now) == .expired }),
        "withdrawn": places(
          zip(history, replaced).map { $0.status != $1.status && $1.status == .cancelled }),
        "added": .bool(replaced.count == history.count + 1 && replaced.last == new),
        "counts": .obj(
          Dictionary(
            uniqueKeysWithValues: counts.map {
              (
                $0.key.rawValue,
                [.int($0.value.requests), .int($0.value.approvals), .int($0.value.denials)]
              )
            })),
      ])
    }
  }

  /// `{slot, minutes, sent, expires?, status, granted?, responded?, applied?, servers?, at: […]}` → phases.
  static var phase: VectorArea {
    VectorArea(name: "phase", seed: 2110) { random in
      let sent = VectorTime.now
      let minute = VectorTime.minute
      var cases: [VectorCase] = []
      let moments = [
        -1000, 0, 5 * minute, 10 * minute, 10 * minute + 125, 12 * minute, 16 * minute,
        30 * minute - 125, 30 * minute, 75 * minute,
      ]
      for status in UnlockRequestStatus.allCases {
        for granted in (status == .approved ? [nil, 5, 7, 60] : [nil, 5]) as [Int?] {
          for responded in [nil, 2 * minute] as [Int?] {
            for applied in [nil, 3 * minute] as [Int?] {
              for expires in (status == .pending ? [nil, 16 * minute] : [nil]) as [Int?] {
                let name = [granted, responded, applied, expires].map {
                  $0.map { String($0) } ?? "-"
                }.joined(separator: "/")
                cases.append(
                  VectorCase(
                    name: "\(status.rawValue)/\(name)",
                    input: .of([
                      "slot": "porn", "minutes": 15, "sent": .int(sent),
                      "expires": expires.map { .int(sent + $0) },
                      "status": .str(status.rawValue), "granted": granted.map(J.int),
                      "responded": responded.map { .int(sent + $0) },
                      "applied": applied.map { .int(sent + $0) },
                      "at": .arr(moments.map { .int(sent + $0) }),
                    ])))
              }
            }
          }
        }
      }
      cases += numbered("random", 200) { _ in
        func server() -> J {
          .of([
            "status": .str(random.pick(UnlockRequestStatus.allCases).rawValue),
            "granted": random.chance(50) ? .int(random.pick([5, 15, 30, 60])) : nil,
            "responded": random.chance(70) ? .int(sent + random.int(0...30) * minute) : nil,
            "other": random.chance(15) ? true : nil,
          ])
        }
        return .of([
          "slot": .str(random.pick(VectorModules.slots).rawValue),
          "minutes": .int(random.pick([5, 15, 30, 60])),
          "sent": .int(sent), "status": "pending",
          "servers": .arr((0..<random.int(1...3)).map { _ in server() }),
          "applied": random.chance(50) ? .int(sent + random.int(0...45) * minute) : nil,
          "serversAfter": random.chance(30) ? .arr([server()]) : nil,
          "at": .arr((0..<4).map { _ in .int(sent + random.int(0...100) * minute) }),
        ])
      }
      return cases
    } answer: { input in
      func make(_ fields: J, id: Int) -> OutgoingUnlockRequest {
        OutgoingUnlockRequest(
          id: vectorUser(id), slot: input.req("slot").asSlot,
          requestedMinutes: input.int("minutes"), reason: nil,
          sentAt: input.date("sent"), expiresAt: input["expires"]?.asDate,
          status: UnlockRequestStatus(rawValue: fields.str("status"))!,
          grantedMinutes: fields["granted"]?.asInt,
          respondedAt: fields["responded"]?.asDate)
      }
      var request = make(input, id: 1)
      for server in input["servers"]?.asArr ?? [] {
        request.update(from: make(server, id: server.flag("other") ? 2 : 1))
      }
      var applied: J?
      if let at = input["applied"]?.asDate {
        applied = .attempt {
          guard var grant = request.pendingGrant else { return "nothing" }
          try grant.apply(at: at)
          try request.recordApplied(grant)
          return "ok"
        }
      }
      for server in input["serversAfter"]?.asArr ?? [] { request.update(from: make(server, id: 1)) }
      return .of([
        "applied": applied, "expires": request.expiresAt.json,
        "minutes": .int(request.approvedMinutes),
        "status": .str(request.status.rawValue),
        "phases": .steps(input.arr("at").map { J(request.phase(at: $0.asDate)) }),
      ])
    }
  }

  // MARK: Streaks

  /// `{usage}` → the day's outcome; or `{zone, firstWeekday, open, length, baseline, days, …}` → the history.
  static var streaks: VectorArea {
    VectorArea(name: "streaks", seed: 2111) { random in
      var cases: [VectorCase] = []
      let counters: [(String, [String: J])] = [
        ("clean", [:]), ("off", ["on": false]), ("off-revoked", ["on": false, "revoked": true]),
        ("revoked", ["revoked": true]),
        ("cap", ["capReached": true]), ("extended", ["extensions": 1]), ("bypass", ["bypasses": 1]),
        ("nudged", ["nudgeOpens": 1]),
        ("committed", ["commitOpens": 1]), ("helped", ["approved": 1]),
        ("helped-and-bypass", ["approved": 1, "bypasses": 1]),
        ("helped-and-extended", ["approved": 1, "extensions": 1]),
        ("helped-and-cap", ["approved": 2, "capReached": true]),
      ]
      for level in VectorModules.levels {
        for (name, extra) in counters {
          cases.append(
            VectorCase(
              name: "outcome/\(level.rawValue)/\(name)",
              input: [
                "usage": .obj(
                  ["day": "2026-12-03", "strictest": .str(level.rawValue)].merging(extra) { $1 })
              ]))
        }
      }
      cases += numbered("history", 200) { index in
        let (zone, at) = VectorTime.moment(&random)
        let calendar = TS.calendar(zone)
        let open = LocalDay(J.int(at).asDate, calendar: calendar)
        let length =
          index < 60 ? random.pick([0, 1, 7, 13]) : random.pick([8, 14, 14, 21, 21, 90])
        let bad = random.pick([5, 15, 40])
        var days: [J] = []
        for back in 0..<(length + random.pick([0, 4, 30]))
        where random.chance(index % 3 == 0 ? 95 : 35) {
          let outcome: DayOutcome =
            random.chance(bad) ? .broken : random.pick([.clean, .clean, .assisted, .frozen])
          let detail: J? =
            random.chance(40)
            ? .of([
              "extensions": random.chance(50) ? .int(random.int(1...4)) : nil,
              "approved": random.chance(50) ? .int(random.int(1...3)) : nil,
              "off": random.chance(30) ? true : nil,
            ]) : nil
          let day = open.adding(days: -back, in: calendar).json
          days.insert(
            .arr([day, .str(outcome.rawValue)] + (detail.map { [$0] } ?? [])),
            at: random.chance(70) ? 0 : random.int(0...days.count))
          if random.chance(6) {
            days.append([day, .str(random.pick(DayOutcome.allCases).rawValue), ["extensions": 1]])
          }
        }
        let requests = (0..<random.int(0...5)).map { _ in
          J.arr([
            .str(random.pick(["porn", "social"])),
            .int(at - random.int(0...40 * 24) * VectorTime.hour),
            .str(random.pick(UnlockRequestStatus.allCases).rawValue), "unlock",
          ])
        }
        let current = random.int(0...9)
        return [
          "now": .int(at), "zone": .str(zone), "firstWeekday": .int(random.pick([1, 2, 2, 7])),
          "open": open.json, "length": .int(length),
          "baseline": ["current": .int(current), "best": .int(current + random.int(0...20))],
          "days": .arr(days),
          "requests": .arr(requests), "today": .int(random.int(0...3)),
        ]
      }
      return cases
    } answer: { input in
      if let usage = input["usage"]?.asUsage {
        let closed = StreakDay(closing: usage)
        return ["closed": J(closed), "counts": .bool(closed.outcome.countsTowardStreak)]
      }
      var calendar = input.calendar
      calendar.firstWeekday = input.int("firstWeekday")
      let open = input.day("open")
      let length = input.int("length")
      let baseline = input.req("baseline").asSummary
      let records = input.arr("days").map(\.asStreakDay)
      let history = StreakHistoryBuilder.build(
        records: records, baseline: baseline, openDay: open, calendar: calendar, length: length)
      // One letter per day; a day with more to tell is written out after it.
      func letters(_ cells: [HistoryDay?]) -> String {
        cells.map { cell -> String in
          guard let cell else { return "_" }
          let letter =
            switch cell.state {
            case .clean: "c"
            case .assisted: "a"
            case .broken: "b"
            case .off: "o"
            case .noRecord: "."
            }
          let more = cell.extensions + cell.approvedUnlocks > 0 || cell.protectionWasOff
          return more
            ? "\(letter)(\(cell.extensions),\(cell.approvedUnlocks)\(cell.protectionWasOff ? ",off" : ""))"
            : letter
        }.joined()
      }
      let trimmed = StreakHistoryBuilder.trim(
        records, baseline: baseline, openDay: open, calendar: calendar, length: length)
      let tally = HistoryTally(history.days)
      func ends(_ days: [StreakDay]) -> J {
        .arr([.int(days.count)] + [days.first, days.last].compactMap { $0?.day.json })
      }
      func counts(_ days: Int) -> J {
        let counts = StreakHistoryBuilder.counts(
          lastDays: days, slot: .porn, records: records, todayExtensions: input.int("today"),
          unlockHistory: input.arr("requests").map(\.asRecord), openDay: open,
          now: input.date("now"), calendar: calendar)
        return [
          .int(counts.requests), .int(counts.approvals), .int(counts.denials),
          .int(counts.extensions),
        ]
      }
      return .of([
        "summary": J(StreakCalculator.summary(of: records)), "withBaseline": J(history.summary),
        "weeks": .arr(history.weeks.map { [$0.start.json, .str(letters($0.cells))] }),
        "shownWeeks": .int(history.shownWeeks.count), "empty": .bool(history.isEmpty),
        "tally": [
          .int(tally.clean), .int(tally.assisted), .int(tally.broken), .int(tally.off),
          .int(tally.noRecord),
        ],
        "firstDay": StreakHistoryBuilder.firstDay(
          openDay: open, calendar: calendar, length: length)?.json,
        "windowStart": StreakHistoryBuilder.windowStart(
          openDay: open, calendar: calendar, length: length)?.json,
        "kept": ends(trimmed.kept), "keptBaseline": J(trimmed.baseline),
        "last5": ends(StreakCalculator.history(records, last: 5)),
        "counts7": counts(7), "counts30": counts(30),
        "asOf": StreakCountSnapshot.asOfDay(closed: records, openDay: open, calendar: calendar)
          .json,
      ])
    }
  }

  // MARK: Squads

  /// `{now, zone, answered, mood?}` → the phone's week, the server's week (always Zurich) and the reminders.
  static var squadWeek: VectorArea {
    VectorArea(name: "squad-week", seed: 2112) { random in
      var cases: [VectorCase] = []
      let hour = VectorTime.hour
      // Around Monday 00:00 in Zurich, also in the two weeks the clocks change there.
      let mondays = [
        VectorTime.utc(2026, 12, 6, 23), VectorTime.utc(2026, 10, 25, 23),
        VectorTime.utc(2027, 3, 28, 22),
      ]
      for monday in mondays {
        for zone in ["Europe/Zurich", "Pacific/Honolulu", "Pacific/Kiritimati", "America/New_York"]
        {
          for offset in [-48, -24, -13, -11, -6, -1, 0, 1, 11, 13, 23, 24] {
            cases.append(
              VectorCase(
                name: "monday/\(monday / 1000)/\(zone)/\(offset)",
                input: [
                  "now": .int(monday + offset * hour - (offset == 0 ? 125 : 0)), "zone": .str(zone),
                  "answered": [],
                ]))
          }
        }
      }
      cases += numbered("random", 200) { _ in
        let (zone, at) = VectorTime.moment(&random)
        let week = SquadWeek.start(containing: J.int(at).asDate, in: TimeZone(identifier: zone)!)
        let answered = [-7, 0, 7, 14, 21].filter { _ in random.chance(40) }.map {
          week.adding(days: $0).json
        }
        return ["now": .int(at), "zone": .str(zone), "answered": .arr(answered)]
      }
      return cases
    } answer: { input in
      let now = input.date("now")
      let zone = input.zone
      let week = SquadWeek.start(containing: now, in: zone)
      let answered = Set(input.arr("answered").map(\.asDay))
      return [
        "today": SquadWeek.localDay(now, in: zone).json, "week": week.json,
        "server": SquadWeek.serverWeekStart(at: now).json,
        "accepted": .arr(SquadWeek.serverAcceptedWeekStarts(at: now).sorted().map(\.json)),
        "ok": .arr(
          [-14, -7, -1, 0, 7].map {
            .bool(SquadWeek.isAcceptedByServer(week.adding(days: $0), at: now))
          }),
        "reminders": .arr(
          SquadRules.reminderDays(answeredWeeks: answered, now: now, timeZone: zone).map(\.json)),
        "canChange": .arr(
          [week, SquadWeek.previous(week)].map {
            .bool(SquadRules.canChangeAnswer(answeredWeek: $0, now: now, timeZone: zone))
          }),
        "resend": .arr(
          [
            (week, nil), (week, week), (SquadWeek.previous(week), nil), (nil, nil),
            (week, SquadWeek.previous(week)),
          ].map {
            .bool(
              SquadRules.shouldResendAfterOptIn(
                localAnswerWeek: $0.0, alreadyResentWeek: $0.1, now: now, timeZone: zone))
          }),
        "oldestKept": SquadRules.oldestRetainedWeek(currentWeek: week).json,
      ]
    }
  }

  /// `{ask: …}` → one rule about members, invites, cheers or what is shown; `{day, plus}` → plain day arithmetic.
  static var squadRules: VectorArea {
    VectorArea(name: "squad-rules", seed: 2113) { random in
      var cases: [VectorCase] = []
      let now = VectorTime.now
      func add(_ name: String, _ input: J) { cases.append(VectorCase(name: name, input: input)) }
      for (day, plus) in [
        ("2026-12-31", 1), ("2028-02-28", 1), ("2027-02-28", 1), ("2100-02-28", 1),
        ("2000-02-28", 1), ("2026-03-01", -1), ("2026-02-29", 0),
        ("2026-04-31", 0), ("2026-13-01", 0), ("2026-00-10", 0), ("2026-01-00", 7),
        ("1970-01-01", -1), ("1969-12-31", 0), ("2026-12-07", -7),
        ("2026-12-13", 365), ("2400-02-29", 146_097),
      ] { add("day/\(day)/\(plus)", ["ask": "day", "day": .str(day), "plus": .int(plus)]) }
      for count in 0...9 { add("phase/\(count)", ["ask": "phase", "members": .int(count)]) }
      for members in [1, 4, 5, 6, 7, 8] {
        for open in 0...3 {
          let invites =
            (0..<open).map { J.of(["expires": .int(now + 125 * ($0 + 1))]) } + [
              ["expires": .int(now)], ["expires": .int(now + 1000), "used": .int(now)],
            ]
          add(
            "invite/\(members)/\(open)",
            ["ask": "invite", "members": .int(members), "now": .int(now), "invites": .arr(invites)])
        }
      }
      for days in [0, 29, 30, 31, -1] {
        add(
          "rejoin/\(days)",
          [
            "ask": "rejoin", "removed": "2026-12-03",
            "today": LocalDay(year: 2026, month: 12, day: 3).adding(days: days).json,
          ])
      }
      for index in 1...70 {
        let users = (1...random.int(1...6)).map { $0 }
        let owner = random.chance(90) ? random.pick(users) : 0
        let members = users.map { user -> J in
          [
            "user": .int(user), "owner": .bool(user == owner),
            "joined": .int(now - random.int(0...3) * 1000),
          ]
        }
        add(
          "leave/\(index)",
          [
            "ask": "leave", "members": .arr(members), "actor": .int(random.int(1...7)),
            "target": .int(random.int(1...7)),
          ])
      }
      for index in 1...70 {
        let cheers = (0..<random.pick([0, 2, 18, 19, 20, 21])).map { _ -> J in
          [
            .int(random.int(1...5)), .int(random.int(1...5)),
            random.chance(92) ? "2026-12-03" : "2026-12-02",
          ]
        }
        add(
          "cheer/\(index)",
          [
            "ask": "cheer", "from": .int(random.int(1...6)), "to": .int(random.int(1...6)),
            "members": [1, 2, 3, 4, 5], "cheers": .arr(cheers), "today": "2026-12-03",
          ])
      }
      for (name, actor, target) in [
        ("self", 1, 1), ("member", 1, 2), ("by-member", 2, 1), ("stranger", 1, 3),
      ] {
        add(
          "remove/\(name)",
          [
            "ask": "leave", "actor": .int(actor), "target": .int(target),
            "members": [
              ["user": 1, "owner": true, "joined": .int(now)],
              ["user": 2, "owner": false, "joined": .int(now)],
            ],
          ])
      }
      // The whole squad's limit, with the pair itself still free.
      for count in [19, 20] {
        let cheers = (0..<count).map { _ -> J in [3, 4, "2026-12-03"] }
        add(
          "cheer/limit/\(count)",
          [
            "ask": "cheer", "from": 1, "to": 2, "members": [1, 2, 3, 4, 5], "cheers": .arr(cheers),
            "today": "2026-12-03",
          ])
      }
      for isIn in [true, false] { add("join/\(isIn)", ["ask": "join", "inSquad": .bool(isIn)]) }
      for answer in SquadCheckInAnswer.allCases {
        for share in [true, false] {
          for pushed in [true, false] {
            add(
              "mood/\(answer.rawValue)/\(share)/\(pushed)",
              [
                "ask": "mood", "answer": .str(answer.rawValue), "shares": .bool(share),
                "pushed": .bool(pushed),
              ])
          }
        }
      }
      for days in [-1, 0, 7, 8] {
        for (shares, active) in [(true, true), (false, true), (true, false)] {
          add(
            "overall/\(days)/\(shares)/\(active)",
            [
              "ask": "overall", "shares": .bool(shares), "active": .bool(active),
              "asOf": LocalDay(year: 2026, month: 12, day: 10).adding(days: -days).json,
              "today": "2026-12-10", "streaks": [[3, 9], [5, 5], [0, 12]],
            ])
        }
      }
      add(
        "overall/none",
        ["ask": "overall", "shares": true, "active": true, "today": "2026-12-10", "streaks": []])
      add(
        "overall/broken",
        [
          "ask": "overall", "shares": true, "active": true, "asOf": "2026-12-10",
          "today": "2026-12-10", "streaks": [[7, 2]],
        ])
      return cases
    } answer: { input in
      switch input.str("ask") {
      case "day":
        let day = input.day("day")
        return [
          "number": .int(day.dayNumber), "valid": .bool(day.isValidDate),
          "moved": day.adding(days: input.int("plus")).json,
          "weekday": .int(day.isoWeekday), "week": day.isoWeekStart.json,
          "isStart": .bool(SquadWeek.isWeekStart(day)),
        ]
      case "phase":
        let count = input.int("members")
        return [
          "phase": .str(SquadRules.phase(memberCount: count).rawValue),
          "needed": .int(SquadRules.membersNeededToActivate(memberCount: count)),
        ]
      case "invite":
        let invites = input.arr("invites").map {
          SquadInviteStatus(expiresAt: $0.date("expires"), usedAt: $0["used"]?.asDate)
        }
        return [
          "check": .attempt {
            try SquadRules.canCreateInvite(
              memberCount: input.int("members"), invites: invites, now: input.date("now"))
            return "ok"
          },
          "expires": SquadRules.inviteExpiry(createdAt: input.date("now")).json,
        ]
      case "rejoin":
        return .bool(
          SquadRules.isRejoinBarred(removedOn: input.day("removed"), today: input.day("today")))
      case "join":
        let isIn = input.bool("inSquad")
        return .arr([
          .attempt {
            try SquadRules.canStartJoin(isInSquad: isIn)
            return "ok"
          },
          .attempt {
            try SquadRules.canCreateSquad(isInSquad: isIn)
            return "ok"
          },
        ])
      case "leave":
        let members = input.arr("members").map {
          SquadMember(
            userID: vectorUser($0.int("user")), role: $0.bool("owner") ? .owner : .member,
            joinedAt: $0.date("joined"),
            joinedWeek: LocalDay(year: 2026, month: 11, day: 30))
        }
        let next = SquadRules.ownerAfterLeave(of: members, leaving: vectorUser(input.int("actor")))
        return .of([
          "next": next.map { .str($0.uuidString.lowercased()) },
          "remove": .attempt {
            try SquadRules.canRemove(
              vectorUser(input.int("target")), by: vectorUser(input.int("actor")), in: members)
            return "ok"
          },
        ])
      case "cheer":
        let sent = input.arr("cheers").map {
          SquadCheerRecord(
            from: vectorUser($0.asArr[0].asInt), to: vectorUser($0.asArr[1].asInt),
            day: $0.asArr[2].asDay)
        }
        return .attempt {
          try SquadRules.canCheer(
            from: vectorUser(input.int("from")), to: vectorUser(input.int("to")),
            members: Set(input.arr("members").map { vectorUser($0.asInt) }),
            sentToday: sent, today: input.day("today"))
          return "ok"
        }
      case "mood":
        let shares = input.bool("shares")
        let stored = SquadRules.storedMood(
          for: SquadCheckInAnswer(rawValue: input.str("answer"))!, sharesAnswer: shares)
        let week = LocalDay(year: 2026, month: 12, day: 7)
        let checkIn = { (days: Int) in
          SquadWeekCheckIn(
            weekStart: week.adding(days: days), mood: stored, roughPushed: input.bool("pushed"))
        }
        func name(_ mood: SquadWeekMood?) -> J { mood.map { .str($0.rawValue) } ?? .null }
        let pairs = [(true, true), (true, false), (false, true), (false, false)]
        return [
          "stored": name(stored),
          "push": .bool(SquadRules.roughSignalDue(checkIn(0), sharesAnswer: shares)),
          "visible": .arr(
            pairs.map {
              name(SquadRules.visibleMood(stored, isMe: $0.0, viewerAnsweredThisWeek: $0.1))
            }),
          "encourage": .arr(
            pairs.map {
              .bool(
                SquadRules.showsNeedsEncouragement(
                  sharedMood: stored, sharesAnswer: shares, isMe: $0.0, viewerAnsweredThisWeek: $0.1
                ))
            }),
          "optOut": .arr(
            SquadRules.applyOptOut([0, -7, -14, 7].map(checkIn), currentWeek: week).map {
              name($0.mood)
            }),
        ]
      default:
        let overall = SquadRules.overallStreak(
          of: input.arr("streaks").map {
            StreakSummary(current: $0.asArr[0].asInt, best: $0.asArr[1].asInt)
          })
        return .of([
          "overall": J(overall),
          "shown": SquadRules.displayedOverall(
            current: overall.current, asOf: input["asOf"]?.asDay,
            sharesStreak: input.bool("shares"),
            phase: input.bool("active") ? .active : .forming, today: input.day("today")
          ).map(J.int),
        ])
      }
    }
  }

  /// `{streak, best, last?, ops: [[op, week, …]]}`; op `week` lists when each member joined (weeks from that week)
  /// and who checked in → the squad streak after every step.
  static var squadStreak: VectorArea {
    VectorArea(name: "squad-streak", seed: 2114) { random in
      let week = LocalDay(year: 2026, month: 10, day: 5)
      func at(_ weeks: Int, _ extra: Int = 0) -> J { week.adding(days: weeks * 7 + extra).json }
      var cases: [VectorCase] = []
      func add(_ name: String, _ streak: Int, _ best: Int, last: J? = nil, _ ops: [J]) {
        cases.append(
          VectorCase(
            name: name,
            input: .of(["streak": .int(streak), "best": .int(best), "last": last, "ops": .arr(ops)])
          ))
      }
      add(
        "grows", 0, 0,
        [
          ["complete", at(0)], ["complete", at(1)], ["complete", at(1)], ["complete", at(0)],
          ["complete", at(3)], ["complete", at(4)],
        ])
      add(
        "not-monday", 2, 5, last: at(0),
        [["complete", at(1, 1)], ["complete", "2026-02-30"], ["complete", at(1)]])
      add("limits", 9999, -3, last: at(0), [["complete", at(1)], ["complete", at(5)]])
      add("below", -4, 2, [["complete", at(0)]])
      add(
        "forming", 4, 6, last: at(0),
        [["resume", at(6)], ["complete", at(6)], ["resume", at(7)], ["resume", at(9)]])
      add("forming-none", 0, 6, last: at(0), [["resume", at(6)], ["complete", at(6)]])
      add("forming-never", 3, 3, [["resume", at(6)]])
      cases += numbered("random", 200) { _ in
        let users = Array(1...random.int(2...6))
        var current = 0
        let ops = (0..<random.int(3...9)).map { _ -> J in
          current += random.pick([0, 1, 1, 1, 1, 2, 3])
          switch random.int(1...10) {
          case 1: return ["resume", at(current)]
          case 2: return ["complete", at(current, random.pick([0, 0, 1, -1]))]
          default:
            let members = users.map { _ in J.int(random.pick([-3, -3, -1, 0, 1])) }
            return [
              "week", at(current), .arr(members),
              .arr(users.filter { _ in random.chance(88) }.map(J.int)),
            ]
          }
        }
        let streak = random.int(0...5)
        return .of([
          "streak": .int(streak), "best": .int(streak + random.int(0...3)),
          "last": random.chance(50) ? at(random.int(-2...0)) : nil, "ops": .arr(ops),
        ])
      }
      return cases
    } answer: { input in
      var streak = SquadStreak(
        streakWeeks: input.int("streak"), bestStreakWeeks: input.int("best"),
        lastCompleteWeek: input["last"]?.asDay)
      return .steps(
        input.arr("ops").map { op in
          let week = op.asArr[1].asDay
          var fields: [String: J] = [:]
          switch op.asArr[0].asStr {
          case "complete": fields["new"] = streak.recordComplete(week: week).map(J.int)
          case "resume": streak.resumeAfterForming(currentWeek: week)
          default:
            let members = op.asArr[2].asArr.enumerated().map { index, weeks in
              SquadMember(
                userID: vectorUser(index + 1), role: .member, joinedAt: TS.now,
                joinedWeek: week.adding(days: 7 * weeks.asInt))
            }
            let checkedIn = Set(op.asArr[3].asArr.map { vectorUser($0.asInt) })
            fields["required"] = .int(
              SquadStreakRules.requiredMembers(for: week, members: members).count)
            fields["complete"] = .bool(
              SquadStreakRules.isComplete(week: week, members: members, checkedIn: checkedIn))
            fields["new"] = SquadStreakRules.evaluate(
              &streak, week: week, members: members, checkedIn: checkedIn
            ).map(J.int)
          }
          fields["weeks"] = .int(streak.streakWeeks)
          fields["best"] = .int(streak.bestStreakWeeks)
          fields["last"] = streak.lastCompleteWeek?.json
          fields["shown"] = .arr(
            [0, 1, 2].map {
              streak.displayed(currentWeek: week.adding(days: 7 * $0), phase: .active).map(J.int)
                ?? .null
            })
          return .obj(fields)
        })
    }
  }

  // MARK: Codes, payloads, consent, helplines

  /// `{text}` → the invite code in it.
  static var invite: VectorArea {
    VectorArea(name: "invite", seed: 2115) { random in
      let texts = [
        "", " ", "k7p2-xq9m", " K7P2XQ9M\n", "K7P2 XQ9M", "k-7-p-2-x-q-9-m", "K7P2", "K7P2X",
        "K7P2-XQ9M-", "-K7P2-XQ9M", "K7P2--XQ9M",
        "Be my partner on Loggout. My code: K7P2-XQ9M (24 hours)", "Code:K7P2-XQ9M.",
        "code K7P2XQ9M please", "K7P2-XQ9M K8P2-XQ9M",
        "https://example.org/i/K7P2XQ9M", "https://example.org/i/k7p2-xq9m?x=1",
        "example.org/I/k7p2xq9m/", "https://example.org/x/K7P2XQ9M",
        "/i/K7P2XQ9", "/i/K7P2XQ9MA then K8P2-XQ9M", "/i/K7P2XQ9M or K8P2-XQ9M", "I K7P2XQ9M",
        "/i//K7P2XQ9M", "i", "/i/", "i/K7P2XQ0M", "K7P2-XQ0M", "K7P2-XQ9MA",
        "AK7P2-XQ9M", "K7P2-XQ9M-AB", "K7P2_XQ9M", "(K7P2-XQ9M)", "K7P2\u{2013}XQ9M",
        "K7P2\u{00A0}XQ9M", "K7P2\u{200B}XQ9M", "\u{FEFF}K7P2XQ9M",
        "Mein Code f\u{FC}r dich: k7p2-xq9m", "\u{DF}\u{DF}\u{DF}\u{DF}", "stra\u{DF}e",
        "\u{E9}K7P2-XQ9M", "K7P2-XQ9M\u{E9}", "\u{131}/K7P2XQ9M", "\u{1F511}K7P2-XQ9M\u{1F511}",
        "01OIL01OIL", "ILOVEYOU", "https://example.org/i/ K7P2XQ9M",
        "\u{FC}QKAM-732W\u{FC} 2K79-AQKY", "k2ex-pem3- 89cc-zwvh", "WJFQ-WRQJ5CU\u{FC}YHQW-6QVT",
        "ABCDEFGHJKMNPQRSTUVWXYZ23456789", "/i/K7P2XQ9M#i/K8P2XQ9M",
        "K7P2-XQ9M?", "\tk7p2xq9m\r\n", "\u{661}/i/K7P2XQ9M", "\u{FF2B}7P2XQ9M", "K7P2XQ9M!",
      ]
      let alphabet = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
      let words = [
        "my code", "is", "/i/", "https://example.org/i/", "-", " ", "\n", "\u{2013}", "I", "0",
        "for", "code:", "(", ")", "ok", "\u{FC}", ".",
      ]
      return numbered("text", texts.count) { ["text": .str(texts[$0])] }
        + numbered("random", 200) { _ in
          func code(_ length: Int) -> String {
            String((0..<length).map { _ in random.pick(alphabet) })
          }
          var text = ""
          for _ in 0..<random.int(1...5) {
            switch random.int(1...5) {
            case 1: text += code(8)
            case 2: text += code(4) + "-" + code(4)
            case 3: text += code(random.int(1...9))
            default: text += random.pick(words) + (random.chance(50) ? " " : "")
            }
          }
          return ["text": .str(random.chance(40) ? text.lowercased() : text)]
        }
    } answer: { input in
      [
        "extract": .str(VectorInviteCode.extract(input.str("text"))),
        "typed": .str(VectorInviteCode.normalise(input.str("text"))),
      ]
    }
  }

  /// `{make, …}` → the exact JSON that is sent, or the refusal. Android adds `"platform":"android"` to a heartbeat.
  static var payloads: VectorArea {
    VectorArea(name: "payloads", seed: 2116) { random in
      let now = VectorTime.now
      var cases: [VectorCase] = []
      func add(_ name: String, _ input: J) { cases.append(VectorCase(name: name, input: input)) }
      func beat(_ change: [String: J]) -> J {
        .obj(
          [
            "make": "heartbeat", "at": .int(now), "auth": "approved", "expected": 3, "applied": 3,
            "enabled": [1, 2, 0], "version": "1.0 (5)",
          ].merging(change) { $1 })
      }
      add("heartbeat/plain", beat([:]))
      for auth in WireAuthStatus.allCases {
        add("heartbeat/\(auth.rawValue)", beat(["auth": .str(auth.rawValue)]))
      }
      for state in WireWebBlockerState.allCases {
        add("heartbeat/web-\(state.rawValue)", beat(["web": .str(state.rawValue)]))
      }
      for (shields, enabled) in [(0, 0), (1000, 50), (1001, 0), (0, 51), (-1, 0), (0, -1)] {
        add(
          "heartbeat/counts/\(shields)/\(enabled)",
          beat([
            "expected": .int(shields), "applied": .int(shields),
            "enabled": [.int(enabled), 0, .int(enabled)],
          ]))
      }
      let versions = [
        "1", "1.2.3.4", "1.2.3.4.5", "", "1.", ".1", "12345", "1234", "1.0 (5", "1.0 ()",
        "1.0 (123456789)", "1.0 (12345678)", "1.0  (5)", "1.0 (5) ", "1.0 (5)x", "v1", "1.0-beta",
        "1.0\n", " 1.0", "1.0 5", "1.\u{661}", "1.0 ((5))", "1.0 ", "1..0",
      ]
      for (index, version) in versions.enumerated() {
        add("heartbeat/version/\(index + 1)", beat(["version": .str(version)]))
      }
      for (index, at) in [
        0, 125, 875, 999, 1000, -125, -1000, 253_402_300_799_000,
        VectorTime.utc(2028, 2, 29, 23, 59) + 59_999,
      ].enumerated() {
        add("heartbeat/time/\(index + 1)", beat(["at": .int(at)]))
      }
      for slot in VectorModules.slots {
        for level in VectorModules.levels {
          add(
            "unlock/\(slot.rawValue)/\(level.rawValue)",
            [
              "make": "unlock", "slot": .str(slot.rawValue), "level": .str(level.rawValue),
              "minutes": 15,
            ])
          add(
            "state/\(slot.rawValue)/\(level.rawValue)",
            [
              "make": "state", "at": .int(now),
              "modules": [
                J(
                  VectorModules.make(
                    slot, level,
                    lock: VectorModules.lock(
                      now - 2 * VectorTime.day, now + (level == .lockdown ? 90_000_125 : 0))))
              ],
            ])
        }
      }
      for minutes in [0, 5, 7, 30, 60, 90] {
        for reason in UnlockPresetReason.allCases {
          add(
            "unlock/minutes/\(minutes)/\(reason.rawValue)",
            [
              "make": "unlock", "slot": "gaming", "level": "commit", "minutes": .int(minutes),
              "reason": .str(reason.rawValue),
            ])
        }
      }
      add(
        "state/list",
        [
          "make": "state", "at": .int(now),
          "modules": .arr(
            [.porn, .custom2, .social, .porn].enumerated().map {
              J(VectorModules.make($1, $0 == 3 ? .nudge : .commit) { $0.isEnabled = false })
            }),
        ])
      for (current, best) in [
        (0, 0), (3, 9), (9, 3), (-1, 0), (36_600, 36_600), (36_601, 36_601), (0, 36_601),
      ] {
        add(
          "streak/\(current)/\(best)",
          [
            "make": "streak", "slot": "custom_1", "current": .int(current), "best": .int(best),
            "day": "2026-12-02",
          ])
        add(
          "squad-stats/\(current)/\(best)",
          ["make": "squadStats", "current": .int(current), "best": .int(best), "day": "2026-12-02"])
      }
      add(
        "squad-stats/bad-day", ["make": "squadStats", "current": 1, "best": 1, "day": "2026-02-30"])
      for kind in TamperEventKind.allCases {
        for change in kind.isWeakening ? WeakeningReason.allCases : [.lowerLevel, .raiseAllowance] {
          for (name, levels, effective) in [
            ("plain", nil, false), ("lowered", ["lockdown", "nudge"], false),
            ("raised", ["nudge", "commit"], true), ("later", nil, true),
            ("lowered-later", ["commit", "nudge"], true),
          ] as [(String, J?, Bool)] {
            add(
              "report/\(kind.rawValue)/\(change.wireCode)/\(name)",
              .of([
                "make": "report", "kind": .str(kind.rawValue), "change": .str(change.wireCode),
                "slot": "custom_3", "levels": levels,
                "effective": effective ? .int(now + 86_400_000) : nil, "at": .int(now),
              ]))
          }
        }
      }
      for count in [0, 1, 1000, 1001] {
        add("mismatch/\(count)", ["make": "mismatch", "count": .int(count), "at": .int(now)])
      }
      add("revoked", ["make": "revoked", "at": .int(now)])
      add("web-blocker-off", ["make": "webBlockerOff", "at": .int(now)])
      for change in WeakeningReason.allCases {
        for to in [nil, .nudge, .commit, .lockdown] as [Level?] {
          add(
            "weakening/\(change.wireCode)/\(to?.rawValue ?? "-")",
            .of([
              "make": "weakening", "slot": "gambling", "level": "commit",
              "change": .str(change.wireCode), "to": to.map { .str($0.rawValue) },
              "reason": to == nil ? nil : "talking",
            ]))
        }
      }
      cases += numbered("weakened", 60) { _ in
        let from = VectorModules.random(&random, now: now, schedules: 0)
        var to = from
        for _ in 0..<2 { VectorModules.edit(&to, &random, now: now) }
        to.id = from.id
        return [
          "make": "weakened", "from": J(from), "to": J(to).changes(from: J(from)), "at": .int(now),
        ]
      }
      for answer in SquadCheckInAnswer.allCases {
        for shares in [true, false] {
          add(
            "check-in/\(answer.rawValue)/\(shares)",
            [
              "make": "checkIn", "answer": .str(answer.rawValue), "shares": .bool(shares),
              "now": .int(now), "zone": "Pacific/Kiritimati",
            ])
        }
      }
      for week in ["2026-11-30", "2026-12-07", "2026-11-23", "2026-12-01"] {
        add(
          "check-in/week/\(week)",
          ["make": "checkInWeek", "week": .str(week), "mood": "good", "now": .int(now)])
      }
      add("cheer/other", ["make": "cheer", "from": 1, "to": 10])
      add("cheer/self", ["make": "cheer", "from": 1, "to": 1])
      return cases
    } answer: { input in
      func sent(_ value: some Encodable) throws -> J {
        .str(String(decoding: try OutboundPayloadKeys.encoder().encode(value), as: UTF8.self))
      }
      func reason() -> UnlockPresetReason? {
        input["reason"].map { UnlockPresetReason(rawValue: $0.asStr)! }
      }
      func change() -> WeakeningReason { WeakeningReason(wireCode: input.str("change"))! }
      return .attempt {
        switch input.str("make") {
        case "heartbeat":
          let enabled = input.arr("enabled").map(\.asInt)
          return try sent(
            HeartbeatPayload(
              deviceID: vectorUser(11), sentAt: input.date("at"),
              authStatus: WireAuthStatus(rawValue: input.str("auth"))!,
              shieldsExpected: input.int("expected"), shieldsApplied: input.int("applied"),
              enabled: LevelCounts(nudge: enabled[0], commit: enabled[1], lockdown: enabled[2]),
              appVersion: input.str("version"),
              webBlockerState: input["web"].map { WireWebBlockerState(rawValue: $0.asStr)! }))
        case "unlock":
          return try sent(
            UnlockRequestPayload(
              slot: input.req("slot").asSlot, level: input.req("level").asLevel,
              requestedMinutes: input.int("minutes"), reason: reason()))
        case "state":
          return try sent(
            ModuleStatePayload.list(
              from: input.arr("modules").map(\.asModule), now: input.date("at")))
        case "streak":
          return try sent(
            StreakCountPayload(
              userID: vectorUser(12), slot: input.req("slot").asSlot, summary: input.asSummary,
              day: input.day("day")))
        case "squadStats":
          return try sent(SquadStatsPayload(overall: input.asSummary, day: input.day("day")))
        case "report":
          let levels = input["levels"]?.asArr.map(\.asLevel)
          return try sent(
            TamperEventPayload.weakening(
              TamperEventKind(rawValue: input.str("kind"))!, change: change(),
              slot: input.req("slot").asSlot,
              levels: levels.map { ($0[0], $0[1]) }, effectiveAt: input["effective"]?.asDate,
              at: input.date("at")))
        case "mismatch":
          return try sent(
            TamperEventPayload.selfcheckMismatch(count: input.int("count"), at: input.date("at")))
        case "revoked": return try sent(TamperEventPayload.authRevoked(at: input.date("at")))
        case "webBlockerOff":
          return try sent(TamperEventPayload.webBlockerOff(at: input.date("at")))
        case "weakening":
          return try sent(
            WeakeningRequestPayload(
              slot: input.req("slot").asSlot, level: input.req("level").asLevel, change: change(),
              levelTo: input["to"]?.asLevel, reason: reason()))
        case "weakened":
          let from = input.req("from").asModule
          let to = input.req("from").applying(input.req("to")).asModule
          let changes = ModuleEditClassifier.classify(from: from, to: to, targetsRemoved: nil)
          return .of([
            "report": try TamperEventPayload.moduleWeakened(
              from: from, to: to, classification: changes, at: input.date("at")
            ).map(sent),
            "request": .attempt {
              try sent(WeakeningRequestPayload(from: from, to: to, classification: changes))
            },
          ])
        case "checkIn":
          return try sent(
            SquadCheckInPayload(
              answer: SquadCheckInAnswer(rawValue: input.str("answer"))!,
              sharesAnswer: input.bool("shares"), now: input.date("now"), timeZone: input.zone))
        case "checkInWeek":
          return try sent(
            SquadCheckInPayload(
              week: input.day("week"), mood: SquadWeekMood(rawValue: input.str("mood")),
              now: input.date("now")))
        case "cheer":
          return try sent(
            SquadCheerPayload(to: vectorUser(input.int("to")), from: vectorUser(input.int("from"))))
        default: fatalError("unknown payload")
        }
      }
    }
  }

  /// `{ops: [[op, argument?]]}` → the consent and what it allows (asked for `shown` kinds) after every step.
  static var consent: VectorArea {
    VectorArea(name: "consent", seed: 2117) { random in
      let now = VectorTime.now
      let all: J = .arr(ModuleKind.allCases.map { .str($0.rawValue) })
      var cases: [VectorCase] = []
      func add(_ name: String, shown: J = ["porn", "social"], _ ops: [J]) {
        cases.append(VectorCase(name: name, input: ["shown": shown, "ops": .arr(ops)]))
      }
      add(
        "yes",
        [
          ["agree", ["porn", "social"]], ["bind", .int(now)], ["willSend", ["porn"]],
          ["stored", "per_module"], ["willStore"],
        ])
      add("no", [["refuse"], ["bind", .int(now)], ["onServer", ["porn"]], ["agreeAlso", all]])
      add(
        "new-kind", shown: ["porn", "gaming"],
        [["agree", ["porn"]], ["willSend", ["porn", "gaming"]], ["agreeAlso", ["gaming"]]])
      add(
        "take-back",
        [["agree", all], ["refuse"], ["agree", ["porn", "social"]], ["agree", all]])
      add(
        "old-pair", [["bind", .int(now)], ["asked"], ["askAgain"], ["agree", ["porn"]], ["gone"]])
      add("ask-unpaired", [["asked"], ["gone"], ["bind", .int(now)]])
      for gap in [0, 875, 1000, 1125, -1000, -1125] {
        add(
          "same-pair/\(gap)", [["agree", all], ["bind", .int(now)], ["bind", .int(now + gap)]])
      }
      cases += numbered("random", 200) { _ in
        let ops = (0..<random.int(3...9)).map { _ -> J in
          let name = random.pick([
            "agree", "agree", "agreeAlso", "refuse", "willSend", "willSend", "onServer", "asked",
            "askAgain", "willStore", "stored", "bind", "bind", "gone",
          ])
          switch name {
          case "agree", "agreeAlso", "willSend", "onServer":
            return [.str(name), randomKinds(&random)]
          case "bind": return ["bind", .int(now + random.pick([0, 0, 500, 1125, 60_000]))]
          case "stored": return ["stored", .str(random.pick(["per_module", "overall"]))]
          default: return [.str(name)]
          }
        }
        return ["shown": randomKinds(&random), "ops": .arr(ops)]
      }
      return cases
    } answer: { input in
      var consent = PartnerKindConsent()
      let shown = input.req("shown").asKinds
      return .steps(
        input.arr("ops").map { op in
          let argument = op.asArr.count > 1 ? op.asArr[1] : .null
          switch op.asArr[0].asStr {
          case "agree": consent.agree(to: argument.asKinds)
          case "agreeAlso": consent.agreeAlso(to: argument.asKinds)
          case "refuse": consent.refuse()
          case "willSend": consent.willSend(argument.asKinds)
          case "onServer": consent.noteOnServer(argument.asKinds)
          case "asked": consent.markAskedWhilePaired()
          case "askAgain": consent.askAgainWhilePaired()
          case "willStore": consent.willStoreView()
          case "stored": consent.didStore(PartnerView(rawValue: argument.asStr)!)
          case "bind": consent.bind(to: argument.asDate)
          case "gone": consent.pairingIsGone()
          default: fatalError("unknown op")
          }
          return .of([
            "answer": consent.answer.map { .str($0.rawValue) },
            "agreed": kinds(consent.agreedKinds), "unagreed": kinds(consent.unagreedSentKinds),
            "stored": consent.storedView.map { .str($0.rawValue) },
            "since": consent.pairedSince?.json, "view": .str(consent.view(for: shown).rawValue),
            "covers": .bool(consent.covers(shown)), "new": kinds(consent.newKinds(for: shown)),
            "earlier": kinds(consent.earlierKinds(besides: shown)),
            "asks": .bool(consent.asksExistingPair),
          ])
        })
    }
  }

  /// `{kind?}` → order of the shipped list; `{kind?, lines}` → order of another list; `{checked, now, zone}` → age.
  static var helplines: VectorArea {
    VectorArea(name: "helplines", seed: 2118) { random in
      let contexts = [nil] + ModuleKind.allCases.map(Optional.some)
      var cases = contexts.map { kind in
        VectorCase(
          name: "shipped/\(kind?.rawValue ?? "home")",
          input: .of(["kind": kind.map { .str($0.rawValue) }]))
      }
      for (name, checked) in [
        ("text", "soon"), ("short", "2026-9-01"), ("no-day", "2026-02-30"), ("month", "2026-13-01"),
        ("space", " 2026-09-01"), ("long", "2026-09-01-1"), ("digits", "2026-0\u{661}-01"),
        ("empty", ""),
      ] {
        cases.append(
          VectorCase(
            name: "checked/\(name)",
            input: ["checked": .str(checked), "now": .int(VectorTime.now), "zone": "UTC"]))
      }
      for zone in VectorTime.zones {
        let calendar = TS.calendar(zone.name)
        for (index, change) in (zone.changes.isEmpty ? [VectorTime.now] : zone.changes).enumerated()
        {
          let start = LocalDay(J.int(change).asDate, calendar: calendar)
          for days in [0, 1, 90, 91] {
            let today = start.adding(days: days, in: calendar).start(in: calendar)!.json.asInt
            for offset in [0, 12 * VectorTime.hour] {
              cases.append(
                VectorCase(
                  name: "age/\(zone.name)/\(index)/\(days)/\(offset / VectorTime.hour)",
                  input: [
                    "checked": start.json, "now": .int(today + offset), "zone": .str(zone.name),
                  ]))
            }
          }
        }
      }
      cases += numbered("random", 120) { _ in
        let (zone, at) = VectorTime.moment(&random)
        let checked = LocalDay(J.int(at).asDate, calendar: TS.calendar(zone)).adding(
          days: -random.pick([-2, 1, 30, 89, 90, 91, 200, 400]))
        return ["checked": checked.json, "now": .int(at), "zone": .str(zone)]
      }
      cases += numbered("order", 80) { _ in
        let lines = (1...random.int(1...7)).map { number -> J in
          let primary = contexts.filter { _ in random.chance(25) }.map {
            J.str($0?.rawValue ?? "home")
          }
          return [
            "id": .str("line\(number)"), "modules": randomKinds(&random, percent: 60),
            "first": .arr(primary),
          ]
        }
        return .of(["kind": random.pick(contexts).map { .str($0.rawValue) }, "lines": .arr(lines)])
      }
      return cases
    } answer: { input in
      if let checked = input["checked"]?.asStr {
        let file = HelplineFile(version: 2, checked: checked, helplines: [], emergency: nil)
        let now = input.date("now")
        return .of([
          "days": file.daysSinceChecked(now: now, calendar: input.calendar).map(J.int),
          "stale": .bool(file.isStale(now: now, calendar: input.calendar)),
        ])
      }
      let kind = input["kind"].map { ModuleKind(rawValue: $0.asStr)! }
      let file: HelplineFile
      if let lines = input["lines"]?.asArr {
        file = HelplineFile(
          version: 2, checked: "2026-12-01",
          helplines: lines.map { line in
            Helpline(
              id: line.str("id"), name: line.str("id"), purpose: LocalizedText([:]),
              modules: line.arr("modules").map { ModuleKind(rawValue: $0.asStr)! },
              primaryFor: line.arr("first").map { HelplineContext(ModuleKind(rawValue: $0.asStr)) },
              channels: [], hours: LocalizedText([:]), free: true,
              anonymous: true, languages: [])
          }, emergency: nil)
      } else {
        let url = directory.deletingLastPathComponent().appendingPathComponent(
          "apps/ios/App/Resources/helplines.json")
        file = try! HelplineFile.decode(Data(contentsOf: url))
      }
      return .arr(file.ordered(for: kind).map { .str($0.id) })
    } android: { input in
      guard let text = input["checked"]?.asStr, let checked = LocalDay(wire: text) else {
        return nil
      }
      let days = checked.days(until: LocalDay(input.date("now"), calendar: input.calendar))
      return (
        ["days": .int(days), "stale": .bool(days > HelplineFile.maxAgeDays)],
        "Swift bug: the checked day has no 00:00 here, so Swift counts one day too few."
      )
    }
  }

  // MARK: Text and constants

  /// `{text}` → is it a name for an own module, and is it long enough as a Commit reason. `{codepoints}` → which of
  /// 65 536 characters are cut off at the ends.
  static var text: VectorArea {
    VectorArea(name: "text", seed: 2119) { random in
      let samples = [
        "", " ", "a", "  a  ", "\n\t a \r\n", "\u{85}a\u{85}", "\u{200B}", "\u{200B}a\u{200B}",
        "\u{FEFF}", "\u{A0}", "\u{3000}", "\u{2028}", "\u{180E}", "\u{1F}", "\u{0}",
        "e\u{301}", "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}\u{200D}\u{1F466}",
        "\u{1F1E8}\u{1F1ED}", "\u{1F1E8}\u{1F1ED}\u{1F1E9}", "\u{1F44D}\u{1F3FD}",
        "\u{2764}\u{FE0F}", "1\u{FE0F}\u{20E3}",
        "\r\n", "a\r\nb", "\u{1100}\u{1161}\u{11A8}", "\u{AC00}\u{11A8}", "\u{E01}\u{E33}",
        "\u{915}\u{94D}\u{937}\u{93F}",
        "\u{1F3F4}\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F}", "\u{600}1",
      ]
      let pieces = [
        "a", "b", " ", "e\u{301}", "\u{1F468}\u{200D}\u{1F469}", "\u{1F1E8}\u{1F1ED}", "\r\n", "\n",
        "\u{1F44D}\u{1F3FD}", "\u{FC}", "\u{4E2D}", "\u{AC00}", "\u{200B}", "\u{85}",
      ]
      return [VectorCase(name: "cut", input: ["codepoints": 65_535])]
        + numbered("sample", samples.count * 2) { index in
          // Alone, and repeated until it crosses the limits of 15 and 24.
          let sample = samples[index / 2]
          return [
            "text": .str(index % 2 == 0 ? sample : String(repeating: sample, count: 8) + "1234567")
          ]
        }
        + (13...26).map {
          VectorCase(
            name: "length/\($0)",
            input: ["text": .str(" " + String(repeating: "x", count: $0) + " ")])
        }
        + numbered("random", 200) { _ in
          ["text": .str((0..<random.int(10...30)).map { _ in random.pick(pieces) }.joined())]
        }
    } answer: { input in
      if let last = input["codepoints"]?.asInt {
        return .arr(
          (0...last).compactMap(UnicodeScalar.init).filter {
            String(Character($0)).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
          }.map { .int(Int($0.value)) })
      }
      let text = input.str("text")
      let runtime = J.of(["day": "2026-12-03", "strictest": "commit"]).asRuntime
      let blockers = runtime.commitOpenBlockers(reason: text, now: TS.now)
      let label = J.attempt {
        try VectorModules.make(.custom1, .nudge) { $0.customLabel = text }.validate()
        return "ok"
      }
      return [
        "reason": .bool(
          !blockers.contains { if case .reasonTooShort = $0 { true } else { false } }),
        "label": label,
      ]
    }
  }

  /// Every level, code and number both apps must agree on.
  static var constants: VectorArea {
    VectorArea(name: "constants", seed: 0) { _ in
      [
        VectorCase(name: "codes", input: "codes"), VectorCase(name: "numbers", input: "numbers"),
        VectorCase(name: "defaults", input: "defaults"), VectorCase(name: "keys", input: "keys"),
      ]
    } answer: { input in
      typealias R = RuleConstants
      func codes<T: CaseIterable & RawRepresentable>(_ type: T.Type) -> J
      where T.RawValue == String { .arr(type.allCases.map(\.rawValue).sorted().map(J.str)) }
      func span(_ range: ClosedRange<Int>) -> J {
        [.int(range.lowerBound), .int(range.upperBound)]
      }
      func seconds(_ value: TimeInterval) -> J { .int(Int(value)) }
      func sorted(_ set: Set<String>) -> J { .arr(set.sorted().map(J.str)) }
      switch input.asStr {
      case "codes":
        return [
          "levels": .arr(Level.allCases.sorted().map { .str($0.rawValue) }),
          "slots": .arr(ModuleSlot.allCases.map { .str($0.rawValue) }),
          "kinds": .arr(ModuleKind.allCases.map { .str($0.rawValue) }),
          "slotKinds": .arr(ModuleSlot.allCases.map { .str($0.kind.rawValue) }),
          "slotNumbers": .arr(ModuleSlot.allCases.map { .int(WireModule($0).number) }),
          "changes": .arr(WeakeningReason.allCases.map { .str($0.wireCode) }),
          "reasons": codes(UnlockPresetReason.self),
          "requestStatus": codes(UnlockRequestStatus.self),
          "requestKinds": codes(PartnerRequestKind.self), "outcomes": codes(DayOutcome.self),
          "historyStates": codes(HistoryDayState.self), "auth": codes(WireAuthStatus.self),
          "webBlocker": codes(WireWebBlockerState.self),
          "reports": codes(TamperEventKind.self), "squadActions": codes(SquadAction.self),
          "squadMoods": codes(SquadWeekMood.self),
          "squadAnswers": codes(SquadCheckInAnswer.self), "squadPhases": codes(SquadPhase.self),
          "squadRoles": codes(SquadRole.self),
          "weekdays": .arr(Weekday.allCases.map { .int($0.rawValue) }),
        ]
      case "numbers":
        return [
          "maxCustomModules": .int(R.maxCustomModules),
          "customLabelLength": span(R.customLabelLength),
          "nudgePauseDefault": .int(R.nudgePauseDefaultSeconds),
          "nudgePauseRange": span(R.nudgePauseRange),
          "nudgeSessionMinutes": .int(R.nudgeSessionMinutes),
          "openCapDefault": .int(R.nudgeOpenCapDefault),
          "openCapRange": span(R.nudgeOpenCapRange),
          "cooldownBase": .int(R.commitCooldownBaseSeconds),
          "cooldownCap": .int(R.commitCooldownCapSeconds),
          "cooldownGrowth": .int(R.commitCooldownGrowth),
          "cooldownBaseRange": span(R.commitCooldownBaseRange),
          "cooldownCapRange": span(R.commitCooldownCapRange),
          "cooldownResume": .int(Int(R.commitCooldownResumeWindowSeconds)),
          "reasonMinimum": .int(R.commitReasonMinimumCharacters),
          "extensionMinutes": .int(R.commitExtensionMinutes),
          "commitSessionMax": .int(R.commitSessionMaxMinutes),
          "allowanceRange": span(R.allowanceRangeMinutes),
          "allowanceStep": .int(R.allowanceStepMinutes),
          "allowanceDefault": .int(R.allowanceDefaultMinutes),
          "allowanceWarning": .int(R.allowanceWarningMinutes),
          "lockMinDays": .int(R.lockPeriodMinimumDays),
          "lockMaxDays": .int(R.lockPeriodMaximumDays),
          "lockSanityDays": .int(R.lockPeriodSanityMaximumDays),
          "lockPresets": .arr(R.lockPeriodPresetDays.map(J.int)),
          "lockStartTolerance": seconds(R.lockPeriodStartToleranceSeconds),
          "weakeningDelay": seconds(R.lockdownWeakeningDelaySeconds),
          "minimumDay": seconds(R.minimumLocalDaySeconds),
          "maxSkippedDays": .int(R.maxSkippedDaysFilled),
          "maxWindows": .int(R.maxScheduleWindows),
          "unlockMinutes": .arr(R.unlockDurationsMinutes.map(J.int)),
          "unlockDefault": .int(R.unlockDefaultMinutes),
          "approvalSkew": seconds(R.unlockApprovalMaxSkewSeconds),
          "requestExpiry": seconds(R.unlockRequestExpirySeconds),
          "applyWindow": seconds(R.unlockApprovalApplyWindowSeconds),
          "requestsPerDay": .int(R.unlockRequestsPerDay),
          "requestWindow": seconds(R.unlockRequestWindowSeconds),
          "requestGap": seconds(R.unlockRequestMinimumGapSeconds),
          "heartbeatHours": .int(R.heartbeatThresholdHours),
          "checkInReminderHours": .int(R.checkInReminderOffsetHours),
          "backgroundHeartbeatHours": .int(R.backgroundHeartbeatEarliestHours),
          "historyDays": .int(R.streakHistoryDays),
          "ownSites": .int(WebFilterPlanner.customDomainCap),
          "helplineMaxAge": .int(HelplineFile.maxAgeDays),
          "helplineVersion": .int(HelplineFile.supportedVersion),
          "squadMin": .int(SquadLimits.minActiveMembers), "squadMax": .int(SquadLimits.maxMembers),
          "squadInvites": .int(SquadLimits.maxOpenInvites),
          "squadInviteLife": seconds(SquadLimits.inviteLifetime),
          "cheersPair": .int(SquadLimits.cheersPerPairPerDay),
          "cheersSquad": .int(SquadLimits.cheersPerSquadPerDay),
          "squadStaleDays": .int(SquadLimits.statsStaleAfterDays),
          "rejoinDays": .int(SquadLimits.rejoinBarDays),
          "checkInKeepDays": .int(SquadLimits.checkInRetentionDays),
          "squadStreakMax": .int(SquadLimits.maxStreakWeeks),
          "overallStreak": span(SquadLimits.overallStreakRange),
          "squadReminderHour": .int(SquadLimits.reminderHour),
          "squadRemindersAhead": .int(SquadLimits.remindersAhead),
        ]
      case "defaults":
        // Without the web filter: Apple's is on by default for Porn, Android has none.
        return .arr(
          ModuleSlot.allCases.map { slot in
            var module = Module(id: slot)
            module.webFilter = .off
            return J(module)
          })
      default:
        return [
          "allowed": sorted(OutboundPayloadKeys.allowlist),
          "squad": sorted(SquadPayloadKeys.allowlist),
        ]
      }
    }
  }
}
